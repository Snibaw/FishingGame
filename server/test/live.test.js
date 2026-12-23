import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';

const PORT = 8793;
const wrangler = join(import.meta.dirname, '../node_modules/.bin/wrangler');
const cwd = join(import.meta.dirname, '../live');
const state = mkdtempSync(join(tmpdir(), 'fe-direct-'));
const config = ['-c', 'wrangler.jsonc', '--persist-to', state];
const token = (name) => `${name.toLowerCase()}${'x'.repeat(30)}`;
let server;

before(async () => {
  const sql = [`INSERT INTO crews (id, name, name_key, created_at) VALUES ('c1', 'Marsouins', 'marsouins', 1), ('c2', 'Autres', 'autres', 1);`];
  for (const [name, crew] of [['Anna', 'c1'], ['Bob', 'c1'], ['Chloe', 'c1'], ['Dan', 'c1'], ['Eve', 'c1'], ['Zed', 'c2']]) {
    const key = name.toLowerCase();
    sql.push(`INSERT INTO players (id, name, name_key, code_hash, created_at) VALUES ('${key}', '${name}', '${key}', '${key}', 1);`,
      `INSERT INTO sessions (token_hash, player_id, device, created_at) VALUES ('${createHash('sha256').update(token(name)).digest('hex')}', '${key}', 'Essai', 1);`,
      `INSERT INTO crew_members (player_id, crew_id, joined_at) VALUES ('${key}', '${crew}', 1);`);
  }
  writeFileSync(join(state, 'essai.sql'), sql.join('\n'));
  const env = { ...process.env, CI: '1' };
  execFileSync(wrangler, ['d1', 'migrations', 'apply', 'DB', '--local', ...config], { cwd, env });
  execFileSync(wrangler, ['d1', 'execute', 'DB', '--local', '--file', join(state, 'essai.sql'), ...config], { cwd, env });
  server = spawn(wrangler, ['dev', '--port', String(PORT), ...config], { cwd, stdio: 'ignore', detached: true });
  for (let i = 0; i < 100; i++) {
    try {
      if ((await fetch(`http://127.0.0.1:${PORT}/`)).ok) return;
    } catch {}
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error('le direct ne démarre pas');
});
after(() => server && process.kill(-server.pid));

/// Un joueur : ses messages reçus, et l'attente du prochain qui convient.
function player(name, host = name, next = 1) {
  const ws = new WebSocket(`ws://127.0.0.1:${PORT}/coop?avec=${host}&niveau=${next}&contenu=3&langue=en`, ['fe1', token(name)]);
  const got = [], waits = [];
  ws.onmessage = (e) => {
    got.push(JSON.parse(e.data));
    waits.forEach((w) => w());
  };
  return {
    ws,
    say: (m) => ws.send(JSON.stringify(m)),
    until: (a, ok = () => true) => new Promise((done, fail) => {
      const late = setTimeout(() => fail(new Error(`${name} attend ${a}, reçu ${JSON.stringify(got)}`)), 15000);
      const look = () => {
        const i = got.findIndex((m) => m.a === a && ok(m));
        if (i < 0) return;
        clearTimeout(late);
        waits.splice(waits.indexOf(look), 1);
        done(got.splice(0, i + 1).at(-1));
      };
      waits.push(look);
      look();
    }),
  };
}

test('groupe : on entre par son équipage, et jamais dans un groupe vide', async () => {
  assert.match((await player('Zed', 'Anna').until('no')).text, /crew/);
  assert.match((await player('Bob', 'Anna').until('no')).text, /gone/);
  assert.match((await player('Inconnu', 'Anna').until('no')).text, /signed out/);
});

test('un essai entier : départ commun, prise départagée, touché, victoire, coupure', async () => {
  const a = player('Anna', 'Anna', 3);
  await a.until('room');
  const b = player('Bob', 'Anna');
  const room = await b.until('room', (m) => m.players.length === 2);
  assert.deepEqual([room.level, room.top], [3, 3]);

  // Seul le premier choisit et lance ; jamais plus haut que le prochain niveau du plus avancé.
  b.say({ a: 'pick', level: 1 });
  a.say({ a: 'pick', level: 9 });
  a.say({ a: 'pick', level: 2 });
  await b.until('room', (m) => m.level === 2);
  // Le chef ne part que quand les autres sont prêts.
  b.say({ a: 'ready', ok: true });
  await a.until('room', (m) => m.level === 2 && m.players[1].ok);
  a.say({ a: 'start' });
  const go = await a.until('go'), goB = await b.until('go');
  assert.equal(go.seed, goB.seed);
  assert.deepEqual(go.names, ['Anna', 'Bob']);

  a.say({ a: 'p', n: go.n, x: 1, y: 2 });
  assert.deepEqual(await b.until('p'), { a: 'p', i: 0, x: 1, y: 2 });
  b.say({ a: 'take', n: go.n, id: 'f1' });
  a.say({ a: 'take', n: go.n, id: 'f1' });
  a.say({ a: 'take', n: go.n, id: 'f2' });
  const takes = [await b.until('take'), await b.until('take')];
  assert.deepEqual(takes.map((t) => t.id).sort(), ['f1', 'f2']);

  // Pas de défaite pendant le compte à rebours.
  b.say({ a: 'hit', n: go.n, why: 'fish' });
  a.say({ a: 'ping', c: 5 });
  const { s } = await a.until('ping');
  await new Promise((r) => setTimeout(r, go.at - s + 200));
  b.say({ a: 'hit', n: go.n, why: 'fish', bar: 7 });
  assert.deepEqual(await a.until('lost'), { a: 'lost', n: go.n, who: 'Bob', why: 'fish' });
  const again = await a.until('go');
  assert.equal(again.n, go.n + 1);
  // La moitié de la barre du boss survit à l'échec.
  assert.deepEqual([go.kept, again.kept], [0, 3]);

  // Bob coupe et revient : il retrouve l'essai en cours.
  await b.until('go', (m) => m.n === again.n);
  a.say({ a: 'take', n: again.n, id: 'f9' });
  await b.until('take', (m) => m.id === 'f9');
  b.ws.close();
  await a.until('room', (m) => !m.players[1].here);
  const back = player('Bob', 'Anna');
  const same = await back.until('go');
  assert.deepEqual([same.n, same.takes.map((t) => t.id)], [again.n, ['f9']]);

  a.say({ a: 'won', n: again.n });
  assert.equal((await back.until('won')).level, 2);
  const end = await back.until('room', (m) => m.phase === 'won');
  assert.deepEqual(end.players.map((p) => p.next), [3, 3]);

  // XP d'équipage : 10 pour un niveau réussi, 5 s'il l'a déjà été aujourd'hui.
  assert.equal((await a.until('crew')).points, 10);
  // Après une manche, chacun redit s'il est prêt.
  back.say({ a: 'ready', ok: true });
  await a.until('room', (m) => m.players[1].ok);
  a.say({ a: 'start' });
  const rematch = await a.until('go');
  a.say({ a: 'ping', c: 6 });
  const t = await a.until('ping');
  await new Promise((r) => setTimeout(r, rematch.at - t.s + 200));
  a.say({ a: 'won', n: rematch.n });
  assert.equal((await a.until('crew', (m) => m.n === rematch.n)).points, 5);

  // Quatre au plus.
  for (const n of ['Chloe', 'Dan']) await player(n, 'Anna').until('room');
  assert.match((await player('Eve', 'Anna').until('no')).text, /full/);
});

test('direct : les photos vont du plongeur à ses seuls spectateurs, qui sont comptés', async () => {
  const live = (name, host) => {
    const ws = new WebSocket(`ws://127.0.0.1:${PORT}/coop?direct=1&avec=${host}&langue=en`, ['fe1', token(name)]);
    const got = [], waits = [];
    ws.onmessage = (e) => {
      got.push(JSON.parse(e.data));
      waits.splice(0).forEach((w) => w());
    };
    const next = async () => {
      while (!got.length) await new Promise((r) => waits.push(r));
      return got.shift();
    };
    return { ws, next };
  };
  assert.match((await live('Zed', 'Anna').next()).text, /crew/);
  const diver = live('Anna', 'Anna');
  assert.deepEqual(await diver.next(), { a: 'eyes', n: 0 });
  const bob = live('Bob', 'Anna');
  assert.deepEqual(await diver.next(), { a: 'eyes', n: 1 });
  diver.ws.send('{"a":"f","x":1}');
  assert.deepEqual(await bob.next(), { a: 'f', x: 1 });
  // Un spectateur ne peut rien faire passer pour une photo.
  bob.ws.send('{"a":"f","x":2}');
  // Un encouragement passe, avec le pseudo vu par le serveur, et pas deux de suite.
  bob.ws.send('{"a":"cheer","k":1,"from":"Faux"}');
  bob.ws.send('{"a":"cheer","k":1}');
  bob.ws.send('{"a":"cheer","k":0}');
  assert.deepEqual(await diver.next(), { a: 'cheer', k: 1, from: 'Bob' });
  assert.deepEqual(await diver.next(), { a: 'cheer', k: 0, from: 'Bob' });
  bob.ws.close();
  assert.deepEqual(await diver.next(), { a: 'eyes', n: 0 });
  const chloe = live('Chloe', 'Anna');
  assert.deepEqual(await diver.next(), { a: 'eyes', n: 1 });
  diver.ws.close();
  assert.deepEqual(await chloe.next(), { a: 'gone' });
  chloe.ws.close();
});
