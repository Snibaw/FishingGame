import 'dart:math';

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
        ChallengeKind.espece => 'Ferre $goal ${speciesById(speciesId!).name.toLowerCase()}${goal > 1 ? 's' : ''}',
        ChallengeKind.profondeur => 'Descends à $goal m',
        ChallengeKind.prises => 'Ferre $goal poissons',
        ChallengeKind.rares => 'Ferre $goal poisson${goal > 1 ? 's' : ''} rare${goal > 1 ? 's' : ''} ou mieux',
        ChallengeKind.esquives => 'Frôle $goal poissons sans les toucher',
        ChallengeKind.coffres => 'Ramène $goal coffre${goal > 1 ? 's' : ''} ou bouteille${goal > 1 ? 's' : ''}',
        ChallengeKind.variante => 'Attrape un poisson argenté ou mieux',
        ChallengeKind.epiqueProfond => 'Attrape $goal poisson${goal > 1 ? 's' : ''} épique${goal > 1 ? 's' : ''} en allant sous 250\u00A0m',
        ChallengeKind.boss => 'Bats un boss',
        ChallengeKind.mute => 'Attrape un poisson muté',
        ChallengeKind.prisesProfondes => 'Ramène $goal prises en allant sous 400\u00A0m',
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
  shiny('Appât scintillant', 'Variantes (argenté, doré…) 3 fois plus fréquentes', 30),
  profond('Appât des profondeurs', 'Poissons rares, épiques et légendaires 3 fois plus fréquents', 40),
  tresor('Appât à trésors', 'Trois fois plus de coffres et de bouteilles', 25),
  duJour('Appât du jour', 'Le poisson du jour se montre beaucoup plus souvent', 20),
  experience('Appât d\'expérience', '+50 % d\'XP pendant la plongée', 25),
  boss('Appât de boss', 'Le prochain boss battu donne +50 % de butin', 60),
  oxygene('Bouteille d\'oxygène', '+10 s d\'air pour la plongée', 30),
  pile('Pile', 'Une utilisation de pouvoir en plus pendant la plongée', 40);

  const Bait(this.label, this.description, this.price);
  final String label;
  final String description;
  final int price;

  /// Nom court utilisé après le préfixe « Appât : ».
  String get shortLabel => switch (this) {
        Bait.shiny => 'Scintillant',
        Bait.profond => 'Profondeurs',
        Bait.tresor => 'Trésors',
        Bait.duJour => 'Du jour',
        Bait.experience => 'Expérience',
        Bait.boss => 'Boss',
        Bait.oxygene => 'Oxygène',
        Bait.pile => 'Pile',
      };
}

/// Maîtrise d'une espèce : une étoile à 3, 10, 25, 50 et 100 prises
/// (un joueur très avancé a moins de 1 000 prises pour 157 espèces).
/// ★1-3 : +10 % d'or par étoile ; ★4 : +15 % écailles ; ★5 : chance de variante ×2 sur l'espèce.
const masterySteps = [3, 10, 25, 50, 100];
int masteryStars(int count) => masterySteps.where((s) => count >= s).length;
double masteryMult(int count) => 1 + 0.1 * (masteryStars(count) > 3 ? 3 : masteryStars(count));
double masteryScaleMult(int count) => masteryStars(count) >= 4 ? 1.15 : 1.0;
double masteryVariantMult(int count) => masteryStars(count) >= 5 ? 2.0 : 1.0;

