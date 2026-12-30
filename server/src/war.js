/// L'Abordage : deux équipages s'affrontent du lundi au dimanche. Chaque jour, chacun envoie son meilleur essai du défi
/// (0 à 100, le même pour tout le monde, voir lib/data/abordage.dart) et le nombre de boss battus (5 points chacun).
/// La journée d'un équipage est le total des points de ses membres ; le dimanche compte double.
import { flagOf } from './flag.js';
import { json, Refusal } from './http.js';

const DAY = 86_400_000;
const BOSS_POINTS = 5, MAX_BOSSES = 140;
/// Un score de la veille est encore pris jusqu'à midi (UTC) : la semaine n'est jugée qu'après.
const GRACE = DAY / 2;
/// Un équipage dont personne n'a joué depuis une semaine n'est pas un adversaire.
const ACTIVE = 7 * DAY;

export const dayOf = (at) => Math.floor(at / DAY);
export const weekOf = (at) => Math.floor((dayOf(at) + 3) / 7);
const firstDay = (week) => week * 7 - 3;

/// Ce que le jeu a fait aujourd'hui : renvoyer deux fois ne compte rien de plus. Vrai si c'est noté.
export async function warScore(env, player, crew, sent) {
  const now = Date.now(), today = dayOf(now);
  const day = sent?.d, score = sent?.s, bosses = sent?.b;
  if (!(day === today || (day === today - 1 && now % DAY < GRACE))) return false;
  if (!Number.isInteger(score) || score < 0 || score > 100 || !Number.isInteger(bosses) || bosses < 0) return false;
  if (!score && !bosses) return false;
  const week = weekOf(day * DAY);
  // Assignation hebdomadaire (lundi) : pas de score/récompense dans un autre équipage avant la semaine suivante.
  const locked = await env.DB.prepare('SELECT crew_id FROM crew_week_locks WHERE player_id = ? AND week = ?').bind(player, week).first();
  if (locked && locked.crew_id !== crew) return false;
  if (!locked) {
    await env.DB.prepare('INSERT OR IGNORE INTO crew_week_locks (player_id, week, crew_id) VALUES (?, ?, ?)').bind(player, week, crew).run();
  }
  await env.DB.prepare(
    `INSERT INTO war_scores (crew_id, week, day, player_id, score, bosses) VALUES (?, ?, ?, ?, ?, ?)
     ON CONFLICT (crew_id, week, day, player_id) DO UPDATE SET score = MAX(score, excluded.score), bosses = MAX(bosses, excluded.bosses)`,
  ).bind(crew, week, day, player, score, Math.min(bosses, MAX_BOSSES)).run();
  return true;
}

/// La journée d'un pêcheur du fantôme : entre 55 et 90 points, toujours la même pour un équipage et un jour donnés.
function ghost(crew, day) {
  let h = 0x811c9dc5;
  for (const c of `${crew}|${day}`) h = Math.imul(h ^ c.charCodeAt(0), 0x01000193);
  return 55 + ((h >>> 0) % 36);
}

const rowsOf = async (env, crew, week) => crew
  ? (await env.DB.prepare(
    `SELECT s.day, s.player_id AS player, s.score, s.bosses, p.name, f.look FROM war_scores s
     JOIN players p ON p.id = s.player_id LEFT JOIN profiles f ON f.player_id = s.player_id WHERE s.crew_id = ? AND s.week = ?`,
  ).bind(crew, week).all()).results
  : [];

const pointsOf = (r) => r.score + BOSS_POINTS * r.bosses;

/// Les points d'un équipage pour chaque jour de la semaine jusqu'à [last]. Sans rival, le fantôme.
function daysOf(rows, week, last, haunted) {
  const out = [];
  for (let day = firstDay(week); day <= Math.min(last, firstDay(week) + 6); day++) {
    const n = haunted
      ? haunted.fishers * ghost(haunted.crew, day)
      : rows.filter((r) => r.day === day).reduce((a, r) => a + pointsOf(r), 0);
    out.push(day === firstDay(week) + 6 ? 2 * n : n);
  }
  return out;
}

/// Sans rival, le fantôme pêche comme la moitié de l'équipage (un pêcheur au moins).
async function ghostOf(env, crew, rival) {
  if (rival) return null;
  const members = await env.DB.prepare('SELECT COUNT(*) AS n FROM crew_members WHERE crew_id = ?').bind(crew).first('n');
  return { crew, fishers: Math.max(1, Math.round(members / 2)) };
}

const total = (days) => days.reduce((a, n) => a + n, 0);

/// L'adversaire de la semaine, choisi au premier qui regarde : le plus proche en nombre puis en niveau parmi les
/// équipages actifs encore libres. Sans personne, le fantôme.
async function pair(env, crew, week) {
  const read = () => env.DB.prepare('SELECT rival_id AS rival, won FROM wars WHERE week = ? AND crew_id = ?').bind(week, crew).first();
  const had = await read();
  if (had) return had;
  const rival = await env.DB.prepare(
    `SELECT c.id FROM crews c JOIN crew_members m ON m.crew_id = c.id LEFT JOIN profiles f ON f.player_id = m.player_id
     WHERE c.id <> ?1 AND NOT EXISTS (SELECT 1 FROM wars w WHERE w.week = ?2 AND w.crew_id = c.id)
     GROUP BY c.id HAVING MAX(f.at) > ?3
     ORDER BY ABS(COUNT(*) - (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?1)),
       ABS(c.points - (SELECT points FROM crews WHERE id = ?1)) LIMIT 1`,
  ).bind(crew, week, Date.now() - ACTIVE).first();
  const insert = (a, b) => env.DB.prepare('INSERT INTO wars (week, crew_id, rival_id) VALUES (?, ?, ?)').bind(week, a, b);
  try {
    await env.DB.batch(rival ? [insert(crew, rival.id), insert(rival.id, crew)] : [insert(crew, null)]);
  } catch {
    // Quelqu'un vient de le faire : on relit.
  }
  return (await read()) ?? { rival: null, won: null };
}

/// Juge une semaine finie, pour les deux équipages à la fois.
async function settle(env, crew, week, rival) {
  const [mine, theirs] = await Promise.all([rowsOf(env, crew, week), rowsOf(env, rival, week)]);
  const last = firstDay(week) + 6;
  const a = total(daysOf(mine, week, last)), b = total(daysOf(theirs, week, last, await ghostOf(env, crew, rival)));
  const mark = (id, won, score) => env.DB.prepare('UPDATE wars SET won = ?, score = ? WHERE week = ? AND crew_id = ? AND won IS NULL').bind(won ? 1 : 0, score, week, id);
  await env.DB.batch([mark(crew, a > b, a), ...(rival ? [mark(rival, b > a, b)] : [])]);
}

/// Juge toutes les semaines finies que personne n'a encore rouvertes (pour les « premiers », firsts.js).
export async function settleWars(env) {
  const { results } = await env.DB.prepare('SELECT crew_id AS crew, week, rival_id AS rival FROM wars WHERE won IS NULL AND week < ? ORDER BY week LIMIT 40')
    .bind(weekOf(Date.now() - GRACE)).all();
  for (const w of results) await settle(env, w.crew, w.week, w.rival);
}

const crewShown = (env, id) => id
  ? env.DB.prepare('SELECT c.name, c.flag, a.banned FROM crews c LEFT JOIN players a ON a.id = json_extract(c.flag, \'$.by\') WHERE c.id = ?').bind(id).first()
  : null;

/// La semaine passée de ce joueur, s'il y a joué : son butin à prendre.
async function lastWeek(env, me, crew, week) {
  const past = week - 1;
  if (Date.now() < firstDay(week) * DAY + GRACE) return null;
  const row = await env.DB.prepare('SELECT rival_id AS rival, won FROM wars WHERE week = ? AND crew_id = ?').bind(past, crew).first();
  if (!row) return null;
  if (row.won === null) await settle(env, crew, past, row.rival);
  const [mine, theirs, other] = await Promise.all([rowsOf(env, crew, past), rowsOf(env, row.rival, past), crewShown(env, row.rival)]);
  const played = mine.filter((r) => r.player === me.id).length;
  if (!played) return null;
  const last = firstDay(past) + 6;
  const a = total(daysOf(mine, past, last)), b = total(daysOf(theirs, past, last, await ghostOf(env, crew, row.rival)));
  return { week: past, won: a > b, mine: a, theirs: b, played, rival: other?.name ?? null };
}

export const trophiesOf = (env, crew) =>
  env.DB.prepare('SELECT COUNT(*) AS n FROM wars WHERE crew_id = ? AND won = 1').bind(crew).first('n');

/// Tout ce que l'écran de l'Abordage montre.
export async function warView(env, me) {
  const m = await env.DB.prepare('SELECT crew_id AS crew FROM crew_members WHERE player_id = ?').bind(me.id).first();
  if (!m) throw new Refusal(409, 'Tu n\'es plus dans cet équipage.');
  const today = dayOf(Date.now()), week = weekOf(Date.now());
  const last = await lastWeek(env, me, m.crew, week);
  const { rival } = await pair(env, m.crew, week);
  const [mine, theirs, mineShown, theirShown, trophies] = await Promise.all([
    rowsOf(env, m.crew, week), rowsOf(env, rival, week), crewShown(env, m.crew), crewShown(env, rival), trophiesOf(env, m.crew),
  ]);
  const shown = (c) => c && { name: c.name, flag: c.banned ? null : flagOf(c.flag) };
  const players = (rows, day = today) => rows.filter((r) => r.day === day).sort((a, b) => pointsOf(b) - pointsOf(a))
    .map((r) => ({ name: r.name, me: r.player === me.id, score: r.score, bosses: r.bosses, look: r.look ? JSON.parse(r.look) : null }));
  const start = firstDay(week);
  const days = [];
  for (let d = start; d <= Math.min(today, start + 6); d++) {
    days.push({ players: players(mine, d), rivals: players(theirs, d) });
  }
  return json({
    day: today,
    week,
    crew: shown(mineShown),
    // Absent : l'équipage fantôme.
    rival: shown(theirShown),
    mine: daysOf(mine, week, today),
    theirs: daysOf(theirs, week, today, await ghostOf(env, m.crew, rival)),
    players: players(mine),
    rivals: players(theirs),
    days,
    trophies,
    last,
  });
}
