import { worn } from './coop.js';
import { json, readBody, Refusal } from './http.js';

/// Notifications Android, envoyées par Firebase. Sans le secret FCM_SERVICE_ACCOUNT (la clé du compte de service),
/// rien ne part et le reste du jeu marche comme avant.

// Temps pendant lequel Firebase garde une notification pour un téléphone éteint ou sans réseau (28 jours au plus).
const KINDS = { team: 2_419_200, dm: 2_419_200, invite: 1800, admin: 604_800, help: 3600, helper: 3600 };
/// L'appel à l'aide suit le réglage des invitations en coop, et seuls les jeux qui savent l'afficher (v 3) le reçoivent.
const SETTING = { help: 'invite', helper: 'invite' };
/// Le rattrapage (POST /api/push/missed) ne remonte pas plus loin.
const CATCH_UP = 7 * 86_400_000;
const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const MAX_DEVICES = 5;

function accountOf(env) {
  try {
    const a = JSON.parse(env.FCM_SERVICE_ACCOUNT);
    return a.project_id && a.client_email && a.private_key ? a : null;
  } catch {
    return null;
  }
}

/// Le téléphone annonce son adresse de notification et ce qu'il veut recevoir.
async function register(request, env, me) {
  const b = await readBody(request);
  if (typeof b.token !== 'string' || !/^[\w:.-]{20,400}$/.test(b.token)) throw new Refusal(400, 'Demande illisible.');
  const on = (k) => (b[k] === false ? 0 : 1);
  await env.DB.batch([
    env.DB.prepare(
      `INSERT INTO push_devices (token, player_id, session, team, dm, invite, lang, at, v) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (token) DO UPDATE SET player_id = excluded.player_id, session = excluded.session, team = excluded.team,
       dm = excluded.dm, invite = excluded.invite, lang = excluded.lang, at = excluded.at, v = excluded.v`,
    ).bind(b.token, me.id, me.tokenHash, on('team'), on('dm'), on('invite'), b.lang === 'en' ? 'en' : 'fr', Date.now(), b.v === 3 || b.v === 2 ? b.v : 1),
    env.DB.prepare(
      `DELETE FROM push_devices WHERE player_id = ?1 AND token NOT IN
       (SELECT token FROM push_devices WHERE player_id = ?1 ORDER BY at DESC LIMIT ${MAX_DEVICES})`,
    ).bind(me.id),
  ]);
  return json({ ok: true });
}

/// Prévient les joueurs à qui le tableau de bord vient d'écrire (message ou cadeau). Appelé chaque minute par le
/// Worker du direct : ouvert à tous sans risque, car il n'envoie que ce qui attend dans la base, une seule fois.
export async function notifyGifts(env) {
  const account = accountOf(env);
  if (!account) return json({ ok: true });
  const { results } = await env.DB.prepare(
    `UPDATE gifts SET notified_at = ? WHERE id IN (SELECT id FROM gifts WHERE notified_at IS NULL ORDER BY id LIMIT 100)
     AND notified_at IS NULL RETURNING id, player_id, message, claimed_at`,
  ).bind(Date.now()).all();
  for (const gift of results.sort((a, b) => a.id - b.id)) {
    if (gift.claimed_at) continue; // Déjà lu dans le jeu.
    try {
      const { results: devices } = await env.DB.prepare(
        'SELECT d.token, d.lang FROM push_devices d JOIN sessions s ON s.token_hash = d.session WHERE d.player_id = ? AND d.v >= 2',
      ).bind(gift.player_id).all();
      if (devices.length) await send(env, account, devices, 'admin', { from: 'Snibaw', face: '', text: gift.message });
    } catch (e) {
      console.error('notification', e);
    }
  }
  return json({ ok: true });
}

/// Filet de secours si Firebase n'a rien livré : le téléphone demande de temps en temps, jeu fermé, les messages reçus
/// depuis qu'il a quitté l'écran (android/…/MailCheck.kt). Le dernier de chaque conversation suffit. [ago] est une durée,
/// pour ne pas dépendre de l'horloge du téléphone.
async function missed(request, env, me) {
  const b = await readBody(request);
  if (!Number.isFinite(b.ago) || b.ago < 0) throw new Refusal(400, 'Demande illisible.');
  if (me.banned) return json({ messages: [] });
  const { results } = await env.DB.prepare(
    `SELECT x.text, x.at, x.to_id, p.name, f.look, c.name AS crew FROM crew_messages x
     JOIN players p ON p.id = x.player_id JOIN crews c ON c.id = x.crew_id LEFT JOIN profiles f ON f.player_id = p.id
     WHERE x.crew_id = (SELECT crew_id FROM crew_members WHERE player_id = ?1) AND x.player_id <> ?1 AND x.at > ?2
     AND ((x.to_id = ?1 AND ?3) OR (x.to_id IS NULL AND ?4)) AND p.banned = 0
     AND x.player_id NOT IN (SELECT blocked_id FROM crew_blocks WHERE player_id = ?1) ORDER BY x.id DESC LIMIT 100`,
  ).bind(me.id, Date.now() - Math.min(b.ago, CATCH_UP), b.dm === false ? 0 : 1, b.team === false ? 0 : 1).all();
  const latest = new Map();
  for (const m of results) {
    const key = m.to_id ? `dm:${m.name}` : 'team';
    if (!latest.has(key)) latest.set(key, m);
  }
  return json({
    // « from » : pour les jeux pas encore mis à jour.
    messages: [...latest.values()].reverse().map((m) => ({ from: m.name, ...payload(m.to_id ? 'dm' : 'team', b.lang, {
      from: m.name, text: m.text, face: worn(m.look ? JSON.parse(m.look) : {}), crew: m.crew, at: m.at,
    }) })),
  });
}

export const pushRoute = (at, request, env, me) => ({
  'POST /api/push': () => register(request, env, me),
  'POST /api/push/missed': () => missed(request, env, me),
})[at];

/// Prévient les joueurs [to] que [me] leur a écrit ([kind] « team » ou « dm ») ou les invite (« invite »). Qui a bloqué
const _teamThrottle = new Map();
const TEAM_COOLDOWN = 5 * 60_000;

/// [me] ne reçoit rien. Renvoie vrai si un téléphone va être prévenu. Pour un message, l'envoi ne fait attendre personne ;
/// pour une invitation, on attend la réponse de Firebase pour dire à celui qui invite si elle est vraiment partie.
export async function notify(env, me, to, kind, text = '', at = Date.now(), boss = '') {
  const account = accountOf(env);
  if (!account || !to.length) return false;
  try {
    let targets = to;
    if (kind === 'team') {
      const crewRow = await env.DB.prepare('SELECT crew_id FROM crew_members WHERE player_id = ?').bind(me.id).first();
      if (crewRow) {
        const last = _teamThrottle.get(crewRow.crew_id) ?? 0;
        if (at - last < TEAM_COOLDOWN) return false;
        _teamThrottle.set(crewRow.crew_id, at);
      }
      const { results: online } = await env.DB.prepare(
        `SELECT player_id FROM presence WHERE player_id IN (${to.map(() => '?')}) AND at > ?`,
      ).bind(...to, at - 50_000).all();
      const onlineIds = new Set(online.map((r) => r.player_id));
      targets = to.filter((id) => !onlineIds.has(id));
      if (!targets.length) return false;
    }
    const { results } = await env.DB.prepare(
      `SELECT d.token, d.lang FROM push_devices d JOIN sessions s ON s.token_hash = d.session
       WHERE d.player_id IN (${targets.map(() => '?')}) AND d.${SETTING[kind] ?? kind} = 1 AND d.v >= ${SETTING[kind] ? 3 : 2}
       AND NOT EXISTS (SELECT 1 FROM crew_blocks b WHERE b.player_id = d.player_id AND b.blocked_id = ?)`,
    ).bind(...targets, me.id).all();
    if (!results.length) return false;
    // Ce que la notification montre : le marin de l'expéditeur, et le nom de son équipage.
    const who = await env.DB.prepare(
      `SELECT f.look, c.name AS crew FROM players p LEFT JOIN profiles f ON f.player_id = p.id
       LEFT JOIN crew_members m ON m.player_id = p.id LEFT JOIN crews c ON c.id = m.crew_id WHERE p.id = ?`,
    ).bind(me.id).first();
    const shown = { from: me.name, text, at, boss, face: worn(who?.look ? JSON.parse(who.look) : {}), crew: who?.crew ?? '' };
    const sending = send(env, account, results, kind, shown).catch((e) => (console.error('notification', e), false));
    if (kind === 'invite' || !env.later) return await sending;
    await env.later(sending);
    return true;
  } catch (e) {
    // Une notification manquée ne doit jamais faire échouer le message ou l'invitation.
    console.error('notification', e);
    return false;
  }
}

function words(kind, lang, { from, text, crew }) {
  const en = lang === 'en';
  if (kind === 'admin') return [from, text || (en ? 'A present for you!' : 'Un cadeau pour toi !')];
  if (kind === 'invite') return [from, en ? 'Invites you to co-op' : "T'invite en coop"];
  if (kind === 'help') {
    return en
      ? [`${from} needs help!`, `${text || 'A boss'} is too strong. Tap to join.`]
      : [`${from} a besoin d'aide !`, `${text || 'Un boss'} lui résiste. Touche pour venir.`];
  }
  if (kind === 'helper') return en ? [`${from} is coming to help`, 'You can start the fight.'] : [`${from} vient t'aider`, 'Tu peux lancer le combat.'];
  if (kind === 'team') return [crew || (en ? 'Crew' : 'Équipage'), `${from}${en ? '' : ' '}: ${text}`];
  return [from, text];
}

/// Les données d'une notification, envoyées telles quelles : c'est le jeu qui la dessine (android/…/Push.kt).
/// Firebase refuse tout l'envoi si une clé s'appelle « from » ou « message_type », ou commence par « google. » ou
/// « gcm.notification. » : l'expéditeur est donc « who ».
/// [at] : l'heure du message, pour ne pas l'annoncer deux fois.
function payload(kind, lang, shown) {
  const [title, body] = words(kind, lang, shown);
  return { k: kind, who: shown.from, face: shown.face, text: kind === 'admin' ? body : shown.text, title, body, ...(shown.boss ? { boss: shown.boss } : {}), at: String(shown.at ?? Date.now()) };
}

async function send(env, account, devices, kind, shown) {
  const auth = `Bearer ${await accessToken(account)}`;
  const sent = await Promise.all(devices.map(async (d) => {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: 'POST',
      headers: { authorization: auth, 'content-type': 'application/json' },
      body: JSON.stringify({ message: { token: d.token, data: payload(kind, d.lang, shown), android: { priority: 'HIGH', ttl: `${KINDS[kind]}s` } } }),
    });
    // Jeu désinstallé : cette adresse ne servira plus.
    if (r.status === 404) await env.DB.prepare('DELETE FROM push_devices WHERE token = ?').bind(d.token).run();
    else if (!r.ok) console.error('notification', r.status, await r.text());
    return r.ok;
  }));
  return sent.includes(true);
}

let cached = null;

const base64url = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const encode = (o) => base64url(new TextEncoder().encode(JSON.stringify(o)));

/// Le jeton d'accès de Google, obtenu avec la clé du compte de service et gardé tant qu'il vaut.
async function accessToken(account) {
  const now = Math.floor(Date.now() / 1000);
  if (cached?.who === account.client_email && cached.until > now + 60) return cached.token;
  const der = Uint8Array.from(atob(account.private_key.replace(/-----[^-]+-----|\s/g, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const unsigned = `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode({
    iss: account.client_email, scope: SCOPE, aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600,
  })}`;
  const signature = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned));
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${unsigned}.${base64url(signature)}` }),
  });
  if (!r.ok) throw new Error(`Google refuse la clé des notifications (${r.status})`);
  const j = await r.json();
  cached = { who: account.client_email, token: j.access_token, until: now + j.expires_in };
  return cached.token;
}
