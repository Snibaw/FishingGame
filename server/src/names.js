/// Pseudos : 3 à 16 caractères, uniques sans tenir compte des accents, des majuscules ni des espaces.

const REFUSED = [
  'admin', 'moderateur', 'fishingevolved', 'connard', 'connasse', 'salope', 'encule', 'nique', 'putain', 'batard',
  'pute', 'negre', 'negro', 'bougnoule', 'youpin', 'pede', 'tapette', 'hitler', 'nazi', 'viol', 'pedophile',
  'fuck', 'bitch', 'nigger', 'nigga', 'faggot', 'cunt', 'whore', 'porn',
];
// Mots corrects qui contiennent un mot refusé.
const FINE = ['violet', 'violon', 'violin', 'pedestre', 'torpede', 'velocipede', 'repute', 'depute', 'dispute', 'unique', 'technique', 'clinique', 'panique', 'mecanique', 'tunique', 'pique', 'communique', 'botanique', 'titanique'];

export function nameKey(name) {
  return name.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
}

/// Le pseudo nettoyé, ou l'explication du refus. key vaut null quand c'est un mot interdit.
export function checkName(raw, most = 16) {
  if (typeof raw !== 'string') return { error: 'Choisis un pseudo.' };
  const name = raw.normalize('NFC').replace(/\s+/g, ' ').trim();
  const length = [...name].length;
  if (length < 3 || length > most) return { error: 'Le pseudo doit faire entre 3 et 16 caractères.' };
  if (!/^[\p{L}\p{M}\p{N} _.'-]+$/u.test(name)) return { error: 'Lettres, chiffres, espaces et tirets seulement.' };
  const key = nameKey(name);
  if (key.length < 3) return { error: 'Le pseudo doit contenir au moins 3 lettres ou chiffres.' };
  let rest = key;
  for (const w of FINE) rest = rest.replaceAll(w, ' ');
  if (REFUSED.some((w) => rest.includes(w))) return { key: null, error: 'Ce pseudo n\'est pas accepté, choisis-en un autre.' };
  return { name, key };
}
