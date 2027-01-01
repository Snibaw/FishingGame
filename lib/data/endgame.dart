import 'dart:math';

import '../lang.dart';
import 'bubble.dart';
import 'achievements.dart';
import 'crew.dart';
import 'species.dart';
import 'variants.dart';

/// --- Aquarium vivant (Ascension 3) : 10 bassins (7-10 pour les espèces ≥ 2000 m), niv. max 15 ---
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

double aquariumUpgradeCost(int tankIdx, int level) {
  final raw = aquariumUnlockCosts[tankIdx.clamp(0, aquariumMaxTanks - 1)] * 0.5 * pow(2.2, level);
  if (!raw.isFinite || raw >= 1e300) return 1e300;
  return raw.roundToDouble();
}

/// Les gains « en part de record » (excursions, cale, coop, coffres, route, cadeau du jour) ne comptent qu'une petite
/// fraction du plus gros stock jamais eu, pour qu'il ne se nourrisse pas de lui-même : le record divisé par ces nombres,
/// et jamais moins que le record lui-même jusqu'à [nacreRecordFloor]. Les excursions, qui reviennent le plus souvent,
/// sont les plus divisées ; la cale, qu'on attend des heures, le moins.
const nacreRecordFloor = 200;
const nacreExcursionPart = 60, nacreTownPart = 15, nacrePart = 30;

/// Défilé des boss : ce que paie chaque boss battu, à chaque défilé. [rank] : sa place dans son monde (0 à 15).
/// Or et écailles en part de la meilleure plongée du cycle, des perles fixes (×ascension et flotte), et une seule fois
/// par boss qui allonge le record, des perles et une petite part du record de nacre noire.
double gauntletShare(int rank) => 0.25 + 0.15 * rank;
double gauntletRankPearls(int rank) => 5.0 + 3 * rank;
const gauntletRecordPearls = 100, gauntletRecordNacrePart = 40;

/// Défilé Apex : nacre noire de chaque boss battu, à chaque défilé (doublée s'il allonge le record), pour chaque niveau
/// de bathyscaphe. Un montant fixe, qui ne dépend pas du stock : à bathyscaphe 5, un monde entier (16 boss) en paie
/// 4 600, sur les 40 000 du niveau suivant.
int gauntletApexNacre(int rank, int bathyscaphe) => (20 + 5 * rank) * max(1, bathyscaphe);

/// Nacre noire demandée pour passer du niveau [level] au suivant dans un bassin (à partir du niv. 10).
int aquariumNacreCost(int tankIdx, int level) {
  if (tankIdx >= 6 && level == 0) return 15 + (tankIdx - 6) * 15;
  if (level < 9) return 0;
  return 10 + (level - 9) * 12;
}

/// Coût d'une décoration d'aquarium (×1,6 par déco, +1 % au bonus par déco).
double aquariumDecorCost(int owned) {
  final raw = 10000000.0 * pow(1.6, owned);
  if (!raw.isFinite || raw >= 1e300) return 1e300;
  return raw.roundToDouble();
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
  phareOr(Tr('Phare d\'or', 'Golden Lighthouse'), Tr('+15 % de perles, puis +5 % par étoile', '+15% pearls, then +5% per star'), 10000000),
  statueKraken(Tr('Statue du Kraken', 'Kraken Statue'), Tr('+1 emplacement de carte (et +1 toutes les 3 ★)', '+1 card slot (and +1 every 3 ★)'), 100000000),
  observatoire(Tr('Observatoire marin', 'Sea Observatory'), Tr('+20 % de variantes, puis +5 % par étoile', '+20% variants, then +5% per star'), 1000000000),
  grandQuai(Tr('Grand Quai', 'Great Dock'), Tr('+25 % de production de la flotte, puis +8 % par étoile', '+25% fleet production, then +8% per star'), 10000000000);

  const Monument(this._label, this._description, this.cost);
  final Tr _label, _description;
  String get label => _label.text;
  String get description => _description.text;
  final int cost;

  static const int maxStars = 10;

  /// Prix pour passer de [star] à [star]+1 (×6 par étoile).
  double costAt(int star) {
    final raw = cost * pow(6.0, star);
    if (!raw.isFinite || raw >= 1e300) return 1e300;
    return raw.roundToDouble();
  }

  /// Nacre noire requise à partir de ★6.
  int nacreAt(int star) => star < 5 ? 0 : (star - 4) * 20;

  /// Texte avec le bonus déjà calculé au niveau [star], puis le gain par étoile restante.
  String descriptionAt(int star) {
    final maxed = star >= maxStars;
    switch (this) {
      case Monument.phareOr:
        if (star <= 0) return tr('+15 % de perles, puis +5 % / ★', '+15% pearls, then +5% / ★');
        final cur = 15 + 5 * (star - 1);
        return maxed ? tr('+$cur % de perles', '+$cur% pearls') : tr('+$cur % de perles (+5 % / ★)', '+$cur% pearls (+5% / ★)');
      case Monument.statueKraken:
        if (star <= 0) return tr('+1 emplacement de carte, puis +1 toutes les 3 ★', '+1 card slot, then +1 every 3 ★');
        final cur = 1 + (star - 1) ~/ 3;
        final plur = cur > 1 ? 's' : '';
        return maxed ? tr('+$cur emplacement$plur de carte', '+$cur card slot$plur') : tr('+$cur emplacement$plur de carte (+1 toutes les 3 ★)', '+$cur card slot$plur (+1 every 3 ★)');
      case Monument.observatoire:
        if (star <= 0) return tr('+20 % de variantes, puis +5 % / ★', '+20% variants, then +5% / ★');
        final cur = 20 + 5 * (star - 1);
        return maxed ? tr('+$cur % de variantes', '+$cur% variants') : tr('+$cur % de variantes (+5 % / ★)', '+$cur% variants (+5% / ★)');
      case Monument.grandQuai:
        if (star <= 0) return tr('+25 % de production de la flotte, puis +8 % / ★', '+25% fleet production, then +8% / ★');
        final cur = 25 + 8 * (star - 1);
        return maxed ? tr('+$cur % de production de la flotte', '+$cur% fleet production') : tr('+$cur % de production de la flotte (+8 % / ★)', '+$cur% fleet production (+8% / ★)');
    }
  }
}

/// Étapes du Bathyscaphe (0 → 6) : 1–4 ouvrent les abysses des 4 mondes, 5 ouvre la Forge, 6 ouvre La fosse infinie.
const List<double> bathyscapheGoldCosts = [5e9, 5e11, 2e16, 5e17, 2e18, 1e19];
const List<int> bathyscapheScaleCosts = [25000, 2000000, 200000000, 1500000000, 5000000000, 15000000000];
const List<int> bathyscaphePearlCosts = [250, 20000, 150000, 400000, 800000, 1500000];
const List<int> bathyscapheNacreCosts = [0, 200, 2000, 5000, 15000, 40000];
const List<int> bathyscapheMinAsc = [15, 20, 25, 30, 35, 40];

/// --- Arbre d'Ascension : Constellations Marines (style radial, 103 nœuds) ---
enum ConstellationSector {
  fortune(Tr('Or, Écailles & XP', 'Gold, Scales & XP'), -90, 0xFFFFD54F),
  plongee(Tr('Plongée & Air', 'Diving & Air'), -30, 0xFF4FC3F7),
  chasse(Tr('Chasse & Boss', 'Hunting & Bosses'), 30, 0xFFFF7043),
  flotte(Tr('Flotte & Port', 'Fleet & Port'), 90, 0xFF66BB6A),
  combat(Tr('Combat', 'Combat'), 150, 0xFFEF5350),
  collection(Tr('Variantes & Cartes', 'Variants & Cards'), 210, 0xFFBA68C8);

  const ConstellationSector(this._label, this.angleDeg, this.colorValue);
  final Tr _label;
  String get label => _label.text;
  final double angleDeg;
  final int colorValue;
}

enum ConstellationTier { core, minor, notable, keystone }

class ConstellationNode {
  const ConstellationNode({
    required this.id,
    required this._label,
    required this._description,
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
    this.combatGain = 0,
    this.combatGuard = 0,
    this.combatDrain = 0,
    this.combatSlow = 0,
    this.combatChances = 0,
  });

  final String id;
  final Tr _label;
  String get label => _label.text;
  final Tr _description;
  String get description => _description.text;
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

  /// Branche Combat (boss hors Apex) : en %, jauge gagnée en plus, jauge perdue en moins sur une erreur, fuite de la
  /// jauge ralentie, temps ralenti ; et secondes chances en plus.
  final double combatGain, combatGuard, combatDrain, combatSlow;
  final int combatChances;

  bool get isCore => tier == ConstellationTier.core;
  bool get isNotable => tier == ConstellationTier.notable;
  bool get isKeystone => tier == ConstellationTier.keystone;

  /// Une ligne lisible par bonus, utilisée dans la carte de détail de l'étoile.
  List<String> get bonusLines {
    String n(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1).dec;
    final out = <String>[];
    if (goldPct > 0) out.add(tr('+${n(goldPct)} % d\'or de vente', '+${n(goldPct)}% sale gold'));
    if (xpPct > 0) out.add(tr('+${n(xpPct)} % d\'XP', '+${n(xpPct)}% XP'));
    if (scalePct > 0) out.add(tr('+${n(scalePct)} % d\'écailles', '+${n(scalePct)}% scales'));
    if (nacrePct > 0) out.add(tr('+${n(nacrePct)} % de nacre noir', '+${n(nacrePct)}% black nacre'));
    if (pearlPct > 0) out.add(tr('+${n(pearlPct)} % de perles', '+${n(pearlPct)}% pearls'));
    if (airSec > 0) out.add(tr('+${n(airSec)} s d\'air', '+${n(airSec)} s of air'));
    if (descentPct > 0) out.add(tr('+${n(descentPct)} % de vitesse de descente', '+${n(descentPct)}% descent speed'));
    if (freeHits > 0) out.add(tr('+$freeHits choc${freeHits > 1 ? 's' : ''} ignoré${freeHits > 1 ? 's' : ''}', '+$freeHits ignored hit${freeHits > 1 ? 's' : ''}'));
    if (bossLootPct > 0) out.add(tr('+${n(bossLootPct)} % d\'or et d\'écailles des boss', '+${n(bossLootPct)}% boss gold and scales'));
    if (bossPearls > 0) out.add(tr('+$bossPearls perle${bossPearls > 1 ? 's' : ''} par boss vaincu', '+$bossPearls pearl${bossPearls > 1 ? 's' : ''} per boss beaten'));
    if (fleetPct > 0) out.add(tr('+${n(fleetPct)} % d\'or de la flotte', '+${n(fleetPct)}% fleet gold'));
    if (variantPct > 0) out.add(tr('+${n(variantPct)} % de chance de variante', '+${n(variantPct)}% variant chance'));
    if (mutationPct > 0) out.add(tr('+${n(mutationPct)} % de chance de mutation', '+${n(mutationPct)}% mutation chance'));
    if (extraPowerUses > 0) out.add(tr('+$extraPowerUses utilisation${extraPowerUses > 1 ? 's' : ''} de pouvoir', '+$extraPowerUses power use${extraPowerUses > 1 ? 's' : ''}'));
    if (cardSlots > 0) out.add(tr('+$cardSlots emplacement${cardSlots > 1 ? 's' : ''} de carte', '+$cardSlots card slot${cardSlots > 1 ? 's' : ''}'));
    if (extraChoices > 0) out.add(tr('+$extraChoices choix de carte', '+$extraChoices card choice${extraChoices > 1 ? 's' : ''}'));
    if (doubleBait) out.add(tr('Débloque un 2e emplacement d\'appât actif', 'Unlocks a 2nd active bait slot'));
    if (interWorldFleet) out.add(tr('La flotte peut pêcher dans les mondes débloqués', 'The fleet can fish in every unlocked world'));
    if (allBoatsNacre) out.add(tr('Les excursions donnent du nacre noir pour tous les bateaux', 'Expeditions give black nacre for all boats'));
    if (combatGain > 0) out.add(tr('+${n(combatGain)} % de jauge gagnée contre les boss', '+${n(combatGain)}% gauge gained against bosses'));
    if (combatGuard > 0) out.add(tr('-${n(combatGuard)} % de jauge perdue sur une erreur', '-${n(combatGuard)}% gauge lost on a mistake'));
    if (combatDrain > 0) out.add(tr('La jauge fuit ${n(combatDrain)} % moins vite', 'The gauge drains ${n(combatDrain)}% slower'));
    if (combatSlow > 0) out.add(tr('Le temps ralentit de ${n(combatSlow)} % pendant les boss', 'Time slows by ${n(combatSlow)}% during bosses'));
    if (combatChances > 0) out.add(tr('+$combatChances seconde chance contre les boss', '+$combatChances second chance against bosses'));
    if (combatGain > 0 || combatGuard > 0 || combatDrain > 0 || combatSlow > 0 || combatChances > 0) {
      out.add(tr('Sans effet contre les boss Apex', 'No effect against Apex bosses'));
    }
    final depths = <double>[
      if (startDepthUnlock > 0) startDepthUnlock,
      ...startDepthUnlocks,
    ];
    for (final d in depths) {
      out.add(tr('Débloque le départ différé à ${d.round()}\u00A0m', 'Unlocks the deep start at ${d.round()}\u00A0m'));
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
    this.combatGain = 0,
    this.combatGuard = 0,
    this.combatDrain = 0,
    this.combatSlow = 0,
    this.combatChances = 0,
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
  final double combatGain, combatGuard, combatDrain, combatSlow;
  final int combatChances;

  bool get hasCombat => combatGain > 0 || combatGuard > 0 || combatDrain > 0 || combatSlow > 0 || combatChances > 0;

  bool get isEmpty =>
      !hasCombat &&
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
  var gain = 0.0, guard = 0.0, drain = 0.0, slow = 0.0;
  var chances = 0;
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
    gain += n.combatGain;
    guard += n.combatGuard;
    drain += n.combatDrain;
    slow += n.combatSlow;
    chances += n.combatChances;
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
    combatGain: gain,
    combatGuard: min(60.0, guard),
    combatDrain: min(60.0, drain),
    combatSlow: slow,
    combatChances: chances,
  );
}

final List<ConstellationNode> constellationTree = _buildConstellationTree();
final Map<String, ConstellationNode> _constellationById = {for (final n in constellationTree) n.id: n};

class _MinorSpec {
  const _MinorSpec(
    this._label,
    this._desc, {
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
    this.gain = 0,
    this.guard = 0,
    this.drain = 0,
  });
  final Tr _label, _desc;
  String get label => _label.text;
  String get desc => _desc.text;
  final double gain, guard, drain;
  final double gold, xp, scale, pearl, air, descent, bossLoot, fleet, variant, mutation;
}

class _MajorSpec {
  const _MajorSpec(
    this._label,
    this._desc, {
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
    this.gain = 0,
    this.guard = 0,
    this.drain = 0,
    this.slow = 0,
    this.chances = 0,
  });
  final double gain, guard, drain, slow;
  final int chances;
  final Tr _label, _desc;
  String get label => _label.text;
  String get desc => _desc.text;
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
      _MinorSpec(Tr('Pièce brillante', 'Shiny Coin'), Tr('+4 % d\'or', '+4% gold'), gold: 4),
      _MinorSpec(Tr('Sillage doré', 'Golden Wake'), Tr('+3 % d\'XP et +3 % d\'écailles', '+3% XP and +3% scales'), xp: 3, scale: 3),
      _MinorSpec(Tr('Reflet d\'or', 'Glint of Gold'), Tr('+4 % d\'or et +3 % d\'écailles', '+4% gold and +3% scales'), gold: 4, scale: 3),
      _MinorSpec(Tr('Écu du port', 'Port Crown'), Tr('+5 % d\'or, +4 % d\'écailles et +1 % de perles', '+5% gold, +4% scales and +1% pearls'), gold: 5, scale: 4, pearl: 1),
      _MinorSpec(Tr('Brise prospère', 'Prosperous Breeze'), Tr('+3 % d\'or, +3 % d\'XP et +2 % de perles', '+3% gold, +3% XP and +2% pearls'), gold: 3, xp: 3, pearl: 2),
      _MinorSpec(Tr('Trésor marin', 'Sea Treasure'), Tr('+5 % d\'or et +4 % d\'écailles', '+5% gold and +4% scales'), gold: 5, scale: 4),
      _MinorSpec(Tr('Courant d\'ambre', 'Amber Current'), Tr('+4 % d\'or, +3 % d\'écailles et +1 % de perles', '+4% gold, +3% scales and +1% pearls'), gold: 4, scale: 3, pearl: 1),
      _MinorSpec(Tr('Balance juste', 'Fair Scales'), Tr('+4 % d\'XP et +2 % de perles', '+4% XP and +2% pearls'), xp: 4, pearl: 2),
      _MinorSpec(Tr('Filon abyssal', 'Abyssal Vein'), Tr('+5 % d\'or et +5 % d\'écailles', '+5% gold and +5% scales'), gold: 5, scale: 5),
      _MinorSpec(Tr('Éclat marchand', 'Merchant\'s Gleam'), Tr('+4 % d\'or, +2 % d\'écailles et +2 % de perles', '+4% gold, +2% scales and +2% pearls'), gold: 4, scale: 2, pearl: 2),
      _MinorSpec(Tr('Lingot englouti', 'Sunken Ingot'), Tr('+6 % d\'or et +5 % d\'écailles', '+6% gold and +5% scales'), gold: 6, scale: 5),
      _MinorSpec(Tr('Vague de fortune', 'Wave of Fortune'), Tr('+5 % d\'or et +2 % de perles', '+5% gold and +2% pearls'), gold: 5, pearl: 2),
      _MinorSpec(Tr('Prime du large', 'Open Sea Bounty'), Tr('+4 % d\'or, +3 % d\'XP et +5 % d\'écailles', '+4% gold, +3% XP and +5% scales'), gold: 4, xp: 3, scale: 5),
      _MinorSpec(Tr('Couronne marine', 'Sea Crown'), Tr('+6 % d\'or et +3 % de perles', '+6% gold and +3% pearls'), gold: 6, pearl: 3),
      _MinorSpec(Tr('Zénith d\'or', 'Golden Zenith'), Tr('+6 % d\'or et +6 % d\'écailles', '+6% gold and +6% scales'), gold: 6, scale: 6),
    ],
    ConstellationSector.plongee: [
      _MinorSpec(Tr('Bouffée marine', 'Sea Breath'), Tr('+1,5 s d\'air', '+1.5 s of air'), air: 1.5),
      _MinorSpec(Tr('Palme agile', 'Nimble Fin'), Tr('+2 % vitesse de descente', '+2% descent speed'), descent: 2),
      _MinorSpec(Tr('Souffle calme', 'Calm Breath'), Tr('+1,5 s d\'air', '+1.5 s of air'), air: 1.5),
      _MinorSpec(Tr('Bulle pure', 'Pure Bubble'), Tr('+2 s d\'air', '+2 s of air'), air: 2),
      _MinorSpec(Tr('Élan fluide', 'Fluid Momentum'), Tr('+3 % vitesse de descente', '+3% descent speed'), descent: 3),
      _MinorSpec(Tr('Poumon profond', 'Deep Lung'), Tr('+2 s d\'air', '+2 s of air'), air: 2),
      _MinorSpec(Tr('Glisse soyeuse', 'Silky Glide'), Tr('+2 % vitesse et +1 s d\'air', '+2% speed and +1 s of air'), descent: 2, air: 1),
      _MinorSpec(Tr('Courant portant', 'Carrying Current'), Tr('+3 % vitesse de descente', '+3% descent speed'), descent: 3),
      _MinorSpec(Tr('Réserve claire', 'Clear Reserve'), Tr('+2,5 s d\'air', '+2.5 s of air'), air: 2.5),
      _MinorSpec(Tr('Sillage rapide', 'Swift Wake'), Tr('+3 % vitesse de descente', '+3% descent speed'), descent: 3),
      _MinorSpec(Tr('Souffle boréal', 'Northern Breath'), Tr('+2,5 s d\'air', '+2.5 s of air'), air: 2.5),
      _MinorSpec(Tr('Plongée vive', 'Lively Dive'), Tr('+3 % vitesse et +1 s d\'air', '+3% speed and +1 s of air'), descent: 3, air: 1),
      _MinorSpec(Tr('Poumon des abysses', 'Lung of the Abyss'), Tr('+3 s d\'air', '+3 s of air'), air: 3),
      _MinorSpec(Tr('Foudre marine', 'Sea Lightning'), Tr('+4 % vitesse de descente', '+4% descent speed'), descent: 4),
      _MinorSpec(Tr('Air éternel', 'Eternal Air'), Tr('+3 s d\'air', '+3 s of air'), air: 3),
    ],
    ConstellationSector.chasse: [
      _MinorSpec(Tr('Œil affûté', 'Sharp Eye'), Tr('+4 % d\'or et d\'écailles des boss', '+4% boss gold and scales'), bossLoot: 4),
      _MinorSpec(Tr('Griffe d\'écume', 'Foam Claw'), Tr('+2 % d\'XP de pêche', '+2% fishing XP'), xp: 2),
      _MinorSpec(Tr('Flair marin', 'Sea Instinct'), Tr('+4 % d\'or et d\'écailles des boss', '+4% boss gold and scales'), bossLoot: 4),
      _MinorSpec(Tr('Pointe de harpon', 'Harpoon Tip'), Tr('+5 % d\'or et d\'écailles des boss', '+5% boss gold and scales'), bossLoot: 5),
      _MinorSpec(Tr('Cri du large', 'Call of the Open Sea'), Tr('+3 % d\'XP et +2 % or/écailles boss', '+3% XP and +2% boss gold/scales'), xp: 3, bossLoot: 2),
      _MinorSpec(Tr('Trophée naissant', 'Budding Trophy'), Tr('+5 % d\'or et d\'écailles des boss', '+5% boss gold and scales'), bossLoot: 5),
      _MinorSpec(Tr('Dent de requin', 'Shark Tooth'), Tr('+5 % d\'or et d\'écailles des boss', '+5% boss gold and scales'), bossLoot: 5),
      _MinorSpec(Tr('Trace du géant', 'Giant\'s Trail'), Tr('+3 % d\'XP de pêche', '+3% fishing XP'), xp: 3),
      _MinorSpec(Tr('Écaille royale', 'Royal Scale'), Tr('+6 % d\'or et d\'écailles des boss', '+6% boss gold and scales'), bossLoot: 6),
      _MinorSpec(Tr('Chasse vive', 'Lively Hunt'), Tr('+4 % or/écailles boss et +2 % écailles', '+4% boss gold/scales and +2% scales'), bossLoot: 4, scale: 2),
      _MinorSpec(Tr('Sceau du titan', 'Titan\'s Seal'), Tr('+6 % d\'or et d\'écailles des boss', '+6% boss gold and scales'), bossLoot: 6),
      _MinorSpec(Tr('Traque abyssale', 'Abyssal Pursuit'), Tr('+6 % d\'or et d\'écailles des boss', '+6% boss gold and scales'), bossLoot: 6),
      _MinorSpec(Tr('Rage maîtrisée', 'Tamed Rage'), Tr('+4 % or/écailles boss et +3 % XP', '+4% boss gold/scales and +3% XP'), bossLoot: 4, xp: 3),
      _MinorSpec(Tr('Trophée d\'or', 'Golden Trophy'), Tr('+7 % d\'or et d\'écailles des boss', '+7% boss gold and scales'), bossLoot: 7),
      _MinorSpec(Tr('Fléau des géants', 'Bane of Giants'), Tr('+7 % d\'or et d\'écailles des boss', '+7% boss gold and scales'), bossLoot: 7),
    ],
    ConstellationSector.flotte: [
      _MinorSpec(Tr('Voile tendue', 'Taut Sail'), Tr('+4 % d\'or de la flotte', '+4% fleet gold'), fleet: 4),
      _MinorSpec(Tr('Gouvernail sûr', 'Steady Rudder'), Tr('+1 % de perles gagnées', '+1% pearls earned'), pearl: 1),
      _MinorSpec(Tr('Coque lustrée', 'Polished Hull'), Tr('+5 % d\'or de la flotte', '+5% fleet gold'), fleet: 5),
      _MinorSpec(Tr('Cale rangée', 'Tidy Hold'), Tr('+5 % d\'or de la flotte', '+5% fleet gold'), fleet: 5),
      _MinorSpec(Tr('Vent favorable', 'Fair Wind'), Tr('+4 % flotte et +1 % perles', '+4% fleet and +1% pearls'), fleet: 4, pearl: 1),
      _MinorSpec(Tr('Pavillon haut', 'High Flag'), Tr('+6 % d\'or de la flotte', '+6% fleet gold'), fleet: 6),
      _MinorSpec(Tr('Rame cadencée', 'Rhythmic Oar'), Tr('+5 % d\'or de la flotte', '+5% fleet gold'), fleet: 5),
      _MinorSpec(Tr('Compas d\'argent', 'Silver Compass'), Tr('+2 % de perles gagnées', '+2% pearls earned'), pearl: 2),
      _MinorSpec(Tr('Pont élargi', 'Wider Deck'), Tr('+6 % d\'or de la flotte', '+6% fleet gold'), fleet: 6),
      _MinorSpec(Tr('Marée amie', 'Friendly Tide'), Tr('+5 % flotte et +2 % or', '+5% fleet and +2% gold'), fleet: 5, gold: 2),
      _MinorSpec(Tr('Convoi fidèle', 'Loyal Convoy'), Tr('+7 % d\'or de la flotte', '+7% fleet gold'), fleet: 7),
      _MinorSpec(Tr('Mât renforcé', 'Reinforced Mast'), Tr('+7 % d\'or de la flotte', '+7% fleet gold'), fleet: 7),
      _MinorSpec(Tr('Nacre fine', 'Fine Nacre'), Tr('+2 % de perles gagnées', '+2% pearls earned'), pearl: 2),
      _MinorSpec(Tr('Armada dorée', 'Golden Armada'), Tr('+8 % d\'or de la flotte', '+8% fleet gold'), fleet: 8),
      _MinorSpec(Tr('Horizon libre', 'Free Horizon'), Tr('+8 % d\'or de la flotte', '+8% fleet gold'), fleet: 8),
    ],
    ConstellationSector.combat: [
      _MinorSpec(Tr('Poigne ferme', 'Firm Grip'), Tr('+2 % de jauge gagnée', '+2% gauge gained'), gain: 2),
      _MinorSpec(Tr('Ligne solide', 'Sturdy Line'), Tr('-2 % de perte sur erreur', '-2% loss on mistakes'), guard: 2),
      _MinorSpec(Tr('Mer d\'huile', 'Dead Calm'), Tr('Jauge qui fuit 2 % moins vite', 'Gauge drains 2% slower'), drain: 2),
      _MinorSpec(Tr('Coup de moulinet', 'Reel Jerk'), Tr('+2 % de jauge gagnée', '+2% gauge gained'), gain: 2),
      _MinorSpec(Tr('Nœud marin', 'Sailor\'s Knot'), Tr('-3 % de perte sur erreur', '-3% loss on mistakes'), guard: 3),
      _MinorSpec(Tr('Patience', 'Patience'), Tr('Jauge qui fuit 2 % moins vite', 'Gauge drains 2% slower'), drain: 2),
      _MinorSpec(Tr('Prise sûre', 'Sure Catch'), Tr('+3 % de jauge gagnée', '+3% gauge gained'), gain: 3),
      _MinorSpec(Tr('Cuir épais', 'Thick Leather'), Tr('-2 % de perte sur erreur', '-2% loss on mistakes'), guard: 2),
      _MinorSpec(Tr('Ligne lestée', 'Weighted Line'), Tr('Jauge qui fuit 3 % moins vite', 'Gauge drains 3% slower'), drain: 3),
      _MinorSpec(Tr('Main de harponneur', 'Harpooner\'s Hand'), Tr('+2 % de jauge gagnée', '+2% gauge gained'), gain: 2),
      _MinorSpec(Tr('Rempart', 'Bulwark'), Tr('-3 % de perte sur erreur', '-3% loss on mistakes'), guard: 3),
      _MinorSpec(Tr('Souffle du duel', 'Duelist\'s Breath'), Tr('+2 % de jauge gagnée et jauge qui fuit 1 % moins vite', '+2% gauge gained and gauge drains 1% slower'), gain: 2, drain: 1),
      _MinorSpec(Tr('Sang-froid', 'Cool Head'), Tr('-3 % de perte sur erreur', '-3% loss on mistakes'), guard: 3),
      _MinorSpec(Tr('Force des marées', 'Tidal Force'), Tr('+3 % de jauge gagnée', '+3% gauge gained'), gain: 3),
      _MinorSpec(Tr('Ténacité', 'Tenacity'), Tr('Jauge qui fuit 3 % moins vite', 'Gauge drains 3% slower'), drain: 3),
    ],
    ConstellationSector.collection: [
      _MinorSpec(Tr('Éclat rare', 'Rare Gleam'), Tr('+2 % chance de variante', '+2% variant chance'), variant: 2),
      _MinorSpec(Tr('Gène vif', 'Lively Gene'), Tr('+3 % chance de mutation', '+3% mutation chance'), mutation: 3),
      _MinorSpec(Tr('Paillette fine', 'Fine Glitter'), Tr('+2 % chance de variante', '+2% variant chance'), variant: 2),
      _MinorSpec(Tr('Nuance secrète', 'Secret Shade'), Tr('+3 % chance de variante', '+3% variant chance'), variant: 3),
      _MinorSpec(Tr('Spore marine', 'Sea Spore'), Tr('+4 % chance de mutation', '+4% mutation chance'), mutation: 4),
      _MinorSpec(Tr('Prisme d\'eau', 'Water Prism'), Tr('+3 % chance de variante', '+3% variant chance'), variant: 3),
      _MinorSpec(Tr('Marque sauvage', 'Wild Mark'), Tr('+4 % chance de mutation', '+4% mutation chance'), mutation: 4),
      _MinorSpec(Tr('Aura stellaire', 'Stellar Aura'), Tr('+2 % var. et +2 % mut.', '+2% var. and +2% mut.'), variant: 2, mutation: 2),
      _MinorSpec(Tr('Halo nacré', 'Pearly Halo'), Tr('+4 % chance de variante', '+4% variant chance'), variant: 4),
      _MinorSpec(Tr('Séquence rare', 'Rare Sequence'), Tr('+5 % chance de mutation', '+5% mutation chance'), mutation: 5),
      _MinorSpec(Tr('Reflet cosmique', 'Cosmic Glint'), Tr('+4 % chance de variante', '+4% variant chance'), variant: 4),
      _MinorSpec(Tr('Écho chromé', 'Chrome Echo'), Tr('+4 % var. et +3 % mut.', '+4% var. and +3% mut.'), variant: 4, mutation: 3),
      _MinorSpec(Tr('Veine d\'iris', 'Iris Vein'), Tr('+5 % chance de variante', '+5% variant chance'), variant: 5),
      _MinorSpec(Tr('Chimère douce', 'Gentle Chimera'), Tr('+6 % chance de mutation', '+6% mutation chance'), mutation: 6),
      _MinorSpec(Tr('Aurore rare', 'Rare Aurora'), Tr('+5 % chance de variante', '+5% variant chance'), variant: 5),
    ],
  };

  const notables = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec(Tr('Bourse scintillante', 'Shimmering Purse'), Tr('+20 % d\'or, +15 % d\'XP et un 2e emplacement d\'appât', '+20% gold, +15% XP and a 2nd bait slot'), gold: 20, xp: 15, doubleBait: true),
    ConstellationSector.plongee: _MajorSpec(Tr('Peau de corail', 'Coral Skin'), Tr('1 choc ignoré de plus, +6 s d\'air et +6 % descente', '1 more ignored hit, +6 s of air and +6% descent'), freeHits: 1, air: 6, descent: 6),
    ConstellationSector.chasse: _MajorSpec(Tr('Perles des géants', 'Pearls of the Giants'), Tr('+3 perles par boss vaincu et +15 % or/écailles boss', '+3 pearls per boss beaten and +15% boss gold and scales'), bossPearls: 3, bossLoot: 15),
    ConstellationSector.flotte: _MajorSpec(Tr('Navigation inter-mondes', 'Cross-World Sailing'), Tr('La flotte peut pêcher dans les mondes débloqués', 'The fleet can fish in every unlocked world'), interWorld: true),
    ConstellationSector.combat: _MajorSpec(Tr('Instinct du duel', 'Dueling Instinct'), Tr('+6 % de jauge gagnée et -8 % de perte sur erreur', '+6% gauge gained and -8% loss on mistakes'), gain: 6, guard: 8),
    ConstellationSector.collection: _MajorSpec(Tr('Œil avisé', 'Wise Eye'), Tr('+1 choix de carte et +10 % variantes', '+1 card choice and +10% variants'), extraChoices: 1, variant: 10),
  };

  const notables2 = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec(Tr('Veine royale', 'Royal Vein'), Tr('+25 % d\'or, +10 % d\'XP, +30 % d\'écailles et +10 % de perles', '+25% gold, +10% XP, +30% scales and +10% pearls'), gold: 25, xp: 10, scale: 30, pearl: 10),
    ConstellationSector.plongee: _MajorSpec(Tr('Départs rapides', 'Quick Starts'), Tr('Débloque les départs différés à 300, 800 et 1200\u00A0m', 'Unlocks deep starts at 300, 800 and 1200\u00A0m'), startDepthUnlocks: [300, 800, 1200]),
    ConstellationSector.chasse: _MajorSpec(Tr('Marque du Léviathan', 'Mark of the Leviathan'), Tr('+2 perles boss et +20 % or/écailles boss', '+2 boss pearls and +20% boss gold and scales'), bossPearls: 2, bossLoot: 20),
    ConstellationSector.flotte: _MajorSpec(Tr('Route marchande', 'Trade Route'), Tr('+25 % d\'or de la flotte et +6 % perles', '+25% fleet gold and +6% pearls'), fleet: 25, pearl: 6),
    ConstellationSector.combat: _MajorSpec(Tr('Ligne d\'acier', 'Steel Line'), Tr('-10 % de perte sur erreur et jauge qui fuit 10 % moins vite', '-10% loss on mistakes and the gauge drains 10% slower'), guard: 10, drain: 10),
    ConstellationSector.collection: _MajorSpec(Tr('Chroma astral', 'Astral Chroma'), Tr('+15 % variantes et +15 % mutations', '+15% variants and +15% mutations'), variant: 15, mutation: 15),
  };

  const notables3 = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec(Tr('Trésor du zénith', 'Treasure of the Zenith'), Tr('+30 % d\'or, +20 % d\'XP, +25 % d\'écailles et +12 % de perles', '+30% gold, +20% XP, +25% scales and +12% pearls'), gold: 30, xp: 20, scale: 25, pearl: 12),
    ConstellationSector.plongee: _MajorSpec(Tr('Sonde abyssale', 'Abyssal Probe'), Tr('+20 % d\'or, +15 % écailles et +8 % perles', '+20% gold, +15% scales and +8% pearls'), gold: 20, scale: 15, pearl: 8),
    ConstellationSector.chasse: _MajorSpec(Tr('Chasse céleste', 'Celestial Hunt'), Tr('+3 perles boss et +25 % or/écailles boss', '+3 boss pearls and +25% boss gold and scales'), bossPearls: 3, bossLoot: 25),
    ConstellationSector.flotte: _MajorSpec(Tr('Escadre stellaire', 'Stellar Squadron'), Tr('+30 % d\'or de la flotte et +10 % or', '+30% fleet gold and +10% gold'), fleet: 30, gold: 10),
    ConstellationSector.combat: _MajorSpec(Tr('Dernier filin', 'Last Line'), Tr('1 seconde chance contre les boss et +6 % de jauge gagnée', '1 second chance against bosses and +6% gauge gained'), chances: 1, gain: 6),
    ConstellationSector.collection: _MajorSpec(Tr('Constellation rare', 'Rare Constellation'), Tr('+20 % variantes et +20 % mutations', '+20% variants and +20% mutations'), variant: 20, mutation: 20),
  };

  const keystones = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec(Tr('Cœur d\'or', 'Heart of Gold'), Tr('+45 % d\'or, +25 % d\'XP, +45 % d\'écailles, +30 % de perles et +10 % de nacre noir', '+45% gold, +25% XP, +45% scales, +30% pearls and +10% black nacre'),
        gold: 45, xp: 25, scale: 45, pearl: 30, nacre: 10),
    ConstellationSector.plongee: _MajorSpec(Tr('Maître des abysses', 'Master of the Abyss'), Tr('Débloque les départs différés à 2000 et 3000\u00A0m', 'Unlocks deep starts at 2000 and 3000\u00A0m'), startDepthUnlocks: [2000, 3000]),
    ConstellationSector.chasse: _MajorSpec(Tr('Instinct de chasseur', 'Hunter\'s Instinct'), Tr('+5 perles par boss, +30 % or/écailles boss et +1 pouvoir', '+5 pearls per boss, +30% boss gold and scales and +1 power'), bossPearls: 5, bossLoot: 30, extraPower: 1),
    ConstellationSector.flotte: _MajorSpec(Tr('Cales sans fond', 'Bottomless Holds'), Tr('+40 % d\'or de la flotte, +1 place, +10 % nacre noir et tous les bateaux en ramènent en excursion', '+40% fleet gold, +1 slot, +10% black nacre and every boat brings some back from expeditions'),
        fleet: 40, cardSlots: 1, nacre: 10, allBoatsNacre: true),
    ConstellationSector.combat: _MajorSpec(Tr('Temps suspendu', 'Suspended Time'), Tr('Le temps ralentit de 10 % pendant les boss, et +6 % de jauge gagnée', 'Time slows by 10% during bosses, and +6% gauge gained'), slow: 10, gain: 6),
    ConstellationSector.collection: _MajorSpec(Tr('Étoile éternelle', 'Eternal Star'), Tr('+1 choix de carte, +25 % var., +25 % mut. et +1 place', '+1 card choice, +25% var., +25% mut. and +1 slot'), extraChoices: 1, variant: 25, mutation: 25, cardSlots: 1),
  };

  ConstellationNode makeMajor(String id, _MajorSpec m, ConstellationSector sector, ConstellationTier tier, double x, double y, int cost, List<String> nb) =>
      ConstellationNode(
        id: id,
        label: m._label,
        description: m._desc,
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
        combatGain: m.gain,
        combatGuard: m.guard,
        combatDrain: m.drain,
        combatSlow: m.slow,
        combatChances: m.chances,
      );

  final nodes = <ConstellationNode>[
    ConstellationNode(
      id: 'core',
      label: Tr('Étoile du Port', 'Star of the Port'),
      description: Tr('Point de départ des Constellations. Choisis une des 6 voies.', 'Starting point of the Constellations. Choose one of the 6 paths.'),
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
          label: outer ? Tr('${spec._label.fr} II', '${spec._label.en} II') : spec._label,
          description: outer ? Tr('${spec._desc.fr} (renforcé)', '${spec._desc.en} (enhanced)') : spec._desc,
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
          combatGain: outer ? spec.gain * 1.5 : spec.gain,
          combatGuard: outer ? spec.guard * 1.5 : spec.guard,
          combatDrain: outer ? spec.drain * 1.5 : spec.drain,
        ));
      }
    }
  }

  // 6 nœuds hybrides au milieu des branches (seule liaison entre deux secteurs voisins hors centre).
  final bridges = <_MajorSpec>[
    const _MajorSpec(Tr('Courant doré', 'Golden Current'), Tr('+25 % d\'or de vente\n+8 s d\'air\n+8 % de vitesse de descente', '+25% sale gold\n+8 s of air\n+8% descent speed'),
        gold: 25, air: 8, descent: 8),
    const _MajorSpec(Tr('Harpon des profondeurs', 'Harpoon of the Deep'), Tr('+8 s d\'air\n+8 % de vitesse de descente\n+25 % d\'or et d\'écailles des boss', '+8 s of air\n+8% descent speed\n+25% boss gold and scales'),
        air: 8, descent: 8, bossLoot: 25),
    const _MajorSpec(Tr('Chasseurs du large', 'Open Sea Hunters'), Tr('+25 % d\'or et d\'écailles des boss\n+30 % d\'or de la flotte\n+10 % de perles', '+25% boss gold and scales\n+30% fleet gold\n+10% pearls'),
        bossLoot: 25, fleet: 30, pearl: 10),
    const _MajorSpec(Tr('Convoi cuirassé', 'Armoured Convoy'), Tr('+30 % d\'or de la flotte\n+25 % d\'écailles\n+8 % de perles\n-8 % de perte sur erreur contre les boss', '+30% fleet gold\n+25% scales\n+8% pearls\n-8% loss on mistakes against bosses'),
        fleet: 30, scale: 25, pearl: 8, guard: 8),
    const _MajorSpec(Tr('Trophée prismatique', 'Prismatic Trophy'), Tr('+25 % d\'écailles\n+8 % de perles\n+15 % de chance de variante\n+15 % de chance de mutation\n+6 % de jauge gagnée contre les boss', '+25% scales\n+8% pearls\n+15% variant chance\n+15% mutation chance\n+6% gauge gained against bosses'),
        scale: 25, pearl: 8, variant: 15, mutation: 15, gain: 6),
    const _MajorSpec(Tr('Collection royale', 'Royal Collection'), Tr('+25 % d\'or de vente\n+15 % de chance de variante\n+15 % de chance de mutation', '+25% sale gold\n+15% variant chance\n+15% mutation chance'),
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
        id: na.id, label: na._label, description: na._description, sector: na.sector, tier: na.tier,
        x: na.x, y: na.y, cost: na.cost, neighbors: [...na.neighbors, bid],
        goldPct: na.goldPct, xpPct: na.xpPct, scalePct: na.scalePct, nacrePct: na.nacrePct, pearlPct: na.pearlPct,
        airSec: na.airSec, descentPct: na.descentPct, freeHits: na.freeHits, bossLootPct: na.bossLootPct,
        bossPearls: na.bossPearls, fleetPct: na.fleetPct, variantPct: na.variantPct, mutationPct: na.mutationPct,
        extraPowerUses: na.extraPowerUses, cardSlots: na.cardSlots, extraChoices: na.extraChoices,
        doubleBait: na.doubleBait, interWorldFleet: na.interWorldFleet, allBoatsNacre: na.allBoatsNacre,
        startDepthUnlock: na.startDepthUnlock, startDepthUnlocks: na.startDepthUnlocks,
        combatGain: na.combatGain, combatGuard: na.combatGuard, combatDrain: na.combatDrain, combatSlow: na.combatSlow, combatChances: na.combatChances,
      );
    }
    if (bIdx >= 0) {
      final nb = nodes[bIdx];
      nodes[bIdx] = ConstellationNode(
        id: nb.id, label: nb._label, description: nb._description, sector: nb.sector, tier: nb.tier,
        x: nb.x, y: nb.y, cost: nb.cost, neighbors: [...nb.neighbors, bid],
        goldPct: nb.goldPct, xpPct: nb.xpPct, scalePct: nb.scalePct, nacrePct: nb.nacrePct, pearlPct: nb.pearlPct,
        airSec: nb.airSec, descentPct: nb.descentPct, freeHits: nb.freeHits, bossLootPct: nb.bossLootPct,
        bossPearls: nb.bossPearls, fleetPct: nb.fleetPct, variantPct: nb.variantPct, mutationPct: nb.mutationPct,
        extraPowerUses: nb.extraPowerUses, cardSlots: nb.cardSlots, extraChoices: nb.extraChoices,
        doubleBait: nb.doubleBait, interWorldFleet: nb.interWorldFleet, allBoatsNacre: nb.allBoatsNacre,
        startDepthUnlock: nb.startDepthUnlock, startDepthUnlocks: nb.startDepthUnlocks,
        combatGain: nb.combatGain, combatGuard: nb.combatGuard, combatDrain: nb.combatDrain, combatSlow: nb.combatSlow, combatChances: nb.combatChances,
      );
    }
  }
  return nodes;
}

/// --- Plongées Maudites (Ascension 6) ---
enum Curse {
  nuitNoire(Tr('Nuit noire', 'Dark Night'), Tr('Lumière réduite de 55 %', 'Light reduced by 55%'), Tr('+40 % écailles & variantes', '+40% scales & variants')),
  eauxDechainees(Tr('Eaux déchaînées', 'Raging Waters'), Tr('Poissons plus vifs, moins nombreux et chocs plus coûteux', 'Livelier and fewer fish, costlier hits'), Tr('+50 % or & XP', '+50% gold & XP')),
  sansFilet(Tr('Sans filet', 'No Safety Net'), Tr('Aucun pouvoir actif pendant la plongée', 'No active power during the dive'), Tr('+50 % perles boss & coffres', '+50% boss pearls & chests')),
  pressionMortelle(Tr('Pression mortelle', 'Deadly Pressure'), Tr('Temps d\'air réduit de 35 %', 'Air time reduced by 35%'), Tr('+75 % poissons rares+', '+75% rare+ fish'));

  const Curse(this._label, this._penalty, this._reward);
  final Tr _label, _penalty, _reward;
  String get label => _label.text;
  String get penalty => _penalty.text;
  String get reward => _reward.text;
}

/// Défis d'ascension : choisis avant de repartir au niveau 1, tenus jusqu'à l'ascension suivante.
/// Le niveau atteint au moment de l'ascension donne le rang : un cycle long en valide plusieurs d'un coup.
/// Chaque rang ajoute un bonus permanent.
enum Oath {
  mainsNues(Tr('Mains nues', 'Bare Hands'), Tr('Aucun pouvoir en plongée', 'No power when diving'), Tr('d\'XP', 'XP')),
  souffleCourt(Tr('Souffle court', 'Short Breath'), Tr('30 % d\'air en moins, départ différé interdit', '30% less air, no deep start'), Tr('d\'air', 'of air')),
  plein(Tr('Pleine vitesse', 'Full Speed'), Tr('Tout le jeu va 1,3 fois plus vite, boss compris', 'The whole game runs 1.3 times faster, bosses included'), Tr('d\'or', 'gold')),
  mainLegere(Tr('Main légère', 'Light Hand'), Tr('10 cartes équipées au maximum', '10 equipped cards at most'), Tr('d\'écailles', 'scales'));

  const Oath(this._label, this._penalty, this._gain);

  /// [gain] : ce que le bonus augmente (« d'or »…).
  final Tr _label, _penalty, _gain;
  String get label => _label.text;
  String get penalty => _penalty.text;
  String get gain => _gain.text;

  static const airMult = 0.7, speed = 1.3;
  static const lightHandSlots = 10;

  /// Niveau à atteindre pour chaque rang, le même pour tous les défis et tous les joueurs.
  static const rankLevels = [100, 1000, 5000, 25000, 100000];
  static const rankNames = ['I', 'II', 'III', 'IV', 'V'];
  static int get maxRank => rankLevels.length;
  static const _percent = [10, 15, 25, 40, 100];
  static const _seconds = [3, 5, 7, 10, 20];

  /// Les paliers d'avant le format 33 : ce qu'ils ont rapporté reste acquis (voir `Player.oathOld`).
  static const _oldLevels = [100, 250, 600, 1500, 4000];
  static const _oldPercent = [10, 15, 25, 40, 75];
  static const _oldSeconds = [3, 5, 7, 10, 15];

  /// Niveau qu'atteignait l'ancien rang [rank], et bonus total qu'il donnait.
  static int oldRankLevel(int rank) => _oldLevels[rank.clamp(1, _oldLevels.length) - 1];
  int oldBonus(int rank) => (this == souffleCourt ? _oldSeconds : _oldPercent).take(rank).fold(0, (a, b) => a + b);
  int bonusAt(int rank) => rankGains.take(rank).fold(0, (a, b) => a + b);

  /// Niveau des conditions de bateaux (volcan, astral).
  static const skinLevel = 4000;

  /// Ce qu'ajoute chaque rang : des pour cent, ou des secondes pour l'air.
  List<int> get rankGains => this == souffleCourt ? _seconds : _percent;
  String get unit => this == souffleCourt ? ' s' : pct;

  /// Rang obtenu en faisant l'ascension au niveau [level] (0 : aucun).
  static int rankAt(int level) => rankLevels.where((l) => level >= l).length;

  /// Défi enregistré sous ce nom. « Mer agitée » (les chocs) est devenu « Pleine vitesse ».
  static Oath? byName(Object? name) => name == 'merAgitee' ? plein : values.where((o) => o.name == name).firstOrNull;
}

/// L'ensemble des bêta-testeurs ('beta' dans chaque catégorie) : à qui avait une partie avant la sortie, pour toujours.
const betaSkinsDrawn = true;

/// Vaisseau d'abordage, numéro un et hameçon cœur : leurs rien ne s'y gagne si ce drapeau est coupé.
const duelSkinsDrawn = true;

/// Habillages du bateau principal, gagnés par les succès et les défis. Rien à acheter, rien à perdre.
enum BoatSkin {
  classique(Tr('Le chalutier', 'The Trawler'), Tr('Le bateau de toujours', 'The good old boat'), SkinGoal.aucun, 0),
  pirate(Tr('Le pirate', 'The Pirate'), Tr('Ramasse 30 succès', 'Collect 30 achievements'), SkinGoal.succes, 30),
  banquise(Tr('La banquise', 'The Ice Floe'), Tr('Fais une ascension avec au moins un défi', 'Ascend once with at least one challenge'), SkinGoal.defi, 1),
  volcan(Tr('Le volcan', 'The Volcano'), Tr('Fais une ascension au niveau 4000 avec un défi', 'Ascend at level 4000 with a challenge on'), SkinGoal.rangMax, Oath.skinLevel),
  astral(Tr('L\'astral', 'The Astral'), Tr('Fais une ascension au niveau 4000 avec les 4 défis à la fois', 'Ascend at level 4000 with all 4 challenges at once'),
      SkinGoal.quatreDefis, 4000),
  equipage(Tr('Le navire d\'équipage', 'The Crew Ship'), Tr('Atteins le niveau 10 avec un équipage', 'Reach level 10 with a crew'), SkinGoal.equipage, crewBoatLevel),
  amiral(Tr('Le vaisseau amiral', 'The Flagship'), Tr('Atteins le niveau 20 avec un équipage', 'Reach level 20 with a crew'), SkinGoal.equipage, crewBoat2Level),
  radeau(Tr('Le radeau', 'The Raft'), Tr('Ouvre 5 bassins à l\'aquarium', 'Open 5 aquarium tanks'), SkinGoal.bassins, 5),
  mediterraneen(Tr('Le méditerranéen', 'The Mediterranean'), Tr('Plante un fanion d\'or sur 5 lieux du port', 'Raise a gold pennant on 5 places in the harbor'), SkinGoal.fanionsOr, 5),
  epave(Tr('L\'épave', 'The Wreck'), Tr('Gagne 20 étoiles de monuments', 'Earn 20 monument stars'), SkinGoal.monuments, 20),
  viking(Tr('Le drakkar', 'The Longship'), Tr('Bats les 64 boss en mode Apex', 'Beat all 64 bosses in Apex mode'), SkinGoal.apexTous, 64),
  devoreur(Tr('Le dévoreur d\'étoiles', 'The Star Eater'), Tr('Réussis le niveau 20 en coop', 'Beat co-op level 20'), SkinGoal.coop, 20),
  canot(Tr('Le canot verni', 'The Varnished Canoe'), Tr('Gagne 3 étoiles contre 30 boss', 'Earn 3 stars against 30 bosses'), SkinGoal.boss3, 30),
  sousmarin(Tr('Le sous-marin jaune', 'The Yellow Submarine'), Tr('Descends 10 fois à plus de 2 000 m', 'Dive past 2,000 m 10 times'), SkinGoal.profondes, 10),
  canard(Tr('Le canard géant', 'The Giant Duck'), Tr('Réussis une prise parfaite 10 plongées de suite', 'Make a perfect catch 10 dives in a row'), SkinGoal.parfaites, 10),
  arene(Tr('La galère du champion', 'The Champion Galley'), Tr('Enchaîne 64 boss au défilé, les quatre mers ajoutées', 'Beat 64 gauntlet bosses, all four seas added up'), SkinGoal.defileTotal, 64),
  compagnons(Tr('L\'arche des compagnons', 'The Companions\' Ark'), Tr('Succès « La fine équipe »', '“The Dream Team” achievement'), SkinGoal.aucun, 0, 'cent_compagnons'),
  machoire(Tr('La mâchoire', 'The Jaws'), Tr('Succès « Au sommet de la chaîne »', '“Apex of the Apex” achievement'), SkinGoal.aucun, 0, 'cent_apex'),
  ivoire(Tr('Le galion d\'ivoire', 'The Ivory Galleon'), Tr('Succès « Sans faute »', '“Flawless” achievement'), SkinGoal.aucun, 0, 'cent_etoiles'),
  portFlottant(Tr('Le port flottant', 'The Floating Harbor'), Tr('Succès « Le port parfait »', '“The Perfect Harbor” achievement'), SkinGoal.aucun, 0, 'cent_port'),
  koi(Tr('La carpe koï', 'The Koi'), Tr('Succès « Sur le bout des doigts »', '“Know Them by Heart” achievement'), SkinGoal.aucun, 0, 'cent_maitrise'),
  guerrier(Tr('Le navire du lion', 'The Lion Ship'), Tr('Succès « Cœur de lion » : gagne 100 combats de boss', '“Lion Heart” achievement: win 100 boss fights'), SkinGoal.aucun, 0, 'skin_guerrier'),
  samourai(Tr('La jonque des tempêtes', 'The Storm Junk'), Tr('Succès « L\'œil du cyclone » : fais un combo de 150', '“Eye of the Storm” achievement: reach a combo of 150'), SkinGoal.aucun, 0, 'skin_samourai'),
  glace(Tr('Le vaisseau de givre', 'The Frost Ship'), Tr('Succès « Plus vieux que la banquise » : atteins le niveau 100 000', '“Older than the Ice” achievement: reach level 100,000'), SkinGoal.aucun, 0, 'skin_glace'),
  chat(Tr('Le chat-bateau', 'The Cat Boat'), Tr('Succès « La part du chat » : attrape 100 sardines', '“The Cat\'s Share” achievement: catch 100 sardines'), SkinGoal.aucun, 0, 'skin_chat'),
  loutre(Tr('La loutre sur le dos', 'The Floating Otter'), Tr('Succès « La bande de loutres » : pêche 100 poissons en coop', '“The Otter Gang” achievement: catch 100 fish in co-op'), SkinGoal.aucun, 0, 'skin_loutre'),
  capybara(Tr('Le bain du capybara', 'The Capybara Bath'), Tr('Succès « Sans se presser » : atteins le jour 14 de la série quotidienne', '“No Rush” achievement: reach day 14 of the daily streak'), SkinGoal.aucun, 0, 'skin_capybara'),
  requin(Tr('Le requin gonflable', 'The Inflatable Shark'), Tr('Succès « Bredouille et fier » : rentre 20 fois bredouille', '“Empty-Handed and Proud” achievement: come back empty-handed 20 times'), SkinGoal.aucun, 0, 'skin_requin'),
  ramen(Tr('Le bol de ramen', 'The Ramen Bowl'), Tr('Succès « Petit creux de minuit » : plonge 10 fois entre minuit et 5 h', '“Midnight Snack” achievement: dive 10 times between midnight and 5 a.m.'), SkinGoal.aucun, 0, 'skin_ramen'),
  souverain(Tr('Le Souverain des mers', 'The Sovereign of the Seas'), Tr('Succès « Souverain des mers » : bats les 64 boss en mode Apex dans la même ascension', '“Ruler of the Seas” achievement: beat all 64 bosses in Apex mode within one ascension'), SkinGoal.aucun, 0, 'skin_souverain'),
  maudit(Tr('Le vaisseau maudit', 'The Cursed Ship'), Tr('Succès « La malédiction » : ramasse tous les succès du jeu', '“The Curse” achievement: collect every achievement in the game'), SkinGoal.aucun, 0, 'skin_maudit'),
  beta(Tr('Le prototype', 'The Prototype'), Tr('Réservé aux bêta-testeurs, qui ont joué avant la sortie du jeu', 'Reserved for beta testers, who played before the game came out'), SkinGoal.beta, 1),
  abordage(Tr('Le vaisseau d\'abordage', 'The Boarding Ship'), Tr('Gagne un Abordage avec ton équipage, en ayant joué', 'Win a Boarding with your crew, having played'), SkinGoal.abordage, 1);

  const BoatSkin(this._label, this._how, this.goalKind, this.goal, [this.cent]);

  /// Le succès qui donne ce skin (s'il y en a un). Son objectif est celui du succès (`Player.centGoal`).
  final String? cent;
  final Tr _label, _how;
  String get label => _label.text;
  String get how => _how.text;
  final SkinGoal goalKind;
  final int goal;
}

/// `quatreDefis` : le plus haut niveau d'une ascension faite avec les quatre défis à la fois.
/// `quatreDefis` : le plus haut niveau d'une ascension faite avec les quatre défis à la fois.
enum SkinGoal { aucun, succes, defi, rangMax, quatreDefis, equipage, region, carnet, bassins, prises, coop, errants, medaillesOr, marins, cartesMax, flotte, constellations, bathyscaphe, sardine, fanionsOr, monuments, apexTous, plongees, geant, mutations, etoiles, defile, grosses, ascensions, livraisons, groupe, bancs, maitrises, quetes, recoltes, bravos, coffresEquipage, jours, filet, compagnons, boss3, profondes, parfaites, defileTotal, beta, abordage, classement, aides }

/// Qui pêche sur le bateau. Chacun va sur n'importe lequel. [marin] (« celui du bateau ») n'est plus proposé : il reste
/// pour lire les anciennes parties et les joueurs pas encore à jour.
enum CharSkin {
  marin(Tr('Le marin du bateau', 'The boat\'s own sailor'), Tr('Chaque bateau garde le sien', 'Each boat keeps its own')),
  classique(Tr('Le vieux marin', 'The Old Sailor'), Tr('Le marin de toujours', 'The good old sailor')),
  pirate(Tr('Le vieux pirate', 'The Old Pirate'), Tr('Offert avec le bateau pirate', 'Comes with the Pirate boat'), boat: BoatSkin.pirate),
  banquise(Tr('Le vieux des glaces', 'The Old Iceman'), Tr('Offert avec le bateau banquise', 'Comes with the Ice Floe boat'), boat: BoatSkin.banquise),
  volcan(Tr('Le vieux forgeron', 'The Old Smith'), Tr('Offert avec le bateau volcan', 'Comes with the Volcano boat'), boat: BoatSkin.volcan),
  astral(Tr('Le vieux magicien', 'The Old Wizard'), Tr('Offert avec le bateau astral', 'Comes with the Astral boat'), boat: BoatSkin.astral),
  ado(Tr('L\'ado', 'The Teenager'), Tr('Atteins la page 10 du carnet de bord', 'Reach page 10 of the logbook'), kind: SkinGoal.carnet, goal: 9),
  grandMere(Tr('La grand-mère', 'Grandma'), Tr('Attrape une sardine de couleur alternative et une sardine zébrée', 'Catch an alternate-color sardine and a striped sardine'), kind: SkinGoal.sardine, goal: 2),
  forbanne(Tr('La femme pirate', 'The Buccaneer'), Tr('Ramène le requin squelette', 'Bring back the skeleton shark'), kind: SkinGoal.errants, goal: 1),
  cuisinier(Tr('Le cuisinier', 'The Cook'), Tr('Gagne 4 médailles d\'or à la plongée de la semaine', 'Win 4 gold medals in the weekly dive'), kind: SkinGoal.medaillesOr, goal: 4),
  squelette(Tr('Le squelette', 'The Skeleton'), Tr('Monte 20 cartes au niveau maximum', 'Max out 20 cards'), kind: SkinGoal.cartesMax, goal: 20),
  viking(Tr('Le viking', 'The Viking'), Tr('Possède les 8 bateaux de la flotte', 'Own all 8 fleet boats'), kind: SkinGoal.flotte, goal: 8),
  astronaute(Tr('L\'astronaute', 'The Astronaut'), Tr('Gagne les 100 étoiles de constellation', 'Earn all 100 constellation stars'), kind: SkinGoal.constellations, goal: 100),
  scaphandrier(Tr('Le scaphandrier', 'The Deep-Sea Diver'), Tr('Monte le bathyscaphe à l\'étape 4', 'Upgrade the bathyscaphe to stage 4'), kind: SkinGoal.bathyscaphe, goal: 4),
  cire(Tr('Le ciré jaune', 'The Yellow Raincoat'), Tr('Joue 30 jours différents', 'Play on 30 different days'), kind: SkinGoal.jours, goal: 30),
  chat(Tr('Le chat', 'The Cat'), Tr('Remonte 13 poissons en une seule plongée', 'Bring up 13 fish in a single dive'), kind: SkinGoal.filet, goal: 13),
  robot(Tr('Le petit robot', 'The Little Robot'), Tr('Monte 3 compagnons au niveau 10', 'Raise 3 companions to level 10'), kind: SkinGoal.compagnons, goal: 3),
  championne(Tr('La championne', 'The Champion'), Tr('Termine le défilé des 16 boss d\'un monde', 'Clear the 16-boss gauntlet of one world'), kind: SkinGoal.defile, goal: 16),
  manchot(Tr('Le manchot', 'The Penguin'), Tr('Fais 300 plongées', 'Do 300 dives'), kind: SkinGoal.plongees, goal: 300),
  loutre(Tr('La loutre', 'The Otter'), Tr('Complète la collection de 6 régions au bestiaire', 'Complete 6 region collections in the bestiary'), kind: SkinGoal.region, goal: 6),
  grenouille(Tr('La grenouille', 'The Frog'), Tr('Fais 50 récoltes au port', 'Collect 50 times in the harbor'), kind: SkinGoal.recoltes, goal: 50),
  chevalier(Tr('Le chevalier', 'The Knight'), Tr('Ramasse 60 succès', 'Collect 60 achievements'), kind: SkinGoal.succes, goal: 60),
  ninja(Tr('La ninja', 'The Ninja'), Tr('Réussis une prise parfaite 20 plongées de suite', 'Make a perfect catch 20 dives in a row'), kind: SkinGoal.parfaites, goal: 20),
  bucheronne(Tr('La bûcheronne', 'The Lumberjack'), Tr('Livre 40 commandes au marchand', 'Fill 40 orders for the merchant'), kind: SkinGoal.livraisons, goal: 40),
  surfeur(Tr('Le surfeur', 'The Surfer'), Tr('Traverse 60 bancs de poissons sans rien toucher', 'Cross 60 schools of fish without touching any'), kind: SkinGoal.bancs, goal: 60),
  fillette(Tr('La petite à la bouée', 'The Girl with the Swim Ring'), Tr('Joue 7 jours différents', 'Play on 7 different days'), kind: SkinGoal.jours, goal: 7),
  apneiste(Tr('L\'apnéiste', 'The Freediver'), Tr('Descends 30 fois à plus de 2 000 m', 'Dive past 2,000 m 30 times'), kind: SkinGoal.profondes, goal: 30),
  sirene(Tr('La sirène', 'The Mermaid'), Tr('Succès « Les couleurs de la mer »', '“Colors of the Sea” achievement'), cent: 'cent_variantes_0'),
  chasseuse(Tr('La chasseuse préhistorique', 'The Prehistoric Huntress'), Tr('Succès « Les couleurs d\'antan »', '“Colors of the Past” achievement'), cent: 'cent_variantes_1'),
  gardienne(Tr('La gardienne du feu', 'The Fire Keeper'), Tr('Succès « Les couleurs du feu »', '“Colors of Fire” achievement'), cent: 'cent_variantes_2'),
  visiteur(Tr('Le visiteur des étoiles', 'The Star Visitor'), Tr('Succès « Les couleurs des astres »', '“Colors of the Stars” achievement'), cent: 'cent_variantes_3'),
  atlante(Tr('La prêtresse d\'Atlantide', 'The Priestess of Atlantis'), Tr('Succès « Rien ne reste englouti »', '“Nothing Stays Sunken” achievement'), cent: 'cent_engloutis'),
  roi(Tr('Le roi des mers', 'The Sea King'), Tr('Offert avec le Souverain des mers', 'Comes with the Sovereign of the Seas'), boat: BoatSkin.souverain),
  guerrier(Tr('Le roi guerrier', 'The Warrior King'), Tr('Offert avec le navire du lion', 'Comes with the Lion Ship'), boat: BoatSkin.guerrier),
  samourai(Tr('Le samouraï des tempêtes', 'The Storm Samurai'), Tr('Offert avec la jonque des tempêtes', 'Comes with the Storm Junk'), boat: BoatSkin.samourai),
  glace(Tr('Le seigneur des glaces', 'The Ice Lord'), Tr('Offert avec le vaisseau de givre', 'Comes with the Frost Ship'), boat: BoatSkin.glace),
  maudit(Tr('Le capitaine maudit', 'The Cursed Captain'), Tr('Offert avec le vaisseau maudit', 'Comes with the Cursed Ship'), boat: BoatSkin.maudit),
  beta(Tr('Le mannequin d\'essai', 'The Test Dummy'), Tr('Offert avec le prototype', 'Comes with the Prototype'), boat: BoatSkin.beta),
  numeroUn(Tr('Le numéro un', 'Number One'), Tr('Sois premier d\'un classement', 'Rank first on a leaderboard'), kind: SkinGoal.classement, goal: 1);

  const CharSkin(this._label, this._how, {this.kind = SkinGoal.aucun, this.goal = 0, this.boat, this.cent});
  final String? cent;
  final Tr _label, _how;
  String get label => _label.text;
  String get how => boat == null ? _how.text : '${_how.text}${tr(' : ', ': ')}${boat!.how}';
  final SkinGoal kind;
  final int goal;
  final BoatSkin? boat;
}

/// Hameçons à gagner. Quatre viennent avec le bateau du même thème ; les autres suivent un compteur qui ne redescend
/// jamais, ou les boss préhistoriques différents déjà battus.
enum HookSkin {
  classique(Tr('L\'acier', 'Steel'), Tr('L\'hameçon de toujours', 'The good old hook')),
  corail(Tr('Le corail', 'The Coral'), Tr('Découvre 40 espèces', 'Discover 40 species'), metric: AchMetric.especes, goal: 40),
  bonbon(Tr('Le sucre d\'orge', 'The Candy Cane'), Tr('Remonte 1 000 coffres ou bouteilles', 'Bring up 1,000 chests or bottles'),
      metric: AchMetric.coffres, goal: 1000),
  mecanique(Tr('Le mécanique', 'The Clockwork'), Tr('Fais un combo de 40', 'Reach a combo of 40'), metric: AchMetric.combo, goal: 40),
  prehistorique(Tr('Le fossile', 'The Fossil'), Tr('Bats 5 boss différents de la mer préhistorique', 'Beat 5 different Prehistoric Sea bosses'), bossWorld: 1, goal: 5),
  or(Tr('L\'or', 'The Gold'), Tr('Gagne 1 milliard d\'or au total', 'Earn 1 billion gold in total'), metric: AchMetric.or, goal: 1000000000),
  abysses(Tr('L\'abyssal', 'The Abyssal'), Tr('Descends à 3 000 m', 'Dive to 3,000 m'), metric: AchMetric.profondeur, goal: 3000),
  pirate(Tr('Le pirate', 'The Pirate'), Tr('Offert avec le bateau pirate', 'Comes with the Pirate boat'), boat: BoatSkin.pirate),
  banquise(Tr('La glace', 'The Ice'), Tr('Offert avec le bateau banquise', 'Comes with the Ice Floe boat'), boat: BoatSkin.banquise),
  volcan(Tr('La lave', 'The Lava'), Tr('Offert avec le bateau volcan', 'Comes with the Volcano boat'), boat: BoatSkin.volcan),
  astral(Tr('L\'astral', 'The Astral'), Tr('Offert avec le bateau astral', 'Comes with the Astral boat'), boat: BoatSkin.astral),
  equipage(Tr('Le cristal d\'équipage', 'The Crew Crystal'), Tr('Atteins le niveau 15 avec un équipage', 'Reach level 15 with a crew'), goal: crewHookLevel),
  bambou(Tr('Le bambou', 'The Bamboo'), Tr('Complète la collection d\'une région au bestiaire', 'Complete a region collection in the bestiary'), kind: SkinGoal.region, goal: 1),
  arete(Tr('L\'arête', 'The Fishbone'), Tr('Attrape 2 000 poissons', 'Catch 2,000 fish'), kind: SkinGoal.prises, goal: 2000),
  ancre(Tr('L\'ancre rouillée', 'The Rusty Anchor'), Tr('Réussis le niveau 10 en coop', 'Beat co-op level 10'), kind: SkinGoal.coop, goal: 10),
  requin(Tr('La dent de requin', 'The Shark Tooth'), Tr('Recrute les 27 marins', 'Recruit all 27 sailors'), kind: SkinGoal.marins, goal: 27),
  quatreDefis(Tr('Les quatre défis', 'The Four Challenges'), Tr('Réussis une ascension avec les 4 défis à la fois', 'Ascend once with all 4 challenges at once'), kind: SkinGoal.quatreDefis, goal: 1),
  champion(Tr('Le trident du champion', 'The Champion Trident'), Tr('Enchaîne 5 boss au défilé', 'Beat 5 gauntlet bosses in a row'), kind: SkinGoal.defile, goal: 5),
  radeau(Tr('Le clou rouillé', 'The Rusty Nail'), Tr('Offert avec le radeau', 'Comes with the Raft'), boat: BoatSkin.radeau),
  mediterraneen(Tr('Le citron', 'The Lemon'), Tr('Offert avec le bateau méditerranéen', 'Comes with the Mediterranean boat'), boat: BoatSkin.mediterraneen),
  epave(Tr('L\'algue', 'The Seaweed'), Tr('Offert avec l\'épave', 'Comes with the Wreck'), boat: BoatSkin.epave),
  viking(Tr('Le dragon', 'The Dragon'), Tr('Offert avec le drakkar', 'Comes with the Viking boat'), boat: BoatSkin.viking),
  devoreur(Tr('L\'étoile dévorée', 'The Devoured Star'), Tr('Offert avec le bateau du dévoreur', 'Comes with the Star Eater boat'), boat: BoatSkin.devoreur),
  amiral(Tr('La cloche de l\'amiral', 'The Admiral Bell'), Tr('Offert avec le navire amiral', 'Comes with the Flagship'), boat: BoatSkin.amiral),
  cristal(Tr('Le cristal', 'The Crystal'), Tr('Encourage un ami en direct 25 fois', 'Cheer a friend live 25 times'), kind: SkinGoal.bravos, goal: 25),
  arcEnCiel(Tr('L\'arc-en-ciel', 'Rainbow'), Tr('Ouvre 10 coffres d\'équipage', 'Open 10 crew chests'), kind: SkinGoal.coffresEquipage, goal: 10),
  loupe(Tr('La loupe', 'The Magnifying Glass'), Tr('Succès « La mer au grand complet »', '“The Whole Sea” achievement'), cent: 'cent_especes'),
  tentacule(Tr('Le tentacule', 'The Tentacle'), Tr('Succès « Aucun ne manque »', '“Not One Missing” achievement'), cent: 'cent_boss'),
  planete(Tr('La planète', 'The Planet'), Tr('Succès « La tête dans les étoiles »', '“Head in the Stars” achievement'), cent: 'cent_constellations'),
  hippocampe(Tr('L\'hippocampe', 'The Seahorse'), Tr('Succès « Le grand aquarium »', '“The Grand Aquarium” achievement'), cent: 'cent_aquarium'),
  souverain(Tr('L\'hameçon du Souverain', 'The Sovereign Hook'), Tr('Offert avec le Souverain des mers', 'Comes with the Sovereign of the Seas'), boat: BoatSkin.souverain),
  guerrier(Tr('Le casque du guerrier', 'The Warrior\'s Helm'), Tr('Offert avec le navire du lion', 'Comes with the Lion Ship'), boat: BoatSkin.guerrier),
  samourai(Tr('La lame', 'The Blade'), Tr('Offert avec la jonque des tempêtes', 'Comes with the Storm Junk'), boat: BoatSkin.samourai),
  glace(Tr('La stalactite', 'The Icicle'), Tr('Offerte avec le vaisseau de givre', 'Comes with the Frost Ship'), boat: BoatSkin.glace),
  maudit(Tr('Le crâne maudit', 'The Cursed Skull'), Tr('Offert avec le vaisseau maudit', 'Comes with the Cursed Ship'), boat: BoatSkin.maudit),
  beta(Tr('Le trombone', 'The Paperclip'), Tr('Offert avec le prototype', 'Comes with the Prototype'), boat: BoatSkin.beta),
  coeur(Tr('Le cœur', 'The Heart'), Tr('Gagne 5 combats en répondant à un appel à l\'aide', 'Win 5 fights by answering a call for help'), kind: SkinGoal.aides, goal: 5);

  const HookSkin(this._label, this._how, {this.metric, this.bossWorld, this.goal = 0, this.boat, this.kind, this.cent});
  final String? cent;
  final Tr _label, _how;
  String get label => _label.text;

  /// Comment le gagner ; pour un hameçon offert avec un bateau, la condition du bateau suit.
  String get how => boat == null ? _how.text : '${_how.text}${tr(' : ', ': ')}${boat!.how}';
  final AchMetric? metric;

  /// Monde dont il faut battre [goal] boss différents.
  final int? bossWorld;
  final int goal;
  final BoatSkin? boat;
  final SkinGoal? kind;
}

/// Cannes, portées avec n'importe quel marin et bateau. La plupart viennent avec le bateau du même thème.
enum RodSkin {
  classique(Tr('Le bois', 'Wood'), Tr('La canne de toujours', 'The good old rod')),
  bambou(Tr('Le bambou', 'The Bamboo'), Tr('Fais ta première ascension', 'Ascend once'), kind: SkinGoal.ascensions, goal: 1),
  pirate(Tr('La pirate', 'The Pirate'), Tr('Offerte avec le bateau pirate', 'Comes with the Pirate boat'), boat: BoatSkin.pirate),
  banquise(Tr('La glace', 'The Ice'), Tr('Offerte avec le bateau banquise', 'Comes with the Ice Floe boat'), boat: BoatSkin.banquise),
  flotte(Tr('Le bois flotté', 'Driftwood'), Tr('Livre 10 commandes au marchand', 'Fill 10 orders for the merchant'), kind: SkinGoal.livraisons, goal: 10),
  radeau(Tr('La branche', 'The Branch'), Tr('Offerte avec le radeau', 'Comes with the Raft'), boat: BoatSkin.radeau),
  equipage(Tr('La canne d\'équipage', 'The Crew Rod'), Tr('Offerte avec le navire d\'équipage', 'Comes with the Crew Ship'), boat: BoatSkin.equipage),
  bouee(Tr('La bouée', 'The Buoy'), Tr('Fais 10 plongées à plusieurs', 'Do 10 dives with friends'), kind: SkinGoal.groupe, goal: 10),
  mediterraneen(Tr('La méditerranéenne', 'The Mediterranean'), Tr('Offerte avec le méditerranéen', 'Comes with the Mediterranean boat'), boat: BoatSkin.mediterraneen),
  corail(Tr('Le corail', 'The Coral'), Tr('Traverse 30 bancs de poissons sans rien toucher', 'Cross 30 schools of fish without touching any'), kind: SkinGoal.bancs, goal: 30),
  epave(Tr('L\'épave', 'The Wreck'), Tr('Offerte avec l\'épave', 'Comes with the Wreck boat'), boat: BoatSkin.epave),
  sucre(Tr('Le sucre d\'orge', 'The Candy Cane'), Tr('Termine 100 quêtes', 'Complete 100 quests'), kind: SkinGoal.quetes, goal: 100),
  volcan(Tr('La lave', 'The Lava'), Tr('Offerte avec le bateau volcan', 'Comes with the Volcano boat'), boat: BoatSkin.volcan),
  mecanique(Tr('La mécanique', 'The Clockwork'), Tr('Fais 200 récoltes au port', 'Collect 200 times in the harbor'), kind: SkinGoal.recoltes, goal: 200),
  amiral(Tr('L\'amirale', 'The Admiral'), Tr('Offerte avec le vaisseau amiral', 'Comes with the Flagship'), boat: BoatSkin.amiral),
  cristal(Tr('Le cristal', 'The Crystal'), Tr('Encourage un ami en direct 25 fois', 'Cheer a friend live 25 times'), kind: SkinGoal.bravos, goal: 25),
  arete(Tr('L\'arête', 'The Fishbone'), Tr('Maîtrise 30 poissons au maximum', 'Fully master 30 fish'), kind: SkinGoal.maitrises, goal: 30),
  devoreur(Tr('La dévoreuse d\'étoiles', 'The Star Eater'), Tr('Offerte avec le dévoreur d\'étoiles', 'Comes with the Star Eater'), boat: BoatSkin.devoreur),
  champion(Tr('La championne', 'The Champion'), Tr('Enchaîne 10 boss au défilé d\'un monde', 'Beat 10 bosses in a row in one world\'s gauntlet'), kind: SkinGoal.defile, goal: 10),
  harpon(Tr('Le harpon d\'or', 'The Golden Harpoon'), Tr('Réussis 4 pêches au gros avec ton équipage', 'Win 4 big catches with your crew'), kind: SkinGoal.grosses, goal: 4),
  arcEnCiel(Tr('L\'arc-en-ciel', 'Rainbow'), Tr('Ouvre 10 coffres d\'équipage', 'Open 10 crew chests'), kind: SkinGoal.coffresEquipage, goal: 10),
  viking(Tr('Le dragon', 'The Dragon'), Tr('Offerte avec le drakkar', 'Comes with the Longship'), boat: BoatSkin.viking),
  astral(Tr('L\'astrale', 'The Astral'), Tr('Offerte avec le bateau astral', 'Comes with the Astral boat'), boat: BoatSkin.astral),
  serment(Tr('La canne du serment', 'The Oath Rod'), Tr('Succès « Parole tenue »', '“Word Kept” achievement'), cent: 'cent_defis'),
  bathyscaphe(Tr('La canne du bathyscaphe', 'The Bathyscaphe Rod'), Tr('Succès « Maître des abysses »', '“Master of the Abyss” achievement'), cent: 'cent_bathyscaphe'),
  phare(Tr('La canne du phare', 'The Lighthouse Rod'), Tr('Succès « La ville monumentale »', '“The Monumental Town” achievement'), cent: 'cent_monuments'),
  souverain(Tr('La canne du Souverain', 'The Sovereign Rod'), Tr('Offerte avec le Souverain des mers', 'Comes with the Sovereign of the Seas'), boat: BoatSkin.souverain),
  guerrier(Tr('La lance du guerrier', 'The Warrior\'s Spear'), Tr('Offerte avec le navire du lion', 'Comes with the Lion Ship'), boat: BoatSkin.guerrier),
  samourai(Tr('Le katana', 'The Katana'), Tr('Offerte avec la jonque des tempêtes', 'Comes with the Storm Junk'), boat: BoatSkin.samourai),
  glace(Tr('La canne de givre', 'The Frost Rod'), Tr('Offerte avec le vaisseau de givre', 'Comes with the Frost Ship'), boat: BoatSkin.glace),
  maudit(Tr('La canne maudite', 'The Cursed Rod'), Tr('Offerte avec le vaisseau maudit', 'Comes with the Cursed Ship'), boat: BoatSkin.maudit),
  beta(Tr('La canne rafistolée', 'The Patched-up Rod'), Tr('Offerte avec le prototype', 'Comes with the Prototype'), boat: BoatSkin.beta);

  const RodSkin(this._label, this._how, {this.boat, this.kind, this.goal = 0, this.cent});
  final String? cent;
  final Tr _label, _how;
  String get label => _label.text;
  String get how => boat == null ? _how.text : '${_how.text}${tr(' : ', ': ')}${boat!.how}';
  final BoatSkin? boat;
  final SkinGoal? kind;
  final int goal;
}

/// Traînées de l'hameçon, portées avec n'importe lequel (dessin : trail_painter.dart). Ce sont les skins les plus durs du
/// jeu, au-delà des bateaux : tout finir quelque part. L'objectif chiffré est dans `Player.trailGoal`.
enum TrailSkin {
  classique(Tr('Les bulles', 'Bubbles'), Tr('La traînée de toujours', 'The good old trail')),
  aucune(Tr('Aucune', 'None'), Tr('Pas de traînée du tout', 'No trail at all')),
  eclairs(Tr('Les éclairs', 'Lightning'), Tr('Fais 40 ascensions', 'Ascend 40 times'), metric: AchMetric.ascensions, goal: 40),
  arcEnCiel(Tr('L\'arc-en-ciel', 'Rainbow'), Tr('Trouve 300 variantes différentes', 'Find 300 different variants'), metric: AchMetric.variantes, goal: 300),
  pieces(Tr('Les pièces d\'or', 'Gold Coins'), Tr('Atteins le niveau 5 000', 'Reach level 5,000'), metric: AchMetric.niveau, goal: 5000),
  confettis(Tr('Les confettis', 'Confetti'), Tr('Ramasse 66 succès', 'Collect 66 achievements'), kind: SkinGoal.succes, goal: 66),
  plancton(Tr('Le plancton lumineux', 'Glowing Plankton'), Tr('Attrape les 5 mutations sur 20 espèces', 'Catch all 5 mutations on 20 species'), kind: SkinGoal.mutations, goal: 20),
  flocons(Tr('Les flocons', 'Snowflakes'), Tr('Fais 1 500 plongées', 'Do 1,500 dives'), kind: SkinGoal.plongees, goal: 1500),
  braises(Tr('Les braises', 'Embers'), Tr('Pêche un poisson de 20 m', 'Catch a 20 m fish'), kind: SkinGoal.geant, goal: 2000),
  etoiles(Tr('Les étoiles', 'Stars'), Tr('Gagne toutes les étoiles de tous les boss, des quatre mers', 'Earn every star of every boss in all four seas'), kind: SkinGoal.etoiles),
  equipage(Tr('Le sillage d\'équipage', 'The Crew Wake'), Tr('Atteins le niveau 5 avec un équipage', 'Reach level 5 with a crew'), goal: crewTrailLevel),
  coeurs(Tr('Les cœurs', 'Hearts'), Tr('Fais 25 plongées à plusieurs', 'Do 25 dives with friends'), kind: SkinGoal.groupe, goal: 25),
  notes(Tr('Les notes de musique', 'Music Notes'), Tr('Joue 60 jours différents', 'Play on 60 different days'), kind: SkinGoal.jours, goal: 60),
  savon(Tr('Les bulles de savon', 'Soap Bubbles'), Tr('Termine 200 quêtes', 'Complete 200 quests'), kind: SkinGoal.quetes, goal: 200),
  meduses(Tr('Les petites méduses', 'Little Jellyfish'), Tr('Traverse 100 bancs de poissons sans rien toucher', 'Cross 100 schools of fish without touching any'),
      kind: SkinGoal.bancs, goal: 100),
  lauriers(Tr('Les lauriers', 'Laurels'), Tr('Enchaîne 32 boss au défilé, les mers ajoutées', 'Beat 32 gauntlet bosses, all seas added up'),
      kind: SkinGoal.defileTotal, goal: 32),
  mille(Tr('Le banc de mille couleurs', 'The Thousand Colors Shoal'), Tr('Succès « Toutes les couleurs »', '“Every Color” achievement'), cent: 'cent_variantes'),
  metamorphose(Tr('La métamorphose', 'Metamorphosis'), Tr('Succès « Le cabinet de curiosités »', '“Cabinet of Curiosities” achievement'), cent: 'cent_mutations'),
  souverain(Tr('Le sillage royal', 'The Royal Wake'), Tr('Offert avec le Souverain des mers', 'Comes with the Sovereign of the Seas'), boat: BoatSkin.souverain),
  guerrier(Tr('Les plumes de guerre', 'War Feathers'), Tr('Offerte avec le navire du lion', 'Comes with the Lion Ship'), boat: BoatSkin.guerrier),
  samourai(Tr('L\'orage aux pétales', 'Storm and Petals'), Tr('Offert avec la jonque des tempêtes', 'Comes with the Storm Junk'), boat: BoatSkin.samourai),
  glace(Tr('Le givre', 'Frost'), Tr('Offert avec le vaisseau de givre', 'Comes with the Frost Ship'), boat: BoatSkin.glace),
  maudit(Tr('Les âmes maudites', 'Cursed Souls'), Tr('Offerte avec le vaisseau maudit', 'Comes with the Cursed Ship'), boat: BoatSkin.maudit),
  beta(Tr('Les pièces détachées', 'Loose Parts'), Tr('Offertes avec le prototype', 'Come with the Prototype'), boat: BoatSkin.beta);

  const TrailSkin(this._label, this._how, {this.metric, this.goal = 0, this.kind, this.cent, this.boat});
  final BoatSkin? boat;
  final Tr _label, _how;
  String get label => _label.text;
  String get how => boat == null ? _how.text : '${_how.text}${tr(' : ', ': ')}${boat!.how}';
  final AchMetric? metric;
  final int goal;

  final SkinGoal? kind;
  final String? cent;
}

/// Ordre d'affichage des skins, du plus simple au plus dur (celui d'origine d'abord). Ne change que l'écran : la
/// sauvegarde retient les skins par leur nom.
const boatSkinOrder = <BoatSkin>[
  .classique, .pirate, .banquise, .radeau, .chat, .ramen, .equipage, .capybara, .requin, .mediterraneen, .guerrier, .sousmarin, .epave, .loutre, .canot, .canard, .volcan, .amiral, .devoreur,
  .viking, .abordage, .astral, .arene, .samourai, .glace, .portFlottant, .ivoire, .machoire, .koi, .compagnons, .souverain, .maudit, .beta,
];
const charSkinOrder = <CharSkin>[
  .classique, .fillette, .pirate, .banquise, .grenouille, .ado, .loutre, .grandMere, .manchot, .cire, .forbanne, .surfeur,
  .cuisinier, .viking, .bucheronne, .scaphandrier, .chevalier, .robot, .apneiste, .squelette, .volcan, .ninja, .championne,
  .astronaute, .chat, .numeroUn, .astral, .atlante, .sirene, .chasseuse, .gardienne, .visiteur, .guerrier, .samourai, .glace, .roi, .maudit, .beta,
];
const hookSkinOrder = <HookSkin>[
  .classique, .bambou, .champion, .coeur, .corail, .prehistorique, .radeau, .mecanique, .pirate, .banquise, .mediterraneen, .abysses, .cristal,
  .or, .epave, .arete, .quatreDefis, .ancre, .equipage, .bonbon, .arcEnCiel, .requin, .volcan, .amiral, .devoreur, .viking, .astral, .loupe, .tentacule, .planete, .hippocampe, .guerrier, .samourai, .glace, .souverain, .maudit, .beta,
];
const trailSkinOrder = <TrailSkin>[
  .classique, .aucune, .equipage, .coeurs, .lauriers, .notes, .meduses, .braises, .savon, .flocons, .eclairs, .pieces, .arcEnCiel, .plancton,
  .etoiles, .confettis, .mille, .metamorphose, .guerrier, .samourai, .glace, .souverain, .maudit, .beta,
];

/// [values] rangées comme dans [order] ; un skin oublié dans la liste passe à la fin.
List<T> skinsInOrder<T>(List<T> values, List<T> order) =>
    [...order, ...values.where((v) => !order.contains(v))];

/// Points à atteindre pour le bronze, l'argent et l'or de la plongée de la semaine.
const weeklyMedalPoints = [100, 220, 400];

/// --- Mascottes du bateau (améliorables en or + Nacre noire à chaque Éveil) ---
enum Mascot {
  mouette(Tr('Mouette', 'Seagull'), Tr('+15 % d\'XP de pêche par niveau', '+15% fishing XP per level'), 0, 500000),
  phoque(Tr('Phoque', 'Seal'), Tr('+3 s d\'air et -2 % de pression par niveau', '+3 s of air and -2% pressure per level'), 2, 2000000),
  crabe(Tr('Crabe doré', 'Golden Crab'), Tr('+15 % d\'or de vente par niveau', '+15% sale gold per level'), 4, 10000000),
  dragonnet(Tr('Dragonnet', 'Little Dragon'), Tr('+10 % de chance de variante et +4 % de mutation par niveau', '+10% variant chance and +4% mutation chance per level'), 6, 50000000),
  narval(Tr('Narval', 'Narwhal'), Tr('+10 % de production du port et +10 % d\'écailles par niveau', '+10% harbor production and +10% scales per level'), 8, 180000000),
  pieuvre(Tr('Pieuvre astrale', 'Astral Octopus'), Tr('+10 % de perles, d\'or et d\'écailles des boss, et 2 % de chance de prise en double par niveau', '+10% pearls, boss gold and scales, and 2% double catch chance per level'), 10, 600000000),
  cachalot(Tr('Bébé cachalot', 'Baby Sperm Whale'), Tr('+4 % de nacre noire et +10 % de production du port par niveau', '+4% black nacre and +10% harbor production per level'), 15, 3000000000),
  ophthalmosaure(Tr('Petit Ophthalmosaure', 'Little Ophthalmosaurus'), Tr('Bulles de boss Épiques ou mieux plus fréquentes (jusqu\'à 2 fois plus) et Épique garanti plus tôt (jusqu\'à 5 bulles)', 'Epic or better boss bubbles more often (up to twice) and guaranteed Epic sooner (down to 5 bubbles)'), 20, 15000000000),
  salamandre(Tr('Salamandre de poche', 'Pocket Salamander'), Tr('+15 % d\'or par niveau. Quitte ou double réussi (carte Ligne jumelle) : pêche ×2', '+15% gold per level. Double or nothing won (Twin line card): catch ×2'), 25, 80000000000),
  ouroboros(Tr('Mini-Ouroboros', 'Mini Ouroboros'), Tr('+20 % d\'or, d\'XP, d\'écailles et de nacre noire par niveau', '+20% gold, XP, scales and black nacre per level'), 30, 400000000000);

  const Mascot(this._label, this._description, this.ascensions, this.baseCost);
  final Tr _label, _description;
  String get label => _label.text;
  String get description => _description.text;
  final int ascensions, baseCost;

  static const int maxLevel = 25;

  double costAt(int level) {
    final raw = baseCost * pow(2.15, level);
    if (!raw.isFinite || raw >= 1e300) return 1e300;
    return raw.roundToDouble();
  }

  /// Éveil tous les 5 niveaux : demande de la Nacre noire.
  int nacreAt(int level) => (level > 0 && (level + 1) % 5 == 0) ? ((level + 1) ~/ 5) * 15 : 0;

  /// Texte avec le bonus déjà calculé au niveau [lv], puis le gain par niveau restant.
  String descriptionAt(int lv) {
    final maxed = lv >= maxLevel;
    if (lv <= 0) return description;
    // Un effet : signe, gain par niveau, ce que ça change. Une ligne par effet.
    String line(String sign, int per, String unit) =>
        maxed ? '$sign${per * lv}$unit' : '$sign${per * lv}$unit (${tr('$sign$per / niv.', '$sign$per / lv.')})';
    final air = tr(' s d\'air', ' s of air'), gold = tr(' % d\'or de vente', '% sale gold'), xp = tr(' % d\'XP de pêche', '% fishing XP');
    final scales = tr(' % d\'écailles', '% scales'), nacre = tr(' % de nacre noire', '% black nacre');
    final port = tr(' % de production du port', '% harbor production');
    return switch (this) {
      Mascot.mouette => [line('+', 15, xp)],
      Mascot.phoque => [line('+', 3, air), line('-', 2, tr(' % de pression', '% pressure'))],
      Mascot.crabe => [line('+', 15, gold)],
      Mascot.dragonnet => [line('+', 10, tr(' % de chance de variante', '% variant chance')), line('+', 4, tr(' % de chance de mutation', '% mutation chance'))],
      Mascot.narval => [line('+', 10, port), line('+', 10, scales)],
      Mascot.pieuvre => [
          line('+', 10, tr(' % de perles, d\'or et d\'écailles des boss', '% pearls, boss gold and scales')),
          line('', 2, tr(' % de chance de prise en double', '% double catch chance')),
        ],
      Mascot.cachalot => [line('+', 4, nacre), line('+', 10, port)],
      Mascot.ophthalmosaure => [
          line('+', 4, tr(' % de bulles Épiques ou mieux', '% Epic or better bubbles')),
          tr('Épique garanti après ${pityAt(lv)} bulles', 'Guaranteed Epic after ${pityAt(lv)} bubbles'),
        ],
      Mascot.salamandre => [line('+', 15, gold), tr('Quitte ou double réussi (carte Ligne jumelle) : pêche ×2', 'Double or nothing won (Twin line card): catch ×2')],
      Mascot.ouroboros => [line('+', 20, gold), line('+', 20, xp), line('+', 20, scales), line('+', 20, nacre)],
    }
        .join('\n');
  }

  /// Ophthalmosaure : bulles d'affilée sous Épique avant la garantie, de [bubblePityMax] à la moitié au niveau max.
  static int pityAt(int lv) => bubblePityMax - lv ~/ 5;
}

/// --- Contrats du Marchand Itinérant ---
/// --- Synergies de Cartes ---
/// La voie d'un cycle : de forts bonus contre de forts malus, et un marin pour la montrer. On équilibre ici.
/// Les bonus et malus ne portent que sur la plongée (ni port, ni bateaux, ni coffres).
enum Voie {
  // Une ligne par effet, toutes écrites pareil : signe, pourcentage, puis ce que ça change (×2 = +100 %).
  marchand(Tr('Marchand', 'Merchant'), Tr('+200 % or des poissons\n+200 % nacre noire', '+200% fish gold\n+200% black nacre'),
      Tr('-30 % écailles\n-30 % air\nPas de départ différé', '-30% scales\n-30% air\nNo deep start'), 'tresorier'),
  explorateur(Tr('Explorateur', 'Explorer'), Tr('+100 % XP\n+25 % air\n+25 % vitesse de descente', '+100% XP\n+25% air\n+25% sinking speed'),
      Tr('-50 % or des poissons\n-50 % écailles\n-30 % poissons dans la mer', '-50% fish gold\n-50% scales\n-30% fish in the sea'), 'vigie'),
  chasseur(
      Tr('Chasseur', 'Hunter'),
      Tr('+100 % hameçons\n+10 % facilité de ferrage et de combat (hors Apex)\n+50 % chance de variante',
          '+100% hooks\n+10% easier reeling and fights (not Apex)\n+50% variant chance'),
      Tr('-50 % XP\n-50 % or des poissons', '-50% XP\n-50% fish gold'),
      'harponneur'),
  aucune(Tr('Aucune voie', 'No path'), Tr('Aucun bonus, aucun malus', 'No bonus, no penalty'), Tr('', ''), null);

  const Voie(this._label, this._gain, this._cost, this._sailor);
  final Tr _label, _gain, _cost;
  final String? _sailor;
  String get label => _label.text;
  String get gain => _gain.text;
  String get cost => _cost.text;
  String? get image => _sailor == null ? null : 'assets/sprites/sailors/marin_$_sailor.webp';

  // Marchand.
  static const merchantGold = 3.0;
  static const merchantNacre = 3;
  static const merchantScales = 0.7;
  static const merchantAir = 0.7;
  // Explorateur.
  static const explorerXp = 2.0;
  static const explorerAir = 1.25;
  static const explorerSpeed = 1.25;
  static const explorerGold = 0.5;
  static const explorerScales = 0.5;
  static const explorerFish = 0.7;
  // Chasseur.
  static const hunterHooks = 2;
  static const hunterMiniGameSpeed = 0.9;
  static const hunterVariants = 1.5;
  static const hunterXp = 0.5;
  static const hunterGold = 0.5;
}

enum CardTag {
  profondeur(Tr('Grand souffle', 'Big Breath'), Tr('+6 s d\'air', '+6 s of air')),
  tresor(Tr('Chasse au trésor', 'Treasure Hunt'), Tr('+15 % d\'écailles', '+15% scales')),
  chance(Tr('Bonne étoile', 'Lucky Star'), Tr('+25 % de variantes', '+25% variants')),
  furtif(Tr('Anguille', 'Eel'), Tr('+20 % d\'or', '+20% gold'));

  const CardTag(this._label, this._bonus);
  final Tr _label, _bonus;
  String get label => _label.text;
  String get bonus => _bonus.text;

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
  'eclat_inedit': CardTag.chance,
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

// =============================================================================
// Phase 2 — La Forge des Reliques de canne (Ascension 20+, 100 % offensif & casino)
// =============================================================================

const int forgeMinAsc = 35;

enum RodRelicSlot {
  moulinet(Tr('Moulinet', 'Reel'), 'relique_moulinet'),
  fil(Tr('Fil', 'Line'), 'relique_fil'),
  leurre(Tr('Leurre', 'Lure'), 'relique_leurre');

  const RodRelicSlot(this._label, this.icon);
  final Tr _label;
  final String icon;
  String get label => _label.text;
}

enum RelicRarity {
  commun(Tr('Commun', 'Common'), 0xFF90A4AE, 1.0, 42),
  rare(Tr('Rare', 'Rare'), 0xFF29B6F6, 1.6, 30),
  epique(Tr('Épique', 'Epic'), 0xFFAB47BC, 2.4, 17),
  legendaire(Tr('Légendaire', 'Legendary'), 0xFFFFA726, 3.6, 8),
  mythique(Tr('Mythique', 'Mythic'), 0xFFFF4081, 5.5, 3);

  const RelicRarity(this._label, this.colorValue, this.mult, this.weight);
  final Tr _label;
  final int colorValue;
  final double mult;
  final int weight;
  String get label => _label.text;
}

enum RelicEffect {
  bulleSaut(
    Tr('Bulle survoltée', 'Overcharged Bubble'),
    Tr('+{v} % de chance qu\'une bulle de boss saute un rang', '+{v}% chance for a boss bubble to jump a tier'),
    6,
  ),
  quitteQuadruple(
    Tr('Quitte ou quadruple', 'Quadruple or Nothing'),
    Tr('+{v} % de chance de ×3/×4 sur un quitte ou double gagné', '+{v}% chance of ×3/×4 on a won double-or-nothing'),
    8,
  ),
  jackpotOr(
    Tr('Jackpot de plongée', 'Dive Jackpot'),
    Tr('+{v} % de chance de jackpot ×3 à ×10 sur l\'or', '+{v}% chance of ×3 to ×10 gold jackpot'),
    5,
  ),
  echoBoss(
    Tr('Double butin de boss', 'Double Boss Loot'),
    Tr('+{v} % de chance de doubler tout le butin d\'un boss', '+{v}% chance to double all loot from a boss'),
    6,
  ),
  fievreNacre(
    Tr('Fièvre de nacre', 'Nacre Fever'),
    Tr('+{v} % de nacre noire sur tous les boss', '+{v}% black nacre from all bosses'),
    20,
  ),
  pluieVariantes(
    Tr('Pluie de variantes', 'Variant Rain'),
    Tr('+{v} % de chances de variantes et mutations', '+{v}% variant and mutation chance'),
    18,
  ),
  frappeCritique(
    Tr('Prise royale', 'Royal Catch'),
    Tr('+{v} % d\'or et d\'XP sur toutes les prises', '+{v}% gold and XP on all catches'),
    25,
  );

  const RelicEffect(this._label, this._desc, this.base);
  final Tr _label, _desc;
  final double base;
  String get label => _label.text;
  double valueAt(RelicRarity r) => (base * r.mult).roundToDouble();
  String descAt(RelicRarity r) => _desc.text.replaceAll('{v}', '${valueAt(r).round()}');
}

class RodRelic {
  const RodRelic({required this.slot, required this.effect, required this.rarity});
  final RodRelicSlot slot;
  final RelicEffect effect;
  final RelicRarity rarity;

  double get value => effect.valueAt(rarity);
  String get desc => effect.descAt(rarity);

  Map<String, dynamic> toJson() => {'s': slot.name, 'e': effect.name, 'r': rarity.name};

  static RodRelic? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final slot = RodRelicSlot.values.where((x) => x.name == raw['s']).firstOrNull;
    final effect = RelicEffect.values.where((x) => x.name == raw['e']).firstOrNull;
    final rarity = RelicRarity.values.where((x) => x.name == raw['r']).firstOrNull;
    if (slot == null || effect == null || rarity == null) return null;
    return RodRelic(slot: slot, effect: effect, rarity: rarity);
  }
}

// =============================================================================
// Phase 2 — La Fosse Infinie (Mode Roguelite Ascension 25 → 50+)
// =============================================================================

const int pitMinAsc = 40;

enum PitRelic {
  pariBoss(
    Tr('Pari du Boss', 'Boss Gamble'),
    Tr('+150 % or & écailles sur le prochain palier, mais le boss est en Apex !', '+150% gold & scales on the next stage, but the boss is Apex!'),
    'couronne_apex',
  ),
  aimantGeant(
    Tr('Aimant Géant', 'Giant Magnet'),
    Tr('+3 crochets gratuits et +60 % poissons rares pour toute la fosse.', '+3 free hooks and +60% rare fish for the whole pit run.'),
    'aimant_abyssal',
  ),
  deDestin(
    Tr('Dé du Destin', 'Die of Destiny'),
    Tr('Multiplie immédiatement tout ton butin accumulé par ×1,5, ×2 ou ×3 au hasard !', 'Immediately multiplies all your banked loot by ×1.5, ×2 or ×3 at random!'),
    'de_casino',
  ),
  bulleGarantie(
    Tr('Bulle Survoltée', 'Overcharged Bubble'),
    Tr('Le prochain boss déclenche une bulle garantie Épique ou mieux !', 'Next boss triggers a guaranteed Epic or better bubble!'),
    'bulle_saut',
  ),
  souffleInfini(
    Tr('Souffle Infini', 'Endless Breath'),
    Tr('+12 s d\'air et +30 % vitesse de descente pour la suite de la fosse.', '+12s air and +30% descent speed for the rest of the pit.'),
    'ailes_esquive',
  ),
  jackpotNacre(
    Tr('Jackpot de Nacre', 'Nacre Jackpot'),
    Tr('×2 nacre noire sur tous les boss de la fosse et +1 Jeton de Forge dès maintenant !', '×2 black nacre on all pit bosses and +1 Forge Token right now!'),
    'jeton_forge',
  );

  const PitRelic(this._label, this._desc, this.icon);
  final Tr _label, _desc;
  final String icon;
  String get label => _label.text;
  String get desc => _desc.text;
}

/// Anomalie aléatoire active pendant les 500 m qui précèdent chaque boss de La fosse infinie.
enum PitAnomaly {
  courantDore(
    Tr('Courant doré', 'Golden Current'),
    Tr('Poissons ×3 d\'or, mais descente +30 % plus rapide !', 'Fish worth ×3 gold, but +30% faster descent!'),
    'sablier_or',
  ),
  bancsFrenetiques(
    Tr('Bancs frénétiques', 'Frenzied Schools'),
    Tr('Variantes ×2 et poissons rares ×2, mais chocs plus lourds !', 'Variants ×2 and rare fish ×2, but heavier hits!'),
    'aimant_abyssal',
  ),
  pluieCoffres(
    Tr('Pluie de coffres', 'Chest Storm'),
    Tr('Coffres ×3 et écailles ×2 sur le trajet, lumière réduite !', 'Chests ×3 and scales ×2 on the way, dimmed light!'),
    'pluie_coffres',
  ),
  pressionAbyssale(
    Tr('Pression extrême', 'Extreme Pressure'),
    Tr('Air réduit de 20 %, mais chaque poisson rapporte ×2,5 d\'or !', 'Air reduced by 20%, but every fish pays ×2.5 gold!'),
    'fosse_infinie',
  ),
  fievreMutante(
    Tr('Fièvre mutante', 'Mutant Fever'),
    Tr('Mutations ×2,5 et poissons rares ×2 pendant la traversée !', 'Mutations ×2.5 and rare fish ×2 during the run!'),
    'etoile_cosmique',
  );

  const PitAnomaly(this._label, this._desc, this.icon);
  final Tr _label, _desc;
  final String icon;
  String get label => _label.text;
  String get desc => _desc.text;
}

