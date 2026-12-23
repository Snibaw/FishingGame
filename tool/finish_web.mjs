// Après « flutter build web » : allège build/web et prépare la copie hors ligne (sw.js).
import { createHash } from 'node:crypto';
import { readdirSync, readFileSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';

const root = join(import.meta.dirname, '../build/web');
const files = () => readdirSync(root, { recursive: true, withFileTypes: true })
  .filter((f) => f.isFile())
  .map((f) => join(f.parentPath, f.name));

// Musiques .ogg (Safari ne les lit pas, web/music a les .mp3), plans de débogage, moteurs jamais utilisés et fichiers cachés.
for (const f of files()) {
  const p = relative(root, f);
  const engine = p.startsWith('canvaskit/') && !/^canvaskit\/((chromium\/)?canvaskit|skwasm(_heavy)?)\.(js|wasm)$/.test(p);
  if (p.split('/').at(-1).startsWith('.') || p.endsWith('.ogg') || p.endsWith('.symbols') || p.endsWith('.map') || engine) rmSync(f);
}
rmSync(join(root, 'flutter_service_worker.js'), { force: true });

const list = {};
let bytes = 0;
for (const f of files().sort()) {
  const p = `/${relative(root, f)}`;
  if (['/sw.js', '/_headers', '/build.json', '/confidentialite.html', '/connexion.html', '/maj.html', '/supprimer-compte.html'].includes(p)) continue;
  const size = statSync(f).size;
  if (size > 25 * 1024 * 1024) throw new Error(`${p} dépasse 25 Mo, la limite de Cloudflare`);
  bytes += size;
  list[p] = createHash('sha256').update(readFileSync(f)).digest('hex').slice(0, 16);
}
const sw = join(root, 'sw.js');
const text = readFileSync(sw, 'utf8');
if (!text.includes('{/*FICHIERS*/}')) throw new Error('sw.js : repère FICHIERS introuvable');
writeFileSync(sw, text.replace('{/*FICHIERS*/}', JSON.stringify(list)));
console.log(`${Object.keys(list).length} fichiers, ${(bytes / 1e6).toFixed(1)} Mo`);
