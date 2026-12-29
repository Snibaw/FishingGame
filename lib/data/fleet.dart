import '../lang.dart';
import 'zones.dart';

/// La flotte (mode idle) : des bateaux qui pêchent seuls, même appli fermée.
/// On équilibre ici.
enum BoatType {
  barque(Tr('La barque', 'The rowboat'), Tr('Une petite barque à rames pour le lagon et le récif.', 'A small rowboat for the lagoon and the reef.'), 2000, 2, 18, 2, 3, Zone.recif, level: 15),
  chalutier(Tr('Le chalutier', 'The trawler'), Tr('Un vrai bateau de pêche, jusqu\'au grand bleu.', 'A real fishing boat, good down to the big blue.'), 15000, 4, 36, 2, 3.5, Zone.grandBleu, level: 20),
  palangrier(Tr('Le palangrier', 'The longliner'), Tr('Ses longues lignes descendent jusqu\'au crépuscule.', 'Its long lines reach down to the twilight.'), 60000, 8, 48, 2.5, 4, Zone.crepuscule, ascensions: 1),
  sousMarin(Tr('Le sous-marin', 'The submarine'), Tr('Il explore les abysses et ramène parfois des variantes.', 'It explores the abyss and sometimes brings back variants.'), 250000, 12, 56, 2.5, 4.5, Zone.abysses, ascensions: 3),
  briseGlace(Tr('Le brise-glace', 'The icebreaker'), Tr('Taillé pour les hautes mers et les grandes expéditions.', 'Built for the high seas and great expeditions.'), 25000000, 16, 64, 3, 5, Zone.fosse, ascensions: 5),
  galionAbysses(Tr('Le galion des abysses', 'The abyssal galleon'), Tr('Un navire légendaire aux cales immenses.', 'A legendary ship with huge holds.'), 250000000, 20, 72, 3, 6, Zone.fosse, ascensions: 8),
  vaisseauAstral(Tr('Le vaisseau astral', 'The astral vessel'), Tr('Il sillonne tous les mondes connus.', 'It sails every known world.'), 2000000000, 24, 80, 3.5, 7, Zone.fosse, ascensions: 10),
  bathyscapheMere(Tr('Le bathyscaphe-mère', 'The mother bathyscaphe'), Tr('Le seul navire capable d\'explorer 2000 à 4000 m et ramener de la Nacre noire.', 'The only ship able to explore 2000 to 4000 m and bring back black nacre.'), 25000000000, 30, 96, 4, 12, Zone.fosse, ascensions: 15);

  const BoatType(this._label, this._description, this.price, this.load, this.loadMax, this.holdStart, this.holdMax, this.maxZone, {this.level = 0, this.ascensions = 0});

  final Tr _label, _description;
  String get label => _label.text;
  String get description => _description.text;
  final int price;

  /// Contenu de la cale, en heures de pêche au rythme de base : au premier niveau et au niveau maximum.
  final double load, loadMax;

  /// Heures réelles pour remplir la cale, au premier niveau et au niveau maximum de l'amélioration Cale.
  /// Douze heures seulement pour le bateau le plus avancé, au maximum (Romain).
  final double holdStart, holdMax;

  /// Heures réelles de remplissage à un niveau de cale.
  double holdHoursAt(int level) => holdStart + (holdMax - holdStart) * level / BoatUpgrade.maxLevel;

  /// Ce que la cale contient à ce niveau. Elle se remplit plus vite que l'horloge : passer souvent paie.
  double loadAt(int level) => load + (loadMax - load) * level / BoatUpgrade.maxLevel;

  /// Région la plus profonde où il peut aller.
  final Zone maxZone;

  /// Conditions de déblocage : un niveau, ou un nombre d'ascensions.
  final int level, ascensions;

  String get unlockText => ascensions > 0 ? tr('Après $ascensions ascension${ascensions > 1 ? 's' : ''}', 'After $ascensions ascension${ascensions > 1 ? 's' : ''}') : tr('Niveau $level', 'Level $level');
}

/// Améliorations d'un bateau (payées en or, gardées à l'ascension : décision de Romain).
enum BoatUpgrade {
  filet(Tr('Filet', 'Net'), Tr('Plus de poissons par heure, +8 % d\'écailles en excursion par niveau', 'More fish per hour, +8% scales from expeditions per level')),
  cale(Tr('Cale', 'Hold'), Tr('Plus de poissons à chaque passage, +8 % de perles en excursion par niveau', 'More fish at each visit, +8% pearls from expeditions per level')),
  sonar(Tr.same('Sonar'), Tr('Plus de chances de poissons rares', 'Better odds of rare fish')),
  radio(Tr.same('Radio'), Tr('Plus de chances de tirer une carte en excursion', 'Better odds of drawing a card on expeditions')),
  moteur(Tr('Moteur', 'Engine'), Tr('Excursions plus courtes', 'Shorter expeditions')),
  treuil(Tr('Treuil', 'Winch'), Tr('Plus d\'or ramené', 'More gold brought back')),
  vivier(Tr('Vivier', 'Fish tank'), Tr('Plus d\'écailles ramenées', 'More scales brought back')),

  /// Amélioration de prestige (idée de Romain) : très chère en or ET en perles.
  nacre(Tr('Coffre de nacre', 'Nacre chest'), Tr('Chance de ramener une récolte ou une excursion doublée, et plus de perles pour toi', 'Chance to double a harvest or an expedition, and more pearls for you'));

  const BoatUpgrade(this._label, this._description);

  final Tr _label, _description;
  String get label => _label.text;
  String get description => _description.text;

  static const maxLevel = 20;

  /// Prix du niveau suivant, selon le prix du bateau, arrondi exactement comme l'affichage court.
  int costAt(BoatType b, int level) => _roundShown(this == BoatUpgrade.nacre
      ? ((b.price * 0.55 < 1000000 ? 1000000 : b.price * 0.55) * _pow(1.75, level)).round()
      : ((b.price * 0.2 * _base) * _pow(1.55, level) / 10).round() * 10);

  static int _roundShown(int n) {
    if (n < 1000) return n;
    final step = n >= 1000000000000
        ? 10000000000
        : n >= 1000000000
            ? 10000000
            : n >= 1000000
                ? 10000
                : 10;
    return (n / step).round() * step;
  }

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
        BoatUpgrade.filet => tr('+${40 * level} % de poissons/h', '+${40 * level}% fish/h'),
        BoatUpgrade.cale => _holdText(b, level),
        BoatUpgrade.sonar => tr('+${50 * level} % de rares', '+${50 * level}% rares'),
        BoatUpgrade.radio => tr('+${2 * level} % de tirage', '+${2 * level}% card odds'),
        BoatUpgrade.moteur => tr('-${3 * level} % de durée', '-${3 * level}% duration'),
        BoatUpgrade.treuil => tr('+${25 * level} % d\'or', '+${25 * level}% gold'),
        BoatUpgrade.vivier => tr('+${25 * level} % d\'écailles', '+${25 * level}% scales'),
        BoatUpgrade.nacre => tr('${nacreDouble(level)} % de butin ×2', '${nacreDouble(level)}% double loot'),
      };

  static String _holdText(BoatType b, int level) {
    final pc = ((b.loadAt(level) / b.load - 1) * 100).round();
    return tr('+$pc % de poissons par cale', '+$pc% fish per hold');
  }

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
    String n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1).dec;
    return switch (u) {
      BoatUpgrade.filet => tr('+${n(1.0 * total)} % de garder un poisson raté', '+${n(1.0 * total)}% to keep a missed fish'),
      BoatUpgrade.cale => tr('+${n(0.3 * total)} s d\'air', '+${n(0.3 * total)} s of air'),
      BoatUpgrade.sonar => tr('+${n(2.0 * total)} % de variantes', '+${n(2.0 * total)}% variants'),
      BoatUpgrade.radio => tr('+${n(0.5 * total)} % de tirage en fin de plongée', '+${n(0.5 * total)}% card odds after a dive'),
      BoatUpgrade.moteur => tr('+${n(1.0 * total)} % de vitesse de descente', '+${n(1.0 * total)}% descent speed'),
      BoatUpgrade.treuil => tr('+${n(2.0 * total)} % d\'or des prises', '+${n(2.0 * total)}% gold from catches'),
      BoatUpgrade.vivier => tr('+${n(2.0 * total)} % d\'écailles des prises', '+${n(2.0 * total)}% scales from catches'),
      BoatUpgrade.nacre => tr('+${n(nacrePearlPct * total)} % de perles gagnées', '+${n(nacrePearlPct * total)}% pearls earned'),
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
  courte(Tr('Courte', 'Short'), 1, Tr('Écailles, un peu d\'or et de perles', 'Scales, some gold and pearls')),
  longue(Tr('Longue', 'Long'), 4, Tr('Écailles, or, perles, et une chance de carte', 'Scales, gold, pearls, and a chance of a card')),
  grande(Tr('Grande expédition', 'Great expedition'), 8, Tr('Beaucoup d\'écailles et de perles, meilleure chance de carte', 'Lots of scales and pearls, best chance of a card'));

  const Excursion(this._label, this.hours, this._description);

  final Tr _label;
  String get label => _label.text;
  final double hours;
  final Tr _description;
  String get description => _description.text;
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
