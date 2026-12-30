import 'dart:math';

import '../lang.dart';
import 'cards.dart';
import 'fleet.dart';
import 'zones.dart';

const Set<int> _first = {0}, _second = {1}, _third = {2}, _fourth = {3}, _all = {0, 1, 2, 3}, _allWithPit = {0, 1, 2, 3, 4};

/// Améliorations de la canne, achetées en or. Équilibrage centralisé ici.
enum Upgrade {
  // Ordre de déblocage voulu par Romain : plomb, puis poumons (pour atteindre vite le premier boss), puis le reste.
  // Plomb et poumons, les plus utiles, coûtent le plus cher et grimpent le plus vite.
  poumons(Tr('Poumons', 'Lungs'), Tr('Retiens ton souffle plus longtemps pour plonger plus loin', 'Hold your breath longer to dive deeper'), 90, maxLevel: 25, unlockLevel: 3, growth: 1.44, worlds: _allWithPit),
  plomb(Tr('Plomb', 'Sinker'), Tr('L\'hameçon descend plus vite (plafonné pour garder du contrôle)', 'The hook goes down faster (capped so you stay in control)'), 70, maxLevel: 25, unlockLevel: 2, growth: 1.44, worlds: _allWithPit),

  /// Retirée (Romain : un gros hameçon accroche tout et empêche de descendre). Gardée pour les sauvegardes.
  hamecon(Tr('Hameçon', 'Hook'), Tr('Retirée', 'Removed'), 35, maxLevel: 0, unlockLevel: 9999),
  criee(Tr('Criée', 'Fish market'), Tr('Les poissons se vendent plus cher', 'Your fish sell for more'), 110, maxLevel: 30, unlockLevel: 9, growth: 1.40, worlds: _allWithPit),
  ferrage(Tr('Ferrage', 'Reeling'), Tr('Agrandit la zone verte du mini-jeu de ferrage', 'Widens the green zone of the reeling mini-game'), 40, maxLevel: 15, unlockLevel: 3, growth: 1.36),
  lanterne(Tr('Lanterne', 'Lantern'), Tr('Plus de lumière autour de l\'hameçon dans le noir', 'More light around the hook in the dark'), 60, maxLevel: 15, unlockLevel: 7, growth: 1.36, worlds: _allWithPit),
  moulinet(Tr('Moulinet', 'Reel'), Tr('L\'hameçon suit ton doigt plus vite', 'The hook follows your finger faster'), 35, maxLevel: 15, unlockLevel: 5, growth: 1.36, worlds: _allWithPit),

  /// Amélioration rare : 5 niveaux de base + surcharge possible.
  esquive(Tr('Esquive', 'Dodge'), Tr('Augmente le bonus et le plafond par poisson frôlé sans le toucher', 'Raises the bonus and the cap for each fish grazed without touching it'), 600, maxLevel: 5, unlockLevel: 14, growth: 3.2, worlds: _allWithPit),

  /// Ouvre la fosse (sous 1200 m). Proposée seulement après la première ascension, dans tous les mondes.
  coque(Tr('Coque renforcée', 'Reinforced hull'), Tr('Résiste à la pression : ouvre la fosse, sous 1200 m', 'Withstands pressure: opens the trench, below 1200 m'), 25000, maxLevel: 1, unlockLevel: 11, worlds: _allWithPit),

  // Améliorations transversales, disponibles dans tous les mondes.
  epuisette(Tr('Épuisette', 'Landing net'), Tr('Chance de garder un poisson quand le combat final rate', 'Chance to keep a fish when you lose the final fight'), 500, maxLevel: 10, unlockLevel: 12, growth: 1.5, worlds: _all),
  flotteur(Tr('Flotteur', 'Float'), Tr('Plus d\'XP à chaque plongée', 'More XP on every dive'), 300, maxLevel: 20, unlockLevel: 13, growth: 1.35, worlds: _allWithPit),
  grattoir(Tr('Grattoir', 'Scraper'), Tr('Plus d\'écailles par poisson', 'More scales per fish'), 400, maxLevel: 20, unlockLevel: 16, growth: 1.35, worlds: _allWithPit),
  combinaison(Tr('Combinaison', 'Wetsuit'), Tr('Les chocs coûtent moins d\'air', 'Hits cost less air'), 700, maxLevel: 10, unlockLevel: 18, growth: 1.45, worlds: _all),
  cuillere(Tr('Cuillère scintillante', 'Shimmering lure'), Tr('Les variantes (argentées, dorées…) sortent plus souvent', 'Variants (silver, golden…) show up more often'), 1500, maxLevel: 10, unlockLevel: 20, growth: 1.6, worlds: _allWithPit),
  boiteAppats(Tr('Boîte à appâts', 'Tackle box'), Tr('Un appât acheté dure une plongée de plus par niveau', 'Each bait you buy lasts one more dive per level'), 2000, maxLevel: 10, unlockLevel: 10, growth: 2.6, worlds: _allWithPit),

  // --- Canne en os de la mer préhistorique (Monde 2) ---
  discretion(Tr('Discrétion', 'Stealth'), Tr('Rétrécit la zone verte du ferrage : le poisson qui te chasse a plus de mal à y entrer', 'Shrinks the green zone when reeling: a fish that hunts you has a harder time getting in'), 8000,
      maxLevel: 20, unlockLevel: 3, growth: 1.50, worlds: _second),
  harponOs(Tr('Harpon d\'os', 'Bone harpoon'), Tr('Perce la coquille des carapacés plus vite et augmente leur or et XP', 'Breaks armored fish shells faster and raises their gold and XP'), 25000,
      maxLevel: 5, unlockLevel: 4, growth: 4.5, worlds: {1, 4}),
  cage(Tr('Cage à prises', 'Catch cage'), Tr('Chance de ne perdre ni air ni Élan quand un prédateur mord', 'Chance to lose no air or Momentum when a predator bites'), 15000,
      maxLevel: 15, unlockLevel: 8, growth: 1.60, worlds: _second),

  // --- Canne d'obsidienne des mers volcaniques (Monde 3) ---
  refroidisseur(Tr('Pare-lave', 'Lava Guard'), Tr('Tu perds moins d\'air quand la lave te touche', 'You lose less air when lava touches you'), 40000,
      maxLevel: 15, unlockLevel: 3, growth: 1.50, worlds: _third),
  trempeDoree(Tr('Trempe dorée', 'Golden quenching'), Tr('Un poisson pris sans rater une seule trempe vaut plus d\'or', 'A fish caught without a single missed quench is worth more gold'), 60000,
      maxLevel: 15, unlockLevel: 6, growth: 1.55, worlds: {2, 4}),
  pinceThermique(Tr('Pince thermique', 'Thermal tongs'), Tr('À la forge, la zone dorée est plus large', 'At the forge, the golden zone is wider'), 50000,
      maxLevel: 15, unlockLevel: 9, growth: 1.50, worlds: _third),

  // --- Canne stellaire de la mer astrale (Monde 4) ---
  ancreGravite(Tr('Ancre gravitationnelle', 'Gravity anchor'), Tr('Stabilise l\'hameçon dans les puits de gravité et trous noirs', 'Steadies the hook in gravity wells and black holes'), 120000,
      maxLevel: 15, unlockLevel: 3, growth: 1.55, worlds: _fourth),
  prismeAstral(Tr('Prisme astral', 'Astral prism'), Tr('Les éclipses durent plus longtemps : un poisson accroché dans le noir vaut le double', 'Eclipses last longer: a fish hooked in the dark is worth double'), 150000,
      maxLevel: 15, unlockLevel: 6, growth: 1.55, worlds: {3, 4}),
  filConstellation(Tr('Fil de constellation', 'Constellation thread'), Tr('Donne plus de temps pour relier les étoiles au ferrage', 'Gives you more time to link the stars when reeling'), 130000,
      maxLevel: 15, unlockLevel: 9, growth: 1.55, worlds: _fourth),

  // --- Abysse (2000–4000 m), disponible dans tous les mondes ---
  scaphandre(Tr('Scaphandre abyssal', 'Abyssal diving suit'), Tr('Réduit la perte d\'air due à la pression sous 2000 m', 'Reduces air loss from pressure below 2000 m'), 500000,
      maxLevel: 15, unlockLevel: 15, growth: 1.55, worlds: _allWithPit),

  /// La vitesse normale ne bouge pas : seules les accélérations emmènent plus loin.
  hydrodynamisme(Tr('Hydrodynamisme', 'Hydrodynamics'), Tr('Le plongeon et les accélérations t\'emmènent plus loin', 'Plunges and speed boosts take you further'), 900,
      maxLevel: 15, unlockLevel: 8, growth: 1.48, worlds: _allWithPit);

  const Upgrade(this._label, this._description, this.baseCost,
      {required this.maxLevel, required this.unlockLevel, this.growth = 1.32, this.worlds = _first});

  /// Plafond sûr pour les entiers 64 bits (XP, écailles, perles).
  static const int maxSafeInt = 9000000000000000000;

  /// Plafond sûr pour l'or en flottant double (bien sous double.maxFinite ~1,8e308).
  static const double maxSafeGold = 1e300;
  static double clampGold(double raw) => !raw.isFinite || raw <= 0 ? 0 : (raw >= maxSafeGold ? maxSafeGold : raw);

  /// Mondes où l'amélioration fait partie de la canne (chaque monde a sa canne).
  final Set<int> worlds;

  /// Hausse du prix à chaque niveau.
  final double growth;

  final Tr _label;
  String get label => _label.text;
  final Tr _description;
  String get description => _description.text;
  final int baseCost;
  final int maxLevel;

  /// Peut recevoir des niveaux de surcharge infinis une fois le max atteint.
  bool get canOvercharge => maxLevel > 1;

  /// Dernier niveau qui change vraiment l'effet (null : pas de plafond). Au-delà, chaque niveau donne
  /// un petit bonus d'or : aucun niveau acheté n'est perdu.
  int? get lastUseful => switch (this) {
        ferrage => 25,
        epuisette => 30,
        combinaison => 21,
        discretion => 20,
        cage => 15,
        refroidisseur => 16,
        pinceThermique => 11,
        ancreGravite => 14,
        scaphandre => 15,
        _ => null,
      };

  /// Bonus d'or (en part) des niveaux achetés au-delà du plafond de l'effet.
  static const overflowGold = 0.03;
  double overflowAt(int level) => lastUseful == null ? 0 : overflowGold * max(0, level - lastUseful!);

  /// Niveau du joueur à partir duquel l'amélioration apparaît dans la boutique.
  final int unlockLevel;

  /// Le tout premier plomb coûte 1 or : la première amélioration est toujours à portée.
  /// Au-delà de maxLevel, la surcharge coûte de plus en plus cher (×2,1 par niveau).
  double costAt(int level) {
    if (this == Upgrade.plomb && level == 0) return 1;
    final raw = level < maxLevel
        ? baseCost * pow(growth, level)
        : baseCost * pow(growth, maxLevel) * pow(2.1, level - maxLevel);
    if (!raw.isFinite || raw >= maxSafeGold) return maxSafeGold;
    return raw.roundToDouble();
  }

  /// Ancienne formule de prix, pour rembourser l'hameçon retiré.
  int legacyCostAt(int level) => (baseCost * pow(1.55, level)).round();

  /// Texte de l'effet au niveau donné, pour l'afficher dans la boutique.
  String effectAt(int level) => '${effectValue(level)}$effectUnit';

  /// Effet chiffré, sans son unité (l'écran Améliorer écrit « avant → après unité »).
  String effectValue(int level) {
    final over = overflowAt(level);
    if (over > 0) return tr('${_effectValue(lastUseful!)} et +${(over * 100).round()} % d\'or', '${_effectValue(lastUseful!)} and +${(over * 100).round()}% gold');
    return _effectValue(level);
  }

  String _effectValue(int level) {
    final s = DiveStats.fromLevels({this: level});
    switch (this) {
      case Upgrade.poumons:
        return s.diveTime.toStringAsFixed(0);
      case Upgrade.plomb:
        return s.descentSpeed.toStringAsFixed(1).dec;
      case Upgrade.moulinet:
        return '${(s.follow * 10).round()}$pct';
      case Upgrade.lanterne:
        return '${s.lightRadius.round()}';
      case Upgrade.ferrage:
        return '${(s.reelZone * 100).round()}$pct';
      case Upgrade.hamecon:
        return '${s.mouthRadius.round()}';
      case Upgrade.esquive:
        return tr('+${(s.dodgeStep * 100).round()} % (max ×${s.dodgeCap.toStringAsFixed(1).dec})', '+${(s.dodgeStep * 100).round()}% (max ×${s.dodgeCap.toStringAsFixed(1)})');
      case Upgrade.criee:
        return '×${s.sellMultiplier.toStringAsFixed(2).dec}';
      case Upgrade.coque:
        return level > 0 ? tr('Fosse ouverte', 'Trench open') : tr('Fosse fermée', 'Trench closed');
      case Upgrade.epuisette:
        return '${(min(60, 2 * level))}$pct';
      case Upgrade.flotteur:
        return '+${4 * level}$pct';
      case Upgrade.grattoir:
        return '+${5 * level}$pct';
      case Upgrade.combinaison:
        return '-${min(65, 3 * level)}$pct';
      case Upgrade.cuillere:
        return '+${6 * level}$pct';
      case Upgrade.boiteAppats:
        return '${1 + level}';
      case Upgrade.discretion:
        return '${(DiveStats.prehistoricZone(level) * 100).round()}$pct';
      case Upgrade.harponOs:
        return level == 0 ? tr('4 coups', '4 hits') : tr('${max(1, 4 - level)} coup${4 - level > 1 ? 's' : ''}${level >= 4 ? ' (+${20 * (level - 3)} %)' : ''}', '${max(1, 4 - level)} hit${4 - level > 1 ? 's' : ''}${level >= 4 ? ' (+${20 * (level - 3)}%)' : ''}');
      case Upgrade.cage:
        return '${(DiveStats.cageChanceAt(level) * 100).round()}$pct';
      case Upgrade.refroidisseur:
        return tr('-${min(65, 4 * level)} % d\'air perdu à la lave', '-${min(65, 4 * level)}% air lost to lava');
      case Upgrade.trempeDoree:
        return tr('+${(30 + 6 * level)} % or', '+${(30 + 6 * level)}% gold');
      case Upgrade.pinceThermique:
        return tr('+${3 * level} % zone', '+${3 * level}% zone');
      case Upgrade.ancreGravite:
        return tr('-${min(70, 5 * level)} % dérive', '-${min(70, 5 * level)}% drift');
      case Upgrade.prismeAstral:
        return tr('+${5 * level} % durée', '+${5 * level}% duration');
      case Upgrade.filConstellation:
        return '+${(0.35 * level).toStringAsFixed(1).dec} s';
      case Upgrade.hydrodynamisme:
        return '+${4 * level}$pct';
      case Upgrade.scaphandre:
        return tr('-${min(60, 4 * level)} % pression', '-${min(60, 4 * level)}% pressure');
    }
  }

  /// Unité, écrite une seule fois à la fin.
  String get effectUnit => switch (this) {
        Upgrade.poumons => ' s',
        Upgrade.plomb => ' m/s',
        Upgrade.lanterne || Upgrade.hamecon => ' px',
        Upgrade.esquive => tr(' par poisson', ' per fish'),
        Upgrade.flotteur => tr(' d\'XP', ' XP'),
        Upgrade.grattoir => tr(' d\'écailles', ' scales'),
        Upgrade.combinaison => tr(' par choc', ' per hit'),
        Upgrade.cuillere => tr(' de variantes', ' variants'),
        Upgrade.boiteAppats => tr(' plongées par appât', ' dives per bait'),
        Upgrade.cage => tr(' de résister', ' to resist'),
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
    this.dodgeCap = 3.0,
    this.world = 0,
    this.shellHits = 4,
    this.cageChance = 0,
    this.heatResist = 0,
    this.temperBonus = 0.30,
    this.thermalZone = 0.24,
    this.gravityControl = 0,
    this.astralWindow = 1.0,
    this.constellationTime = 4.5,
    this.pressureResist = 0,
    this.leadOvercharge = 0,
    this.abyssOpen = false,
    this.startDepth = 0,
    this.helpBoss,
    this.gameSpeed = 1,
    this.curses = const {},
    this.apexMode = false,
    this.bossSpeedMult = 1.0,
    this.pitMode = false,
    this.gauntlet = false,
    this.apexBossesBeaten = const {},
    this.mascot,
    this.mascotLevel = 0,
    this.shellLootMult = 1.0,
    this.wandererId,
    this.wandererDepth = 0,
    this.weekly = false,
    this.hydro = 0,
  });
  /// Boss « Extrême » de La fosse infinie : à poil. Aucune carte, et aucune amélioration qui facilite le combat.
  /// Modifie [cards] : à n'appeler que sur une canne préparée pour cette plongée.
  DiveStats bare() {
    cards
      ..powers = const []
      ..secondChances = 0
      ..secondChance = false
      ..forgeZone = 0
      ..gravityGuard = 0
      ..starTime = 0
      ..bossEase = 1
      ..bossHurt = 1
      ..miniGameSpeed = 1
      ..combatGain = 0
      ..combatGuard = 0
      ..combatDrain = 0
      ..combatSlow = 0
      ..combatChances = 0;
    return copyWith(thermalZone: 0.24, gravityControl: 0, astralWindow: 1.0, constellationTime: 4.5);
  }

  /// Mêmes caractéristiques, avec quelques valeurs changées. Seul endroit où tout est recopié.
  DiveStats copyWith({
    double? diveTime,
    double? descentSpeed,
    double? follow,
    double? lightRadius,
    double? reelZone,
    double? mouthRadius,
    double? sellMultiplier,
    bool? hull,
    CardEffects? cards,
    double? dodgeStep,
    double? dodgeCap,
    int? world,
    int? shellHits,
    double? cageChance,
    double? heatResist,
    double? temperBonus,
    double? thermalZone,
    double? gravityControl,
    double? astralWindow,
    double? constellationTime,
    double? pressureResist,
    int? leadOvercharge,
    bool? abyssOpen,
    double? startDepth,
    String? helpBoss,
    double? gameSpeed,
    Set<String>? curses,
    bool? apexMode,
    double? bossSpeedMult,
    bool? pitMode,
    bool? gauntlet,
    Set<String>? apexBossesBeaten,
    String? mascot,
    int? mascotLevel,
    double? shellLootMult,
    String? wandererId,
    double? wandererDepth,
    bool? weekly,
    double? hydro,
  }) =>
      DiveStats(
        diveTime: diveTime ?? this.diveTime,
        descentSpeed: descentSpeed ?? this.descentSpeed,
        follow: follow ?? this.follow,
        lightRadius: lightRadius ?? this.lightRadius,
        reelZone: reelZone ?? this.reelZone,
        mouthRadius: mouthRadius ?? this.mouthRadius,
        sellMultiplier: sellMultiplier ?? this.sellMultiplier,
        hull: hull ?? this.hull,
        cards: cards ?? this.cards,
        dodgeStep: dodgeStep ?? this.dodgeStep,
        dodgeCap: dodgeCap ?? this.dodgeCap,
        world: world ?? this.world,
        shellHits: shellHits ?? this.shellHits,
        cageChance: cageChance ?? this.cageChance,
        heatResist: heatResist ?? this.heatResist,
        temperBonus: temperBonus ?? this.temperBonus,
        thermalZone: thermalZone ?? this.thermalZone,
        gravityControl: gravityControl ?? this.gravityControl,
        astralWindow: astralWindow ?? this.astralWindow,
        constellationTime: constellationTime ?? this.constellationTime,
        pressureResist: pressureResist ?? this.pressureResist,
        leadOvercharge: leadOvercharge ?? this.leadOvercharge,
        abyssOpen: abyssOpen ?? this.abyssOpen,
        startDepth: startDepth ?? this.startDepth,
        helpBoss: helpBoss ?? this.helpBoss,
        gameSpeed: gameSpeed ?? this.gameSpeed,
        curses: curses ?? this.curses,
        apexMode: apexMode ?? this.apexMode,
        bossSpeedMult: bossSpeedMult ?? this.bossSpeedMult,
        pitMode: pitMode ?? this.pitMode,
        gauntlet: gauntlet ?? this.gauntlet,
        apexBossesBeaten: apexBossesBeaten ?? this.apexBossesBeaten,
        mascot: mascot ?? this.mascot,
        mascotLevel: mascotLevel ?? this.mascotLevel,
        shellLootMult: shellLootMult ?? this.shellLootMult,
        wandererId: wandererId ?? this.wandererId,
        wandererDepth: wandererDepth ?? this.wandererDepth,
        weekly: weekly ?? this.weekly,
        hydro: hydro ?? this.hydro,
      );


  /// Monde de la plongée (0 mer, 1 préhistoire, 2 volcanique, 3 astrale).
  final int world;

  /// Coups pour percer la coquille d'un carapacé (harpon d'os), et chance de garder sa prise face à un prédateur.
  final int shellHits;
  final double cageChance;
  final double shellLootMult;

  /// Boss errant de la plongée (identifiant et profondeur), et plongée de la semaine (canne prêtée, rien n'est vendu).
  final String? wandererId;
  final double wandererDepth;
  final bool weekly;

  /// Hydrodynamisme : part de distance en plus sur les accélérations.
  final double hydro;

  /// Bonus spécifiques Monde 3 (Volcanique) et Monde 4 (Astral).
  final double heatResist;
  final double temperBonus;
  final double thermalZone;
  final double gravityControl;
  final double astralWindow;
  final double constellationTime;

  /// Résistance à la pression abyssale (0..0.60), surcharges de Plomb (> niv. 25), et accès 2000–4000 m.
  final double pressureResist;
  final int leadOvercharge;
  final bool abyssOpen;

  /// Multiplicateur de perte d'air sous 2000 m : ×3 dès l'entrée, progressif jusqu'à ×9 à 4000 m.
  static double abyssPressureMult(double depth, double pressureResist) {
    if (depth < abyssDepth) return 1.0;
    final raw = min(9.0, 3.0 + (depth - abyssDepth) / (4000 - abyssDepth) * 6.0);
    return 1.0 + (raw - 1.0) * (1.0 - pressureResist.clamp(0.0, 0.75));
  }

  /// Départ en profondeur (0 m = désactivé).
  final double startDepth;

  /// Appel à l'aide : la plongée file droit sur ce boss, sans autre poisson.
  final String? helpBoss;

  /// Vitesse de toute la plongée, combats compris (défi « Pleine vitesse »).
  final double gameSpeed;

  /// Malédictions actives, mode Boss Apex et mascotte.
  final Set<String> curses;
  final bool apexMode;
  /// Accélération des boss au-delà d'Apex dans La fosse infinie (mode Extrême dès le palier 9).
  final double bossSpeedMult;
  /// Vrai pendant une traversée de La fosse infinie (légendaires actifs et Plomb ×3).
  final bool pitMode;
  /// Vrai pendant un Défilé des boss (pas de portail or, remontée rapide).
  final bool gauntlet;
  final Set<String> apexBossesBeaten;
  final String? mascot;
  final int mascotLevel;

  /// Zone de ferrage inversé : plus elle est petite, plus c'est facile (amélioration Discrétion).
  static double prehistoricZone(int level) => max(0.10, 0.34 - 0.012 * level);
  static double cageChanceAt(int level) => min(0.75, 0.05 * level);

  /// Bonus de butin gagné par poisson frôlé sans le toucher, et plafond par plongée.
  final double dodgeStep;
  final double dodgeCap;

  /// Plafond strict de vitesse de descente (demande joueur : 14–16 m/s max).
  static const double maxDescentSpeed = 15.5;

  /// Air d'une plongée au niveau [level] de Poumons, sans les cartes : 7 s par niveau jusqu'au 10, puis 5 s.
  static double lungAir(int level) => 18.0 + 5.0 * level + 2.0 * min(level, 10);

  /// Vitesse de descente au niveau [level] de Plomb, sans les cartes ni le plafond : 0,55 m/s par niveau jusqu'au 15,
  /// puis 0,33. Jamais moins que 0,44 m/s par niveau (les surcharges au-delà du 30).
  static double sinkerSpeed(int level) =>
      max(4.0 + 0.55 * min(level, 15) + 0.33 * max(0, level - 15), 4.0 + 0.44 * level);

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
    c.netChance = min(0.60, c.netChance + 0.02 * l(Upgrade.epuisette));
    c.xpMult *= 1 + 0.04 * l(Upgrade.flotteur);
    c.scaleMult *= 1 + 0.05 * l(Upgrade.grattoir);
    c.hitCost *= max(0.35, 1 - 0.03 * l(Upgrade.combinaison));
    c.variantLuck *= 1 + 0.06 * l(Upgrade.cuillere);
    // Multiplicateurs par monde : progression lissée pour éviter l'inflation incontrôlée.
    switch (world) {
      case 1:
        c.sellMult *= 1.5;
        c.scaleMult *= 2.5;
        c.chestGoldMult *= 2;
      case 2:
        c.sellMult *= 3.6;
        c.scaleMult *= 4.8;
        c.chestGoldMult *= 3;
      case 3:
        c.sellMult *= 7.2;
        c.scaleMult *= 7.2;
        c.chestGoldMult *= 4;
    }
    // Niveaux achetés au-delà d'un effet plafonné : un peu d'or en plus.
    for (final u in Upgrade.values) {
      final over = u.worlds.contains(world) ? u.overflowAt(l(u)) : 0.0;
      if (over > 0) c.sellMult *= 1 + over;
    }
    if (world == 3) {
      c.variantLuck *= 1 + c.cosmosGold;
      c.sellMult *= 1 + c.cosmosGold;
    }
    final harponLv = l(Upgrade.harponOs);
    return DiveStats(
      hydro: 0.04 * l(Upgrade.hydrodynamisme),
      diveTime: lungAir(l(Upgrade.poumons)) + c.extraDiveTime,
      descentSpeed: min(maxDescentSpeed, sinkerSpeed(l(Upgrade.plomb)) * c.descentMult),
      follow: 5.0 + 1.1 * l(Upgrade.moulinet),
      lightRadius: (170.0 + 28 * l(Upgrade.lanterne)) * c.lightMult,
      reelZone: world == 1
          ? max(0.10, prehistoricZone(l(Upgrade.discretion)) - c.reelZoneBonus * 0.5)
          : min(0.80, 0.24 + 0.022 * l(Upgrade.ferrage) + c.reelZoneBonus),
      mouthRadius: 13.0,
      dodgeStep: 0.05 + 0.01 * l(Upgrade.esquive) + c.dodgeBonus,
      dodgeCap: 3.0 + 0.6 * l(Upgrade.esquive),
      sellMultiplier: (1.0 + 0.12 * l(Upgrade.criee)) * c.sellMult,
      hull: l(Upgrade.coque) > 0,
      cards: c,
      world: world,
      shellHits: max(1, 4 - harponLv),
      shellLootMult: harponLv >= 4 ? 1.0 + 0.2 * (harponLv - 3) : 1.0,
      cageChance: cageChanceAt(l(Upgrade.cage)),
      heatResist: 1 - (1 - min(0.65, 0.04 * l(Upgrade.refroidisseur))) * (1 - c.lavaGuard),
      temperBonus: 0.30 + 0.06 * l(Upgrade.trempeDoree) + c.temperGold,
      thermalZone: min(0.55, 0.24 + 0.03 * l(Upgrade.pinceThermique)),
      gravityControl: 1 - (1 - min(0.70, 0.05 * l(Upgrade.ancreGravite))) * (1 - c.gravityGuard),
      astralWindow: 1.0 + 0.05 * l(Upgrade.prismeAstral),
      constellationTime: 4.5 + 0.35 * l(Upgrade.filConstellation),
      pressureResist: min(0.60, 0.04 * l(Upgrade.scaphandre)),
      leadOvercharge: max(0, l(Upgrade.plomb) - Upgrade.plomb.maxLevel),
    );
  }

  /// Effets des cartes possédées (crochets, chances de variante, sonar…).
  final CardEffects cards;

  /// Secondes avant la fin de la plongée.
  final double diveTime;

  /// Mètres par seconde (plafonné à maxDescentSpeed).
  final double descentSpeed;

  /// Vitesse à laquelle l'hameçon rejoint le doigt.
  final double follow;
  final double lightRadius;

  /// Largeur de la zone de ferrage, en part de la barre.
  final double reelZone;

  /// Rayon de la zone qui accroche la bouche, en pixels.
  final double mouthRadius;
  final double sellMultiplier;

  /// Coque renforcée : la fosse est ouverte (sinon, un requin géant avale l'hameçon sous 1200 m).
  final bool hull;
}
