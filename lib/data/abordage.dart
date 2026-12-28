import 'dart:math';

import '../lang.dart';
import 'species.dart';
import 'variants.dart';

/// L'Abordage : le duel d'une semaine entre deux équipages. On équilibre ici ; le serveur (server/src/war.js) fait les
/// comptes : la journée d'un équipage est la moyenne de ceux qui ont joué, le dimanche compte double.

/// Le nom du mode, au seul endroit à changer.
const warName = Tr('L\'Abordage', 'Boarding');

const warTries = 3, warBossPoints = 5;

/// Ce qui fait le score d'un défi : la profondeur, les crochets remplis, la rareté de la prise ou la vitesse contre un boss.
enum WarGoal { depth, catches, rare, boss }

class WarChallenge {
  const WarChallenge(this._label, this._how, this.goal, {this.hooks = 0, this.air = 1, this.sinker = 1, this.light = 1, this.boss});
  final Tr _label, _how;
  String get label => _label.text;
  String get how => _how.text;
  final WarGoal goal;

  /// Crochets en plus, part d'air, descente et lumière : les mêmes pour tout le monde.
  final int hooks;
  final double air, sinker, light;

  /// Le boss à battre, pour [WarGoal.boss].
  final String? boss;
}

/// Du lundi au dimanche.
const warChallenges = [
  WarChallenge(Tr('Le grand fond', 'The deep'), Tr('Descends le plus bas possible avant d\'accrocher un poisson.', 'Go as deep as you can before hooking a fish.'), WarGoal.depth),
  WarChallenge(Tr('Pleine prise', 'Full catch'), Tr('Remplis tous tes crochets et remonte la prise.', 'Fill every hook and land the catch.'), WarGoal.catches, hooks: 7),
  WarChallenge(Tr('Contre la montre', 'Against the clock'), Tr('Bats le crabe géant le plus vite possible.', 'Beat the Giant Crab as fast as you can.'), WarGoal.boss, boss: 'boss_crabe'),
  WarChallenge(Tr('Nuit noire', 'Pitch black'), Tr('Le grand fond, presque sans lumière.', 'The deep, with hardly any light.'), WarGoal.depth, light: 0.45),
  WarChallenge(Tr('Souffle court', 'Short breath'), Tr('Remplis tes crochets avec peu d\'air.', 'Fill your hooks with little air.'), WarGoal.catches, hooks: 5, air: 0.6),
  WarChallenge(Tr('Les plus rares', 'Rarest catch'), Tr('Trois crochets : remonte les poissons les plus rares, variantes et mutations comprises.', 'Three hooks: land the rarest fish, variants and mutations included.'), WarGoal.rare, hooks: 2),
  WarChallenge(Tr('La grande plongée', 'The great dive'), Tr('Plomb lourd et descente rapide. Points doublés.', 'Heavy sinker, fast descent. Double points.'), WarGoal.depth, sinker: 1.4),
];

/// Numéro du jour dans la semaine (0 : lundi), à l'heure universelle, comme au serveur.
int warWeekday(int day) => (day + 3) % 7;

WarChallenge warChallenge(int day) => warChallenges[warWeekday(day)];

/// Ce que vaut un poisson au défi « Les plus rares ». La plus belle prise possible de la mer du jour vaut 100.
int rarePoints(Rarity r, Variant v, Mutation m) => (const [10, 20, 45, 90, 200][r.index] * v.valueMult * m.valueMult).round();

/// Profondeur, prises ou rareté : 0 à 100, en ligne droite jusqu'au maximum possible.
int warScoreOf(num done, num max_) => (100 * done / max(1, max_)).round().clamp(0, 100);

/// Contre un boss : 100 au temps de l'étoile « rapide », puis en ligne droite jusqu'à 10 au triple de ce temps.
/// Perdu : 0.
int warBossScore(bool won, double seconds, int par) => won ? (100 * (3 * par - seconds) / (2 * par)).round().clamp(10, 100) : 0;

/// Le butin d'une semaine, comme le coffre d'équipage : or et écailles en « meilleures plongées », perles et part de
/// nacre noire. Les vainqueurs ont le double et un tirage de carte. Plein à partir de [warFullDays] jours joués.
const warLoot = (dives: 10.0, scales: 8.0, pearls: 500.0, nacre: 0.05);
const warFullDays = 5;
