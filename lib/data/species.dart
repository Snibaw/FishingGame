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
    this.boss = false,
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

  /// Boss de zone : n'apparaît qu'une fois, au fond de sa zone (voir zones.dart).
  final bool boss;

  /// Les boss n'ont pas de variantes (ni dans la mer, ni dans le bestiaire).
  bool get hasVariants => !boss;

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

  // --- Lot 5 : de nouvelles espèces pour chaque zone ---
  Species(
    id: 'girelle', name: 'Girelle paon', minDepth: 2, maxDepth: 40,
    rarity: Rarity.peuCommun, value: 14, xp: 5, sizeCm: 20, speed: 90,
    length: 50, bodyRatio: 0.3, erratic: true,
    color: Color(0xFF2FA37A), belly: Color(0xFFF2C14E),
  ),
  Species(
    id: 'hippocampe', name: 'Hippocampe', minDepth: 5, maxDepth: 40,
    rarity: Rarity.rare, value: 55, xp: 13, sizeCm: 15, speed: 25,
    length: 31, bodyRatio: 0.9, erratic: true,
    color: Color(0xFFE0A030), belly: Color(0xFFF6DDA0),
  ),
  Species(
    id: 'perroquet', name: 'Poisson-perroquet', minDepth: 40, maxDepth: 100,
    rarity: Rarity.commun, value: 16, xp: 5, sizeCm: 45, speed: 60,
    length: 78, bodyRatio: 0.42,
    color: Color(0xFF3BB8A8), belly: Color(0xFFF08BB0),
  ),
  Species(
    id: 'murene', name: 'Murène', minDepth: 45, maxDepth: 110,
    rarity: Rarity.rare, value: 80, xp: 17, sizeCm: 150, speed: 55,
    length: 140, bodyRatio: 0.12,
    color: Color(0xFF5E6B2E), belly: Color(0xFFC9C77A),
  ),
  Species(
    id: 'coryphene', name: 'Coryphène', minDepth: 100, maxDepth: 200,
    rarity: Rarity.commun, value: 30, xp: 8, sizeCm: 100, speed: 140,
    length: 100, bodyRatio: 0.3,
    color: Color(0xFF2E9E5B), belly: Color(0xFFF2D43A),
  ),
  Species(
    id: 'raie_manta', name: 'Raie manta', minDepth: 110, maxDepth: 210,
    rarity: Rarity.epique, value: 200, xp: 34, sizeCm: 500, speed: 50,
    length: 110, bodyRatio: 0.45,
    color: Color(0xFF26313D), belly: Color(0xFFE8ECEF),
  ),
  Species(
    id: 'calmar_luciole', name: 'Calmar luciole', minDepth: 200, maxDepth: 350,
    rarity: Rarity.commun, value: 40, xp: 10, sizeCm: 7, speed: 80,
    length: 40, bodyRatio: 0.3, glows: true, erratic: true,
    color: Color(0xFF2F4FA0), belly: Color(0xFF8FD8FF),
  ),
  Species(
    id: 'requin_lutin', name: 'Requin-lutin', minDepth: 220, maxDepth: 360,
    rarity: Rarity.epique, value: 320, xp: 45, sizeCm: 350, speed: 60,
    length: 140, bodyRatio: 0.22,
    color: Color(0xFFD9A0A8), belly: Color(0xFFF2D6D8),
  ),
  Species(
    id: 'dragon_abysses', name: 'Dragon des abysses', minDepth: 350, maxDepth: 600,
    rarity: Rarity.rare, value: 220, xp: 30, sizeCm: 40, speed: 70,
    length: 76, bodyRatio: 0.18, glows: true,
    color: Color(0xFF141418), belly: Color(0xFF3A3050),
  ),
  Species(
    id: 'grenadier', name: 'Grenadier abyssal', minDepth: 330, maxDepth: 600,
    rarity: Rarity.commun, value: 90, xp: 16, sizeCm: 80, speed: 50,
    length: 90, bodyRatio: 0.22,
    color: Color(0xFF6D6A70), belly: Color(0xFFB4B0B8),
  ),

  // --- La fosse (600 à 1000 m, avec la coque renforcée) ---
  Species(
    id: 'lanterne_geante', name: 'Poisson-lanterne géant', minDepth: 600, maxDepth: 1000,
    rarity: Rarity.commun, value: 180, xp: 30, sizeCm: 30, speed: 70,
    length: 60, bodyRatio: 0.3, glows: true,
    color: Color(0xFF1C2A44), belly: Color(0xFF7FE3FF),
  ),
  Species(
    id: 'gulper', name: 'Anguille pélican', minDepth: 620, maxDepth: 1000,
    rarity: Rarity.peuCommun, value: 260, xp: 38, sizeCm: 75, speed: 55,
    length: 100, bodyRatio: 0.14, glows: true,
    color: Color(0xFF0E0E14), belly: Color(0xFFFF6B8A),
  ),
  Species(
    id: 'dumbo', name: 'Pieuvre dumbo', minDepth: 650, maxDepth: 1000,
    rarity: Rarity.rare, value: 420, xp: 55, sizeCm: 20, speed: 40,
    length: 56, bodyRatio: 0.7, erratic: true,
    color: Color(0xFFE59A7A), belly: Color(0xFFFFD6C2),
  ),
  Species(
    id: 'chimere', name: 'Chimère', minDepth: 700, maxDepth: 1000,
    rarity: Rarity.epique, value: 800, xp: 80, sizeCm: 120, speed: 60,
    length: 120, bodyRatio: 0.22,
    color: Color(0xFF8A8FA8), belly: Color(0xFFDCE0F0),
  ),
  Species(
    id: 'vampire', name: 'Calmar vampire', minDepth: 750, maxDepth: 1000,
    rarity: Rarity.legendaire, value: 2000, xp: 150, sizeCm: 30, speed: 75,
    length: 70, bodyRatio: 0.35, glows: true, erratic: true,
    color: Color(0xFF5A0E1E), belly: Color(0xFF3FD0FF),
  ),

  // --- Boss : une échelle de dix, chacun attend à sa profondeur (minDepth) ---
  Species(
    id: 'boss_crabe', name: 'Crabe géant', minDepth: 50, maxDepth: 50,
    rarity: Rarity.legendaire, value: 300, xp: 100, sizeCm: 90, speed: 30,
    length: 150, bodyRatio: 0.6, boss: true,
    color: Color(0xFFD2452E), belly: Color(0xFFF6B39A),
  ),
  Species(
    id: 'boss_dorade', name: 'Dorade royale géante', minDepth: 100, maxDepth: 100,
    rarity: Rarity.legendaire, value: 700, xp: 200, sizeCm: 120, speed: 50,
    length: 190, bodyRatio: 0.5, boss: true,
    color: Color(0xFFC9A64A), belly: Color(0xFFF7E7B0),
  ),
  Species(
    id: 'boss_barracuda', name: 'Barracuda', minDepth: 150, maxDepth: 150,
    rarity: Rarity.legendaire, value: 2500, xp: 400, sizeCm: 190, speed: 120,
    length: 220, bodyRatio: 0.16, boss: true,
    color: Color(0xFF5A6C7A), belly: Color(0xFFD8DEE3),
  ),
  Species(
    id: 'boss_requin', name: 'Requin bouledogue', minDepth: 200, maxDepth: 200,
    rarity: Rarity.legendaire, value: 3500, xp: 500, sizeCm: 340, speed: 110,
    length: 230, bodyRatio: 0.28, boss: true,
    color: Color(0xFF6E7B86), belly: Color(0xFFE4E8EC),
  ),
  Species(
    id: 'boss_espadon', name: 'Espadon', minDepth: 250, maxDepth: 250,
    rarity: Rarity.legendaire, value: 5000, xp: 600, sizeCm: 400, speed: 130,
    length: 240, bodyRatio: 0.2, boss: true,
    color: Color(0xFF2B3E5C), belly: Color(0xFFC6CFDA),
  ),
  Species(
    id: 'boss_orque', name: 'Orque', minDepth: 300, maxDepth: 300,
    rarity: Rarity.legendaire, value: 7000, xp: 700, sizeCm: 700, speed: 100,
    length: 260, bodyRatio: 0.32, boss: true,
    color: Color(0xFF111418), belly: Color(0xFFF4F6F8),
  ),
  Species(
    id: 'boss_calmar', name: 'Calmar géant', minDepth: 350, maxDepth: 350,
    rarity: Rarity.legendaire, value: 10000, xp: 800, sizeCm: 1200, speed: 60,
    length: 250, bodyRatio: 0.3, boss: true, glows: true,
    color: Color(0xFFA8323A), belly: Color(0xFFE8A0A0),
  ),
  Species(
    id: 'boss_baleine', name: 'Baleine noire', minDepth: 450, maxDepth: 450,
    rarity: Rarity.legendaire, value: 15000, xp: 1000, sizeCm: 1500, speed: 50,
    length: 290, bodyRatio: 0.3, boss: true,
    color: Color(0xFF1E2833), belly: Color(0xFF8A99A8),
  ),
  Species(
    id: 'boss_leviathan', name: 'Léviathan', minDepth: 700, maxDepth: 700,
    rarity: Rarity.legendaire, value: 25000, xp: 1500, sizeCm: 2500, speed: 70,
    length: 280, bodyRatio: 0.16, boss: true, glows: true,
    color: Color(0xFF15202E), belly: Color(0xFF3FD0C0),
  ),
  Species(
    id: 'boss_kraken', name: 'Kraken', minDepth: 950, maxDepth: 950,
    rarity: Rarity.legendaire, value: 60000, xp: 2200, sizeCm: 3000, speed: 60,
    length: 300, bodyRatio: 0.45, boss: true, glows: true,
    color: Color(0xFF4A0F2A), belly: Color(0xFFFF6B6B),
  ),
];

Species speciesById(String id) => allSpecies.firstWhere((s) => s.id == id);

/// Caractère de chaque espèce dans le mini-jeu de ferrage (nom d'un style de `ReelStyle`).
/// simple : va-et-vient régulier ; nerveux : petits bonds rapides et fréquents ;
/// lent : lent mais bouge sans arrêt ; saccades : bonds annoncés par un tremblement ;
/// feinte : part d'un côté puis repart de l'autre. Les légendaires et les boss ont leur combat à part.
const Map<String, String> reelTraits = {
  'sardine': 'nerveux',
  'maquereau': 'nerveux',
  'dorade': 'simple',
  'poisson_clown': 'nerveux',
  'bar': 'feinte',
  'rouget': 'simple',
  'thon': 'saccades',
  'merou': 'lent',
  'poisson_lune': 'lent',
  'lanterne': 'nerveux',
  'lotte': 'saccades',
  'hache': 'nerveux',
  'baudroie': 'feinte',
  'girelle': 'nerveux',
  'hippocampe': 'lent',
  'perroquet': 'simple',
  'murene': 'feinte',
  'coryphene': 'nerveux',
  'raie_manta': 'lent',
  'calmar_luciole': 'saccades',
  'requin_lutin': 'feinte',
  'dragon_abysses': 'saccades',
  'grenadier': 'lent',
  'lanterne_geante': 'nerveux',
  'gulper': 'feinte',
  'dumbo': 'lent',
  'chimere': 'saccades',
  'vampire': 'feinte',
};

/// Les boss, du moins profond au plus profond.
final List<Species> bossLadder = allSpecies.where((s) => s.boss).toList()..sort((a, b) => a.minDepth.compareTo(b.minDepth));

/// Mode de combat d'un boss selon sa profondeur (règle de Romain) :
/// 100 m ou moins = mini-jeu classique (null) ; 150 à 350 m = points faibles (0) ;
/// 400 m et plus = points faibles + harpon (1), les deux derniers étant les plus durs (2).
int? bossTier(Species s) {
  if (!s.boss || s.minDepth <= 100) return null;
  if (s.minDepth < 400) return 0;
  return s.minDepth >= 700 ? 2 : 1;
}

/// Le dernier boss qu'on croise au-dessus d'une espèce (le crabe pour les eaux de surface).
Species bossAbove(Species s) => bossLadder.lastWhere((b) => b.minDepth <= s.minDepth, orElse: () => bossLadder.first);
