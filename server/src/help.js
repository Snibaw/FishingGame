import { post } from './chat.js';
import { json, readBody, Refusal } from './http.js';
import { notify } from './push.js';

/// Appel à l'aide contre un boss : on a perdu, l'équipage vient combattre avec nous. Le serveur ne tient que l'appel et
/// la liste de ceux qui attendent ; le combat lui-même passe par le direct, comme une plongée à plusieurs.
const MAX_ALLIES = 3;
const LIFE = 3_600_000;
/// Un allié qui n'a pas regardé l'écran d'attente depuis ce temps n'est pas emmené. Il le signale toutes les 4 s.
const HERE = 20_000;
/// On ne réécrit sa présence qu'après ce délai : les écritures sont comptées.
const SEEN_EVERY = 8_000;

const crewOf = async (env, me) =>
  (await env.DB.prepare('SELECT crew_id AS crew FROM crew_members WHERE player_id = ?').bind(me.id).first())?.crew;

/// Les appels en cours de mon équipage, pour le signe de vie : un appel lancé n'y est plus.
export async function helpCalls(env, crew, me) {
  const { results } = await env.DB.prepare(
    `SELECT h.message_id AS message, h.boss, h.world, h.apex, h.at, h.allies, p.name, p.id = ?3 AS mine
     FROM crew_help h JOIN players p ON p.id = h.player_id
     JOIN crew_members m ON m.player_id = h.player_id AND m.crew_id = h.crew_id
     WHERE h.crew_id = ?1 AND h.at > ?2 AND h.launched IS NULL AND p.banned = 0
     AND h.player_id NOT IN (SELECT blocked_id FROM crew_blocks WHERE player_id = ?3)`,
  ).bind(crew, Date.now() - LIFE, me.id).all();
  return results.map((r) => shown(r));
}

function shown(r) {
  const now = Date.now();
  return {
    by: r.name,
    mine: !!r.mine,
    message: r.message,
    boss: r.boss,
    world: r.world,
    apex: !!r.apex,
    left: Math.max(0, r.at + LIFE - now),
    allies: Object.entries(JSON.parse(r.allies)).map(([name, seen]) => ({ name, here: now - seen < HERE })),
  };
}

const find = (env, me, crew, by) => env.DB.prepare(
  `SELECT h.player_id AS player, h.message_id AS message, h.boss, h.world, h.apex, h.at, h.allies, h.launched, p.name, p.id = ?3 AS mine
   FROM crew_help h JOIN players p ON p.id = h.player_id
   JOIN crew_members m ON m.player_id = h.player_id AND m.crew_id = h.crew_id
   WHERE h.crew_id = ?1 AND p.name = ?2 AND h.at > ?4 AND (h.launched IS NULL OR h.launched <> '[]')`,
).bind(crew, by, me.id, Date.now() - LIFE).first();

/// L'appel tel que le jeu l'attend. [help] null : il n'existe plus.
const answer = (r) => json({ help: r ? { ...shown(r), ...(r.launched ? { launched: JSON.parse(r.launched) } : {}) } : null });

/// { op: 'ask' | 'cancel' | 'state' | 'join' | 'leave' | 'launch', by, boss, world, apex, name, text }
async function help(request, env, me) {
  const b = await readBody(request);
  const crew = await crewOf(env, me);
  if (!crew) throw new Refusal(409, 'Tu n\'es plus dans cet équipage.');

  if (b.op === 'ask') {
    if (typeof b.boss !== 'string' || !/^\w{1,40}$/.test(b.boss) || !Number.isInteger(b.world) || b.world < 0 || b.world > 7) {
      throw new Refusal(400, 'Demande illisible.');
    }
    if (b.apex === true) {
      throw new Refusal(400, 'Pas d\'appel à l\'aide sur un boss Apex.');
    }
    const now = Date.now();
    const last = await env.DB.prepare('SELECT at FROM crew_help WHERE player_id = ?').bind(me.id).first();
    if (last && now - last.at < LIFE) {
      throw new Refusal(429, 'Tu ne peux demander de l\'aide qu\'une fois par heure.');
    }
    const message = await post(env, me, crew, b.text, null, true);
    await env.DB.prepare(
      `INSERT OR REPLACE INTO crew_help (player_id, crew_id, message_id, boss, world, apex, at, allies, launched)
       VALUES (?, ?, ?, ?, ?, ?, ?, '{}', NULL)`,
    ).bind(me.id, crew, message, b.boss, b.world, b.apex === true ? 1 : 0, now).run();
    const { results } = await env.DB.prepare('SELECT player_id AS id FROM crew_members WHERE crew_id = ? AND player_id <> ?').bind(crew, me.id).all();
    await notify(env, me, results.map((m) => m.id), 'help', typeof b.name === 'string' ? b.name.slice(0, 60) : '', now, b.boss);
    return answer(await find(env, me, crew, me.name));
  }

  if (b.op === 'cancel') {
    // Garde l'heure du dernier appel pour que « annuler » ne contourne pas la limite d'une fois par heure.
    await env.DB.prepare("UPDATE crew_help SET launched = '[]' WHERE player_id = ?").bind(me.id).run();
    return answer(null);
  }

  const by = typeof b.by === 'string' ? b.by : me.name;
  const r = await find(env, me, crew, by);
  if (!r) return answer(null);
  const allies = JSON.parse(r.allies);
  const now = Date.now();
  const save = () => env.DB.prepare('UPDATE crew_help SET allies = ? WHERE player_id = ? AND at = ?').bind(JSON.stringify(allies), r.player, r.at).run();

  if (b.op === 'launch') {
    if (!r.mine) throw new Refusal(403, 'Demande illisible.');
    const going = Object.keys(allies).filter((n) => now - allies[n] < HERE);
    if (!going.length) throw new Refusal(409, 'Aucun allié n\'attend en ce moment.');
    r.launched = JSON.stringify(going);
    await env.DB.prepare('UPDATE crew_help SET launched = ? WHERE player_id = ?').bind(r.launched, me.id).run();
    return answer(r);
  }

  if (!r.mine && !r.launched) {
    if (b.op === 'join') {
      const first = !(me.name in allies);
      if (first && Object.keys(allies).length >= MAX_ALLIES) throw new Refusal(409, 'Il y a déjà assez d\'alliés.');
      allies[me.name] = now;
      await save();
      if (first) await notify(env, me, [r.player], 'helper', '', now, r.boss);
    } else if (b.op === 'leave') {
      delete allies[me.name];
      await save();
    } else if (b.op === 'state' && me.name in allies && now - allies[me.name] > SEEN_EVERY) {
      allies[me.name] = now;
      await save();
    }
    r.allies = JSON.stringify(allies);
  }
  return answer(r);
}

export const helpRoute = (at, request, env, me) => ({
  'POST /api/crew/help': () => help(request, env, me),
})[at];

/// Suppression d'un compte.
export const helpWipe = (env, me) => [env.DB.prepare('DELETE FROM crew_help WHERE player_id = ?').bind(me.id)];
