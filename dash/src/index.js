// Serveur du tableau de bord : les données de Fishing Evolved, pour le seul administrateur.
// Chaque demande est vérifiée ici. RMTH n'y passe pas : la page parle directement à Supabase, qui vérifie lui-même.
import { googleUser } from '../../server/src/google.js';
import { json, readBody, Refusal } from '../../server/src/http.js';
import { checkName } from '../../server/src/names.js';

const DAY = 86_400_000;
const SLOT = 600_000; // 10 minutes, comme dans server/src/index.js
const SESSION = 90 * DAY;
const KEPT = 90 * DAY;
const MAX_GIFT = { gold: 9e15, scales: 1e9, pearls: 1e9, nacre: 1e6 };

async function sha256(text) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

const randomToken = () => [...crypto.getRandomValues(new Uint8Array(32))].map((b) => b.toString(16).padStart(2, '0')).join('');

async function login(request, env) {
  const body = await readBody(request);
  if (typeof body.secret !== 'string' || !/^\w{40,80}$/.test(body.secret)) throw new Refusal(400, 'Demande illisible.');
  const user = await googleUser(body.idToken, await sha256(body.secret), env);
  const ok = user && await env.DB.prepare('SELECT 1 FROM admins WHERE google_hash = ?').bind(await sha256(`google:${user}`)).first();
  if (!ok) throw new Refusal(403, 'Ce compte Google n\'a pas accès à Fishing Evolved ici.');
  const token = randomToken();
  await env.DB.batch([
    env.DB.prepare('DELETE FROM admin_sessions WHERE expires < ?').bind(Date.now()),
    env.DB.prepare('INSERT INTO admin_sessions (token_hash, expires) VALUES (?, ?)').bind(await sha256(token), Date.now() + SESSION),
  ]);
  return json({ token });
}

async function requireAdmin(request, env) {
  const m = /^Bearer (\w{40,100})$/.exec(request.headers.get('authorization') ?? '');
  const hash = m && await sha256(m[1]);
  const s = hash && await env.DB.prepare('SELECT 1 FROM admin_sessions WHERE token_hash = ? AND expires > ?').bind(hash, Date.now()).first();
  if (!s) throw new Refusal(401, 'Connecte-toi de nouveau.');
  return hash;
}

/// Tout ce que montre l'onglet Fishing Evolved. tz : décalage du téléphone en minutes, pour couper les jours chez lui.
async function fishing(url, env) {
  const now = Date.now();
  const tz = Math.max(-840, Math.min(840, Number(url.searchParams.get('tz')) || 0));
  const shift = tz * 60_000;
  await env.DB.prepare('DELETE FROM activity WHERE slot < ?').bind(Math.floor((now - KEPT) / SLOT)).run();
  const q = (sql, ...args) => env.DB.prepare(sql).bind(...args);
  const since = Math.floor((now - 30 * DAY) / SLOT);
  const [online, hours, days, created, players, scores, requests, gifts] = (await env.DB.batch([
    q('SELECT COUNT(DISTINCT player_id) AS n FROM activity WHERE slot >= ?', Math.floor(now / SLOT) - 1),
    q('SELECT slot / 6 AS h, COUNT(DISTINCT player_id) AS n FROM activity WHERE slot >= ? GROUP BY h', Math.floor((now - 2 * DAY) / SLOT)),
    q(`SELECT (slot * ${SLOT} + ?1) / ${DAY} AS d, COUNT(DISTINCT player_id) AS n FROM activity WHERE slot >= ?2 GROUP BY d`, shift, since),
    q(`SELECT (created_at + ?) / ${DAY} AS d, COUNT(*) AS n FROM players GROUP BY d`, shift),
    q(`SELECT p.id, p.name, p.created_at, p.tester, p.hidden, p.google_hash IS NOT NULL AS google,
         s.level, s.gold, s.ascensions, s.at AS saved_at, s.fmt, c.name AS crew,
         (SELECT MAX(slot) FROM activity a WHERE a.player_id = p.id) AS slot,
         COALESCE((SELECT device FROM activity a WHERE a.player_id = p.id ORDER BY slot DESC LIMIT 1), s.device) AS device
       FROM players p LEFT JOIN saves s ON s.player_id = p.id
       LEFT JOIN crew_members m ON m.player_id = p.id LEFT JOIN crews c ON c.id = m.crew_id
       ORDER BY COALESCE(slot * ${SLOT}, s.at, p.created_at) DESC LIMIT 500`),
    q('SELECT s.board, s.value, p.id, p.name, p.hidden FROM scores s JOIN players p ON p.id = s.player_id ORDER BY s.board, s.value DESC, s.at LIMIT 2000'),
    q(`SELECT r.id, r.message, r.version, r.device, r.at, r.status, p.name FROM requests r LEFT JOIN players p ON p.id = r.player_id
       ORDER BY r.status = 'done', r.at DESC LIMIT 200`),
    q(`SELECT g.*, p.name FROM gifts g JOIN players p ON p.id = g.player_id ORDER BY g.claimed_at IS NOT NULL, g.id DESC LIMIT 50`),
  ])).map((r) => r.results);
  return json({
    now,
    online: online[0].n,
    hours,
    days,
    created,
    players: players.map(({ slot, ...p }) => ({ ...p, seen_at: slot ? slot * SLOT : p.saved_at ?? p.created_at })),
    scores,
    requests,
    gifts,
  });
}

async function request_(request, env) {
  const b = await readBody(request);
  if (!Number.isInteger(b.id)) throw new Refusal(400, 'Demande illisible.');
  if (b.status === 'delete') await env.DB.prepare('DELETE FROM requests WHERE id = ?').bind(b.id).run();
  else if (['new', 'todo', 'done'].includes(b.status)) await env.DB.prepare('UPDATE requests SET status = ? WHERE id = ?').bind(b.status, b.id).run();
  else throw new Refusal(400, 'Demande illisible.');
  return json({ ok: true });
}

async function player(request, env) {
  const b = await readBody(request);
  if (typeof b.id !== 'string') throw new Refusal(400, 'Demande illisible.');
  if (b.action === 'hide' || b.action === 'show') {
    await env.DB.prepare('UPDATE players SET hidden = ? WHERE id = ?').bind(b.action === 'hide' ? 1 : 0, b.id).run();
  } else if (b.action === 'rename') {
    const { name, key, error } = checkName(b.name);
    if (error) throw new Refusal(400, error);
    try {
      await env.DB.prepare('UPDATE players SET name = ?, name_key = ? WHERE id = ?').bind(name, key, b.id).run();
    } catch (e) {
      if (/UNIQUE/.test(String(e))) throw new Refusal(409, 'Ce pseudo est déjà pris.');
      throw e;
    }
  } else throw new Refusal(400, 'Demande illisible.');
  return json({ ok: true });
}

/// Des ressources à dépenser et/ou un message, pour un joueur ou pour tous. Il les reçoit à sa prochaine visite sur l'accueil.
async function gift(request, env) {
  const b = await readBody(request);
  if (b.cancel !== undefined) {
    const r = await env.DB.prepare('DELETE FROM gifts WHERE id = ? AND claimed_at IS NULL').bind(Number(b.cancel)).run();
    if (!r.meta.changes) throw new Refusal(409, 'Trop tard, il a déjà été reçu.');
    return json({ ok: true });
  }
  const amounts = Object.entries(MAX_GIFT).map(([k, max]) => {
    const v = b[k] ?? 0;
    if (!Number.isInteger(v) || v < 0 || v > max) throw new Refusal(400, 'Quantité impossible.');
    return v;
  });
  const message = typeof b.message === 'string' ? b.message.trim().slice(0, 300) : '';
  if (!message && !amounts.some(Boolean)) throw new Refusal(400, 'Rien à envoyer.');
  if (typeof b.id !== 'string' && b.everyone !== true) throw new Refusal(400, 'Demande illisible.');
  // Une ligne par joueur : chacun le reçoit une fois. Ceux qui s'inscrivent après ne l'ont pas.
  const to = b.everyone === true ? ['', []] : [' WHERE id = ?', [b.id]];
  const r = await env.DB.prepare(`INSERT INTO gifts (player_id, gold, scales, pearls, nacre, message, at) SELECT id, ?, ?, ?, ?, ?, ? FROM players${to[0]}`)
    .bind(...amounts, message, Date.now(), ...to[1]).run();
  if (!r.meta.changes) throw new Refusal(404, 'Joueur introuvable.');
  return json({ ok: true }, 201);
}

async function route(request, env) {
  const url = new URL(request.url);
  const at = `${request.method} ${url.pathname}`;
  if (at === 'POST /api/login') return login(request, env);
  const session = await requireAdmin(request, env);
  if (at === 'GET /api/fishing') return fishing(url, env);
  if (at === 'POST /api/fishing/request') return request_(request, env);
  if (at === 'POST /api/fishing/player') return player(request, env);
  if (at === 'POST /api/fishing/gift') return gift(request, env);
  if (at === 'POST /api/logout') {
    await env.DB.prepare('DELETE FROM admin_sessions WHERE token_hash = ?').bind(session).run();
    return json({ ok: true });
  }
  throw new Refusal(404, 'Adresse inconnue.');
}

export async function answer(request, env) {
  try {
    return await route(request, env);
  } catch (e) {
    if (e instanceof Refusal) return json({ error: e.message, ...e.extra }, e.status);
    console.error(e);
    return json({ error: 'Le serveur a un souci, réessaie plus tard.' }, 500);
  }
}
