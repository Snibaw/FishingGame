import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/achievements.dart';
import '../data/cards.dart';
import '../data/daily.dart';
import '../data/features.dart';
import '../data/fleet.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';

/// Une prise ramenée à la surface.
class Catch {
  const Catch({
    required this.species,
    required this.sizeCm,
    required this.value,
    required this.xp,
    this.scales = 0,
    this.variant = Variant.normal,
    this.mutation = Mutation.aucune,
    this.isDaily = false,
    this.isNew = false,
    this.isNewVariant = false,
    this.isRecord = false,
    this.masteryUp = false,
  });

  final Species species;
  final double sizeCm;
  final int value;
  final int xp;
  final int scales;
  final Variant variant;
  final Mutation mutation;

  /// C'est le poisson du jour : bonus de valeur et d'écailles.
  final bool isDaily;
  final bool isNew;
  final bool isNewVariant;
  final bool isRecord;

  /// Cette prise fait gagner une étoile de maîtrise sur l'espèce.
  final bool masteryUp;

  /// Écailles de base par rareté de poisson.
  static const scalesByRarity = [1, 2, 4, 8, 20];
  static const dailyValueMult = 3.0;

  /// Nom complet, par exemple « Sardine dorée géante ».
  String get fullName => [
        species.name,
        if (variant != Variant.normal) variant.label.toLowerCase(),
        if (mutation != Mutation.aucune) mutation.label.toLowerCase(),
      ].join(' ');

  /// Tire la taille et calcule la valeur d'une prise.
  static Catch roll(
    Species s,
    Random rng,
    double sellMultiplier, {
    Variant variant = Variant.normal,
    Mutation mutation = Mutation.aucune,
    bool isDaily = false,
    double xpMult = 1,
    double scaleMult = 1,
  }) {
    // Taille entre 60 % et 150 % de la moyenne, les grandes tailles étant plus rares.
    final r = rng.nextDouble();
    final factor = 0.6 + 0.9 * pow(r, 2.2);
    final size = s.sizeCm * factor * mutation.sizeMult;
    final mult = sellMultiplier * variant.valueMult * mutation.valueMult * (isDaily ? dailyValueMult : 1);
    final value = (s.value * factor * factor * mult).round().clamp(1, 1 << 31);
    final scales = (scalesByRarity[s.rarity.index] * variant.scaleMult * scaleMult * (isDaily ? 2 : 1)).round();
    // L'XP dépend aussi de la taille (un gros spécimen rapporte plus) et surtout de la variante.
    final xp = (s.xp * xpMult * variant.xpMult * (0.7 + 0.6 * factor) * (mutation == Mutation.aucune ? 1 : 1.5)).round();
    return Catch(
      species: s,
      sizeCm: size,
      value: value,
      xp: xp,
      scales: max(1, scales),
      variant: variant,
      mutation: mutation,
      isDaily: isDaily,
    );
  }

  Catch annotate({required bool isNew, required bool isNewVariant, required bool isRecord, bool masteryUp = false}) => Catch(
        species: species,
        sizeCm: sizeCm,
        value: value,
        xp: xp,
        scales: scales,
        variant: variant,
        mutation: mutation,
        isDaily: isDaily,
        isNew: isNew,
        isNewVariant: isNewVariant,
        isRecord: isRecord,
        masteryUp: masteryUp,
      );
}

class BestiaryEntry {
  BestiaryEntry({this.count = 0, this.bestSize = 0, this.claimed = false, Set<String>? variants, Set<String>? mutations})
      : variants = variants ?? {},
        mutations = mutations ?? {};

  int count;
  double bestSize;

  /// Récompense de découverte déjà ramassée dans le bestiaire.
  bool claimed;

  /// Variantes et mutations déjà attrapées pour cette espèce (enregistrées séparément).
  final Set<String> variants;
  final Set<String> mutations;

  Map<String, dynamic> toJson() => {'c': count, 'b': bestSize, 'r': claimed, 'v': variants.toList(), 'm': mutations.toList()};
  static BestiaryEntry fromJson(Map<String, dynamic> j) => BestiaryEntry(
        count: j['c'] as int,
        bestSize: (j['b'] as num).toDouble(),
        claimed: j['r'] as bool? ?? true,
        variants: {...(j['v'] as List<dynamic>? ?? []).cast<String>()},
        mutations: {...(j['m'] as List<dynamic>? ?? []).cast<String>()},
      );
}

/// Récompense d'un coffre ouvert à la surface.
class ChestReward {
  const ChestReward(this.tier, this.gold, this.scales);
  final ChestTier tier;
  final int gold;
  final int scales;
}

/// Toute la progression du joueur, sauvegardée sur le téléphone.
class Player extends ChangeNotifier {
  static const _key = 'save_v1';
  static const _backupKey = 'save_v1_secours';

  int gold = 0;
  int xp = 0;
  int dives = 0;
  int scales = 0;
  final Map<Upgrade, int> upgrades = {};
  final Map<String, BestiaryEntry> bestiary = {};

  /// Cartes possédées (conservées pour toujours) et nombre de choix de cartes déjà faits.
  final Set<String> cards = {};
  int cardPicksDone = 0;

  /// Niveau des cartes montées par des doublons (absente = niveau 1).
  final Map<String, int> cardLevels = {};
  int cardLevel(String id) => cards.contains(id) ? (cardLevels[id] ?? 1) : 0;

  /// Doublons en réserve pour améliorer chaque carte.
  final Map<String, int> cardCopies = {};
  int copiesOf(String id) => cardCopies[id] ?? 0;

  /// Perles d'ascension : elles servent à améliorer les cartes.
  int pearls = 0;
  int ascensions = 0;

  /// Une ascension faite, et la carte améliorée offerte pas encore choisie.
  bool ascensionPickPending = false;

  /// La jauge de tension (combat de légende) a déjà été expliquée.
  bool tensionTutoSeen = false;

  /// Le combat de boss (points faibles) a déjà été expliqué.
  bool bossTutoSeen = false;

  /// Le harpon des boss profonds a déjà été expliqué.
  bool harpoonTutoSeen = false;

  /// Le frein à deux doigts a déjà été expliqué.
  bool brakeTutoSeen = false;

  /// L'étoile des variantes nouvelles a déjà été expliquée.
  bool starTutoSeen = false;

  /// Doublons et perles pour passer du niveau N au niveau N+1 (index N-1).
  /// Doublons à dépenser pour monter d'un niveau. L'écran compte la carte elle-même :
  /// une carte neuve s'affiche 1/2, il lui faut 1 doublon pour passer niveau 2.
  static const upgradeCopies = [1, 2, 4, 7];

  /// Perles : de 60 (commune) à 300 (légendaire), puis de plus en plus cher à chaque niveau.
  static int pearlBase(CardRarity r) => switch (r) {
        CardRarity.depart || CardRarity.commune => 60,
        CardRarity.peuCommune => 100,
        CardRarity.rare => 150,
        CardRarity.epique => 220,
        CardRarity.legendaire || CardRarity.mythique => 300,
      };
  static const pearlLevelMult = [1.0, 1.5, 2.25, 3.5];

  /// Coût pour monter la carte d'un niveau, ou null si elle est au maximum (ou non possédée).
  (int, int)? cardUpgradeCost(String id) {
    final c = cardById(id);
    final lv = cardLevel(id);
    if (c == null || lv == 0 || lv >= c.maxLevel) return null;
    return (upgradeCopies[lv - 1], (pearlBase(c.rarity) * pearlLevelMult[lv - 1] / 10).round() * 10);
  }

  bool canUpgradeCard(String id) {
    final cost = cardUpgradeCost(id);
    return cost != null && copiesOf(id) >= cost.$1 && pearls >= cost.$2;
  }

  void upgradeCard(String id) {
    if (!canUpgradeCard(id)) return;
    final (copies, cost) = cardUpgradeCost(id)!;
    cardCopies[id] = copiesOf(id) - copies;
    pearls -= cost;
    cardLevels[id] = cardLevel(id) + 1;
    _changed();
  }

  /// Nombre de cartes qu'on peut améliorer tout de suite (pastille du bouton Cartes).
  int get upgradableCards => cards.where(canUpgradeCard).length;

  // --- Ascension ---

  static const ascensionLevel = 25;

  /// Perles gagnées en faisant l'ascension maintenant.
  int get pearlsForAscension => level < ascensionLevel ? 0 : ((150 + 15 * (level - ascensionLevel)) * ascensionGoldMult / 10).round() * 10;

  /// Bonus permanent sur toutes les monnaies (or, XP, écailles, perles) : +25 % par ascension.
  double get ascensionGoldMult => 1 + 0.25 * ascensions;

  /// Repart au niveau 1 : on perd l'or, l'XP et la canne ; on garde les cartes, le bestiaire et les écailles.
  void ascend() {
    if (level < ascensionLevel) return;
    pearls += pearlsForAscension;
    ascensions++;
    final leftover = max(0, pendingCardPicks);
    xp = 0;
    gold = 0;
    upgrades.clear();
    // Les boss reviennent à chaque ascension.
    bossesBeaten.clear();
    // Les bateaux restent, leurs améliorations repartent de zéro.
    collectFleet();
    for (final b in fleet.values) {
      b.levels.clear();
    }
    _leviathanDay = '';
    cardPicksDone = 0;
    bonusCardPicks = leftover;
    ascensionPickPending = true;
    // +2 emplacements de cartes : on les remplit tout de suite.
    _autoEquip();
    _changed();
  }

  /// Trois cartes possédées qui peuvent encore monter : l'une sera améliorée gratuitement.
  List<CardDef> ascensionChoices(Random rng) {
    final list = cards.map(cardById).whereType<CardDef>().where((c) => cardLevel(c.id) < c.maxLevel).toList()..shuffle(rng);
    return list.take(3).toList();
  }

  void pickAscensionCard(CardDef? c) {
    ascensionPickPending = false;
    if (c != null && cardLevel(c.id) < c.maxLevel) {
      cardLevels[c.id] = cardLevel(c.id) + 1;
    } else {
      pearls += 100;
    }
    _changed();
  }

  /// Pouvoir actif emporté en plongée (une carte « Pouvoir » possédée).
  String? equippedPower;

  void equipPower(String? id) {
    equippedPower = id;
    _changed();
  }

  DiveStats get stats => DiveStats.fromLevels(upgrades, activeCards, cardLevels);

  // --- Emplacements de cartes ---

  /// Cartes qui prennent un emplacement : gameplay et bonus (les pouvoirs, marins et méta restent à part).
  static bool usesSlot(CardDef c) => c.family == CardFamily.gameplay || c.family == CardFamily.bonus;

  /// Cartes équipées dans les emplacements (null : ancienne sauvegarde, tout est rempli au chargement).
  final Set<String> equippedCards = {};

  /// 8 emplacements, +2 à chaque ascension.
  int get cardSlots => 6 + level ~/ 4 + 2 * ascensions;
  int get usedSlots => equippedCards.where(cards.contains).length;

  /// Les cartes qui agissent vraiment : celles équipées, plus toutes celles qui ne prennent pas d'emplacement.
  Set<String> get activeCards => {
        for (final id in cards)
          if (cardById(id) case final c? when !usesSlot(c) || equippedCards.contains(id)) id,
      };

  bool isEquipped(String id) => equippedCards.contains(id);

  bool toggleEquip(String id) {
    final c = cardById(id);
    if (c == null || !usesSlot(c) || !cards.contains(id)) return false;
    if (equippedCards.remove(id)) {
      _changed();
      return true;
    }
    if (usedSlots >= cardSlots) return false;
    equippedCards.add(id);
    _changed();
    return true;
  }

  /// Remplit les emplacements libres avec les meilleures cartes (rareté puis niveau).
  void _autoEquip() {
    final free = cards.map(cardById).whereType<CardDef>().where((c) => usesSlot(c) && !equippedCards.contains(c.id)).toList()
      ..sort((a, b) {
        final r = b.rarity.index.compareTo(a.rarity.index);
        return r != 0 ? r : cardLevel(b.id).compareTo(cardLevel(a.id));
      });
    for (final c in free) {
      if (usedSlots >= cardSlots) break;
      equippedCards.add(c.id);
    }
  }

  // --- Déblocage progressif ---

  /// Éléments déjà présentés au joueur (bulle d'explication vue).
  final Set<String> seenFeatures = {};

  /// Améliorations de canne déjà vues dans la boutique (les autres ont un point jaune).
  final Set<String> seenUpgrades = {};

  List<Upgrade> get newUpgrades =>
      Upgrade.values.where((u) => upgradeVisible(u) && level >= u.unlockLevel && !seenUpgrades.contains(u.name)).toList();

  /// La coque renforcée n'apparaît qu'après la première ascension.
  bool upgradeVisible(Upgrade u) => u != Upgrade.coque || ascensions > 0;

  void markUpgradesSeen() {
    final added = newUpgrades.map((u) => u.name).toList();
    if (added.isEmpty) return;
    seenUpgrades.addAll(added);
    _changed();
  }

  /// Le poisson du jour ne compte qu'une fois présenté au joueur.
  bool get dailyActive => seenFeatures.contains(Feature.poissonDuJour.name);

  // --- Bestiaire : récompenses de découverte ---

  static int discoveryReward(Species s) => 20 + s.value * 5;

  /// Score du classement « Espèces et variantes ».
  int get speciesAndVariants => bestiary.length + bestiary.values.fold<int>(0, (a, e) => a + e.variants.length);

  int get unclaimedSpecies => bestiary.values.where((e) => !e.claimed).length;

  /// Ramasse la récompense d'une nouvelle espèce. Renvoie l'or gagné (0 si déjà ramassée).
  int claimSpecies(String id) {
    final e = bestiary[id];
    if (e == null || e.claimed) return 0;
    e.claimed = true;
    final gold = (discoveryReward(speciesById(id)) * stats.cards.discoveryMult).round();
    this.gold += gold;
    _changed();
    return gold;
  }

  // --- Outils de test ---

  /// Passe directement au niveau suivant.
  void debugLevelUp() {
    final (cur, need) = levelProgress;
    xp += need - cur;
    _changed();
  }

  /// Outils de test : les boss vaincus reviennent, et leurs tutos se remontrent.
  void debugResetBosses() {
    bossesBeaten.clear();
    bossTutoSeen = false;
    harpoonTutoSeen = false;
    _leviathanDay = '';
    _changed();
  }

  void debugAdd({int gold = 0, int scales = 0, int pearls = 0}) {
    this.gold += gold;
    this.scales += scales;
    this.pearls += pearls;
    _changed();
  }

  /// Chance de variante multipliée pour la prochaine plongée (test des raretés).
  double debugLuck = 1;

  bool unlocked(Feature f) => level >= f.level || (ascensions > 0 && f != Feature.ascension);

  /// Débloqué mais pas encore présenté : on le met en valeur.
  bool isNew(Feature f) => unlocked(f) && !seenFeatures.contains(f.name);

  void markSeen(Feature f) {
    if (seenFeatures.add(f.name)) _changed();
  }

  /// Éléments débloqués entre deux niveaux (pour les annoncer après un gain de niveau).
  static List<Feature> unlockedBetween(int before, int after) =>
      Feature.values.where((f) => f.level > before && f.level <= after).toList();

  // --- Cartes ---

  /// Choix de cartes gagnés (paliers de niveau atteints) et pas encore faits.
  int get pendingCardPicks => cardMilestones.where((m) => level >= m).length + bonusCardPicks - cardPicksDone;

  /// Le tout premier choix propose les 3 cartes de départ.
  bool get nextPickIsStarter => cardPicksDone == 0 && ascensions == 0;

  /// Prochain palier qui donnera une carte, ou null s'il n'y en a plus.
  int? get nextCardLevel {
    for (final m in cardMilestones) {
      if (m > level) return m;
    }
    return null;
  }

  List<CardDef> drawCardChoice(Random rng) {
    if (nextPickIsStarter) return allCards.where((c) => c.starter).toList();
    final fx = stats.cards;
    final min = packMins.isEmpty ? null : CardRarity.values[packMins.first];
    return drawCards(rng, cards, fx.fourthChoice ? 4 : 3, noCommons: fx.noCommons, levels: cardLevels, atLeast: min, sailors: sailorsUnlocked);
  }

  void pickCard(CardDef? card) {
    if (card != null) {
      if (!cards.add(card.id)) {
        // Doublon : il est mis de côté pour améliorer la carte (avec des perles).
        // Une carte sans niveaux, ou déjà au maximum, se change en écailles.
        if (cardLevel(card.id) < card.maxLevel) {
          cardCopies[card.id] = copiesOf(card.id) + 1;
        } else {
          scales += 20;
        }
      }
      // Premier pouvoir trouvé : il est équipé tout de suite.
      if (card.isPower && equippedPower == null) equippedPower = card.id;
      // Une nouvelle carte prend un emplacement libre s'il y en a un.
      if (usesSlot(card) && usedSlots < cardSlots) equippedCards.add(card.id);
    } else {
      scales += 50; // Plus aucune carte à gagner.
    }
    cardPicksDone++;
    if (packMins.isNotEmpty) packMins.removeAt(0);
    _changed();
  }

  // --- Poisson du jour ---

  /// Une espèce tirée chaque jour (la même toute la journée), hors légendaires.
  static Species dailySpecies(DateTime now) {
    final pool = allSpecies.where((s) => s.rarity != Rarity.legendaire && !s.boss).toList();
    final seed = now.year * 10000 + now.month * 100 + now.day;
    return pool[Random(seed).nextInt(pool.length)];
  }

  int levelOf(Upgrade u) => upgrades[u] ?? 0;

  // --- Niveaux ---

  static int xpForLevel(int level) => (12 * pow(level, 1.45)).round();

  int get level {
    var lvl = 1;
    var rest = xp;
    while (rest >= xpForLevel(lvl)) {
      rest -= xpForLevel(lvl);
      lvl++;
    }
    return lvl;
  }

  /// XP déjà gagnée dans le niveau en cours, et XP nécessaire pour le finir.
  (int, int) get levelProgress {
    var lvl = 1;
    var rest = xp;
    while (rest >= xpForLevel(lvl)) {
      rest -= xpForLevel(lvl);
      lvl++;
    }
    return (rest, xpForLevel(lvl));
  }

  // --- Actions ---

  bool canBuy(Upgrade u) =>
      upgradeVisible(u) &&
      (level >= u.unlockLevel || levelOf(u) > 0) && levelOf(u) < u.maxLevel && gold >= u.costAt(levelOf(u));

  void buy(Upgrade u) {
    if (!canBuy(u)) return;
    gold -= u.costAt(levelOf(u));
    upgrades[u] = levelOf(u) + 1;
    _changed();
  }

  /// Enregistre une prise (vente automatique) et renvoie la prise annotée (nouvelle espèce, record).
  Catch registerCatch(Catch c) {
    final entry = bestiary[c.species.id];
    final isNew = entry == null;
    final isRecord = !isNew && c.sizeCm > entry.bestSize;
    final e = bestiary.putIfAbsent(c.species.id, BestiaryEntry.new);
    final isNewVariant = c.variant != Variant.normal && e.variants.add(c.variant.name);
    if (c.mutation != Mutation.aucune) e.mutations.add(c.mutation.name);
    final starsBefore = masteryStars(e.count);
    e.count++;
    if (c.sizeCm > e.bestSize) e.bestSize = c.sizeCm;
    gold += c.value;
    xp += c.xp;
    scales += c.scales;
    _changed();
    return c.annotate(
        isNew: isNew, isNewVariant: isNewVariant, isRecord: isRecord, masteryUp: masteryStars(e.count) > starsBefore);
  }

  /// Ouvre les coffres ramenés : or et écailles, plus généreux en profondeur.
  List<ChestReward> openChests(List<(ChestTier, double)> found) {
    final rewards = [
      for (final (tier, depth) in found)
        ChestReward(
          tier,
          (tier.gold * (1 + depth / 60) * stats.cards.chestGoldMult * ascensionGoldMult).round(),
          (tier.scales * (1 + depth / 150) * stats.cards.scaleMult * stats.cards.chestScaleMult * ascensionGoldMult).round(),
        ),
    ];
    for (final r in rewards) {
      gold += r.gold;
      scales += r.scales;
    }
    if (rewards.isNotEmpty) _changed();
    return rewards;
  }

  void registerDive() {
    dives++;
    _changed();
  }

  /// Historique des dernières plongées (les plus récentes d'abord), affiché par le bouton Historique.
  final List<DiveLog> history = [];
  static const historySize = 20;

  void logDive(DiveLog log) {
    history.insert(0, log);
    if (history.length > historySize) history.removeRange(historySize, history.length);
    _changed();
  }

  /// Dernier objectif vu par le joueur : une pastille s'allume quand il change.
  String goalSeen = '';

  void markGoalSeen(String goal) {
    if (goalSeen == goal) return;
    goalSeen = goal;
    _changed();
  }

  /// Multiplicateur de valeur dû à la maîtrise de l'espèce.
  double masteryOf(String id) => masteryMult(bestiary[id]?.count ?? 0);

  // --- Défis du jour ---

  double bestDepth = 0;

  // --- Records (écran Classements) ---
  int totalGoldEarned = 0, bestDiveGold = 0, bestCombo = 0;
  double biggestFishCm = 0;
  String? biggestFishId;

  /// Espèce que le joueur recherche (marquée dans le bestiaire), signalée en plongée.
  String? wanted;

  void toggleWanted(String id) {
    wanted = wanted == id ? null : id;
    _changed();
  }
  String _challengeDay = '';
  List<Challenge> challenges = [];
  List<int> challengeProgress = [];
  List<bool> challengeClaimed = [];
  bool challengeBonusClaimed = false;

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  /// Tire les défis du jour s'ils sont d'un autre jour. Renvoie les défis du jour.
  List<Challenge> todayChallenges([DateTime? now]) {
    final key = _dayKey(now ?? DateTime.now());
    if (key != _challengeDay) {
      _challengeDay = key;
      challenges = Challenge.forDay(now ?? DateTime.now(), bestiary.keys.toSet(), bestDepth);
      challengeProgress = List.filled(challenges.length, 0);
      challengeClaimed = List.filled(challenges.length, false);
      challengeBonusClaimed = false;
      save();
    }
    return challenges;
  }

  bool challengeDone(int i) => challengeProgress[i] >= challenges[i].goal;

  /// Défis réussis dont la récompense n'est pas encore ramassée (+1 pour le bonus des trois).
  int get claimableChallenges {
    if (!unlocked(Feature.defis)) return 0;
    todayChallenges();
    var n = 0;
    for (var i = 0; i < challenges.length; i++) {
      if (challengeDone(i) && !challengeClaimed[i]) n++;
    }
    if (allChallengesClaimed && !challengeBonusClaimed) n++;
    return n;
  }

  bool get allChallengesClaimed => challengeClaimed.isNotEmpty && challengeClaimed.every((c) => c);

  /// Récompenses d'une quête : écailles (doublées) et or qui suit le niveau.
  int questScales(int i) => challenges[i].reward * 2;
  int questGold(int i) => (challenges[i].reward * 8 * (1 + level * 0.5)).round();
  int get questBonusGold => (300 * (1 + level * 0.5)).round();

  int claimChallenge(int i) {
    if (!challengeDone(i) || challengeClaimed[i]) return 0;
    challengeClaimed[i] = true;
    scales += questScales(i);
    gold += questGold(i);
    _changed();
    return questScales(i);
  }

  int claimChallengeBonus() {
    if (!allChallengesClaimed || challengeBonusClaimed) return 0;
    challengeBonusClaimed = true;
    scales += Challenge.allDoneBonus;
    gold += questBonusGold;
    _changed();
    return Challenge.allDoneBonus;
  }

  /// Fait avancer les défis et le record de profondeur après une plongée.
  /// Enregistre la plongée. Renvoie les records battus (icône, intitulé, nouvelle valeur), hors premières plongées.
  List<(String, String, String)> recordDiveResults(
      {required List<Catch> catches, required double maxDepth, required int chests, required int dodges, int bestCombo = 0}) {
    final broken = <(String, String, String)>[];
    if (bestDepth > 0 && maxDepth > bestDepth + 0.5) broken.add(('rank_depth', 'Plongée la plus profonde', '${maxDepth.round()} m'));
    bestDepth = max(bestDepth, maxDepth);
    final diveGold = catches.fold<int>(0, (a, c) => a + c.value);
    totalGoldEarned += diveGold;
    totalCatches += catches.length;
    totalChests += chests;
    if (bestDiveGold > 0 && diveGold > bestDiveGold) broken.add(('rank_dive', 'Meilleure plongée', '$diveGold or'));
    bestDiveGold = max(bestDiveGold, diveGold);
    if (this.bestCombo > 0 && bestCombo > this.bestCombo) broken.add(('rank_combo', 'Meilleur combo', '×$bestCombo'));
    this.bestCombo = max(this.bestCombo, bestCombo);
    final biggestBefore = biggestFishCm;
    for (final c in catches) {
      if (c.sizeCm > biggestFishCm) {
        biggestFishCm = c.sizeCm;
        biggestFishId = c.species.id;
      }
    }
    if (biggestBefore > 0 && biggestFishCm > biggestBefore) {
      broken.add(('rank_size', 'Plus gros poisson', '${biggestFishCm.round()} cm'));
    }
    if (unlocked(Feature.defis)) {
      todayChallenges();
      for (var i = 0; i < challenges.length; i++) {
        final c = challenges[i];
        final add = switch (c.kind) {
          ChallengeKind.espece => catches.where((x) => x.species.id == c.speciesId).length,
          ChallengeKind.profondeur => max(0, maxDepth.floor() - challengeProgress[i]),
          ChallengeKind.prises => catches.length,
          ChallengeKind.rares => catches.where((x) => x.species.rarity.index >= Rarity.rare.index).length,
          ChallengeKind.esquives => dodges,
          ChallengeKind.coffres => chests,
          ChallengeKind.variante => catches.where((x) => x.variant != Variant.normal).length,
        };
        challengeProgress[i] = min(c.goal, challengeProgress[i] + add);
      }
    }
    _changed();
    return broken;
  }

  // --- Échoppe (écailles) ---

  /// Appât choisi pour la prochaine plongée.
  Bait? bait;
  int cardPacksBought = 0;
  int bonusCardPicks = 0;

  bool buyBait(Bait b) {
    if (bait != null || scales < b.price) return false;
    scales -= b.price;
    bait = b;
    _changed();
    return true;
  }

  /// L'appât est utilisé : renvoie l'appât de cette plongée.
  Bait? useBait() {
    final b = bait;
    if (b != null) {
      bait = null;
      _changed();
    }
    return b;
  }

  /// Reste-t-il des cartes (ou des niveaux de cartes) à gagner ?
  bool get canDrawMoreCards => drawCards(Random(0), cards, 1, levels: cardLevels, sailors: sailorsUnlocked).isNotEmpty;

  /// Les marins sortent dans les tirages à partir du niveau 15 (le port).
  bool get sailorsUnlocked => unlocked(Feature.port);

  int get cardPackPrice => packPrice(CardPack.surprise);

  /// Paquets achetés de chaque sorte (pour les statistiques).
  final Map<CardPack, int> packsBought = {};

  /// Rareté minimale garantie des prochains tirages achetés (index de CardRarity), dans l'ordre.
  final List<int> packMins = [];

  /// Prix fixe : il ne monte pas après un achat (décision de Romain).
  int packPrice(CardPack p) => p.basePrice;

  bool buyCardPack([CardPack p = CardPack.surprise]) {
    final price = packPrice(p);
    if (scales < price || !unlocked(Feature.cartes) || !canDrawMoreCards) return false;
    scales -= price;
    packsBought[p] = (packsBought[p] ?? 0) + 1;
    cardPacksBought++;
    bonusCardPicks++;
    // Les tirages en attente passent avant : la garantie va au tirage de ce paquet.
    while (packMins.length < pendingCardPicks - 1) {
      packMins.add(0);
    }
    packMins.add(p.atLeast?.index ?? 0);
    _changed();
    return true;
  }

  // --- Boss de zone ---

  final Set<String> bossesBeaten = {};
  String _leviathanDay = '';

  bool get leviathanAvailable => _leviathanDay != _dayKey(DateTime.now());

  /// Un boss ramené : la première victoire donne un tirage de carte. Renvoie true si c'est la première.
  bool beatBoss(String id) {
    if (id == 'boss_leviathan') _leviathanDay = _dayKey(DateTime.now());
    final first = bossesBeaten.add(id);
    bossWins++;
    if (first) bonusCardPicks++;
    _changed();
    return first;
  }

  /// La mouette baladeuse lâche une bouteille.
  List<ChestReward> gullReward() => openChests([(ChestTier.bouteille, 25 + level * 4.0)]);

  // --- Succès, collections et série de connexion ---

  int totalCatches = 0, totalChests = 0, bossWins = 0;
  final Set<String> achClaimed = {};
  final Set<String> zoneCollections = {};

  /// Série de connexion : jour atteint (1 à 7) et dernier jour vu.
  int streakDay = 0;
  String _streakLast = '';

  num achValue(AchMetric m) => switch (m) {
        AchMetric.prises => totalCatches,
        AchMetric.profondeur => bestDepth,
        AchMetric.especes => bestiary.keys.where((k) => !speciesById(k).boss).length,
        AchMetric.variantes => bestiary.values.fold<int>(0, (a, e) => a + e.variants.length),
        AchMetric.boss => bossWins,
        AchMetric.or => totalGoldEarned,
        AchMetric.combo => bestCombo,
        AchMetric.coffres => totalChests,
        AchMetric.niveau => ascensions > 0 ? Player.ascensionLevel : level,
        AchMetric.ascensions => ascensions,
        AchMetric.cartes => cards.length,
        AchMetric.taille => biggestFishCm,
      };

  bool achDone(Achievement a) => achValue(a.metric) >= a.goal;
  int get claimableAchievements => achievements.where((a) => achDone(a) && !achClaimed.contains(a.id)).length;

  void claimAchievement(Achievement a) {
    if (!achDone(a) || !achClaimed.add(a.id)) return;
    scales += a.scales;
    pearls += a.pearls;
    _changed();
  }

  /// Carnet de bord : page en cours (les précédentes sont ramassées).
  int carnetStep = 0;
  CarnetPage? get carnetPage => carnetStep < carnet.length ? carnet[carnetStep] : null;
  bool get carnetReady => carnetPage != null && achValue(carnetPage!.metric) >= carnetPage!.goal;

  void claimCarnet() {
    if (!carnetReady) return;
    final p = carnetPage!;
    scales += p.scales;
    pearls += p.pearls;
    carnetStep++;
    _changed();
  }

  /// Espèces (hors boss) d'une région.
  static List<Species> speciesOfZone(Zone z) =>
      allSpecies.where((s) => !s.boss && Zone.at(s.minDepth) == z).toList();

  /// Collection complète : toutes les espèces de la région découvertes ET touchées dans le bestiaire (plus de silhouette).
  bool zoneCollectionDone(Zone z) => speciesOfZone(z).every((s) => bestiary[s.id]?.claimed ?? false);
  bool zoneCollectionClaimable(Zone z) => zoneCollectionDone(z) && !zoneCollections.contains(z.name);
  int get claimableCollections => Zone.values.where(zoneCollectionClaimable).length;

  /// Écailles d'une collection de région (en plus d'un tirage de carte).
  static int zoneCollectionScales(Zone z) => 80 * (z.index + 1);

  void claimZoneCollection(Zone z) {
    if (!zoneCollectionClaimable(z)) return;
    zoneCollections.add(z.name);
    scales += zoneCollectionScales(z);
    if (unlocked(Feature.cartes) && canDrawMoreCards) {
      bonusCardPicks++;
    } else {
      scales += 100;
    }
    _changed();
  }

  /// La série de connexion se débloque au niveau 5.
  static const streakLevel = 5;

  /// Premier passage de la journée : avance la série et renvoie le jour à récompenser, sinon null.
  /// Un jour manqué ne remet pas tout à zéro : on recule d'un jour seulement.
  int? checkDailyLogin([DateTime? now]) {
    if (level < streakLevel && ascensions == 0) return null;
    now ??= DateTime.now();
    final today = _dayKey(now);
    if (_streakLast == today) return null;
    final yesterday = _dayKey(now.subtract(const Duration(days: 1)));
    if (_streakLast.isEmpty) {
      streakDay = 1;
    } else if (_streakLast == yesterday) {
      streakDay = streakDay >= 7 ? 1 : streakDay + 1;
    } else {
      streakDay = max(1, streakDay - 1);
    }
    _streakLast = today;
    return streakDay;
  }

  /// Donne la récompense du jour de la série.
  void claimStreak(int day) {
    final r = StreakReward.values[(day - 1).clamp(0, 6)];
    gold += (r.gold * level * ascensionGoldMult).round();
    scales += (r.scales * ascensionGoldMult).round();
    pearls += (r.pearls * ascensionGoldMult).round();
    if (r.pack != null) {
      if (unlocked(Feature.cartes) && canDrawMoreCards) {
        bonusCardPicks++;
        while (packMins.length < pendingCardPicks - 1) {
          packMins.add(0);
        }
        packMins.add(r.pack!);
      } else {
        scales += 150;
      }
    }
    _changed();
  }

  // --- La flotte (idle) ---

  final Map<BoatType, Boat> fleet = {};

  bool boatUnlocked(BoatType b) => b.ascensions > 0 ? ascensions >= b.ascensions : (level >= b.level || ascensions > 0);

  /// Régions où un bateau peut aller : atteintes en plongée et pas plus loin que ce qu'il permet.
  List<Zone> boatZones(BoatType b) =>
      Zone.values.where((z) => z.index <= b.maxZone.index && (z.top <= bestDepth || z == Zone.lagon)).toList();

  bool canBuyBoat(BoatType b) => boatUnlocked(b) && !fleet.containsKey(b) && gold >= b.price;

  void buyBoat(BoatType b, [DateTime? now]) {
    if (!canBuyBoat(b)) return;
    gold -= b.price;
    fleet[b] = Boat(b, boatZones(b).last, (now ?? DateTime.now()).millisecondsSinceEpoch);
    _changed();
  }

  /// Niveau du marin [id] s'il est embarqué sur ce bateau (0 sinon).
  int _crew(Boat b, String id) => b.sailor == id ? cardLevel(id) : 0;
  double _crewBonus(Boat b, String id, double base, double perLevel) {
    final lv = _crew(b, id);
    return lv == 0 ? 0 : base + perLevel * (lv - 1);
  }

  double boatHoldHours(Boat b) =>
      b.type.holdHours * (1 + 0.25 * b.level(BoatUpgrade.cale)) + _crewBonus(b, 'marin_cuisinier', 1, 0.5);
  double boatFishPerHour(Boat b) =>
      fleetFishPerHour * (1 + 0.3 * b.level(BoatUpgrade.filet)) * (1 + _crewBonus(b, 'marin_mousse', 0.2, 0.1));

  /// Marins possédés, et ceux qui ne sont sur aucun autre bateau.
  List<String> get ownedSailors => cards.where((id) => cardById(id)?.isSailor ?? false).toList();
  List<String> freeSailors(Boat b) =>
      ownedSailors.where((id) => !fleet.values.any((o) => o != b && o.sailor == id)).toList();

  void setSailor(Boat b, String? id) {
    if (id != null && !freeSailors(b).contains(id)) return;
    collectBoat(b, save: false);
    b.sailor = id;
    _changed();
  }

  /// Heures de pêche accumulées (plafonnées à la cale). Une horloge qui recule repart de zéro.
  double boatHours(Boat b, [DateTime? now]) {
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (t < b.since) b.since = t;
    // Pas de pêche pendant une excursion : on ne compte qu'à partir du retour.
    if (b.excursion != null) {
      if (t < b.excursionEnd) return 0;
      return min(boatHoldHours(b), (t - max(b.since, b.excursionEnd)) / 3600000);
    }
    return min(boatHoldHours(b), (t - b.since) / 3600000);
  }

  double boatFill(Boat b, [DateTime? now]) => b.away(now) ? 0 : boatHours(b, now) / boatHoldHours(b);

  int boatUpgradeCost(Boat b, BoatUpgrade u) => u.costAt(b.type, b.level(u));
  bool canUpgradeBoat(Boat b, BoatUpgrade u) => b.level(u) < BoatUpgrade.maxLevel && gold >= boatUpgradeCost(b, u);

  void upgradeBoat(Boat b, BoatUpgrade u) {
    if (!canUpgradeBoat(b, u)) return;
    // On vide la cale d'abord : la nouvelle vitesse compte à partir de maintenant.
    gold -= boatUpgradeCost(b, u);
    collectBoat(b, save: false);
    b.levels[u] = b.level(u) + 1;
    _changed();
  }

  /// Change la région d'un bateau. Ce qu'il a déjà pêché est ramassé avant.
  IdleHaul? sendBoat(Boat b, Zone z, [DateTime? now]) {
    if (!boatZones(b.type).contains(z) || b.away(now)) return null;
    final haul = collectBoat(b, now: now, save: false);
    b.zone = z;
    _changed();
    return haul;
  }

  /// Pêche d'un bateau depuis la dernière fois, tirée d'un coup. La cale est vidée.
  IdleHaul collectBoat(Boat b, {DateTime? now, Random? rng, bool save = true}) {
    now ??= DateTime.now();
    rng ??= Random();
    final haul = IdleHaul();
    if (b.away(now)) return haul;
    final hours = boatHours(b, now);
    b.since = now.millisecondsSinceEpoch;
    // Espèces de la région déjà dans le bestiaire (la flotte ne découvre rien).
    final pool = Player.speciesOfZone(b.zone).where((s) => bestiary.containsKey(s.id)).toList();
    if (pool.isEmpty || hours <= 0) {
      if (save) _changed();
      return haul;
    }
    final sonar = (1 + 0.35 * b.level(BoatUpgrade.sonar) + (b.type == BoatType.sousMarin ? 0.5 : 0)) *
        (1 + _crewBonus(b, 'marin_vigie', 0.4, 0.15));
    double w(Species s) => s.rarity.weight * (s.rarity.index >= Rarity.rare.index ? sonar : 1);
    final total = pool.fold<double>(0, (a, s) => a + w(s));
    final count = (hours * boatFishPerHour(b)).floor();
    final sell = stats.sellMultiplier * fleetValueShare * ascensionGoldMult * (1 + _crewBonus(b, 'marin_vieux_loup', 0.4, 0.15));
    for (var i = 0; i < count; i++) {
      var r = rng.nextDouble() * total;
      var pick = pool.last;
      for (final s in pool) {
        r -= w(s);
        if (r <= 0) {
          pick = s;
          break;
        }
      }
      haul.fish[pick.id] = (haul.fish[pick.id] ?? 0) + 1;
      haul.gold += pick.value * sell * (0.6 + 0.8 * rng.nextDouble());
      haul.scales += Catch.scalesByRarity[pick.rarity.index] * 0.5;
      haul.xp += pick.xp * 0.1;
      // Le sous-marin ramène parfois une variante (argentée ou dorée).
      if (b.type == BoatType.sousMarin && rng.nextDouble() < 0.01) {
        final v = rng.nextDouble() < 0.8 ? Variant.argente : Variant.dore;
        final e = bestiary[pick.id];
        if (e != null && e.variants.add(v.name)) haul.newVariants.add('${pick.name} ${v.label.toLowerCase()}');
        haul.gold += pick.value * sell * (v.valueMult - 1);
      }
    }
    gold += haul.gold.round();
    scales += (haul.scales * ascensionGoldMult).round();
    xp += haul.xp.round();
    if (save) _changed();
    return haul;
  }

  /// Vide toutes les cales (au retour dans le jeu ou depuis le port).
  IdleHaul collectFleet([DateTime? now]) {
    final all = IdleHaul();
    for (final b in fleet.values) {
      all.add(collectBoat(b, now: now, save: false));
    }
    _changed();
    return all;
  }

  /// Ce que la flotte a pêché, pour le récap « Pendant ton absence ».
  double fleetFillHours([DateTime? now]) =>
      fleet.values.where((b) => !b.away(now)).fold<double>(0, (a, b) => a + boatHours(b, now));

  bool get anyHoldFull => fleet.values.any((b) => !b.away() && boatFill(b) >= 1);
  bool get anyExcursionBack => fleet.values.any((b) => b.excursion != null && !b.away());

  /// Envoie un bateau en excursion : il ne pêche pas, mais ramène un butin rare au retour.
  void startExcursion(Boat b, Excursion e, [DateTime? now]) {
    if (b.away(now) || b.excursion != null) return;
    collectBoat(b, now: now, save: false);
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    b.excursion = e;
    b.excursionEnd = t + (e.hours * 3600000 * (1 - _crewBonus(b, 'marin_timonier', 0.2, 0.05))).round();
    _changed();
  }

  /// Butin d'une excursion revenue.
  ExcursionLoot? claimExcursion(Boat b, {DateTime? now, Random? rng}) {
    final e = b.excursion;
    if (e == null || b.away(now)) return null;
    rng ??= Random();
    final tier = b.type.index + 1;
    final loot = ExcursionLoot(
      scales: ((30 + 10 * tier) * e.hours * ascensionGoldMult).round(),
      pearls: ((e == Excursion.courte ? 3 : (e == Excursion.longue ? 12 : 30)) *
              tier *
              ascensionGoldMult *
              (1 + _crewBonus(b, 'marin_perliere', 0.5, 0.2)))
          .round(),
      card: unlocked(Feature.cartes) &&
          canDrawMoreCards &&
          (e == Excursion.grande || (e == Excursion.longue && rng.nextDouble() < 0.35)),
    );
    scales += loot.scales;
    pearls += loot.pearls;
    if (loot.card) bonusCardPicks++;
    // La pêche reprend au retour du bateau, pas pendant le voyage.
    b.since = min((now ?? DateTime.now()).millisecondsSinceEpoch, max(b.since, b.excursionEnd));
    b.excursion = null;
    b.excursionEnd = 0;
    _changed();
    return loot;
  }

  // --- Sauvegarde ---

  void _changed() {
    notifyListeners();
    save();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_toJson()));
  }

  /// La partie entière, pour la sauvegarde Google.
  String exportSave() => jsonEncode(_toJson());

  /// Remplace la partie par une sauvegarde Google. L'ancienne reste en copie de secours.
  Future<bool> importSave(String raw) async {
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(_key);
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      if (before != null) {
        try {
          _fromJson(jsonDecode(before) as Map<String, dynamic>);
        } catch (_) {}
      }
      return false;
    }
    if (before != null) await prefs.setString(_backupKey, before);
    await prefs.setString(_key, raw);
    notifyListeners();
    return true;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return;
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      // Sauvegarde lue sans problème : on en garde une copie de secours.
      await prefs.setString(_backupKey, raw);
    } catch (_) {
      // Sauvegarde abîmée : on relit la copie de secours, sinon on repart de zéro plutôt que de planter.
      final backup = prefs.getString(_backupKey);
      try {
        if (backup != null) _fromJson(jsonDecode(backup) as Map<String, dynamic>);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> reset() async {
    gold = 0;
    xp = 0;
    dives = 0;
    scales = 0;
    upgrades.clear();
    bestiary.clear();
    cards.clear();
    cardPicksDone = 0;
    seenFeatures.clear();
    seenUpgrades.clear();
    bestDepth = 0;
    wanted = null;
    totalGoldEarned = 0;
    bestDiveGold = 0;
    bestCombo = 0;
    biggestFishCm = 0;
    biggestFishId = null;
    bait = null;
    cardPacksBought = 0;
    packsBought.clear();
    packMins.clear();
    bonusCardPicks = 0;
    bossesBeaten.clear();
    cardLevels.clear();
    equippedPower = null;
    equippedCards.clear();
    cardCopies.clear();
    pearls = 0;
    ascensions = 0;
    ascensionPickPending = false;
    _leviathanDay = '';
    _challengeDay = '';
    totalCatches = 0;
    totalChests = 0;
    bossWins = 0;
    achClaimed.clear();
    carnetStep = 0;
    history.clear();
    goalSeen = '';
    zoneCollections.clear();
    fleet.clear();
    streakDay = 0;
    _streakLast = '';
    _changed();
  }

  Map<String, dynamic> _toJson() => {
        'gold': gold,
        'xp': xp,
        'dives': dives,
        'scales': scales,
        'cards': cards.toList(),
        'cardPicks': cardPicksDone,
        'seen': seenFeatures.toList(),
        'seenUp': seenUpgrades.toList(),
        'bestDepth': bestDepth,
        'wanted': wanted,
        'rec': {'g': totalGoldEarned, 'd': bestDiveGold, 'c': bestCombo, 'f': biggestFishCm, 'fi': biggestFishId},
        'bait': bait?.name,
        'packs': cardPacksBought,
        'packsBy': {for (final e in packsBought.entries) e.key.name: e.value},
        'packMins': packMins,
        'bonusPicks': bonusCardPicks,
        'bosses': bossesBeaten.toList(),
        'cardLv': cardLevels,
        'power': equippedPower,
        'equipped': equippedCards.toList(),
        'copies': cardCopies,
        'pearls': pearls,
        'pearlsV2': true,
        'ascensions': ascensions,
        'ascPick': ascensionPickPending,
        'tensionTuto': tensionTutoSeen,
        'bossTuto': bossTutoSeen,
        'harpoonTuto': harpoonTutoSeen,
        'brakeTuto': brakeTutoSeen,
        'starTuto': starTutoSeen,
        'leviathan': _leviathanDay,
        'fleet': {for (final b in fleet.values) b.type.name: b.toJson()},
        'hist': [for (final h in history) h.toJson()],
        'goalSeen': goalSeen,
        'ach': {
          'n': totalCatches,
          'ch': totalChests,
          'bw': bossWins,
          'ok': achClaimed.toList(),
          'col': zoneCollections.toList(),
          'sd': streakDay,
          'sl': _streakLast,
          'cp': carnetStep,
        },
        'defis': {
          'd': _challengeDay,
          'l': [
            for (final c in challenges) {'k': c.kind.name, 'g': c.goal, 'r': c.reward, 's': c.speciesId}
          ],
          'p': challengeProgress,
          'c': challengeClaimed,
          'b': challengeBonusClaimed,
        },
        'upgrades': {for (final e in upgrades.entries) e.key.name: e.value},
        'bestiary': {for (final e in bestiary.entries) e.key: e.value.toJson()},
      };

  void _fromJson(Map<String, dynamic> j) {
    gold = j['gold'] as int? ?? 0;
    xp = j['xp'] as int? ?? 0;
    dives = j['dives'] as int? ?? 0;
    scales = j['scales'] as int? ?? 0;
    cards
      ..clear()
      ..addAll((j['cards'] as List<dynamic>? ?? []).cast<String>().where((id) => cardById(id) != null));
    cardPicksDone = j['cardPicks'] as int? ?? 0;
    seenFeatures
      ..clear()
      ..addAll((j['seen'] as List<dynamic>? ?? []).cast<String>());
    seenUpgrades
      ..clear()
      ..addAll((j['seenUp'] as List<dynamic>?)?.cast<String>() ?? Upgrade.values.map((u) => u.name));
    bestDepth = (j['bestDepth'] as num?)?.toDouble() ?? 0;
    wanted = j['wanted'] as String?;
    final rec = j['rec'] as Map<String, dynamic>?;
    totalGoldEarned = rec?['g'] as int? ?? 0;
    bestDiveGold = rec?['d'] as int? ?? 0;
    bestCombo = rec?['c'] as int? ?? 0;
    biggestFishCm = (rec?['f'] as num?)?.toDouble() ?? 0;
    biggestFishId = rec?['fi'] as String?;
    bait = Bait.values.where((b) => b.name == j['bait']).firstOrNull;
    cardPacksBought = j['packs'] as int? ?? 0;
    packsBought.clear();
    final pb = j['packsBy'] as Map<String, dynamic>?;
    if (pb == null) {
      // Ancienne sauvegarde : tous les paquets achetés étaient des paquets surprise.
      if (cardPacksBought > 0) packsBought[CardPack.surprise] = cardPacksBought;
    } else {
      for (final e in pb.entries) {
        final p = CardPack.values.where((v) => v.name == e.key).firstOrNull;
        if (p != null) packsBought[p] = e.value as int;
      }
    }
    packMins
      ..clear()
      ..addAll((j['packMins'] as List<dynamic>? ?? []).cast<int>());
    bonusCardPicks = j['bonusPicks'] as int? ?? 0;
    cardLevels
      ..clear()
      ..addAll((j['cardLv'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, v as int)));
    bossesBeaten
      ..clear()
      ..addAll((j['bosses'] as List<dynamic>? ?? []).cast<String>());
    _leviathanDay = j['leviathan'] as String? ?? '';
    equippedPower = j['power'] as String?;
    cardCopies
      ..clear()
      ..addAll((j['copies'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, v as int)));
    pearls = j['pearls'] as int? ?? 0;
    // Les perles valent désormais 60 à 300 par amélioration (avant : 1 à 7) : on convertit l'ancien stock.
    if (j['pearlsV2'] != true) pearls *= 40;
    ascensions = j['ascensions'] as int? ?? 0;
    ascensionPickPending = j['ascPick'] as bool? ?? false;
    tensionTutoSeen = j['tensionTuto'] as bool? ?? false;
    bossTutoSeen = j['bossTuto'] as bool? ?? false;
    harpoonTutoSeen = j['harpoonTuto'] as bool? ?? false;
    brakeTutoSeen = j['brakeTuto'] as bool? ?? false;
    starTutoSeen = j['starTuto'] as bool? ?? false;
    // « Hameçon total » est devenu un pouvoir : ceux qui l'avaient reçoivent « Gros hameçon ».
    if (cards.remove('hamecon_total')) {
      cards.add('gros_hamecon');
      equippedPower ??= 'gros_hamecon';
    }
    if (equippedPower != null && !cards.contains(equippedPower)) equippedPower = null;
    equippedCards
      ..clear()
      ..addAll((j['equipped'] as List<dynamic>? ?? []).cast<String>());
    // Ancienne sauvegarde (pas encore d'emplacements) : on équipe les meilleures cartes.
    if (j['equipped'] == null) _autoEquip();
    final d = j['defis'] as Map<String, dynamic>?;
    if (d != null) {
      try {
        final list = [
          for (final c in d['l'] as List<dynamic>)
            Challenge(ChallengeKind.values.byName(c['k'] as String), c['g'] as int, c['r'] as int, speciesId: c['s'] as String?)
        ];
        challenges = list;
        challengeProgress = (d['p'] as List<dynamic>).cast<int>().toList();
        challengeClaimed = (d['c'] as List<dynamic>).cast<bool>().toList();
        challengeBonusClaimed = d['b'] as bool? ?? false;
        _challengeDay = d['d'] as String? ?? '';
        if (challengeProgress.length != list.length || challengeClaimed.length != list.length) _challengeDay = '';
      } catch (_) {
        _challengeDay = '';
      }
    }
    upgrades.clear();
    (j['upgrades'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades[u.first] = v as int;
    });
    // L'hameçon a été retiré : on rembourse ce qu'il a coûté.
    final hook = upgrades.remove(Upgrade.hamecon) ?? 0;
    for (var i = 0; i < hook; i++) {
      gold += Upgrade.hamecon.legacyCostAt(i);
    }
    bestiary.clear();
    (j['bestiary'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (allSpecies.any((s) => s.id == k)) {
        bestiary[k] = BestiaryEntry.fromJson(v as Map<String, dynamic>);
      }
    });
    fleet.clear();
    (j['fleet'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final t = BoatType.values.where((b) => b.name == k).firstOrNull;
      if (t != null) fleet[t] = Boat.fromJson(t, v as Map<String, dynamic>);
    });
    final ach = j['ach'] as Map<String, dynamic>?;
    if (ach == null) {
      // Ancienne sauvegarde : on reprend ce qu'on peut (prises du bestiaire, boss déjà battus).
      totalCatches = bestiary.values.fold<int>(0, (a, e) => a + e.count);
      totalChests = 0;
      bossWins = bossesBeaten.length;
    } else {
      totalCatches = ach['n'] as int? ?? 0;
      totalChests = ach['ch'] as int? ?? 0;
      bossWins = ach['bw'] as int? ?? 0;
    }
    achClaimed
      ..clear()
      ..addAll((ach?['ok'] as List<dynamic>? ?? []).cast<String>());
    zoneCollections
      ..clear()
      ..addAll((ach?['col'] as List<dynamic>? ?? []).cast<String>());
    streakDay = ach?['sd'] as int? ?? 0;
    _streakLast = ach?['sl'] as String? ?? '';
    carnetStep = ach?['cp'] as int? ?? 0;
    history
      ..clear()
      ..addAll([
        for (final h in (j['hist'] as List<dynamic>? ?? []))
          if (h is Map<String, dynamic>) DiveLog.fromJson(h),
      ]);
    goalSeen = j['goalSeen'] as String? ?? '';
    // Anciennes sauvegardes : on reprend les records du bestiaire.
    if (j['rec'] == null) {
      for (final e in bestiary.entries) {
        if (e.value.bestSize > biggestFishCm) {
          biggestFishCm = e.value.bestSize;
          biggestFishId = e.key;
        }
      }
    }
  }
}

/// Un bateau de la flotte.
class Boat {
  Boat(this.type, this.zone, this.since);

  final BoatType type;
  Zone zone;

  /// Début de la pêche en cours (millisecondes).
  int since;
  final Map<BoatUpgrade, int> levels = {};
  Excursion? excursion;
  int excursionEnd = 0;

  /// Carte de marin embarquée (identifiant), ou null.
  String? sailor;

  int level(BoatUpgrade u) => levels[u] ?? 0;

  /// En excursion et pas encore revenu.
  bool away([DateTime? now]) => excursion != null && (now ?? DateTime.now()).millisecondsSinceEpoch < excursionEnd;

  Duration excursionLeft([DateTime? now]) =>
      Duration(milliseconds: max(0, excursionEnd - (now ?? DateTime.now()).millisecondsSinceEpoch));

  Map<String, dynamic> toJson() => {
        'z': zone.name,
        's': since,
        'l': {for (final e in levels.entries) e.key.name: e.value},
        'x': excursion?.name,
        'xe': excursionEnd,
        'm': sailor,
      };

  factory Boat.fromJson(BoatType t, Map<String, dynamic> j) {
    final b = Boat(t, Zone.values.where((z) => z.name == j['z']).firstOrNull ?? Zone.lagon, j['s'] as int? ?? 0);
    (j['l'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = BoatUpgrade.values.where((x) => x.name == k).firstOrNull;
      if (u != null) b.levels[u] = v as int;
    });
    b.excursion = Excursion.values.where((e) => e.name == j['x']).firstOrNull;
    b.excursionEnd = j['xe'] as int? ?? 0;
    b.sailor = j['m'] as String?;
    return b;
  }
}

/// Pêche ramenée par la flotte.
class IdleHaul {
  final Map<String, int> fish = {};
  double gold = 0, scales = 0, xp = 0;
  final List<String> newVariants = [];

  int get count => fish.values.fold(0, (a, n) => a + n);
  bool get isEmpty => fish.isEmpty;

  void add(IdleHaul o) {
    o.fish.forEach((k, n) => fish[k] = (fish[k] ?? 0) + n);
    gold += o.gold;
    scales += o.scales;
    xp += o.xp;
    newVariants.addAll(o.newVariants);
  }
}

class ExcursionLoot {
  const ExcursionLoot({required this.scales, required this.pearls, required this.card});
  final int scales, pearls;
  final bool card;
}

/// Paquets de cartes de l'échoppe.
enum CardPack {
  surprise('Paquet surprise', 'Un tirage de carte de plus, tout de suite.', 400, null),
  rare('Paquet rare', 'Un tirage avec au moins une carte rare ou mieux.', 1000, CardRarity.rare),
  epique('Paquet épique', 'Un tirage avec au moins une carte épique ou mieux.', 2500, CardRarity.epique);

  const CardPack(this.label, this.description, this.basePrice, this.atLeast);
  final String label, description;
  final int basePrice;
  final CardRarity? atLeast;
}


/// Une plongée de l'historique.
class DiveLog {
  DiveLog({required this.time, required this.depth, required this.gold, required this.fish, this.note = ''});

  final DateTime time;
  final double depth;
  final int gold;

  /// Noms des poissons ramenés.
  final List<String> fish;

  /// Ligne en plus : boss battu, coffre perdu, plongée abandonnée…
  final String note;

  Map<String, dynamic> toJson() => {'t': time.millisecondsSinceEpoch, 'd': depth, 'g': gold, 'f': fish, 'n': note};

  factory DiveLog.fromJson(Map<String, dynamic> j) => DiveLog(
        time: DateTime.fromMillisecondsSinceEpoch(j['t'] as int? ?? 0),
        depth: (j['d'] as num? ?? 0).toDouble(),
        gold: j['g'] as int? ?? 0,
        fish: (j['f'] as List<dynamic>? ?? []).cast<String>(),
        note: j['n'] as String? ?? '',
      );
}
