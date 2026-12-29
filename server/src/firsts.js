/// Les « premiers du jeu » : le premier joueur à réussir un exploit (liste : lib/data/firsts.dart). Le jeu envoie ce que
/// le joueur a réussi avec sa partie, le serveur note le premier arrivé, une fois. Un banni ou un joueur retiré des
/// classements ne s'affiche plus, et sa place redevient libre.
import { forget, remember } from './cache.js';
import { settleWars } from './war.js';

const LIFE = 5 * 60_000;
const MAX_KEYS = 400;
const MAX_PER_PLAYER = 10;
/// « bubble », « asc30 », « fish:sardine »… Les premiers d'équipage (war…) ne viennent que du serveur.
const KEY = /^(?!war)[a-z0-9]{2,30}(:[a-z0-9_]{1,40})?$/;
/// Une place est libre tant que personne de visible ne la tient.
const FREE = 'NOT EXISTS (SELECT 1 FROM firsts f JOIN players p ON p.id = f.player_id WHERE f.key = ?1 AND p.banned = 0 AND p.hidden = 0)';

const SNIBAW_ONLY = new Set(['bestiary', 'collection', 'success']);

/// Note les exploits envoyés. Renvoie ceux que ce joueur vient de décrocher, pour le lui annoncer.
export async function claimFirsts(env, me, sent, ascensions) {
  if (!Array.isArray(sent) || !sent.length || me.banned) return [];
  const may = await env.DB.prepare('SELECT name_key FROM players WHERE id = ? AND no_firsts = 0 AND hidden = 0 AND banned = 0').bind(me.id).first();
  if (!may) return [];
  const isSnibaw = may.name_key === 'snibaw';
  const keys = [...new Set(sent)]
    .filter((k) => typeof k === 'string' && KEY.test(k) && !(Number(/^asc(\d+)$/.exec(k)?.[1] ?? 0) > ascensions) && (!isSnibaw || SNIBAW_ONLY.has(k)))
    .slice(0, MAX_KEYS);
  if (!keys.length) return [];
  const now = Date.now();
  const written = await env.DB.batch(keys.map((k) => {
    const isSpecies = k.includes(':');
    const scope = isSpecies ? "key LIKE '%:%'" : "key NOT LIKE '%:%'";
    return env.DB.prepare(
      `INSERT OR IGNORE INTO firsts (key, player_id, at)
       SELECT ?1, ?2, ?3 WHERE ${FREE} AND (SELECT COUNT(*) FROM firsts WHERE player_id = ?2 AND ${scope}) < ?4`,
    ).bind(k, me.id, now, MAX_PER_PLAYER);
  }));
  const won = keys.filter((_, i) => written[i].meta.changes > 0);
  if (won.length) forget('premiers');
  return won;
}

/// L'Abordage : le premier équipage à gagner une semaine, puis à en gagner dix. Plusieurs la même semaine : les points
/// départagent. Toute l'équipe qui a joué cette semaine-là est nommée.
async function claimWarFirsts(env) {
  const { results } = await env.DB.prepare("SELECT DISTINCT key FROM firsts WHERE key IN ('war1', 'war10')").all();
  const missing = [['war1', 1], ['war10', 10]].filter(([k]) => !results.some((r) => r.key === k));
  if (!missing.length) return;
  // Toutes les semaines finies sont jugées avant de départager, même celles que personne n'a rouvertes.
  await settleWars(env);
  for (const [key, wins] of missing) {
    const best = await env.DB.prepare(
      `SELECT crew_id AS crew, week FROM (SELECT crew_id, week, score, ROW_NUMBER() OVER (PARTITION BY crew_id ORDER BY week) AS n
       FROM wars WHERE won = 1) WHERE n = ? ORDER BY week, score DESC LIMIT 1`,
    ).bind(wins).first();
    if (!best) continue;
    await env.DB.prepare(
      `INSERT OR IGNORE INTO firsts (key, player_id, crew_id, crew_name, at)
       SELECT ?1, s.player_id, c.id, c.name, ?2 FROM (SELECT DISTINCT player_id FROM war_scores WHERE crew_id = ?3 AND week = ?4) s
       JOIN players p ON p.id = s.player_id JOIN crews c ON c.id = ?3
       WHERE p.no_firsts = 0 AND p.banned = 0 AND p.hidden = 0 AND ${FREE}
       AND (SELECT COUNT(*) FROM firsts WHERE player_id = s.player_id) < ?5`,
    ).bind(key, Date.now(), best.crew, best.week, MAX_PER_PLAYER).run();
  }
}

async function load(env) {
  // Un souci ici ne doit pas priver le jeu de ses classements.
  await claimWarFirsts(env).catch((e) => console.error(e));
  const { results } = await env.DB.prepare(
    `SELECT f.key, f.at, p.id, p.name, COALESCE(c.name, f.crew_name) AS crew FROM firsts f
     JOIN players p ON p.id = f.player_id LEFT JOIN crews c ON c.id = f.crew_id
     WHERE p.banned = 0 AND p.hidden = 0 ORDER BY f.at`,
  ).all();
  return results;
}

/// Tous les premiers, avec les pseudos d'aujourd'hui. La liste est commune et gardée cinq minutes (voir cache.js).
export async function readFirsts(env, me) {
  const rows = await remember('premiers', LIFE, '', () => load(env), (r) => r.map((f) => f.id));
  const out = {};
  for (const r of rows) {
    const f = out[r.key] ??= { names: [], at: r.at, me: false, ...(r.crew && { crew: r.crew }) };
    // Un exploit en solo n'a qu'un nom : le plus ancien.
    if (f.names.length && !r.crew) continue;
    f.names.push(r.name);
    f.me ||= r.id === me?.id;
  }
  return out;
}
