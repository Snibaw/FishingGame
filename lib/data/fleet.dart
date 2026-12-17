import 'zones.dart';

/// La flotte du papy (mode idle) : des bateaux qui pêchent seuls, même appli fermée.
/// On équilibre ici.
enum BoatType {
  barque('La barque', 'Une petite barque à rames pour le lagon et le récif.', 2000, 2, Zone.recif, level: 15),
  chalutier('Le chalutier', 'Un vrai bateau de pêche, jusqu\'au grand bleu.', 15000, 4, Zone.grandBleu, level: 20),
  palangrier('Le palangrier', 'Ses longues lignes descendent jusqu\'au crépuscule.', 60000, 8, Zone.crepuscule, ascensions: 1),
  sousMarin('Le sous-marin', 'Il explore les abysses et ramène parfois des variantes.', 250000, 12, Zone.abysses, ascensions: 3);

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

/// Améliorations d'un bateau (payées en or, remises à zéro à l'ascension).
enum BoatUpgrade {
  filet('Filet', 'Plus de poissons par heure'),
  cale('Cale', 'Pêche plus longtemps avant d\'être pleine'),
  sonar('Sonar', 'Plus de chances de poissons rares');

  const BoatUpgrade(this.label, this.description);

  final String label, description;

  static const maxLevel = 10;

  /// Prix du niveau suivant, selon le prix du bateau.
  int costAt(BoatType b, int level) => ((b.price * 0.2 * _base) * _pow(1.55, level) / 10).round() * 10;

  double get _base => switch (this) {
        BoatUpgrade.filet => 1.0,
        BoatUpgrade.cale => 0.8,
        BoatUpgrade.sonar => 1.4,
      };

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
  courte('Courte', 1, 'Écailles et un peu de perles'),
  longue('Longue', 4, 'Écailles, perles, parfois un tirage de carte'),
  grande('Grande expédition', 8, 'Un tirage de carte garanti, perles et écailles');

  const Excursion(this.label, this.hours, this.description);

  final String label;
  final double hours;
  final String description;
}
