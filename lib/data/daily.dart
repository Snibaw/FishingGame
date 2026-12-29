import 'dart:math';

import '../lang.dart';
import 'species.dart';

/// Défis du jour : 3 petites missions tirées chaque jour, payées en écailles.
///
/// À partir de l'ascension 4, des quêtes difficiles (épiques, boss, mutations, grands fonds) s'ajoutent au tirage
/// et donnent aussi des perles. Elles remplacent les anciens contrats du marchand.
enum ChallengeKind {
  espece,
  profondeur,
  prises,
  rares,
  esquives,
  coffres,
  variante,
  epiqueProfond,
  boss,
  mute,
  prisesProfondes;

  bool get hard => index >= epiqueProfond.index;
}

class Challenge {
  const Challenge(this.kind, this.goal, this.reward, {this.speciesId, this.pearls = 0});
  final ChallengeKind kind;
  final int goal;
  final int reward;
  final String? speciesId;

  /// Perles des quêtes difficiles.
  final int pearls;

  String get text => switch (kind) {
        ChallengeKind.espece => tr('Ferre $goal ${speciesById(speciesId!).name.toLowerCase()}${goal > 1 ? 's' : ''}', 'Catch $goal ${speciesById(speciesId!).name.toLowerCase()}'),
        ChallengeKind.profondeur => tr('Descends à $goal m', 'Dive to $goal m'),
        ChallengeKind.prises => tr('Ferre $goal poissons', 'Catch $goal fish'),
        ChallengeKind.rares => tr('Ferre $goal poisson${goal > 1 ? 's' : ''} rare${goal > 1 ? 's' : ''} ou mieux', 'Catch $goal rare or better fish'),
        ChallengeKind.esquives => tr('Frôle $goal poissons sans les toucher', 'Graze $goal fish without touching them'),
        ChallengeKind.coffres => tr('Ramène $goal coffre${goal > 1 ? 's' : ''} ou bouteille${goal > 1 ? 's' : ''}', 'Bring back $goal chest${goal > 1 ? 's' : ''} or bottle${goal > 1 ? 's' : ''}'),
        ChallengeKind.variante => tr('Attrape un poisson argenté ou mieux', 'Catch a silver or better fish'),
        ChallengeKind.epiqueProfond => tr('Attrape $goal poisson${goal > 1 ? 's' : ''} épique${goal > 1 ? 's' : ''} en allant sous 250\u00A0m', 'Catch $goal epic fish while diving below 250\u00A0m'),
        ChallengeKind.boss => tr('Bats un boss', 'Beat a boss'),
        ChallengeKind.mute => tr('Attrape un poisson muté', 'Catch a mutated fish'),
        ChallengeKind.prisesProfondes => tr('Ramène $goal prises en allant sous 800\u00A0m', 'Bring back $goal catches while diving below 800\u00A0m'),
      };

  /// Les défis du jour, toujours les mêmes pour une date donnée.
  /// [known] : espèces déjà vues, [bestDepth] : record de profondeur.
  static List<Challenge> forDay(DateTime day, Set<String> known, double bestDepth, {bool hard = false}) {
    final rng = Random(day.year * 10000 + day.month * 100 + day.day + 77);
    final easy = ChallengeKind.values.where((k) => !k.hard).toList()..shuffle(rng);
    // Joueur avancé : deux quêtes classiques et une difficile.
    final tough = ChallengeKind.values.where((k) => k.hard).toList()..shuffle(rng);
    final picked = hard ? [...easy.take(2), tough.first] : easy.take(3).toList();
    final species = allSpecies.where((s) => known.contains(s.id) && s.rarity.index <= Rarity.peuCommun.index).toList();
    return [
      for (final k in picked)
        switch (k) {
          ChallengeKind.espece => Challenge(k, 3 + rng.nextInt(3), 20,
              speciesId: species.isEmpty ? 'sardine' : species[rng.nextInt(species.length)].id),
          ChallengeKind.profondeur => Challenge(k, max(20, (bestDepth * 0.9 / 10).round() * 10), 20),
          ChallengeKind.prises => Challenge(k, 8 + rng.nextInt(5), 15),
          ChallengeKind.rares => Challenge(k, 1 + rng.nextInt(2), 30),
          ChallengeKind.esquives => Challenge(k, 8 + rng.nextInt(7), 25),
          ChallengeKind.coffres => Challenge(k, 1 + rng.nextInt(2), 20),
          ChallengeKind.variante => const Challenge(ChallengeKind.variante, 1, 40),
          ChallengeKind.epiqueProfond => Challenge(k, 1 + rng.nextInt(2), 60, pearls: 40),
          ChallengeKind.boss => Challenge(k, 1, 80, pearls: 60),
          ChallengeKind.mute => Challenge(k, 1, 60, pearls: 45),
          ChallengeKind.prisesProfondes => Challenge(k, 3 + rng.nextInt(3), 50, pearls: 35),
        },
    ];
  }

  /// Bonus quand les trois défis sont réussis.
  static const allDoneBonus = 100;
}

/// Appâts de l'échoppe : un seul à la fois, utilisé à la plongée suivante.
enum Bait {
  shiny(Tr('Appât scintillant', 'Shimmering bait'), Tr('Variantes (argenté, doré…) 3 fois plus fréquentes', 'Variants (silver, golden…) are 3 times more common'), 30),
  profond(Tr('Appât des profondeurs', 'Deep-sea bait'), Tr('Poissons rares, épiques et légendaires 3 fois plus fréquents', 'Rare, epic and legendary fish are 3 times more common'), 40),
  tresor(Tr('Appât à trésors', 'Treasure bait'), Tr('Trois fois plus de coffres et de bouteilles', 'Three times more chests and bottles'), 25),
  duJour(Tr('Appât du jour', 'Bait of the day'), Tr('Le poisson du jour se montre beaucoup plus souvent', 'The fish of the day shows up much more often'), 20),
  experience(Tr('Appât d\'expérience', 'Experience bait'), Tr('+50 % d\'XP pendant la plongée', '+50% XP during the dive'), 25),
  boss(Tr('Appât de boss', 'Boss bait'), Tr('Le prochain boss battu donne +50 % d\'or et d\'écailles', 'The next boss you beat drops +50% gold and scales'), 60),
  oxygene(Tr('Bouteille d\'oxygène', 'Oxygen tank'), Tr('+10 s d\'air pour la plongée', '+10 s of air for the dive'), 30),
  pile(Tr('Pile', 'Battery'), Tr('Une utilisation de pouvoir en plus pendant la plongée', 'One more power use during the dive'), 40);

  const Bait(this._label, this._description, this.price);
  final Tr _label;
  String get label => _label.text;
  final Tr _description;
  String get description => _description.text;
  final int price;

  /// Nom court utilisé après le préfixe « Appât : ».
  String get shortLabel => switch (this) {
        Bait.shiny => tr('Scintillant', 'Shimmering'),
        Bait.profond => tr('Profondeurs', 'Deep sea'),
        Bait.tresor => tr('Trésors', 'Treasure'),
        Bait.duJour => tr('Du jour', 'Of the day'),
        Bait.experience => tr('Expérience', 'Experience'),
        Bait.boss => 'Boss',
        Bait.oxygene => tr('Oxygène', 'Oxygen'),
        Bait.pile => tr('Pile', 'Battery'),
      };
}

/// Maîtrise d'une espèce : des étoiles selon le nombre de prises (Romain, 23/12).
/// Poisson : ★1 +20 % d'or, ★2 +30 % de chances de mutation, ★3 prise éclair, ★4 prise éclair parfaite,
/// ★5 chance de variante ×2. Boss (3 étoiles) : ★1 +20 % d'or, ★2 mutation, ★3 +100 % d'XP.
const fishMasterySteps = [3, 10, 25, 35, 50];
const uncommonMasterySteps = [2, 8, 18, 28, 40];
const rareMasterySteps = [2, 6, 12, 20, 28];
const epicMasterySteps = [1, 4, 8, 13, 18];
const legendaryMasterySteps = [1, 3, 5, 7, 10];
const bossMasterySteps = [3, 10, 30];
List<int> masteryStepsOf(Species s) {
  if (s.boss) return bossMasterySteps;
  return switch (s.rarity) {
    Rarity.commun => fishMasterySteps,
    Rarity.peuCommun => uncommonMasterySteps,
    Rarity.rare => rareMasterySteps,
    Rarity.epique => epicMasterySteps,
    Rarity.legendaire => legendaryMasterySteps,
  };
}
int masteryStars(Species s, int count) => masteryStepsOf(s).where((n) => count >= n).length;

const masteryGoldBonus = 0.2, masteryMutationBonus = 0.3, bossMaxXpBonus = 1.0;
double masteryMult(Species s, int count) => masteryStars(s, count) >= 1 ? 1 + masteryGoldBonus : 1.0;
double masteryXpMult(Species s, int count) => s.boss && masteryStars(s, count) >= 3 ? 1 + bossMaxXpBonus : 1.0;
double masteryMutationMult(Species s, int count) => masteryStars(s, count) >= 2 ? 1 + masteryMutationBonus : 1.0;
double masteryVariantMult(Species s, int count) => !s.boss && masteryStars(s, count) >= 5 ? 2.0 : 1.0;

/// Prise éclair : à partir de cette maîtrise, un poisson ordinaire se ferre d'un seul geste.
const eclairStars = 3;

/// À partir de cette maîtrise, la prise éclair donne aussi le bonus de prise parfaite.
const eclairPerfectStars = 4;

/// Prise parfaite : le poisson est resté dans la zone du début à la fin, l'or de la prise monte de cette part.
/// La prise éclair, donnée d'avance, ne la touche pas.
const perfectReelBonus = 0.25;

