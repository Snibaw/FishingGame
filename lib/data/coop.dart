import 'dart:ui';

import '../lang.dart';

/// Mode coop : des niveaux courts, à 2, 3 ou 4 du même équipage. Même hameçon pour tous, sans carte ni bonus.
/// On équilibre ici ; ce que fait chaque défi est dans lib/game/coop/.
enum CoopKind { banc, silence, commande, lignes, espadons, corde, nautile, lanterne, vannes, ver, signaux, devoreur, orques, decoupe, rafale, fil, moulinet }

/// Les défis des 2ᵉ et 3ᵉ étoiles. La 1ʳᵉ, c'est de réussir le niveau. Le même nom sert au calcul (lib/game/coop/).
enum StarRule { fast, clean, balanced, low, centre, apart, together, slack, turns, chain, holder, sync, perfect, combo, escaped, meal, unbroken, forward }

class CoopStar {
  const CoopStar(this.rule, [this.n = 0]);
  final StarRule rule;

  /// Le seuil du défi (secondes, prises…).
  final double n;

  String get text {
    final v = n == n.roundToDouble() ? '${n.round()}' : '$n'.dec;
    return switch (rule) {
      StarRule.fast => tr('Réussir en moins de $v s', 'Win in under $v s'),
      StarRule.clean => tr('Sans aucune erreur ni aucun raté', 'Without a single mistake or miss'),
      StarRule.balanced => tr('Pas plus de $v poissons d\'écart entre vous', 'No more than $v fish between you'),
      StarRule.low => tr('Personne ne remonte dans la moitié haute', 'Nobody goes up into the top half'),
      StarRule.centre => tr('Personne ne quitte le centre de la mer', 'Nobody leaves the middle of the sea'),
      StarRule.apart => tr('Vos hameçons ne se frôlent jamais', 'Your hooks never brush each other'),
      StarRule.together => tr('Restez toujours groupés', 'Always stay close together'),
      StarRule.slack => tr('La corde ne rougit jamais', 'The rope never turns red'),
      StarRule.turns => tr('Jamais deux anneaux de suite par le même joueur', 'Never two rings in a row by the same player'),
      StarRule.chain => tr('Jamais plus de $v s entre deux étoiles', 'Never more than $v s between two stars'),
      StarRule.holder => tr('Celui qui éclaire ne ramasse aucune perle', 'Whoever holds the light picks no pearl'),
      StarRule.sync => tr('Toujours à moins de $v s d\'écart', 'Always less than $v s apart'),
      StarRule.perfect => tr('Que des « Parfait »', '“Perfect” every time'),
      StarRule.combo => tr('$v coups de 3 poissons d\'un seul trait', '$v slashes of 3 fish at once'),
      StarRule.escaped => tr('Laissez filer $v poissons au plus', 'Let no more than $v fish get away'),
      StarRule.unbroken => tr('Chaque constellation tracée sans lever le doigt', 'Each constellation drawn without lifting your finger'),
      StarRule.forward => tr('Personne ne mouline à l\'envers', 'Nobody reels backwards'),
      StarRule.meal => tr('Au moins $v coups au cœur à chaque repas', 'At least $v heart strikes every meal'),
    };
  }
}

class CoopLevel {
  const CoopLevel(this.number, this.kind, this._name, this._how, {required this.seconds, required this.stars, this.speed = 1, this.world = 0});
  final int number;
  final CoopKind kind;
  final Tr _name, _how;
  String get name => _name.text;
  String get how => _how.text;

  /// Les défis des 2ᵉ et 3ᵉ étoiles.
  final (CoopStar, CoopStar) stars;

  /// Le texte des trois étoiles, dans l'ordre.
  List<String> get starTexts => [tr('Réussir le niveau', 'Clear the level'), stars.$1.text, stars.$2.text];

  /// Durée de l'essai (temps limite, ou temps à tenir).
  final double seconds;

  /// 1 : la première fois qu'on voit ce défi. Au-dessus : plus vite.
  final double speed;
  final int world;

  /// Or, XP et écailles, en « meilleures plongées » de chacun : 1 au niveau 1, 3 au niveau 10, 5 au niveau 20.
  double get dives => number <= 10 ? 1 + 2 * (number - 1) / 9 : 3 + 2 * (number - 10) / 10;

  /// Perles de la première victoire.
  double get firstPearls => 60 + 20.0 * number;

  /// Part du plus gros stock de nacre noire jamais eu (divisé, voir `nacreRecordFloor`).
  double get nacre => 0.01 * dives;
}

const coopLevels = [
  CoopLevel(1, CoopKind.banc, Tr('Le grand banc', 'The Great Shoal'), Tr('Pêchez assez de poissons à vous tous, sans toucher les oursins qui foncent de partout', 'Catch enough fish between you, dodging urchins from every side'), seconds: 80, stars: (CoopStar(StarRule.fast, 55), CoopStar(StarRule.balanced, 3))),
  CoopLevel(2, CoopKind.silence, Tr('La descente silencieuse', 'The Silent Descent'), Tr('Descendez tous jusqu\'en bas sans toucher un seul poisson', 'Everyone reaches the bottom without touching a single fish'), seconds: 60, stars: (CoopStar(StarRule.together), CoopStar(StarRule.low))),
  CoopLevel(3, CoopKind.commande, Tr('La commande', 'The Order'), Tr('Chacun son espèce, entre les oursins. Une erreur coûte une prise et 4 secondes', 'Each your own species, between urchins. A mistake costs a catch and 4 seconds'), seconds: 90, stars: (CoopStar(StarRule.clean), CoopStar(StarRule.fast, 60))),
  CoopLevel(4, CoopKind.lignes, Tr('Les lignes rouges', 'The Red Lines'), Tr('De plus en plus de lignes rouges, de moins en moins de temps', 'More and more red lines, less and less time'), seconds: 60, stars: (CoopStar(StarRule.centre), CoopStar(StarRule.apart))),
  CoopLevel(5, CoopKind.espadons, Tr('Les Espadons jumeaux', 'The Twin Swordfish'), Tr('Quand ils s\'arrêtent, touchez les deux cercles en même temps, chacun sa couleur. Ça se resserre à chaque coup', 'When they stop, hit both circles at once, each your own color. It gets tighter every hit'), seconds: 210, stars: (CoopStar(StarRule.clean), CoopStar(StarRule.sync, 0.25))),
  // --- La mer préhistorique ---
  CoopLevel(6, CoopKind.corde, Tr('La corde', 'The Rope'), Tr('Vous êtes attachés deux par deux : pêchez sans trop vous éloigner', 'You are tied in pairs: fish without drifting too far apart'), seconds: 75, stars: (CoopStar(StarRule.slack), CoopStar(StarRule.fast, 50)), world: 1),
  CoopLevel(7, CoopKind.orques, Tr('Les orques jumelles', 'The Twin Orcas'), Tr('Posez le doigt sur le cercle de votre couleur avant que l\'anneau se referme dessus. Jamais sur celui d\'un autre, ni sur le cercle fêlé', 'Put your finger on the circle of your color before the ring closes on it. Never on someone else\'s, nor on the cracked one'), seconds: 120, stars: (CoopStar(StarRule.clean), CoopStar(StarRule.perfect)), world: 1),
  CoopLevel(8, CoopKind.decoupe, Tr('La grande découpe', 'The Great Slash'), Tr('Tranchez les poissons d\'un coup de doigt, sans jamais toucher un oursin', 'Slash the fish with your finger, and never touch an urchin'), seconds: 80, stars: (CoopStar(StarRule.escaped, 6), CoopStar(StarRule.combo, 4)), world: 1),
  CoopLevel(9, CoopKind.lignes, Tr('La charge du Mosasaure', 'The Mosasaur\'s Charge'), Tr('Des lignes rouges plus nombreuses : laissez-vous de la place', 'More red lines: leave each other room'), seconds: 65, stars: (CoopStar(StarRule.together), CoopStar(StarRule.low)), world: 1, speed: 1.15),
  CoopLevel(10, CoopKind.nautile, Tr('Le Nautile-Forteresse', 'The Fortress Nautilus'), Tr('Il poursuit l\'un de vous et tire très loin : sortez de son jet, les autres frappent dans son dos', 'It chases one of you and shoots very far: get out of its jet while the others strike from behind'), seconds: 120, stars: (CoopStar(StarRule.fast, 75), CoopStar(StarRule.fast, 50)), world: 1),
  // --- Les volcans ---
  CoopLevel(11, CoopKind.lanterne, Tr('La lanterne', 'The Lantern'), Tr('Un seul d\'entre vous éclaire, et la lanterne change de main', 'Only one of you has light, and the lantern changes hands'), seconds: 90, stars: (CoopStar(StarRule.holder), CoopStar(StarRule.fast, 60)), world: 2),
  CoopLevel(12, CoopKind.vannes, Tr('Les vannes', 'The Sluice Gates'), Tr('La porte se ferme dès que la vanne est lâchée. Passez tous, cinq fois', 'The gate shuts as soon as the valve is released. All get through, five times'), seconds: 130, stars: (CoopStar(StarRule.fast, 80), CoopStar(StarRule.fast, 55)), world: 2),
  CoopLevel(13, CoopKind.rafale, Tr('La rafale', 'The Burst'), Tr('Des ronds numérotés surgissent : chacun touche ceux de sa couleur, dans l\'ordre, avant qu\'ils disparaissent', 'Numbered circles pop up: each tap those of your color, in order, before they vanish'), seconds: 130, stars: (CoopStar(StarRule.clean), CoopStar(StarRule.fast, 60)), world: 2),
  CoopLevel(14, CoopKind.corde, Tr('La corde dans la lave', 'The Rope in the Lava'), Tr('La corde est plus courte et les boules de lave plus rapides', 'The rope is shorter and the lava balls faster'), seconds: 75, stars: (CoopStar(StarRule.slack), CoopStar(StarRule.low)), world: 2, speed: 1.2),
  CoopLevel(15, CoopKind.ver, Tr('Le Ver de forge', 'The Forge Worm'), Tr('Touchez les anneaux de votre couleur, dans l\'ordre des numéros. Toucher celui d\'un autre fait perdre', 'Hit the rings of your color, in number order. Touching someone else\'s loses'), seconds: 130, stars: (CoopStar(StarRule.fast, 80), CoopStar(StarRule.turns)), world: 2),
  // --- L'espace ---
  CoopLevel(16, CoopKind.fil, Tr('Le fil d\'étoiles', 'The Star Thread'), Tr('Reliez du doigt les étoiles de votre couleur dans l\'ordre, sans toucher celles des autres ni les météores', 'Join the stars of your color in order with your finger, avoiding the others\' stars and the meteors'), seconds: 120, stars: (CoopStar(StarRule.unbroken), CoopStar(StarRule.fast, 55)), world: 3),
  CoopLevel(17, CoopKind.signaux, Tr('Les signaux', 'The Signals'), Tr('L\'un voit l\'étoile et la montre, l\'autre la touche. Une erreur et tout recommence', 'One sees the star and points, the other touches it. One mistake and you start over'), seconds: 110, stars: (CoopStar(StarRule.fast, 60), CoopStar(StarRule.chain, 3.5)), world: 3),
  CoopLevel(18, CoopKind.decoupe, Tr('La découpe des étoiles', 'The Star Slash'), Tr('Plus de poissons, plus vite, et plus d\'oursins', 'More fish, faster, and more urchins'), seconds: 80, stars: (CoopStar(StarRule.escaped, 8), CoopStar(StarRule.combo, 6)), world: 3, speed: 1.2),
  CoopLevel(19, CoopKind.moulinet, Tr('Le grand moulinet', 'The Great Reel'), Tr('Moulinez tous en tournant le doigt. Quand le moulinet vire au rouge, plus personne ne bouge !', 'Reel by circling your finger. When the reel turns red, nobody moves!'), seconds: 100, stars: (CoopStar(StarRule.fast, 65), CoopStar(StarRule.forward)), world: 3),
  CoopLevel(20, CoopKind.devoreur, Tr('Le Dévoreur d\'étoiles', 'The Star Eater'), Tr('Il avale l\'un de vous : tenez sa gueule ouverte pendant qu\'il frappe le cœur', 'It swallows one of you: hold its jaws open while they strike the heart'), seconds: 180, stars: (CoopStar(StarRule.meal, 4), CoopStar(StarRule.fast, 110)), world: 3),
];

const coopMaxPlayers = 4;

/// Chaque jour, les premières victoires paient en entier ; ensuite, une part.
const coopFullWins = 3;
const coopLaterShare = 0.25;

// --- Réglages des défis (terrain de 400 sur 720) ---

/// Le grand banc : prises par joueur, et poissons qui arrivent par seconde et par joueur.
const bancGoal = 24, bancFlow = 0.95;

/// La commande : prises par joueur, poissons par seconde (base, puis par joueur), et secondes perdues par erreur.
const orderGoal = 24, orderFlow = 0.9, orderFlowEach = 0.55, orderPenalty = 4.0;

/// Les Espadons jumeaux : coups à donner (base, puis par joueur), et écart permis entre les deux touches.
const twinHits = 4, twinHitsEach = 1;
const twinTogether = 0.7;

/// Une couleur par joueur, dans l'ordre du groupe.
const coopColors = [Color(0xFFFF7A59), Color(0xFFFFD23F), Color(0xFF7CE38B), Color(0xFFC79BFF)];

/// Pourquoi l'essai est perdu : court, pour la bannière sous le nom du joueur.
String coopLossText(String why) => switch (why) {
      'oursin' => tr('Un oursin touché', 'Touched an urchin'),
      'poisson' => tr('Un poisson touché', 'Touched a fish'),
      'ligne' => tr('Resté sur la ligne', 'Caught on the line'),
      'corde' => tr('La corde a cassé', 'The rope snapped'),
      'meteore' => tr('Un météore touché', 'Hit by a meteor'),
      'meduse' => tr('Une méduse touchée', 'Touched a jellyfish'),
      'mur' => tr('Coincé contre la vanne', 'Caught by the gate'),
      'rond' => tr('Le mauvais rond', 'Wrong circle'),
      'moulin' => tr('Il a bougé pendant le rouge', 'Moved while it was red'),
      'boss' => tr('Le boss touché', 'Touched the boss'),
      'machoire' => tr('Touché par son jet', 'Hit by its jet'),
      'anneau' => tr('Le mauvais anneau', 'Wrong ring'),
      'etoile' => tr('La mauvaise étoile', 'Wrong star'),
      'acide' => tr('Une bulle d\'acide', 'An acid bubble'),
      'temps' => tr('Le moins de prises, temps écoulé', 'Fewest catches, time\'s up'),
      _ => tr('Temps écoulé', 'Time\'s up'),
    };
