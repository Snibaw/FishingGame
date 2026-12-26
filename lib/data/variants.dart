import 'dart:math';
import 'dart:ui';

import '../lang.dart';
import 'species.dart';
import 'zones.dart';

/// Variantes de couleur d'un poisson (façon shiny). Une seule par poisson.
/// [chance] : probabilité de base à chaque poisson qui apparaît.
enum Variant {
  normal(Tr.same('Normal'), Color(0xFFFFFFFF), 0, 1, 1, 1, 0),
  argente(Tr('Argenté', 'Silver'), Color(0xFFE0E6EE), 0.025, 1.8, 2, 3, 0.03),
  dore(Tr('Doré', 'Golden'), Color(0xFFFFC93C), 0.007, 4, 5, 8, 0.08),
  arcEnCiel(Tr('Arc-en-ciel', 'Rainbow'), Color(0xFFFF6BD6), 0.002, 8, 12, 20, 0.15),
  fantome(Tr('Fantôme', 'Ghost'), Color(0xFFB8F2FF), 0.0008, 15, 25, 40, 0.25),
  shiny(Tr('Couleur alternative', 'Alternate color'), Color(0xFF7CFC9A), 0.0003, 30, 60, 100, 1 / 3);

  const Variant(this._label, this.color, this.chance, this.valueMult, this.scaleMult, this.xpMult, this.bossShare);

  /// Part du dernier boss croisé au-dessus du poisson (or, XP) : le tiers au plus, pour la plus rare.
  final double bossShare;

  /// Une variante rapporte beaucoup d'XP : un doré, c'est une fête.
  final double xpMult;

  final Tr _label;
  String get label => _label.text;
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

  /// Tire une variante à coup sûr, avec les mêmes proportions entre elles que [roll].
  static Variant rollSure(Random rng) {
    final v = roll(rng, 1 / Variant.values.fold<double>(0, (a, v) => a + v.chance));
    return v == Variant.normal ? Variant.argente : v;
  }
}

/// Mutations, cumulables avec une variante. Une seule par poisson.
enum Mutation {
  aucune(Tr.same(''), 0, 1, 1),
  geant(Tr('Géant', 'Giant'), 0.025, 2.2, 4),
  minuscule(Tr('Minuscule', 'Tiny'), 0.025, 0.45, 2),
  lumineux(Tr('Lumineux', 'Glowing'), 0.012, 1, 3),
  tachete(Tr('Tacheté', 'Spotted'), 0.005, 1, 6),
  zebre(Tr('Zébré', 'Striped'), 0.003, 1, 10);

  /// Ancien nom d'une mutation retirée, pour relire les vieilles sauvegardes.
  static String migrate(String name) => name == 'deuxTetes' ? 'zebre' : name;

  /// Motif posé sur le sprite (rayures ou taches), sans redessiner l'image.
  bool get patterned => this == tachete || this == zebre;

  /// Une mutation rapporte aussi plus d'XP et d'écailles.
  static const xpMult = 3.0, scaleMult = 2.0;

  const Mutation(this._label, this.chance, this.sizeMult, this.valueMult);

  final Tr _label;
  String get label => _label.text;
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

  /// Tire une mutation à coup sûr, avec les mêmes proportions entre elles que [roll].
  static Mutation rollSure(Random rng) {
    final m = roll(rng, 1 / Mutation.values.fold<double>(0, (a, m) => a + m.chance));
    return m == Mutation.aucune ? Mutation.geant : m;
  }
}

/// Coffres et bouteilles trouvés pendant la plongée.
/// On ne les garde que si on remonte avec au moins un poisson.
/// Mouette de l'accueil : attente en secondes avant le premier passage puis entre deux passages (au moins, au plus),
/// et part de la meilleure plongée du cycle (or et écailles du monde) que sa bouteille ajoute. Romain, 25/12 :
/// il y en avait trop et elles donnaient trop peu.
const gullFirstWait = (120.0, 180.0);
const gullWait = (240.0, 360.0);
const gullShare = 0.15;

enum ChestTier {
  bouteille(Tr('Bouteille à la mer', 'Message in a bottle'), Color(0xFF9CE6C9), 0, 30, 3),
  coffre(Tr('Coffre', 'Chest'), Color(0xFFC98B4A), 65, 1200, 100),
  grosCoffre(Tr('Gros coffre', 'Big chest'), Color(0xFFFFD54F), 240, 4500, 350),

  /// Trouvés pendant les descentes accélérées, jamais au hasard.
  perleFeu(Tr('Perle de feu', 'Fire pearl'), Color(0xFFFF9800), 0, 60, 5),
  nid(Tr('Œufs de géant', 'Giant eggs'), Color(0xFFFFF3C4), 0, 700, 60),
  piece(Tr('Pièce ancienne', 'Ancient coin'), Color(0xFFFFD54F), 0, 40, 3);

  /// Part des coffres tirés qui apparaissent vraiment (les bouteilles, elles, apparaissent toujours).
  static const rarity = 0.1;

  /// Une bouteille compte pour un, un vrai coffre pour dix (cartes, perles du défi Sans filet).
  int get weight => switch (this) { perleFeu || piece => 0, bouteille => 1, nid => 3, _ => 10 };

  /// Petit butin : compté ensemble, sans ouverture au retour.
  bool get small => this != coffre && this != grosCoffre;

  const ChestTier(this._label, this.color, this.minDepth, this.gold, this.scales);

  final Tr _label;
  String get label => _label.text;
  final Color color;
  final double minDepth;

  /// Récompenses de base, multipliées par la profondeur où il a été trouvé.
  final int gold;
  final int scales;
}

/// L'or selon la difficulté (la profondeur où l'espèce apparaît). Poissons : ×1,5 en surface, ×0,2 à partir de
/// 3 000 m, en courbe pour qu'un poisson plus profond reste plus rentable. Boss : ×1,5 en surface, qui revient à ×1
/// à 1 000 m, sans jamais rien diviser.
double goldCurve(Species s) => s.boss
    ? pow(1.5, 1 - min(s.homeDepth, 1000) / 1000).toDouble()
    : 1.5 * pow(0.2 / 1.5, min(s.minDepth, 3000) / 3000).toDouble();

/// Poissons des mondes engloutis (mondes 5 à 8), monde par monde : sans ce facteur ils vaudraient moins que ceux des
/// mondes normaux. L'échelle des huit mondes doit toujours monter.
const sunkenFishGold = [96.0, 19.0, 23.0, 26.0];

/// Le prix propre d'une espèce, avant la courbe [goldCurve] : ce n'est pas la part du boss des variantes.
double ownGold(Species s) => !s.boss && s.minDepth >= abyssDepth ? s.value * sunkenFishGold[s.world] : s.value.toDouble();

/// Valeur de base (en or, avant taille et bonus) d'une espèce dans une variante : une part du boss au-dessus,
/// jamais moins que l'ancien multiplicateur (on ne baisse jamais un gain).
double variantValue(Species s, Variant v) =>
    v == Variant.normal || s.boss ? ownGold(s) : max(bossAbove(s).value * v.bossShare, ownGold(s) * v.valueMult);

/// Même principe pour l'XP.
double variantXp(Species s, Variant v) =>
    v == Variant.normal || s.boss ? s.xp.toDouble() : max(bossAbove(s).xp * v.bossShare, s.xp * v.xpMult);

/// Écailles d'un boss : 200, plus 1 par mètre de profondeur.
double bossScales(Species b) => 200.0 + b.homeDepth;

/// Écailles d'une espèce (de base [normal]) dans une variante : une part des écailles du boss au-dessus,
/// jamais moins que l'ancien multiplicateur.
double variantScales(Species s, Variant v, int normal) => s.boss
    ? bossScales(s)
    : v == Variant.normal
        ? normal.toDouble()
        : max(bossScales(bossAbove(s)) * v.bossShare, normal * v.scaleMult);
