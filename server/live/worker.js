import { DurableObject } from 'cloudflare:workers';
import { localized } from '../src/messages.js';
import { checkName } from '../src/names.js';

/// Un groupe de coop : 2 à 4 joueurs du même équipage.
/// Chaque téléphone calcule le même niveau (même tirage, même horloge) et juge seul s'il est touché. Le groupe, ici,
/// donne le départ, transmet les hameçons, départage les prises, et annonce la défaite ou la victoire.
const MAX_PLAYERS = 4;
const LEVELS = 20;

/// Temps laissé pour revenir après une coupure.
const COME_BACK = 10_000;
const FIRST_START = 3_500, NEXT_START = 1_600, SHOW_LOSS = 2_200;

const PROTOCOL = 'fe1';

async function sha256(text) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/// Un navigateur ne sait pas lire un refus : la connexion s'ouvre, dit pourquoi, et se ferme.
function refuse(request, text) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  // La langue du jeu, pas celle du navigateur.
  const lang = new URL(request.url).searchParams.get('langue') ?? 'fr';
  server.send(JSON.stringify({ a: 'no', text: localized(text, new Request('https://jeu/', { headers: { 'accept-language': lang } })) }));
  server.close(4000, 'non');
  return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': PROTOCOL } });
}

export default {
  async fetch(request, env) {
    if (request.headers.get('upgrade') !== 'websocket') return new Response('Fishing Evolved');
    const url = new URL(request.url);
    // Le jeton voyage dans les sous-protocoles : un navigateur ne peut pas ajouter d'autre en-tête, et l'adresse finirait dans les journaux.
    const [, token] = (request.headers.get('sec-websocket-protocol') ?? '').split(',').map((s) => s.trim());
    if (!/^\w{20,100}$/.test(token ?? '')) return refuse(request, 'Demande illisible.');
    const me = await env.DB.prepare(
      `SELECT p.id, p.name, m.crew_id AS crew, f.look FROM sessions s JOIN players p ON p.id = s.player_id
       LEFT JOIN crew_members m ON m.player_id = p.id LEFT JOIN profiles f ON f.player_id = p.id WHERE s.token_hash = ?`,
    ).bind(await sha256(token)).first();
    if (!me) return refuse(request, 'Appareil déconnecté : entre à nouveau ton code.');
    if (!me.crew) return refuse(request, 'La coop se joue avec son équipage.');
    const { key } = checkName(url.searchParams.get('avec') ?? me.name);
    const host = key && await env.DB.prepare('SELECT p.id, m.crew_id AS crew FROM players p JOIN crew_members m ON m.player_id = p.id WHERE p.name_key = ?').bind(key).first();
    if (host?.crew !== me.crew) return refuse(request, 'Ce joueur n\'est plus dans l\'équipage.');
    const next = Math.min(LEVELS, Math.max(1, Math.floor(Number(url.searchParams.get('niveau'))) || 1));
    const who = { id: me.id, name: me.name, look: me.look ? JSON.parse(me.look).c : null, next, won: Number(url.searchParams.get('gagnes')) || 0 };
    const headers = new Headers(request.headers);
    headers.set('x-joueur', encodeURIComponent(JSON.stringify(who)));
    headers.set('x-hote', host.id === me.id ? '1' : '0');
    return env.ROOMS.get(env.ROOMS.idFromName(`coop:${host.id}`)).fetch(new Request(request, { headers }));
  },
};

export class Room extends DurableObject {
  /// Joueurs présents, dans l'ordre d'arrivée : { id, name, look, next, won, ws }.
  players = [];
  level = 1;

  /// lobby : on choisit ; run : un essai en cours ; lost : un joueur touché, l'essai suivant arrive ; won : réussi.
  phase = 'lobby';
  run = null;
  attempt = 0;

  async fetch(request) {
    const who = JSON.parse(decodeURIComponent(request.headers.get('x-joueur')));
    let p = this.players.find((x) => x.id === who.id);
    if (!p && this.players.length >= MAX_PLAYERS) return refuse(request, 'Ce groupe est complet.');
    if (!p && !this.players.length && request.headers.get('x-hote') !== '1') return refuse(request, 'Ce groupe n\'est plus là.');
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    if (p) {
      const old = p.ws;
      Object.assign(p, who, { ws });
      old?.close(4001, 'ailleurs');
    } else {
      p = { ...who, ws };
      this.players.push(p);
      if (this.players.length === 1) this.level = p.next;
    }
    ws.addEventListener('message', (e) => this.heard(p, ws, e.data));
    ws.addEventListener('close', () => this.left(p, ws));
    ws.addEventListener('error', () => this.left(p, ws));
    this.tellRoom();
    // De retour après une coupure : l'essai en cours, avec ce qui est déjà pris.
    if (this.run && this.phase !== 'lobby' && this.run.names.includes(p.name)) this.send(p, { a: 'go', ...this.run, takes: this.run.takes, phase: this.phase });
    return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': PROTOCOL } });
  }

  send(p, m) {
    try {
      p.ws?.send(typeof m === 'string' ? m : JSON.stringify(m));
    } catch {}
  }

  tell(m, except) {
    const text = JSON.stringify(m);
    for (const p of this.players) if (p !== except) this.send(p, text);
  }

  get here() {
    return this.players.filter((p) => p.ws);
  }

  /// Le plus haut niveau que le groupe peut lancer : le prochain du joueur le plus avancé.
  get top() {
    return Math.max(1, ...this.players.map((p) => p.next));
  }

  tellRoom() {
    this.level = Math.min(this.level, this.top);
    this.tell({
      a: 'room', level: this.level, top: this.top, phase: this.phase,
      players: this.players.map((p) => ({ name: p.name, look: p.look, next: p.next, won: p.won, here: !!p.ws })),
    });
  }

  heard(p, ws, raw) {
    if (p.ws !== ws || typeof raw !== 'string' || raw.length > 400) return;
    let m;
    try {
      m = JSON.parse(raw);
    } catch {
      return;
    }
    const lead = this.players[0] === p, run = this.run;
    const live = this.phase === 'run' && m.n === run?.n;
    switch (m.a) {
      case 'ping':
        return this.send(p, { a: 'ping', c: m.c, s: Date.now() });
      case 'p':
        // L'hameçon d'un joueur : simplement transmis aux autres.
        if (live) this.tell({ a: 'p', i: run.names.indexOf(p.name), x: m.x, y: m.y }, p);
        return;
      case 'pick':
        if (!lead || this.phase === 'run' || this.phase === 'lost' || !Number.isInteger(m.level)) return;
        this.level = Math.max(1, Math.min(this.top, m.level));
        this.phase = 'lobby';
        return this.tellRoom();
      case 'start':
        if (lead && this.here.length > 1 && (this.phase === 'lobby' || this.phase === 'won')) this.go(FIRST_START);
        return;
      case 'stop':
        if (lead && this.phase !== 'lobby') this.toLobby();
        return;
      case 'hit':
        if (live && Date.now() >= run.at) this.lose(p.name, m.why);
        return;
      case 'blame':
        // Défaite sans coupable désigné par le jeu, ou décidée par le niveau (temps écoulé).
        if (live && (m.who === null || run.names.includes(m.who))) this.lose(m.who, m.why);
        return;
      case 'take':
        // Le premier arrivé prend. L'heure est celle du groupe : tout le monde juge pareil.
        if (!live || typeof m.id !== 'string' || m.id.length > 24 || run.takes.some((t) => t.id === m.id) || run.takes.length > 2000) return;
        run.takes.push({ id: m.id, i: run.names.indexOf(p.name), t: Date.now() - run.at });
        return this.tell({ a: 'take', n: run.n, ...run.takes.at(-1) });
      case 'won':
        if (!live) return;
        this.phase = 'won';
        for (const x of this.players) if (run.names.includes(x.name)) this.learn(x, run.level);
        this.tell({ a: 'won', n: run.n, level: run.level, seed: run.seed });
        return this.tellRoom();
      case 'sign':
        if (Number.isInteger(m.kind)) this.tell({ a: 'sign', name: p.name, kind: m.kind }, p);
    }
  }

  learn(p, level) {
    p.won |= 1 << (level - 1);
    p.next = Math.min(LEVELS, Math.max(p.next, level + 1));
  }

  go(wait) {
    clearTimeout(this.timer);
    this.phase = 'run';
    this.run = {
      n: ++this.attempt, level: this.level, seed: Math.floor(Math.random() * 1e9), at: Date.now() + wait,
      names: this.here.map((p) => p.name), looks: this.here.map((p) => p.look), takes: [],
    };
    this.tellRoom();
    this.tell({ a: 'go', ...this.run, phase: 'run' });
  }

  /// Un touché : tout le groupe recommence.
  lose(name, why) {
    this.phase = 'lost';
    this.tell({ a: 'lost', n: this.run.n, who: name, why: typeof why === 'string' ? why.slice(0, 30) : '' });
    clearTimeout(this.timer);
    this.timer = setTimeout(() => (this.here.length > 1 ? this.go(NEXT_START) : this.toLobby()), SHOW_LOSS);
  }

  toLobby() {
    clearTimeout(this.timer);
    this.phase = 'lobby';
    this.run = null;
    this.tellRoom();
  }

  left(p, ws) {
    if (p.ws !== ws) return;
    p.ws = null;
    this.tellRoom();
    setTimeout(() => {
      if (p.ws || !this.players.includes(p)) return;
      this.players = this.players.filter((x) => x !== p);
      if (!this.players.length) {
        clearTimeout(this.timer);
        this.phase = 'lobby';
        this.run = null;
        return;
      }
      // Le niveau repart, à la taille de ceux qui restent.
      if (this.phase === 'run' && this.run.names.includes(p.name)) {
        if (this.here.length > 1) return this.go(FIRST_START);
        return this.toLobby();
      }
      this.tellRoom();
    }, COME_BACK);
  }
}
