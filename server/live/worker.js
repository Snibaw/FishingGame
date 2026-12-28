import { DurableObject } from 'cloudflare:workers';
import { joinCoop, LEVELS, PROTOCOL, refuse } from '../src/coop.js';
import { coopWon, teamDive } from '../src/crews.js';
import { localized } from '../src/messages.js';

/// Un groupe de coop : 2 à 4 joueurs du même équipage.
/// Chaque téléphone calcule le même niveau (même tirage, même horloge) et juge seul s'il est touché. Le groupe, ici,
/// donne le départ, transmet les hameçons, départage les prises, et annonce la défaite ou la victoire.
const MAX_PLAYERS = 4;

/// Version des niveaux (lib/state/coop.dart).
const CONTENT = 2;

/// Le direct d'une plongée : spectateurs au plus, et taille d'une photo de la scène.
const MAX_WATCHERS = 8, MAX_FRAME = 8_000;

/// Un spectateur n'envoie que ses encouragements (0 : bravo, 1 : bulle d'air), pas plus d'un de chaque sorte par
/// tranche de ce temps. Le jeu de celui qui plonge n'en accepte de toute façon qu'un par plongée.
const CHEER_EVERY = 5_000;

/// Plonger à plusieurs : invités au plus, et ce qu'il faut pour qu'une plongée compte pour l'équipage.
const MAX_HELPERS = 3, MIN_SHARED_SECONDS = 5, ASK_EVERY = 5_000, SHARED_EVERY = 60_000;

/// Temps laissé pour revenir après une coupure.
const COME_BACK = 10_000;
/// Téléphone en veille ou autre application (« Zzz ») : sa place est gardée bien plus longtemps.
const ASLEEP_FOR = 10 * 60_000;
const FIRST_START = 3_500, NEXT_START = 1_600, SHOW_LOSS = 2_200;

/// Le site passe les joueurs au groupe (/api/coop). « fetch » ne sert qu'aux essais sur la machine.
export default {
  fetch: joinCoop,
  /// Chaque minute (wrangler.jsonc) : le site prévient ceux à qui le tableau de bord vient d'écrire. C'est lui qui a
  /// la clé des notifications.
  scheduled: (event, env, ctx) => ctx.waitUntil(fetch('https://snibawfishing.pages.dev/api/gifts/notify', { method: 'POST' })),
};

export class Room extends DurableObject {
  /// Joueurs présents, dans l'ordre d'arrivée : { id, name, look, next, won, ws }.
  players = [];
  level = 1;

  /// Où le chef regarde sur la carte des niveaux : les autres la voient pareil.
  view = null;

  /// Salle d'équipage : d'abord on se regroupe (cadre « Coop » du jeu), puis le chef valide et ouvre l'écran à tous.
  open = false;

  /// « dive » : on se prépare à plonger ensemble (la plongée du chef) ; « levels » : les niveaux de coop.
  /// [diving] : la plongée en cours du groupe, { by, n }.
  mode = 'dive';
  diving = null;
  dives = 0;

  /// lobby : on choisit ; run : un essai en cours ; lost : un joueur touché, l'essai suivant arrive ; won : réussi.
  phase = 'lobby';
  run = null;
  attempt = 0;

  /// Contre un boss, la moitié de la barre survit à un échec : { level, n }.
  carry = null;

  /// Une salle de direct (à part des groupes de coop) : celui qui plonge, et ceux qui le regardent.
  diver = null;
  watchers = new Set();
  /// Liaison du direct → { id, name }.
  names = new Map();

  /// « pseudo:sorte » : dernier encouragement transmis.
  cheered = new Map();

  /// Les spectateurs que le plongeur a laissés entrer dans sa plongée (pseudos), et ceux qui l'ont demandé.
  /// Accepté, on le reste d'une plongée à l'autre et après une coupure, jusqu'à ce qu'on quitte ([leave]).
  helpers = new Set();
  asked = new Set();

  /// Identifiant du joueur → dernière plongée partagée comptée.
  shared = new Map();

  async fetch(request) {
    // Le signe de vie de l'équipage (server/src/coop.js) : qui occupe les places.
    if (request.headers.get('x-liste')) {
      return Response.json({
        open: this.open,
        playing: this.phase === 'run' || this.phase === 'lost' || !!this.diving,
        players: this.players.filter((p) => p.ws || p.asleep).map((p) => ({ name: p.name, look: p.look, asleep: !!p.asleep })),
      });
    }
    const role = request.headers.get('x-direct');
    if (role) return this.direct(request, role);
    const who = JSON.parse(decodeURIComponent(request.headers.get('x-joueur')));
    let p = this.players.find((x) => x.id === who.id);
    if (!p && this.players.length >= MAX_PLAYERS) return refuse(request, 'Ce groupe est complet.');
    if (!p && !this.players.length && request.headers.get('x-hote') !== '1') return refuse(request, 'Ce groupe n\'est plus là.');
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    // Dans la salle d'équipage, on ne joue qu'une fois l'écran coop ouvert.
    const on = request.headers.get('x-equipage') !== '1';
    if (p) {
      const old = p.ws;
      this.wake(p);
      Object.assign(p, who, { ws, doing: '' });
      old?.close(4001, 'ailleurs');
    } else {
      p = { ...who, ws, on };
      this.players.push(p);
      if (this.players.length === 1) this.level = p.next;
    }
    ws.addEventListener('message', (e) => this.heard(p, ws, e.data));
    ws.addEventListener('close', () => this.left(p, ws));
    ws.addEventListener('error', () => this.left(p, ws));
    this.tellRoom();
    // De retour après une coupure : l'essai en cours, avec ce qui est déjà pris. Parti sans lui entre-temps : son
    // jeu l'apprend ainsi, et attend la manche suivante.
    if (this.run && this.phase !== 'lobby') this.send(p, { a: 'go', ...this.run, takes: this.run.takes, phase: this.phase });
    return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': PROTOCOL } });
  }

  /// Les photos du plongeur sont transmises telles quelles ; il sait combien de personnes les attendent,
  /// et n'envoie rien quand il n'y en a pas.
  direct(request, role) {
    if (role === 'spectateur' && this.watchers.size >= MAX_WATCHERS) return refuse(request, 'Trop de spectateurs en même temps.');
    const [client, ws] = Object.values(new WebSocketPair());
    ws.accept();
    const post = (to, text) => {
      try {
        to?.send(text);
      } catch {}
    };
    const eyes = () => post(this.diver, JSON.stringify({ a: 'eyes', n: this.watchers.size }));
    const gone = () => {
      const name = this.names.get(ws);
      this.names.delete(ws);
      if (this.watchers.delete(ws)) {
        // Un invité qui n'est plus là ne dirige plus ; sa place dans le groupe reste.
        if (name && this.helpers.has(name.name) && !this.hereHelpers.includes(name.name)) {
          post(this.diver, JSON.stringify({ a: 'left', from: name.name }));
        }
        return eyes();
      }
      if (this.diver !== ws) return;
      this.diver = null;
      for (const w of this.watchers) post(w, '{"a":"gone"}');
    };
    ws.addEventListener('close', gone);
    ws.addEventListener('error', gone);
    const who = JSON.parse(decodeURIComponent(request.headers.get('x-joueur')));
    this.names.set(ws, who);
    if (role === 'spectateur') {
      this.watchers.add(ws);
      const { name } = who;
      ws.addEventListener('message', (e) => {
        if (!this.watchers.has(ws) || typeof e.data !== 'string' || e.data.length > 80) return;
        let m;
        try {
          m = JSON.parse(e.data);
        } catch {
          return;
        }
        const now = Date.now();
        if (m?.a === 'h' && this.helpers.has(name) && [m.x, m.y].every(Number.isFinite)) {
          return post(this.diver, JSON.stringify({ a: 'h', from: name, x: m.x, y: m.y, d: m.d === 1 ? 1 : 0 }));
        }
        // Un toucher d'invité dans le combat de boss, joué par le plongeur.
        if (m?.a === 'i' && this.helpers.has(name) && ['d', 'm', 'u'].includes(m.k) && [m.n, m.x, m.y].every(Number.isFinite)) {
          return post(this.diver, JSON.stringify({ a: 'i', from: name, n: m.n, k: m.k, x: m.x, y: m.y }));
        }
        // Un pouvoir du plongeur déclenché par un invité.
        if (m?.a === 'w' && this.helpers.has(name) && typeof m.id === 'string' && m.id.length <= 30) {
          return post(this.diver, JSON.stringify({ a: 'w', from: name, id: m.id }));
        }
        if (m?.a === 'leave') {
          if (this.helpers.delete(name)) post(this.diver, JSON.stringify({ a: 'left', from: name }));
          return;
        }
        if (m?.a === 'join') {
          if (!this.diver) return;
          if (this.helpers.has(name)) return post(ws, '{"a":"joined","ok":true}');
          if (this.hereHelpers.length >= MAX_HELPERS) return post(ws, '{"a":"joined","ok":false,"full":true}');
          if (now - (this.cheered.get(`${name}:join`) ?? 0) < ASK_EVERY) return;
          this.cheered.set(`${name}:join`, now);
          this.asked.add(name);
          return post(this.diver, JSON.stringify({ a: 'ask', from: name }));
        }
        if (m?.a !== 'cheer' || (m.k !== 0 && m.k !== 1)) return;
        const key = `${name}:${m.k}`;
        if (now - (this.cheered.get(key) ?? 0) < CHEER_EVERY) return;
        this.cheered.set(key, now);
        post(this.diver, JSON.stringify({ a: 'cheer', k: m.k, from: name }));
      });
      // Déjà accepté : il retrouve sa place sans redemander.
      if (this.helpers.has(name)) {
        post(ws, '{"a":"joined","ok":true}');
        post(this.diver, JSON.stringify({ a: 'crew', names: [name] }));
      }
      eyes();
    } else {
      this.diver?.close(4001, 'ailleurs');
      this.diver = ws;
      ws.addEventListener('message', (e) => {
        if (this.diver !== ws || typeof e.data !== 'string' || e.data.length > MAX_FRAME) return;
        if (e.data.startsWith('{"a":"f"')) {
          for (const w of this.watchers) post(w, e.data);
          return;
        }
        // Le journal du combat de boss : pour les invités seulement.
        if (e.data.startsWith('{"a":"k"')) return this.toWatchers((p) => this.helpers.has(p.name), e.data);
        let m;
        try {
          m = JSON.parse(e.data);
        } catch {
          return;
        }
        if (m?.a === 'ok' && this.asked.delete(m.to)) {
          if (m.yes === true && this.hereHelpers.length < MAX_HELPERS) this.helpers.add(m.to);
          this.toWatchers((p) => p.name === m.to, { a: 'joined', ok: this.helpers.has(m.to) });
        } else if (m?.a === 'retry' && ['ask', 'yes', 'no'].includes(m.s)) {
          this.toWatchers((p) => this.helpers.has(p.name), e.data);
        } else if (m?.a === 'end') {
          this.toWatchers((p) => this.helpers.has(p.name), e.data);
          this.rewardDive(who, m);
        }
      });
      const back = this.hereHelpers;
      if (back.length) post(ws, JSON.stringify({ a: 'crew', names: back }));
      eyes();
    }
    return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': PROTOCOL } });
  }

  /// Les invités connectés en ce moment.
  get hereHelpers() {
    return [...new Set([...this.watchers].map((w) => this.names.get(w)?.name).filter((n) => this.helpers.has(n)))];
  }

  /// Au direct : à chaque spectateur dont le joueur convient.
  toWatchers(fits, m) {
    const text = typeof m === 'string' ? m : JSON.stringify(m);
    for (const w of this.watchers) {
      const p = this.names.get(w);
      if (!p || !fits(p)) continue;
      try {
        w.send(text);
      } catch {}
    }
  }

  /// L'XP d'équipage d'une plongée faite à plusieurs, pour le plongeur et chacun de ses invités.
  async rewardDive(diver, m) {
    if (!this.helpers.size || !Array.isArray(m.c) || !(m.b?.[1] === 1 || (m.t >= MIN_SHARED_SECONDS && m.c.length))) return;
    const players = [diver, ...[...this.names.values()].filter((p) => this.helpers.has(p.name))];
    for (const p of players) {
      const now = Date.now();
      if (now - (this.shared.get(p.id) ?? 0) < SHARED_EVERY) continue;
      this.shared.set(p.id, now);
      try {
        const points = await teamDive(this.env, p.id);
        if (points && p !== diver) this.toWatchers((x) => x.id === p.id, { a: 'crew', points });
      } catch (e) {
        console.error('points d\'équipage', e);
      }
    }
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

  /// Ceux qui sont sur l'écran coop : les seuls qu'un essai emmène.
  get ready() {
    return this.here.filter((p) => p.on !== false && !p.asleep);
  }

  /// Le plus haut niveau que le groupe peut lancer : le prochain du joueur le plus avancé.
  get top() {
    return Math.max(1, ...this.players.map((p) => p.next));
  }

  tellRoom() {
    this.level = Math.min(this.level, this.top);
    this.tell({
      a: 'room', level: this.level, top: this.top, phase: this.phase, mode: this.mode, diving: this.diving,
      open: this.open, view: this.view,
      players: this.players.map((p) => ({
        name: p.name, look: p.look, next: p.next, won: p.won, doing: p.doing ?? '',
        // Endormi, il reste du groupe même coupé ; un jeu pas à jour le voit grisé.
        here: !!p.ws || !!p.asleep, on: p.on !== false && !p.asleep, asleep: !!p.asleep,
      })),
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
    const idle = this.phase === 'lobby' || this.phase === 'won';
    switch (m.a) {
      case 'ping':
        return this.send(p, { a: 'ping', c: m.c, s: Date.now() });
      case 'p':
        // L'hameçon d'un joueur : simplement transmis aux autres.
        if (live) this.tell({ a: 'p', i: run.names.indexOf(p.name), x: m.x, y: m.y }, p);
        return;
      case 'open':
        // Le chef valide le groupe : l'écran coop s'ouvre chez tous.
        if (!lead || this.open) return;
        this.open = true;
        return this.tellRoom();
      case 'view':
        if (!lead || !Number.isFinite(m.y)) return;
        this.view = m.y;
        return this.tell({ a: 'view', y: m.y }, p);
      case 'bye':
        // Il quitte le groupe pour de bon : pas d'attente.
        p.ws = null;
        ws.close(1000, 'parti');
        return this.drop(p);
      case 'sleep':
        if (m.on === true) return this.doze(p);
        if (!p.asleep) return;
        this.wake(p);
        return this.tellRoom();
      case 'screen':
        if (p.on === true) return;
        p.on = true;
        return this.tellRoom();
      case 'away':
        // Parti faire un tour (canne, échoppe) : toujours du groupe, mais aucun essai ne l'emmène.
        if (p.on === false || ((this.phase === 'run' || this.phase === 'lost') && run.names.includes(p.name))) return;
        p.on = false;
        return this.tellRoom();
      case 'doing': {
        const what = ['report', 'card', 'shop', 'rod'].includes(m.what) ? m.what : '';
        if ((p.doing ?? '') === what) return;
        p.doing = what;
        return this.tellRoom();
      }
      case 'mode':
        if (!lead || !idle || (m.mode !== 'dive' && m.mode !== 'levels')) return;
        this.mode = m.mode;
        this.phase = 'lobby';
        return this.tellRoom();
      case 'chief': {
        // Le chef passe la main : le nouveau passe en tête.
        const next = this.players.find((x) => x.name === m.name && x.ws);
        if (!lead || !idle || !next || next === p) return;
        this.players = [next, ...this.players.filter((x) => x !== next)];
        this.view = null;
        return this.tellRoom();
      }
      case 'dive': {
        // Le chef lance sa plongée : les autres la rejoignent par le direct.
        const team = lead && idle && this.team();
        if (!team) return;
        this.mode = 'dive';
        this.phase = 'lobby';
        this.run = null;
        this.diving = { by: p.name, n: ++this.dives, names: team.map((x) => x.name) };
        return this.tellRoom();
      }
      case 'surface':
        if (this.diving?.by !== p.name) return;
        this.diving = null;
        return this.tellRoom();
      case 'pick':
        if (!lead || this.phase === 'run' || this.phase === 'lost' || !Number.isInteger(m.level)) return;
        // Un jeu d'avant le salon ne connaît que les niveaux.
        this.mode = 'levels';
        this.level = Math.max(1, Math.min(this.top, m.level));
        this.phase = 'lobby';
        return this.tellRoom();
      case 'start':
        if (lead && this.ready.length > 1 && idle) {
          // Des niveaux différents d'un téléphone à l'autre ne se joueraient pas pareil.
          if (this.turnAway()) return;
          const team = this.team();
          if (!team) return;
          this.mode = 'levels';
          this.go(FIRST_START, team);
        }
        return;
      case 'stop':
        if (lead && this.phase !== 'lobby') this.toLobby();
        return;
      case 'hit':
        if (live && Date.now() >= run.at) this.lose(p.name, m.why, m.bar);
        return;
      case 'blame':
        // Défaite sans coupable désigné par le jeu, ou décidée par le niveau (temps écoulé).
        if (live && (m.who === null || run.names.includes(m.who))) this.lose(m.who, m.why, m.bar);
        return;
      case 'take':
        // Le premier arrivé prend. L'heure est celle du groupe : tout le monde juge pareil.
        if (!live || typeof m.id !== 'string' || m.id.length > 24 || run.takes.some((t) => t.id === m.id) || run.takes.length > 2000) return;
        run.takes.push({ id: m.id, i: run.names.indexOf(p.name), t: Date.now() - run.at });
        return this.tell({ a: 'take', n: run.n, ...run.takes.at(-1) });
      case 'won':
        if (!live) return;
        this.phase = 'won';
        this.carry = null;
        for (const x of this.players) {
          if (!run.names.includes(x.name)) continue;
          this.learn(x, run.level);
          this.reward(x, run);
        }
        this.tell({ a: 'won', n: run.n, level: run.level, seed: run.seed, t: Date.now() - run.at });
        return this.tellRoom();
      case 'sign':
        if (Number.isInteger(m.kind)) this.tell({ a: 'sign', name: p.name, kind: m.kind }, p);
    }
  }

  /// L'XP d'équipage du niveau réussi, annoncée à chacun. La victoire reste acquise si l'écriture échoue.
  async reward(p, run) {
    try {
      const points = await coopWon(this.env, p.id, run.level);
      if (points) this.send(p, { a: 'crew', n: run.n, points });
    } catch (e) {
      console.error('points d\'équipage', e);
    }
  }

  learn(p, level) {
    p.won |= 1 << (level - 1);
    p.next = Math.min(LEVELS, Math.max(p.next, level + 1));
  }

  /// Ferme la porte à ceux dont le jeu n'a pas les niveaux actuels, avec un mot pour le leur dire. Vrai s'il y en a.
  turnAway() {
    const old = this.here.filter((p) => (p.content ?? 1) < CONTENT);
    for (const p of old) {
      const text = localized('Mets le jeu à jour pour jouer les niveaux à plusieurs.', new Request('https://jeu/', { headers: { 'accept-language': p.lang ?? 'fr' } }));
      this.send(p, { a: 'no', text });
      p.ws.close(4000, 'non');
    }
    return old.length > 0;
  }

  /// Ceux qui partent quand le chef lance : être sur l'écran coop, c'est être prêt. null : on ne part pas, il
  /// faut être deux. (La version 277 a encore un bouton « Prêt » : sans « ok » dans le salon, elle voit tout le monde prêt.)
  team() {
    return this.ready.length > 1 ? this.ready : null;
  }

  go(wait, team = this.ready) {
    clearTimeout(this.timer);
    this.phase = 'run';
    this.run = {
      n: ++this.attempt, level: this.level, seed: Math.floor(Math.random() * 1e9), at: Date.now() + wait,
      names: team.map((p) => p.name), looks: team.map((p) => p.look), gear: team.map((p) => p.gear ?? ['classique', 'classique']), takes: [],
      kept: this.carry?.level === this.level ? this.carry.n : 0,
    };
    this.tellRoom();
    this.tell({ a: 'go', ...this.run, phase: 'run' });
  }

  /// Un touché : tout le groupe recommence. [bar] : la barre du boss à ce moment-là.
  lose(name, why, bar) {
    this.carry = Number.isInteger(bar) && bar > 0 && bar <= 100 ? { level: this.run.level, n: Math.floor(bar / 2) } : null;
    this.phase = 'lost';
    this.tell({ a: 'lost', n: this.run.n, who: name, why: typeof why === 'string' ? why.slice(0, 30) : '' });
    clearTimeout(this.timer);
    this.timer = setTimeout(() => {
      // Les mêmes recommencent, et ceux qui attendaient sur l'écran les rejoignent.
      if (this.ready.length > 1) return this.go(NEXT_START);
      this.toLobby();
    }, SHOW_LOSS);
  }

  toLobby() {
    clearTimeout(this.timer);
    this.carry = null;
    this.phase = 'lobby';
    this.run = null;
    this.tellRoom();
  }

  /// Son téléphone s'endort : toujours du groupe, et la manche qui l'attend repart sans lui au bout d'un moment.
  doze(p) {
    if (p.asleep) return;
    p.asleep = true;
    p.nap = setTimeout(() => {
      if (p.asleep && (this.phase === 'run' || this.phase === 'lost') && this.run.names.includes(p.name)) {
        // Après une défaite, le prochain essai se fait déjà sans lui.
        if (this.phase === 'run') this.ready.length > 1 ? this.go(FIRST_START) : this.toLobby();
      }
      p.nap = setTimeout(() => {
        if (p.asleep) this.expel(p);
      }, ASLEEP_FOR - COME_BACK);
    }, COME_BACK);
    this.tellRoom();
  }

  wake(p) {
    clearTimeout(p.nap);
    p.asleep = false;
  }

  /// Endormi trop longtemps.
  expel(p) {
    const ws = p.ws;
    p.ws = null;
    try {
      ws?.close(1000, 'endormi');
    } catch {}
    this.drop(p);
  }

  left(p, ws) {
    if (p.ws !== ws) return;
    p.ws = null;
    this.tellRoom();
    // Endormi, c'est son réveil qu'on attend (doze).
    if (p.asleep) return;
    setTimeout(() => {
      if (!p.ws && !p.asleep) this.drop(p);
    }, COME_BACK);
  }

  /// Il n'est plus du groupe.
  drop(p) {
    if (!this.players.includes(p)) return;
    clearTimeout(p.nap);
    if (this.players[0] === p) this.view = null;
    this.players = this.players.filter((x) => x !== p);
    if (this.diving?.by === p.name) this.diving = null;
    if (!this.players.length) {
      clearTimeout(this.timer);
      this.phase = 'lobby';
      this.run = null;
      this.carry = null;
      this.diving = null;
      this.open = false;
      return;
    }
    // Le niveau repart, à la taille de ceux qui restent.
    if (this.phase === 'run' && this.run.names.includes(p.name)) {
      if (this.ready.length > 1) return this.go(FIRST_START);
      return this.toLobby();
    }
    this.tellRoom();
  }
}
