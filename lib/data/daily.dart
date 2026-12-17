import 'dart:math';

import 'species.dart';

/// Défis du jour : 3 petites missions tirées chaque jour, payées en écailles.
enum ChallengeKind { espece, profondeur, prises, rares, esquives, coffres, variante }

class Challenge {
  const Challenge(this.kind, this.goal, this.reward, {this.speciesId});
  final ChallengeKind kind;
  final int goal;
  final int reward;
  final String? speciesId;

  String get text => switch (kind) {
        ChallengeKind.espece => 'Ferre $goal ${speciesById(speciesId!).name.toLowerCase()}${goal > 1 ? 's' : ''}',
        ChallengeKind.profondeur => 'Descends à $goal m',
        ChallengeKind.prises => 'Ferre $goal poissons',
        ChallengeKind.rares => 'Ferre $goal poisson${goal > 1 ? 's' : ''} rare${goal > 1 ? 's' : ''} ou mieux',
        ChallengeKind.esquives => 'Frôle $goal poissons sans les toucher',
        ChallengeKind.coffres => 'Ramène $goal coffre${goal > 1 ? 's' : ''} ou bouteille${goal > 1 ? 's' : ''}',
        ChallengeKind.variante => 'Attrape un poisson argenté ou mieux',
      };

  /// Les défis du jour, toujours les mêmes pour une date donnée.
  /// [known] : espèces déjà vues, [bestDepth] : record de profondeur.
  static List<Challenge> forDay(DateTime day, Set<String> known, double bestDepth) {
    final rng = Random(day.year * 10000 + day.month * 100 + day.day + 77);
    final kinds = [...ChallengeKind.values]..shuffle(rng);
    final picked = kinds.take(3).toList();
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
        },
    ];
  }

  /// Bonus quand les trois défis sont réussis.
  static const allDoneBonus = 100;
}

/// La marée : chaque heure, les 5 premières minutes donnent un bonus qui change d'heure en heure.
enum TideEffect {
  or('×2 or'),
  shiny('shinies ×3'),
  coffres('coffres ×3'),
  xp('×2 XP');

  const TideEffect(this.label);
  final String label;
}

class Tide {
  const Tide(this.effect, this.active, this.wait);

  final TideEffect effect;

  /// Marée haute en ce moment.
  final bool active;

  /// Temps restant de marée haute, ou temps avant la prochaine.
  final Duration wait;

  static const minutes = 5;

  static Tide at(DateTime now) {
    final hourIndex = now.difference(DateTime(2026)).inHours;
    final active = now.minute < minutes;
    if (active) {
      final end = DateTime(now.year, now.month, now.day, now.hour, minutes);
      return Tide(TideEffect.values[hourIndex % TideEffect.values.length], true, end.difference(now));
    }
    final next = DateTime(now.year, now.month, now.day, now.hour + 1);
    return Tide(TideEffect.values[(hourIndex + 1) % TideEffect.values.length], false, next.difference(now));
  }
}

/// Appâts de l'échoppe : un seul à la fois, utilisé à la plongée suivante.
enum Bait {
  shiny('Appât scintillant', 'Variantes (argenté, doré…) 3 fois plus fréquentes', 30),
  profond('Appât des profondeurs', 'Poissons rares, épiques et légendaires 3 fois plus fréquents', 40),
  tresor('Appât à trésors', 'Trois fois plus de coffres et de bouteilles', 25),
  duJour('Appât du jour', 'Le poisson du jour se montre beaucoup plus souvent', 20);

  const Bait(this.label, this.description, this.price);
  final String label;
  final String description;
  final int price;
}

/// Maîtrise d'une espèce : une étoile à 10, 50 et 100 prises, +10 % de valeur par étoile.
const masterySteps = [10, 50, 100];
int masteryStars(int count) => masterySteps.where((s) => count >= s).length;
double masteryMult(int count) => 1 + 0.1 * masteryStars(count);

/// Événement de la journée en mer : un seul par jour, tiré à partir de la date (dès la marée).
enum SeaEvent {
  tempete('Tempête', 'XP ×1,5 toute la journée'),
  migration('Grande migration', 'Poissons rares ×2'),
  pleineLune('Pleine lune', 'Variantes ×2'),
  epave('Épave signalée', 'Coffres ×2'),
  calme('Mer d\'huile', 'Or ×1,25');

  const SeaEvent(this.label, this.effect);
  final String label;
  final String effect;

  static SeaEvent of(DateTime day) {
    final n = DateTime(day.year, day.month, day.day).difference(DateTime(2026)).inDays;
    return SeaEvent.values[Random(n * 7919 + 13).nextInt(SeaEvent.values.length)];
  }
}
