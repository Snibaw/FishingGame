/// Messages du serveur en anglais. Le français reste écrit là où le refus est décidé ;
/// `test/messages.test.js` vérifie que chacun a sa traduction ici.
export const ENGLISH = {
  'Envoi trop lourd.': 'Too much data sent.',
  'Demande illisible.': 'Unreadable request.',
  'Trop de nouveaux comptes aujourd\'hui, réessaie demain.': 'Too many new accounts today, try again tomorrow.',
  'Ce compte Google a déjà une partie. Recommence la connexion.': 'This Google account already has a game. Sign in again.',
  'Ce pseudo est déjà pris.': 'This nickname is already taken.',
  'Ce code ne correspond à aucun compte.': 'This code doesn\'t match any account.',
  'La connexion Google n\'est pas encore ouverte.': 'Google sign-in isn\'t open yet.',
  'Google n\'a pas confirmé la connexion. Réessaie.': 'Google didn\'t confirm the sign-in. Try again.',
  'Ce compte Google est déjà relié à un autre pseudo.': 'This Google account is already linked to another nickname.',
  'Partie illisible.': 'Unreadable game.',
  'Mets le jeu à jour pour continuer la sauvegarde en ligne.': 'Update the game to keep saving online.',
  'La partie en ligne a changé entre-temps.': 'The online game changed in the meantime.',
  'Ce port n\'est pas ouvert aux visites.': 'This port isn\'t open to visitors.',
  'Adresse inconnue.': 'Unknown address.',
  'Appareil déconnecté : entre à nouveau ton code.': 'Device signed out: enter your code again.',
  'Le serveur a un souci, réessaie plus tard.': 'The server is having trouble, try again later.',
  'Choisis un pseudo.': 'Choose a nickname.',
  'Le pseudo doit faire entre 3 et 16 caractères.': 'The nickname must be 3 to 16 characters long.',
  'Lettres, chiffres, espaces et tirets seulement.': 'Letters, numbers, spaces and hyphens only.',
  'Le pseudo doit contenir au moins 3 lettres ou chiffres.': 'The nickname must contain at least 3 letters or numbers.',
  'Ce pseudo n\'est pas accepté, choisis-en un autre.': 'This nickname isn\'t allowed, choose another one.',
};

/// Le message dans la langue du joueur. Sans langue indiquée (anciennes versions du jeu) : français.
export function localized(message, request) {
  const lang = request.headers.get('accept-language') ?? '';
  return lang && lang !== '*' && !/^fr\b/i.test(lang.trim()) ? (ENGLISH[message] ?? message) : message;
}
