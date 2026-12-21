/// Connexion Google (OpenID Connect) : on ne demande que « openid », donc ni e-mail ni nom.
///
/// L'appareil tire un secret au hasard et n'envoie à Google que son empreinte (nonce). Le jeton rendu par Google
/// la contient : volé en route, il ne sert à rien sans le secret resté sur l'appareil.
const CERTS = 'https://www.googleapis.com/oauth2/v3/certs';

export function googleUrl(clientId, origin, nonce, state) {
  const url = new URL('https://accounts.google.com/o/oauth2/v2/auth');
  url.search = new URLSearchParams({
    client_id: clientId,
    redirect_uri: `${origin}/connexion`,
    response_type: 'id_token',
    scope: 'openid',
    prompt: 'select_account',
    hl: 'fr',
    nonce,
    state,
  });
  return url.href;
}

let keys = [];
let keysAt = 0;

/// Clés publiques de Google, relues toutes les heures ou quand une nouvelle clé apparaît (au plus une fois par minute).
async function keyFor(kid, env) {
  const age = Date.now() - keysAt;
  if (age > 3_600_000 || (age > 60_000 && !keys.some((k) => k.kid === kid))) {
    const res = await fetch(env.GOOGLE_CERTS ?? CERTS);
    if (!res.ok) throw new Error(`clés Google : ${res.status}`);
    ({ keys } = await res.json());
    keysAt = Date.now();
  }
  return keys.find((k) => k.kid === kid);
}

const bytes = (b64url) => Uint8Array.from(atob(b64url.replaceAll('-', '+').replaceAll('_', '/')), (c) => c.charCodeAt(0));
const part = (b64url) => JSON.parse(new TextDecoder().decode(bytes(b64url)));

/// L'identifiant Google du joueur, ou null si le jeton n'est pas valable pour nous.
export async function googleUser(token, nonce, env) {
  if (typeof token !== 'string' || token.length > 4096) return null;
  let head, claims, signature;
  const [h, p, s, ...rest] = token.split('.');
  try {
    head = part(h);
    claims = part(p);
    signature = bytes(s);
  } catch {
    return null;
  }
  if (rest.length || head?.alg !== 'RS256') return null;
  const jwk = await keyFor(head.kid, env);
  if (!jwk) return null;
  const rsa = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' };
  const key = await crypto.subtle.importKey('jwk', { kty: jwk.kty, n: jwk.n, e: jwk.e }, rsa, false, ['verify']);
  if (!(await crypto.subtle.verify(rsa, key, signature, new TextEncoder().encode(`${h}.${p}`)))) return null;
  const ours = ['https://accounts.google.com', 'accounts.google.com'].includes(claims.iss)
    && claims.aud === env.GOOGLE_CLIENT_ID
    && claims.nonce === nonce
    && claims.exp * 1000 > Date.now();
  return ours && typeof claims.sub === 'string' && claims.sub ? claims.sub : null;
}
