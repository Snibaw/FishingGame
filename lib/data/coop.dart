import 'dart:ui';

import '../lang.dart';

/// Mode coop : des niveaux courts, à 2, 3 ou 4 du même équipage. Même hameçon pour tous, sans carte ni bonus.
/// On équilibre ici ; ce que fait chaque défi est dans lib/game/coop/.
enum CoopKind { banc, silence, commande, lignes, espadons, corde, coffre, nautile, lanterne, vannes, ver, signaux, devoreur }

class CoopLevel {
  const CoopLevel(this.number, this.kind, this._name, this._how, {required this.seconds, this.speed = 1, this.world = 0});
  final int number;
  final CoopKind kind;
  final Tr _name, _how;
  String get name => _name.text;
  String get how => _how.text;

  /// Durée de l'essai (temps limite, ou temps à tenir).
  final double seconds;

  /// 1 : la première fois qu'on voit ce défi. Au-dessus : plus vite.
  final double speed;
  final int world;

  /// Or, XP et écailles, en « meilleures plongées » de chacun : 1 au niveau 1, 3 au niveau 10, 5 au niveau 20.
  double get dives => number <= 10 ? 1 + 2 * (number - 1) / 9 : 3 + 2 * (number - 10) / 10;

  /// Perles de la première victoire.
  double get firstPearls => 60 + 20.0 * number;

  /// Part du plus gros stock de nacre noire jamais eu.
  double get nacre => 0.01 * dives;
}

const coopLevels = [
  CoopLevel(1, CoopKind.banc, Tr('Le grand banc', 'The Great Shoal'), Tr('Pêchez assez de poissons à vous tous, sans toucher les oursins qui foncent de partout', 'Catch enough fish between you, dodging urchins from every side'), seconds: 80),
  CoopLevel(2, CoopKind.silence, Tr('La descente silencieuse', 'The Silent Descent'), Tr('Descendez tous jusqu\'en bas sans toucher un seul poisson', 'Everyone reaches the bottom without touching a single fish'), seconds: 60),
  CoopLevel(3, CoopKind.commande, Tr('La commande', 'The Order'), Tr('Chacun son espèce, entre les oursins. Une erreur coûte une prise et 4 secondes', 'Each your own species, between urchins. A mistake costs a catch and 4 seconds'), seconds: 90),
  CoopLevel(4, CoopKind.lignes, Tr('Les lignes rouges', 'The Red Lines'), Tr('De plus en plus de lignes rouges, de moins en moins de temps', 'More and more red lines, less and less time'), seconds: 60),
  CoopLevel(5, CoopKind.espadons, Tr('Les Espadons jumeaux', 'The Twin Swordfish'), Tr('Quand ils s\'arrêtent, touchez les deux cercles en même temps, chacun sa couleur. Ça se resserre à chaque coup', 'When they stop, hit both circles at once, each your own color. It gets tighter every hit'), seconds: 210),
  // --- La mer préhistorique ---
  CoopLevel(6, CoopKind.corde, Tr('La corde', 'The Rope'), Tr('Vous êtes attachés deux par deux : pêchez sans trop vous éloigner', 'You are tied in pairs: fish without drifting too far apart'), seconds: 75, world: 1),
  CoopLevel(7, CoopKind.silence, Tr('La descente des anciens', 'The Ancient Descent'), Tr('Descendez tous sans toucher un seul poisson, plus vite qu\'en mer', 'Everyone goes down without touching a fish, faster than at sea'), seconds: 65, world: 1, speed: 1.04),
  CoopLevel(8, CoopKind.coffre, Tr('Le coffre lourd', 'The Heavy Chest'), Tr('Il faut deux hameçons pour le monter. Les autres, ou l\'un des deux, chassent les prédateurs', 'It takes two hooks to lift it. The others, or one of you, chase off predators'), seconds: 110, world: 1),
  CoopLevel(9, CoopKind.lignes, Tr('La charge du Mosasaure', 'The Mosasaur\'s Charge'), Tr('Des lignes rouges plus nombreuses : laissez-vous de la place', 'More red lines: leave each other room'), seconds: 65, world: 1, speed: 1.15),
  CoopLevel(10, CoopKind.nautile, Tr('Le Nautile-Forteresse', 'The Fortress Nautilus'), Tr('Il poursuit l\'un de vous et tire très loin : sortez de son jet, les autres frappent dans son dos', 'It chases one of you and shoots very far: get out of its jet while the others strike from behind'), seconds: 120, world: 1),
  // --- Les volcans ---
  CoopLevel(11, CoopKind.lanterne, Tr('La lanterne', 'The Lantern'), Tr('Un seul d\'entre vous éclaire, et la lanterne change de main', 'Only one of you has light, and the lantern changes hands'), seconds: 90, world: 2),
  CoopLevel(12, CoopKind.vannes, Tr('Les vannes', 'The Sluice Gates'), Tr('Une porte reste ouverte tant qu\'un hameçon est sur sa vanne. Passez tous, cinq fois', 'A gate stays open while a hook is on its valve. All get through, five times'), seconds: 130, world: 2),
  CoopLevel(13, CoopKind.commande, Tr('La commande des volcans', 'The Volcano Order'), Tr('Chacun son espèce, dans une mer plus rapide', 'Each your own species, in faster waters'), seconds: 75, world: 2, speed: 1.25),
  CoopLevel(14, CoopKind.corde, Tr('La corde dans la lave', 'The Rope in the Lava'), Tr('La corde est plus courte et les boules de lave plus rapides', 'The rope is shorter and the lava balls faster'), seconds: 75, world: 2, speed: 1.2),
  CoopLevel(15, CoopKind.ver, Tr('Le Ver de forge', 'The Forge Worm'), Tr('Touchez les anneaux de votre couleur, dans l\'ordre des numéros', 'Hit the rings of your color, in number order'), seconds: 130, world: 2),
  // --- L'espace ---
  CoopLevel(16, CoopKind.silence, Tr('La pluie de météores', 'The Meteor Shower'), Tr('Descendez tous entre les météores sans en toucher un', 'Everyone goes down between the meteors without touching one'), seconds: 70, world: 3, speed: 1.08),
  CoopLevel(17, CoopKind.signaux, Tr('Les signaux', 'The Signals'), Tr('L\'un voit l\'étoile et la montre, l\'autre la touche. Une erreur et tout recommence', 'One sees the star and points, the other touches it. One mistake and you start over'), seconds: 110, world: 3),
  CoopLevel(18, CoopKind.coffre, Tr('Le coffre des étoiles', 'The Star Chest'), Tr('Deux hameçons pour le monter, et des prédateurs plus pressés', 'Two hooks to lift it, and hungrier predators'), seconds: 120, world: 3, speed: 1.3),
  CoopLevel(19, CoopKind.lignes, Tr('Le ciel rouge', 'The Red Sky'), Tr('Des lignes rouges partout', 'Red lines everywhere'), seconds: 70, world: 3, speed: 1.35),
  CoopLevel(20, CoopKind.devoreur, Tr('Le Dévoreur d\'étoiles', 'The Star Eater'), Tr('Il avale l\'un de vous : tenez sa gueule ouverte pendant qu\'il frappe le cœur', 'It swallows one of you: hold its jaws open while they strike the heart'), seconds: 180, world: 3),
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
      'predateur' => tr('Un prédateur a atteint le coffre', 'A predator reached the chest'),
      'boss' => tr('Le boss touché', 'Touched the boss'),
      'machoire' => tr('Touché par son jet', 'Hit by its jet'),
      'anneau' => tr('Le mauvais anneau', 'Wrong ring'),
      'etoile' => tr('La mauvaise étoile', 'Wrong star'),
      'acide' => tr('Une bulle d\'acide', 'An acid bubble'),
      'temps' => tr('Le moins de prises, temps écoulé', 'Fewest catches, time\'s up'),
      _ => tr('Temps écoulé', 'Time\'s up'),
    };
