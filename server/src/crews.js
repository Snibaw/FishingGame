import { forget, forgetAll, remember } from './cache.js';
import { coopRoster } from './coop.js';
import { chatRoute, chatWipe, fileReport, lastMessages, lastPrivate } from './chat.js';
import { helpCalls, helpRoute, helpWipe } from './help.js';
import { json, readBody, Refusal } from './http.js';
import { checkName } from './names.js';
import { notify } from './push.js';
import { flagHash, flagOf, flagSvg, isDrawing } from './flag.js';
import { warScore, warView } from './war.js';

/// Équipages : 20 joueurs au plus, des missions qui font monter le niveau commun, et qui est là en ce moment.
const MAX_MEMBERS = 20;
const MAX_INVITES = 30;
const MAX_PROFILE = 60_000;
/// Équipages montrés au plus dans la liste de tous les équipages.
const MAX_LISTED = 50;
const DAY = 86_400_000;

/// Durée d'un lien d'invitation.
const LINK_LIFE = 7 * DAY;

/// Coups de pouce reçus au plus par jour, et ce qu'un visiteur peut laisser : une caisse, ou un lieu du port à avancer.
const MAX_BOOSTS = 5;
const SPEEDABLE = ['casiers', 'fumoir', 'huitres', 'aquarium', 'atelier', 'cale'];

/// Sans nouvelles depuis ce temps, le joueur est considéré comme parti. Le jeu donne signe de vie toutes les 15 s.
const AWAY = 50_000;

/// Points d'une mission du jour et d'une mission de la semaine (mêmes valeurs dans lib/data/crew.dart).
const DAILY = 20, WEEKLY = 60, WEEKLY_SLOTS = 3;

/// Un niveau de coop réussi rapporte la moitié d'une mission du jour, un quart s'il a déjà été réussi aujourd'hui.
const COOP_FIRST = DAILY / 2, COOP_AGAIN = DAILY / 4;

/// Quêtes partagées de la semaine, tout l'équipage ensemble. « each » : but par joueur actif ; « points » : gain par joueur actif.
const SHARED = {
  prises: { each: 150, points: 60 },
  boss: { each: 8, points: 40 },
  coffres: { each: 80, points: 30 },
  coop: { each: 5, points: 40 },
  // La pêche au gros : « n » est la force arrachée au poisson géant (calcul dans lib/data/crew.dart).
  gros: { each: 1500, points: 160 },
};

/// La pêche au gros suit ce que l'équipage a vraiment tiré la semaine d'avant : [share] de ce total, soit une fin vers
/// le week-end au même rythme. Plancher par joueur actif : [floor], ou [fresh] sans semaine d'avant. À partir de la
/// semaine [from] (lundi 4 janvier 2027), pour ne rien reprendre à une semaine commencée avec l'ancien but.
const GIANT = { share: 0.8, floor: 2000, fresh: 4000, from: 2975 };
/// Ce que le jeu compte lui-même ; les niveaux de coop sont comptés ici.
const SENT_BY_GAME = ['prises', 'boss', 'coffres', 'gros'];
const FLAG_LEVEL = 3;

/// Le dessinateur d'un fanion (absent pour un ancien fanion à logo), et le fanion tel qu'on le montre.
const FLAG_AUTHOR = "LEFT JOIN players a ON a.id = json_extract(c.flag, '$.by')";
const SHOWN_FLAG = 'CASE WHEN a.banned = 1 THEN NULL ELSE c.flag END';

/// Petits signes ; le dernier numéro est une invitation en coop, qui ne vaut que quelques minutes.
/// GIFT : le petit coffre offert par la carte « Trésor partagé ». Les anciennes versions du jeu ne le connaissent pas :
/// il attend que celui qui le reçoit ait mis son jeu à jour.
const SIGNS = 6, COOP_INVITE = 4, GIFT = 5, INVITE_LIFE = 180_000;

/// Durées gardées en mémoire (voir cache.js) : l'équipage et ses quêtes, et les places du salon de coop.
const TEAM_KEPT = 60_000, ROSTER_KEPT = 4_000;
/// Le signe de vie n'est réécrit que s'il a changé, ou passé ce temps (il doit rester sous [AWAY]).
const PRESENCE_EVERY = 25_000;
/// Joueur → { state, at } : le dernier signe de vie écrit par cette instance.
const written = new Map();

/// Les missions changent au même moment pour tout le monde : minuit, heure universelle. La semaine commence le lundi.
const dayOf = (at) => Math.floor(at / DAY);
const weekOf = (at) => Math.floor((dayOf(at) + 3) / 7);

/// Niveau d'un équipage : 200 points pour le deuxième, puis 100 de plus à chaque fois.
export function levelOf(points) {
  let level = 1;
  for (let cost = 200; points >= cost; cost += 100) {
    points -= cost;
    level++;
  }
  return level;
}

/// Nombre de joueurs qui fixe les buts de la semaine : ceux qui ont participé la semaine d'avant (ce qui ne bouge plus),
/// sinon tous les membres ; entre 2 et 10.
async function sizeOf(env, crew, week) {
  const r = await env.DB.prepare(
    `SELECT MIN(10, MAX(2, COALESCE(
     NULLIF((SELECT COUNT(DISTINCT player_id) FROM crew_shared WHERE crew_id = ?1 AND week = ?2 - 1), 0),
     (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?1)))) AS size`,
  ).bind(crew, week).first();
  return r.size;
}

/// Le but d'une quête partagée cette semaine. Le total de la semaine d'avant ne bouge plus (on n'ajoute qu'à la semaine
/// en cours) ; seuls les membres d'aujourd'hui y comptent, pour qu'un départ ne laisse pas un but trop lourd.
async function goalOf(env, crew, week, kind, size) {
  if (kind !== 'gros' || week < GIANT.from) return SHARED[kind].each * size;
  const r = await env.DB.prepare(
    `SELECT COALESCE(SUM(s.n), 0) AS n FROM crew_shared s JOIN crew_members m ON m.crew_id = s.crew_id AND m.player_id = s.player_id
     WHERE s.crew_id = ? AND s.week = ? AND s.kind = 'gros'`,
  ).bind(crew, week - 1).first();
  if (!r.n) return GIANT.fresh * size;
  return Math.max(GIANT.floor * size, Math.round((GIANT.share * r.n) / 100) * 100);
}

/// Paie les quêtes partagées qui viennent d'être réussies, une seule fois chacune.
async function settle(env, crew, week) {
  const size = await sizeOf(env, crew, week);
  const sums = await env.DB.prepare(
    `SELECT kind, SUM(n) AS n FROM crew_shared s WHERE crew_id = ?1 AND week = ?2
     AND NOT EXISTS (SELECT 1 FROM crew_shared_done d WHERE d.crew_id = ?1 AND d.week = ?2 AND d.kind = s.kind) GROUP BY kind`,
  ).bind(crew, week).all();
  for (const { kind, n } of sums.results) {
    const q = SHARED[kind];
    if (!q || n < await goalOf(env, crew, week, kind, size)) continue;
    await env.DB.batch([
      env.DB.prepare('UPDATE crews SET points = points + ? WHERE id = ? AND NOT EXISTS (SELECT 1 FROM crew_shared_done WHERE crew_id = ? AND week = ? AND kind = ?)')
        .bind(q.points * size, crew, crew, week, kind),
      env.DB.prepare('INSERT OR IGNORE INTO crew_shared_done (crew_id, week, kind) VALUES (?, ?, ?)').bind(crew, week, kind),
    ]);
  }
}

/// Une plongée faite à plusieurs (annoncée par le direct) : les points d'équipage de chacun de ceux qui y étaient.
export async function teamDive(env, player) {
  const m = await memberOf(env, player);
  if (!m) return 0;
  await env.DB.batch([
    env.DB.prepare('UPDATE crews SET points = points + ? WHERE id = ?').bind(COOP_AGAIN, m.crew),
    env.DB.prepare('UPDATE crew_members SET points = points + ? WHERE player_id = ?').bind(COOP_AGAIN, player),
  ]);
  return COOP_AGAIN;
}

/// Un niveau de coop réussi (annoncé par le groupe, server/live/worker.js) : les points d'équipage gagnés par ce joueur.
export async function coopWon(env, player, level) {
  const m = await memberOf(env, player);
  if (!m) return 0;
  const now = Date.now(), day = dayOf(now), week = weekOf(now);
  const fresh = await env.DB.prepare('INSERT OR IGNORE INTO coop_wins (player_id, day, level) VALUES (?, ?, ?)').bind(player, day, level).run();
  const points = fresh.meta.changes ? COOP_FIRST : COOP_AGAIN;
  await env.DB.batch([
    env.DB.prepare('UPDATE crews SET points = points + ? WHERE id = ?').bind(points, m.crew),
    env.DB.prepare('UPDATE crew_members SET points = points + ? WHERE player_id = ?').bind(points, player),
    env.DB.prepare(
      `INSERT INTO crew_shared (crew_id, week, kind, player_id, n) VALUES (?, ?, 'coop', ?, 1)
       ON CONFLICT (crew_id, week, kind, player_id) DO UPDATE SET n = n + 1`,
    ).bind(m.crew, week, player),
    env.DB.prepare('DELETE FROM coop_wins WHERE player_id = ? AND day < ?').bind(player, day),
  ]);
  await settle(env, m.crew, week);
  forget(`equipage:${m.crew}`);
  return points;
}

/// Ce que le jeu a compté cette semaine, en totaux : renvoyer deux fois ne compte rien de plus.
async function contribute(env, me, totals) {
  const week = weekOf(Date.now());
  if (totals?.week !== week) return;
  const m = await memberOf(env, me.id);
  if (!m) return;
  const rows = SENT_BY_GAME.filter((k) => Number.isInteger(totals[k]) && totals[k] > 0);
  if (!rows.length) return;
  await env.DB.batch(rows.map((k) => env.DB.prepare(
    `INSERT INTO crew_shared (crew_id, week, kind, player_id, n) VALUES (?, ?, ?, ?, ?)
     ON CONFLICT (crew_id, week, kind, player_id) DO UPDATE SET n = MAX(n, excluded.n)`,
  ).bind(m.crew, week, k, me.id, Math.min(totals[k], 100_000))));
  await env.DB.prepare('DELETE FROM crew_shared WHERE crew_id = ? AND week < ?').bind(m.crew, week - 1).run();
  await settle(env, m.crew, week);
  forget(`equipage:${m.crew}`);
}

/// L'avancée des quêtes partagées, avec la part de chacun.
async function sharedOf(env, crew, week) {
  const size = await sizeOf(env, crew, week);
  const [parts, done] = await env.DB.batch([
    env.DB.prepare('SELECT s.kind, s.n, p.name FROM crew_shared s JOIN players p ON p.id = s.player_id WHERE s.crew_id = ? AND s.week = ? ORDER BY s.n DESC').bind(crew, week),
    env.DB.prepare('SELECT kind FROM crew_shared_done WHERE crew_id = ? AND week = ?').bind(crew, week),
  ]);
  const giant = await goalOf(env, crew, week, 'gros', size);
  return Object.entries(SHARED).map(([kind, q]) => {
    const by = parts.results.filter((x) => x.kind === kind).map((x) => ({ name: x.name, n: x.n }));
    return { kind, goal: kind === 'gros' ? giant : q.each * size, points: q.points * size, n: by.reduce((a, x) => a + x.n, 0), done: done.results.some((d) => d.kind === kind), by };
  });
}

/// Les géants sortis de l'eau, cette semaine et la précédente, où ce joueur a tiré : un butin à prendre pour chacun.
async function giantsWon(env, crew, player, week) {
  const r = await env.DB.prepare(
    `SELECT s.week FROM crew_shared s JOIN crew_shared_done d ON d.crew_id = s.crew_id AND d.week = s.week AND d.kind = s.kind
     WHERE s.crew_id = ? AND s.player_id = ? AND s.kind = 'gros' AND s.week >= ? ORDER BY s.week`,
  ).bind(crew, player, week - 1).all();
  return r.results.map((x) => x.week);
}

/// Même filtre que les pseudos, avec des mots qui parlent d'équipage.
function crewName(raw) {
  const { name, key, error } = checkName(raw, 20);
  if (!error) return { name, key };
  if (typeof raw !== 'string' || !raw.trim()) throw new Refusal(400, 'Choisis un nom d\'équipage.');
  if (key === null) throw new Refusal(400, 'Ce nom n\'est pas accepté, choisis-en un autre.');
  throw new Refusal(400, 'Le nom doit faire entre 3 et 20 caractères : lettres, chiffres, espaces et tirets.');
}

const memberOf = (env, id) =>
  env.DB.prepare('SELECT m.crew_id AS crew, m.chief, c.points FROM crew_members m JOIN crews c ON c.id = m.crew_id WHERE m.player_id = ?').bind(id).first();

async function mustBelong(env, me) {
  const m = await memberOf(env, me.id);
  if (!m) throw new Refusal(409, 'Tu n\'es plus dans cet équipage.');
  return m;
}

async function playerNamed(env, raw) {
  const { key } = checkName(raw);
  const p = key && await env.DB.prepare('SELECT id, name FROM players WHERE name_key = ?').bind(key).first();
  if (!p) throw new Refusal(404, 'Aucun joueur ne porte ce pseudo.');
  return p;
}

/// Le signe de vie : ce que je fais part, ce que font les autres revient. [state] null : invisible, ou appli quittée.
async function live(request, env, me) {
  const { s, g, w, fid, war } = await readBody(request);
  const state = s && typeof s === 'object' && !Array.isArray(s) ? JSON.stringify(s) : null;
  if (state && state.length > 300) throw new Refusal(400, 'Demande illisible.');
  const last = written.get(me.id), now = Date.now();
  if (!state) {
    written.delete(me.id);
    await env.DB.prepare('DELETE FROM presence WHERE player_id = ?').bind(me.id).run();
  } else if (last?.state !== state || now - last.at >= PRESENCE_EVERY) {
    await env.DB.prepare('INSERT INTO presence (player_id, at, state) VALUES (?, ?, ?) ON CONFLICT (player_id) DO UPDATE SET at = excluded.at, state = excluded.state')
      .bind(me.id, now, state).run();
    if (written.size >= 2000) written.clear();
    written.set(me.id, { state, at: now });
  }
  await contribute(env, me, w);
  if (war) {
    const m = await memberOf(env, me.id);
    if (m) await warScore(env, me.id, m.crew, war);
  }
  return view(env, me, Number(g) || 0, fid);
}

/// Ce qui change peu dans un équipage, gardé en mémoire et commun à tous ses membres.
async function teamOf(env, crew, week) {
  const members = await env.DB.prepare(
    `SELECT ${SHOWN_FLAG} AS flag, p.id AS player, p.name, m.chief, m.points, f.look, s.value AS best,
     (SELECT MAX(slot) * 600000 FROM activity a WHERE a.player_id = p.id) AS seen
     FROM crews c JOIN crew_members m ON m.crew_id = c.id
     JOIN players p ON p.id = m.player_id LEFT JOIN profiles f ON f.player_id = p.id
     LEFT JOIN scores s ON s.player_id = p.id AND s.board = 'rank_depth'
     ${FLAG_AUTHOR}
     WHERE c.id = ? ORDER BY m.points DESC, m.joined_at`,
  ).bind(crew).all();
  return { flag: members.results[0]?.flag ?? null, members: members.results, shared: await sharedOf(env, crew, week) };
}

/// Les derniers messages reçus des autres, pour le compte des non lus.
async function unread(env, me) {
  const [said, whispers] = await env.DB.batch([lastMessages(env, me), lastPrivate(env, me)]);
  const [first] = said.results;
  const author = first ? await env.DB.prepare('SELECT name FROM players WHERE id = ?').bind(first.player).first('name') : null;
  return {
    chat: first ? { id: first.id, name: author, ids: said.results.map((x) => x.id) } : null,
    dm: whispers.results.map((x) => [x.id, x.name]),
  };
}

/// Tout ce que l'écran d'équipage montre, en un seul aller-retour.
/// [knows] : ce que ce jeu sait recevoir (1 : les coffres offerts, 2 : aussi les coups de pouce).
async function view(env, me, knows = 0, fid = null) {
  const gifts = knows >= 1;
  const now = Date.now(), day = dayOf(now), week = weekOf(now);
  // L'en-tête de mon équipage, toujours relu : quelques lignes, qui disent si ce qui est gardé vaut encore.
  const [head, invites, signs, done, mail] = await env.DB.batch([
    env.DB.prepare(
      `SELECT c.id, c.name AS crew, c.points AS total, c.open, c.flag AS raw,
       (SELECT COUNT(*) FROM crew_members WHERE crew_id = c.id) AS n,
       (SELECT id FROM crew_messages WHERE crew_id = c.id ORDER BY id DESC LIMIT 1) AS last
       FROM crew_members mine JOIN crews c ON c.id = mine.crew_id WHERE mine.player_id = ?`,
    ).bind(me.id),
    env.DB.prepare(
      'SELECT c.id, c.name, c.points, i.by_name AS by FROM crew_invites i JOIN crews c ON c.id = i.crew_id WHERE i.player_id = ? ORDER BY i.at DESC LIMIT 10',
    ).bind(me.id),
    env.DB.prepare('SELECT id, from_name AS name, kind, at FROM crew_signs WHERE to_id = ? AND (kind <> ? OR ?) ORDER BY id LIMIT 20').bind(me.id, GIFT, gifts ? 1 : 0),
    env.DB.prepare('SELECT period, slot FROM crew_missions WHERE player_id = ? AND period IN (?, ?)').bind(me.id, `d${day}`, `w${week}`),
    env.DB.prepare(`SELECT 1 FROM gifts WHERE player_id = ? AND claimed_at IS NULL AND (taken_by IS NULL OR taken_by = ?
      OR gold + scales + pearls + nacre = 0 OR taken_by NOT IN (SELECT token_hash FROM sessions)) LIMIT 1`).bind(me.id, me.tokenHash),
  ]);
  const [c] = head.results;
  const hi = signs.results;
  if (hi.length) await env.DB.prepare('DELETE FROM crew_signs WHERE to_id = ? AND id <= ? AND (kind <> ? OR ?)').bind(me.id, hi.at(-1).id, GIFT, gifts ? 1 : 0).run();
  // Les coups de pouce qui m'attendent, pris dans la même écriture : un seul appareil les reçoit.
  const boosts = knows >= 2
    ? (await env.DB.prepare('UPDATE boosts SET claimed = 1 WHERE to_id = ? AND claimed = 0 RETURNING from_name AS name, what').bind(me.id).all()).results
    : [];
  const boosted = !!(await env.DB.prepare('SELECT 1 FROM boosts WHERE from_id = ? AND day = ?').bind(me.id, day).first());
  // Les messages non lus : relus seulement quand un nouveau message est arrivé dans l'équipage.
  const chat = c?.last ? await remember(`chat:${me.id}`, 5 * TEAM_KEPT, `${c.id}:${c.last}`, () => unread(env, me), () => [me.id]) : null;
  const team = c
    ? await remember(`equipage:${c.id}`, TEAM_KEPT, `${week}|${c.total}|${c.n}|${c.open}|${c.raw}`, () => teamOf(env, c.id, week), (t) => t.members.map((m) => m.player))
    : null;
  // Qui est là : toujours à jour.
  const there = c
    ? (await env.DB.prepare('SELECT r.player_id AS player, r.at, r.state FROM crew_members m JOIN presence r ON r.player_id = m.player_id WHERE m.crew_id = ?').bind(c.id).all()).results
    : [];
  const giants = c ? await remember(`butin:${c.id}:${me.id}`, TEAM_KEPT, `${week}|${c.total}`, () => giantsWon(env, c.id, me.id, week), () => [me.id]) : [];
  const coop = c ? await remember(`salon:${c.id}`, ROSTER_KEPT, '', () => coopRoster(env, c.id)) : null;
  const calls = c ? await helpCalls(env, c.id, me) : [];
  let mutinyInfo = null, weekLocked = false;
  if (c && team) {
    const chiefMember = team.members.find((m) => m.chief);
    const [chiefAct, vCount, myVote, lockRow] = await env.DB.batch([
      env.DB.prepare('SELECT MAX(slot) * 600000 AS last_seen FROM activity WHERE player_id = ?').bind(chiefMember?.player ?? -1),
      env.DB.prepare('SELECT COUNT(*) AS n FROM crew_mutiny_votes WHERE crew_id = ?').bind(c.id),
      env.DB.prepare('SELECT 1 FROM crew_mutiny_votes WHERE crew_id = ? AND player_id = ?').bind(c.id, me.id),
      env.DB.prepare('SELECT crew_id FROM crew_week_locks WHERE player_id = ? AND week = ?').bind(me.id, week),
    ]);
    const lastSeen = chiefAct.results[0]?.last_seen ?? null;
    const total = Math.max(1, team.members.length - 1);
    const needed = Math.max(1, Math.ceil(total / 2));
    const votes = vCount.results[0]?.n ?? 0;
    const can = chiefMember && chiefMember.player !== me.id && (!lastSeen || now - lastSeen >= 7 * 86400_000);
    if (can || votes > 0) {
      mutinyInfo = { lastSeen, votes, needed, voted: myVote.results.length > 0, can };
    }
    weekLocked = !!(lockRow.results[0] && lockRow.results[0].crew_id !== c.id);
  }
  const isChief = !!(c && team && team.members.some((m) => m.player === me.id && m.chief));
  const reqRows = isChief
    ? (await env.DB.prepare('SELECT p.name, r.at FROM crew_requests r JOIN players p ON p.id = r.player_id WHERE r.crew_id = ? AND p.banned = 0 ORDER BY r.at DESC LIMIT 20').bind(c.id).all()).results
    : [];
  // Le jeu a déjà ce fanion (il donne son numéro) : inutile de renvoyer le dessin à chaque signe de vie.
  const flagId = team?.flag ? String(flagHash(team.flag)) : null;
  return json({
    now,
    // Le dernier message du chat écrit par un autre, et les numéros de ceux qui l'ont précédé : le jeu compte ses non lus.
    ...(chat?.chat ? { chat: chat.chat } : {}),
    ...(chat?.dm.length ? { dm: chat.dm } : {}),
    // Un message ou un cadeau attend : le jeu viendra le prendre (POST /api/gifts/claim).
    ...(mail.results.length ? { mail: true } : {}),
    ...(calls.length ? { help: calls } : {}),
    day,
    week,
    crew: c ? {
      name: c.crew,
      points: c.total,
      open: c.open === 1,
      access: c.open,
      ...(reqRows.length ? { requests: reqRows.map((r) => ({ name: r.name, at: r.at })) } : {}),
      flagId,
      ...(flagId && flagId === fid ? {} : { flag: flagOf(team.flag) }),
      shared: team.shared,
      giants,
      ...(weekLocked ? { weekLocked: true } : {}),
      ...(mutinyInfo ? { mutiny: mutinyInfo } : {}),
      ...(coop ? { coop } : {}),
      members: team.members.map((m) => {
        const r = there.find((x) => x.player === m.player);
        return {
          name: m.name,
          me: m.player === me.id,
          chief: !!m.chief,
          points: m.points,
          look: m.look ? JSON.parse(m.look) : null,
          state: r && now - r.at < AWAY ? JSON.parse(r.state) : null,
          seen: m.seen ?? null,
          // Son record de profondeur, pour les jeux qui ne l'envoient pas encore monde par monde (look.b).
          best: m.best ?? 0,
        };
      }),
    } : null,
    invites: invites.results.map((i) => ({ id: i.id, name: i.name, by: i.by, level: levelOf(i.points) })),
    signs: hi.filter((s) => s.kind !== COOP_INVITE || now - s.at < INVITE_LIFE).map((s) => ({ name: s.name, kind: s.kind })),
    done: done.results.map((d) => `${d.period}.${d.slot}`),
    boosts,
    boosted,
  });
}

async function create(request, env, me) {
  const { name, key } = crewName((await readBody(request)).name);
  if (await memberOf(env, me.id)) throw new Refusal(409, 'Tu es déjà dans un équipage.');
  const id = crypto.randomUUID(), now = Date.now();
  try {
    await env.DB.batch([
      env.DB.prepare('INSERT INTO crews (id, name, name_key, created_at) VALUES (?, ?, ?, ?)').bind(id, name, key, now),
      env.DB.prepare('INSERT INTO crew_members (player_id, crew_id, chief, joined_at) VALUES (?, ?, 1, ?)').bind(me.id, id, now),
    ]);
  } catch (e) {
    if (/name_key/.test(String(e))) throw new Refusal(409, 'Ce nom d\'équipage est déjà pris.');
    if (/UNIQUE/.test(String(e))) throw new Refusal(409, 'Tu es déjà dans un équipage.');
    throw e;
  }
  forgetAll();
  return view(env, me);
}

/// Tout membre peut inviter un joueur par son pseudo.
async function invite(request, env, me) {
  const { name } = await readBody(request);
  const m = await mustBelong(env, me), p = await playerNamed(env, name);
  const [here, waiting] = await env.DB.batch([
    env.DB.prepare('SELECT player_id FROM crew_members WHERE crew_id = ?').bind(m.crew),
    env.DB.prepare('SELECT COUNT(*) AS n FROM crew_invites WHERE crew_id = ?').bind(m.crew),
  ]);
  if (here.results.some((x) => x.player_id === p.id)) throw new Refusal(409, 'Ce joueur est déjà dans l\'équipage.');
  if (here.results.length >= MAX_MEMBERS) throw new Refusal(409, 'L\'équipage est complet.');
  if (waiting.results[0].n >= MAX_INVITES) throw new Refusal(429, 'Trop d\'invitations en attente.');
  // Une invitation efface un ancien retrait.
  await env.DB.prepare('DELETE FROM crew_kicked WHERE crew_id = ? AND player_id = ?').bind(m.crew, p.id).run();
  await env.DB.prepare('INSERT INTO crew_invites (player_id, crew_id, by_name, at) VALUES (?, ?, ?, ?) ON CONFLICT (player_id, crew_id) DO UPDATE SET at = excluded.at')
    .bind(p.id, m.crew, me.name, Date.now()).run();
  // L'invité a déjà un équipage : l'invitation attend quand même, et celui qui invite en est prévenu.
  const other = await env.DB.prepare('SELECT c.name FROM crew_members m JOIN crews c ON c.id = m.crew_id WHERE m.player_id = ?').bind(p.id).first();
  return json({ name: p.name, ...(other ? { crew: other.name } : {}) });
}

async function join(request, env, me) {
  const { id, swap } = await readBody(request);
  if (typeof id !== 'string') throw new Refusal(400, 'Demande illisible.');
  const mine = await memberOf(env, me.id);
  if (mine) {
    if (swap !== true || mine.crew === id) throw new Refusal(409, 'Tu es déjà dans un équipage.');
    // On ne quitte l'ancien que si le nouveau peut vraiment accueillir.
    const to = await env.DB.prepare(
      'SELECT (SELECT COUNT(*) FROM crew_members WHERE crew_id = i.crew_id) AS n FROM crew_invites i WHERE i.player_id = ? AND i.crew_id = ?',
    ).bind(me.id, id).first();
    if (!to) throw new Refusal(409, 'Cette invitation n\'existe plus.');
    if (to.n >= MAX_MEMBERS) throw new Refusal(409, 'L\'équipage est complet.');
    await env.DB.batch(exit(env, me.id));
  }
  // L'invitation et la place libre sont vérifiées au moment même de l'entrée.
  const r = await env.DB.prepare(
    `INSERT OR IGNORE INTO crew_members (player_id, crew_id, joined_at)
     SELECT player_id, crew_id, ?3 FROM crew_invites WHERE player_id = ?1 AND crew_id = ?2
     AND (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?2) < ${MAX_MEMBERS}`,
  ).bind(me.id, id, Date.now()).run();
  if (!r.meta.changes) {
    const i = await env.DB.prepare('SELECT 1 FROM crew_invites WHERE player_id = ? AND crew_id = ?').bind(me.id, id).first();
    throw new Refusal(409, i ? 'L\'équipage est complet.' : 'Cette invitation n\'existe plus.');
  }
  await env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ?').bind(me.id).run();
  forgetAll();
  return view(env, me);
}

async function decline(request, env, me) {
  const { id } = await readBody(request);
  await env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ? AND crew_id = ?').bind(me.id, String(id)).run();
  return view(env, me);
}

/// Le lien d'invitation encore valable : pas périmé, et créé par quelqu'un qui est toujours à bord (et pas banni).
const VALID_LINK = `FROM crew_links l JOIN crew_members m ON m.player_id = l.by_id AND m.crew_id = l.crew_id
  JOIN players p ON p.id = l.by_id AND p.banned = 0 JOIN crews c ON c.id = l.crew_id WHERE l.at > ?`;

const linkOf = (env, code) =>
  typeof code === 'string' && /^[a-z0-9]{16}$/.test(code)
    ? env.DB.prepare(`SELECT l.crew_id AS crew, c.name, c.points, p.name AS by, (SELECT COUNT(*) FROM crew_members WHERE crew_id = l.crew_id) AS n ${VALID_LINK} AND l.code = ?`)
      .bind(Date.now() - LINK_LIFE, code).first()
    : null;

const gone = () => new Refusal(404, 'Ce lien d\'invitation ne marche plus.');

/// Ce qu'un lien montre avant d'accepter, même sans compte.
export async function readLink(url, env) {
  const l = await linkOf(env, url.searchParams.get('code'));
  if (!l) throw gone();
  return json({ name: l.name, by: l.by, level: levelOf(l.points), full: l.n >= MAX_MEMBERS });
}

/// Le lien de mon équipage, créé s'il n'y en a pas (ou plus) de valable.
async function link(env, me) {
  const m = await mustBelong(env, me), now = Date.now();
  let l = await env.DB.prepare(`SELECT l.code, l.at ${VALID_LINK} AND l.crew_id = ?`).bind(now - LINK_LIFE, m.crew).first();
  if (!l) {
    const code = [...crypto.getRandomValues(new Uint8Array(16))].map((b) => 'abcdefghijkmnpqrstuvwxyz23456789'[b % 32]).join('');
    await env.DB.prepare(
      'INSERT INTO crew_links (crew_id, code, by_id, at) VALUES (?, ?, ?, ?) ON CONFLICT (crew_id) DO UPDATE SET code = excluded.code, by_id = excluded.by_id, at = excluded.at',
    ).bind(m.crew, code, me.id, now).run();
    l = { code, at: now };
  }
  return json({ code: l.code, until: l.at + LINK_LIFE });
}

async function unlink(env, me) {
  const m = await mustBelong(env, me);
  await env.DB.prepare('DELETE FROM crew_links WHERE crew_id = ?').bind(m.crew).run();
  return json({ ok: true });
}

/// Entrer par un lien. Celui qui a déjà un équipage doit dire qu'il le quitte ([swap]).
async function enter(request, env, me) {
  const { code, swap } = await readBody(request);
  const l = await linkOf(env, code);
  if (!l) throw gone();
  const mine = await memberOf(env, me.id);
  if (mine?.crew === l.crew) return view(env, me);
  if (mine && swap !== true) throw new Refusal(409, 'Tu es déjà dans un équipage.');
  // On ne quitte l'ancien que si le nouveau peut vraiment accueillir.
  if (l.n >= MAX_MEMBERS) throw new Refusal(409, 'L\'équipage est complet.');
  if (mine) await env.DB.batch(exit(env, me.id));
  const r = await env.DB.prepare(
    `INSERT OR IGNORE INTO crew_members (player_id, crew_id, joined_at) SELECT ?1, ?2, ?3
     WHERE (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?2) < ${MAX_MEMBERS} AND EXISTS (SELECT 1 FROM crews WHERE id = ?2)`,
  ).bind(me.id, l.crew, Date.now()).run();
  if (!r.meta.changes) throw new Refusal(409, 'L\'équipage est complet.');
  await env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ?').bind(me.id).run();
  forgetAll();
  return view(env, me);
}

/// Pour les jeux pas à jour. Les équipages où entrer sans invitation : ceux qui ont du monde en ligne d'abord, puis les plus avancés.
async function find(env, me) {
  const r = await env.DB.prepare(
    `SELECT c.id, c.name, c.points, COUNT(*) AS n, TOTAL(r.at > ?1) AS online FROM crews c
     JOIN crew_members m ON m.crew_id = c.id LEFT JOIN presence r ON r.player_id = m.player_id
     WHERE c.open = 1
     AND NOT EXISTS (SELECT 1 FROM crew_members b JOIN players p ON p.id = b.player_id WHERE b.crew_id = c.id AND b.chief = 1 AND p.banned = 1)
     AND NOT EXISTS (SELECT 1 FROM crew_kicked k WHERE k.crew_id = c.id AND k.player_id = ?2)
     GROUP BY c.id HAVING COUNT(*) < ${MAX_MEMBERS} ORDER BY online DESC, c.points DESC LIMIT 20`,
  ).bind(Date.now() - AWAY, me.id).all();
  return json({ crews: r.results.map((c) => ({ id: c.id, name: c.name, level: levelOf(c.points), members: c.n, max: MAX_MEMBERS, online: c.online })) });
}

/// Tous les équipages du jeu et leurs membres, pour les consulter : les plus avancés d'abord. La liste est commune à
/// tous les joueurs et gardée une minute (voir cache.js).
async function listOf(env) {
  const r = await env.DB.prepare(
    `SELECT c.id, c.name, c.points, c.open, ${SHOWN_FLAG} AS flag, p.id AS player, p.name AS member, p.banned, m.chief,
     m.points AS given, f.look, s.value AS best, r.at,
     (SELECT COUNT(*) FROM wars w WHERE w.crew_id = c.id AND w.won = 1) AS trophies
     FROM (SELECT * FROM crews ORDER BY points DESC LIMIT ${MAX_LISTED}) c
     JOIN crew_members m ON m.crew_id = c.id JOIN players p ON p.id = m.player_id
     LEFT JOIN profiles f ON f.player_id = p.id LEFT JOIN scores s ON s.player_id = p.id AND s.board = 'rank_depth'
     LEFT JOIN presence r ON r.player_id = p.id
     ${FLAG_AUTHOR}
     ORDER BY c.points DESC, c.id, m.points DESC, m.joined_at`,
  ).all();
  const crews = new Map();
  for (const row of r.results) {
    if (!crews.has(row.id)) crews.set(row.id, { id: row.id, name: row.name, points: row.points, open: row.open, flag: flagOf(row.flag), trophies: row.trophies, rows: [] });
    crews.get(row.id).rows.push(row);
  }
  // Un chef banni : son équipage ne se montre plus.
  return [...crews.values()].filter((c) => !c.rows.some((m) => m.chief && m.banned));
}

async function all(env, me) {
  const [list, kicked, reqs] = await Promise.all([
    remember('equipages', TEAM_KEPT, '', () => listOf(env)),
    env.DB.prepare('SELECT crew_id AS id FROM crew_kicked WHERE player_id = ?').bind(me.id).all(),
    env.DB.prepare('SELECT crew_id AS id FROM crew_requests WHERE player_id = ?').bind(me.id).all(),
  ]);
  const now = Date.now();
  return json({
    crews: list.map((c) => {
      const blocked = kicked.results.some((k) => k.id === c.id);
      const room = c.rows.length < MAX_MEMBERS && !blocked;
      return {
        id: c.id,
        name: c.name,
        level: levelOf(c.points),
        max: MAX_MEMBERS,
        // Ce joueur peut y entrer sans invitation (s'il n'a pas d'équipage).
        join: c.open === 1 && room,
        apply: c.open === 2 && room,
        applied: reqs.results.some((r) => r.id === c.id),
        mine: c.rows.some((m) => m.player === me.id),
        online: c.rows.filter((m) => now - m.at < AWAY).length,
        flag: c.flag,
        trophies: c.trophies,
        members: c.rows.filter((m) => !m.banned).map((m) => ({
          name: m.member,
          me: m.player === me.id,
          chief: !!m.chief,
          points: m.given,
          look: m.look ? JSON.parse(m.look) : null,
          best: m.best ?? 0,
        })),
      };
    }),
  });
}

/// Entrer dans un équipage ouvert. Seulement pour qui n'en a pas.
async function walkIn(request, env, me) {
  const { id } = await readBody(request);
  if (typeof id !== 'string') throw new Refusal(400, 'Demande illisible.');
  if (await memberOf(env, me.id)) throw new Refusal(409, 'Tu es déjà dans un équipage.');
  // Ouvert, avec de la place et sans retrait : vérifié au moment même de l'entrée.
  const r = await env.DB.prepare(
    `INSERT OR IGNORE INTO crew_members (player_id, crew_id, joined_at)
     SELECT ?1, id, ?3 FROM crews WHERE id = ?2 AND open = 1
     AND (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?2) < ${MAX_MEMBERS}
     AND NOT EXISTS (SELECT 1 FROM crew_kicked WHERE crew_id = ?2 AND player_id = ?1)`,
  ).bind(me.id, id, Date.now()).run();
  if (!r.meta.changes) {
    const full = await env.DB.prepare('SELECT 1 FROM crews WHERE id = ?1 AND open = 1 AND (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?1) >= ?2').bind(id, MAX_MEMBERS).first();
    throw new Refusal(409, full ? 'L\'équipage est complet.' : 'Cet équipage n\'est plus ouvert.');
  }
  await env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ?').bind(me.id).run();
  forgetAll();
  return view(env, me);
}

/// Le chef choisit l'accès : 0 = fermé, 1 = ouvert, 2 = sur candidature (compatible avec l'ancien booléen open).
async function setOpen(request, env, me) {
  const { open, access } = await readBody(request);
  const mode = Number.isInteger(access) && access >= 0 && access <= 2
    ? access
    : typeof open === 'boolean'
      ? (open ? 1 : 0)
      : -1;
  if (mode < 0) throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me);
  mustLead(m);
  await env.DB.prepare('UPDATE crews SET open = ? WHERE id = ?').bind(mode, m.crew).run();
  if (mode !== 2) await env.DB.prepare('DELETE FROM crew_requests WHERE crew_id = ?').bind(m.crew).run();
  forgetAll();
  return view(env, me);
}

/// Postuler à un équipage « sur candidature » (open = 2).
async function apply(request, env, me) {
  const { id } = await readBody(request);
  if (typeof id !== 'string') throw new Refusal(400, 'Demande illisible.');
  if (await memberOf(env, me.id)) throw new Refusal(409, 'Tu es déjà dans un équipage.');
  const c = await env.DB.prepare(
    `SELECT id, open, (SELECT COUNT(*) FROM crew_members WHERE crew_id = id) AS n,
     EXISTS (SELECT 1 FROM crew_kicked WHERE crew_id = id AND player_id = ?2) AS kicked
     FROM crews WHERE id = ?1`,
  ).bind(id, me.id).first();
  if (!c || c.open !== 2 || c.kicked) throw new Refusal(409, 'Cet équipage n\'accepte pas les candidatures.');
  if (c.n >= MAX_MEMBERS) throw new Refusal(409, 'L\'équipage est complet.');
  await env.DB.prepare('INSERT OR REPLACE INTO crew_requests (crew_id, player_id, at) VALUES (?, ?, ?)').bind(id, me.id, Date.now()).run();
  return json({ ok: true });
}

/// Le chef accepte ou refuse une candidature.
async function handleRequest(request, env, me) {
  const { name, accept } = await readBody(request);
  if (typeof name !== 'string' || typeof accept !== 'boolean') throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me);
  mustLead(m);
  const p = await playerNamed(env, name);
  const req = await env.DB.prepare('SELECT 1 FROM crew_requests WHERE crew_id = ? AND player_id = ?').bind(m.crew, p.id).first();
  if (!req) return view(env, me);
  if (!accept) {
    await env.DB.prepare('DELETE FROM crew_requests WHERE crew_id = ? AND player_id = ?').bind(m.crew, p.id).run();
    return view(env, me);
  }
  if (await memberOf(env, p.id)) {
    await env.DB.prepare('DELETE FROM crew_requests WHERE player_id = ?').bind(p.id).run();
    throw new Refusal(409, 'Ce joueur est déjà dans un équipage.');
  }
  const r = await env.DB.prepare(
    `INSERT OR IGNORE INTO crew_members (player_id, crew_id, joined_at) SELECT ?1, ?2, ?3
     WHERE (SELECT COUNT(*) FROM crew_members WHERE crew_id = ?2) < ${MAX_MEMBERS}`,
  ).bind(p.id, m.crew, Date.now()).run();
  if (!r.meta.changes) throw new Refusal(409, 'L\'équipage est complet.');
  await env.DB.batch([
    env.DB.prepare('DELETE FROM crew_requests WHERE player_id = ?').bind(p.id),
    env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ?').bind(p.id),
  ]);
  forgetAll();
  return view(env, me);
}

/// Sortie d'un membre : le plus ancien devient chef si besoin, et un équipage vide disparaît.
const exit = (env, id) => [
  env.DB.prepare(
    `UPDATE crew_members SET chief = 1 WHERE (SELECT chief FROM crew_members WHERE player_id = ?1) = 1 AND player_id =
     (SELECT player_id FROM crew_members WHERE player_id <> ?1 AND crew_id = (SELECT crew_id FROM crew_members WHERE player_id = ?1) ORDER BY joined_at LIMIT 1)`,
  ).bind(id),
  env.DB.prepare('DELETE FROM crew_members WHERE player_id = ?').bind(id),
  env.DB.prepare('DELETE FROM crew_invites WHERE crew_id NOT IN (SELECT crew_id FROM crew_members)'),
  env.DB.prepare('DELETE FROM crews WHERE id NOT IN (SELECT crew_id FROM crew_members)'),
  env.DB.prepare('DELETE FROM crew_links WHERE by_id = ? OR crew_id NOT IN (SELECT id FROM crews)').bind(id),
  ...['crew_shared', 'crew_shared_done', 'crew_messages', 'crew_kicked', 'crew_requests', 'wars', 'war_scores'].map((t) => env.DB.prepare(`DELETE FROM ${t} WHERE crew_id NOT IN (SELECT id FROM crews)`)),
];

async function leave(env, me) {
  await env.DB.batch(exit(env, me.id));
  forgetAll();
  return view(env, me);
}

const mustLead = (m) => {
  if (!m.chief) throw new Refusal(403, 'Seul le chef d\'équipage peut le faire.');
};

async function kick(request, env, me) {
  const { name } = await readBody(request);
  const m = await mustBelong(env, me);
  mustLead(m);
  const p = await playerNamed(env, name);
  const there = await memberOf(env, p.id);
  // Le lien en cours est annulé avec : sinon, celui qu'on retire pourrait revenir par là.
  if (there?.crew === m.crew && p.id !== me.id) await env.DB.batch([
    env.DB.prepare('INSERT OR IGNORE INTO crew_kicked (crew_id, player_id) VALUES (?, ?)').bind(m.crew, p.id),
    ...exit(env, p.id),
    env.DB.prepare('DELETE FROM crew_links WHERE crew_id = ?').bind(m.crew),
  ]);
  forgetAll();
  return view(env, me);
}

/// Le fanion : un dessin, ou (jeux pas à jour) une forme, un symbole et deux couleurs, des numéros des tables du jeu.
async function flag(request, env, me) {
  const { flag: f } = await readBody(request);
  const logo = Array.isArray(f) && f.length === 4 && f.every((n) => Number.isInteger(n) && n >= 0 && n <= 99);
  if (!logo && !isDrawing(f)) throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me);
  mustLead(m);
  if (levelOf(m.points) < FLAG_LEVEL) throw new Refusal(403, 'Le fanion s\'ouvre au niveau 3.');
  await env.DB.prepare('UPDATE crews SET flag = ? WHERE id = ?').bind(JSON.stringify(logo ? f : { d: f, by: me.id }), m.crew).run();
  forgetAll();
  return view(env, me);
}

/// Signaler un fanion dessiné : le mien, ou celui du joueur [name] (vu sur son profil). Comme un message du chat,
/// la demande est au nom de son auteur, pour que « Bannir » vise la bonne personne.
async function reportFlag(request, env, me) {
  const { name } = await readBody(request);
  const crew = name === undefined ? (await mustBelong(env, me)).crew : (await memberOf(env, (await playerNamed(env, name)).id))?.crew;
  const c = crew && await env.DB.prepare(
    `SELECT c.name, c.flag, a.id AS author, a.name AS by FROM crews c ${FLAG_AUTHOR} WHERE c.id = ?`,
  ).bind(crew).first();
  if (!c?.author) throw new Refusal(404, 'Ce fanion n\'existe plus.');
  if (c.author === me.id) throw new Refusal(409, 'C\'est toi qui l\'as dessiné.');
  // Numéro négatif : jamais celui d'un message du chat, qui partage cette table et la limite du jour.
  const link = `${new URL(request.url).origin}/api/flag?crew=${crew}`;
  await fileReport(env, me, -1 - flagHash(c.flag), c.author,
    `[Signalement] ${me.name} signale le fanion dessiné par ${c.by} (équipage ${c.name}) : ${link}`);
  return json({ ok: true });
}

/// L'image d'un fanion signalé, telle qu'il est maintenant.
export async function readFlag(url, env) {
  const c = await env.DB.prepare('SELECT flag FROM crews WHERE id = ?').bind(url.searchParams.get('crew') ?? '').first();
  const f = c && flagOf(c.flag);
  if (!isDrawing(f)) throw new Refusal(404, 'Ce fanion n\'existe plus.');
  return new Response(flagSvg(f), { headers: { 'content-type': 'image/svg+xml', 'x-content-type-options': 'nosniff', 'cache-control': 'no-store' } });
}

/// Une mission réussie. Celle d'hier ou de la semaine passée compte encore quelques heures, pour les parties jouées hors ligne.
async function mission(request, env, me) {
  const { period, slot } = await readBody(request);
  const now = Date.now(), late = now - DAY / 2;
  const daily = [now, late].some((t) => period === `d${dayOf(t)}`), weekly = [now, late].some((t) => period === `w${weekOf(t)}`);
  if (!(daily && slot === 0) && !(weekly && Number.isInteger(slot) && slot >= 0 && slot < WEEKLY_SLOTS)) throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me), points = daily ? DAILY : WEEKLY;
  // Les points ne tombent que si la mission vient d'être inscrite, le tout d'un seul bloc.
  const fresh = 'NOT EXISTS (SELECT 1 FROM crew_missions WHERE player_id = ? AND period = ? AND slot = ?)';
  const key = [me.id, period, slot];
  await env.DB.batch([
    env.DB.prepare(`UPDATE crews SET points = points + ? WHERE id = ? AND ${fresh}`).bind(points, m.crew, ...key),
    env.DB.prepare(`UPDATE crew_members SET points = points + ? WHERE player_id = ? AND ${fresh}`).bind(points, me.id, ...key),
    env.DB.prepare('INSERT OR IGNORE INTO crew_missions (player_id, period, slot, at) VALUES (?, ?, ?, ?)').bind(...key, now),
    env.DB.prepare('DELETE FROM crew_missions WHERE player_id = ? AND at < ?').bind(me.id, now - 21 * DAY),
  ]);
  forgetAll();
  return view(env, me);
}

async function sign(request, env, me) {
  const { name, kind } = await readBody(request);
  if (!Number.isInteger(kind) || kind < 0 || kind >= SIGNS) throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me), p = await playerNamed(env, name);
  if ((await memberOf(env, p.id))?.crew !== m.crew) throw new Refusal(409, 'Ce joueur n\'est plus dans l\'équipage.');
  // Une seule invitation en coop en attente par ami : la nouvelle remplace l'ancienne.
  if (kind === COOP_INVITE) await env.DB.prepare('DELETE FROM crew_signs WHERE to_id = ? AND from_name = ? AND kind = ?').bind(p.id, me.name, kind).run();
  // Bloqué : rien ne part, sans le lui dire.
  if (await env.DB.prepare('SELECT 1 FROM crew_blocks WHERE player_id = ? AND blocked_id = ?').bind(p.id, me.id).first()) return json({ ok: true });
  // Au plus dix signes en attente chez quelqu'un.
  await env.DB.prepare('INSERT INTO crew_signs (to_id, from_name, kind, at) SELECT ?1, ?2, ?3, ?4 WHERE (SELECT COUNT(*) FROM crew_signs WHERE to_id = ?1) < 10')
    .bind(p.id, me.name, kind, Date.now()).run();
  if (kind !== COOP_INVITE) return json({ ok: true });
  // « push » faux : son téléphone ne sera pas prévenu, il verra l'invitation s'il ouvre le jeu à temps.
  return json({ ok: true, push: await notify(env, me, [p.id], 'invite') });
}

/// Chez un équipier : une caisse, ou un lieu de son port qui avance. Un par jour et par visiteur.
async function boost(request, env, me) {
  const { name, what } = await readBody(request);
  if (what !== 'caisse' && !SPEEDABLE.includes(what)) throw new Refusal(400, 'Demande illisible.');
  const m = await mustBelong(env, me), p = await playerNamed(env, name);
  if (p.id === me.id || (await memberOf(env, p.id))?.crew !== m.crew) throw new Refusal(409, 'Ce joueur n\'est plus dans l\'équipage.');
  const town = await env.DB.prepare('SELECT data FROM towns WHERE player_id = ?').bind(p.id).first();
  if (!town || (what !== 'caisse' && !JSON.parse(town.data).l?.[what])) throw new Refusal(409, 'Ce port n\'est pas ouvert aux visites.');
  const day = dayOf(Date.now());
  const r = await env.DB.prepare(
    `INSERT OR IGNORE INTO boosts (from_id, day, to_id, from_name, what) SELECT ?1, ?2, ?3, ?4, ?5
     WHERE (SELECT COUNT(*) FROM boosts WHERE to_id = ?3 AND day = ?2) < ${MAX_BOOSTS}`,
  ).bind(me.id, day, p.id, me.name, what).run();
  if (!r.meta.changes) {
    const mine = await env.DB.prepare('SELECT 1 FROM boosts WHERE from_id = ? AND day = ?').bind(me.id, day).first();
    throw new Refusal(409, mine ? 'Tu as déjà donné ton coup de pouce aujourd\'hui.' : 'Ce port a reçu assez de coups de pouce pour aujourd\'hui.');
  }
  await env.DB.prepare('DELETE FROM boosts WHERE day < ?').bind(day - 7).run();
  return json({ ok: true });
}

/// Mutinerie : si le chef est inactif depuis plus de 7 jours, les membres votent pour le remplacer.
async function mutiny(env, me) {
  if (!me) throw new Refusal(401, 'Connecte-toi d\'abord.');
  const m = await env.DB.prepare('SELECT crew_id AS crew, chief FROM crew_members WHERE player_id = ?').bind(me.id).first();
  if (!m) throw new Refusal(404, 'Tu n\'es dans aucun équipage.');
  if (m.chief) throw new Refusal(400, 'Tu es déjà le chef de cet équipage.');
  const chief = await env.DB.prepare(
    `SELECT cm.player_id AS id, (SELECT MAX(slot) * 600000 FROM activity a WHERE a.player_id = cm.player_id) AS last_seen
     FROM crew_members cm WHERE cm.crew_id = ? AND cm.chief = 1`,
  ).bind(m.crew).first();
  const weekMs = 7 * 86400_000;
  if (!chief || (chief.last_seen && Date.now() - chief.last_seen < weekMs)) {
    throw new Refusal(400, 'La mutinerie n\'est possible que si le chef est inactif depuis plus d\'une semaine.');
  }
  await env.DB.prepare(
    'INSERT OR IGNORE INTO crew_mutiny_votes (crew_id, player_id, at) VALUES (?, ?, ?)',
  ).bind(m.crew, me.id, Date.now()).run();
  const [membersRow, votesRow] = await Promise.all([
    env.DB.prepare('SELECT COUNT(*) AS n FROM crew_members WHERE crew_id = ?').bind(m.crew).first(),
    env.DB.prepare('SELECT COUNT(*) AS n FROM crew_mutiny_votes WHERE crew_id = ?').bind(m.crew).first(),
  ]);
  const total = Math.max(1, (membersRow?.n ?? 1) - 1);
  const needed = Math.max(1, Math.ceil(total / 2));
  const votes = votesRow?.n ?? 0;
  if (votes >= needed) {
    await env.DB.batch([
      env.DB.prepare('UPDATE crew_members SET chief = 0 WHERE crew_id = ? AND chief = 1').bind(m.crew),
      env.DB.prepare('UPDATE crew_members SET chief = 1 WHERE crew_id = ? AND player_id = ?').bind(m.crew, me.id),
      env.DB.prepare('DELETE FROM crew_mutiny_votes WHERE crew_id = ?').bind(m.crew),
    ]);
    return json({ ok: true, won: true, votes, needed });
  }
  return json({ ok: true, won: false, votes, needed });
}

/// Une action change quelque chose : ce qui était gardé est oublié avant de répondre.
const changes = (run) => () => {
  forgetAll();
  return run();
};

export const crewRoute = (at, request, env, me) => ({
  'POST /api/crew/live': () => live(request, env, me),
  'POST /api/crew/create': changes(() => create(request, env, me)),
  'POST /api/crew/invite': () => invite(request, env, me),
  'POST /api/crew/join': changes(() => join(request, env, me)),
  'POST /api/crew/link': () => link(env, me),
  'POST /api/crew/unlink': () => unlink(env, me),
  'POST /api/crew/enter': changes(() => enter(request, env, me)),
  'POST /api/crew/decline': () => decline(request, env, me),
  'POST /api/crew/leave': changes(() => leave(env, me)),
  'POST /api/crew/kick': changes(() => kick(request, env, me)),
  'POST /api/crew/find': () => find(env, me),
  'POST /api/crew/all': () => all(env, me),
  'POST /api/crew/war': () => warView(env, me),
  'POST /api/crew/walkin': changes(() => walkIn(request, env, me)),
  'POST /api/crew/apply': () => apply(request, env, me),
  'POST /api/crew/request': changes(() => handleRequest(request, env, me)),
  'POST /api/crew/open': changes(() => setOpen(request, env, me)),
  'POST /api/crew/flag': changes(() => flag(request, env, me)),
  'POST /api/crew/report-flag': () => reportFlag(request, env, me),
  'POST /api/crew/mission': changes(() => mission(request, env, me)),
  'POST /api/crew/sign': () => sign(request, env, me),
  'POST /api/crew/boost': () => boost(request, env, me),
  'POST /api/crew/mutiny': changes(() => mutiny(env, me)),
})[at] ?? helpRoute(at, request, env, me) ?? chatRoute(at, request, env, me);

/// Suppression d'un compte : tout ce que les équipages savaient du joueur.
export const crewWipe = (env, me) => [
  ...exit(env, me.id),
  ...chatWipe(env, me),
  ...helpWipe(env, me),
  ...['coop_wins', 'crew_shared', 'war_scores', 'crew_week_locks', 'crew_mutiny_votes'].map((t) => env.DB.prepare(`DELETE FROM ${t} WHERE player_id = ?`).bind(me.id)),
  env.DB.prepare('DELETE FROM crew_invites WHERE player_id = ? OR by_name = ?').bind(me.id, me.name),
  env.DB.prepare('DELETE FROM crew_signs WHERE to_id = ? OR from_name = ?').bind(me.id, me.name),
  env.DB.prepare('DELETE FROM boosts WHERE to_id = ? OR from_id = ?').bind(me.id, me.id),
  ...['crew_missions', 'presence', 'crew_kicked'].map((t) => env.DB.prepare(`DELETE FROM ${t} WHERE player_id = ?`).bind(me.id)),
];

/// Le profil public part avec la partie. Absent (ancienne version du jeu, ou rien de neuf) : rien ne change.
export async function writeProfile(env, playerId, profile, now) {
  if (profile === null || typeof profile !== 'object' || typeof profile.look !== 'object') return;
  const look = JSON.stringify(profile.look), data = JSON.stringify(profile.data ?? {});
  if (look.length > 200 || data.length > MAX_PROFILE) return;
  await env.DB.prepare(
    'INSERT INTO profiles (player_id, at, look, data) VALUES (?, ?, ?, ?) ON CONFLICT (player_id) DO UPDATE SET at = excluded.at, look = excluded.look, data = excluded.data',
  ).bind(playerId, now, look, data).run();
}

export async function readProfile(url, env) {
  const { key } = checkName(url.searchParams.get('name'));
  const p = key && await env.DB.prepare(
    `SELECT p.name, f.data, c.name AS crew, c.points, ${SHOWN_FLAG} AS flag, t.player_id IS NOT NULL AS port,
            (SELECT MAX(slot) * 600000 FROM activity a WHERE a.player_id = p.id) AS last_seen
     FROM players p JOIN profiles f ON f.player_id = p.id LEFT JOIN crew_members m ON m.player_id = p.id
     LEFT JOIN crews c ON c.id = m.crew_id ${FLAG_AUTHOR} LEFT JOIN towns t ON t.player_id = p.id WHERE p.name_key = ? AND p.banned = 0`,
  ).bind(key).first();
  if (!p) throw new Refusal(404, 'Ce joueur n\'a pas encore de profil : il apparaîtra à sa prochaine partie.');
  return json({
    name: p.name,
    port: !!p.port,
    lastSeen: p.last_seen ?? null,
    crew: p.crew ? { name: p.crew, level: levelOf(p.points), flag: flagOf(p.flag) } : null,
    data: JSON.parse(p.data),
  });
}
