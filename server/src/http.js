const MAX_BODY = 1_500_000;

/// Refus expliqué au joueur : le message s'affiche dans le jeu.
export class Refusal extends Error {
  constructor(status, message, extra = {}) {
    super(message);
    this.status = status;
    this.extra = extra;
  }
}

export const json = (body, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });

/// Décompresse, sans jamais dépasser la taille permise.
async function unzip(bytes) {
  const parts = [];
  let size = 0;
  try {
    for await (const part of new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))) {
      size += part.length;
      if (size > MAX_BODY) throw new Refusal(413, 'Envoi trop lourd.');
      parts.push(part);
    }
  } catch (e) {
    throw e instanceof Refusal ? e : new Refusal(400, 'Demande illisible.');
  }
  return new Uint8Array(await new Blob(parts).arrayBuffer());
}

export async function readBody(request) {
  if (Number(request.headers.get('content-length') ?? 0) > MAX_BODY) throw new Refusal(413, 'Envoi trop lourd.');
  let bytes = new Uint8Array(await request.arrayBuffer());
  if (bytes.length > MAX_BODY) throw new Refusal(413, 'Envoi trop lourd.');
  // Le jeu compresse les grosses parties : on le reconnaît aux deux premiers octets.
  if (bytes[0] === 0x1f && bytes[1] === 0x8b) bytes = await unzip(bytes);
  const text = new TextDecoder().decode(bytes);
  if (text.length > MAX_BODY) throw new Refusal(413, 'Envoi trop lourd.');
  let body;
  try {
    body = JSON.parse(text);
  } catch {
    throw new Refusal(400, 'Demande illisible.');
  }
  if (body === null || typeof body !== 'object' || Array.isArray(body)) throw new Refusal(400, 'Demande illisible.');
  return body;
}
