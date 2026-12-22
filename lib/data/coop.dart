import 'dart:ui';

import '../lang.dart';

/// Mode coop : des niveaux courts, à 2, 3 ou 4 du même équipage. Même hameçon pour tous, sans carte ni bonus.
/// On équilibre ici ; ce que fait chaque défi est dans lib/game/coop/.
enum CoopKind { banc, silence, commande, lignes, espadons }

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
  CoopLevel(1, CoopKind.banc, Tr('Le grand banc', 'The Great Shoal'), Tr('Pêchez assez de poissons à vous tous, sans toucher un oursin', 'Catch enough fish between you, without touching an urchin'), seconds: 60),
  CoopLevel(2, CoopKind.silence, Tr('La descente silencieuse', 'The Silent Descent'), Tr('Descendez tous jusqu\'en bas sans toucher un seul poisson', 'Everyone reaches the bottom without touching a single fish'), seconds: 60),
  CoopLevel(3, CoopKind.commande, Tr('La commande', 'The Order'), Tr('Chacun pêche son espèce. Une mauvaise prise coûte 5 secondes', 'Each of you catches your own species. A wrong catch costs 5 seconds'), seconds: 70),
  CoopLevel(4, CoopKind.lignes, Tr('Les lignes rouges', 'The Red Lines'), Tr('Il fonce sur chacun de vous : laissez-vous de la place', 'It charges at each of you: leave each other room'), seconds: 60),
  CoopLevel(5, CoopKind.espadons, Tr('Les Espadons jumeaux', 'The Twin Swordfish'), Tr('Quand ils s\'arrêtent, touchez les deux cercles en même temps, chacun sa couleur', 'When they stop, hit both circles at the same time, each your own color'), seconds: 150),
];

const coopMaxPlayers = 4;

/// Chaque jour, les premières victoires paient en entier ; ensuite, une part.
const coopFullWins = 3;
const coopLaterShare = 0.25;

// --- Réglages des défis (terrain de 400 sur 720) ---

/// Le grand banc : prises par joueur, et poissons qui arrivent par seconde et par joueur.
const bancGoal = 14, bancFlow = 0.85;

/// La commande : prises par joueur, poissons par seconde (base, puis par joueur), et secondes perdues par erreur.
const orderGoal = 8, orderFlow = 0.9, orderFlowEach = 0.5, orderPenalty = 5.0;

/// Les Espadons jumeaux : coups à donner (base, puis par joueur), et écart permis entre les deux touches.
const twinHits = 3, twinHitsEach = 1;
const twinTogether = 0.8;

/// Une couleur par joueur, dans l'ordre du groupe.
const coopColors = [Color(0xFFFF7A59), Color(0xFFFFD23F), Color(0xFF7CE38B), Color(0xFFC79BFF)];

/// Pourquoi l'essai est perdu : court, pour la bannière sous le nom du joueur.
String coopLossText(String why) => switch (why) {
      'oursin' => tr('Un oursin touché', 'Touched an urchin'),
      'poisson' => tr('Un poisson touché', 'Touched a fish'),
      'ligne' => tr('Resté sur la ligne', 'Caught on the line'),
      'temps' => tr('Le moins de prises, temps écoulé', 'Fewest catches, time\'s up'),
      _ => tr('Temps écoulé', 'Time\'s up'),
    };
