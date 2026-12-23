import { json, readBody, Refusal } from './http.js';

/// Chat d'équipage : texte libre, réservé aux membres. Un signalement arrive sur le tableau de bord avec les messages
/// « Nous écrire », au nom de l'auteur du message : « Bannir » vise donc la bonne personne.
const MAX_TEXT = 200;
/// Messages gardés par équipage.
const KEPT = 100;
const PER_MINUTE = 10;
const REPORTS_PER_DAY = 10;
const DAY = 86_400_000;

/// Ce que [?1] ne voit pas : les joueurs qu'il a bloqués, et les bannis (la requête joint players p).
const SHOWN = 'p.banned = 0 AND x.player_id NOT IN (SELECT blocked_id FROM crew_blocks WHERE player_id = ?1)';

/// Le dernier message reçu d'un autre, pour la pastille « nouveau message » (lu avec le signe de vie).
export const lastMessage = (env, me) => env.DB.prepare(
  `SELECT x.id, p.name FROM crew_messages x JOIN players p ON p.id = x.player_id
   WHERE x.crew_id = (SELECT crew_id FROM crew_members WHERE player_id = ?1) AND x.player_id <> ?1 AND ${SHOWN}
   ORDER BY x.id DESC LIMIT 1`,
).bind(me.id);

async function crewOf(env, me) {
  const m = await env.DB.prepare('SELECT crew_id AS crew FROM crew_members WHERE player_id = ?').bind(me.id).first();
  if (!m) throw new Refusal(409, 'Tu n\'es plus dans cet équipage.');
  return m.crew;
}

/// Lit les messages après [after] et, s'il y a un [text], l'envoie d'abord.
async function chat(request, env, me) {
  const { after, text } = await readBody(request);
  const crew = await crewOf(env, me);
  if (text !== undefined) await post(env, me, crew, text);
  const [messages, blocked] = await env.DB.batch([
    env.DB.prepare(
      `SELECT x.id, p.name, x.text, x.at, x.player_id = ?1 AS me FROM crew_messages x JOIN players p ON p.id = x.player_id
       WHERE x.crew_id = ?2 AND x.id > ?3 AND ${SHOWN} ORDER BY x.id DESC LIMIT ${KEPT}`,
    ).bind(me.id, crew, Number.isInteger(after) && after > 0 ? after : 0),
    env.DB.prepare('SELECT p.name FROM crew_blocks b JOIN players p ON p.id = b.blocked_id WHERE b.player_id = ?').bind(me.id),
  ]);
  return json({
    messages: messages.results.reverse().map((m) => ({ ...m, me: !!m.me })),
    blocked: blocked.results.map((b) => b.name),
  });
}

async function post(env, me, crew, raw) {
  // Une seule ligne, sans caractères de contrôle.
  const text = typeof raw === 'string' ? raw.replace(/[\s\p{Cc}]+/gu, ' ').trim() : '';
  if (!text) throw new Refusal(400, 'Demande illisible.');
  if ([...text].length > MAX_TEXT) throw new Refusal(400, 'Message trop long.');
  const now = Date.now();
  const r = await env.DB.prepare(
    `INSERT INTO crew_messages (crew_id, player_id, text, at) SELECT ?1, ?2, ?3, ?4
     WHERE (SELECT COUNT(*) FROM crew_messages WHERE crew_id = ?1 AND player_id = ?2 AND at > ?4 - 60000) < ${PER_MINUTE}`,
  ).bind(crew, me.id, text, now).run();
  if (!r.meta.changes) throw new Refusal(429, 'Tu écris trop vite, attends un peu.');
  await env.DB.prepare(
    `DELETE FROM crew_messages WHERE crew_id = ?1 AND id <= (SELECT id FROM crew_messages WHERE crew_id = ?1 ORDER BY id DESC LIMIT 1 OFFSET ${KEPT})`,
  ).bind(crew).run();
}

async function report(request, env, me) {
  const { id } = await readBody(request);
  const crew = await crewOf(env, me);
  const m = Number.isInteger(id) && await env.DB.prepare(
    `SELECT x.player_id AS author, p.name, x.text, c.name AS crew FROM crew_messages x
     JOIN players p ON p.id = x.player_id JOIN crews c ON c.id = x.crew_id WHERE x.id = ? AND x.crew_id = ? AND x.player_id <> ?`,
  ).bind(id, crew, me.id).first();
  if (!m) throw new Refusal(404, 'Ce message n\'existe plus.');
  await fileReport(env, me, id, m.author, `[Signalement] ${me.name} signale ce message de ${m.name} (équipage ${m.crew}) : « ${m.text} »`);
  return json({ ok: true });
}

/// Range un signalement avec les messages « Nous écrire », au nom de [author]. [id] : ce qui est signalé.
export async function fileReport(env, me, id, author, message) {
  const now = Date.now();
  const { n } = await env.DB.prepare('SELECT COUNT(*) AS n FROM crew_reports WHERE reporter_id = ? AND at > ?').bind(me.id, now - DAY).first();
  if (n >= REPORTS_PER_DAY) throw new Refusal(429, 'Trop de signalements aujourd\'hui, réessaie demain.');
  // Signaler deux fois la même chose ne fait qu'une demande.
  const fresh = await env.DB.prepare('INSERT OR IGNORE INTO crew_reports (message_id, reporter_id, at) VALUES (?, ?, ?)').bind(id, me.id, now).run();
  if (fresh.meta.changes) {
    await env.DB.prepare('INSERT INTO requests (player_id, message, version, device, at) VALUES (?, ?, ?, ?, ?)')
      .bind(author, message, '', me.device, now).run();
  }
}

/// Bloquer un joueur ([on] : false pour le débloquer) : ses messages et ses signes ne me parviennent plus.
async function block(request, env, me) {
  const { name, on } = await readBody(request);
  const p = typeof name === 'string' && await env.DB.prepare('SELECT id FROM players WHERE name = ?').bind(name).first();
  if (!p || p.id === me.id) throw new Refusal(404, 'Aucun joueur ne porte ce pseudo.');
  await env.DB.prepare(on === false
    ? 'DELETE FROM crew_blocks WHERE player_id = ? AND blocked_id = ?'
    : 'INSERT OR IGNORE INTO crew_blocks (player_id, blocked_id) VALUES (?, ?)').bind(me.id, p.id).run();
  return json({ ok: true });
}

export const chatRoute = (at, request, env, me) => ({
  'POST /api/crew/chat': () => chat(request, env, me),
  'POST /api/crew/report': () => report(request, env, me),
  'POST /api/crew/block': () => block(request, env, me),
})[at];

/// Suppression d'un compte.
export const chatWipe = (env, me) => [
  env.DB.prepare('DELETE FROM crew_messages WHERE player_id = ?').bind(me.id),
  env.DB.prepare('DELETE FROM crew_blocks WHERE player_id = ? OR blocked_id = ?').bind(me.id, me.id),
  env.DB.prepare('DELETE FROM crew_reports WHERE reporter_id = ?').bind(me.id),
];
