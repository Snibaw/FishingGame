import 'dart:math';
import 'dart:ui';

/// Variantes de couleur d'un poisson (façon shiny). Une seule par poisson.
/// [chance] : probabilité de base à chaque poisson qui apparaît.
enum Variant {
  normal('Normal', Color(0xFFFFFFFF), 0, 1, 1, 1),
  argente('Argenté', Color(0xFFE0E6EE), 0.025, 2, 2, 3),
  dore('Doré', Color(0xFFFFC93C), 0.007, 6, 5, 8),
  arcEnCiel('Arc-en-ciel', Color(0xFFFF6BD6), 0.002, 15, 12, 20),
  fantome('Fantôme', Color(0xFFB8F2FF), 0.0008, 30, 25, 40),
  shiny('Couleur alternative', Color(0xFF7CFC9A), 0.0003, 80, 60, 100);

  const Variant(this.label, this.color, this.chance, this.valueMult, this.scaleMult, this.xpMult);

  /// Une variante rapporte beaucoup d'XP : un doré, c'est une fête.
  final double xpMult;

  final String label;
  final Color color;
  final double chance;
  final double valueMult;
  final double scaleMult;

  /// Assez rare pour être annoncé par un éclat de lumière.
  bool get announced => index >= Variant.dore.index;

  /// Tire une variante. [luck] multiplie toutes les chances (cartes, appâts).
  static Variant roll(Random rng, double luck) {
    final r = rng.nextDouble();
    var acc = 0.0;
    for (final v in Variant.values.reversed) {
      if (v == Variant.normal) break;
      acc += v.chance * luck;
      if (r < acc) return v;
    }
    return Variant.normal;
  }
}

/// Mutations, cumulables avec une variante. Une seule par poisson.
enum Mutation {
  aucune('', 0, 1, 1),
  geant('Géant', 0.025, 2.2, 3),
  minuscule('Minuscule', 0.025, 0.45, 1.5),
  lumineux('Lumineux', 0.012, 1, 2.5),
  deuxTetes('À deux têtes', 0.003, 1, 8);

  const Mutation(this.label, this.chance, this.sizeMult, this.valueMult);

  final String label;
  final double chance;

  /// Multiplicateur de taille (affichée et à l'écran).
  final double sizeMult;
  final double valueMult;

  static Mutation roll(Random rng, double luck) {
    final r = rng.nextDouble();
    var acc = 0.0;
    for (final m in Mutation.values) {
      if (m == Mutation.aucune) continue;
      acc += m.chance * luck;
      if (r < acc) return m;
    }
    return Mutation.aucune;
  }
}

/// Coffres et bouteilles trouvés pendant la plongée.
/// On ne les garde que si on remonte avec au moins un poisson.
enum ChestTier {
  bouteille('Bouteille à la mer', Color(0xFF9CE6C9), 0, 30, 3),
  coffre('Coffre', Color(0xFFC98B4A), 40, 120, 10),
  grosCoffre('Gros coffre', Color(0xFFFFD54F), 120, 450, 35);

  const ChestTier(this.label, this.color, this.minDepth, this.gold, this.scales);

  final String label;
  final Color color;
  final double minDepth;

  /// Récompenses de base, multipliées par la profondeur où il a été trouvé.
  final int gold;
  final int scales;
}
