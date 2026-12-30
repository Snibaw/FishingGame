import 'dart:math';
import 'dart:ui';

import '../lang.dart';

/// Raretés des poissons, de la plus courante à la plus rare.
enum Rarity {
  commun(Tr('Commun', 'Common'), Color(0xFFB0BEC5), 100, 0.7),
  peuCommun(Tr('Peu commun', 'Uncommon'), Color(0xFF81C784), 38, 0.95),
  rare(Tr.same('Rare'), Color(0xFF4FC3F7), 12, 1.25),
  epique(Tr('Épique', 'Epic'), Color(0xFFBA68C8), 4, 1.6),
  legendaire(Tr('Légendaire', 'Legendary'), Color(0xFFFFD54F), 1, 2.1);

  const Rarity(this._label, this.color, this.weight, this.difficulty);

  final Tr _label;
  String get label => _label.text;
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
    required this._name,
    required this._minDepth,
    required this._maxDepth,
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
    this.world = 0,
    this.spriteId,
  });

  /// Monde de l'espèce : 0 la mer, 1 la mer préhistorique.
  final int world;

  final String id;
  /// Identifiant du sprite à réutiliser (si null, utilise [id]).
  final String? spriteId;
  final Tr _name;
  String get name => _name.text;

  /// Zone de profondeur en mètres.
  final double _minDepth;
  final double _maxDepth;
  double get minDepth => _near ? firstCrabDepth : _minDepth;
  double get maxDepth => _near ? firstCrabDepth : _maxDepth;

  /// La profondeur de la table, pour les gains : ils ne baissent pas quand le boss attend moins profond.
  double get homeDepth => _minDepth;

  /// Une fois son ombre vue (le grondement) et tant qu'il n'est pas battu, le premier boss de la mer attend plus près.
  static bool Function() crabNear = () => false;
  static const firstCrabId = 'boss_crabe';
  static const firstCrabDepth = 50.0;
  bool get _near => id == firstCrabId && crabNear();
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
    id: 'sardine', name: Tr.same('Sardine'), minDepth: 0, maxDepth: 70,
    rarity: Rarity.commun, value: 4, xp: 2, sizeCm: 18, speed: 75,
    length: 52, bodyRatio: 0.3,
    color: Color(0xFF5C7FA3), belly: Color(0xFFDDE6EE),
  ),
  Species(
    id: 'maquereau', name: Tr('Maquereau', 'Mackerel'), minDepth: 6, maxDepth: 105,
    rarity: Rarity.commun, value: 7, xp: 3, sizeCm: 34, speed: 95,
    length: 70, bodyRatio: 0.28,
    color: Color(0xFF2E7D6B), belly: Color(0xFFE3EDE6),
  ),
  Species(
    id: 'dorade', name: Tr('Dorade', 'Sea Bream'), minDepth: 25, maxDepth: 175,
    rarity: Rarity.commun, value: 10, xp: 4, sizeCm: 38, speed: 60,
    length: 74, bodyRatio: 0.5,
    color: Color(0xFF9EA9B3), belly: Color(0xFFF3E7C9),
  ),
  Species(
    id: 'poisson_clown', name: Tr('Poisson-clown', 'Clownfish'), minDepth: 13, maxDepth: 90,
    rarity: Rarity.rare, value: 45, xp: 12, sizeCm: 10, speed: 85,
    length: 46, bodyRatio: 0.48, erratic: true,
    color: Color(0xFFFF7A1A), belly: Color(0xFFFFFFFF),
  ),
  Species(
    id: 'bar', name: Tr('Bar', 'Sea Bass'), minDepth: 30, maxDepth: 200,
    rarity: Rarity.peuCommun, value: 18, xp: 6, sizeCm: 55, speed: 80,
    length: 88, bodyRatio: 0.32,
    color: Color(0xFF6E7F8D), belly: Color(0xFFE8ECEF),
  ),
  Species(
    id: 'rouget', name: Tr('Rouget', 'Red Mullet'), minDepth: 55, maxDepth: 240,
    rarity: Rarity.peuCommun, value: 22, xp: 7, sizeCm: 30, speed: 70,
    length: 64, bodyRatio: 0.34,
    color: Color(0xFFD9534F), belly: Color(0xFFF8D9C8),
  ),
  Species(
    id: 'thon', name: Tr('Thon rouge', 'Bluefin Tuna'), minDepth: 90, maxDepth: 340,
    rarity: Rarity.rare, value: 70, xp: 16, sizeCm: 200, speed: 160,
    length: 130, bodyRatio: 0.36, erratic: true,
    color: Color(0xFF263B5E), belly: Color(0xFFCFD8E3),
  ),
  Species(
    id: 'merou', name: Tr('Mérou', 'Grouper'), minDepth: 130, maxDepth: 380,
    rarity: Rarity.peuCommun, value: 38, xp: 10, sizeCm: 110, speed: 45,
    length: 118, bodyRatio: 0.44,
    color: Color(0xFF7A5A3A), belly: Color(0xFFD9C4A0),
  ),
  Species(
    id: 'poisson_lune', name: Tr('Poisson-lune', 'Sunfish'), minDepth: 175, maxDepth: 420,
    rarity: Rarity.epique, value: 160, xp: 30, sizeCm: 250, speed: 35,
    length: 120, bodyRatio: 0.9,
    color: Color(0xFF8C9BAA), belly: Color(0xFFE4E9EE),
  ),
  Species(
    id: 'lanterne', name: Tr('Poisson-lanterne', 'Lanternfish'), minDepth: 280, maxDepth: 640,
    rarity: Rarity.peuCommun, value: 50, xp: 12, sizeCm: 12, speed: 70,
    length: 48, bodyRatio: 0.3, glows: true,
    color: Color(0xFF2B3A55), belly: Color(0xFF7FDBFF),
  ),
  Species(
    id: 'lotte', name: Tr('Lotte', 'Monkfish'), minDepth: 240, maxDepth: 540,
    rarity: Rarity.rare, value: 95, xp: 20, sizeCm: 90, speed: 40,
    length: 104, bodyRatio: 0.42,
    color: Color(0xFF5B4A3F), belly: Color(0xFFB8A48F),
  ),
  Species(
    id: 'hache', name: Tr('Poisson-hache', 'Hatchetfish'), minDepth: 400, maxDepth: 840,
    rarity: Rarity.rare, value: 130, xp: 24, sizeCm: 8, speed: 90,
    length: 44, bodyRatio: 0.7, glows: true, erratic: true,
    color: Color(0xFF9FB4C7), belly: Color(0xFFE0F7FF),
  ),
  Species(
    id: 'baudroie', name: Tr('Baudroie abyssale', 'Abyssal Anglerfish'), minDepth: 460, maxDepth: 900,
    rarity: Rarity.epique, value: 280, xp: 40, sizeCm: 60, speed: 45,
    length: 96, bodyRatio: 0.62, glows: true,
    color: Color(0xFF2A2230), belly: Color(0xFF5A4660),
  ),
  Species(
    id: 'coelacanthe', name: Tr('Cœlacanthe', 'Coelacanth'), minDepth: 600, maxDepth: 1200,
    rarity: Rarity.legendaire, value: 900, xp: 120, sizeCm: 190, speed: 55,
    length: 140, bodyRatio: 0.34, erratic: true,
    color: Color(0xFF2F4E7A), belly: Color(0xFFD8C27A),
  ),

  // --- Lot 5 : de nouvelles espèces pour chaque zone ---
  Species(
    id: 'girelle', name: Tr('Girelle paon', 'Rainbow Wrasse'), minDepth: 3, maxDepth: 65,
    rarity: Rarity.peuCommun, value: 14, xp: 5, sizeCm: 20, speed: 90,
    length: 50, bodyRatio: 0.3, erratic: true,
    color: Color(0xFF2FA37A), belly: Color(0xFFF2C14E),
  ),
  Species(
    id: 'hippocampe', name: Tr('Hippocampe', 'Seahorse'), minDepth: 8, maxDepth: 65,
    rarity: Rarity.rare, value: 55, xp: 13, sizeCm: 15, speed: 25,
    length: 31, bodyRatio: 0.9, erratic: true,
    color: Color(0xFFE0A030), belly: Color(0xFFF6DDA0),
  ),
  Species(
    id: 'perroquet', name: Tr('Poisson-perroquet', 'Parrotfish'), minDepth: 65, maxDepth: 200,
    rarity: Rarity.commun, value: 16, xp: 5, sizeCm: 45, speed: 60,
    length: 78, bodyRatio: 0.42,
    color: Color(0xFF3BB8A8), belly: Color(0xFFF08BB0),
  ),
  Species(
    id: 'murene', name: Tr('Murène', 'Moray Eel'), minDepth: 70, maxDepth: 220,
    rarity: Rarity.rare, value: 80, xp: 17, sizeCm: 150, speed: 55,
    length: 140, bodyRatio: 0.12,
    color: Color(0xFF5E6B2E), belly: Color(0xFFC9C77A),
  ),
  Species(
    id: 'coryphene', name: Tr('Coryphène', 'Mahi-Mahi'), minDepth: 200, maxDepth: 400,
    rarity: Rarity.commun, value: 30, xp: 8, sizeCm: 100, speed: 140,
    length: 100, bodyRatio: 0.3,
    color: Color(0xFF2E9E5B), belly: Color(0xFFF2D43A),
  ),
  Species(
    id: 'raie_manta', name: Tr('Raie manta', 'Manta Ray'), minDepth: 220, maxDepth: 420,
    rarity: Rarity.epique, value: 200, xp: 34, sizeCm: 500, speed: 50,
    length: 110, bodyRatio: 0.45,
    color: Color(0xFF26313D), belly: Color(0xFFE8ECEF),
  ),
  Species(
    id: 'calmar_luciole', name: Tr('Calmar luciole', 'Firefly Squid'), minDepth: 400, maxDepth: 700,
    rarity: Rarity.commun, value: 40, xp: 10, sizeCm: 7, speed: 80,
    length: 40, bodyRatio: 0.3, glows: true, erratic: true,
    color: Color(0xFF2F4FA0), belly: Color(0xFF8FD8FF),
  ),
  Species(
    id: 'requin_lutin', name: Tr('Requin-lutin', 'Goblin Shark'), minDepth: 440, maxDepth: 720,
    rarity: Rarity.epique, value: 320, xp: 45, sizeCm: 350, speed: 60,
    length: 140, bodyRatio: 0.22,
    color: Color(0xFFD9A0A8), belly: Color(0xFFF2D6D8),
  ),
  Species(
    id: 'dragon_abysses', name: Tr('Dragon des abysses', 'Abyssal Dragonfish'), minDepth: 700, maxDepth: 1200,
    rarity: Rarity.rare, value: 220, xp: 30, sizeCm: 40, speed: 70,
    length: 76, bodyRatio: 0.18, glows: true,
    color: Color(0xFF141418), belly: Color(0xFF3A3050),
  ),
  Species(
    id: 'grenadier', name: Tr('Grenadier abyssal', 'Abyssal Grenadier'), minDepth: 660, maxDepth: 1200,
    rarity: Rarity.commun, value: 90, xp: 16, sizeCm: 80, speed: 50,
    length: 90, bodyRatio: 0.22,
    color: Color(0xFF6D6A70), belly: Color(0xFFB4B0B8),
  ),

  // --- La fosse (1200 à 2000 m, avec la coque renforcée) ---
  Species(
    id: 'lanterne_geante', name: Tr('Poisson-lanterne géant', 'Giant Lanternfish'), minDepth: 1200, maxDepth: 2000,
    rarity: Rarity.commun, value: 180, xp: 30, sizeCm: 30, speed: 70,
    length: 60, bodyRatio: 0.3, glows: true,
    color: Color(0xFF1C2A44), belly: Color(0xFF7FE3FF),
  ),
  Species(
    id: 'gulper', name: Tr('Anguille pélican', 'Pelican Eel'), minDepth: 1240, maxDepth: 2000,
    rarity: Rarity.peuCommun, value: 260, xp: 38, sizeCm: 75, speed: 55,
    length: 100, bodyRatio: 0.14, glows: true,
    color: Color(0xFF0E0E14), belly: Color(0xFFFF6B8A),
  ),
  Species(
    id: 'dumbo', name: Tr('Pieuvre dumbo', 'Dumbo Octopus'), minDepth: 1300, maxDepth: 2000,
    rarity: Rarity.rare, value: 420, xp: 55, sizeCm: 20, speed: 40,
    length: 56, bodyRatio: 0.7, erratic: true,
    color: Color(0xFFE59A7A), belly: Color(0xFFFFD6C2),
  ),
  Species(
    id: 'chimere', name: Tr('Chimère', 'Chimaera'), minDepth: 1400, maxDepth: 2000,
    rarity: Rarity.epique, value: 800, xp: 80, sizeCm: 120, speed: 60,
    length: 120, bodyRatio: 0.22,
    color: Color(0xFF8A8FA8), belly: Color(0xFFDCE0F0),
  ),
  Species(
    id: 'vampire', name: Tr('Calmar vampire', 'Vampire Squid'), minDepth: 1500, maxDepth: 2000,
    rarity: Rarity.legendaire, value: 2000, xp: 150, sizeCm: 30, speed: 75,
    length: 70, bodyRatio: 0.35, glows: true, erratic: true,
    color: Color(0xFF5A0E1E), belly: Color(0xFF3FD0FF),
  ),

  // --- Boss : une échelle de dix, chacun attend à sa profondeur (minDepth) ---
  Species(
    id: 'boss_crabe', name: Tr('Crabe géant', 'Giant Crab'), minDepth: 80, maxDepth: 80,
    rarity: Rarity.legendaire, value: 300, xp: 100, sizeCm: 90, speed: 30,
    length: 150, bodyRatio: 0.6, boss: true,
    color: Color(0xFFD2452E), belly: Color(0xFFF6B39A),
  ),
  Species(
    id: 'boss_dorade', name: Tr('Dorade royale géante', 'Giant Gilthead Bream'), minDepth: 200, maxDepth: 200,
    rarity: Rarity.legendaire, value: 700, xp: 200, sizeCm: 120, speed: 50,
    length: 190, bodyRatio: 0.5, boss: true,
    color: Color(0xFFC9A64A), belly: Color(0xFFF7E7B0),
  ),
  Species(
    id: 'boss_barracuda', name: Tr.same('Barracuda'), minDepth: 330, maxDepth: 330,
    rarity: Rarity.legendaire, value: 2500, xp: 400, sizeCm: 190, speed: 120,
    length: 220, bodyRatio: 0.16, boss: true,
    color: Color(0xFF5A6C7A), belly: Color(0xFFD8DEE3),
  ),
  Species(
    id: 'boss_requin', name: Tr('Requin bouledogue', 'Bull Shark'), minDepth: 470, maxDepth: 470,
    rarity: Rarity.legendaire, value: 3500, xp: 500, sizeCm: 340, speed: 110,
    length: 230, bodyRatio: 0.28, boss: true,
    color: Color(0xFF6E7B86), belly: Color(0xFFE4E8EC),
  ),
  Species(
    id: 'boss_espadon', name: Tr('Espadon', 'Swordfish'), minDepth: 620, maxDepth: 620,
    rarity: Rarity.legendaire, value: 5000, xp: 600, sizeCm: 400, speed: 130,
    length: 240, bodyRatio: 0.2, boss: true,
    color: Color(0xFF2B3E5C), belly: Color(0xFFC6CFDA),
  ),
  Species(
    id: 'boss_orque', name: Tr('Orque', 'Orca'), minDepth: 780, maxDepth: 780,
    rarity: Rarity.legendaire, value: 7000, xp: 700, sizeCm: 700, speed: 100,
    length: 260, bodyRatio: 0.32, boss: true,
    color: Color(0xFF111418), belly: Color(0xFFF4F6F8),
  ),
  Species(
    id: 'boss_calmar', name: Tr('Calmar géant', 'Giant Squid'), minDepth: 960, maxDepth: 960,
    rarity: Rarity.legendaire, value: 10000, xp: 800, sizeCm: 1200, speed: 60,
    length: 250, bodyRatio: 0.3, boss: true, glows: true,
    color: Color(0xFFA8323A), belly: Color(0xFFE8A0A0),
  ),
  Species(
    id: 'boss_baleine', name: Tr('Baleine noire', 'Right Whale'), minDepth: 1170, maxDepth: 1170,
    rarity: Rarity.legendaire, value: 15000, xp: 1000, sizeCm: 1500, speed: 50,
    length: 290, bodyRatio: 0.3, boss: true,
    color: Color(0xFF1E2833), belly: Color(0xFF8A99A8),
  ),
  Species(
    id: 'boss_leviathan', name: Tr('Léviathan', 'Leviathan'), minDepth: 1450, maxDepth: 1450,
    rarity: Rarity.legendaire, value: 25000, xp: 1500, sizeCm: 2500, speed: 70,
    length: 280, bodyRatio: 0.16, boss: true, glows: true,
    color: Color(0xFF15202E), belly: Color(0xFF3FD0C0),
  ),
  Species(
    id: 'boss_kraken', name: Tr.same('Kraken'), minDepth: 1750, maxDepth: 1750,
    rarity: Rarity.legendaire, value: 60000, xp: 2200, sizeCm: 3000, speed: 60,
    length: 300, bodyRatio: 0.45, boss: true, glows: true,
    color: Color(0xFF4A0F2A), belly: Color(0xFFFF6B6B),
  ),

  // --- Monde 2 : la mer préhistorique (dessins de Romain) ---
  Species(
    id: 'trilobite', name: Tr.same('Trilobite'), minDepth: 0, maxDepth: 70, world: 1,
    rarity: Rarity.commun, value: 20, xp: 8, sizeCm: 10, speed: 45,
    length: 50, bodyRatio: 0.45,
    color: Color(0xFF9A5B3A), belly: Color(0xFFD9A57B),
  ),
  Species(
    id: 'pikaia', name: Tr.same('Pikaia'), minDepth: 0, maxDepth: 70, world: 1,
    rarity: Rarity.commun, value: 25, xp: 9, sizeCm: 5, speed: 80,
    length: 48, bodyRatio: 0.2,
    color: Color(0xFF6E8FB5), belly: Color(0xFFE3ECF5),
  ),
  Species(
    id: 'sacabambaspis', name: Tr.same('Sacabambaspis'), minDepth: 8, maxDepth: 105, world: 1,
    rarity: Rarity.peuCommun, value: 60, xp: 18, sizeCm: 25, speed: 55,
    length: 62, bodyRatio: 0.45,
    color: Color(0xFF7A6A58), belly: Color(0xFFE6DCCB),
  ),
  Species(
    id: 'opabinia', name: Tr.same('Opabinia'), minDepth: 16, maxDepth: 105, world: 1,
    rarity: Rarity.rare, value: 180, xp: 40, sizeCm: 7, speed: 50,
    length: 56, bodyRatio: 0.35,
    color: Color(0xFFE39A86), belly: Color(0xFFF6D3C6),
  ),
  Species(
    id: 'ammonite', name: Tr.same('Ammonite'), minDepth: 65, maxDepth: 220, world: 1,
    rarity: Rarity.peuCommun, value: 120, xp: 30, sizeCm: 30, speed: 35,
    length: 66, bodyRatio: 0.8,
    color: Color(0xFFC98B4F), belly: Color(0xFFF1D2A2),
  ),
  Species(
    id: 'dipterus', name: Tr.same('Dipterus'), minDepth: 65, maxDepth: 220, world: 1,
    rarity: Rarity.commun, value: 80, xp: 20, sizeCm: 35, speed: 70,
    length: 72, bodyRatio: 0.3,
    color: Color(0xFF7C8FA0), belly: Color(0xFFDDE5EA),
  ),
  Species(
    id: 'bothriolepis', name: Tr.same('Bothriolepis'), minDepth: 70, maxDepth: 240, world: 1,
    rarity: Rarity.peuCommun, value: 140, xp: 32, sizeCm: 40, speed: 50,
    length: 70, bodyRatio: 0.35,
    color: Color(0xFF9B8463), belly: Color(0xFFE2D3B4),
  ),
  Species(
    id: 'eurypteride', name: Tr('Euryptéride', 'Eurypterid'), minDepth: 80, maxDepth: 240, world: 1,
    rarity: Rarity.rare, value: 350, xp: 60, sizeCm: 60, speed: 45,
    length: 80, bodyRatio: 0.5,
    color: Color(0xFF4B5576), belly: Color(0xFFA9B2CF),
  ),
  Species(
    id: 'cladoselache', name: Tr.same('Cladoselache'), minDepth: 200, maxDepth: 400, world: 1,
    rarity: Rarity.commun, value: 250, xp: 45, sizeCm: 180, speed: 120,
    length: 90, bodyRatio: 0.3,
    color: Color(0xFF4F6C99), belly: Color(0xFFDCE6F2),
  ),
  Species(
    id: 'stethacanthus', name: Tr.same('Stethacanthus'), minDepth: 200, maxDepth: 420, world: 1,
    rarity: Rarity.peuCommun, value: 400, xp: 60, sizeCm: 200, speed: 110,
    length: 95, bodyRatio: 0.4,
    color: Color(0xFF7B7F88), belly: Color(0xFFE6E8EC),
  ),
  Species(
    id: 'xiphactinus', name: Tr.same('Xiphactinus'), minDepth: 220, maxDepth: 440, world: 1,
    rarity: Rarity.rare, value: 800, xp: 100, sizeCm: 500, speed: 140,
    length: 110, bodyRatio: 0.35,
    color: Color(0xFF5E86A8), belly: Color(0xFFE6EEF5),
  ),
  Species(
    id: 'leedsichthys', name: Tr.same('Leedsichthys'), minDepth: 240, maxDepth: 440, world: 1,
    rarity: Rarity.epique, value: 2000, xp: 200, sizeCm: 1600, speed: 22,
    length: 300, bodyRatio: 0.35,
    color: Color(0xFF6E9CC4), belly: Color(0xFFE1ECF5),
  ),
  Species(
    id: 'ichtyosaure', name: Tr('Ichtyosaure', 'Ichthyosaur'), minDepth: 400, maxDepth: 720, world: 1,
    rarity: Rarity.commun, value: 600, xp: 80, sizeCm: 300, speed: 130,
    length: 110, bodyRatio: 0.3,
    color: Color(0xFF4A6A9A), belly: Color(0xFFDCE3EE),
  ),
  Species(
    id: 'plesiosaure', name: Tr('Plésiosaure', 'Plesiosaur'), minDepth: 420, maxDepth: 720, world: 1,
    rarity: Rarity.peuCommun, value: 900, xp: 110, sizeCm: 400, speed: 70,
    length: 120, bodyRatio: 0.5,
    color: Color(0xFF4F78A0), belly: Color(0xFFE8E1C6),
  ),
  Species(
    id: 'onchopristis', name: Tr.same('Onchopristis'), minDepth: 440, maxDepth: 740, world: 1,
    rarity: Rarity.rare, value: 1600, xp: 170, sizeCm: 800, speed: 90,
    length: 115, bodyRatio: 0.35,
    color: Color(0xFF8E8C7E), belly: Color(0xFFE0DDD0),
  ),
  Species(
    id: 'belemnite', name: Tr('Bélemnite', 'Belemnite'), minDepth: 400, maxDepth: 720, world: 1,
    rarity: Rarity.commun, value: 500, xp: 70, sizeCm: 30, speed: 90,
    length: 70, bodyRatio: 0.3,
    color: Color(0xFFD7957E), belly: Color(0xFFF5D5C8),
  ),
  Species(
    id: 'edestus', name: Tr.same('Edestus'), minDepth: 700, maxDepth: 1240, world: 1,
    rarity: Rarity.commun, value: 1500, xp: 160, sizeCm: 700, speed: 120,
    length: 120, bodyRatio: 0.3,
    color: Color(0xFF4D6A93), belly: Color(0xFFDDE5EF),
  ),
  Species(
    id: 'basilosaurus', name: Tr.same('Basilosaurus'), minDepth: 720, maxDepth: 1240, world: 1,
    rarity: Rarity.peuCommun, value: 2200, xp: 210, sizeCm: 1800, speed: 70,
    length: 170, bodyRatio: 0.25,
    color: Color(0xFF3E5578), belly: Color(0xFFC9D2DF),
  ),
  Species(
    id: 'tanystropheus', name: Tr.same('Tanystropheus'), minDepth: 740, maxDepth: 1240, world: 1,
    rarity: Rarity.rare, value: 3500, xp: 300, sizeCm: 600, speed: 55,
    length: 140, bodyRatio: 0.6,
    color: Color(0xFF3F6B8F), belly: Color(0xFFD5E0E6),
  ),
  Species(
    id: 'elasmosaure', name: Tr('Élasmosaure', 'Elasmosaurus'), minDepth: 760, maxDepth: 1240, world: 1,
    rarity: Rarity.epique, value: 6000, xp: 450, sizeCm: 1400, speed: 60,
    length: 150, bodyRatio: 0.7,
    color: Color(0xFF365F94), belly: Color(0xFFC7D4E6),
  ),
  Species(
    id: 'livyatan', name: Tr.same('Livyatan'), minDepth: 1200, maxDepth: 2000, world: 1,
    rarity: Rarity.commun, value: 4000, xp: 350, sizeCm: 1700, speed: 70,
    length: 180, bodyRatio: 0.4,
    color: Color(0xFF3D4D6E), belly: Color(0xFFE6E9EF),
  ),
  Species(
    id: 'shonisaurus', name: Tr.same('Shonisaurus'), minDepth: 1240, maxDepth: 2000, world: 1,
    rarity: Rarity.peuCommun, value: 5500, xp: 420, sizeCm: 2100, speed: 80,
    length: 170, bodyRatio: 0.35,
    color: Color(0xFF4A6585), belly: Color(0xFFD6DEE6),
  ),
  Species(
    id: 'ammonite_geante', name: Tr('Ammonite géante', 'Giant Ammonite'), minDepth: 1300, maxDepth: 2000, world: 1,
    rarity: Rarity.rare, value: 9000, xp: 600, sizeCm: 200, speed: 30,
    length: 100, bodyRatio: 0.8, glows: true,
    color: Color(0xFFC98B4F), belly: Color(0xFFF1D2A2),
  ),
  Species(
    id: 'requin_fantome', name: Tr('Requin-fantôme primitif', 'Primitive Ghost Shark'), minDepth: 1400, maxDepth: 2000, world: 1,
    rarity: Rarity.legendaire, value: 20000, xp: 900, sizeCm: 300, speed: 110,
    length: 110, bodyRatio: 0.5, glows: true,
    color: Color(0xFFA9B8D0), belly: Color(0xFFEEF3FA),
  ),
  // Boss du monde 2 : bas (ferrage inversé), moyens (course-poursuite), profonds (zones rouges).
  Species(
    id: 'boss_anomalocaris', name: Tr.same('Anomalocaris'), minDepth: 80, maxDepth: 80, world: 1,
    rarity: Rarity.legendaire, value: 2000, xp: 500, sizeCm: 100, speed: 90,
    length: 170, bodyRatio: 0.45, boss: true,
    color: Color(0xFFC86A5A), belly: Color(0xFFF2C6B2),
  ),
  Species(
    id: 'boss_scorpion', name: Tr('Scorpion de mer géant', 'Giant Sea Scorpion'), minDepth: 200, maxDepth: 200, world: 1,
    rarity: Rarity.legendaire, value: 4500, xp: 900, sizeCm: 250, speed: 70,
    length: 200, bodyRatio: 0.4, boss: true,
    color: Color(0xFF6B5641), belly: Color(0xFFC9A57A),
  ),
  Species(
    id: 'boss_dunkleosteus', name: Tr.same('Dunkleosteus'), minDepth: 330, maxDepth: 330, world: 1,
    rarity: Rarity.legendaire, value: 12000, xp: 1500, sizeCm: 900, speed: 80,
    length: 220, bodyRatio: 0.4, boss: true,
    color: Color(0xFF5D6B80), belly: Color(0xFFD9DEE5),
  ),
  Species(
    id: 'boss_orthocone', name: Tr('Orthocône géant', 'Giant Orthocone'), minDepth: 470, maxDepth: 470, world: 1,
    rarity: Rarity.legendaire, value: 18000, xp: 2000, sizeCm: 1100, speed: 50,
    length: 260, bodyRatio: 0.2, boss: true,
    color: Color(0xFFB9A27F), belly: Color(0xFFE07A62),
  ),
  Species(
    id: 'boss_archelon', name: Tr.same('Archelon'), minDepth: 620, maxDepth: 620, world: 1,
    rarity: Rarity.legendaire, value: 25000, xp: 2500, sizeCm: 460, speed: 60,
    length: 240, bodyRatio: 0.4, boss: true,
    color: Color(0xFF4F6E95), belly: Color(0xFFE3D3AE),
  ),
  Species(
    id: 'boss_liopleurodon', name: Tr.same('Liopleurodon'), minDepth: 780, maxDepth: 780, world: 1,
    rarity: Rarity.legendaire, value: 35000, xp: 3000, sizeCm: 1000, speed: 90,
    length: 260, bodyRatio: 0.25, boss: true,
    color: Color(0xFF3E5A80), belly: Color(0xFFD8DEE8),
  ),
  Species(
    id: 'boss_kronosaure', name: Tr('Kronosaure', 'Kronosaurus'), minDepth: 960, maxDepth: 960, world: 1,
    rarity: Rarity.legendaire, value: 50000, xp: 3500, sizeCm: 1100, speed: 90,
    length: 270, bodyRatio: 0.2, boss: true,
    color: Color(0xFF34507A), belly: Color(0xFFD2DAE6),
  ),
  Species(
    id: 'boss_helicoprion', name: Tr('Hélicoprion', 'Helicoprion'), minDepth: 1170, maxDepth: 1170, world: 1,
    rarity: Rarity.legendaire, value: 75000, xp: 4500, sizeCm: 800, speed: 100,
    length: 260, bodyRatio: 0.3, boss: true,
    color: Color(0xFF4E6585), belly: Color(0xFFDDE3EA),
  ),
  Species(
    id: 'boss_mosasaure', name: Tr('Mosasaure', 'Mosasaurus'), minDepth: 1450, maxDepth: 1450, world: 1,
    rarity: Rarity.legendaire, value: 250000, xp: 6500, sizeCm: 1700, speed: 90,
    length: 280, bodyRatio: 0.2, boss: true,
    color: Color(0xFF2F4A72), belly: Color(0xFFD5DCE6),
  ),
  Species(
    id: 'boss_megalodon', name: Tr('Mégalodon', 'Megalodon'), minDepth: 1750, maxDepth: 1750, world: 1,
    rarity: Rarity.legendaire, value: 600000, xp: 10000, sizeCm: 1800, speed: 100,
    length: 300, bodyRatio: 0.3, boss: true,
    color: Color(0xFF51657F), belly: Color(0xFFEEF1F5),
  ),

  // --- Monde 3 : les mers volcaniques ---
  Species(id: 'gobie_soufre', name: Tr('Gobie soufré', 'Sulfur Goby'), minDepth: 0, maxDepth: 70, world: 2, rarity: Rarity.commun, value: 65, xp: 24, sizeCm: 14, speed: 75, length: 50, bodyRatio: 0.4, glows: true, color: Color(0xFFF2C94C), belly: Color(0xFFFFF2B2)),
  Species(id: 'crevette_braise', name: Tr('Crevette braise', 'Ember Shrimp'), minDepth: 0, maxDepth: 80, world: 2, rarity: Rarity.commun, value: 80, xp: 28, sizeCm: 12, speed: 95, length: 48, bodyRatio: 0.38, glows: true, color: Color(0xFFFF7A29), belly: Color(0xFFFFD1A3)),
  Species(id: 'blennie_cendre', name: Tr('Blennie de cendre', 'Ash Blenny'), minDepth: 8, maxDepth: 105, world: 2, rarity: Rarity.peuCommun, value: 180, xp: 52, sizeCm: 22, speed: 60, length: 58, bodyRatio: 0.42, color: Color(0xFF4F4B4A), belly: Color(0xFFE09A48)),
  Species(id: 'hippocampe_pyro', name: Tr('Hippocampe pyro', 'Pyro Seahorse'), minDepth: 16, maxDepth: 105, world: 2, rarity: Rarity.rare, value: 520, xp: 110, sizeCm: 18, speed: 30, length: 40, bodyRatio: 0.85, glows: true, erratic: true, color: Color(0xFFE04826), belly: Color(0xFFFFC95C)),
  Species(id: 'perche_basalte', name: Tr('Perche de basalte', 'Basalt Perch'), minDepth: 65, maxDepth: 220, world: 2, rarity: Rarity.commun, value: 240, xp: 60, sizeCm: 42, speed: 65, length: 74, bodyRatio: 0.46, color: Color(0xFF4D5259), belly: Color(0xFF9AA0A6)),
  Species(id: 'crabe_fumeur', name: Tr('Crabe fumeur', 'Smoker Crab'), minDepth: 65, maxDepth: 230, world: 2, rarity: Rarity.peuCommun, value: 360, xp: 85, sizeCm: 35, speed: 42, length: 66, bodyRatio: 0.62, color: Color(0xFF9A4C38), belly: Color(0xFFD99A7E)),
  Species(id: 'poisson_scorie', name: Tr('Poisson-scorie', 'Slagfish'), minDepth: 70, maxDepth: 240, world: 2, rarity: Rarity.peuCommun, value: 420, xp: 95, sizeCm: 38, speed: 50, length: 68, bodyRatio: 0.5, color: Color(0xFF7B6F67), belly: Color(0xFFCF9E56)),
  Species(id: 'rascasse_braise', name: Tr('Rascasse de braise', 'Ember Scorpionfish'), minDepth: 80, maxDepth: 250, world: 2, rarity: Rarity.rare, value: 980, xp: 165, sizeCm: 48, speed: 58, length: 82, bodyRatio: 0.55, glows: true, erratic: true, color: Color(0xFFD94A29), belly: Color(0xFFFFB266)),
  Species(id: 'anguille_vapeur', name: Tr('Anguille vapeur', 'Steam Eel'), minDepth: 200, maxDepth: 420, world: 2, rarity: Rarity.commun, value: 750, xp: 130, sizeCm: 110, speed: 105, length: 110, bodyRatio: 0.25, color: Color(0xFF8C979E), belly: Color(0xFFE3E8EB)),
  Species(id: 'ver_pompei', name: Tr('Ver de Pompéi géant', 'Giant Pompeii Worm'), minDepth: 200, maxDepth: 420, world: 2, rarity: Rarity.peuCommun, value: 1150, xp: 180, sizeCm: 85, speed: 35, length: 86, bodyRatio: 0.55, color: Color(0xFFD93B43), belly: Color(0xFFEAE2DA)),
  Species(id: 'raie_obsidienne', name: Tr('Raie d\'obsidienne', 'Obsidian Ray'), minDepth: 220, maxDepth: 440, world: 2, rarity: Rarity.rare, value: 2400, xp: 290, sizeCm: 240, speed: 75, length: 112, bodyRatio: 0.52, glows: true, color: Color(0xFF232328), belly: Color(0xFFFF7A26)),
  Species(id: 'meduse_lanterne_feu', name: Tr('Méduse brasier', 'Blaze Jellyfish'), minDepth: 240, maxDepth: 450, world: 2, rarity: Rarity.epique, value: 5800, xp: 520, sizeCm: 95, speed: 40, length: 88, bodyRatio: 0.85, glows: true, color: Color(0xFFFF8C24), belly: Color(0xFFFFE57F)),
  Species(id: 'carpe_orichalque', name: Tr('Carpe d\'orichalque', 'Orichalcum Carp'), minDepth: 400, maxDepth: 720, world: 2, rarity: Rarity.commun, value: 1800, xp: 240, sizeCm: 95, speed: 80, length: 92, bodyRatio: 0.44, color: Color(0xFFC27A3A), belly: Color(0xFFF0C678)),
  Species(id: 'nautile_cuivre', name: Tr('Nautile de cuivre', 'Copper Nautilus'), minDepth: 410, maxDepth: 720, world: 2, rarity: Rarity.peuCommun, value: 2700, xp: 310, sizeCm: 55, speed: 42, length: 78, bodyRatio: 0.72, color: Color(0xFFB38642), belly: Color(0xFF5FA68E)),
  Species(id: 'murene_solaire', name: Tr('Murène solaire', 'Solar Moray'), minDepth: 430, maxDepth: 740, world: 2, rarity: Rarity.rare, value: 4900, xp: 480, sizeCm: 210, speed: 95, length: 132, bodyRatio: 0.3, glows: true, erratic: true, color: Color(0xFFAD2323), belly: Color(0xFFFFC145)),
  Species(id: 'tortue_forge', name: Tr('Tortue de la forge', 'Forge Turtle'), minDepth: 450, maxDepth: 740, world: 2, rarity: Rarity.epique, value: 11000, xp: 820, sizeCm: 190, speed: 42, length: 118, bodyRatio: 0.56, glows: true, color: Color(0xFF423A36), belly: Color(0xFFFFA534)),
  Species(id: 'barracuda_lave', name: Tr('Barracuda de lave', 'Lava Barracuda'), minDepth: 700, maxDepth: 1240, world: 2, rarity: Rarity.commun, value: 4200, xp: 440, sizeCm: 240, speed: 135, length: 126, bodyRatio: 0.24, glows: true, color: Color(0xFF1E1E22), belly: Color(0xFFFF6D1F)),
  Species(id: 'requin_charbon', name: Tr('Requin-charbon', 'Coal Shark'), minDepth: 720, maxDepth: 1240, world: 2, rarity: Rarity.peuCommun, value: 6400, xp: 600, sizeCm: 360, speed: 110, length: 148, bodyRatio: 0.32, glows: true, color: Color(0xFF33363B), belly: Color(0xFFE65124)),
  Species(id: 'baudroie_fournaise', name: Tr('Baudroie fournaise', 'Furnace Anglerfish'), minDepth: 740, maxDepth: 1240, world: 2, rarity: Rarity.rare, value: 10500, xp: 840, sizeCm: 130, speed: 50, length: 104, bodyRatio: 0.62, glows: true, color: Color(0xFF28201E), belly: Color(0xFFFF9E2C)),
  Species(id: 'salamandre_abyssale', name: Tr('Salamandre abyssale', 'Abyssal Salamander'), minDepth: 760, maxDepth: 1240, world: 2, rarity: Rarity.epique, value: 18500, xp: 1250, sizeCm: 180, speed: 75, length: 128, bodyRatio: 0.36, glows: true, color: Color(0xFF1B191E), belly: Color(0xFFFF7024)),
  Species(id: 'dragonnet_magma', name: Tr('Dragonnet de magma', 'Magma Dragonet'), minDepth: 1200, maxDepth: 2000, world: 2, rarity: Rarity.commun, value: 11000, xp: 920, sizeCm: 160, speed: 95, length: 112, bodyRatio: 0.52, glows: true, erratic: true, color: Color(0xFFB3281E), belly: Color(0xFFFFC14D)),
  Species(id: 'pieuvre_basalte', name: Tr('Pieuvre de basalte', 'Basalt Octopus'), minDepth: 1240, maxDepth: 2000, world: 2, rarity: Rarity.peuCommun, value: 16000, xp: 1150, sizeCm: 220, speed: 65, length: 120, bodyRatio: 0.65, glows: true, color: Color(0xFF363231), belly: Color(0xFFFFB73B)),
  Species(id: 'serpent_soufre', name: Tr('Serpent de soufre', 'Sulfur Serpent'), minDepth: 1300, maxDepth: 2000, world: 2, rarity: Rarity.rare, value: 26000, xp: 1650, sizeCm: 480, speed: 95, length: 146, bodyRatio: 0.42, glows: true, color: Color(0xFFF2A922), belly: Color(0xFFFFE066)),
  Species(id: 'phenix_abysses', name: Tr('Phénix des abysses', 'Phoenix of the Abyss'), minDepth: 1400, maxDepth: 2000, world: 2, rarity: Rarity.legendaire, value: 58000, xp: 2600, sizeCm: 340, speed: 105, length: 136, bodyRatio: 0.62, glows: true, erratic: true, color: Color(0xFFFF7A1A), belly: Color(0xFFFFE680)),
  // Boss du Monde 3
  Species(id: 'boss_crabe_volcan', name: Tr('Crabe-volcan', 'Volcano Crab'), minDepth: 80, maxDepth: 80, world: 2, rarity: Rarity.legendaire, value: 7500, xp: 1500, sizeCm: 240, speed: 45, length: 185, bodyRatio: 0.68, boss: true, glows: true, color: Color(0xFF4F3E3A), belly: Color(0xFFFF7A29)),
  Species(id: 'boss_homard_braise', name: Tr('Homard de braise', 'Ember Lobster'), minDepth: 200, maxDepth: 200, world: 2, rarity: Rarity.legendaire, value: 16000, xp: 2500, sizeCm: 320, speed: 65, length: 210, bodyRatio: 0.46, boss: true, glows: true, color: Color(0xFFC93B26), belly: Color(0xFF2B2626)),
  Species(id: 'boss_murene_fumeuse', name: Tr('Murène des cheminées', 'Chimney Moray'), minDepth: 330, maxDepth: 330, world: 2, rarity: Rarity.legendaire, value: 38000, xp: 4000, sizeCm: 650, speed: 85, length: 230, bodyRatio: 0.48, boss: true, glows: true, color: Color(0xFF3A3636), belly: Color(0xFFFF8C32)),
  Species(id: 'boss_tortue_caldeira', name: Tr('Tortue Caldeira', 'Caldera Turtle'), minDepth: 470, maxDepth: 470, world: 2, rarity: Rarity.legendaire, value: 58000, xp: 5200, sizeCm: 900, speed: 45, length: 240, bodyRatio: 0.58, boss: true, glows: true, color: Color(0xFF4A3D36), belly: Color(0xFFFF701F)),
  Species(id: 'boss_raie_cendre', name: Tr('Raie de cendre', 'Ash Ray'), minDepth: 620, maxDepth: 620, world: 2, rarity: Rarity.legendaire, value: 85000, xp: 6500, sizeCm: 800, speed: 80, length: 250, bodyRatio: 0.5, boss: true, glows: true, color: Color(0xFF26262B), belly: Color(0xFFFF6E24)),
  Species(id: 'boss_golem_orichalque', name: Tr('Gardien d\'orichalque', 'Orichalcum Guardian'), minDepth: 780, maxDepth: 780, world: 2, rarity: Rarity.legendaire, value: 120000, xp: 8000, sizeCm: 750, speed: 60, length: 245, bodyRatio: 0.48, boss: true, glows: true, color: Color(0xFFB37D3E), belly: Color(0xFFE63946)),
  Species(id: 'boss_requin_obsidienne', name: Tr('Requin d\'obsidienne', 'Obsidian Shark'), minDepth: 960, maxDepth: 960, world: 2, rarity: Rarity.legendaire, value: 175000, xp: 9500, sizeCm: 1100, speed: 105, length: 265, bodyRatio: 0.36, boss: true, glows: true, color: Color(0xFF1A1A20), belly: Color(0xFFFF6A1A)),
  Species(id: 'boss_hydre_soufre', name: Tr('Hydre de soufre', 'Sulfur Hydra'), minDepth: 1170, maxDepth: 1170, world: 2, rarity: Rarity.legendaire, value: 260000, xp: 12000, sizeCm: 1500, speed: 80, length: 270, bodyRatio: 0.56, boss: true, glows: true, color: Color(0xFFE07A1F), belly: Color(0xFFFFDA66)),
  Species(id: 'boss_kraken_lave', name: Tr('Kraken de magma', 'Magma Kraken'), minDepth: 1450, maxDepth: 1450, world: 2, rarity: Rarity.legendaire, value: 780000, xp: 16500, sizeCm: 2600, speed: 65, length: 285, bodyRatio: 0.62, boss: true, glows: true, color: Color(0xFF2B2020), belly: Color(0xFFFF6B1A)),
  Species(id: 'boss_ignis_leviathan', name: Tr('Ignis, Cœur du Volcan', 'Ignis, Heart of the Volcano'), minDepth: 1750, maxDepth: 1750, world: 2, rarity: Rarity.legendaire, value: 1800000, xp: 22000, sizeCm: 3200, speed: 95, length: 300, bodyRatio: 0.58, boss: true, glows: true, color: Color(0xFF8C2618), belly: Color(0xFFFFC145)),

  // --- Monde 4 : la mer astrale ---
  Species(id: 'vairon_etoile', name: Tr('Vairon d\'étoile', 'Star Minnow'), minDepth: 0, maxDepth: 70, world: 3, rarity: Rarity.commun, value: 200, xp: 60, sizeCm: 12, speed: 85, length: 52, bodyRatio: 0.34, glows: true, color: Color(0xFF1F3A70), belly: Color(0xFFDCEBFF)),
  Species(id: 'anchois_aurore', name: Tr('Anchois d\'aurore', 'Aurora Anchovy'), minDepth: 0, maxDepth: 80, world: 3, rarity: Rarity.commun, value: 240, xp: 68, sizeCm: 16, speed: 100, length: 58, bodyRatio: 0.28, glows: true, color: Color(0xFF3FD0B8), belly: Color(0xFFF2A6D9)),
  Species(id: 'papillon_lune', name: Tr('Papillon lunaire', 'Moon Butterflyfish'), minDepth: 8, maxDepth: 105, world: 3, rarity: Rarity.peuCommun, value: 520, xp: 125, sizeCm: 28, speed: 60, length: 66, bodyRatio: 0.68, glows: true, color: Color(0xFF5C6BA8), belly: Color(0xFFFFF3B0)),
  Species(id: 'hippocampe_comete', name: Tr('Hippocampe comète', 'Comet Seahorse'), minDepth: 16, maxDepth: 105, world: 3, rarity: Rarity.rare, value: 1500, xp: 260, sizeCm: 20, speed: 32, length: 48, bodyRatio: 0.85, glows: true, erratic: true, color: Color(0xFFE0B848), belly: Color(0xFFFFF2B8)),
  Species(id: 'exocet_meteore', name: Tr('Exocet météore', 'Meteor Flying Fish'), minDepth: 65, maxDepth: 220, world: 3, rarity: Rarity.commun, value: 720, xp: 150, sizeCm: 40, speed: 120, length: 82, bodyRatio: 0.45, glows: true, color: Color(0xFF28B5E8), belly: Color(0xFFE6C2FF)),
  Species(id: 'crabe_cratere', name: Tr('Crabe lunaire', 'Moon Crab'), minDepth: 65, maxDepth: 230, world: 3, rarity: Rarity.peuCommun, value: 1100, xp: 210, sizeCm: 36, speed: 45, length: 68, bodyRatio: 0.6, color: Color(0xFFB5BAC9), belly: Color(0xFFF0F3FA)),
  Species(id: 'etoile_filante', name: Tr('Étoile filante marine', 'Sea Shooting Star'), minDepth: 70, maxDepth: 240, world: 3, rarity: Rarity.peuCommun, value: 1300, xp: 230, sizeCm: 28, speed: 95, length: 66, bodyRatio: 0.68, glows: true, erratic: true, color: Color(0xFFFFC93C), belly: Color(0xFFFFF4B8)),
  Species(id: 'poisson_saturne', name: Tr('Poisson-Saturne', 'Saturn Fish'), minDepth: 80, maxDepth: 250, world: 3, rarity: Rarity.rare, value: 2900, xp: 400, sizeCm: 45, speed: 55, length: 78, bodyRatio: 0.62, glows: true, color: Color(0xFFD9C0A3), belly: Color(0xFFF5E6C8)),
  Species(id: 'meduse_nebuleuse', name: Tr('Méduse nébuleuse', 'Nebula Jellyfish'), minDepth: 200, maxDepth: 420, world: 3, rarity: Rarity.commun, value: 2200, xp: 330, sizeCm: 90, speed: 45, length: 84, bodyRatio: 0.85, glows: true, color: Color(0xFF9B6AD9), belly: Color(0xFFF2B8E8)),
  Species(id: 'calmar_prisme', name: Tr('Calmar prisme', 'Prism Squid'), minDepth: 200, maxDepth: 420, world: 3, rarity: Rarity.peuCommun, value: 3400, xp: 450, sizeCm: 110, speed: 85, length: 96, bodyRatio: 0.52, glows: true, erratic: true, color: Color(0xFF6CD6FF), belly: Color(0xFFE0A8FF)),
  Species(id: 'raie_voile', name: Tr('Raie des voiles', 'Veil Ray'), minDepth: 220, maxDepth: 440, world: 3, rarity: Rarity.rare, value: 7000, xp: 720, sizeCm: 280, speed: 70, length: 116, bodyRatio: 0.52, glows: true, color: Color(0xFF5D48A8), belly: Color(0xFF7CF0E6)),
  Species(id: 'ange_astral', name: Tr('Ange astral', 'Astral Angelfish'), minDepth: 240, maxDepth: 450, world: 3, rarity: Rarity.epique, value: 16500, xp: 1250, sizeCm: 80, speed: 55, length: 92, bodyRatio: 0.72, glows: true, color: Color(0xFF28489E), belly: Color(0xFFFFD86B)),
  Species(id: 'carpe_zodiaque', name: Tr('Carpe du zodiaque', 'Zodiac Carp'), minDepth: 400, maxDepth: 720, world: 3, rarity: Rarity.commun, value: 5200, xp: 580, sizeCm: 110, speed: 80, length: 96, bodyRatio: 0.44, glows: true, color: Color(0xFF313478), belly: Color(0xFFFFD466)),
  Species(id: 'espadon_lyre', name: Tr('Espadon-lyre', 'Lyre Swordfish'), minDepth: 410, maxDepth: 720, world: 3, rarity: Rarity.peuCommun, value: 7800, xp: 780, sizeCm: 360, speed: 120, length: 132, bodyRatio: 0.28, glows: true, color: Color(0xFF2C4A82), belly: Color(0xFFFFDF78)),
  Species(id: 'murene_voie_lactee', name: Tr('Murène lactée', 'Milky Moray'), minDepth: 430, maxDepth: 740, world: 3, rarity: Rarity.rare, value: 14500, xp: 1180, sizeCm: 240, speed: 85, length: 130, bodyRatio: 0.42, glows: true, erratic: true, color: Color(0xFF21336E), belly: Color(0xFFDDE8FF)),
  Species(id: 'tortue_astrolabe', name: Tr('Tortue astrolabe', 'Astrolabe Turtle'), minDepth: 450, maxDepth: 740, world: 3, rarity: Rarity.epique, value: 32000, xp: 1950, sizeCm: 210, speed: 42, length: 118, bodyRatio: 0.62, glows: true, color: Color(0xFF2D3C5E), belly: Color(0xFFFFCC5C)),
  Species(id: 'requin_croissant', name: Tr('Requin-croissant', 'Crescent Shark'), minDepth: 700, maxDepth: 1240, world: 3, rarity: Rarity.commun, value: 12500, xp: 1050, sizeCm: 380, speed: 115, length: 144, bodyRatio: 0.34, glows: true, color: Color(0xFF29325C), belly: Color(0xFFFFDF6B)),
  Species(id: 'pieuvre_ombre', name: Tr('Pieuvre d\'éclipse', 'Eclipse Octopus'), minDepth: 720, maxDepth: 1240, world: 3, rarity: Rarity.peuCommun, value: 19000, xp: 1450, sizeCm: 240, speed: 60, length: 120, bodyRatio: 0.66, glows: true, color: Color(0xFF171326), belly: Color(0xFFFFCF54)),
  Species(id: 'narval_eclipse', name: Tr('Narval d\'éclipse', 'Eclipse Narwhal'), minDepth: 740, maxDepth: 1240, world: 3, rarity: Rarity.rare, value: 31000, xp: 2050, sizeCm: 480, speed: 90, length: 150, bodyRatio: 0.36, glows: true, color: Color(0xFF472F75), belly: Color(0xFFFFDF70)),
  Species(id: 'manta_solstice', name: Tr('Manta du solstice', 'Solstice Manta'), minDepth: 760, maxDepth: 1240, world: 3, rarity: Rarity.epique, value: 56000, xp: 3000, sizeCm: 560, speed: 65, length: 146, bodyRatio: 0.48, glows: true, color: Color(0xFF233266), belly: Color(0xFFFFCE54)),
  Species(id: 'anguille_vortex', name: Tr('Anguille-vortex', 'Vortex Eel'), minDepth: 1200, maxDepth: 2000, world: 3, rarity: Rarity.commun, value: 32000, xp: 2200, sizeCm: 260, speed: 100, length: 126, bodyRatio: 0.46, glows: true, erratic: true, color: Color(0xFF2D195E), belly: Color(0xFFC26BFF)),
  Species(id: 'nautile_temps', name: Tr('Nautile du temps', 'Time Nautilus'), minDepth: 1240, maxDepth: 2000, world: 3, rarity: Rarity.peuCommun, value: 48000, xp: 2800, sizeCm: 140, speed: 38, length: 102, bodyRatio: 0.68, glows: true, color: Color(0xFF3E3578), belly: Color(0xFFFFD866)),
  Species(id: 'dragon_pulsar', name: Tr('Dragon pulsar', 'Pulsar Dragon'), minDepth: 1300, maxDepth: 2000, world: 3, rarity: Rarity.rare, value: 78000, xp: 4000, sizeCm: 520, speed: 95, length: 148, bodyRatio: 0.56, glows: true, color: Color(0xFF2A9EC7), belly: Color(0xFFB599FF)),
  Species(id: 'koi_celeste', name: Tr('Koï céleste', 'Celestial Koi'), minDepth: 1400, maxDepth: 2000, world: 3, rarity: Rarity.legendaire, value: 180000, xp: 6400, sizeCm: 290, speed: 80, length: 138, bodyRatio: 0.52, glows: true, color: Color(0xFFEDEFF7), belly: Color(0xFFFFC947)),
  // Boss du Monde 4
  Species(id: 'boss_meduse_aurore', name: Tr('Reine d\'Aurore', 'Aurora Queen'), minDepth: 80, maxDepth: 80, world: 3, rarity: Rarity.legendaire, value: 22000, xp: 3600, sizeCm: 360, speed: 55, length: 205, bodyRatio: 0.78, boss: true, glows: true, color: Color(0xFF5AD6B8), belly: Color(0xFFFFD666)),
  Species(id: 'boss_crabe_cancer', name: Tr('Crabe du Zodiaque', 'Zodiac Crab'), minDepth: 200, maxDepth: 200, world: 3, rarity: Rarity.legendaire, value: 46000, xp: 5800, sizeCm: 480, speed: 50, length: 215, bodyRatio: 0.64, boss: true, glows: true, color: Color(0xFF2A3E78), belly: Color(0xFFFFD25A)),
  Species(id: 'boss_narval_comete', name: Tr('Narval-Comète', 'Comet Narwhal'), minDepth: 330, maxDepth: 330, world: 3, rarity: Rarity.legendaire, value: 110000, xp: 9200, sizeCm: 900, speed: 95, length: 245, bodyRatio: 0.42, boss: true, glows: true, color: Color(0xFF1E3266), belly: Color(0xFFFFE070)),
  Species(id: 'boss_raie_nebuleuse', name: Tr('Manta Nébuleuse', 'Nebula Manta'), minDepth: 470, maxDepth: 470, world: 3, rarity: Rarity.legendaire, value: 170000, xp: 12000, sizeCm: 1200, speed: 70, length: 255, bodyRatio: 0.5, boss: true, glows: true, color: Color(0xFF6B3FA0), belly: Color(0xFF6CE5FF)),
  Species(id: 'boss_pieuvre_astrolabe', name: Tr('Pieuvre Astrolabe', 'Astrolabe Octopus'), minDepth: 620, maxDepth: 620, world: 3, rarity: Rarity.legendaire, value: 250000, xp: 15000, sizeCm: 1400, speed: 60, length: 255, bodyRatio: 0.65, boss: true, glows: true, color: Color(0xFF2F2859), belly: Color(0xFFFFCE54)),
  Species(id: 'boss_requin_eclipse', name: Tr('Requin d\'Éclipse', 'Eclipse Shark'), minDepth: 780, maxDepth: 780, world: 3, rarity: Rarity.legendaire, value: 360000, xp: 18000, sizeCm: 1600, speed: 110, length: 270, bodyRatio: 0.34, boss: true, glows: true, color: Color(0xFF141122), belly: Color(0xFFFFC13B)),
  Species(id: 'boss_hydre_constellation', name: Tr('Serpent des Étoiles', 'Serpent of the Stars'), minDepth: 960, maxDepth: 960, world: 3, rarity: Rarity.legendaire, value: 520000, xp: 21500, sizeCm: 1900, speed: 90, length: 275, bodyRatio: 0.42, boss: true, glows: true, color: Color(0xFF25357A), belly: Color(0xFFFFDF78)),
  Species(id: 'boss_calmar_quasar', name: Tr('Calmar Quasar', 'Quasar Squid'), minDepth: 1170, maxDepth: 1170, world: 3, rarity: Rarity.legendaire, value: 780000, xp: 26000, sizeCm: 2400, speed: 80, length: 280, bodyRatio: 0.56, boss: true, glows: true, color: Color(0xFF5D26A6), belly: Color(0xFF5CF2FF)),
  Species(id: 'boss_dragon_cosmos', name: Tr('Dragon du Cosmos', 'Dragon of the Cosmos'), minDepth: 1450, maxDepth: 1450, world: 3, rarity: Rarity.legendaire, value: 2200000, xp: 34000, sizeCm: 3200, speed: 95, length: 295, bodyRatio: 0.48, boss: true, glows: true, color: Color(0xFF1C2D6E), belly: Color(0xFFFFCE4F)),
  Species(id: 'boss_baleine_galactique', name: Tr('La Baleine Galactique', 'The Galactic Whale'), minDepth: 1750, maxDepth: 1750, world: 3, rarity: Rarity.legendaire, value: 5000000, xp: 45000, sizeCm: 4500, speed: 75, length: 320, bodyRatio: 0.44, boss: true, glows: true, color: Color(0xFF161D4A), belly: Color(0xFF9E7CFF)),

  // =========================================================
  // ABYSSES 2000 → 4000 m : 56 espèces + 24 boss (6 / monde)
  // =========================================================

  // --- Monde 1 : Plaine abyssale (2000–3000 m) ---
  Species(id: 'poisson_ogre', name: Tr('Poisson-ogre', 'Fangtooth'), minDepth: 2000, maxDepth: 3000, world: 0, rarity: Rarity.commun, value: 550, xp: 140, sizeCm: 18, speed: 72, length: 68, bodyRatio: 0.56, erratic: true, color: Color(0xFF1F2633), belly: Color(0xFF455269)),
  Species(id: 'poisson_vipere', name: Tr('Poisson-vipère', 'Viperfish'), minDepth: 2000, maxDepth: 3000, world: 0, rarity: Rarity.commun, value: 600, xp: 155, sizeCm: 35, speed: 92, length: 88, bodyRatio: 0.24, glows: true, erratic: true, color: Color(0xFF162436), belly: Color(0xFF4BD4FF)),
  Species(id: 'avaleur_noir', name: Tr('Avaleur noir', 'Black Swallower'), minDepth: 2040, maxDepth: 3000, world: 0, rarity: Rarity.peuCommun, value: 850, xp: 210, sizeCm: 25, speed: 68, length: 78, bodyRatio: 0.44, color: Color(0xFF0E121B), belly: Color(0xFF283244)),
  Species(id: 'poisson_tripode', name: Tr('Poisson-tripode', 'Tripod Fish'), minDepth: 2080, maxDepth: 3000, world: 0, rarity: Rarity.peuCommun, value: 800, xp: 200, sizeCm: 38, speed: 46, length: 86, bodyRatio: 0.32, color: Color(0xFF2E3B4E), belly: Color(0xFF8AA4C2)),
  Species(id: 'holothurie_nageuse', name: Tr('Holothurie nageuse', 'Swimming Sea Cucumber'), minDepth: 2120, maxDepth: 3000, world: 0, rarity: Rarity.rare, value: 1300, xp: 320, sizeCm: 25, speed: 40, length: 76, bodyRatio: 0.62, glows: true, color: Color(0xFF7B244B), belly: Color(0xFFE06D94)),
  Species(id: 'meduse_atolla', name: Tr('Méduse Atolla', 'Atolla Jellyfish'), minDepth: 2160, maxDepth: 3000, world: 0, rarity: Rarity.epique, value: 2600, xp: 520, sizeCm: 20, speed: 48, length: 82, bodyRatio: 0.72, glows: true, color: Color(0xFF8A1538), belly: Color(0xFF4FC3F7)),
  Species(id: 'requin_collerette', name: Tr('Requin à collerette', 'Frilled Shark'), minDepth: 2200, maxDepth: 3000, world: 0, rarity: Rarity.legendaire, value: 6000, xp: 900, sizeCm: 195, speed: 84, length: 136, bodyRatio: 0.28, color: Color(0xFF3E3532), belly: Color(0xFF8B7D76)),
  // --- Monde 1 : Fosse hadale (3000–4000 m) ---
  Species(id: 'crevette_rouge_ab', name: Tr('Crevette rouge abyssale', 'Abyssal Red Shrimp'), minDepth: 3000, maxDepth: 4100, world: 0, rarity: Rarity.commun, value: 1500, xp: 280, sizeCm: 16, speed: 88, length: 62, bodyRatio: 0.42, glows: true, erratic: true, color: Color(0xFFB71C1C), belly: Color(0xFFFF8A65)),
  Species(id: 'cochon_de_mer', name: Tr('Cochon de mer', 'Sea Pig'), minDepth: 3000, maxDepth: 4100, world: 0, rarity: Rarity.commun, value: 1600, xp: 300, sizeCm: 15, speed: 32, length: 66, bodyRatio: 0.58, color: Color(0xFFD7A8B6), belly: Color(0xFFF3D5DE)),
  Species(id: 'poisson_limace_hadal', name: Tr('Poisson-limace hadal', 'Hadal Snailfish'), minDepth: 3040, maxDepth: 4100, world: 0, rarity: Rarity.peuCommun, value: 2200, xp: 400, sizeCm: 28, speed: 52, length: 82, bodyRatio: 0.48, glows: true, color: Color(0xFFEC9EB6), belly: Color(0xFFFFE4EC)),
  Species(id: 'isopode_geant', name: Tr('Isopode géant', 'Giant Isopod'), minDepth: 3080, maxDepth: 4100, world: 0, rarity: Rarity.peuCommun, value: 2400, xp: 430, sizeCm: 42, speed: 44, length: 92, bodyRatio: 0.54, color: Color(0xFF8D7F7A), belly: Color(0xFFD2C4BE)),
  Species(id: 'crabe_yeti_m1', name: Tr('Crabe yéti', 'Yeti Crab'), minDepth: 3120, maxDepth: 4100, world: 0, rarity: Rarity.rare, value: 3600, xp: 620, sizeCm: 18, speed: 42, length: 84, bodyRatio: 0.66, glows: true, color: Color(0xFFE0E5EB), belly: Color(0xFFFFFFFF)),
  Species(id: 'pieuvre_verre', name: Tr('Pieuvre de verre', 'Glass Octopus'), minDepth: 3160, maxDepth: 4100, world: 0, rarity: Rarity.epique, value: 7000, xp: 980, sizeCm: 45, speed: 58, length: 100, bodyRatio: 0.62, glows: true, color: Color(0xFF5FA8D3), belly: Color(0xFFBEE9E8)),
  Species(id: 'calmar_magnapinna', name: Tr('Calmar Magnapinna', 'Magnapinna Squid'), minDepth: 3240, maxDepth: 4100, world: 0, rarity: Rarity.legendaire, value: 16000, xp: 1800, sizeCm: 700, speed: 55, length: 148, bodyRatio: 0.36, glows: true, color: Color(0xFF6B4C7A), belly: Color(0xFFE2C2FF)),
  // --- Boss Monde 1 étendu (6 boss, sprites réutilisés) ---
  Species(id: 'boss_cachalot_ab', name: Tr('Cachalot des Abysses', 'Sperm Whale of the Abyss'), minDepth: 2200, maxDepth: 2200, world: 0, rarity: Rarity.legendaire, value: 2800000, xp: 6500, sizeCm: 1800, speed: 70, length: 280, bodyRatio: 0.42, boss: true, glows: true, color: Color(0xFF263238), belly: Color(0xFF607D8B)),
  Species(id: 'boss_grande_gueule', name: Tr('Requin grande-gueule', 'Megamouth Shark'), minDepth: 2480, maxDepth: 2480, world: 0, rarity: Rarity.legendaire, value: 2900000, xp: 9000, sizeCm: 550, speed: 82, length: 255, bodyRatio: 0.38, boss: true, glows: true, color: Color(0xFF1F1D2B), belly: Color(0xFF7D6B91)),
  Species(id: 'boss_calmar_colossal', name: Tr('Calmar colossal', 'Colossal Squid'), minDepth: 2780, maxDepth: 2780, world: 0, rarity: Rarity.legendaire, value: 3100000, xp: 12500, sizeCm: 1400, speed: 78, length: 270, bodyRatio: 0.56, boss: true, glows: true, color: Color(0xFF6E1A2B), belly: Color(0xFFFF8A80)),
  Species(id: 'boss_isopode_titan', name: Tr('Isopode titan', 'Titan Isopod'), minDepth: 3100, maxDepth: 3100, world: 0, rarity: Rarity.legendaire, value: 3300000, xp: 16000, sizeCm: 480, speed: 62, length: 265, bodyRatio: 0.58, boss: true, glows: true, color: Color(0xFF4E433D), belly: Color(0xFFB39E93)),
  Species(id: 'boss_charybde', name: Tr('Charybde', 'Charybdis'), minDepth: 3450, maxDepth: 3450, world: 0, rarity: Rarity.legendaire, value: 3600000, xp: 24000, sizeCm: 4500, speed: 88, length: 315, bodyRatio: 0.62, boss: true, glows: true, color: Color(0xFF0B132B), belly: Color(0xFF5BC0BE)),
  Species(id: 'boss_jormungandr', name: Tr('Jörmungandr, le Serpent-Monde', 'Jörmungandr, the World Serpent'), minDepth: 3850, maxDepth: 3850, world: 0, rarity: Rarity.legendaire, value: 3900000, xp: 34000, sizeCm: 3600, speed: 95, length: 300, bodyRatio: 0.34, boss: true, glows: true, color: Color(0xFF0E3B43), belly: Color(0xFF56E39F)),

  // --- Monde 2 : Abysses du Cambrien (2000–3000 m) ---
  Species(id: 'hallucigenia', name: Tr.same('Hallucigenia'), minDepth: 2000, maxDepth: 3000, world: 1, rarity: Rarity.commun, value: 12000, xp: 1100, sizeCm: 5, speed: 62, length: 70, bodyRatio: 0.42, erratic: true, color: Color(0xFF5C4D7D), belly: Color(0xFFA896C9)),
  Species(id: 'marrella', name: Tr.same('Marrella'), minDepth: 2000, maxDepth: 3000, world: 1, rarity: Rarity.commun, value: 13000, xp: 1180, sizeCm: 6, speed: 86, length: 68, bodyRatio: 0.46, erratic: true, color: Color(0xFF2D6A6A), belly: Color(0xFF7EC4C4)),
  Species(id: 'wiwaxia', name: Tr.same('Wiwaxia'), minDepth: 2040, maxDepth: 3000, world: 1, rarity: Rarity.peuCommun, value: 17000, xp: 1450, sizeCm: 8, speed: 44, length: 78, bodyRatio: 0.62, color: Color(0xFF6B705C), belly: Color(0xFFB7B7A4)),
  Species(id: 'ophthalmosaure', name: Tr('Ophthalmosaure', 'Ophthalmosaurus'), minDepth: 2080, maxDepth: 3000, world: 1, rarity: Rarity.peuCommun, value: 18000, xp: 1550, sizeCm: 600, speed: 100, length: 128, bodyRatio: 0.36, color: Color(0xFF264653), belly: Color(0xFFA8DADC)),
  Species(id: 'baculites', name: Tr.same('Baculites'), minDepth: 2120, maxDepth: 3000, world: 1, rarity: Rarity.rare, value: 27000, xp: 2100, sizeCm: 200, speed: 40, length: 118, bodyRatio: 0.28, color: Color(0xFF9C6644), belly: Color(0xFFDDB892)),
  Species(id: 'aegirocassis', name: Tr.same('Aegirocassis'), minDepth: 2160, maxDepth: 3000, world: 1, rarity: Rarity.epique, value: 50000, xp: 3100, sizeCm: 210, speed: 58, length: 138, bodyRatio: 0.42, color: Color(0xFF1D3557), belly: Color(0xFF457B9D)),
  Species(id: 'mawsonia', name: Tr.same('Mawsonia'), minDepth: 2240, maxDepth: 3000, world: 1, rarity: Rarity.legendaire, value: 60000, xp: 4000, sizeCm: 500, speed: 68, length: 146, bodyRatio: 0.46, glows: true, color: Color(0xFF3A5A40), belly: Color(0xFFA3B18A)),
  // --- Monde 2 : Berceau primordial (3000–4000 m) ---
  Species(id: 'cretoxyrhina', name: Tr.same('Cretoxyrhina'), minDepth: 3000, maxDepth: 4100, world: 1, rarity: Rarity.commun, value: 32000, xp: 2200, sizeCm: 700, speed: 112, length: 134, bodyRatio: 0.34, erratic: true, color: Color(0xFF3D5A80), belly: Color(0xFFE0FBFC)),
  Species(id: 'tusoteuthis', name: Tr.same('Tusoteuthis'), minDepth: 3000, maxDepth: 4100, world: 1, rarity: Rarity.commun, value: 34000, xp: 2350, sizeCm: 900, speed: 78, length: 128, bodyRatio: 0.48, glows: true, color: Color(0xFF5A189A), belly: Color(0xFFC77DFF)),
  Species(id: 'ptychodus', name: Tr.same('Ptychodus'), minDepth: 3040, maxDepth: 4100, world: 1, rarity: Rarity.peuCommun, value: 45000, xp: 2900, sizeCm: 1000, speed: 66, length: 140, bodyRatio: 0.38, color: Color(0xFF4A4E69), belly: Color(0xFFC9ADA7)),
  Species(id: 'metriorhynchus', name: Tr.same('Metriorhynchus'), minDepth: 3080, maxDepth: 4100, world: 1, rarity: Rarity.peuCommun, value: 47000, xp: 3000, sizeCm: 350, speed: 94, length: 132, bodyRatio: 0.30, color: Color(0xFF283618), belly: Color(0xFF606C38)),
  Species(id: 'megateuthis', name: Tr.same('Megateuthis'), minDepth: 3120, maxDepth: 4100, world: 1, rarity: Rarity.rare, value: 72000, xp: 4200, sizeCm: 300, speed: 96, length: 126, bodyRatio: 0.32, glows: true, erratic: true, color: Color(0xFF6D597A), belly: Color(0xFFE56B6F)),
  Species(id: 'titanichthys', name: Tr.same('Titanichthys'), minDepth: 3160, maxDepth: 4100, world: 1, rarity: Rarity.epique, value: 130000, xp: 6100, sizeCm: 500, speed: 52, length: 150, bodyRatio: 0.48, color: Color(0xFF354F52), belly: Color(0xFF84A98C)),
  Species(id: 'haikouichthys_anc', name: Tr('Haikouichthys ancestral', 'Ancestral Haikouichthys'), minDepth: 3240, maxDepth: 4100, world: 1, rarity: Rarity.legendaire, value: 160000, xp: 8200, sizeCm: 10, speed: 82, length: 90, bodyRatio: 0.44, glows: true, color: Color(0xFFD4A373), belly: Color(0xFFFFE599)),
  // --- Boss Monde 2 étendu (6 boss, sprites réutilisés) ---
  Species(id: 'boss_jaekelopterus', name: Tr('Jaekelopterus titan', 'Jaekelopterus Titan'), minDepth: 2200, maxDepth: 2200, world: 1, rarity: Rarity.legendaire, value: 13000000, xp: 19000, sizeCm: 350, speed: 78, length: 255, bodyRatio: 0.44, boss: true, glows: true, color: Color(0xFF2B2D42), belly: Color(0xFF8D99AE)),
  Species(id: 'boss_tylosaurus', name: Tr.same('Tylosaurus'), minDepth: 2480, maxDepth: 2480, world: 1, rarity: Rarity.legendaire, value: 13000000, xp: 26000, sizeCm: 1500, speed: 92, length: 280, bodyRatio: 0.36, boss: true, glows: true, color: Color(0xFF1B4332), belly: Color(0xFF74C69D)),
  Species(id: 'boss_parapuzosia', name: Tr('Parapuzosia, Reine', 'Parapuzosia, the Queen'), minDepth: 2780, maxDepth: 2780, world: 1, rarity: Rarity.legendaire, value: 14000000, xp: 34000, sizeCm: 350, speed: 60, length: 255, bodyRatio: 0.64, boss: true, glows: true, color: Color(0xFF7F4F24), belly: Color(0xFFE6CCB2)),
  Species(id: 'boss_shastasaurus', name: Tr.same('Shastasaurus'), minDepth: 3100, maxDepth: 3100, world: 1, rarity: Rarity.legendaire, value: 15000000, xp: 44000, sizeCm: 2100, speed: 84, length: 300, bodyRatio: 0.38, boss: true, glows: true, color: Color(0xFF003049), belly: Color(0xFF669BBC)),
  Species(id: 'boss_predateur_x', name: Tr('Prédateur X', 'Predator X'), minDepth: 3450, maxDepth: 3450, world: 1, rarity: Rarity.legendaire, value: 16000000, xp: 58000, sizeCm: 1500, speed: 105, length: 290, bodyRatio: 0.40, boss: true, glows: true, color: Color(0xFF370617), belly: Color(0xFFD00000)),
  Species(id: 'boss_thalassa', name: Tr('Thalassa, Mère primordiale', 'Thalassa, Primordial Mother'), minDepth: 3850, maxDepth: 3850, world: 1, rarity: Rarity.legendaire, value: 17000000, xp: 75000, sizeCm: 3200, speed: 94, length: 320, bodyRatio: 0.46, boss: true, glows: true, color: Color(0xFF0F4C5C), belly: Color(0xFFFFD166)),

  // --- Monde 3 : Chambre magmatique (2000–3000 m) ---
  Species(id: 'crevette_fumeurs', name: Tr('Crevette des fumeurs', 'Smoker Shrimp'), minDepth: 2000, maxDepth: 3000, world: 2, rarity: Rarity.commun, value: 33000, xp: 2400, sizeCm: 12, speed: 88, length: 64, bodyRatio: 0.42, glows: true, erratic: true, color: Color(0xFFBF360C), belly: Color(0xFFFFAB91)),
  Species(id: 'poisson_ponce', name: Tr('Poisson-ponce', 'Pumice Fish'), minDepth: 2000, maxDepth: 3000, world: 2, rarity: Rarity.commun, value: 36000, xp: 2550, sizeCm: 28, speed: 46, length: 78, bodyRatio: 0.56, color: Color(0xFF8D6E63), belly: Color(0xFFD7CCC8)),
  Species(id: 'escargot_fer', name: Tr('Escargot à coquille de fer', 'Iron-Shelled Snail'), minDepth: 2040, maxDepth: 3000, world: 2, rarity: Rarity.peuCommun, value: 48000, xp: 3100, sizeCm: 16, speed: 30, length: 72, bodyRatio: 0.68, color: Color(0xFF3E2723), belly: Color(0xFFFF7043)),
  Species(id: 'crabe_yeti_sources', name: Tr('Crabe des sources', 'Vent Crab'), minDepth: 2080, maxDepth: 3000, world: 2, rarity: Rarity.peuCommun, value: 50000, xp: 3200, sizeCm: 24, speed: 52, length: 84, bodyRatio: 0.64, erratic: true, color: Color(0xFFD84315), belly: Color(0xFFFFE0B2)),
  Species(id: 'seiche_cendre', name: Tr('Seiche de cendre', 'Ash Cuttlefish'), minDepth: 2120, maxDepth: 3000, world: 2, rarity: Rarity.rare, value: 78000, xp: 4500, sizeCm: 48, speed: 74, length: 96, bodyRatio: 0.50, glows: true, color: Color(0xFF4E342E), belly: Color(0xFFBCAAA4)),
  Species(id: 'raie_pyroclaste', name: Tr('Raie pyroclaste', 'Pyroclast Ray'), minDepth: 2160, maxDepth: 3000, world: 2, rarity: Rarity.epique, value: 150000, xp: 6800, sizeCm: 280, speed: 72, length: 136, bodyRatio: 0.54, glows: true, color: Color(0xFFBF360C), belly: Color(0xFFFFD54F)),
  Species(id: 'basilic_soufre', name: Tr('Basilic de soufre', 'Sulfur Basilisk'), minDepth: 2240, maxDepth: 3000, world: 2, rarity: Rarity.legendaire, value: 175000, xp: 8500, sizeCm: 360, speed: 94, length: 146, bodyRatio: 0.36, glows: true, erratic: true, color: Color(0xFF827717), belly: Color(0xFFFFEE58)),
  // --- Monde 3 : Forge du noyau (3000–4000 m) ---
  Species(id: 'ver_orichalque', name: Tr('Ver d\'orichalque', 'Orichalcum Worm'), minDepth: 3000, maxDepth: 4100, world: 2, rarity: Rarity.commun, value: 90000, xp: 4800, sizeCm: 140, speed: 44, length: 104, bodyRatio: 0.24, glows: true, color: Color(0xFFB76E22), belly: Color(0xFFFFD166)),
  Species(id: 'anguille_plasma', name: Tr('Anguille plasma', 'Plasma Eel'), minDepth: 3000, maxDepth: 4100, world: 2, rarity: Rarity.commun, value: 95000, xp: 5100, sizeCm: 190, speed: 106, length: 122, bodyRatio: 0.26, glows: true, erratic: true, color: Color(0xFFE65100), belly: Color(0xFFFFF176)),
  Species(id: 'golem_basalte', name: Tr('Petit golem de basalte', 'Little Basalt Golem'), minDepth: 3040, maxDepth: 4100, world: 2, rarity: Rarity.peuCommun, value: 130000, xp: 6400, sizeCm: 90, speed: 36, length: 96, bodyRatio: 0.68, color: Color(0xFF212121), belly: Color(0xFFFF5722)),
  Species(id: 'nautile_bronze', name: Tr('Nautile de bronze', 'Bronze Nautilus'), minDepth: 3080, maxDepth: 4100, world: 2, rarity: Rarity.peuCommun, value: 135000, xp: 6600, sizeCm: 65, speed: 42, length: 88, bodyRatio: 0.66, color: Color(0xFF8D5524), belly: Color(0xFFE0AC69)),
  Species(id: 'meduse_plasma', name: Tr('Méduse plasma', 'Plasma Jellyfish'), minDepth: 3120, maxDepth: 4100, world: 2, rarity: Rarity.rare, value: 210000, xp: 8800, sizeCm: 120, speed: 50, length: 102, bodyRatio: 0.70, glows: true, color: Color(0xFFFF3D00), belly: Color(0xFFFFEA00)),
  Species(id: 'djinn_vapeur', name: Tr('Djinn de vapeur', 'Steam Djinn'), minDepth: 3160, maxDepth: 4100, world: 2, rarity: Rarity.epique, value: 400000, xp: 12500, sizeCm: 220, speed: 82, length: 126, bodyRatio: 0.56, glows: true, color: Color(0xFF546E7A), belly: Color(0xFFFF8F00)),
  Species(id: 'dragon_forge', name: Tr('Dragon-forge', 'Forge Dragon'), minDepth: 3240, maxDepth: 4100, world: 2, rarity: Rarity.legendaire, value: 460000, xp: 16000, sizeCm: 520, speed: 92, length: 150, bodyRatio: 0.46, glows: true, erratic: true, color: Color(0xFF7F0000), belly: Color(0xFFFFB300)),
  // --- Boss Monde 3 étendu (6 boss, sprites réutilisés, cratère) ---
  Species(id: 'boss_crabe_yeti_ab', name: Tr('Crabe yéti colosse', 'Colossal Yeti Crab'), minDepth: 2200, maxDepth: 2200, world: 2, rarity: Rarity.legendaire, value: 43000000, xp: 34000, sizeCm: 480, speed: 62, length: 255, bodyRatio: 0.62, boss: true, glows: true, color: Color(0xFFB71C1C), belly: Color(0xFFFFCCBC)),
  Species(id: 'boss_cerbere_cheminees', name: Tr('Cerbère des cheminées', 'Cerberus of the Chimneys'), minDepth: 2480, maxDepth: 2480, world: 2, rarity: Rarity.legendaire, value: 45000000, xp: 44000, sizeCm: 760, speed: 88, length: 275, bodyRatio: 0.36, boss: true, glows: true, color: Color(0xFF3E2723), belly: Color(0xFFFF5722)),
  Species(id: 'boss_talos', name: Tr('Talos d\'orichalque', 'Orichalcum Talos'), minDepth: 2780, maxDepth: 2780, world: 2, rarity: Rarity.legendaire, value: 47000000, xp: 56000, sizeCm: 900, speed: 58, length: 280, bodyRatio: 0.60, boss: true, glows: true, color: Color(0xFFBF6D19), belly: Color(0xFFFFE082)),
  Species(id: 'boss_wyrm_magma', name: Tr('Wyrm de magma', 'Magma Wyrm'), minDepth: 3100, maxDepth: 3100, world: 2, rarity: Rarity.legendaire, value: 51000000, xp: 70000, sizeCm: 1900, speed: 94, length: 295, bodyRatio: 0.40, boss: true, glows: true, color: Color(0xFFD50000), belly: Color(0xFFFFD600)),
  Species(id: 'boss_typhon', name: Tr.same('Typhon'), minDepth: 3450, maxDepth: 3450, world: 2, rarity: Rarity.legendaire, value: 55000000, xp: 92000, sizeCm: 2800, speed: 98, length: 310, bodyRatio: 0.46, boss: true, glows: true, color: Color(0xFF4A0E0E), belly: Color(0xFFFF6D00)),
  Species(id: 'boss_surtr', name: Tr('Surtr, géant du Noyau', 'Surtr, Giant of the Core'), minDepth: 3850, maxDepth: 3850, world: 2, rarity: Rarity.legendaire, value: 59000000, xp: 120000, sizeCm: 4200, speed: 100, length: 325, bodyRatio: 0.40, boss: true, glows: true, color: Color(0xFF1A0000), belly: Color(0xFFFFEA00)),

  // --- Monde 4 : Vide intergalactique (2000–3000 m) ---
  Species(id: 'plancton_naine', name: Tr('Plancton naine blanche', 'White Dwarf Plankton'), minDepth: 2000, maxDepth: 3000, world: 3, rarity: Rarity.commun, value: 96000, xp: 5200, sizeCm: 8, speed: 78, length: 56, bodyRatio: 0.64, glows: true, erratic: true, color: Color(0xFFE0F7FA), belly: Color(0xFFFFFFFF)),
  Species(id: 'poisson_photon', name: Tr('Poisson-photon', 'Photon Fish'), minDepth: 2000, maxDepth: 3000, world: 3, rarity: Rarity.commun, value: 100000, xp: 5400, sizeCm: 24, speed: 132, length: 78, bodyRatio: 0.30, glows: true, erratic: true, color: Color(0xFF64B5F6), belly: Color(0xFFFFF59D)),
  Species(id: 'hippocampe_grav', name: Tr('Hippocampe gravitationnel', 'Gravity Seahorse'), minDepth: 2040, maxDepth: 3000, world: 3, rarity: Rarity.peuCommun, value: 140000, xp: 6800, sizeCm: 42, speed: 54, length: 88, bodyRatio: 0.54, glows: true, color: Color(0xFF512DA8), belly: Color(0xFFB39DDB)),
  Species(id: 'anguille_matiere_noire', name: Tr('Anguille matière noire', 'Dark Matter Eel'), minDepth: 2080, maxDepth: 3000, world: 3, rarity: Rarity.peuCommun, value: 145000, xp: 7100, sizeCm: 210, speed: 92, length: 122, bodyRatio: 0.28, glows: true, color: Color(0xFF1A1025), belly: Color(0xFF7C4DFF)),
  Species(id: 'meduse_supernova', name: Tr('Méduse supernova', 'Supernova Jellyfish'), minDepth: 2120, maxDepth: 3000, world: 3, rarity: Rarity.rare, value: 235000, xp: 9600, sizeCm: 150, speed: 52, length: 104, bodyRatio: 0.72, glows: true, color: Color(0xFFFF4081), belly: Color(0xFFFFEA00)),
  Species(id: 'raie_trou_ver', name: Tr('Raie trou de ver', 'Wormhole Ray'), minDepth: 2160, maxDepth: 3000, world: 3, rarity: Rarity.epique, value: 450000, xp: 14000, sizeCm: 380, speed: 78, length: 140, bodyRatio: 0.52, glows: true, color: Color(0xFF311B92), belly: Color(0xFF00E5FF)),
  Species(id: 'poisson_magnetar', name: Tr('Poisson-magnétar', 'Magnetar Fish'), minDepth: 2240, maxDepth: 3000, world: 3, rarity: Rarity.legendaire, value: 540000, xp: 18000, sizeCm: 320, speed: 96, length: 138, bodyRatio: 0.44, glows: true, erratic: true, color: Color(0xFF006064), belly: Color(0xFF84FFFF)),
  // --- Monde 4 : Aube du cosmos (3000–4000 m) ---
  Species(id: 'comete_vivante', name: Tr('Comète vivante', 'Living Comet'), minDepth: 3000, maxDepth: 4100, world: 3, rarity: Rarity.commun, value: 260000, xp: 10000, sizeCm: 180, speed: 120, length: 110, bodyRatio: 0.32, glows: true, erratic: true, color: Color(0xFF80DEEA), belly: Color(0xFFFFFFFF)),
  Species(id: 'poisson_quasar', name: Tr('Poisson-quasar', 'Quasar Fish'), minDepth: 3000, maxDepth: 4100, world: 3, rarity: Rarity.commun, value: 280000, xp: 10600, sizeCm: 160, speed: 84, length: 106, bodyRatio: 0.40, glows: true, color: Color(0xFF6200EA), belly: Color(0xFFE040FB)),
  Species(id: 'calmar_antimatiere', name: Tr('Calmar d\'antimatière', 'Antimatter Squid'), minDepth: 3040, maxDepth: 4100, world: 3, rarity: Rarity.peuCommun, value: 385000, xp: 13500, sizeCm: 420, speed: 82, length: 130, bodyRatio: 0.50, glows: true, color: Color(0xFF120024), belly: Color(0xFFFF1744)),
  Species(id: 'tortue_monde', name: Tr('Tortue-monde', 'World Turtle'), minDepth: 3080, maxDepth: 4100, world: 3, rarity: Rarity.peuCommun, value: 400000, xp: 14000, sizeCm: 900, speed: 34, length: 148, bodyRatio: 0.64, glows: true, color: Color(0xFF1B5E20), belly: Color(0xFF4FC3F7)),
  Species(id: 'bebe_baleine_neb', name: Tr('Baleine-nébuleuse', 'Nebula Whale'), minDepth: 3120, maxDepth: 4100, world: 3, rarity: Rarity.rare, value: 620000, xp: 19000, sizeCm: 1200, speed: 58, length: 152, bodyRatio: 0.44, glows: true, color: Color(0xFF4A148C), belly: Color(0xFFEA80FC)),
  Species(id: 'dragon_neutrons', name: Tr('Dragon à neutrons', 'Neutron Dragon'), minDepth: 3160, maxDepth: 4100, world: 3, rarity: Rarity.epique, value: 1200000, xp: 28000, sizeCm: 800, speed: 102, length: 154, bodyRatio: 0.46, glows: true, erratic: true, color: Color(0xFF01579B), belly: Color(0xFFFFFFFF)),
  Species(id: 'koi_origines', name: Tr('Koï des origines', 'Koi of the Origins'), minDepth: 3240, maxDepth: 4100, world: 3, rarity: Rarity.legendaire, value: 1450000, xp: 36000, sizeCm: 500, speed: 86, length: 146, bodyRatio: 0.52, glows: true, color: Color(0xFFFFFFFF), belly: Color(0xFFFFD740)),
  // --- Boss Monde 4 étendu (6 boss, sprites réutilisés) ---
  Species(id: 'boss_dorado_ab', name: Tr('Dorado céleste', 'Celestial Dorado'), minDepth: 2200, maxDepth: 2200, world: 3, rarity: Rarity.legendaire, value: 140000000, xp: 52000, sizeCm: 1600, speed: 86, length: 265, bodyRatio: 0.46, boss: true, glows: true, color: Color(0xFF29B6F6), belly: Color(0xFFFFD54F)),
  Species(id: 'boss_delphinus_ab', name: Tr('Delphinus astral', 'Astral Delphinus'), minDepth: 2480, maxDepth: 2480, world: 3, rarity: Rarity.legendaire, value: 150000000, xp: 68000, sizeCm: 2100, speed: 98, length: 275, bodyRatio: 0.42, boss: true, glows: true, color: Color(0xFF3F51B5), belly: Color(0xFF80D8FF)),
  Species(id: 'boss_capricorne_ab', name: Tr('Capricorne marin', 'Sea Capricorn'), minDepth: 2780, maxDepth: 2780, world: 3, rarity: Rarity.legendaire, value: 160000000, xp: 85000, sizeCm: 2400, speed: 78, length: 280, bodyRatio: 0.58, boss: true, glows: true, color: Color(0xFF4527A0), belly: Color(0xFFFFCA28)),
  Species(id: 'boss_cetus_ab', name: Tr('Cetus, monstre marin', 'Cetus, Sea Monster'), minDepth: 3100, maxDepth: 3100, world: 3, rarity: Rarity.legendaire, value: 170000000, xp: 108000, sizeCm: 3200, speed: 88, length: 295, bodyRatio: 0.52, boss: true, glows: true, color: Color(0xFF1A237E), belly: Color(0xFF00E5FF)),
  Species(id: 'boss_hydrus_ab', name: Tr('Hydrus, serpent d\'eau', 'Hydrus, Water Serpent'), minDepth: 3450, maxDepth: 3450, world: 3, rarity: Rarity.legendaire, value: 190000000, xp: 140000, sizeCm: 4000, speed: 102, length: 305, bodyRatio: 0.42, boss: true, glows: true, color: Color(0xFF311B92), belly: Color(0xFFFF80AB)),
  Species(id: 'boss_ouroboros_ab', name: Tr('Ouroboros, serpent du temps', 'Ouroboros, Serpent of Time'), minDepth: 3850, maxDepth: 3850, world: 3, rarity: Rarity.legendaire, value: 200000000, xp: 180000, sizeCm: 5200, speed: 98, length: 330, bodyRatio: 0.48, boss: true, glows: true, color: Color(0xFF0D0628), belly: Color(0xFFFFD600)),
];

/// Le boss errant : le requin squelette, dans tous les mondes. Il n'est pas dans [allSpecies] : il n'attend à aucune
/// profondeur et n'entre pas dans l'échelle des boss. Il a sa fiche au bestiaire (à part) et sa place à
/// l'aquarium. En plongée, son or et son XP sont ceux d'un boss déjà vaincu du monde ([skeletonLike]).
const String skeletonId = 'boss_squelette';
const Species skeletonBoss = Species(
    id: skeletonId, name: Tr('Requin squelette', 'Skeleton Shark'), minDepth: 0, maxDepth: 0, rarity: Rarity.legendaire,
    value: 7500, xp: 1500, sizeCm: 2400, speed: 80, length: 320, bodyRatio: 0.37, boss: true, glows: true,
    color: Color(0xFFE6DCC0), belly: Color(0xFF565C66));

Species skeletonLike(Species other) => Species(
    id: skeletonId, name: const Tr('Requin squelette', 'Skeleton Shark'), minDepth: 0, maxDepth: 0, rarity: Rarity.legendaire,
    value: other.value, xp: other.xp, sizeCm: 2400, speed: 80, length: 320, bodyRatio: 0.37, boss: true, glows: true,
    color: const Color(0xFFE6DCC0), belly: const Color(0xFF565C66));

final Map<String, Species> _byId = {for (final s in allSpecies.reversed) s.id: s, skeletonId: skeletonBoss};
Species speciesById(String id) => _byId[id] ?? (throw StateError('species $id'));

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
  'trilobite': 'lent',
  'pikaia': 'nerveux',
  'sacabambaspis': 'simple',
  'opabinia': 'feinte',
  'ammonite': 'lent',
  'dipterus': 'simple',
  'bothriolepis': 'saccades',
  'eurypteride': 'feinte',
  'cladoselache': 'nerveux',
  'stethacanthus': 'saccades',
  'xiphactinus': 'feinte',
  'leedsichthys': 'lent',
  'ichtyosaure': 'nerveux',
  'plesiosaure': 'lent',
  'onchopristis': 'saccades',
  'belemnite': 'nerveux',
  'edestus': 'saccades',
  'basilosaurus': 'lent',
  'tanystropheus': 'feinte',
  'elasmosaure': 'lent',
  'livyatan': 'saccades',
  'shonisaurus': 'nerveux',
  'ammonite_geante': 'lent',
  'gobie_soufre': 'nerveux',
  'crevette_braise': 'nerveux',
  'blennie_cendre': 'simple',
  'hippocampe_pyro': 'lent',
  'perche_basalte': 'simple',
  'crabe_fumeur': 'lent',
  'poisson_scorie': 'saccades',
  'rascasse_braise': 'feinte',
  'anguille_vapeur': 'nerveux',
  'ver_pompei': 'lent',
  'raie_obsidienne': 'feinte',
  'meduse_lanterne_feu': 'lent',
  'carpe_orichalque': 'simple',
  'nautile_cuivre': 'lent',
  'murene_solaire': 'saccades',
  'tortue_forge': 'lent',
  'barracuda_lave': 'nerveux',
  'requin_charbon': 'saccades',
  'baudroie_fournaise': 'feinte',
  'salamandre_abyssale': 'feinte',
  'dragonnet_magma': 'nerveux',
  'pieuvre_basalte': 'lent',
  'serpent_soufre': 'saccades',
  'vairon_etoile': 'nerveux',
  'anchois_aurore': 'nerveux',
  'papillon_lune': 'simple',
  'hippocampe_comete': 'lent',
  'exocet_meteore': 'nerveux',
  'crabe_cratere': 'lent',
  'etoile_filante': 'saccades',
  'poisson_saturne': 'simple',
  'meduse_nebuleuse': 'lent',
  'calmar_prisme': 'saccades',
  'raie_voile': 'lent',
  'ange_astral': 'feinte',
  'carpe_zodiaque': 'simple',
  'espadon_lyre': 'saccades',
  'murene_voie_lactee': 'feinte',
  'tortue_astrolabe': 'lent',
  'requin_croissant': 'saccades',
  'pieuvre_ombre': 'feinte',
  'narval_eclipse': 'saccades',
  'manta_solstice': 'lent',
  'anguille_vortex': 'nerveux',
  'nautile_temps': 'lent',
  'dragon_pulsar': 'feinte',
};

/// Les boss de la mer, du moins profond au plus profond.
final List<Species> bossLadder = bossLadderOf(0);

/// Les boss d'un monde, du moins profond au plus profond.
List<Species> bossLadderOf(int world) =>
    allSpecies.where((s) => s.boss && s.world == world).toList()..sort((a, b) => a.minDepth.compareTo(b.minDepth));

/// Espèces d'un monde (hors boss).
List<Species> speciesOfWorld(int world) => allSpecies.where((s) => !s.boss && s.world == world).toList();

/// --- Mécaniques de la mer préhistorique ---

/// Prédateurs en colère : dès qu'ils voient l'hameçon, ils foncent dessus pour manger une prise.
const Set<String> angrySpecies = {'cladoselache', 'stethacanthus', 'xiphactinus', 'onchopristis', 'edestus', 'livyatan'};

/// Carapacés : il faut percer leur coquille (harpon d'os) avant de pouvoir les accrocher.
const Set<String> armoredSpecies = {'trilobite', 'bothriolepis', 'ammonite', 'ammonite_geante'};

/// Rentrent dans leur coquille quand l'hameçon arrive par devant (les tentacules sont à droite du dessin).
const Set<String> shellSpecies = {'ammonite', 'ammonite_geante'};

/// --- Mécaniques des mers volcaniques (Monde 3) ---
const Set<String> emberSpecies = {'crevette_braise', 'rascasse_braise', 'anguille_vapeur', 'barracuda_lave', 'dragonnet_magma'};
const Set<String> obsidianSpecies = {'raie_obsidienne', 'requin_charbon', 'tortue_forge', 'salamandre_abyssale'};

/// --- Mécaniques de la mer astrale (Monde 4) ---
const Set<String> phaseSpecies = {'ange_astral', 'calmar_prisme', 'pieuvre_ombre', 'dragon_pulsar'};
const Set<String> constellationSpecies = {'carpe_zodiaque', 'espadon_lyre', 'murene_voie_lactee', 'etoile_filante'};

/// Espèces qui peuvent porter un cocon (une « bulle ») : s'il éclot, le poisson gagne une variante ou une mutation.
const Set<String> bubbleSpecies = {
  'trilobite', 'pikaia', 'sacabambaspis', 'dipterus', 'bothriolepis', 'cladoselache', 'stethacanthus', 'belemnite',
  'ichtyosaure', 'plesiosaure', 'edestus', 'basilosaurus', 'tanystropheus', 'livyatan', 'shonisaurus',
};

/// Le géant plateforme : il porte de petits poissons sur son dos.
const String platformSpecies = 'leedsichthys';

/// Rang d'un boss dans son monde, du moins profond (0) au plus profond (15).
final Map<String, int> _bossRanks = {
  for (var w = 0; w < 4; w++)
    for (final (i, b) in bossLadderOf(w).indexed) b.id: i,
};
int bossRank(Species s) => _bossRanks[s.id] ?? 0;

/// Palier d'un boss dans son monde, de 0 (premiers combats) à 4 (les abysses les plus profonds) :
/// un palier = une mécanique de combat, et chaque boss y ajoute sa surprise.
int bossTier(Species s) => switch (bossRank(s)) {
      <= 1 => 0,
      2 => s.world == 0 ? 1 : 0,
      <= 6 => 1,
      <= 9 => 2,
      <= 12 => 3,
      _ => 4,
    };

/// Profondeur à partir de laquelle un poisson compte comme « sous » chaque boss, pour le prix de ses variantes.
const _bossShare = [80, 200, 300, 400, 500, 600, 700, 900, 1400, 1900, 2200, 2500, 2800, 3100, 3500, 3900];

/// Le dernier boss qu'on croise au-dessus d'une espèce (le premier pour les eaux de surface).
Species bossAbove(Species s) {
  final ladder = bossLadderOf(s.world);
  if (s.boss) return s;
  final i = _bossShare.lastIndexWhere((d) => d <= s.minDepth);
  return ladder[max(0, i)];
}
