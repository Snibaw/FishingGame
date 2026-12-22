import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createHash, generateKeyPairSync, sign } from 'node:crypto';
import { mkdtempSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

const PORT = 8797;
const server_ = join(import.meta.dirname, '..');
const dash = join(server_, '../dash');
const wrangler = join(server_, 'node_modules/.bin/wrangler');
const state = mkdtempSync(join(tmpdir(), 'fe-tableau-'));
const env = { ...process.env, CI: '1' };
const sha = (t) => createHash('sha256').update(t).digest('hex');
const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const certs = createServer((_, res) => res.end(JSON.stringify({ keys: [{ ...publicKey.export({ format: 'jwk' }), kid: 'k1' }] })));
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const SECRET = 's'.repeat(50);
function token(sub) {
  const text = `${b64({ alg: 'RS256', kid: 'k1' })}.${b64({ iss: 'https://accounts.google.com', aud: 'essai', sub, exp: Date.now() / 1000 + 600, nonce: sha(SECRET) })}`;
  return `${text}.${sign('sha256', Buffer.from(text), privateKey).toString('base64url')}`;
}
let server;
const sql = (command) => execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--persist-to', state, '--command', command], { cwd: server_, env, stdio: 'ignore' });

before(async () => {
  execFileSync(wrangler, ['d1', 'migrations', 'apply', 'DB', '--local', '--persist-to', state], { cwd: server_, env, stdio: 'ignore' });
  sql(`INSERT INTO players (id, name, name_key, code_hash, created_at) VALUES ('p1', 'Marin', 'marin', 'x', ${Date.now()});
    INSERT INTO activity VALUES (${Math.floor(Date.now() / 600000)}, 'p1', 'Appli Android');
    INSERT INTO scores VALUES ('rank_gold', 'p1', 5, 1);
    INSERT INTO requests (player_id, message, version, device, at) VALUES ('p1', '<b>salut</b>', '1', 'Android', ${Date.now()});
    INSERT INTO admins VALUES ('${sha('google:romain')}');`);
  await new Promise((r) => certs.listen(0, '127.0.0.1', r));
  server = spawn(wrangler, ['pages', 'dev', '--port', String(PORT), '--persist-to', state,
    '--binding', 'GOOGLE_CLIENT_ID=essai', '--binding', `GOOGLE_CERTS=http://127.0.0.1:${certs.address().port}`], { cwd: dash, stdio: 'ignore', detached: true });
  for (let i = 0; i < 100; i++) {
    try {
      if ((await fetch(`http://127.0.0.1:${PORT}/api/fishing`)).status === 401) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error('le tableau de bord de test ne démarre pas');
});
after(() => {
  certs.close();
  if (server) process.kill(-server.pid);
});

async function call(path, bearer, body) {
  const r = await fetch(`http://127.0.0.1:${PORT}/api/${path}`, {
    method: body ? 'POST' : 'GET', headers: bearer ? { authorization: `Bearer ${bearer}` } : {}, body: body && JSON.stringify(body),
  });
  return { status: r.status, ...(await r.json()) };
}

test('seul le compte Google de l\'administrateur entre', async () => {
  assert.equal((await call('fishing')).status, 401);
  assert.equal((await call('fishing', 'a'.repeat(64))).status, 401);
  assert.equal((await call('login', null, { idToken: token('intrus'), secret: SECRET })).status, 403);
  assert.equal((await call('fishing/player', null, { id: 'p1', action: 'hide' })).status, 401);
});

test('données, demandes et classement', async () => {
  const { token: t } = await call('login', null, { idToken: token('romain'), secret: SECRET });
  const d = await call('fishing?tz=60', t);
  assert.deepEqual([d.online, d.today, d.flags], [['p1'], ['p1'], []]);
  // Des jours entiers, sinon le graphique par jour reste vide.
  assert.ok([...d.days, ...d.created].every((r) => Number.isInteger(r.d)));
  assert.equal(d.players[0].name, 'Marin');
  assert.equal(d.requests[0].status, 'new');
  assert.equal((await call('fishing/request', t, { id: d.requests[0].id, status: 'todo' })).status, 200);
  assert.equal((await call('fishing/player', t, { id: 'p1', action: 'hide' })).status, 200);
  assert.equal((await call('fishing/player', t, { id: 'p1', action: 'rename', name: 'Mousse' })).status, 200);
  const after_ = await call('fishing?tz=60', t);
  assert.equal(after_.requests[0].status, 'todo');
  assert.deepEqual([after_.players[0].name, after_.players[0].hidden], ['Mousse', 1]);
  assert.equal((await call('fishing/gift', t, { id: 'p1' })).status, 400);
  assert.equal((await call('fishing/gift', t, { id: 'p1', gold: -5 })).status, 400);
  assert.equal((await call('fishing/gift', t, { id: 'p1', pearls: 10, message: 'Coucou' })).status, 201);
  const [g] = (await call('fishing', t)).gifts;
  assert.deepEqual([g.pearls, g.message, g.claimed_at], [10, 'Coucou', null]);
  assert.equal((await call('fishing/gift', t, { everyone: true, message: 'Bonne fête' })).status, 201);
  assert.equal((await call('fishing', t)).gifts.length, 2);
  await call('logout', t, {});
  assert.equal((await call('fishing', t)).status, 401);
});

test('suspicions : annoncées, puis classées « normal » ; jamais pour le compte d\'essai', async () => {
  const save = (table, id, rev, dives, ascensions, at, seen) => `INSERT INTO ${table} VALUES ('${id}', ${rev}, 15, ${at}, 'Android', 1, 0, ${ascensions}, 'push0000', '${JSON.stringify({ dives, ascensions, seenAt: seen })}');`;
  const now = Date.now();
  sql(`INSERT INTO players (id, name, name_key, code_hash, created_at, tester) VALUES ('p2', 'Filou', 'filou', 'y', ${now}, 0), ('p3', 'Essai', 'essai', 'z', ${now}, 1);
    ${save('old_saves', 'p2', 1, 400, 3, now - 60000, now - 60000)}
    ${save('saves', 'p2', 2, 401, 9, now, now + 10 * 86400000)}
    ${save('saves', 'p3', 1, 2, 30, now, now)}`);
  const { token: t } = await call('login', null, { idToken: token('romain'), secret: SECRET });
  const { flags } = await call('fishing', t);
  assert.deepEqual(flags.map((f) => [f.id, f.kind, f.value]), [['p2', 'saut', 2], ['p2', 'horloge', 10]]);
  for (const f of flags) assert.equal((await call('fishing/flag', t, f)).status, 200);
  assert.deepEqual((await call('fishing', t)).flags, []);
});
