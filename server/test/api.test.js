import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { checkName } from '../src/names.js';

const PORT = 8791;
const wrangler = join(import.meta.dirname, '../node_modules/.bin/wrangler');
const cwd = join(import.meta.dirname, '..');
const state = mkdtempSync(join(tmpdir(), 'fe-serveur-'));
let server;

before(async () => {
  mkdirSync(join(cwd, '../build/web'), { recursive: true });
  execFileSync(wrangler, ['d1', 'migrations', 'apply', 'DB', '--local', '--persist-to', state], { cwd, env: { ...process.env, CI: '1' } });
  server = spawn(wrangler, ['pages', 'dev', '--port', String(PORT), '--persist-to', state], { cwd, stdio: 'ignore', detached: true });
  for (let i = 0; i < 100; i++) {
    try {
      if ((await fetch(`http://127.0.0.1:${PORT}/api/boards`)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error('le serveur de test ne démarre pas');
});
after(() => server && process.kill(-server.pid));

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
  for (const bad of [{ data: 'nul' }, { data: '{}' }, { data: 'null' }, { level: -1 }, { gold: 1e19 }, { fmt: 'a' }, { push: '' }, { push: undefined }]) {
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

test('changer de pseudo, se déconnecter, tout supprimer', async () => {
  const p = await call('POST', 'register', { name: 'Avant' });
  await put(p.token, 0, { scores: { rank_combo: 7 } });
  assert.equal((await call('POST', 'rename', { token: p.token, name: 'marin' })).status, 409);
  assert.equal((await call('POST', 'rename', { token: p.token, name: 'Après' })).name, 'Après');
  const q = await call('POST', 'login', { code: p.code });
  await call('POST', 'logout', { token: q.token });
  assert.equal((await call('GET', 'save', { token: q.token })).status, 401);
  assert.equal((await call('DELETE', 'account', { token: p.token })).ok, true);
  assert.equal((await call('GET', 'save', { token: p.token })).status, 401);
  assert.equal((await call('POST', 'login', { code: p.code })).status, 404);
  assert.equal((await call('GET', 'boards')).boards.rank_combo.rows.length, 0);
});
