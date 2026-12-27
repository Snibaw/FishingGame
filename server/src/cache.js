/// Petite mémoire du serveur, pour ne pas relire la base à chaque signe de vie (le plan gratuit compte les lignes lues).
/// Elle vit avec l'instance du serveur : d'autres instances ont la leur, donc rien n'y reste plus longtemps que sa durée,
/// et ce qui doit être juste à la seconde n'y passe pas.
const kept = new Map();
const MAX_KEPT = 2000;

/// La valeur gardée sous [key] si elle a moins de [life] ms et la même [version] ; sinon [load] la refait.
/// [players] : les joueurs dont elle parle, pour l'oublier quand l'un d'eux change.
export async function remember(key, life, version, load, players = () => []) {
  const hit = kept.get(key);
  if (hit && hit.version === version && Date.now() - hit.at < life) return hit.value;
  const value = await load();
  if (kept.size >= MAX_KEPT) kept.clear();
  kept.set(key, { at: Date.now(), version, value, players: players(value) });
  return value;
}

export const forget = (key) => kept.delete(key);

export const forgetPlayer = (id) => {
  for (const [key, v] of kept) if (v.players.includes(id)) kept.delete(key);
};

export const forgetAll = () => kept.clear();
