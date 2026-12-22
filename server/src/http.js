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

export async function readBody(request) {
  if (Number(request.headers.get('content-length') ?? 0) > MAX_BODY) throw new Refusal(413, 'Envoi trop lourd.');
  const text = await request.text();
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
