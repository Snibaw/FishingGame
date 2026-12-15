import 'dart:ui';

/// Raretés des poissons, de la plus courante à la plus rare.
enum Rarity {
  commun('Commun', Color(0xFFB0BEC5), 100, 0.7),
  peuCommun('Peu commun', Color(0xFF81C784), 38, 0.95),
  rare('Rare', Color(0xFF4FC3F7), 12, 1.25),
  epique('Épique', Color(0xFFBA68C8), 4, 1.6),
  legendaire('Légendaire', Color(0xFFFFD54F), 1, 2.1);

  const Rarity(this.label, this.color, this.weight, this.difficulty);

  final String label;
  final Color color;

  /// Poids de tirage quand l'espèce est disponible à cette profondeur.
  final double weight;

  /// Multiplicateur de difficulté du ferrage.
  final double difficulty;
}

/// Une espèce de poisson. Toutes les valeurs d'équilibrage sont ici.
class Species {
  const Species({
    required this.id,
    required this.name,
    required this.minDepth,
    required this.maxDepth,
    required this.rarity,
    required this.value,
    required this.xp,
    required this.sizeCm,
    required this.speed,
    required this.length,
    required this.bodyRatio,
    required this.color,
    required this.belly,
    this.glows = false,
    this.erratic = false,
  });

  final String id;
  final String name;

  /// Zone de profondeur en mètres.
  final double minDepth;
  final double maxDepth;
  final Rarity rarity;

  /// Prix de vente moyen en or, pour une taille moyenne.
  final int value;
  final int xp;

  /// Taille moyenne réelle, affichée au joueur.
  final double sizeCm;

  /// Vitesse de nage en pixels par seconde.
  final double speed;

  /// Longueur à l'écran en pixels, et hauteur du corps en proportion de la longueur.
  final double length;
  final double bodyRatio;
  final Color color;
  final Color belly;

  /// Bioluminescent : reste visible dans le noir.
  final bool glows;

  /// Change souvent de direction.
  final bool erratic;

  double get midDepth => (minDepth + maxDepth) / 2;
}

const List<Species> allSpecies = [
  Species(
    id: 'sardine', name: 'Sardine', minDepth: 0, maxDepth: 45,
    rarity: Rarity.commun, value: 4, xp: 2, sizeCm: 18, speed: 75,
    length: 52, bodyRatio: 0.3,
    color: Color(0xFF5C7FA3), belly: Color(0xFFDDE6EE),
  ),
  Species(
    id: 'maquereau', name: 'Maquereau', minDepth: 4, maxDepth: 60,
    rarity: Rarity.commun, value: 7, xp: 3, sizeCm: 34, speed: 95,
    length: 70, bodyRatio: 0.28,
    color: Color(0xFF2E7D6B), belly: Color(0xFFE3EDE6),
  ),
  Species(
    id: 'dorade', name: 'Dorade', minDepth: 15, maxDepth: 90,
    rarity: Rarity.commun, value: 10, xp: 4, sizeCm: 38, speed: 60,
    length: 74, bodyRatio: 0.5,
    color: Color(0xFF9EA9B3), belly: Color(0xFFF3E7C9),
  ),
  Species(
    id: 'poisson_clown', name: 'Poisson-clown', minDepth: 8, maxDepth: 55,
    rarity: Rarity.rare, value: 45, xp: 12, sizeCm: 10, speed: 85,
    length: 46, bodyRatio: 0.48, erratic: true,
    color: Color(0xFFFF7A1A), belly: Color(0xFFFFFFFF),
  ),
  Species(
    id: 'bar', name: 'Bar', minDepth: 20, maxDepth: 100,
    rarity: Rarity.peuCommun, value: 18, xp: 6, sizeCm: 55, speed: 80,
    length: 88, bodyRatio: 0.32,
    color: Color(0xFF6E7F8D), belly: Color(0xFFE8ECEF),
  ),
  Species(
    id: 'rouget', name: 'Rouget', minDepth: 35, maxDepth: 120,
    rarity: Rarity.peuCommun, value: 22, xp: 7, sizeCm: 30, speed: 70,
    length: 64, bodyRatio: 0.34,
    color: Color(0xFFD9534F), belly: Color(0xFFF8D9C8),
  ),
  Species(
    id: 'thon', name: 'Thon rouge', minDepth: 55, maxDepth: 170,
    rarity: Rarity.rare, value: 70, xp: 16, sizeCm: 200, speed: 160,
    length: 130, bodyRatio: 0.36, erratic: true,
    color: Color(0xFF263B5E), belly: Color(0xFFCFD8E3),
  ),
  Species(
    id: 'merou', name: 'Mérou', minDepth: 70, maxDepth: 190,
    rarity: Rarity.peuCommun, value: 38, xp: 10, sizeCm: 110, speed: 45,
    length: 118, bodyRatio: 0.44,
    color: Color(0xFF7A5A3A), belly: Color(0xFFD9C4A0),
  ),
  Species(
    id: 'poisson_lune', name: 'Poisson-lune', minDepth: 90, maxDepth: 210,
    rarity: Rarity.epique, value: 160, xp: 30, sizeCm: 250, speed: 35,
    length: 120, bodyRatio: 0.9,
    color: Color(0xFF8C9BAA), belly: Color(0xFFE4E9EE),
  ),
  Species(
    id: 'lanterne', name: 'Poisson-lanterne', minDepth: 140, maxDepth: 320,
    rarity: Rarity.peuCommun, value: 50, xp: 12, sizeCm: 12, speed: 70,
    length: 48, bodyRatio: 0.3, glows: true,
    color: Color(0xFF2B3A55), belly: Color(0xFF7FDBFF),
  ),
  Species(
    id: 'lotte', name: 'Lotte', minDepth: 120, maxDepth: 270,
    rarity: Rarity.rare, value: 95, xp: 20, sizeCm: 90, speed: 40,
    length: 104, bodyRatio: 0.42,
    color: Color(0xFF5B4A3F), belly: Color(0xFFB8A48F),
  ),
  Species(
    id: 'hache', name: 'Poisson-hache', minDepth: 200, maxDepth: 420,
    rarity: Rarity.rare, value: 130, xp: 24, sizeCm: 8, speed: 90,
    length: 44, bodyRatio: 0.7, glows: true, erratic: true,
    color: Color(0xFF9FB4C7), belly: Color(0xFFE0F7FF),
  ),
  Species(
    id: 'baudroie', name: 'Baudroie abyssale', minDepth: 230, maxDepth: 450,
    rarity: Rarity.epique, value: 280, xp: 40, sizeCm: 60, speed: 45,
    length: 96, bodyRatio: 0.62, glows: true,
    color: Color(0xFF2A2230), belly: Color(0xFF5A4660),
  ),
  Species(
    id: 'coelacanthe', name: 'Cœlacanthe', minDepth: 300, maxDepth: 600,
    rarity: Rarity.legendaire, value: 900, xp: 120, sizeCm: 190, speed: 55,
    length: 140, bodyRatio: 0.34, erratic: true,
    color: Color(0xFF2F4E7A), belly: Color(0xFFD8C27A),
  ),
];

Species speciesById(String id) => allSpecies.firstWhere((s) => s.id == id);
