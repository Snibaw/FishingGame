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

/// --- Arbre d'Ascension : Constellations Marines (Ascension 4) ---
enum AscBranch { plongeur, chasseur, armateur, collectionneur }

enum AscNode {
  // Plongeur
  descenteRapide('Élan des abysses', '+8 % de vitesse de descente (dans la limite du plafond)', AscBranch.plongeur, 3, 1),
  airBonus('Souffle stellaire', '+6 s d\'air par niveau', AscBranch.plongeur, 5, 1),
  bouclierChoc('Peau de corail', '1 choc ignoré de plus par plongée', AscBranch.plongeur, 2, 2),
  // Chasseur
  butinBoss('Trophées royaux', '+20 % d\'or et d\'écailles sur les boss', AscBranch.chasseur, 5, 1),
  perlesBoss('Perles des géants', '+3 perles par boss vaincu', AscBranch.chasseur, 3, 2),
  // Armateur
  flotteMondes('Navigation inter-mondes', 'La flotte peut pêcher dans les mondes débloqués', AscBranch.armateur, 1, 2),
  flotteRiche('Cales dorées', '+20 % d\'or de la flotte par niveau', AscBranch.armateur, 5, 1),
  // Collectionneur
  doubleAppat('Double appât', 'Débloque un 2e emplacement d\'appât actif', AscBranch.collectionneur, 1, 2),
  chanceMut('Gène rare', '+15 % de chance de mutation par niveau', AscBranch.collectionneur, 5, 1),
  plusChoix('Œil avisé', '+1 choix de carte supplémentaire (si dispo)', AscBranch.collectionneur, 2, 3);

  const AscNode(this.label, this.description, this.branch, this.maxLevel, this.cost);
  final String label, description;
  final AscBranch branch;
  final int maxLevel, cost;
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
        ContractKind.epiqueProfond => 'Attrape $goal poisson${goal > 1 ? 's' : ''} épique${goal > 1 ? 's' : ''} sous 250 m',
        ContractKind.bossSansTouche => 'Bats $goal boss',
        ContractKind.poissonMute => 'Attrape $goal poisson${goal > 1 ? 's' : ''} muté${goal > 1 ? 's' : ''}',
        ContractKind.prisesProfondes => 'Ramène $goal prise${goal > 1 ? 's' : ''} sous 400 m',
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
