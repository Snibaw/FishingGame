/// Messages du serveur en anglais. Le français reste écrit là où le refus est décidé ;
/// `test/messages.test.js` vérifie que chacun a sa traduction ici.
export const ENGLISH = {
  'Envoi trop lourd.': 'Too much data sent.',
  'Demande illisible.': 'Unreadable request.',
  'Trop de messages aujourd\'hui, réessaie demain.': 'Too many messages today, try again tomorrow.',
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
  'Choisis un nom d\'équipage.': 'Choose a crew name.',
  'Ce nom n\'est pas accepté, choisis-en un autre.': 'This name isn\'t allowed, choose another one.',
  'Le nom doit faire entre 3 et 20 caractères : lettres, chiffres, espaces et tirets.': 'The name must be 3 to 20 characters long: letters, numbers, spaces and hyphens.',
  'Ce nom d\'équipage est déjà pris.': 'This crew name is already taken.',
  'Tu n\'es plus dans cet équipage.': 'You\'re no longer in this crew.',
  'Tu es déjà dans un équipage.': 'You\'re already in a crew.',
  'Aucun joueur ne porte ce pseudo.': 'No player has this nickname.',
  'Ce joueur est déjà dans l\'équipage.': 'This player is already in the crew.',
  'Ce joueur n\'est plus dans l\'équipage.': 'This player is no longer in the crew.',
  'L\'équipage est complet.': 'The crew is full.',
  'Trop d\'invitations en attente.': 'Too many invitations waiting.',
  'Cette invitation n\'existe plus.': 'This invitation no longer exists.',
  'Seul le chef d\'équipage peut le faire.': 'Only the crew leader can do this.',
  'Le fanion s\'ouvre au niveau 3.': 'The pennant opens at level 3.',
  'La coop se joue avec son équipage.': 'Co-op is played with your crew.',
  'Le mode coop n\'est pas encore ouvert.': 'Co-op isn\'t open yet.',
  'Ce groupe est complet.': 'This group is full.',
  'Trop de spectateurs en même temps.': 'Too many spectators at once.',
  'Ce groupe n\'est plus là.': 'This group is gone.',
  'Ce joueur n\'a pas encore de profil : il apparaîtra à sa prochaine partie.': 'This player has no profile yet: it will appear the next time they play.',
  'Tu ne peux plus envoyer de messages.': 'You can\'t send messages anymore.',
  'Le jeu en ligne est fermé pour ce compte.': 'Online play is closed for this account.',
};

/// Le message dans la langue du joueur. Sans langue indiquée (anciennes versions du jeu) : français.
export function localized(message, request) {
  const lang = request.headers.get('accept-language') ?? '';
  return lang && lang !== '*' && !/^fr\b/i.test(lang.trim()) ? (ENGLISH[message] ?? message) : message;
}
