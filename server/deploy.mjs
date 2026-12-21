// Met en ligne le jeu et son serveur sur Cloudflare. Lancé par .github/workflows/web.yml.
// Ne touche qu'au Worker et à la base « fishing-evolved » : le reste du compte n'est jamais modifié.
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const NAME = 'fishing-evolved';
const cwd = import.meta.dirname;
const wrangler = (args, options = {}) =>
  execFileSync(join(cwd, 'node_modules/.bin/wrangler'), args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'], ...options });

const find = () => JSON.parse(wrangler(['d1', 'list', '--json'])).find((d) => d.name === NAME)?.uuid;
let id = find();
if (!id) {
  console.log('Première fois : création de la base de données.');
  wrangler(['d1', 'create', NAME, '--location', 'weur']);
  id = find();
}
if (!id) throw new Error('Base de données introuvable après sa création.');

const config = join(cwd, 'wrangler.jsonc');
writeFileSync(config, readFileSync(config, 'utf8').replace(/("database_id": )"[^"]*"/, `$1"${id}"`));

wrangler(['d1', 'migrations', 'apply', 'DB', '--remote'], { stdio: 'inherit' });
wrangler(['deploy'], { stdio: 'inherit' });
