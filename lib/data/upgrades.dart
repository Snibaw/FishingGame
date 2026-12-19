import 'dart:math';

import 'cards.dart';
import 'fleet.dart';

const Set<int> _first = {0}, _second = {1}, _both = {0, 1};

/// Améliorations de la canne, achetées en or. Équilibrage centralisé ici.
enum Upgrade {
  // Ordre de déblocage voulu par Romain : plomb d'abord, puis du moins au plus intéressant.
  // Plomb et poumons, les plus utiles, coûtent le plus cher et grimpent le plus vite.
  poumons('Poumons', 'Retiens ton souffle plus longtemps pour plonger plus loin', 90, maxLevel: 25, unlockLevel: 6, growth: 1.42, worlds: _both),
  plomb('Plomb', 'L\'hameçon descend plus vite', 70, maxLevel: 25, unlockLevel: 2, growth: 1.42, worlds: _both),

  /// Retirée (Romain : un gros hameçon accroche tout et empêche de descendre). Gardée pour les sauvegardes.
  hamecon('Hameçon', 'Retirée', 35, maxLevel: 0, unlockLevel: 9999),
  criee('Criée', 'Les poissons se vendent plus cher', 110, maxLevel: 30, unlockLevel: 9, growth: 1.38, worlds: _both),
  ferrage('Ferrage', 'Agrandit la zone verte du mini-jeu de ferrage', 40, maxLevel: 15, unlockLevel: 3, growth: 1.34),
  lanterne('Lanterne', 'Plus de lumière autour de l\'hameçon dans le noir', 60, maxLevel: 15, unlockLevel: 7, growth: 1.34, worlds: _both),
  moulinet('Moulinet', 'L\'hameçon suit ton doigt plus vite', 35, maxLevel: 15, unlockLevel: 5, growth: 1.34, worlds: _both),

  /// Amélioration rare : 5 niveaux seulement, de plus en plus chers.
  esquive('Esquive', 'Chaque poisson frôlé sans le toucher augmente plus le butin', 600, maxLevel: 5, unlockLevel: 14, growth: 3.2),

  /// Ouvre la fosse (sous 600 m). Proposée seulement après la première ascension.
  coque('Coque renforcée', 'Résiste à la pression : ouvre la fosse, sous 600 m', 25000, maxLevel: 1, unlockLevel: 11),

  // Améliorations ajoutées après la criée, débloquées une à une.
  epuisette('Épuisette', 'Chance de garder un poisson quand le combat final rate', 500, maxLevel: 10, unlockLevel: 12, growth: 1.5),
  flotteur('Flotteur', 'Plus d\'XP à chaque plongée', 300, maxLevel: 20, unlockLevel: 13, growth: 1.3),
  grattoir('Grattoir', 'Plus d\'écailles par poisson', 400, maxLevel: 20, unlockLevel: 16, growth: 1.3),
  combinaison('Combinaison', 'Les chocs coûtent moins d\'air', 700, maxLevel: 10, unlockLevel: 18, growth: 1.45),
  cuillere('Cuillère scintillante', 'Les variantes (argentées, dorées…) sortent plus souvent', 1500, maxLevel: 10, unlockLevel: 20, growth: 1.6),
  boiteAppats('Boîte à appâts', 'Un appât acheté dure une plongée de plus par niveau', 2000, maxLevel: 5, unlockLevel: 22, growth: 2.5),

  // --- Canne en os de la mer préhistorique ---
  /// Le ferrage y est inversé : une zone plus petite aide (le poisson veut y entrer).
  discretion('Discrétion', 'Rétrécit la zone verte du ferrage : le poisson qui te chasse a plus de mal à y entrer', 60,
      maxLevel: 15, unlockLevel: 3, growth: 1.34, worlds: _second),
  harponOs('Harpon d\'os', 'Perce la coquille des carapacés : 3 coups, puis 2, puis 1', 4000,
      maxLevel: 3, unlockLevel: 4, growth: 4, worlds: _second),
  cage('Cage à prises', 'Chance de garder ta prise quand un prédateur en colère la mord', 700,
      maxLevel: 10, unlockLevel: 8, growth: 1.5, worlds: _second);

  const Upgrade(this.label, this.description, this.baseCost,
      {required this.maxLevel, required this.unlockLevel, this.growth = 1.32, this.worlds = _first});

  /// Mondes où l'amélioration fait partie de la canne (chaque monde a sa canne).
  final Set<int> worlds;

  /// Hausse du prix à chaque niveau.
  final double growth;

  final String label;
  final String description;
  final int baseCost;
  final int maxLevel;

  /// Niveau du joueur à partir duquel l'amélioration apparaît dans la boutique (une à la fois).
  final int unlockLevel;

  /// Le tout premier plomb coûte 1 or : la première amélioration est toujours à portée.
  int costAt(int level) => this == Upgrade.plomb && level == 0 ? 1 : (baseCost * pow(growth, level)).round();

  /// Ancienne formule de prix, pour rembourser l'hameçon retiré.
  int legacyCostAt(int level) => (baseCost * pow(1.55, level)).round();

  /// Texte de l'effet au niveau donné, pour l'afficher dans la boutique.
  String effectAt(int level) => '${effectValue(level)}$effectUnit';

  /// Effet chiffré, sans son unité (l'écran Améliorer écrit « avant → après unité »).
  String effectValue(int level) {
    final s = DiveStats.fromLevels({this: level});
    switch (this) {
      case Upgrade.poumons:
        return s.diveTime.toStringAsFixed(0);
      case Upgrade.plomb:
        return s.descentSpeed.toStringAsFixed(1).replaceAll('.', ',');
      case Upgrade.moulinet:
        return '${(s.follow * 10).round()} %';
      case Upgrade.lanterne:
        return '${s.lightRadius.round()}';
      case Upgrade.ferrage:
        return '${(s.reelZone * 100).round()} %';
      case Upgrade.hamecon:
        return '${s.mouthRadius.round()}';
      case Upgrade.esquive:
        return '+${(s.dodgeStep * 100).round()} %';
      case Upgrade.criee:
        return '×${s.sellMultiplier.toStringAsFixed(2).replaceAll('.', ',')}';
      case Upgrade.coque:
        return level > 0 ? 'Fosse ouverte' : 'Fosse fermée';
      case Upgrade.epuisette:
        return '${2 * level} %';
      case Upgrade.flotteur:
        return '+${4 * level} %';
      case Upgrade.grattoir:
        return '+${5 * level} %';
      case Upgrade.combinaison:
        return '-${3 * level} %';
      case Upgrade.cuillere:
        return '+${6 * level} %';
      case Upgrade.boiteAppats:
        return '${1 + level}';
      case Upgrade.discretion:
        return '${(DiveStats.prehistoricZone(level) * 100).round()} %';
      case Upgrade.harponOs:
        return level == 0 ? 'Aucun' : '${4 - level} coup${level < 3 ? 's' : ''}';
      case Upgrade.cage:
        return '${(DiveStats.cageChanceAt(level) * 100).round()} %';
    }
  }

  /// Unité, écrite une seule fois à la fin.
  String get effectUnit => switch (this) {
        Upgrade.poumons => ' s',
        Upgrade.plomb => ' m/s',
        Upgrade.lanterne || Upgrade.hamecon => ' px',
        Upgrade.esquive => ' par poisson',
        Upgrade.flotteur => ' d\'XP',
        Upgrade.grattoir => ' d\'écailles',
        Upgrade.combinaison => ' par choc',
        Upgrade.cuillere => ' de variantes',
        Upgrade.boiteAppats => ' plongées par appât',
        Upgrade.cage => ' de garder la prise',
        _ => '',
      };
}

/// Caractéristiques d'une plongée, calculées à partir des niveaux d'amélioration.
class DiveStats {
  const DiveStats({
    required this.diveTime,
    required this.descentSpeed,
    required this.follow,
    required this.lightRadius,
    required this.reelZone,
    required this.mouthRadius,
    required this.sellMultiplier,
    this.hull = false,
    required this.cards,
    this.dodgeStep = 0.05,
    this.world = 0,
    this.shellHits = 4,
    this.cageChance = 0,
  });

  /// Monde de la plongée (0 : la mer, 1 : la mer préhistorique).
  final int world;

  /// Coups pour percer la coquille d'un carapacé (harpon d'os), et chance de garder sa prise face à un prédateur.
  final int shellHits;
  final double cageChance;

  /// Zone de ferrage inversé : plus elle est petite, plus c'est facile (amélioration Discrétion).
  static double prehistoricZone(int level) => max(0.12, 0.34 - 0.014 * level);
  static double cageChanceAt(int level) => 0.06 * level;

  /// Bonus de butin gagné par poisson frôlé sans le toucher (×1,05, ×1,10…).
  final double dodgeStep;

  /// Les cartes possédées ([cards]) s'ajoutent aux améliorations de la canne.
  factory DiveStats.fromLevels(Map<Upgrade, int> levels,
      [Set<String> cards = const {},
      Map<String, int> cardLevels = const {},
      Map<String, int> crew = const {},
      Map<BoatUpgrade, int> fleet = const {},
      int world = 0]) {
    int l(Upgrade u) => levels[u] ?? 0;
    final c = CardEffects(cards, cardLevels);
    // Améliorations des bateaux : leurs niveaux cumulés sur la flotte aident aussi en plongée.
    int f(BoatUpgrade u) => fleet[u] ?? 0;
    c.sellMult *= 1 + 0.02 * f(BoatUpgrade.treuil);
    c.scaleMult *= 1 + 0.02 * f(BoatUpgrade.vivier);
    c.extraDiveTime += 0.3 * f(BoatUpgrade.cale);
    c.descentMult *= 1 + 0.01 * f(BoatUpgrade.moteur);
    c.variantLuck *= 1 + 0.02 * f(BoatUpgrade.sonar);
    c.netChance += 0.01 * f(BoatUpgrade.filet);
    // Marins embarqués qui aident en plongée.
    double m(String id) => crew.containsKey(id) ? (cardById(id)?.vAt(crew[id]!) ?? 0) : 0;
    c.extraDiveTime += m('marin_nageur');
    c.xpMult *= 1 + m('marin_conteuse') / 100;
    c.descentMult *= 1 + m('marin_pilote') / 100;
    c.freeHits += m('marin_soigneuse').round();
    c.sellMult *= 1 + m('marin_tresorier') / 100;
    c.reelZoneBonus += m('marin_ligne') / 100;
    c.netChance += 0.02 * l(Upgrade.epuisette);
    c.xpMult *= 1 + 0.04 * l(Upgrade.flotteur);
    c.scaleMult *= 1 + 0.05 * l(Upgrade.grattoir);
    c.hitCost *= 1 - 0.03 * l(Upgrade.combinaison);
    c.variantLuck *= 1 + 0.06 * l(Upgrade.cuillere);
    // La mer préhistorique rapporte nettement plus (or et écailles).
    if (world == 1) {
      c.sellMult *= 1.5;
      c.scaleMult *= 3;
      c.chestGoldMult *= 2;
    }
    return DiveStats(
      diveTime: 14.0 + 4.0 * l(Upgrade.poumons) + c.extraDiveTime,
      descentSpeed: (4.5 + 0.9 * l(Upgrade.plomb)) * c.descentMult,
      follow: 5.0 + 1.2 * l(Upgrade.moulinet),
      lightRadius: (170.0 + 30 * l(Upgrade.lanterne)) * c.lightMult,
      reelZone: world == 1
          ? max(0.1, prehistoricZone(l(Upgrade.discretion)) - c.reelZoneBonus * 0.5)
          : min(0.8, 0.24 + 0.022 * l(Upgrade.ferrage) + c.reelZoneBonus),
      mouthRadius: 13.0,
      dodgeStep: 0.05 + 0.01 * l(Upgrade.esquive) + c.dodgeBonus,
      sellMultiplier: (1.0 + 0.12 * l(Upgrade.criee)) * c.sellMult,
      hull: world == 1 || l(Upgrade.coque) > 0,
      cards: c,
      world: world,
      shellHits: 4 - l(Upgrade.harponOs),
      cageChance: cageChanceAt(l(Upgrade.cage)),
    );
  }

  /// Effets des cartes possédées (crochets, chances de variante, sonar…).
  final CardEffects cards;

  /// Secondes avant la fin de la plongée.
  final double diveTime;

  /// Mètres par seconde.
  final double descentSpeed;

  /// Vitesse à laquelle l'hameçon rejoint le doigt.
  final double follow;
  final double lightRadius;

  /// Largeur de la zone de ferrage, en part de la barre.
  final double reelZone;

  /// Rayon de la zone qui accroche la bouche, en pixels.
  final double mouthRadius;
  final double sellMultiplier;

  /// Coque renforcée : la fosse est ouverte (sinon, un requin géant avale l'hameçon sous 600 m).
  final bool hull;
}
