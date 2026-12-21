// Copie hors ligne du jeu. FILES (chemin -> empreinte) est rempli par tool/finish_web.mjs.
// Chaque fichier est rangé sous son empreinte : une nouvelle version ne télécharge que ce qui a changé.
const FILES = {/*FICHIERS*/};
// Gardés seulement quand ils servent : chaque navigateur n'en utilise qu'un.
const ON_DEMAND = /^\/canvaskit\//;
const CACHE = 'fishing-evolved';

const pathOf = (url) => {
  const p = decodeURIComponent(new URL(url).pathname);
  return p === '/' ? '/index.html' : p;
};
const keyOf = (path) => `/_copie/${FILES[path]}`;

async function store(cache, path) {
  if (await cache.match(keyOf(path))) return;
  // index.html se demande par « / » : Cloudflare redirige /index.html.
  const res = await fetch(path === '/index.html' ? '/' : path, { cache: 'no-cache' });
  if (!res.ok || res.redirected) throw new Error(`${path} : ${res.status}`);
  await cache.put(keyOf(path), res);
}

self.addEventListener('install', (e) => e.waitUntil((async () => {
  const cache = await caches.open(CACHE);
  const todo = Object.keys(FILES).filter((p) => !ON_DEMAND.test(p));
  await Promise.all(Array.from({ length: 6 }, async () => {
    for (let p; (p = todo.pop());) await store(cache, p);
  }));
})()));

self.addEventListener('message', (e) => {
  if (e.data === 'prends-la-main') self.skipWaiting();
  const more = e.data?.garde?.filter((p) => p in FILES) ?? [];
  if (more.length) e.waitUntil(caches.open(CACHE).then((cache) => Promise.all(more.map((p) => store(cache, p)))));
});

self.addEventListener('activate', (e) => e.waitUntil((async () => {
  const cache = await caches.open(CACHE);
  const kept = new Set(Object.keys(FILES).map(keyOf));
  for (const req of await cache.keys()) {
    if (!kept.has(new URL(req.url).pathname)) await cache.delete(req);
  }
  await self.clients.claim();
})()));

self.addEventListener('fetch', (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin || !(pathOf(url) in FILES)) return;
  e.respondWith((async () => {
    const path = pathOf(url);
    const cache = await caches.open(CACHE);
    const hit = await cache.match(keyOf(path));
    if (hit) return hit;
    const res = await fetch(e.request);
    if (res.ok && !res.redirected) await cache.put(keyOf(path), res.clone());
    return res;
  })());
});
