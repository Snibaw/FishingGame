import 'dart:math';

import 'species.dart';
import 'variants.dart';

/// --- Aquarium vivant (Ascension 3) ---
const List<int> aquariumUnlockCosts = [
  5000000,
  25000000,
  100000000,
  500000000,
  2000000000,
  10000000000,
];

int aquariumUpgradeCost(int tankIdx, int level) => (aquariumUnlockCosts[tankIdx.clamp(0, 5)] * 0.5 * pow(2.2, level)).round();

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
enum Lure {
  aimantCoffres('Leurre aimant', 'Attire les coffres proches pendant la plongée', 250000, 40),
  chasseurBoss('Leurre de chasse', 'Fait réapparaître le boss de la zone visée', 1500000, 80),
  mutation('Leurre mutagène', 'Double les chances de mutations (Tacheté, Zébré…)', 800000, 60),
  profond('Leurre des abysses', '+50 % de poissons rares, épiques et légendaires', 1200000, 70);

  const Lure(this.label, this.description, this.goldCost, this.scaleCost);
  final String label, description;
  final int goldCost, scaleCost;
}

/// --- Monuments du Port (permanents, gros puits d'or) ---
enum Monument {
  phareOr('Phare d\'or', '+15 % de perles gagnées pour toujours', 10000000),
  statueKraken('Statue du Kraken', '+1 emplacement de carte pour toujours', 100000000),
  observatoire('Observatoire marin', '+20 % de chance de variantes pour toujours', 1000000000),
  grandQuai('Grand Quai', '+25 % de production de la flotte pour toujours', 10000000000);

  const Monument(this.label, this.description, this.cost);
  final String label, description;
  final int cost;
}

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
    this.startDepthUnlock = 0,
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
  final double startDepthUnlock;

  bool get isCore => tier == ConstellationTier.core;
  bool get isNotable => tier == ConstellationTier.notable;
  bool get isKeystone => tier == ConstellationTier.keystone;
}

class ConstellationBonuses {
  const ConstellationBonuses({
    this.goldPct = 0,
    this.xpPct = 0,
    this.scalePct = 0,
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
    this.startDepths = const {},
  });

  final double goldPct;
  final double xpPct;
  final double scalePct;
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
  var gold = 0.0, xp = 0.0, scale = 0.0, pearl = 0.0;
  var air = 0.0, descent = 0.0, bossLoot = 0.0, fleet = 0.0;
  var variant = 0.0, mutation = 0.0;
  var freeHits = 0, bossPearls = 0, extraPower = 0, slots = 0, choices = 0;
  var doubleBait = false, interWorld = false;
  final startDepths = <double>{};
  for (final id in unlocked) {
    final n = _constellationById[id];
    if (n == null) continue;
    gold += n.goldPct;
    xp += n.xpPct;
    scale += n.scalePct;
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
    if (n.startDepthUnlock > 0) startDepths.add(n.startDepthUnlock);
  }
  return ConstellationBonuses(
    goldPct: gold,
    xpPct: xp,
    scalePct: scale,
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
  });
  final String label, desc;
  final double gold, xp, scale, pearl, air, descent, bossLoot, fleet, variant, mutation;
  final int freeHits, bossPearls, extraPower, cardSlots, extraChoices;
  final bool doubleBait, interWorld;
}

List<ConstellationNode> _buildConstellationTree() {
  // Géométrie polaire par secteur : 17 nœuds × 6 secteurs (tous les 60°) + 1 cœur = 103 nœuds.
  const layout = <(double r, double off)>[
    (95, 0), // 0: porte du secteur
    (175, -13), // 1: fourche gauche
    (175, 13), // 2: fourche droite
    (255, -21), // 3: pont intérieur gauche
    (255, 21), // 4: pont intérieur droit
    (265, 0), // 5: NOTABLE (2 ★)
    (345, -22), // 6: aile gauche
    (350, -7), // 7: cœur gauche
    (350, 7), // 8: cœur droit
    (345, 22), // 9: aile droite
    (430, -22), // 10: pont extérieur gauche
    (435, -9), // 11: approche gauche
    (435, 9), // 12: approche droite
    (430, 22), // 13: pont extérieur droit
    (500, -14), // 14: étoile haute gauche
    (500, 14), // 15: étoile haute droite
    (540, 0), // 16: CLÉ DE VOÛTE (3 ★)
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
    // Ponts circulaires vers le secteur voisin (pour traverser entre deux branches).
    final next = (s + 1) % 6;
    link(nid(s, 4), nid(next, 3));
    link(nid(s, 13), nid(next, 10));
  }

  // Petits bonus passifs par secteur (15 emplacements : indices != 5 et != 16).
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
    ConstellationSector.plongee: _MajorSpec('Peau de corail', '1 choc ignoré de plus et +4 s d\'air', freeHits: 1, air: 4),
    ConstellationSector.chasse: _MajorSpec('Perles des géants', '+3 perles par boss vaincu et +15 % butin boss', bossPearls: 3, bossLoot: 15),
    ConstellationSector.flotte: _MajorSpec('Navigation inter-mondes', 'La flotte peut pêcher dans les mondes débloqués', interWorld: true),
    ConstellationSector.tresors: _MajorSpec('Double appât', 'Débloque un 2e emplacement d\'appât actif', doubleBait: true),
    ConstellationSector.collection: _MajorSpec('Œil avisé', '+1 choix de carte et +10 % variantes', extraChoices: 1, variant: 10),
  };

  const keystones = <ConstellationSector, _MajorSpec>{
    ConstellationSector.fortune: _MajorSpec('Cœur d\'or', '+35 % d\'or, +15 % perles et +15 % écailles', gold: 35, pearl: 15, scale: 15),
    ConstellationSector.plongee: _MajorSpec('Maître des abysses', '+1 choc ignoré, +8 s d\'air et +10 % descente', freeHits: 1, air: 8, descent: 10),
    ConstellationSector.chasse: _MajorSpec('Instinct de chasseur', '+5 perles par boss, +30 % butin boss et +1 pouvoir', bossPearls: 5, bossLoot: 30, extraPower: 1),
    ConstellationSector.flotte: _MajorSpec('Cales sans fond', '+40 % d\'or de la flotte et +1 emplacement de carte', fleet: 40, cardSlots: 1),
    ConstellationSector.tresors: _MajorSpec('Écho de chance', '+30 % écailles, +15 % perles et +10 % d\'or', scale: 30, pearl: 15, gold: 10),
    ConstellationSector.collection: _MajorSpec('Étoile éternelle', '+1 choix de carte, +25 % var., +25 % mut. et +1 place', extraChoices: 1, variant: 25, mutation: 25, cardSlots: 1),
  };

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
    final notable = notables[sector]!;
    final keystone = keystones[sector]!;
    var minorIdx = 0;
    for (var i = 0; i < layout.length; i++) {
      final (r, off) = layout[i];
      final rad = (sector.angleDeg + off) * pi / 180.0;
      final x = cos(rad) * r;
      final y = sin(rad) * r;
      final id = nid(s, i);
      final nb = neighbors[id]!.toList();
      if (i == 5) {
        nodes.add(ConstellationNode(
          id: id,
          label: notable.label,
          description: notable.desc,
          sector: sector,
          tier: ConstellationTier.notable,
          x: x,
          y: y,
          cost: 2,
          neighbors: nb,
          goldPct: notable.gold,
          xpPct: notable.xp,
          scalePct: notable.scale,
          pearlPct: notable.pearl,
          airSec: notable.air,
          descentPct: notable.descent,
          freeHits: notable.freeHits,
          bossLootPct: notable.bossLoot,
          bossPearls: notable.bossPearls,
          fleetPct: notable.fleet,
          variantPct: notable.variant,
          mutationPct: notable.mutation,
          extraPowerUses: notable.extraPower,
          cardSlots: notable.cardSlots,
          extraChoices: notable.extraChoices,
          doubleBait: notable.doubleBait,
          interWorldFleet: notable.interWorld,
        ));
      } else if (i == 16) {
        nodes.add(ConstellationNode(
          id: id,
          label: keystone.label,
          description: keystone.desc,
          sector: sector,
          tier: ConstellationTier.keystone,
          x: x,
          y: y,
          cost: 3,
          neighbors: nb,
          goldPct: keystone.gold,
          xpPct: keystone.xp,
          scalePct: keystone.scale,
          pearlPct: keystone.pearl,
          airSec: keystone.air,
          descentPct: keystone.descent,
          freeHits: keystone.freeHits,
          bossLootPct: keystone.bossLoot,
          bossPearls: keystone.bossPearls,
          fleetPct: keystone.fleet,
          variantPct: keystone.variant,
          mutationPct: keystone.mutation,
          extraPowerUses: keystone.extraPower,
          cardSlots: keystone.cardSlots,
          extraChoices: keystone.extraChoices,
          doubleBait: keystone.doubleBait,
          interWorldFleet: keystone.interWorld,
        ));
      } else {
        final spec = pool[minorIdx++];
        nodes.add(ConstellationNode(
          id: id,
          label: spec.label,
          description: spec.desc,
          sector: sector,
          tier: ConstellationTier.minor,
          x: x,
          y: y,
          cost: 1,
          neighbors: nb,
          goldPct: spec.gold,
          xpPct: spec.xp,
          scalePct: spec.scale,
          pearlPct: spec.pearl,
          airSec: spec.air,
          descentPct: spec.descent,
          bossLootPct: spec.bossLoot,
          fleetPct: spec.fleet,
          variantPct: spec.variant,
          mutationPct: spec.mutation,
        ));
      }
    }
  }

  // Branche spéciale « Départs en profondeur » (150 m, 400 m, 600 m) entre Chasse & Flotte.
  const deepRad = 60.0 * pi / 180.0;
  final coreIdx = nodes.indexWhere((n) => n.id == 'core');
  final coreNode = nodes[coreIdx];
  nodes[coreIdx] = ConstellationNode(
    id: coreNode.id,
    label: coreNode.label,
    description: coreNode.description,
    sector: coreNode.sector,
    tier: coreNode.tier,
    x: coreNode.x,
    y: coreNode.y,
    cost: coreNode.cost,
    neighbors: [...coreNode.neighbors, 'depart_150'],
  );
  nodes.addAll([
    ConstellationNode(
      id: 'depart_150',
      label: 'Départ 150\u00A0m',
      description: 'Débloque le départ différé à 150\u00A0m (si profondeur atteinte)',
      sector: ConstellationSector.plongee,
      tier: ConstellationTier.notable,
      x: cos(deepRad) * 155,
      y: sin(deepRad) * 155,
      cost: 1,
      neighbors: const ['core', 'depart_400'],
      startDepthUnlock: 150,
    ),
    ConstellationNode(
      id: 'depart_400',
      label: 'Départ 400\u00A0m',
      description: 'Débloque le départ différé à 400\u00A0m (si profondeur atteinte)',
      sector: ConstellationSector.plongee,
      tier: ConstellationTier.notable,
      x: cos(deepRad) * 295,
      y: sin(deepRad) * 295,
      cost: 2,
      neighbors: const ['depart_150', 'depart_600'],
      startDepthUnlock: 400,
    ),
    ConstellationNode(
      id: 'depart_600',
      label: 'Départ 600\u00A0m',
      description: 'Débloque le départ différé à 600\u00A0m (si profondeur atteinte)',
      sector: ConstellationSector.plongee,
      tier: ConstellationTier.keystone,
      x: cos(deepRad) * 465,
      y: sin(deepRad) * 465,
      cost: 3,
      neighbors: const ['depart_400'],
      startDepthUnlock: 600,
    ),
  ]);
  return nodes;
}

/// --- Plongées Maudites (Ascension 6) ---
enum Curse {
  nuitNoire('Nuit noire', 'Lumière réduite de 55 %', '+40 % écailles & variantes'),
  eauxDechainees('Eaux déchaînées', 'Poissons plus vifs, chocs plus coûteux', '+50 % or & XP'),
  sansFilet('Sans filet', 'Aucun pouvoir actif pendant la plongée', '+50 % perles boss & coffres'),
  pressionMortelle('Pression mortelle', 'Temps d\'air réduit de 35 %', '+75 % poissons rares+');

  const Curse(this.label, this.penalty, this.reward);
  final String label, penalty, reward;
}

/// --- Mascottes du bateau (améliorables en or) ---
enum Mascot {
  mouette('Mouette', 'Ramasse automatiquement les coffres proches', 0, 500000),
  phoque('Phoque', 'Sauve la première prise perdue de la plongée', 2, 2000000),
  crabe('Crabe doré', '+15 % d\'or de vente par niveau', 4, 10000000),
  dragonnet('Dragonnet', '+10 % de chance de variante par niveau', 6, 50000000);

  const Mascot(this.label, this.description, this.ascensions, this.baseCost);
  final String label, description;
  final int ascensions, baseCost;

  int costAt(int level) => (baseCost * pow(2.8, level)).round();
}

/// --- Contrats du Marchand Itinérant ---
enum ContractKind { epiqueProfond, bossSansTouche, poissonMute, prisesProfondes }

class MerchantContract {
  const MerchantContract(this.kind, this.goal, this.pearls, this.scales);
  final ContractKind kind;
  final int goal, pearls, scales;

  String get text => switch (kind) {
        ContractKind.epiqueProfond => 'Attrape $goal poisson${goal > 1 ? 's' : ''} épique${goal > 1 ? 's' : ''} sous 250\u00A0m',
        ContractKind.bossSansTouche => 'Bats $goal boss',
        ContractKind.poissonMute => 'Attrape $goal poisson${goal > 1 ? 's' : ''} muté${goal > 1 ? 's' : ''}',
        ContractKind.prisesProfondes => 'Ramène $goal prise${goal > 1 ? 's' : ''} sous 400\u00A0m',
      };

  static List<MerchantContract> forDay(DateTime day) {
    final rng = Random(day.year * 10000 + day.month * 100 + day.day + 404);
    final kinds = [...ContractKind.values]..shuffle(rng);
    return [
      for (final k in kinds.take(3))
        switch (k) {
          ContractKind.epiqueProfond => MerchantContract(k, 1 + rng.nextInt(2), 40, 120),
          ContractKind.bossSansTouche => const MerchantContract(ContractKind.bossSansTouche, 1, 60, 180),
          ContractKind.poissonMute => MerchantContract(k, 1 + rng.nextInt(2), 45, 140),
          ContractKind.prisesProfondes => MerchantContract(k, 3 + rng.nextInt(3), 35, 100),
        },
    ];
  }
}

/// --- Synergies de Cartes ---
enum CardTag { furtif, profondeur, tresor, chance }

const Map<String, CardTag> cardTags = {
  'poumons_acier': CardTag.profondeur,
  'lest': CardTag.profondeur,
  'phare': CardTag.profondeur,
  'bulle_air': CardTag.profondeur,
  'souffle_profond': CardTag.profondeur,
  'coffre_chanceux': CardTag.tresor,
  'aimant': CardTag.tresor,
  'perlier': CardTag.tresor,
  'collectionneur': CardTag.tresor,
  'tresor_enfoui': CardTag.tresor,
  'chance_shiny': CardTag.chance,
  'oeil_shiny': CardTag.chance,
  'sonar': CardTag.chance,
  'relance': CardTag.chance,
  'main_doree': CardTag.chance,
  'fantome': CardTag.furtif,
  'frein': CardTag.furtif,
  'relache': CardTag.furtif,
  'coup_plomb': CardTag.furtif,
  'reflexe': CardTag.furtif,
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
