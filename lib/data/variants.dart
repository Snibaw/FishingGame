import 'dart:math';
import 'dart:ui';

import 'species.dart';

/// Variantes de couleur d'un poisson (façon shiny). Une seule par poisson.
/// [chance] : probabilité de base à chaque poisson qui apparaît.
enum Variant {
  normal('Normal', Color(0xFFFFFFFF), 0, 1, 1, 1, 0),
  argente('Argenté', Color(0xFFE0E6EE), 0.025, 1.8, 2, 3, 0.03),
  dore('Doré', Color(0xFFFFC93C), 0.007, 4, 5, 8, 0.08),
  arcEnCiel('Arc-en-ciel', Color(0xFFFF6BD6), 0.002, 8, 12, 20, 0.15),
  fantome('Fantôme', Color(0xFFB8F2FF), 0.0008, 15, 25, 40, 0.25),
  shiny('Couleur alternative', Color(0xFF7CFC9A), 0.0003, 30, 60, 100, 1 / 3);

  const Variant(this.label, this.color, this.chance, this.valueMult, this.scaleMult, this.xpMult, this.bossShare);

  /// Part du dernier boss croisé au-dessus du poisson (or, XP) : le tiers au plus, pour la plus rare.
  final double bossShare;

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
  geant('Géant', 0.025, 2.2, 4),
  minuscule('Minuscule', 0.025, 0.45, 2),
  lumineux('Lumineux', 0.012, 1, 3),
  tachete('Tacheté', 0.005, 1, 6),
  zebre('Zébré', 0.003, 1, 10);

  /// Ancien nom d'une mutation retirée, pour relire les vieilles sauvegardes.
  static String migrate(String name) => name == 'deuxTetes' ? 'zebre' : name;

  /// Motif posé sur le sprite (rayures ou taches), sans redessiner l'image.
  bool get patterned => this == tachete || this == zebre;

  /// Une mutation rapporte aussi plus d'XP et d'écailles.
  static const xpMult = 3.0, scaleMult = 2.0;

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

/// Valeur de base (en or, avant taille et bonus) d'une espèce dans une variante : une part du boss au-dessus,
/// jamais moins que l'ancien multiplicateur (on ne baisse jamais un gain).
double variantValue(Species s, Variant v) =>
    v == Variant.normal || s.boss ? s.value.toDouble() : max(bossAbove(s).value * v.bossShare, s.value * v.valueMult);

/// Même principe pour l'XP.
double variantXp(Species s, Variant v) =>
    v == Variant.normal || s.boss ? s.xp.toDouble() : max(bossAbove(s).xp * v.bossShare, s.xp * v.xpMult);

/// Écailles d'un boss : 200, plus 1 par mètre de profondeur.
double bossScales(Species b) => 200.0 + b.minDepth;

/// Écailles d'une espèce (de base [normal]) dans une variante : une part des écailles du boss au-dessus,
/// jamais moins que l'ancien multiplicateur.
double variantScales(Species s, Variant v, int normal) => s.boss
    ? bossScales(s)
    : v == Variant.normal
        ? normal.toDouble()
        : max(bossScales(bossAbove(s)) * v.bossShare, normal * v.scaleMult);
