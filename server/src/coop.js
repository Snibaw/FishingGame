import { localized } from './messages.js';
import { checkName } from './names.js';

/// Entrée dans un groupe de coop : on reconnaît le joueur et son équipage, puis le groupe (server/live/worker.js) prend la suite.
/// L'adresse est celle du site, /api/coop : le Worker du direct n'en a pas à lui.
export const LEVELS = 20;
export const PROTOCOL = 'fe1';

async function sha256(text) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/// Le marin que les autres doivent voir : celui du skin choisi, sinon celui du bateau (comme lib/game/boat_painter.dart).
const OWN_SAILORS = ['pirate', 'banquise', 'volcan', 'astral'];
export const worn = ({ k, p }) => (typeof p === 'string' && p !== 'marin' ? p.slice(0, 20) : OWN_SAILORS.includes(k) ? k : 'classique');

/// La salle de l'équipage : qui est dans le groupe, pour les quatre places du cadre « Coop ». null : personne.
export async function coopRoster(env, crew) {
  if (!env.ROOMS) return null;
  try {
    const room = env.ROOMS.get(env.ROOMS.idFromName(`equipage:${crew}`));
    const j = await (await room.fetch('https://salon/', { headers: { 'x-liste': '1' } })).json();
    return j.players?.length ? j : null;
  } catch {
    return null;
  }
}

/// Un navigateur ne sait pas lire un refus : la connexion s'ouvre, dit pourquoi, et se ferme.
export function refuse(request, text) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  // La langue du jeu, pas celle du navigateur.
  const lang = new URL(request.url).searchParams.get('langue') ?? 'fr';
  server.send(JSON.stringify({ a: 'no', text: localized(text, new Request('https://jeu/', { headers: { 'accept-language': lang } })) }));
  server.close(4000, 'non');
  return new Response(null, { status: 101, webSocket: client, headers: { 'sec-websocket-protocol': PROTOCOL } });
}

export async function joinCoop(request, env) {
  if (request.headers.get('upgrade') !== 'websocket') return new Response('Fishing Evolved');
  const url = new URL(request.url);
  // Le jeton voyage dans les sous-protocoles : un navigateur ne peut pas ajouter d'autre en-tête, et l'adresse finirait dans les journaux.
  const [, token] = (request.headers.get('sec-websocket-protocol') ?? '').split(',').map((s) => s.trim());
  if (!/^\w{20,100}$/.test(token ?? '')) return refuse(request, 'Demande illisible.');
  const me = await env.DB.prepare(
    `SELECT p.id, p.name, p.banned, m.crew_id AS crew, f.look FROM sessions s JOIN players p ON p.id = s.player_id
     LEFT JOIN crew_members m ON m.player_id = p.id LEFT JOIN profiles f ON f.player_id = p.id WHERE s.token_hash = ?`,
  ).bind(await sha256(token)).first();
  if (!me) return refuse(request, 'Appareil déconnecté : entre à nouveau ton code.');
  if (me.banned) return refuse(request, 'Le jeu en ligne est fermé pour ce compte.');
  if (!me.crew) return refuse(request, 'La coop se joue avec son équipage.');
  // Le groupe de l'équipage, ou (direct, et jeux d'avant) celui d'un joueur.
  const crewRoom = !!url.searchParams.get('equipage') && !url.searchParams.get('direct');
  const { key } = checkName(url.searchParams.get('avec') ?? me.name);
  const host = key && await env.DB.prepare('SELECT p.id, m.crew_id AS crew FROM players p JOIN crew_members m ON m.player_id = p.id WHERE p.name_key = ?').bind(key).first();
  if (host?.crew !== me.crew) return refuse(request, 'Ce joueur n\'est plus dans l\'équipage.');
  // Le direct d'une plongée : le plongeur et ses spectateurs se retrouvent dans une salle à part.
  if (url.searchParams.get('direct')) {
    const headers = new Headers(request.headers);
    headers.set('x-joueur', encodeURIComponent(JSON.stringify({ id: me.id, name: me.name })));
    headers.set('x-direct', host.id === me.id ? 'plongeur' : 'spectateur');
    return env.ROOMS.get(env.ROOMS.idFromName(`direct:${host.id}`)).fetch(new Request(request, { headers }));
  }
  const next = Math.min(LEVELS, Math.max(1, Math.floor(Number(url.searchParams.get('niveau'))) || 1));
  const who = { id: me.id, name: me.name, look: worn(me.look ? JSON.parse(me.look) : {}), next, won: Number(url.searchParams.get('gagnes')) || 0 };
  // Son hameçon et sa traînée, pour que les autres les voient ; la version de ses niveaux ; sa langue.
  const item = (k) => (/^\w{1,24}$/.test(url.searchParams.get(k) ?? '') ? url.searchParams.get(k) : 'classique');
  who.gear = [item('hamecon'), item('trainee')];
  who.content = Number(url.searchParams.get('contenu')) || 1;
  who.lang = url.searchParams.get('langue') === 'en' ? 'en' : 'fr';
  const headers = new Headers(request.headers);
  headers.set('x-joueur', encodeURIComponent(JSON.stringify(who)));
  headers.set('x-hote', crewRoom || host.id === me.id ? '1' : '0');
  // Les en-têtes internes ne viennent que d'ici, jamais de l'appareil.
  headers.delete('x-direct');
  headers.delete('x-liste');
  headers.delete('x-equipage');
  if (crewRoom) headers.set('x-equipage', '1');
  return env.ROOMS.get(env.ROOMS.idFromName(crewRoom ? `equipage:${me.crew}` : `coop:${host.id}`)).fetch(new Request(request, { headers }));
}
