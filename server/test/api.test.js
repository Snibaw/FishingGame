import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createHash, generateKeyPairSync, sign } from 'node:crypto';
import { mkdirSync, mkdtempSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { checkName } from '../src/names.js';

const PORT = 8791;
const wrangler = join(import.meta.dirname, '../node_modules/.bin/wrangler');
const cwd = join(import.meta.dirname, '..');
const state = mkdtempSync(join(tmpdir(), 'fe-serveur-'));
let server;

// Un faux Google : ses clés publiques, et des jetons signés avec sa clé privée.
const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const certs = createServer((_, res) => res.end(JSON.stringify({ keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'k1' }] })));
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const SECRET = 's'.repeat(50);
function googleToken(sub, claims = {}, key = privateKey, head = {}) {
  const text = `${b64({ alg: 'RS256', kid: 'k1', ...head })}.${b64({
    iss: 'https://accounts.google.com', aud: 'essai-client', sub, exp: Date.now() / 1000 + 600,
    nonce: createHash('sha256').update(SECRET).digest('hex'), ...claims })}`;
  return `${text}.${sign('sha256', Buffer.from(text), key).toString('base64url')}`;
}

before(async () => {
  mkdirSync(join(cwd, '../build/web'), { recursive: true });
  execFileSync(wrangler, ['d1', 'migrations', 'apply', 'DB', '--local', '--persist-to', state], { cwd, env: { ...process.env, CI: '1' } });
  await new Promise((r) => certs.listen(0, '127.0.0.1', r));
  server = spawn(wrangler, ['pages', 'dev', '--port', String(PORT), '--persist-to', state,
    '--binding', 'GOOGLE_CLIENT_ID=essai-client', '--binding', `GOOGLE_CERTS=http://127.0.0.1:${certs.address().port}`], { cwd, stdio: 'ignore', detached: true });
  for (let i = 0; i < 100; i++) {
    try {
      if ((await fetch(`http://127.0.0.1:${PORT}/api/boards`)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error('le serveur de test ne démarre pas');
});
after(() => {
  certs.close();
  if (server) process.kill(-server.pid);
});

async function call(method, path, { token, ...body } = {}) {
  const r = await fetch(`http://127.0.0.1:${PORT}/api/${path}`, {
    method,
    headers: token ? { authorization: `Bearer ${token}` } : {},
    body: method === 'GET' || method === 'DELETE' ? undefined : JSON.stringify(body),
  });
  return { status: r.status, ...(await r.json()) };
}

// Un très grand nombre, que JavaScript arrondirait en le relisant.
const DATA = '{"xp":12,"bestiary":{},"gold":8999999999999999999}';
let pushes = 0;
const put = (token, base, extra = {}) =>
  call('PUT', 'save', { token, base, fmt: 1, level: 3, gold: 100, ascensions: 0, push: `essai${++pushes}xx`, data: DATA, ...extra });

test('pseudos', () => {
  for (const ok of ['Romain', 'Éloïse 2', 'Violette', 'Unique', 'Jean-Luc']) assert.ok(checkName(ok).name, ok);
  for (const ko of ['ab', '', null, 'x'.repeat(17), '<b>Bob', '---', 'P u t e', 'N1que<']) assert.ok(checkName(ko).error, String(ko));
  assert.equal(checkName(' Élo  ïse ').key, checkName('eloise').key);
});

test('un compte, deux appareils, aucune partie écrasée', async () => {
  const a = await call('POST', 'register', { name: 'Marin', device: 'Android' });
  assert.equal(a.status, 201);
  assert.match(a.code, /^(\w{4}-){3}\w{4}$/);
  assert.equal((await call('POST', 'register', { name: 'MARÎN' })).status, 409);
  assert.equal((await call('POST', 'login', { code: 'AAAA-AAAA-AAAA-AAAA' })).status, 404);

  const b = await call('POST', 'login', { code: a.code.toLowerCase().replaceAll('-', ' '), device: 'Navigateur' });
  assert.equal(b.name, 'Marin');
  assert.equal((await call('GET', 'save', { token: b.token })).rev, 0);
  assert.equal((await put(a.token, 0)).rev, 1);
  const got = await call('GET', 'save?since=0', { token: b.token });
  assert.equal(got.data, DATA);
  assert.equal(got.device, 'Android');
  assert.equal((await call('GET', 'save?since=1', { token: b.token })).data, undefined);

  // Les deux partent de la même version : le deuxième envoi est refusé.
  assert.equal((await put(b.token, 1, { push: 'monEnvoi123' })).rev, 2);
  const late = await put(a.token, 1);
  assert.deepEqual([late.status, late.rev, late.push], [409, 2, 'monEnvoi123']);
  assert.equal((await put(a.token, 0)).status, 409);
  // Une version du jeu plus ancienne n'abîme pas une partie plus récente.
  assert.equal((await put(b.token, 2, { fmt: 5 })).rev, 3);
  assert.equal((await put(a.token, 3, { fmt: 4 })).status, 426);
  assert.equal((await call('GET', 'save', { token: a.token })).rev, 3);
});

test('demandes refusées', async () => {
  const { token } = await call('POST', 'register', { name: 'Filou' });
  assert.equal((await call('GET', 'save')).status, 401);
  assert.equal((await call('GET', 'save', { token: 'x'.repeat(40) })).status, 401);
  for (const bad of [{ data: 'nul' }, { data: '{}' }, { data: 'null' }, { level: -1 }, { gold: 1e301 }, { fmt: 'a' }, { push: '' }, { push: undefined }]) {
    assert.equal((await put(token, 0, bad)).status, 400, JSON.stringify(bad));
  }
  assert.equal((await put(token, 0, { data: `{"xp":1,"bestiary":{},"n":"${'a'.repeat(1_500_000)}"}` })).status, 413);
  assert.equal((await call('GET', 'nimporte', { token })).status, 404);
});

test('classement : triche ignorée, record gardé, rang au-delà des 25 premiers', async () => {
  const all = [];
  for (let i = 0; i < 27; i++) {
    const p = await call('POST', 'register', { name: `Rang ${i}` });
    await put(p.token, 0, { scores: { rank_depth: 1000 - i, rank_worlds: 99, inconnu: 5, rank_gold: 9e18 } });
    all.push(p);
  }
  await put(all[0].token, 1, { scores: { rank_depth: 10 } });
  const { boards } = await call('GET', 'boards', { token: all[26].token });
  assert.equal(boards.rank_depth.rows.length, 25);
  assert.deepEqual(boards.rank_depth.rows[0], { name: 'Rang 0', value: 1000, me: false });
  assert.equal(boards.rank_depth.rank, 27);
  assert.equal(boards.rank_worlds.rows.length, 0);
  assert.equal((await call('GET', 'boards', { token: all[3].token })).boards.rank_depth.rows[3].me, true);
});

test('visites : le port public d\'un joueur, ouvert, fermé ou effacé', async () => {
  const p = await call('POST', 'register', { name: 'Port Éloi' });
  const visit = () => call('GET', `town?name=${encodeURIComponent('port eloi')}`);
  assert.equal((await visit()).status, 404);
  await put(p.token, 0, { town: { n: 12, l: { casiers: [1, 2, 3] } } });
  assert.deepEqual(await visit(), { status: 200, name: 'Port Éloi', town: { n: 12, l: { casiers: [1, 2, 3] } } });
  // Une ancienne version du jeu, un port illisible ou trop lourd : le port connu reste.
  await put(p.token, 1);
  await put(p.token, 2, { town: 'x' });
  await put(p.token, 3, { town: { a: 'x'.repeat(9000) } });
  assert.equal((await visit()).town.n, 12);
  await put(p.token, 4, { town: null });
  assert.equal((await visit()).status, 404);
  await put(p.token, 5, { town: { n: 13 } });
  assert.equal((await visit()).town.n, 13);
  await call('DELETE', 'account', { token: p.token });
  assert.equal((await visit()).status, 404);
  assert.equal((await call('GET', 'town')).status, 404);
});

test('changer de pseudo, se déconnecter, tout supprimer', async () => {
  const p = await call('POST', 'register', { name: 'Avant' });
  await put(p.token, 0, { scores: { rank_combo_v2: 7 } });
  assert.equal((await call('POST', 'rename', { token: p.token, name: 'marin' })).status, 409);
  assert.equal((await call('POST', 'rename', { token: p.token, name: 'Après' })).name, 'Après');
  const q = await call('POST', 'login', { code: p.code });
  await call('POST', 'logout', { token: q.token });
  assert.equal((await call('GET', 'save', { token: q.token })).status, 401);
  assert.equal((await call('DELETE', 'account', { token: p.token })).ok, true);
  assert.equal((await call('GET', 'save', { token: p.token })).status, 401);
  assert.equal((await call('POST', 'login', { code: p.code })).status, 404);
  assert.equal((await call('GET', 'boards')).boards.rank_combo_v2.rows.length, 0);
});

test('Google : créer, retrouver, relier, délier', async () => {
  const go = (sub, extra = {}) => call('POST', 'google', { secret: SECRET, idToken: googleToken(sub), ...extra });
  assert.equal((await go('111')).unknown, true);
  const a = await go('111', { name: 'Goéland', device: 'Android' });
  assert.deepEqual([a.status, a.google], [201, true]);
  const b = await go('111');
  assert.equal(b.id, a.id);
  assert.equal((await call('GET', 'save', { token: b.token })).google, true);

  // Un compte avec code se relie à Google, mais pas à un Google déjà pris.
  const c = await call('POST', 'register', { name: 'Codeur' });
  const link = (sub) => call('POST', 'google', { token: c.token, secret: SECRET, idToken: googleToken(sub) });
  assert.equal((await link('111')).status, 409);
  assert.equal((await link('222')).google, true);
  assert.equal((await go('222')).id, c.id);

  // Nouveau code : l'ancien ne marche plus.
  const { code } = await call('POST', 'code', { token: c.token });
  assert.equal((await call('POST', 'login', { code: c.code })).status, 404);
  assert.equal((await call('POST', 'login', { code })).google, true);
  assert.equal((await call('DELETE', 'google', { token: c.token })).google, false);
  assert.equal((await go('222')).unknown, true);

  assert.equal((await call('DELETE', 'account', { token: a.token })).ok, true);
  assert.equal((await go('111')).unknown, true);
});

test('Google : jetons refusés', async () => {
  const other = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey;
  const good = googleToken('333');
  const bad = [
    googleToken('333', { aud: 'autre' }), googleToken('333', { iss: 'https://pirate.test' }), googleToken('333', { exp: 1 }),
    googleToken('333', { nonce: 'x' }), googleToken('333', {}, other), googleToken('333', {}, privateKey, { alg: 'none' }),
    googleToken('333', {}, privateKey, { kid: 'inconnu' }), `${good}.x`, good.slice(0, -8), 'a.b.c', '', undefined,
  ];
  for (const idToken of bad) assert.equal((await call('POST', 'google', { secret: SECRET, idToken })).status, 403, String(idToken));
  assert.equal((await call('POST', 'google', { secret: 't'.repeat(50), idToken: good })).status, 403);
  assert.equal((await call('POST', 'google', { idToken: good })).status, 400);
});

test('Google : départ', async () => {
  const start = (q) => fetch(`http://127.0.0.1:${PORT}/api/google?${q}`, { redirect: 'manual' });
  const r = await start(`nonce=${'a'.repeat(64)}&state=web-${'b'.repeat(20)}`);
  const to = new URL(r.headers.get('location'));
  assert.equal(to.host, 'accounts.google.com');
  assert.equal(to.searchParams.get('scope'), 'openid');
  assert.match(to.searchParams.get('redirect_uri'), /\/connexion$/);
  assert.equal((await start('nonce=x&state=y')).status, 400);
});

test('testeur : seulement un compte marqué dans la base', async () => {
  const p = await call('POST', 'register', { name: 'Snibaw' });
  assert.equal((await call('GET', 'save', { token: p.token })).tester, undefined);
  execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--persist-to', state, '--command', `UPDATE players SET tester = 1 WHERE id = '${p.id}'`], { cwd });
  assert.equal((await call('GET', 'save', { token: p.token })).tester, true);
});

test('équipage : créer, inviter, rejoindre, missions, départ du chef', async () => {
  const [a, b, c] = await Promise.all(['Chef Un', 'Second Deux', 'Tiers Trois'].map((name) => call('POST', 'register', { name })));
  const live = (p, s = { k: 'home' }) => call('POST', 'crew/live', { token: p.token, s });
  assert.equal((await live(a)).crew, null);
  assert.equal((await call('POST', 'crew/create', { token: a.token, name: 'x' })).status, 400);
  assert.equal((await call('POST', 'crew/create', { token: a.token, name: 'Les Nazis' })).status, 400);
  const made = await call('POST', 'crew/create', { token: a.token, name: 'Les Vieux Loups' });
  assert.deepEqual([made.crew.name, made.crew.members.length, made.crew.members[0].chief], ['Les Vieux Loups', 1, true]);
  assert.equal((await call('POST', 'crew/create', { token: a.token, name: 'Encore Un' })).status, 409);
  assert.equal((await call('POST', 'crew/create', { token: b.token, name: 'les vieux LOUPS' })).status, 409);

  // Rejoindre demande une invitation.
  assert.equal((await call('POST', 'crew/invite', { token: a.token, name: 'Personne' })).status, 404);
  assert.equal((await call('POST', 'crew/invite', { token: a.token, name: 'second deux' })).name, 'Second Deux');
  const [inv] = (await live(b)).invites;
  assert.deepEqual([inv.name, inv.by, inv.level], ['Les Vieux Loups', 'Chef Un', 1]);
  assert.equal((await call('POST', 'crew/join', { token: c.token, id: inv.id })).status, 409);
  assert.equal((await call('POST', 'crew/join', { token: b.token, id: inv.id })).crew.members.length, 2);
  assert.equal((await call('POST', 'crew/join', { token: b.token, id: inv.id })).status, 409);

  // Présence : visible quand il donne signe de vie, absent quand il se cache.
  await live(b, { k: 'dive', d: 340 });
  const seen = async () => (await live(a)).crew.members.find((m) => m.name === 'Second Deux').state;
  assert.deepEqual(await seen(), { k: 'dive', d: 340 });
  await live(b, null);
  assert.equal(await seen(), null);
  assert.equal((await live(b, { k: 'x'.repeat(400) })).status, 400);

  // Une mission ne compte qu'une fois par joueur.
  const { day, week } = await live(b);
  const done = (p, period, slot) => call('POST', 'crew/mission', { token: p.token, period, slot });
  assert.equal((await done(b, `d${day}`, 0)).crew.points, 20);
  const twice = await done(b, `d${day}`, 0);
  assert.deepEqual([twice.crew.points, twice.done], [20, [`d${day}.0`]]);
  assert.equal((await done(b, `w${week}`, 2)).crew.points, 80);
  assert.equal((await done(a, `w${week}`, 2)).crew.points, 140);

  // Quêtes partagées : chacun apporte sa part, des totaux renvoyés ne comptent qu'une fois, le gain tombe une seule fois.
  const bring = async (p, w) => (await call('POST', 'crew/live', { token: p.token, s: { k: 'home' }, w: { week, ...w } })).crew;
  const boss = (c) => c.shared.find((q) => q.kind === 'boss');
  let crew = await bring(a, { boss: 10, prises: 5 });
  await bring(a, { boss: 10 });
  crew = await bring(a, { boss: 9 });
  assert.deepEqual([boss(crew).n, boss(crew).goal, boss(crew).done, crew.points], [10, 16, false, 140]);
  crew = await bring(b, { boss: 7 });
  assert.deepEqual([boss(crew).n, boss(crew).done, crew.points], [17, true, 220]);
  assert.deepEqual(boss(crew).by.map((x) => x.n), [10, 7]);
  assert.equal((await bring(b, { boss: 30 })).points, 220);
  for (const [p, s] of [[`d${day}`, 1], [`w${week}`, 3], [`d${day - 3}`, 0], [`w${week}`, 0.5], ['x', 0]]) assert.equal((await done(b, p, s)).status, 400, `${p} ${s}`);
  assert.equal((await done(c, `d${day}`, 0)).status, 409);

  // Petits signes, lus une seule fois.
  assert.equal((await call('POST', 'crew/sign', { token: a.token, name: 'Second Deux', kind: 1 })).ok, true);
  assert.equal((await call('POST', 'crew/sign', { token: a.token, name: 'Tiers Trois', kind: 1 })).status, 409);
  assert.deepEqual((await live(b)).signs, [{ name: 'Chef Un', kind: 1 }]);
  assert.deepEqual((await live(b)).signs, []);
  // Plusieurs invitations en coop du même ami n'en font qu'une.
  for (let i = 0; i < 3; i++) await call('POST', 'crew/sign', { token: a.token, name: 'Second Deux', kind: 4 });
  assert.deepEqual((await live(b)).signs, [{ name: 'Chef Un', kind: 4 }]);
  // Un coffre offert attend un jeu qui sait le recevoir : les anciennes versions ne le voient pas.
  assert.equal((await call('POST', 'crew/sign', { token: a.token, name: 'Second Deux', kind: 5 })).ok, true);
  assert.deepEqual((await live(b)).signs, []);
  assert.deepEqual((await call('POST', 'crew/live', { token: b.token, s: { k: 'home' }, g: 1 })).signs, [{ name: 'Chef Un', kind: 5 }]);
  assert.deepEqual((await call('POST', 'crew/live', { token: b.token, s: { k: 'home' }, g: 1 })).signs, []);

  // Fanion : réservé au chef, à partir du niveau 3.
  assert.equal((await call('POST', 'crew/flag', { token: b.token, flag: [0, 1, 2, 3] })).status, 403);
  assert.equal((await call('POST', 'crew/flag', { token: a.token, flag: [0, 1, 2, 3] })).status, 403);
  execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--persist-to', state, '--command', "UPDATE crews SET points = 500 WHERE name_key = 'lesvieuxloups'"], { cwd });
  assert.deepEqual((await call('POST', 'crew/flag', { token: a.token, flag: [0, 1, 2, 3] })).crew.flag, [0, 1, 2, 3]);
  assert.equal((await call('POST', 'crew/flag', { token: a.token, flag: ['<b>', 1, 2, 3] })).status, 400);

  // Le chef supprime son compte : l'équipage reste, un autre prend la tête.
  assert.equal((await call('POST', 'crew/kick', { token: b.token, name: 'Chef Un' })).status, 403);
  assert.equal((await call('DELETE', 'account', { token: a.token })).ok, true);
  const left = (await live(b)).crew;
  assert.deepEqual(left.members.map((m) => [m.name, m.chief]), [['Second Deux', true]]);
  assert.equal((await call('POST', 'crew/leave', { token: b.token })).crew, null);
  assert.equal((await call('POST', 'crew/create', { token: c.token, name: 'Les Vieux Loups' })).status, 200);
});

test('profil : envoyé avec la partie, effacé avec le compte', async () => {
  const p = await call('POST', 'register', { name: 'Profilé' });
  assert.equal((await call('GET', 'profile?name=profile')).status, 404);
  await put(p.token, 0, { profile: { look: { c: 'marin_mousse', n: 12 }, data: { n: 12 } } });
  await put(p.token, 1);
  const seen = await call('GET', 'profile?name=profile');
  assert.deepEqual([seen.name, seen.crew, seen.port, seen.data], ['Profilé', null, false, { n: 12 }]);
  assert.equal((await call('DELETE', 'account', { token: p.token })).ok, true);
  assert.equal((await call('GET', 'profile?name=profile')).status, 404);
});

test('équipage : inviter quelqu\'un qui en a déjà un, qui peut alors changer', async () => {
  const [a, b] = await Promise.all(['Hôte Uni', 'Parti Ailleurs'].map((name) => call('POST', 'register', { name })));
  await call('POST', 'crew/create', { token: a.token, name: 'Les Hôtes' });
  await call('POST', 'crew/create', { token: b.token, name: 'Le Solitaire' });
  const sent = await call('POST', 'crew/invite', { token: a.token, name: 'Parti Ailleurs' });
  assert.deepEqual([sent.name, sent.crew], ['Parti Ailleurs', 'Le Solitaire']);
  const [inv] = (await call('POST', 'crew/live', { token: b.token, s: null })).invites;
  assert.equal((await call('POST', 'crew/join', { token: b.token, id: inv.id })).status, 409);
  assert.equal((await call('POST', 'crew/join', { token: b.token, id: 'inconnu', swap: true })).status, 409);
  const joined = await call('POST', 'crew/join', { token: b.token, id: inv.id, swap: true });
  assert.deepEqual([joined.crew.name, joined.crew.members.length, joined.invites], ['Les Hôtes', 2, []]);
  // L'ancien équipage, resté vide, a disparu : son nom est libre.
  assert.equal((await call('POST', 'crew/create', { token: (await call('POST', 'register', { name: 'Nouveau Venu' })).token, name: 'Le Solitaire' })).status, 200);
});

test('« Nous écrire » : la demande est acceptée, avec ou sans compte', async () => {
  assert.equal((await call('POST', 'request', { message: 'Un souci', version: '1' })).status, 201);
  assert.equal((await call('POST', 'request', { message: '   ' })).status, 400);
});

test('cadeaux : réservés aux joueurs connectés', async () => {
  assert.equal((await call('POST', 'gifts/claim')).status, 401);
  const p = await call('POST', 'register', { name: 'Cadeau', device: 'x' });
  assert.deepEqual((await call('POST', 'gifts/claim', { token: p.token })).gifts, []);
});

test('cadeaux : la liaison d\'équipage prévient tant qu\'un message attend', async () => {
  const p = await call('POST', 'register', { name: 'Courrier', device: 'x' });
  const beat = () => call('POST', 'crew/live', { token: p.token, s: null });
  assert.equal((await beat()).mail, undefined);
  execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--persist-to', state, '--command',
    "INSERT INTO gifts (player_id, gold, scales, pearls, nacre, message, at) SELECT id, 0, 0, 0, 0, 'Coucou', 1 FROM players WHERE name_key = 'courrier'"], { cwd });
  assert.equal((await beat()).mail, true);
  // Pris mais pas encore affiché : redonné au même appareil, jusqu'à la confirmation.
  const take = () => call('POST', 'gifts/claim', { token: p.token, ack: true });
  const [gift] = (await take()).gifts;
  assert.equal((await take()).gifts[0].id, gift.id);
  assert.equal((await beat()).mail, true);
  // Un jeu plus ancien ne le reprend pas.
  assert.deepEqual((await call('POST', 'gifts/claim', { token: p.token })).gifts, []);
  assert.equal((await call('POST', 'gifts/seen', { token: p.token, ids: [gift.id] })).status, 200);
  assert.deepEqual((await take()).gifts, []);
  assert.equal((await beat()).mail, undefined);
});

test('banni : plus aucune interaction avec le serveur pour préserver le quota', async () => {
  const p = await call('POST', 'register', { name: 'Vaurien' });
  await put(p.token, 0, { scores: { rank_combo_v2: 99_999 }, town: { a: 1 } });
  const listed = async () => (await call('GET', 'boards')).boards.rank_combo_v2.rows.some((r) => r.name === 'Vaurien');
  assert.ok(await listed());
  execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--persist-to', state, '--command', "UPDATE players SET banned = 1 WHERE name_key = 'vaurien'"], { cwd });
  assert.equal((await call('POST', 'request', { token: p.token, message: 'encore moi' })).status, 403);
  assert.equal((await call('POST', 'crew/create', { token: p.token, name: 'Les bannis' })).status, 403);
  assert.equal((await call('GET', 'town?name=Vaurien')).status, 404);
  assert.ok(!(await listed()));
  assert.equal((await put(p.token, 1)).status, 403);
});

test('inviter par un lien : sans compte on voit qui invite, on change d\'équipage en le disant, et le lien s\'annule', async () => {
  const make = async (name, crew) => {
    const p = await call('POST', 'register', { name });
    if (crew) assert.equal((await call('POST', 'crew/create', { token: p.token, name: crew })).status, 200);
    return p;
  };
  const chef = await make('Lien Chef', 'Les Liens'), ami = await make('Lien Ami'), autre = await make('Lien Autre', 'Ailleurs');
  const enter = (p, code, extra) => call('POST', 'crew/enter', { token: p.token, code, ...extra });
  assert.equal((await call('POST', 'crew/link', { token: ami.token })).status, 409);
  const { code, until } = await call('POST', 'crew/link', { token: chef.token });
  assert.match(code, /^[a-z0-9]{16}$/);
  assert.ok(until > Date.now());
  assert.equal((await call('POST', 'crew/link', { token: chef.token })).code, code);
  const seen = await call('GET', `invite?code=${code}`);
  assert.deepEqual([seen.name, seen.by, seen.full], ['Les Liens', 'Lien Chef', false]);
  assert.equal((await call('GET', 'invite?code=aaaaaaaaaaaaaaaa')).status, 404);
  assert.equal((await enter(ami, code)).crew.members.length, 2);
  assert.equal((await enter(autre, code)).status, 409);
  assert.equal((await enter(autre, code, { swap: true })).crew.name, 'Les Liens');
  // Retiré par le chef : le lien tombe avec lui.
  await call('POST', 'crew/kick', { token: chef.token, name: 'Lien Autre' });
  assert.equal((await enter(autre, code)).status, 404);
  // Le lien de quelqu'un qui est parti ne marche plus, et un lien annulé non plus.
  const second = (await call('POST', 'crew/link', { token: ami.token })).code;
  await call('POST', 'crew/leave', { token: ami.token });
  assert.equal((await enter(autre, second)).status, 404);
  const third = (await call('POST', 'crew/link', { token: chef.token })).code;
  await call('POST', 'crew/unlink', { token: chef.token });
  assert.equal((await enter(autre, third)).status, 404);
});

test('coup de pouce : un par jour, entre équipiers, reçu une seule fois par un jeu à jour', async () => {
  const chef = await call('POST', 'register', { name: 'Pouce Chef' }), ami = await call('POST', 'register', { name: 'Pouce Ami' });
  await call('POST', 'crew/create', { token: chef.token, name: 'Les Pouces' });
  const { code } = await call('POST', 'crew/link', { token: chef.token });
  await call('POST', 'crew/enter', { token: ami.token, code });
  const give = (what, name = 'Pouce Chef') => call('POST', 'crew/boost', { token: ami.token, name, what });
  // Port fermé, lieu pas construit, soi-même : refusé sans rien compter.
  assert.equal((await give('caisse')).status, 409);
  await put(chef.token, 0, { town: { l: { huitres: [1, 1, 1] } } });
  assert.equal((await give('cale')).status, 409);
  assert.equal((await give('n\'importe')).status, 400);
  assert.equal((await give('caisse', 'Pouce Ami')).status, 409);
  assert.equal((await give('huitres')).ok, true);
  assert.equal((await give('caisse')).status, 409);
  const live = (p, g) => call('POST', 'crew/live', { token: p.token, s: { k: 'home' }, g });
  assert.deepEqual((await live(chef, 1)).boosts, []);
  assert.deepEqual((await live(chef, 2)).boosts, [{ name: 'Pouce Ami', what: 'huitres' }]);
  assert.deepEqual((await live(chef, 2)).boosts, []);
  assert.equal((await live(ami, 2)).boosted, true);
});
