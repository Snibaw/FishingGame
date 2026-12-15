import 'dart:math';

/// Améliorations de la canne, achetées en or. Équilibrage centralisé ici.
enum Upgrade {
  poumons('Poumons', 'Temps sous l\'eau', 30, maxLevel: 25),
  plomb('Plomb', 'Vitesse de descente', 40, maxLevel: 25),
  moulinet('Moulinet', 'Réactivité au doigt', 25, maxLevel: 15),
  lanterne('Lanterne', 'Taille de la lumière', 50, maxLevel: 15),
  ferrage('Ferrage', 'Zone de ferrage plus large', 45, maxLevel: 15),
  hamecon('Hameçon', 'Zone qui accroche la bouche', 35, maxLevel: 12),
  criee('Criée', 'Prix de vente', 80, maxLevel: 30);

  const Upgrade(this.label, this.description, this.baseCost, {required this.maxLevel});

  final String label;
  final String description;
  final int baseCost;
  final int maxLevel;

  int costAt(int level) => (baseCost * pow(1.55, level)).round();

  /// Texte de l'effet au niveau donné, pour l'afficher dans la boutique.
  String effectAt(int level) {
    final s = DiveStats.fromLevels({this: level});
    switch (this) {
      case Upgrade.poumons:
        return '${s.diveTime.toStringAsFixed(0)} s';
      case Upgrade.plomb:
        return '${s.descentSpeed.toStringAsFixed(1)} m/s';
      case Upgrade.moulinet:
        return '${(s.follow * 10).round()} %';
      case Upgrade.lanterne:
        return '${s.lightRadius.round()} px';
      case Upgrade.ferrage:
        return '${(s.reelZone * 100).round()} %';
      case Upgrade.hamecon:
        return '${s.mouthRadius.round()} px';
      case Upgrade.criee:
        return '×${s.sellMultiplier.toStringAsFixed(2)}';
    }
  }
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
  });

  factory DiveStats.fromLevels(Map<Upgrade, int> levels) {
    int l(Upgrade u) => levels[u] ?? 0;
    return DiveStats(
      diveTime: 14.0 + 2.5 * l(Upgrade.poumons),
      descentSpeed: 4.5 + 0.55 * l(Upgrade.plomb),
      follow: 5.0 + 1.2 * l(Upgrade.moulinet),
      lightRadius: 120.0 + 18 * l(Upgrade.lanterne),
      reelZone: 0.24 + 0.022 * l(Upgrade.ferrage),
      mouthRadius: 12.0 + 2.5 * l(Upgrade.hamecon),
      sellMultiplier: 1.0 + 0.12 * l(Upgrade.criee),
    );
  }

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
}
