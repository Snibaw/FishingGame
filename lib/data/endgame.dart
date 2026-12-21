import 'dart:math';

import 'species.dart';
import 'variants.dart';

/// --- Aquarium vivant (Ascension 3) : 10 bassins (7-10 pour les espèces ≥ 1000 m), niv. max 15 ---
const int aquariumMaxTanks = 10;
const int aquariumMaxLevel = 15;
const List<int> aquariumUnlockCosts = [
  5000000,
  25000000,
  100000000,
  500000000,
  2000000000,
  10000000000,
  50000000000,
  250000000000,
  1000000000000,
  5000000000000,
];

int aquariumUpgradeCost(int tankIdx, int level) {
  final raw = aquariumUnlockCosts[tankIdx.clamp(0, aquariumMaxTanks - 1)] * 0.5 * pow(2.2, level);
  if (!raw.isFinite || raw >= 9e18) return 9000000000000000000;
  return raw.round();
}

/// Nacre noire demandée pour passer du niveau [level] au suivant dans un bassin (à partir du niv. 10).
int aquariumNacreCost(int tankIdx, int level) {
  if (tankIdx >= 6 && level == 0) return 15 + (tankIdx - 6) * 15;
  if (level < 9) return 0;
  return 10 + (level - 9) * 12;
}

/// Coût d'une décoration d'aquarium (×1,6 par déco, +1 % au bonus par déco).
int aquariumDecorCost(int owned) {
  final raw = 10000000.0 * pow(1.6, owned);
  if (!raw.isFinite || raw >= 9e18) return 9000000000000000000;
  return raw.round();
}

/// Bonus d'or (en %) offert par un poisson exposé dans un bassin.
double aquariumGoldPct(Species? s, Variant v, Mutation m, int level) {
  if (s == null || level <= 0) return 0;
  final base = 2.0 + s.rarity.index * 2.5 + (s.boss ? 6.0 : 0.0);
  final varB = v == Variant.normal ? 1.0 : 1.0 + v.index * 0.45;
  final mutB = m == Mutation.aucune ? 1.0 : 1.35;
  return base * varB * mutB * (1 + 0.35 * (level - 1));
}

/// Bonus de chance de variante (en %) offert par un poisson exposé.
double aquariumVariantPct(Species? s, Variant v, int level) {
  if (s == null || level <= 0) return 0;
  return (1.0 + s.rarity.index * 0.8 + (v == Variant.normal ? 0 : v.index * 1.2)) * (1 + 0.25 * (level - 1));
}

/// --- Leurres forgés (Or + Écailles) ---
/// --- Monuments du Port (permanents, ★1 → ★10) ---
enum Monument {
  phareOr('Phare d\'or', '+15 % de perles, puis +5 % par étoile', 10000000),
  statueKraken('Statue du Kraken', '+1 emplacement de carte (et +1 toutes les 3 ★)', 100000000),
  observatoire('Observatoire marin', '+20 % de variantes, puis +5 % par étoile', 1000000000),
  grandQuai('Grand Quai', '+25 % de production de la flotte, puis +8 % par étoile', 10000000000);

  const Monument(this.label, this.description, this.cost);
  final String label, description;
  final int cost;

  static const int maxStars = 10;

  /// Prix pour passer de [star] à [star]+1 (×6 par étoile).
  int costAt(int star) {
    final raw = cost * pow(6.0, star);
    if (!raw.isFinite || raw >= 9e18) return 9000000000000000000;
    return raw.round();
  }

  /// Nacre noire requise à partir de ★6.
  int nacreAt(int star) => star < 5 ? 0 : (star - 4) * 20;

  /// Texte avec le bonus déjà calculé au niveau [star], puis le gain par étoile restante.
  String descriptionAt(int star) {
    final maxed = star >= maxStars;
    switch (this) {
      case Monument.phareOr:
        if (star <= 0) return '+15 % de perles, puis +5 % / ★';
        final cur = 15 + 5 * (star - 1);
        return maxed ? '+$cur % de perles' : '+$cur % de perles (+5 % / ★)';
      case Monument.statueKraken:
        if (star <= 0) return '+1 emplacement de carte, puis +1 toutes les 3 ★';
        final cur = 1 + (star - 1) ~/ 3;
        final plur = cur > 1 ? 's' : '';
        return maxed ? '+$cur emplacement$plur de carte' : '+$cur emplacement$plur de carte (+1 toutes les 3 ★)';
      case Monument.observatoire:
        if (star <= 0) return '+20 % de variantes, puis +5 % / ★';
        final cur = 20 + 5 * (star - 1);
        return maxed ? '+$cur % de variantes' : '+$cur % de variantes (+5 % / ★)';
      case Monument.grandQuai:
        if (star <= 0) return '+25 % de production de la flotte, puis +8 % / ★';
        final cur = 25 + 8 * (star - 1);
        return maxed ? '+$cur % de production de la flotte' : '+$cur % de production de la flotte (+8 % / ★)';
    }
  }
}

/// Étapes du Bathyscaphe (0 → 4), payées respectivement avec l'or des mondes 1, 2, 3 et 4.
const List<int> bathyscapheGoldCosts = [5000000000, 500000000000, 20000000000000, 500000000000000];
const List<int> bathyscapheScaleCosts = [25000, 150000, 600000, 2000000];
const List<int> bathyscaphePearlCosts = [250, 1000, 3000, 7500];
const List<int> bathyscapheNacreCosts = [0, 40, 120, 280];
const List<int> bathyscapheMinAsc = [15, 20, 25, 30];

/// --- Arbre d'Ascension : Constellations Marines (style radial, 103 nœuds) ---
enum ConstellationSector {
  fortune('Or & Vente', -90, 0xFFFFD54F),
  plongee('Plongée & Air', -30, 0xFF4FC3F7),
  chasse('Chasse & Boss', 30, 0xFFFF7043),
  flotte('Flotte & Port', 90, 0xFF66BB6A),
  tresors('Écailles & Trésors', 150, 0xFFFFCA28),
  collection('Variantes & Cartes', 210, 0xFFBA68C8);

  const ConstellationSector(this.label, this.angleDeg, this.colorValue);
  final String label;
  final double angleDeg;
  final int colorValue;
}

enum ConstellationTier { core, minor, notable, keystone }

class ConstellationNode {
  const ConstellationNode({
    required this.id,
    required this.label,
    required this.description,
    required this.sector,
    required this.tier,
    required this.x,
    required this.y,
    required this.cost,
    required this.neighbors,
    this.goldPct = 0,
    this.xpPct = 0,
    this.scalePct = 0,
    this.nacrePct = 0,
    this.pearlPct = 0,
    this.airSec = 0,
    this.descentPct = 0,
    this.freeHits = 0,
    this.bossLootPct = 0,
    this.bossPearls = 0,
    this.fleetPct = 0,
    this.variantPct = 0,
    this.mutationPct = 0,
    this.extraPowerUses = 0,
    this.cardSlots = 0,
    this.extraChoices = 0,
    this.doubleBait = false,
    this.interWorldFleet = false,
    this.allBoatsNacre = false,
    this.startDepthUnlock = 0,
    this.startDepthUnlocks = const [],
  });

  final String id;
  final String label;
  final String description;
  final ConstellationSector sector;
  final ConstellationTier tier;
  final double x;
  final double y;
  final int cost;
  final List<String> neighbors;

  final double goldPct;
  final double xpPct;
  final double scalePct;
  final double nacrePct;
  final double pearlPct;
  final double airSec;
  final double descentPct;
  final int freeHits;
  final double bossLootPct;
  final int bossPearls;
  final double fleetPct;
  final double variantPct;
  final double mutationPct;
  final int extraPowerUses;
  final int cardSlots;
  final int extraChoices;
  final bool doubleBait;
  final bool interWorldFleet;
  final bool allBoatsNacre;
  final double startDepthUnlock;
  final List<double> startDepthUnlocks;

  bool get isCore => tier == ConstellationTier.core;
  bool get isNotable => tier == ConstellationTier.notable;
  bool get isKeystone => tier == ConstellationTier.keystone;

  /// Une ligne lisible par bonus, utilisée dans la carte de détail de l'étoile.
  List<String> get bonusLines {
    String n(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).replaceAll('.', ',');
    final out = <String>[];
    if (goldPct > 0) out.add('+${n(goldPct)} % d\'or de vente');
    if (xpPct > 0) out.add('+${n(xpPct)} % d\'XP');
    if (scalePct > 0) out.add('+${n(scalePct)} % d\'écailles');
    if (nacrePct > 0) out.add('+${n(nacrePct)} % de nacre noir');
    if (pearlPct > 0) out.add('+${n(pearlPct)} % de perles');
    if (airSec > 0) out.add('+${n(airSec)} s d\'air');
    if (descentPct > 0) out.add('+${n(descentPct)} % de vitesse de descente');
    if (freeHits > 0) out.add('+$freeHits choc${freeHits > 1 ? 's' : ''} ignoré${freeHits > 1 ? 's' : ''}');
    if (bossLootPct > 0) out.add('+${n(bossLootPct)} % de butin des boss');
    if (bossPearls > 0) out.add('+$bossPearls perle${bossPearls > 1 ? 's' : ''} par boss vaincu');
    if (fleetPct > 0) out.add('+${n(fleetPct)} % d\'or de la flotte');
    if (variantPct > 0) out.add('+${n(variantPct)} % de chance de variante');
    if (mutationPct > 0) out.add('+${n(mutationPct)} % de chance de mutation');
    if (extraPowerUses > 0) out.add('+$extraPowerUses utilisation${extraPowerUses > 1 ? 's' : ''} de pouvoir');
    if (cardSlots > 0) out.add('+$cardSlots emplacement${cardSlots > 1 ? 's' : ''} de carte');
    if (extraChoices > 0) out.add('+$extraChoices choix de carte');
    if (doubleBait) out.add('Débloque un 2e emplacement d\'appât actif');
    if (interWorldFleet) out.add('La flotte peut pêcher dans les mondes débloqués');
    if (allBoatsNacre) out.add('Les excursions donnent du nacre noir pour tous les bateaux');
    final depths = <double>[
      if (startDepthUnlock > 0) startDepthUnlock,
      ...startDepthUnlocks,
    ];
    for (final d in depths) {
      out.add('Débloque le départ différé à ${d.round()}\u00A0m');
    }
    return out;
  }
}

class ConstellationBonuses {
  const ConstellationBonuses({
    this.goldPct = 0,
    this.xpPct = 0,
    this.scalePct = 0,
    this.nacrePct = 0,
    this.pearlPct = 0,
    this.airSec = 0,
    this.descentPct = 0,
    this.freeHits = 0,
    this.bossLootPct = 0,
    this.bossPearls = 0,
    this.fleetPct = 0,
    this.variantPct = 0,
    this.mutationPct = 0,
    this.extraPowerUses = 0,
    this.cardSlots = 0,
    this.extraChoices = 0,
    this.doubleBait = false,
    this.interWorldFleet = false,
    this.allBoatsNacre = false,
    this.startDepths = const {},
  });

  final double goldPct;
  final double xpPct;
  final double scalePct;
  final double nacrePct;
  final double pearlPct;
  final double airSec;
  final double descentPct;
  final int freeHits;
  final double bossLootPct;
  final int bossPearls;
  final double fleetPct;
  final double variantPct;
  final double mutationPct;
  final int extraPowerUses;
  final int cardSlots;
  final int extraChoices;
  final bool doubleBait;
  final bool interWorldFleet;
  final bool allBoatsNacre;
  final Set<double> startDepths;

  bool get isEmpty =>
      goldPct == 0 &&
      xpPct == 0 &&
      scalePct == 0 &&
      pearlPct == 0 &&
      airSec == 0 &&
      descentPct == 0 &&
      freeHits == 0 &&
      bossLootPct == 0 &&
      bossPearls == 0 &&
      fleetPct == 0 &&
      variantPct == 0 &&
      mutationPct == 0 &&
      extraPowerUses == 0 &&
      cardSlots == 0 &&
      extraChoices == 0 &&
      !doubleBait &&
      !interWorldFleet &&
      startDepths.isEmpty;
}

ConstellationNode? constellationNodeById(String id) => _constellationById[id];

ConstellationBonuses computeConstellationBonuses(Set<String> unlocked) {
  var gold = 0.0, xp = 0.0, scale = 0.0, nacre = 0.0, pearl = 0.0;
  var air = 0.0, descent = 0.0, bossLoot = 0.0, fleet = 0.0;
  var variant = 0.0, mutation = 0.0;
  var freeHits = 0, bossPearls = 0, extraPower = 0, slots = 0, choices = 0;
  var doubleBait = false, interWorld = false, allBoatsNacre = false;
  final startDepths = <double>{};
  for (final id in unlocked) {
    final n = _constellationById[id];
    if (n == null) continue;
    gold += n.goldPct;
    xp += n.xpPct;
    scale += n.scalePct;
    nacre += n.nacrePct;
    pearl += n.pearlPct;
    air += n.airSec;
    descent += n.descentPct;
    freeHits += n.freeHits;
    bossLoot += n.bossLootPct;
    bossPearls += n.bossPearls;
    fleet += n.fleetPct;
    variant += n.variantPct;
    mutation += n.mutationPct;
    extraPower += n.extraPowerUses;
    slots += n.cardSlots;
    choices += n.extraChoices;
    if (n.doubleBait) doubleBait = true;
    if (n.interWorldFleet) interWorld = true;
    if (n.allBoatsNacre) allBoatsNacre = true;
    if (n.startDepthUnlock > 0) startDepths.add(n.startDepthUnlock);
    if (n.startDepthUnlocks.isNotEmpty) startDepths.addAll(n.startDepthUnlocks);
  }
  return ConstellationBonuses(
    goldPct: gold,
    xpPct: xp,
    scalePct: scale,
    nacrePct: nacre,
    pearlPct: pearl,
    airSec: air,
    descentPct: descent,
    freeHits: freeHits,
    bossLootPct: bossLoot,
    bossPearls: bossPearls,
    fleetPct: fleet,
    variantPct: variant,
    mutationPct: mutation,
    extraPowerUses: extraPower,
    cardSlots: slots,
    extraChoices: choices,
    doubleBait: doubleBait,
    interWorldFleet: interWorld,
    allBoatsNacre: allBoatsNacre,
    startDepths: startDepths,
  );
}

final List<ConstellationNode> constellationTree = _buildConstellationTree();
final Map<String, ConstellationNode> _constellationById = {for (final n in constellationTree) n.id: n};

class _MinorSpec {
  const _MinorSpec(
    this.label,
    this.desc, {
    this.gold = 0,
    this.xp = 0,
    this.scale = 0,
    this.pearl = 0,
    this.air = 0,
    this.descent = 0,
    this.bossLoot = 0,
    this.fleet = 0,
    this.variant = 0,
    this.mutation = 0,
  });
  final String label, desc;
  final double gold, xp, scale, pearl, air, descent, bossLoot, fleet, variant, mutation;
}

class _MajorSpec {
  const _MajorSpec(
    this.label,
    this.desc, {
    this.gold = 0,
    this.xp = 0,
    this.scale = 0,
    this.nacre = 0,
    this.pearl = 0,
    this.air = 0,
    this.descent = 0,
    this.freeHits = 0,
    this.bossLoot = 0,
    this.bossPearls = 0,
    this.fleet = 0,
    this.variant = 0,
    this.mutation = 0,
    this.extraPower = 0,
    this.cardSlots = 0,
    this.extraChoices = 0,
    this.doubleBait = false,
    this.interWorld = false,
    this.allBoatsNacre = false,
    this.startDepthUnlocks = const [],
  });
  final String label, desc;
  final double gold, xp, scale, nacre, pearl, air, descent, bossLoot, fleet, variant, mutation;
  final int freeHits, bossPearls, extraPower, cardSlots, extraChoices;
  final bool doubleBait, interWorld, allBoatsNacre;
  final List<double> startDepthUnlocks;
}

List<ConstellationNode> _buildConstellationTree() {
  // Géométrie polaire par secteur : 32 nœuds × 6 secteurs (tous les 60°) + 1 cœur + 7 nœuds Départs = 200 nœuds.
  const layout = <(double r, double off)>[
    // Anneau intérieur (identique à la v1 : ids s{s}_n0..n16 conservés)
    (95, 0), // 0: porte du secteur
    (175, -13), // 1: fourche gauche
    (175, 13), // 2: fourche droite
    (255, -21), // 3: pont intérieur gauche
    (255, 21), // 4: pont intérieur droit
    (265, 0), // 5: NOTABLE 1 (2 ★)
    (345, -22), // 6: aile gauche
    (350, -7), // 7: cœur gauche
    (350, 7), // 8: cœur droit
    (345, 22), // 9: aile droite
    (430, -22), // 10: pont extérieur gauche
    (435, -9), // 11: approche gauche
    (435, 9), // 12: approche droite
    (430, 22), // 13: pont extérieur droit
    (505, -14), // 14: étoile haute gauche
    (505, 14), // 15: étoile haute droite
    (545, 0), // 16: NOTABLE 2 (2 ★) — ancienne clé de voûte, désormais relais vers l'anneau céleste
    // Anneau céleste (n17..n31)
    (615, -22), // 17: aile céleste gauche
    (620, -9), // 18: sentier gauche
    (620, 9), // 19: sentier droit
    (615, 22), // 20: aile céleste droite
    (695, -23), // 21: pont astral gauche
    (700, -11), // 22: nef gauche
    (700, 11), // 23: nef droite
    (695, 23), // 24: pont astral droit
    (705, 0), // 25: NOTABLE 3 (2 ★)
    (775, -19), // 26: corne gauche
    (780, -7), // 27: approche stellaire gauche
    (780, 7), // 28: approche stellaire droite
    (775, 19), // 29: corne droite
    (835, -11), // 30: seuil gauche
    (865, 0), // 31: CLÉ DE VOÛTE (3 ★)
  ];

  // Liens internes au secteur (bidirectionnels).
  const localEdges = <(int, int)>[
    (0, 1), (0, 2),
    (1, 3), (1, 5), (2, 4), (2, 5),
    (3, 6), (5, 7), (5, 8), (4, 9),
    (6, 7), (8, 9),
    (6, 10), (6, 11), (7, 11), (8, 12), (9, 12), (9, 13),
    (10, 14), (11, 14), (12, 15), (13, 15),
    (11, 16), (12, 16), (14, 16), (15, 16),
    // Extension anneau céleste
    (10, 17), (14, 17), (14, 18), (16, 18), (16, 19), (15, 19), (15, 20), (13, 20),
    (17, 21), (18, 22), (18, 25), (19, 25), (19, 23), (20, 24),
    (21, 22), (23, 24),
    (21, 26), (22, 27), (25, 27), (25, 28), (23, 28), (24, 29),
    (26, 30), (27, 30), (27, 31), (28, 31), (29, 31), (30, 31),
  ];

  String nid(int s, int idx) => 's${s}_n$idx';

  final neighbors = <String, Set<String>>{
    'core': {for (var s = 0; s < 6; s++) nid(s, 0)},
  };
  void link(String a, String b) {
    (neighbors[a] ??= {}).add(b);
    (neighbors[b] ??= {}).add(a);
  }

  for (var s = 0; s < 6; s++) {
    link('core', nid(s, 0));
    for (final (a, b) in localEdges) {
      link(nid(s, a), nid(s, b));
    }
  }

  // Petits bonus passifs par secteur (15 modèles de base, étendus à 28 emplacements).
  const minorPools = <ConstellationSector, List<_MinorSpec>>{
    ConstellationSector.fortune: [
      _MinorSpec('Pièce brillante', '+3 % d\'or de vente', gold: 3),
      _MinorSpec('Sillage doré', '+2 % d\'XP de pêche', xp: 2),
      _MinorSpec('Reflet d\'or', '+3 % d\'or de vente', gold: 3),
      _MinorSpec('Écu du port', '+4 % d\'or de vente', gold: 4),
      _MinorSpec('Brise prospère', '+2 % d\'XP et +2 % d\'or', gold: 2, xp: 2),
      _MinorSpec('Trésor marin', '+4 % d\'or de vente', gold: 4),
      _MinorSpec('Courant d\'ambre', '+3 % d\'or de vente', gold: 3),
      _MinorSpec('Balance juste', '+3 % d\'XP de pêche', xp: 3),
      _MinorSpec('Filon abyssal', '+4 % d\'or de vente', gold: 4),
      _MinorSpec('Éclat marchand', '+3 % d\'or et +1 % perles', gold: 3, pearl: 1),
      _MinorSpec('Lingot englouti', '+5 % d\'or de vente', gold: 5),
      _MinorSpec('Vague de fortune', '+4 % d\'or de vente', gold: 4),
      _MinorSpec('Prime du large', '+2 % d\'XP et +3 % d\'or', gold: 3, xp: 2),
      _MinorSpec('Couronne marine', '+5 % d\'or de vente', gold: 5),
      _MinorSpec('Zénith d\'or', '+5 % d\'or de vente', gold: 5),
    ],
    ConstellationSector.plongee: [
      _MinorSpec('Bouffée marine', '+1,5 s d\'air', air: 1.5),
      _MinorSpec('Palme agile', '+2 % vitesse de descente', descent: 2),
      _MinorSpec('Souffle calme', '+1,5 s d\'air', air: 1.5),
      _MinorSpec('Bulle pure', '+2 s d\'air', air: 2),
      _MinorSpec('Élan fluide', '+3 % vitesse de descente', descent: 3),
      _MinorSpec('Poumon profond', '+2 s d\'air', air: 2),
      _MinorSpec('Glisse soyeuse', '+2 % vitesse et +1 s d\'air', descent: 2, air: 1),
      _MinorSpec('Courant portant', '+3 % vitesse de descente', descent: 3),
      _MinorSpec('Réserve claire', '+2,5 s d\'air', air: 2.5),
      _MinorSpec('Sillage rapide', '+3 % vitesse de descente', descent: 3),
      _MinorSpec('Souffle boréal', '+2,5 s d\'air', air: 2.5),
      _MinorSpec('Plongée vive', '+3 % vitesse et +1 s d\'air', descent: 3, air: 1),
      _MinorSpec('Poumon des abysses', '+3 s d\'air', air: 3),
      _MinorSpec('Foudre marine', '+4 % vitesse de descente', descent: 4),
      _MinorSpec('Air éternel', '+3 s d\'air', air: 3),
    ],
    ConstellationSector.chasse: [
      _MinorSpec('Œil affûté', '+4 % de butin des boss', bossLoot: 4),
      _MinorSpec('Griffe d\'écume', '+2 % d\'XP de pêche', xp: 2),
      _MinorSpec('Flair marin', '+4 % de butin des boss', bossLoot: 4),
      _MinorSpec('Pointe de harpon', '+5 % de butin des boss', bossLoot: 5),
      _MinorSpec('Cri du large', '+3 % d\'XP et +2 % boss', xp: 3, bossLoot: 2),
      _MinorSpec('Trophée naissant', '+5 % de butin des boss', bossLoot: 5),
      _MinorSpec('Dent de requin', '+5 % de butin des boss', bossLoot: 5),
      _MinorSpec('Trace du géant', '+3 % d\'XP de pêche', xp: 3),
      _MinorSpec('Écaille royale', '+6 % de butin des boss', bossLoot: 6),
      _MinorSpec('Chasse vive', '+4 % boss et +2 % écailles', bossLoot: 4, scale: 2),
      _MinorSpec('Sceau du titan', '+6 % de butin des boss', bossLoot: 6),
      _MinorSpec('Traque abyssale', '+6 % de butin des boss', bossLoot: 6),
      _MinorSpec('Rage maîtrisée', '+4 % boss et +3 % XP', bossLoot: 4, xp: 3),
      _MinorSpec('Trophée d\'or', '+7 % de butin des boss', bossLoot: 7),
      _MinorSpec('Fléau des géants', '+7 % de butin des boss', bossLoot: 7),
    ],
    ConstellationSector.flotte: [
      _MinorSpec('Voile tendue', '+4 % d\'or de la flotte', fleet: 4),
      _MinorSpec('Gouvernail sûr', '+1 % de perles gagnées', pearl: 1),
      _MinorSpec('Coque lustrée', '+5 % d\'or de la flotte', fleet: 5),
      _MinorSpec('Cale rangée', '+5 % d\'or de la flotte', fleet: 5),
      _MinorSpec('Vent favorable', '+4 % flotte et +1 % perles', fleet: 4, pearl: 1),
      _MinorSpec('Pavillon haut', '+6 % d\'or de la flotte', fleet: 6),
      _MinorSpec('Rame cadencée', '+5 % d\'or de la flotte', fleet: 5),
      _MinorSpec('Compas d\'argent', '+2 % de perles gagnées', pearl: 2),
      _MinorSpec('Pont élargi', '+6 % d\'or de la flotte', fleet: 6),
      _MinorSpec('Marée amie', '+5 % flotte et +2 % or', fleet: 5, gold: 2),
      _MinorSpec('Convoi fidèle', '+7 % d\'or de la flotte', fleet: 7),
      _MinorSpec('Mât renforcé', '+7 % d\'or de la flotte', fleet: 7),
      _MinorSpec('Nacre fine', '+2 % de perles gagnées', pearl: 2),
      _MinorSpec('Armada dorée', '+8 % d\'or de la flotte', fleet: 8),
      _MinorSpec('Horizon libre', '+8 % d\'or de la flotte', fleet: 8),
    ],
    ConstellationSector.tresors: [
      _MinorSpec('Écaille vive', '+3 % d\'écailles gagnées', scale: 3),
      _MinorSpec('Nacre douce', '+1 % de perles gagnées', pearl: 1),
      _MinorSpec('Miroir d\'onde', '+3 % d\'écailles gagnées', scale: 3),
      _MinorSpec('Coffre enfoui', '+4 % d\'écailles gagnées', scale: 4),
      _MinorSpec('Poussière de perle', '+2 % perles', pearl: 2),
      _MinorSpec('Reflet d\'opale', '+4 % d\'écailles gagnées', scale: 4),
      _MinorSpec('Brillant du fond', '+3 % écailles et +1 % perles', scale: 3, pearl: 1),
      _MinorSpec('Joyau corallien', '+2 % de perles gagnées', pearl: 2),
      _MinorSpec('Trésor englouti', '+5 % d\'écailles gagnées', scale: 5),
      _MinorSpec('Source nacrée', '+2 % perles et +2 % écailles', pearl: 2, scale: 2),
      _MinorSpec('Coffre royal', '+5 % d\'écailles gagnées', scale: 5),
      _MinorSpec('Filon de nacre', '+2 % de perles gagnées', pearl: 2),
      _MinorSpec('Vague de gemmes', '+5 % d\'écailles gagnées', scale: 5),
      _MinorSpec('Lueur d\'abysse', '+3 % de perles gagnées', pearl: 3),
      _MinorSpec('Éclat divin', '+6 % d\'écailles gagnées', scale: 6),
    ],
    ConstellationSector.collection: [
      _MinorSpec('Éclat rare', '+2 % chance de variante', variant: 2),
      _MinorSpec('Gène vif', '+3 % chance de mutation', mutation: 3),
      _MinorSpec('Paillette fine', '+2 % chance de variante', variant: 2),
      _MinorSpec('Nuance secrète', '+3 % chance de variante', variant: 3),
      _MinorSpec('Spore marine', '+4 % chance de mutation', mutation: 4),
      _MinorSpec('Prisme d\'eau', '+3 % chance de variante', variant: 3),
      _MinorSpec('Marque sauvage', '+4 % chance de mutation', mutation: 4),
      _MinorSpec('Aura stellaire', '+2 % var. et +2 % mut.', variant: 2, mutation: 2),
      _MinorSpec('Halo nacré', '+4 % chance de variante', variant: 4),
      _MinorSpec('Séquence rare', '+5 % chance de mutation', mutation: 5),
      _MinorSpec('Reflet cosmique', '+4 % chance de variante', variant: 4),
      _MinorSpec('Écho chromé', '+4 % var. et +3 % mut.', variant: 4, mutation: 3),
      _MinorSpec('Veine d\'iris', '+5 % chance de variante', variant: 5),
      _MinorSpec('Chimère douce', '+6 % chance de mutation', mutation: 6),
      _MinorSpec('Aurore rare', '+5 % chance de variante', variant: 5),
    ],
  };

  const notables = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec('Bourse scintillante', '+15 % d\'or de vente et +10 % d\'XP', gold: 15, xp: 10),
    ConstellationSector.plongee: _MajorSpec('Peau de corail', '1 choc ignoré de plus, +6 s d\'air et +6 % descente', freeHits: 1, air: 6, descent: 6),
    ConstellationSector.chasse: _MajorSpec('Perles des géants', '+3 perles par boss vaincu et +15 % butin boss', bossPearls: 3, bossLoot: 15),
    ConstellationSector.flotte: _MajorSpec('Navigation inter-mondes', 'La flotte peut pêcher dans les mondes débloqués', interWorld: true),
    ConstellationSector.tresors: _MajorSpec('Double appât', 'Débloque un 2e emplacement d\'appât actif', doubleBait: true),
    ConstellationSector.collection: _MajorSpec('Œil avisé', '+1 choix de carte et +10 % variantes', extraChoices: 1, variant: 10),
  };

  const notables2 = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec('Veine royale', '+20 % d\'or de vente et +8 % écailles', gold: 20, scale: 8),
    ConstellationSector.plongee: _MajorSpec('Départs rapides', 'Débloque les départs différés à 150, 400 et 600\u00A0m', startDepthUnlocks: [150, 400, 600]),
    ConstellationSector.chasse: _MajorSpec('Marque du Léviathan', '+2 perles boss et +20 % butin boss', bossPearls: 2, bossLoot: 20),
    ConstellationSector.flotte: _MajorSpec('Route marchande', '+25 % d\'or de la flotte et +6 % perles', fleet: 25, pearl: 6),
    ConstellationSector.tresors: _MajorSpec('Mine de nacre', '+20 % écailles et +10 % perles', scale: 20, pearl: 10),
    ConstellationSector.collection: _MajorSpec('Chroma astral', '+15 % variantes et +15 % mutations', variant: 15, mutation: 15),
  };

  const notables3 = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec('Trésor du zénith', '+25 % d\'or et +15 % d\'XP', gold: 25, xp: 15),
    ConstellationSector.plongee: _MajorSpec('Sonde abyssale', '+20 % d\'or, +15 % écailles et +8 % perles', gold: 20, scale: 15, pearl: 8),
    ConstellationSector.chasse: _MajorSpec('Chasse céleste', '+3 perles boss et +25 % butin boss', bossPearls: 3, bossLoot: 25),
    ConstellationSector.flotte: _MajorSpec('Escadre stellaire', '+30 % d\'or de la flotte et +10 % or', fleet: 30, gold: 10),
    ConstellationSector.tresors: _MajorSpec('Gisement divin', '+25 % écailles et +12 % perles', scale: 25, pearl: 12),
    ConstellationSector.collection: _MajorSpec('Constellation rare', '+20 % variantes et +20 % mutations', variant: 20, mutation: 20),
  };

  const keystones = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec('Cœur d\'or', '+35 % d\'or, +15 % perles et +15 % écailles', gold: 35, pearl: 15, scale: 15),
    ConstellationSector.plongee: _MajorSpec('Maître des abysses', 'Débloque les départs différés à 1000 et 1500\u00A0m', startDepthUnlocks: [1000, 1500]),
    ConstellationSector.chasse: _MajorSpec('Instinct de chasseur', '+5 perles par boss, +30 % butin boss et +1 pouvoir', bossPearls: 5, bossLoot: 30, extraPower: 1),
    ConstellationSector.flotte: _MajorSpec('Cales sans fond', '+40 % d\'or de la flotte, +1 place, +10 % nacre noir et tous les bateaux en ramènent en excursion',
        fleet: 40, cardSlots: 1, nacre: 10, allBoatsNacre: true),
    ConstellationSector.tresors: _MajorSpec('Écho de chance', '+30 % écailles, +15 % perles, +10 % d\'or et +10 % nacre noir',
        scale: 30, pearl: 15, gold: 10, nacre: 10),
    ConstellationSector.collection: _MajorSpec('Étoile éternelle', '+1 choix de carte, +25 % var., +25 % mut. et +1 place', extraChoices: 1, variant: 25, mutation: 25, cardSlots: 1),
  };

  ConstellationNode makeMajor(String id, _MajorSpec m, ConstellationSector sector, ConstellationTier tier, double x, double y, int cost, List<String> nb) =>
      ConstellationNode(
        id: id,
        label: m.label,
        description: m.desc,
        sector: sector,
        tier: tier,
        x: x,
        y: y,
        cost: cost,
        neighbors: nb,
        goldPct: m.gold,
        xpPct: m.xp,
        scalePct: m.scale,
        nacrePct: m.nacre,
        pearlPct: m.pearl,
        airSec: m.air,
        descentPct: m.descent,
        freeHits: m.freeHits,
        bossLootPct: m.bossLoot,
        bossPearls: m.bossPearls,
        fleetPct: m.fleet,
        variantPct: m.variant,
        mutationPct: m.mutation,
        extraPowerUses: m.extraPower,
        cardSlots: m.cardSlots,
        extraChoices: m.extraChoices,
        doubleBait: m.doubleBait,
        interWorldFleet: m.interWorld,
        allBoatsNacre: m.allBoatsNacre,
        startDepthUnlocks: m.startDepthUnlocks,
      );

  final nodes = <ConstellationNode>[
    ConstellationNode(
      id: 'core',
      label: 'Étoile du Port',
      description: 'Point de départ des Constellations. Choisis une des 6 voies.',
      sector: ConstellationSector.fortune,
      tier: ConstellationTier.core,
      x: 0,
      y: 0,
      cost: 0,
      neighbors: neighbors['core']!.toList(),
    ),
  ];

  for (var s = 0; s < 6; s++) {
    final sector = ConstellationSector.values[s];
    final pool = minorPools[sector]!;
    var minorIdx = 0;
    for (var i = 0; i < layout.length; i++) {
      final (r, off) = layout[i];
      final rad = (sector.angleDeg + off) * pi / 180.0;
      final x = cos(rad) * r;
      final y = sin(rad) * r;
      final id = nid(s, i);
      final nb = neighbors[id]!.toList();
      if (i == 5) {
        nodes.add(makeMajor(id, notables[sector]!, sector, ConstellationTier.notable, x, y, 3, nb));
      } else if (i == 16) {
        nodes.add(makeMajor(id, notables2[sector]!, sector, ConstellationTier.notable, x, y, 3, nb));
      } else if (i == 25) {
        nodes.add(makeMajor(id, notables3[sector]!, sector, ConstellationTier.notable, x, y, 4, nb));
      } else if (i == 31) {
        nodes.add(makeMajor(id, keystones[sector]!, sector, ConstellationTier.keystone, x, y, 6, nb));
      } else {
        final idx = minorIdx++;
        final spec = pool[idx % pool.length];
        final outer = idx >= pool.length;
        nodes.add(ConstellationNode(
          id: id,
          label: outer ? '${spec.label} II' : spec.label,
          description: outer ? '${spec.desc} (renforcé)' : spec.desc,
          sector: sector,
          tier: ConstellationTier.minor,
          x: x,
          y: y,
          cost: outer ? 2 : 1,
          neighbors: nb,
          goldPct: outer ? spec.gold * 1.5 : spec.gold,
          xpPct: outer ? spec.xp * 1.5 : spec.xp,
          scalePct: outer ? spec.scale * 1.5 : spec.scale,
          pearlPct: outer ? spec.pearl * 1.5 : spec.pearl,
          airSec: outer ? spec.air * 1.4 : spec.air,
          descentPct: outer ? spec.descent * 1.5 : spec.descent,
          bossLootPct: outer ? spec.bossLoot * 1.5 : spec.bossLoot,
          fleetPct: outer ? spec.fleet * 1.5 : spec.fleet,
          variantPct: outer ? spec.variant * 1.5 : spec.variant,
          mutationPct: outer ? spec.mutation * 1.5 : spec.mutation,
        ));
      }
    }
  }

  // 6 nœuds hybrides au milieu des branches (seule liaison entre deux secteurs voisins hors centre).
  final bridges = <_MajorSpec>[
    const _MajorSpec('Courant doré', '+25 % d\'or de vente\n+8 s d\'air\n+8 % de vitesse de descente',
        gold: 25, air: 8, descent: 8),
    const _MajorSpec('Harpon des profondeurs', '+8 s d\'air\n+8 % de vitesse de descente\n+25 % de butin des boss',
        air: 8, descent: 8, bossLoot: 25),
    const _MajorSpec('Chasseurs du large', '+25 % de butin des boss\n+30 % d\'or de la flotte\n+10 % de perles',
        bossLoot: 25, fleet: 30, pearl: 10),
    const _MajorSpec('Convoi de nacre', '+30 % d\'or de la flotte\n+25 % d\'écailles\n+8 % de perles',
        fleet: 30, scale: 25, pearl: 8),
    const _MajorSpec('Trésor prismatique', '+25 % d\'écailles\n+8 % de perles\n+15 % de chance de variante\n+15 % de chance de mutation',
        scale: 25, pearl: 8, variant: 15, mutation: 15),
    const _MajorSpec('Collection royale', '+25 % d\'or de vente\n+15 % de chance de variante\n+15 % de chance de mutation',
        gold: 25, variant: 15, mutation: 15),
  ];

  for (var s = 0; s < 6; s++) {
    final nextS = (s + 1) % 6;
    final aId = nid(s, 13);
    final bId = nid(nextS, 10);
    final bid = 'bridge_${s}_$nextS';
    final sector = ConstellationSector.values[s];
    final nextSector = ConstellationSector.values[nextS];
    var ang = (sector.angleDeg + nextSector.angleDeg) / 2;
    if (s == 5) ang = 240.0; // -90 / 210 -> milieu = 240°
    final rad = ang * pi / 180.0;
    const br = 455.0;
    nodes.add(makeMajor(bid, bridges[s], sector, ConstellationTier.notable, cos(rad) * br, sin(rad) * br, 4, [aId, bId]));
    // Ajoute la liaison symétrique sur les deux nœuds latéraux.
    final aIdx = nodes.indexWhere((n) => n.id == aId);
    final bIdx = nodes.indexWhere((n) => n.id == bId);
    if (aIdx >= 0) {
      final na = nodes[aIdx];
      nodes[aIdx] = ConstellationNode(
        id: na.id, label: na.label, description: na.description, sector: na.sector, tier: na.tier,
        x: na.x, y: na.y, cost: na.cost, neighbors: [...na.neighbors, bid],
        goldPct: na.goldPct, xpPct: na.xpPct, scalePct: na.scalePct, nacrePct: na.nacrePct, pearlPct: na.pearlPct,
        airSec: na.airSec, descentPct: na.descentPct, freeHits: na.freeHits, bossLootPct: na.bossLootPct,
        bossPearls: na.bossPearls, fleetPct: na.fleetPct, variantPct: na.variantPct, mutationPct: na.mutationPct,
        extraPowerUses: na.extraPowerUses, cardSlots: na.cardSlots, extraChoices: na.extraChoices,
        doubleBait: na.doubleBait, interWorldFleet: na.interWorldFleet, allBoatsNacre: na.allBoatsNacre,
        startDepthUnlock: na.startDepthUnlock, startDepthUnlocks: na.startDepthUnlocks,
      );
    }
    if (bIdx >= 0) {
      final nb = nodes[bIdx];
      nodes[bIdx] = ConstellationNode(
        id: nb.id, label: nb.label, description: nb.description, sector: nb.sector, tier: nb.tier,
        x: nb.x, y: nb.y, cost: nb.cost, neighbors: [...nb.neighbors, bid],
        goldPct: nb.goldPct, xpPct: nb.xpPct, scalePct: nb.scalePct, nacrePct: nb.nacrePct, pearlPct: nb.pearlPct,
        airSec: nb.airSec, descentPct: nb.descentPct, freeHits: nb.freeHits, bossLootPct: nb.bossLootPct,
        bossPearls: nb.bossPearls, fleetPct: nb.fleetPct, variantPct: nb.variantPct, mutationPct: nb.mutationPct,
        extraPowerUses: nb.extraPowerUses, cardSlots: nb.cardSlots, extraChoices: nb.extraChoices,
        doubleBait: nb.doubleBait, interWorldFleet: nb.interWorldFleet, allBoatsNacre: nb.allBoatsNacre,
        startDepthUnlock: nb.startDepthUnlock, startDepthUnlocks: nb.startDepthUnlocks,
      );
    }
  }
  return nodes;
}

/// --- Plongées Maudites (Ascension 6) ---
enum Curse {
  nuitNoire('Nuit noire', 'Lumière réduite de 55 %', '+40 % écailles & variantes'),
  eauxDechainees('Eaux déchaînées', 'Poissons plus vifs, moins nombreux et chocs plus coûteux', '+50 % or & XP'),
  sansFilet('Sans filet', 'Aucun pouvoir actif pendant la plongée', '+50 % perles boss & coffres'),
  pressionMortelle('Pression mortelle', 'Temps d\'air réduit de 35 %', '+75 % poissons rares+');

  const Curse(this.label, this.penalty, this.reward);
  final String label, penalty, reward;
}

/// Défis d'ascension : choisis avant de repartir au niveau 1, tenus jusqu'à l'ascension suivante.
/// Le niveau atteint au moment de l'ascension donne le rang : un cycle long en valide plusieurs d'un coup.
/// Chaque rang ajoute un bonus permanent.
enum Oath {
  mainsNues('Mains nues', 'Aucun pouvoir en plongée', 'd\'XP'),
  souffleCourt('Souffle court', '30 % d\'air en moins, départ différé interdit', 'd\'air'),
  plein('Pleine vitesse', 'Tout le jeu va 1,3 fois plus vite, boss compris', 'd\'or'),
  mainLegere('Main légère', '10 cartes équipées au maximum', 'd\'écailles');

  const Oath(this.label, this.penalty, this.gain);

  /// [gain] : ce que le bonus augmente (« d'or »…).
  final String label, penalty, gain;

  static const airMult = 0.7, speed = 1.3;

  /// Niveau à atteindre pour chaque rang, le même pour tous les défis et tous les joueurs.
  static const rankLevels = [100, 250, 600, 1500, 4000];
  static const rankNames = ['I', 'II', 'III', 'IV', 'V'];
  static int get maxRank => rankLevels.length;
  static const _percent = [10, 15, 25, 40, 75];
  static const _seconds = [3, 5, 7, 10, 15];

  /// Ce qu'ajoute chaque rang : des pour cent, ou des secondes pour l'air.
  List<int> get rankGains => this == souffleCourt ? _seconds : _percent;
  String get unit => this == souffleCourt ? ' s' : ' %';

  /// Rang obtenu en faisant l'ascension au niveau [level] (0 : aucun).
  static int rankAt(int level) => rankLevels.where((l) => level >= l).length;

  /// Défi enregistré sous ce nom. « Mer agitée » (les chocs) est devenu « Pleine vitesse ».
  static Oath? byName(Object? name) => name == 'merAgitee' ? plein : values.where((o) => o.name == name).firstOrNull;
}

/// Habillages du bateau principal, gagnés par les succès et les défis. Rien à acheter, rien à perdre.
enum BoatSkin {
  classique('Le chalutier', 'Le bateau de toujours', SkinGoal.aucun, 0),
  pirate('Le pirate', 'Ramasse 30 succès', SkinGoal.succes, 30),
  banquise('La banquise', 'Fais une ascension avec un défi', SkinGoal.defi, 1),
  volcan('Le volcan', 'Monte un défi d\'ascension au rang V', SkinGoal.rangMax, 5),
  astral('L\'astral', 'Monte les 4 défis d\'ascension au rang V', SkinGoal.tousRangMax, 4);

  const BoatSkin(this.label, this.how, this.goalKind, this.goal);
  final String label, how;
  final SkinGoal goalKind;
  final int goal;
}

enum SkinGoal { aucun, succes, defi, rangMax, tousRangMax }

/// Points à atteindre pour le bronze, l'argent et l'or de la plongée de la semaine.
const weeklyMedalPoints = [100, 220, 400];

/// --- Mascottes du bateau (améliorables en or + Nacre noire à chaque Éveil) ---
enum Mascot {
  mouette('Mouette', '+15 % d\'XP de pêche par niveau', 0, 500000),
  phoque('Phoque', '+3 s d\'air par niveau', 2, 2000000),
  crabe('Crabe doré', '+15 % d\'or de vente par niveau', 4, 10000000),
  dragonnet('Dragonnet', '+10 % de chance de variante par niveau', 6, 50000000),
  narval('Narval', '+15 % d\'écailles gagnées par niveau', 8, 180000000),
  pieuvre('Pieuvre astrale', '+10 % perles et +10 % butin boss par niveau', 10, 600000000),
  cachalot('Bébé cachalot', '-2 % de pression abyssale par niveau', 15, 3000000000),
  ophthalmosaure('Petit Ophthalmosaure', '+12 % de lumière et vision abyssale par niveau', 20, 15000000000),
  salamandre('Salamandre de poche', '-3 % de chauffe de la ligne par niveau', 25, 80000000000),
  ouroboros('Mini-Ouroboros', '+2 % de temps dans les combats de boss par niveau', 30, 400000000000);

  const Mascot(this.label, this.description, this.ascensions, this.baseCost);
  final String label, description;
  final int ascensions, baseCost;

  static const int maxLevel = 25;

  int costAt(int level) {
    final raw = baseCost * pow(2.15, level);
    if (!raw.isFinite || raw >= 9e18) return 9000000000000000000;
    return raw.round();
  }

  /// Éveil tous les 5 niveaux : demande de la Nacre noire.
  int nacreAt(int level) => (level > 0 && (level + 1) % 5 == 0) ? ((level + 1) ~/ 5) * 15 : 0;

  /// Texte avec le bonus déjà calculé au niveau [lv], puis le gain par niveau restant.
  String descriptionAt(int lv) {
    final maxed = lv >= maxLevel;
    final per = switch (this) {
      Mascot.mouette => ('+', 15, ' % d\'XP de pêche', '+15 % / niv.'),
      Mascot.phoque => ('+', 3, ' s d\'air', '+3 s / niv.'),
      Mascot.crabe => ('+', 15, ' % d\'or de vente', '+15 % / niv.'),
      Mascot.dragonnet => ('+', 10, ' % de chance de variante', '+10 % / niv.'),
      Mascot.narval => ('+', 15, ' % d\'écailles gagnées', '+15 % / niv.'),
      Mascot.pieuvre => ('+', 10, ' % perles et butin boss', '+10 % / niv.'),
      Mascot.cachalot => ('-', 2, ' % de pression abyssale', '-2 % / niv.'),
      Mascot.ophthalmosaure => ('+', 12, ' % de lumière et vision abyssale', '+12 % / niv.'),
      Mascot.salamandre => ('-', 3, ' % de chauffe de la ligne', '-3 % / niv.'),
      Mascot.ouroboros => ('+', 2, ' % de temps en combat de boss', '+2 % / niv.'),
    };
    if (lv <= 0) return description;
    final cur = '${per.$1}${per.$2 * lv}${per.$3}';
    return maxed ? cur : '$cur (${per.$4})';
  }
}

/// --- Contrats du Marchand Itinérant ---
/// --- Synergies de Cartes ---
enum CardTag {
  profondeur('Grand souffle', '+6 s d\'air'),
  tresor('Chasse au trésor', '+15 % d\'écailles'),
  chance('Bonne étoile', '+25 % de variantes'),
  furtif('Anguille', '+20 % d\'or');

  const CardTag(this.label, this.bonus);
  final String label, bonus;

  /// Cartes actives nécessaires pour déclencher le combo.
  static const needed = 3;
}

const Map<String, CardTag> cardTags = {
  'poumons_acier': CardTag.profondeur,
  'lest': CardTag.profondeur,
  'plongeur_profond': CardTag.profondeur,
  'bulle_air': CardTag.profondeur,
  'souffle_profond': CardTag.profondeur,
  'coffre_chanceux': CardTag.tresor,
  'aimant': CardTag.tresor,
  'perlier': CardTag.tresor,
  'collectionneur': CardTag.tresor,
  'nez_tresor': CardTag.tresor,
  'chance_shiny': CardTag.chance,
  'oeil_shiny': CardTag.chance,
  'sonar': CardTag.chance,
  'relance': CardTag.chance,
  'main_doree': CardTag.chance,
  'funambule': CardTag.furtif,
  'nerfs_acier': CardTag.furtif,
  'second_souffle': CardTag.furtif,
  'combo_fou': CardTag.furtif,
  'peau_dure': CardTag.furtif,
};

class SynergyBonus {
  const SynergyBonus({this.goldMult = 1, this.scaleMult = 1, this.variantLuck = 1, this.extraAir = 0});
  final double goldMult, scaleMult, variantLuck, extraAir;
}

SynergyBonus computeSynergies(Set<String> activeCards) {
  final counts = <CardTag, int>{};
  for (final id in activeCards) {
    final t = cardTags[id];
    if (t != null) counts[t] = (counts[t] ?? 0) + 1;
  }
  var gold = 1.0, scale = 1.0, luck = 1.0, air = 0.0;
  if ((counts[CardTag.profondeur] ?? 0) >= 3) air += 6;
  if ((counts[CardTag.tresor] ?? 0) >= 3) scale *= 1.15;
  if ((counts[CardTag.chance] ?? 0) >= 3) luck *= 1.25;
  if ((counts[CardTag.furtif] ?? 0) >= 3) gold *= 1.20;
  return SynergyBonus(goldMult: gold, scaleMult: scale, variantLuck: luck, extraAir: air);
}

Map<CardTag, int> countCardTags(Set<String> activeCards) {
  final counts = <CardTag, int>{};
  for (final id in activeCards) {
    final t = cardTags[id];
    if (t != null) counts[t] = (counts[t] ?? 0) + 1;
  }
  return counts;
}
