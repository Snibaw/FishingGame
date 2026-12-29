import { forgetAll, forgetPlayer } from './cache.js';
import { joinCoop, refuse } from './coop.js';
import { claimFirsts, readFirsts } from './firsts.js';
import { crewRoute, crewWipe, writeProfile, readProfile, readLink, readFlag } from './crews.js';
import { googleUrl, googleUser } from './google.js';
import { json, readBody, Refusal } from './http.js';
import { localized } from './messages.js';
import { checkName } from './names.js';
import { notifyGifts, pushRoute } from './push.js';

/// Plafond sûr pour les grands nombres en flottant (D1 REAL : jusqu'à ~1,8e308).
const MAX_BIG = 1e300;
/// Classements pouvant dépasser int64 (9e18) : stockés en REAL dans D1 et accompagnés d'un score log10.
const LOG_BOARDS = new Set(['rank_gold', 'rank_dive']);

/// Classements et valeur la plus haute acceptée : au-delà, c'est forcément une triche ou une erreur.
const BOARDS = {
  rank_gold: MAX_BIG,
  rank_depth: 100000,
  rank_dive: MAX_BIG,
  rank_species: 100000,
  rank_size: 10000000,
  rank_combo_v2: 100000,
  ascension: 100000,
  rank_level: 1000000,
  rank_boss: 1000,
  rank_gauntlet_v2: 1000,
  rank_worlds: 8,
  rank_bubble: 1000000,
};

const DOWN = 'Le serveur a un problème, mais ça revient bientôt ! Tu peux continuer à jouer.';
const MAX_TOWN = 8000;
const MAX_NEW_PLAYERS_PER_DAY = 500;
const TOP = 25;
const MAX_REQUESTS_PER_DAY = 100;
const KEPT_OLD_SAVES = 10;
const DAY = 86_400_000;

// Ni 0/O, ni 1/I/L : le code se recopie à la main sans erreur.
const CODE_LETTERS = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

async function sha256(text) {
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function randomText(letters, length) {
  // Tirage sans biais : les octets au-dessus du dernier multiple entier sont relancés.
  const limit = 256 - (256 % letters.length);
  let out = '';
  while (out.length < length) {
    for (const b of crypto.getRandomValues(new Uint8Array(length * 2))) {
      if (b < limit && out.length < length) out += letters[b % letters.length];
    }
  }
  return out;
}

/// Code secret : 16 caractères au hasard (près de 80 bits), donc impossible à deviner.
const newCode = () => randomText(CODE_LETTERS, 16).match(/.{4}/g).join('-');
const cleanCode = (raw) => (typeof raw === 'string' ? raw.toUpperCase().replace(/[^0-9A-Z]/g, '') : '');

const deviceOf = (body) => (typeof body.device === 'string' && body.device.trim() ? body.device.trim().slice(0, 30) : 'Appareil');

const isWhole = (v, max) => typeof v === 'number' && Number.isFinite(v) && Number.isInteger(v) && v >= 0 && v <= max;
const isAmount = (v, max = MAX_BIG) => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= max;
/// Score logarithmique entier (floor(log10(v) * 1000)) pour tout classement limité à int64 (ex. Google Play).
export const logScore = (v) => (isAmount(v) && v > 0 ? Math.floor(Math.log10(Math.max(1, v)) * 1000) : 0);

async function sessionOf(request, env) {
  const m = /^Bearer (\w{20,100})$/.exec(request.headers.get('authorization') ?? '');
  if (!m) return null;
  return env.DB.prepare(
    `SELECT s.token_hash AS tokenHash, s.device, p.id, p.name, p.google_hash IS NOT NULL AS google, p.tester, p.banned, p.no_firsts AS noFirsts FROM sessions s JOIN players p ON p.id = s.player_id WHERE s.token_hash = ?`,
  ).bind(await sha256(m[1])).first();
}

/// Présence pour le tableau de bord : une ligne par joueur et par tranche de 10 minutes. Ne gêne jamais le jeu.
const noted = new Set();
async function seen(env, me) {
  const slot = Math.floor(Date.now() / 600_000), key = `${slot} ${me.id} ${me.device}`;
  if (noted.has(key)) return;
  try {
    await env.DB.prepare('INSERT OR IGNORE INTO activity (slot, player_id, device) VALUES (?, ?, ?)')
      .bind(slot, me.id, me.device).run();
    if (noted.size >= 5000) noted.clear();
    noted.add(key);
  } catch (e) {
    console.error(e);
  }
}

/// « Nous écrire » : la demande arrive sur le tableau de bord, avec ou sans compte.
async function sendRequest(request, env, me) {
  const b = await readBody(request);
  const message = typeof b.message === 'string' ? b.message.trim() : '';
  // Les rapports de plantage du jeu (lib/state/crash_report.dart) sont bien plus longs qu'un message écrit à la main.
  const max = message.startsWith('[Plantage automatique]') ? 8000 : 2000;
  if (!message || message.length > max) throw new Refusal(400, 'Demande illisible.');
  const now = Date.now();
  const { n } = await env.DB.prepare('SELECT COUNT(*) AS n FROM requests WHERE at > ?').bind(now - DAY).first();
  if (n >= MAX_REQUESTS_PER_DAY) throw new Refusal(429, 'Trop de messages aujourd\'hui, réessaie demain.');
  await env.DB.prepare('INSERT INTO requests (player_id, message, version, device, at) VALUES (?, ?, ?, ?, ?)')
    .bind(me?.id ?? null, message, String(b.version ?? '').slice(0, 30), me?.device ?? deviceOf(b), now).run();
  return json({ ok: true }, 201);
}

/// Les cadeaux qui attendent, réservés dans la même écriture : un seul appareil les reçoit. Il les redemande tant
/// qu'il n'a pas confirmé les avoir affichés (POST /api/gifts/seen). Un jeu plus ancien ne confirme rien : pour lui,
/// pris vaut reçu. Un appareil déconnecté depuis ne garde rien, et un message sans cadeau va au premier qui le demande.
/// « messages » : la partie du jeu n'est pas à jour en ligne, il ne prend que les messages sans cadeau.
async function claimGifts(request, env, me) {
  const { ack, messages } = await readBody(request);
  const empty = 'gold + scales + pearls + nacre = 0';
  const fields = 'RETURNING id, gold, scales, pearls, nacre, message';
  const { results } = await (ack
    ? env.DB.prepare(`UPDATE gifts SET taken_by = ?1 WHERE player_id = ?2 AND claimed_at IS NULL
      AND (taken_by IS NULL OR taken_by = ?1 OR ${empty} OR taken_by NOT IN (SELECT token_hash FROM sessions))
      ${messages === true ? `AND ${empty}` : ''} ${fields}`)
      .bind(me.tokenHash, me.id)
    : env.DB.prepare(`UPDATE gifts SET claimed_at = ? WHERE player_id = ? AND claimed_at IS NULL AND taken_by IS NULL ${fields}`)
      .bind(Date.now(), me.id)).all();
  return json({ gifts: results.sort((a, b) => a.id - b.id) });
}

async function seenGifts(request, env, me) {
  const { ids } = await readBody(request);
  if (!Array.isArray(ids) || ids.length > 200 || !ids.every((i) => isWhole(i, 1e12))) throw new Refusal(400, 'Demande illisible.');
  if (ids.length) {
    await env.DB.prepare(`UPDATE gifts SET claimed_at = ? WHERE player_id = ? AND claimed_at IS NULL AND id IN (${ids.map(() => '?')})`)
      .bind(Date.now(), me.id, ...ids).run();
  }
  return json({ ok: true });
}

async function openSession(env, playerId, device) {
  const token = randomText('abcdefghijkmnpqrstuvwxyz23456789', 40);
  return { token, insert: env.DB.prepare('INSERT INTO sessions (token_hash, player_id, device, created_at) VALUES (?, ?, ?, ?)')
    .bind(await sha256(token), playerId, device, Date.now()) };
}

const register = async (request, env) => createPlayer(await readBody(request), null, env);

async function createPlayer(body, googleHash, env) {
  const { name, key, error } = checkName(body.name);
  if (error) throw new Refusal(400, error);
  const { n } = await env.DB.prepare('SELECT COUNT(*) AS n FROM players WHERE created_at > ?').bind(Date.now() - DAY).first();
  if (n >= MAX_NEW_PLAYERS_PER_DAY) throw new Refusal(429, 'Trop de nouveaux comptes aujourd\'hui, réessaie demain.');
  const id = crypto.randomUUID();
  const code = newCode();
  const session = await openSession(env, id, deviceOf(body));
  try {
    await env.DB.batch([
      env.DB.prepare('INSERT INTO players (id, name, name_key, code_hash, created_at, google_hash) VALUES (?, ?, ?, ?, ?, ?)')
        .bind(id, name, key, await sha256(cleanCode(code)), Date.now(), googleHash),
      session.insert,
    ]);
  } catch (e) {
    if (/google_hash/.test(String(e))) throw new Refusal(409, 'Ce compte Google a déjà une partie. Recommence la connexion.');
    if (/UNIQUE/.test(String(e))) throw new Refusal(409, 'Ce pseudo est déjà pris.');
    throw e;
  }
  return json({ id, name, code, token: session.token, google: googleHash !== null }, 201);
}

async function login(request, env) {
  const body = await readBody(request);
  const code = cleanCode(body.code);
  const p = code.length === 16
    ? await env.DB.prepare('SELECT id, name, google_hash IS NOT NULL AS google FROM players WHERE code_hash = ?').bind(await sha256(code)).first()
    : null;
  if (!p) throw new Refusal(404, 'Ce code ne correspond à aucun compte.');
  return enter(p, body, env);
}

async function enter(p, body, env) {
  const session = await openSession(env, p.id, deviceOf(body));
  await session.insert.run();
  return json({ id: p.id, name: p.name, token: session.token, google: !!p.google });
}

/// Envoie le joueur chez Google. Il en revient sur /connexion (web/connexion.html).
function goToGoogle(url, env) {
  const nonce = url.searchParams.get('nonce') ?? '';
  const state = url.searchParams.get('state') ?? '';
  if (!env.GOOGLE_CLIENT_ID) throw new Refusal(503, 'La connexion Google n\'est pas encore ouverte.');
  if (!/^[0-9a-f]{64}$/.test(nonce) || !/^(app|web)-\w{16,40}$/.test(state)) throw new Refusal(400, 'Demande illisible.');
  return new Response(null, { status: 302, headers: { location: googleUrl(env.GOOGLE_CLIENT_ID, url.origin, nonce, state), 'cache-control': 'no-store' } });
}

/// Retour de Google. Appareil déjà connecté : relie son compte. Sinon : retrouve le compte, ou en crée un si un pseudo est donné.
async function google(request, env, me) {
  const body = await readBody(request);
  if (typeof body.secret !== 'string' || !/^\w{40,80}$/.test(body.secret)) throw new Refusal(400, 'Demande illisible.');
  const user = await googleUser(body.idToken, await sha256(body.secret), env);
  if (!user) throw new Refusal(403, 'Google n\'a pas confirmé la connexion. Réessaie.');
  const hash = await sha256(`google:${user}`);
  if (me) {
    try {
      await env.DB.prepare('UPDATE players SET google_hash = ? WHERE id = ?').bind(hash, me.id).run();
    } catch (e) {
      if (/UNIQUE/.test(String(e))) throw new Refusal(409, 'Ce compte Google est déjà relié à un autre pseudo.');
      throw e;
    }
    return json({ name: me.name, google: true });
  }
  const p = await env.DB.prepare('SELECT id, name, 1 AS google FROM players WHERE google_hash = ?').bind(hash).first();
  if (p) return enter(p, body, env);
  return body.name === undefined ? json({ unknown: true }) : createPlayer(body, hash, env);
}

async function unlinkGoogle(env, me) {
  await env.DB.prepare('UPDATE players SET google_hash = NULL WHERE id = ?').bind(me.id).run();
  return json({ google: false });
}

/// Un nouveau code secret : l'ancien ne marche plus. Les appareils déjà connectés le restent.
async function renewCode(env, me) {
  const code = newCode();
  await env.DB.prepare('UPDATE players SET code_hash = ? WHERE id = ?').bind(await sha256(cleanCode(code)), me.id).run();
  return json({ code });
}

async function rename(request, env, me) {
  const { name, key, error } = checkName((await readBody(request)).name);
  if (error) throw new Refusal(400, error);
  try {
    await env.DB.prepare('UPDATE players SET name = ?, name_key = ? WHERE id = ?').bind(name, key, me.id).run();
    forgetAll();
  } catch (e) {
    if (/UNIQUE/.test(String(e))) throw new Refusal(409, 'Ce pseudo est déjà pris.');
    throw e;
  }
  return json({ name });
}

async function logout(env, me) {
  await env.DB.batch([
    env.DB.prepare('DELETE FROM push_devices WHERE session = ?').bind(me.tokenHash),
    env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(me.tokenHash),
  ]);
  return json({ ok: true });
}

/// Efface tout, sans copie. Écrit table par table, sans compter sur les suppressions en cascade.
async function deleteAccount(env, me) {
  await env.DB.batch([
    ...crewWipe(env, me),
    ...['push_devices', 'activity', 'requests', 'gifts', 'flags_seen', 'profiles', 'towns', 'scores', 'weekly_scores', 'crew_requests', 'firsts', 'old_saves', 'saves', 'sessions'].map((t) => env.DB.prepare(`DELETE FROM ${t} WHERE player_id = ?`).bind(me.id)),
    env.DB.prepare('DELETE FROM players WHERE id = ?').bind(me.id),
  ]);
  forgetAll();
  return json({ ok: true });
}

/// La partie en ligne, sans son contenu si l'appareil a déjà cette version.
async function readSave(url, env, me) {
  const since = Number(url.searchParams.get('since') ?? -1);
  // bubbles : le compte du classement, jamais moins que ce que le serveur connaît (une ligne de plus lue).
  const s = await env.DB.prepare(`SELECT rev, fmt, at, device, level, gold, ascensions, push,
    (SELECT value FROM scores WHERE board = 'rank_bubble' AND player_id = saves.player_id) AS bubbles FROM saves WHERE player_id = ?`).bind(me.id).first();
  const who = { name: me.name, google: !!me.google, ...(me.tester ? { tester: true } : {}), ...(me.noFirsts ? { champion: true } : {}), ...(s?.bubbles ? { bubbles: s.bubbles } : {}) };
  if (!s) return json({ rev: 0, ...who });
  if (s.rev === since) return json({ rev: s.rev, ...who });
  // Lue ensemble : le contenu et ses informations viennent toujours du même envoi.
  const full = await env.DB.prepare('SELECT rev, fmt, at, device, level, gold, ascensions, push, data FROM saves WHERE player_id = ?').bind(me.id).first();
  return json({ ...full, ...who });
}

async function writeSave(request, env, me) {
  const b = await readBody(request);
  if (!isWhole(b.base, 1e12) || !isWhole(b.fmt, 1e6) || !isWhole(b.level, 1e6) || !isAmount(b.gold, MAX_BIG) || !isWhole(b.ascensions, 1e5)) {
    throw new Refusal(400, 'Partie illisible.');
  }
  if (typeof b.data !== 'string' || !/^\w{8,40}$/.test(b.push ?? '')) throw new Refusal(400, 'Partie illisible.');
  try {
    const d = JSON.parse(b.data);
    if (typeof d?.xp !== 'number' || typeof d?.bestiary !== 'object') throw new Error();
  } catch {
    throw new Refusal(400, 'Partie illisible.');
  }
  const now = Date.now();
  const rev = b.base + 1;
  let written;
  if (b.base === 0) {
    const r = await env.DB.prepare(
      `INSERT INTO saves (player_id, rev, fmt, at, device, level, gold, ascensions, push, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (player_id) DO NOTHING`,
    ).bind(me.id, rev, b.fmt, now, me.device, b.level, b.gold, b.ascensions, b.push, b.data).run();
    written = r.meta.changes > 0;
  } else {
    // Tout ou rien : l'ancienne partie est mise de côté, puis remplacée seulement si personne n'a écrit entre-temps
    // et si elle ne vient pas d'une version du jeu plus récente.
    const [, r] = await env.DB.batch([
      env.DB.prepare(
        `INSERT OR IGNORE INTO old_saves SELECT * FROM saves
         WHERE player_id = ?1 AND rev = ?2 AND fmt <= ?3 AND (at / ${DAY} <> ?4 / ${DAY} OR device <> ?5)`,
      ).bind(me.id, b.base, b.fmt, now, me.device),
      env.DB.prepare(
        `UPDATE saves SET rev = ?, fmt = ?, at = ?, device = ?, level = ?, gold = ?, ascensions = ?, push = ?, data = ?
         WHERE player_id = ? AND rev = ? AND fmt <= ?`,
      ).bind(rev, b.fmt, now, me.device, b.level, b.gold, b.ascensions, b.push, b.data, me.id, b.base, b.fmt),
      env.DB.prepare(
        `DELETE FROM old_saves WHERE player_id = ?1 AND rev NOT IN
         (SELECT rev FROM old_saves WHERE player_id = ?1 ORDER BY rev DESC LIMIT ${KEPT_OLD_SAVES})`,
      ).bind(me.id),
    ]);
    written = r.meta.changes > 0;
  }
  if (!written) {
    const s = await env.DB.prepare('SELECT rev, fmt, push FROM saves WHERE player_id = ?').bind(me.id).first();
    if (s && s.fmt > b.fmt) throw new Refusal(426, 'Mets le jeu à jour pour continuer la sauvegarde en ligne.');
    throw new Refusal(409, 'La partie en ligne a changé entre-temps.', { rev: s?.rev ?? 0, push: s?.push ?? '' });
  }
  await writeScores(env, me.id, b.scores, now);
  await writeTown(env, me.id, b.town, now);
  await writeProfile(env, me.id, b.profile, now);
  // Son allure a changé : ses équipiers la verront sans attendre.
  if (b.profile) forgetPlayer(me.id);
  // « firsts » absent de la réponse : le jeu les renverra.
  const firsts = b.firsts === undefined ? undefined : await claimFirsts(env, me, b.firsts, b.ascensions).catch((e) => void console.error(e));
  return json({ rev, at: now, firsts });
}

/// Un record ne descend jamais ; une valeur impossible est ignorée.
async function writeScores(env, playerId, scores, now) {
  if (scores === null || typeof scores !== 'object') return;
  const writes = Object.entries(BOARDS)
    .filter(([board, max]) => (LOG_BOARDS.has(board) ? isAmount(scores[board], max) : isWhole(scores[board], max)) && scores[board] > 0)
    .map(([board]) =>
      env.DB.prepare(
        `INSERT INTO scores (board, player_id, value, at) VALUES (?, ?, ?, ?)
         ON CONFLICT (board, player_id) DO UPDATE SET value = excluded.value, at = excluded.at WHERE excluded.value > scores.value`,
      ).bind(board, playerId, scores[board], now));
  if (writes.length) await env.DB.batch(writes);
}

/// Le port montré aux visiteurs. null : fermé. Absent (ancienne version du jeu) : rien ne change.
async function writeTown(env, playerId, town, now) {
  if (town === null) return env.DB.prepare('DELETE FROM towns WHERE player_id = ?').bind(playerId).run();
  if (typeof town !== 'object' || Array.isArray(town)) return;
  const data = JSON.stringify(town);
  if (data.length > MAX_TOWN) return;
  await env.DB.prepare(
    'INSERT INTO towns (player_id, at, data) VALUES (?, ?, ?) ON CONFLICT (player_id) DO UPDATE SET at = excluded.at, data = excluded.data WHERE towns.data <> excluded.data',
  ).bind(playerId, now, data).run();
}

/// Visite : le port d'un joueur, retrouvé par son pseudo.
async function readTown(url, env) {
  const { key } = checkName(url.searchParams.get('name'));
  const t = key && await env.DB.prepare(
    'SELECT p.name, t.data FROM towns t JOIN players p ON p.id = t.player_id WHERE p.name_key = ? AND p.banned = 0',
  ).bind(key).first();
  if (!t) throw new Refusal(404, 'Ce port n\'est pas ouvert aux visites.');
  return json({ name: t.name, town: JSON.parse(t.data) });
}

/// Tous les classements d'un coup : les 25 premiers, et le rang du joueur s'il est plus loin.
async function boards(env, me) {
  const keys = Object.keys(BOARDS);
  const lists = await env.DB.batch(keys.map((k) =>
    env.DB.prepare(
      `SELECT p.id, p.name, s.value, f.look FROM scores s JOIN players p ON p.id = s.player_id LEFT JOIN profiles f ON f.player_id = p.id
       WHERE s.board = ? AND p.hidden = 0 AND p.banned = 0 ORDER BY s.value DESC, s.at LIMIT ${TOP}`,
    ).bind(k)));
  const out = {};
  keys.forEach((k, i) => {
    const isLog = LOG_BOARDS.has(k);
    // look : le bateau et le marin qu'il montre, pour son portrait.
    out[k] = {
      rows: lists[i].results.map((r) => ({
        name: r.name,
        value: r.value,
        ...(isLog && { logValue: logScore(r.value) }),
        me: r.id === me?.id,
        ...(r.look && { look: JSON.parse(r.look) }),
      })),
      rank: 0,
    };
  });
  const far = me ? keys.filter((k) => out[k].rows.length === TOP && !out[k].rows.some((r) => r.me)) : [];
  if (far.length) {
    const ranks = await env.DB.batch(far.map((k) =>
      env.DB.prepare(
        `SELECT (SELECT COUNT(*) FROM scores o JOIN players q ON q.id = o.player_id WHERE o.board = s.board AND o.value > s.value AND q.hidden = 0 AND q.banned = 0) + 1 AS rank
         FROM scores s WHERE s.board = ? AND s.player_id = ?`,
      ).bind(k, me.id)));
    far.forEach((k, i) => {
      out[k].rank = ranks[i].results[0]?.rank ?? 0;
    });
  }
  return json({ boards: out, firsts: await readFirsts(env, me) });
}

/// Qui peut déplacer les personnages sur les bateaux : le compte de l'administrateur, relié à Google.
const isAdmin = async (env, me) => !!me && !!(await env.DB.prepare(
  'SELECT 1 FROM players p JOIN admins a ON a.google_hash = p.google_hash WHERE p.id = ?').bind(me.id).first());

/// Les places choisies sur les bateaux, les mêmes pour tous les joueurs.
async function readPlaces(env, me) {
  const { results } = await env.DB.prepare('SELECT boat, seats FROM places').all();
  return json({ places: Object.fromEntries(results.map((r) => [r.boat, JSON.parse(r.seats)])), editor: await isAdmin(env, me) });
}

/// Quatre places [x, y] ou vides ; toutes vides, le bateau reprend les siennes d'origine.
async function writePlaces(request, env, me) {
  if (!await isAdmin(env, me)) throw new Refusal(403, 'Réservé à l\'administrateur.');
  const { boat, seats } = await readBody(request);
  const coord = (v) => Number.isInteger(v) && v >= -300 && v <= 1500;
  const seat = (s) => s === null || (Array.isArray(s) && s.length === 2 && s.every(coord));
  if (typeof boat !== 'string' || !/^[a-zA-Z]{2,30}$/.test(boat) || !Array.isArray(seats) || seats.length !== 4 || !seats.every(seat)) {
    throw new Refusal(400, 'Demande illisible.');
  }
  if (seats.every((s) => s === null)) await env.DB.prepare('DELETE FROM places WHERE boat = ?').bind(boat).run();
  else {
    await env.DB.prepare('INSERT INTO places (boat, seats, at) VALUES (?, ?, ?) ON CONFLICT (boat) DO UPDATE SET seats = excluded.seats, at = excluded.at')
      .bind(boat, JSON.stringify(seats), Date.now()).run();
  }
  return json({ ok: true });
}

const currentWeek = () => Math.floor((Date.now() + 3 * 86400_000) / (7 * 86400_000));

async function submitWeekly(request, env, me) {
  const { score } = await readBody(request);
  const s = Math.floor(Number(score));
  if (!Number.isFinite(s) || s < 0 || s > 500000) throw new Refusal(400, 'Score invalide.');
  const week = currentWeek();
  await env.DB.prepare(
    `INSERT INTO weekly_scores (week, player_id, score, at) VALUES (?, ?, ?, ?)
     ON CONFLICT (week, player_id) DO UPDATE SET score = MAX(score, excluded.score), at = CASE WHEN excluded.score > score THEN excluded.at ELSE at END`,
  ).bind(week, me.id, s, Date.now()).run();
  return json({ ok: true, week });
}

async function readWeekly(env, me) {
  const week = currentWeek();
  const topRes = await env.DB.prepare(
    `SELECT p.id, p.name, w.score FROM weekly_scores w JOIN players p ON p.id = w.player_id
     WHERE w.week = ? AND p.banned = 0 AND p.hidden = 0 ORDER BY w.score DESC, w.at ASC LIMIT 25`,
  ).bind(week).all();
  const top = topRes.results.map((r) => ({ name: r.name, score: r.score, me: me ? r.id === me.id : false }));
  let mine = null;
  let crew = [];
  if (me) {
    const myRow = await env.DB.prepare('SELECT score, at FROM weekly_scores WHERE week = ? AND player_id = ?').bind(week, me.id).first();
    if (myRow) {
      const ahead = await env.DB.prepare(
        `SELECT COUNT(*) AS n FROM weekly_scores w JOIN players p ON p.id = w.player_id
         WHERE w.week = ? AND p.banned = 0 AND p.hidden = 0 AND (w.score > ? OR (w.score = ? AND w.at < ?))`,
      ).bind(week, myRow.score, myRow.score, myRow.at).first('n');
      mine = { rank: (ahead ?? 0) + 1, score: myRow.score };
    }
    const cm = await env.DB.prepare('SELECT crew_id FROM crew_members WHERE player_id = ?').bind(me.id).first();
    if (cm) {
      const cRes = await env.DB.prepare(
        `SELECT p.id, p.name, w.score FROM crew_members m JOIN players p ON p.id = m.player_id
         JOIN weekly_scores w ON w.player_id = p.id AND w.week = ?
         WHERE m.crew_id = ? AND p.banned = 0 ORDER BY w.score DESC, w.at ASC`,
      ).bind(week, cm.crew_id).all();
      crew = cRes.results.map((r) => ({ name: r.name, score: r.score, me: r.id === me.id }));
    }
  }
  return json({ week, top, crew, me: mine });
}

async function route(request, env) {
  const url = new URL(request.url);
  const at = `${request.method} ${url.pathname}`;
  if (at === 'POST /api/register') return register(request, env);
  if (at === 'POST /api/login') return login(request, env);
  if (at === 'GET /api/google') return goToGoogle(url, env);
  if (at === 'GET /api/coop') {
    if (!env.ROOMS) throw new Refusal(503, 'Le mode coop n\'est pas encore ouvert.');
    // Base en panne : le jeu reçoit l'explication au lieu d'une liaison qui échoue sans rien dire.
    return joinCoop(request, env).catch((e) => {
      console.error(e);
      return refuse(request, DOWN);
    });
  }
  if (at === 'GET /api/invite') return readLink(url, env);
  if (at === 'GET /api/flag') return readFlag(url, env);
  if (at === 'GET /api/demenagement') {
    const row = await env.DB.prepare("SELECT valeur FROM reglages WHERE cle = 'demenagement'").first();
    return json({ actif: row?.valeur === '1' });
  }
  if (at === 'POST /api/gifts/notify') return notifyGifts(env);
  const me = await sessionOf(request, env);
  // Le rattrapage des notifications part tout seul, jeu fermé : il ne compte pas comme une présence.
  if (me && at !== 'POST /api/push/missed') await seen(env, me);
  // Banni : aucune interaction avec le serveur (hors déconnexion / suppression) pour préserver le quota.
  if (me?.banned && at !== 'POST /api/logout' && at !== 'DELETE /api/account') {
    throw new Refusal(403, 'Le capitaine t\'a débarqué : ce compte ne peut plus communiquer avec le serveur.');
  }
  if (at === 'POST /api/request') return sendRequest(request, env, me);
  if (at === 'POST /api/google') return google(request, env, me);
  if (at === 'GET /api/boards') return boards(env, me);
  if (at === 'GET /api/weekly') return readWeekly(env, me);
  if (at === 'GET /api/places') return readPlaces(env, me);
  if (at === 'PUT /api/places') return writePlaces(request, env, me);
  if (at === 'GET /api/town') return readTown(url, env);
  if (at === 'GET /api/profile') return readProfile(url, env);
  const mine = {
    'POST /api/weekly': () => submitWeekly(request, env, me),
    'POST /api/gifts/claim': () => claimGifts(request, env, me),
    'POST /api/gifts/seen': () => seenGifts(request, env, me),
    'POST /api/rename': () => rename(request, env, me),
    'DELETE /api/google': () => unlinkGoogle(env, me),
    'POST /api/code': () => renewCode(env, me),
    'POST /api/logout': () => logout(env, me),
    'DELETE /api/account': () => deleteAccount(env, me),
    'GET /api/save': () => readSave(url, env, me),
    'PUT /api/save': () => writeSave(request, env, me),
  }[at] ?? crewRoute(at, request, env, me) ?? pushRoute(at, request, env, me);
  if (!mine) throw new Refusal(404, 'Adresse inconnue.');
  if (!me) throw new Refusal(401, 'Appareil déconnecté : entre à nouveau ton code.');
  return mine();
}

export async function answer(request, env) {
  try {
    return await route(request, env);
  } catch (e) {
    if (e instanceof Refusal) return json({ error: localized(e.message, request), ...e.extra }, e.status);
    console.error(e);
    // Le plus souvent : la limite quotidienne de Cloudflare est atteinte, et la base refuse tout jusqu'à minuit UTC.
    return json({ error: localized(DOWN, request) }, 503);
  }
}
