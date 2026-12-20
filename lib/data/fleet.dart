import 'zones.dart';

/// La flotte (mode idle) : des bateaux qui pêchent seuls, même appli fermée.
/// On équilibre ici.
enum BoatType {
  barque('La barque', 'Une petite barque à rames pour le lagon et le récif.', 2000, 2, Zone.recif, level: 15),
  chalutier('Le chalutier', 'Un vrai bateau de pêche, jusqu\'au grand bleu.', 15000, 4, Zone.grandBleu, level: 20),
  palangrier('Le palangrier', 'Ses longues lignes descendent jusqu\'au crépuscule.', 60000, 8, Zone.crepuscule, ascensions: 1),
  sousMarin('Le sous-marin', 'Il explore les abysses et ramène parfois des variantes.', 250000, 12, Zone.abysses, ascensions: 3),
  briseGlace('Le brise-glace', 'Taillé pour les hautes mers et les grandes expéditions.', 25000000, 16, Zone.fosse, ascensions: 5),
  galionAbysses('Le galion des abysses', 'Un navire légendaire aux cales immenses.', 250000000, 20, Zone.fosse, ascensions: 8),
  vaisseauAstral('Le vaisseau astral', 'Il sillonne tous les mondes connus.', 2000000000, 24, Zone.fosse, ascensions: 10),
  bathyscapheMere('Le bathyscaphe-mère', 'Le seul navire capable d\'explorer 1000 à 2000 m et ramener de la Nacre noire.', 25000000000, 30, Zone.fosse, ascensions: 15);

  const BoatType(this.label, this.description, this.price, this.holdHours, this.maxZone, {this.level = 0, this.ascensions = 0});

  final String label, description;
  final int price;

  /// Heures de pêche avant que la cale soit pleine (sans amélioration).
  final double holdHours;

  /// Région la plus profonde où il peut aller.
  final Zone maxZone;

  /// Conditions de déblocage : un niveau, ou un nombre d'ascensions.
  final int level, ascensions;

  String get unlockText => ascensions > 0 ? 'Après $ascensions ascension${ascensions > 1 ? 's' : ''}' : 'Niveau $level';
}

/// Améliorations d'un bateau (payées en or, gardées à l'ascension : décision de Romain).
enum BoatUpgrade {
  filet('Filet', 'Plus de poissons par heure, +8 % d\'écailles en excursion par niveau'),
  cale('Cale', 'Pêche plus longtemps avant d\'être pleine, +8 % de perles en excursion par niveau'),
  sonar('Sonar', 'Plus de chances de poissons rares'),
  radio('Radio', 'Plus de chances de tirer une carte en excursion'),
  moteur('Moteur', 'Excursions plus courtes'),
  treuil('Treuil', 'Plus d\'or ramené'),
  vivier('Vivier', 'Plus d\'écailles ramenées'),

  /// Amélioration de prestige (idée de Romain) : très chère en or ET en perles.
  nacre('Coffre de nacre', 'Chance de ramener une récolte ou une excursion doublée, et plus de perles pour toi');

  const BoatUpgrade(this.label, this.description);

  final String label, description;

  static const maxLevel = 20;

  /// Prix du niveau suivant, selon le prix du bateau.
  int costAt(BoatType b, int level) => this == BoatUpgrade.nacre
      ? ((b.price * 0.55 < 1000000 ? 1000000 : b.price * 0.55) * _pow(1.75, level)).round()
      : ((b.price * 0.2 * _base) * _pow(1.55, level) / 10).round() * 10;

  double get _base => switch (this) {
        BoatUpgrade.filet => 1.0,
        BoatUpgrade.cale => 0.8,
        BoatUpgrade.sonar => 1.4,
        BoatUpgrade.radio => 1.6,
        BoatUpgrade.moteur => 1.2,
        BoatUpgrade.treuil => 1.1,
        BoatUpgrade.vivier => 1.0,
        BoatUpgrade.nacre => 1.0,
      };

  /// Effet au niveau donné, pour l'écran d'amélioration (avant → après).
  String effectAt(BoatType b, int level) => switch (this) {
        BoatUpgrade.filet => '+${40 * level} % de poissons/h',
        BoatUpgrade.cale => '+${40 * level} % de cale',
        BoatUpgrade.sonar => '+${50 * level} % de rares',
        BoatUpgrade.radio => '+${2 * level} % de tirage',
        BoatUpgrade.moteur => '-${3 * level} % de durée',
        BoatUpgrade.treuil => '+${25 * level} % d\'or',
        BoatUpgrade.vivier => '+${25 * level} % d\'écailles',
        BoatUpgrade.nacre => '${nacreDouble(level)} % de butin ×2',
      };

  /// Coffre de nacre : chance (en %) qu'une récolte ou une excursion soit doublée.
  static int nacreDouble(int level) => 5 * level;

  /// Coffre de nacre : perles en plus pour le joueur, par niveau cumulé sur la flotte (en %).
  static const nacrePearlPct = 3.0;

  /// Perles demandées pour passer du niveau [level] au suivant (niveaux 6 à 20).
  static const pearlSteps = [10, 20, 35, 50, 75, 100, 130, 165, 205, 250, 300, 360, 430, 510, 600];
  static int pearlsAt(int level) => level >= 5 && level < maxLevel ? pearlSteps[level - 5] : 0;

  /// Coffre de nacre : des perles dès le niveau 1.
  static const nacrePearls = [10, 15, 25, 35, 50, 70, 95, 125, 160, 200, 250, 310, 380, 460, 550, 650, 760, 880, 1010, 1150];
  int pearlsFor(int level) => this == BoatUpgrade.nacre ? nacrePearls[level.clamp(0, maxLevel - 1)] : pearlsAt(level);

  /// Bonus en plongée par niveau, cumulé sur toute la flotte.
  static String diveEffect(BoatUpgrade u, int total) {
    String n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
    return switch (u) {
      BoatUpgrade.filet => '+${n(1.0 * total)} % de garder un poisson raté',
      BoatUpgrade.cale => '+${n(0.3 * total)} s d\'air',
      BoatUpgrade.sonar => '+${n(2.0 * total)} % de variantes',
      BoatUpgrade.radio => '+${n(0.5 * total)} % de tirage en fin de plongée',
      BoatUpgrade.moteur => '+${n(1.0 * total)} % de vitesse de descente',
      BoatUpgrade.treuil => '+${n(2.0 * total)} % d\'or des prises',
      BoatUpgrade.vivier => '+${n(2.0 * total)} % d\'écailles des prises',
      BoatUpgrade.nacre => '+${n(nacrePearlPct * total)} % de perles gagnées',
    };
  }

  static double _pow(double a, int n) {
    var r = 1.0;
    for (var i = 0; i < n; i++) {
      r *= a;
    }
    return r;
  }
}

/// Poissons pêchés par heure (sans amélioration).
const double fleetFishPerHour = 60;

/// Part de la valeur d'un poisson rapportée par la flotte (le jeu actif rapporte toujours plus).
const double fleetValueShare = 0.5;

/// Excursions : le bateau part un temps fixe et ramène un butin rare au lieu de pêcher.
enum Excursion {
  courte('Courte', 1, 'Écailles, un peu d\'or et de perles'),
  longue('Longue', 4, 'Écailles, or, perles, et une chance de carte'),
  grande('Grande expédition', 8, 'Beaucoup d\'écailles et de perles, meilleure chance de carte');

  const Excursion(this.label, this.hours, this.description);

  final String label;
  final double hours;
  final String description;
}

/// Chance de tirer une carte en excursion, en %, selon le bateau (courte, longue, grande).
const Map<BoatType, List<double>> excursionCardChance = {
  BoatType.barque: [0, 6, 15],
  BoatType.chalutier: [1, 9, 21],
  BoatType.palangrier: [2, 12, 27],
  BoatType.sousMarin: [4, 15, 34],
  BoatType.briseGlace: [6, 19, 42],
  BoatType.galionAbysses: [9, 24, 50],
  BoatType.vaisseauAstral: [12, 30, 60],
  BoatType.bathyscapheMere: [16, 38, 70],
};

/// Rareté de la carte tirée en excursion, en % : commune, peu commune, rare, épique, légendaire.
const Map<BoatType, List<double>> excursionCardRarity = {
  BoatType.barque: [40, 35, 22, 3, 0],
  BoatType.chalutier: [33, 32, 28, 7, 0],
  BoatType.palangrier: [27, 28, 33, 11, 1],
  BoatType.sousMarin: [20, 25, 38, 15, 2],
  BoatType.briseGlace: [14, 22, 40, 20, 4],
  BoatType.galionAbysses: [10, 18, 40, 25, 7],
  BoatType.vaisseauAstral: [6, 14, 38, 30, 12],
  BoatType.bathyscapheMere: [4, 10, 34, 34, 18],
};
