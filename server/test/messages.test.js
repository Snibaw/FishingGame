import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { test } from 'node:test';
import { ENGLISH, localized } from '../src/messages.js';

test('chaque refus du serveur a sa traduction anglaise', () => {
  const src = ['index.js', 'names.js', 'http.js', 'crews.js', 'chat.js', 'coop.js', '../live/worker.js'].map((f) => readFileSync(join(import.meta.dirname, '../src', f), 'utf8')).join('\n');
  const found = [...src.matchAll(/(?:refuse\(request, |new Refusal\(\d+, (?:\w+ \? '(?:[^'\\]|\\.)*' : )?|error: )'((?:[^'\\]|\\.)*)'/g)].map((m) => m[1].replaceAll("\\'", "'"));
  assert.ok(found.length > 15);
  for (const m of found) assert.ok(ENGLISH[m], `sans traduction : ${m}`);
});

test('la langue suit celle du joueur', () => {
  const ask = (lang) => localized('Ce pseudo est déjà pris.', new Request('https://essai.test/', { headers: lang ? { 'accept-language': lang } : {} }));
  assert.equal(ask('fr-FR,fr;q=0.9,en;q=0.8'), 'Ce pseudo est déjà pris.');
  assert.equal(ask(null), 'Ce pseudo est déjà pris.');
  assert.equal(ask('en'), 'This nickname is already taken.');
  assert.equal(ask('de-DE'), 'This nickname is already taken.');
});
