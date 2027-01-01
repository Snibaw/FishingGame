import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:archive/archive.dart' show GZipDecoder, GZipEncoder;
import 'package:shared_preferences/shared_preferences.dart';

import '../lang.dart';
import '../data/achievements.dart';
import '../data/boss_stars.dart';
import '../data/bubble.dart';
import 'firsts.dart';
import '../data/cards.dart';
import '../data/coop.dart';
import '../data/crew.dart';
import '../data/abordage.dart';
import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/features.dart';
import '../data/fleet.dart';
import '../data/road.dart';
import '../data/species.dart';
import '../data/team_dive.dart';
import '../data/titles.dart';
import '../data/town.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';

part 'coop_save.dart';
part 'crew_save.dart';
part 'town.dart';

/// Une prise ramenée à la surface.
class Catch {
  const Catch({
    required this.species,
    required this.sizeCm,
    required this.value,
    required this.xp,
    this.scales = 0,
    this.blackNacre = 0,
    this.variant = Variant.normal,
    this.mutation = Mutation.aucune,
    this.isDaily = false,
    this.isNew = false,
    this.isNewVariant = false,
    this.isRecord = false,
    this.masteryUp = false,
    this.speciesCount = 0,
  });

  final Species species;
  final double sizeCm;
  final double value;
  final int xp;
  final int scales;
  final int blackNacre;
  final Variant variant;
  final Mutation mutation;

  /// C'est le poisson du jour : bonus de valeur et d'écailles.
  final bool isDaily;
  final bool isNew;
  final bool isNewVariant;
  final bool isRecord;

  /// Cette prise fait gagner une étoile de maîtrise sur l'espèce.
  final bool masteryUp;

  /// Prises de l'espèce, celle-ci comprise (rempli à l'enregistrement).
  final int speciesCount;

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
    int extraScales = 0,
  }) {
    // Taille entre 60 % et 150 % de la moyenne, les grandes tailles étant plus rares.
    final r = rng.nextDouble();
    final factor = 0.6 + 0.9 * pow(r, 2.2);
    final size = s.sizeCm * factor * mutation.sizeMult;
    final mult = sellMultiplier * mutation.valueMult * (isDaily ? dailyValueMult : 1);
    // Une variante vaut une part du boss au-dessus : sa taille compte moins que pour un poisson normal.
    final base = variant == Variant.normal
        ? ownGold(s) * factor * factor
        : max(variantValue(s, variant) * (0.8 + 0.2 * factor), ownGold(s) * factor * factor * variant.valueMult);
    final isAbyss = s.minDepth >= abyssDepth;
    final abyssGoldBonus = isAbyss ? (s.world == 0 ? 1.5 : 1.2) * (s.boss ? 1.25 : 1.0) : 1.0;
    final abyssScaleBonus = isAbyss ? (s.boss ? 1.5 : 1.25) : 1.0;
    final rawValue = base * mult * abyssGoldBonus * goldCurve(s);
    final value = !rawValue.isFinite || rawValue >= Upgrade.maxSafeGold
        ? Upgrade.maxSafeGold
        : max(1.0, rawValue.roundToDouble());
    final scales = (variantScales(s, variant, scalesByRarity[s.rarity.index]) *
            scaleMult *
            abyssScaleBonus *
            (isDaily ? 2 : 1) *
            (mutation == Mutation.aucune ? 1 : Mutation.scaleMult))
        .round();
    // L'XP dépend aussi de la taille et de la variante, avec réduction d'équilibrage dans les mondes 3 et 4.
    final worldXpFactor = switch (s.world) { 2 => 0.45, 3 => 0.25, _ => 1.0 };
    final rawXp = variantXp(s, variant) *
        xpMult *
        worldXpFactor *
        (0.7 + 0.6 * factor) *
        (mutation == Mutation.aucune ? 1 : Mutation.xpMult);
    final xp = !rawXp.isFinite || rawXp >= Upgrade.maxSafeInt
        ? Upgrade.maxSafeInt
        : max(1, rawXp.round());
    return Catch(
      species: s,
      sizeCm: size,
      value: value,
      xp: xp,
      scales: max(1, scales) + extraScales,
      variant: variant,
      mutation: mutation,
      isDaily: isDaily,
    );
  }

  /// Prise qui mérite son animation : première fois, boss, grande rareté, variante ou mutation.
  bool get worthReveal =>
      isNew ||
      isNewVariant ||
      masteryUp ||
      blackNacre > 0 ||
      species.boss ||
      species.rarity.index >= Rarity.epique.index ||
      variant.index >= Variant.dore.index ||
      mutation != Mutation.aucune;

  Catch annotate({required bool isNew, required bool isNewVariant, required bool isRecord, bool masteryUp = false, int speciesCount = 0, int? blackNacre}) => Catch(
        species: species,
        sizeCm: sizeCm,
        value: value,
        xp: xp,
        scales: scales,
        blackNacre: blackNacre ?? this.blackNacre,
        variant: variant,
        mutation: mutation,
        isDaily: isDaily,
        isNew: isNew,
        isNewVariant: isNewVariant,
        isRecord: isRecord,
        masteryUp: masteryUp,
        speciesCount: speciesCount,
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
        mutations: {...(j['m'] as List<dynamic>? ?? []).cast<String>().map(Mutation.migrate)},
      );
}

/// Récompense d'un coffre ouvert à la surface.
class ChestReward {
  const ChestReward(this.tier, this.gold, this.scales, [this.card = false]);
  final ChestTier tier;
  final double gold;
  final int scales;

  /// Chasseur de trésors : ce coffre contenait une carte (un tirage offert).
  final bool card;
}

/// Toute la progression du joueur, sauvegardée sur le téléphone.
class Player extends ChangeNotifier {
  static const _key = 'save_v1';

  /// À augmenter dès qu'une information est ajoutée à la partie (_toJson) : un appareil pas encore à jour
  /// refuse alors la partie en ligne au lieu de perdre ce qu'il ne connaît pas. Vérifié par test/online_test.dart.
  static const saveFormat = 44;
  static const _backupKey = 'save_v1_secours';

  /// Or par monde : chaque monde a sa propre bourse (gold5 = La fosse infinie).
  double gold0 = 0, gold2 = 0, gold3 = 0, gold4 = 0, gold5 = 0;
  double goldOf(int w) => switch (w) { 1 => gold2, 2 => gold3, 3 => gold4, 4 => gold5, _ => gold0 };
  double get gold => goldOf(world);
  set gold(double v) {
    switch (world) {
      case 1:
        gold2 = v;
      case 2:
        gold3 = v;
      case 3:
        gold4 = v;
      case 4:
        gold5 = v;
      default:
        gold0 = v;
    }
  }
  int xp = 0;
  int dives = 0;
  int playSeconds = 0;

  void addPlayTime(int seconds) {
    if (seconds <= 0) return;
    playSeconds += seconds;
    _changed();
  }
  int scales = 0;
  final Map<Upgrade, int> upgrades = {};

  /// Cannes propres aux mondes 2, 3, 4 et La fosse infinie (5).
  final Map<Upgrade, int> upgrades2 = {};
  final Map<Upgrade, int> upgrades3 = {};
  final Map<Upgrade, int> upgrades4 = {};
  final Map<Upgrade, int> upgrades5 = {};

  // --- Mondes ---

  /// Monde où l'on pêche : 0 mer, 1 préhistoire, 2 volcanique, 3 astrale, 4 La fosse infinie.
  int world = 0;
  static const pitWorld = 4;
  bool get inPit => world == pitWorld;

  /// Ascension et niveau qui ouvrent chaque monde.
  static const worldAscensions = [0, 2, 5, 10];
  static const worldMinLevels = [1, 50, 100, 250];
  static List<String> get worldNames => [tr('La mer', 'The Sea'), tr('La mer préhistorique', 'The Prehistoric Sea'), tr('Les mers volcaniques', 'The Volcanic Seas'), tr('La mer astrale', 'The Astral Sea')];

  /// Mondes jouables (hors Fosse infinie, gérée à part).
  static const playableWorlds = 4;

  bool worldUnlocked(int w) =>
      w == pitWorld ? pitUnlocked : (w < playableWorlds && ascensions >= worldAscensions[w] && level >= worldMinLevels[w]);

  void setWorld(int w) {
    if (!worldUnlocked(w) || w == world) return;
    world = w;
    if (!availableStartDepths.contains(startDepth)) startDepth = 0;
    _changed();
  }

  /// La canne du monde en cours.
  Map<Upgrade, int> get canne => switch (world) { 1 => upgrades2, 2 => upgrades3, 3 => upgrades4, 4 => upgrades5, _ => upgrades };

  /// Multiplicateur du coût des améliorations selon le monde.
  static const _worldCostMult = [1, 25, 350, 5000, 50000];
  static int worldCostMultOf(int w) => _worldCostMult[w.clamp(0, 4)];
  int get worldCostMult => worldCostMultOf(world);
  double upgradeCost(Upgrade u) {
    final raw = u.costAt(levelOf(u)) * worldCostMult;
    return Upgrade.clampGold(raw);
  }

  /// Nacre noire : monnaie des Abysses (gagnée sous 2000 m, conservée à l'ascension).
  int blackNacre = 0;

  /// Trophées permanents (jamais effacés à l'ascension) : servent au +5 % / +0,5 % et aux déblocages Abysses.
  final Set<String> trophyBosses = {};
  final Set<String> trophyApexBosses = {};

  /// Palmarès des boss depuis toujours, pour l'affichage seulement : les trophées (notés à l'ascension) et ce
  /// cycle, plus ce que disent le bestiaire et les étoiles d'une partie d'avant les trophées.
  Set<String> get everBeatenBosses => {
        ...trophyBosses,
        ...bossesBeaten,
        for (final id in bestiary.keys)
          if (id != skeletonId && speciesById(id).boss) id,
        for (final e in bossStars.entries)
          if (e.value & BossStar.beaten.bit != 0) e.key,
      };

  /// Idem en Apex. Les victoires d'un cycle clos avant les trophées (20/12) n'ont laissé aucune trace.
  Set<String> get everBeatenApexBosses => {...trophyApexBosses, ...apexBossesBeaten};

  /// Score « Boss vaincus » : 1 par boss unique + 1 par boss Apex unique (max = nb boss × 2).
  int get uniqueBossesScore =>
      {...trophyBosses, ...bossesBeaten}.length + {...trophyApexBosses, ...apexBossesBeaten}.length;

  /// Score « Mondes » : mondes de base débloqués + mondes étendus débloqués (max = 8).
  int get unlockedWorldsScore {
    var total = 0;
    for (var w = 0; w < playableWorlds; w++) {
      if (ascensions >= worldAscensions[w]) total++;
      if (abyssUnlockedOf(w)) total++;
    }
    return total;
  }

  /// Surcharge de canne par monde (0..10), remise à 0 à chaque ascension.
  /// Niveau 10 débloque 2000–4000 m dans ce monde pour le reste du cycle.
  final List<int> rodOvercharge = [0, 0, 0, 0];
  int rodOverchargeOf(int w) => rodOvercharge[w.clamp(0, 3)];
  int get currentRodOvercharge => rodOverchargeOf(world);

  /// Étape du Bathyscaphe (0..4) : chaque étape ouvre l'accès abyssal d'un monde.
  int bathyscapheStage = 0;

  /// Vrai dès que le joueur a ouvert le menu Bathyscaphe au moins une fois.
  bool seenBathyscaphe = false;
  void markBathyscapheSeen() {
    if (seenBathyscaphe) return;
    seenBathyscaphe = true;
    _changed();
  }

  bool rodAllMaxed([int? w]) {
    final target = w ?? world;
    final map = switch (target) { 1 => upgrades2, 2 => upgrades3, 3 => upgrades4, 4 => upgrades5, _ => upgrades };
    for (final u in Upgrade.values) {
      if (u.maxLevel <= 0 || !u.worlds.contains(target)) continue;
      if (u == Upgrade.scaphandre) continue;
      if ((map[u] ?? 0) < u.maxLevel) return false;
    }
    return true;
  }

  double rodFullCost([int? w]) {
    final target = w ?? world;
    final mult = worldCostMultOf(target);
    var sum = 0.0;
    for (final u in Upgrade.values) {
      if (u.maxLevel <= 0 || !u.worlds.contains(target)) continue;
      if (u == Upgrade.scaphandre) continue;
      for (var lv = 0; lv < u.maxLevel; lv++) {
        sum += u.costAt(lv) * mult;
      }
    }
    return sum >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : max(1000000.0, sum.roundToDouble());
  }

  double rodOverchargeCost([int? w]) {
    final target = w ?? world;
    final lv = rodOverchargeOf(target);
    final raw = rodFullCost(target) * pow(2.2, lv);
    if (!raw.isFinite || raw >= Upgrade.maxSafeGold) return Upgrade.maxSafeGold;
    return raw.roundToDouble();
  }

  bool buyRodOvercharge() {
    if (currentRodOvercharge >= 10 || !rodAllMaxed()) return false;
    final cost = rodOverchargeCost();
    if (gold < cost) return false;
    gold -= cost;
    rodOvercharge[world] = currentRodOvercharge + 1;
    _changed();
    return true;
  }

  /// Étapes de boss déjà validées en une seule ascension pour chaque palier du Bathyscaphe (0..3).
  final Set<int> bathyBossStepsDone = {};

  (int, int, bool) _abyssBossProgressRaw(int w) {
    final idx = w.clamp(0, 3);
    final classic = [
      for (var m = 0; m < 4; m++)
        ...bossLadderOf(m).where((b) => b.minDepth < abyssDepth).map((b) => b.id),
    ];
    final m1Abyss = bossLadderOf(0).where((b) => b.minDepth >= abyssDepth).map((b) => b.id);
    final m3Abyss = bossLadderOf(2).where((b) => b.minDepth >= abyssDepth).map((b) => b.id);
    final needIds = switch (idx) {
      0 => {...classic},
      1 => {...m1Abyss},
      2 => {...classic, ...m1Abyss},
      _ => {...m3Abyss},
    };
    final needApex = idx >= 2;
    final pool = needApex ? apexBossesBeaten : {...bossesBeaten, ...apexBossesBeaten};
    final done = needIds.where(pool.contains).length;
    return (done, needIds.length, needApex);
  }

  void _checkBathyBossSteps() {
    for (var w = 0; w < 4; w++) {
      if (bathyBossStepsDone.contains(w)) continue;
      final (done, need, _) = _abyssBossProgressRaw(w);
      if (need > 0 && done >= need) {
        bathyBossStepsDone.add(w);
      }
    }
  }

  /// Boss ou défilés requis pour débloquer l'étape [w] (0..5) du Bathyscaphe.
  /// 0..3 : boss en une seule ascension ; 4 : Défilé normal 16/16 dans les 4 mondes ; 5 : Défilé Apex 16/16 dans les 4 mondes.
  /// Renvoie `(faits, requis, apexRequis)`.
  (int, int, bool) abyssBossProgress(int w) {
    final idx = w.clamp(0, bathyscapheMinAsc.length - 1);
    if (idx == 4) {
      if (bathyscapheStage > 4) return (4, 4, false);
      final done = [for (var m = 0; m < 4; m++) if ((gauntletBest[m] ?? 0) >= 16) m].length;
      return (done, 4, false);
    }
    if (idx == 5) {
      if (bathyscapheStage > 5) return (4, 4, true);
      final done = [for (var m = 0; m < 4; m++) if ((gauntletApexBest[m] ?? 0) >= 16) m].length;
      return (done, 4, true);
    }
    final (done, need, needApex) = _abyssBossProgressRaw(idx);
    if (bathyscapheStage > idx || bathyBossStepsDone.contains(idx)) {
      return (need, need, needApex);
    }
    return (done, need, needApex);
  }

  /// Accès 2000–4000 m dans le monde [w] : une fois débloqué via le Bathyscaphe, il reste ouvert après prestige.
  bool abyssUnlockedOf(int w) {
    final idx = w.clamp(0, 3);
    return bathyscapheStage > idx;
  }

  bool get abyssUnlocked => abyssUnlockedOf(world);

  bool canBuyBathyscaphe() {
    if (bathyscapheStage >= bathyscapheMinAsc.length) return false;
    final next = bathyscapheStage;
    if (ascensions < bathyscapheMinAsc[next]) return false;
    final (bDone, bNeed, _) = abyssBossProgress(next);
    if (bDone < bNeed) return false;
    final wallet = switch (next) { 0 => gold0, 1 => gold2, 2 => gold3, _ => gold4 };
    return wallet >= bathyscapheGoldCosts[next] &&
        scales >= bathyscapheScaleCosts[next] &&
        pearls >= bathyscaphePearlCosts[next] &&
        (bathyscapheNacreCosts[next] <= 0 || blackNacre >= bathyscapheNacreCosts[next]);
  }

  bool buyBathyscaphe() {
    if (!canBuyBathyscaphe()) return false;
    final next = bathyscapheStage;
    final cost = bathyscapheGoldCosts[next];
    switch (next) {
      case 0:
        gold0 -= cost;
      case 1:
        gold2 -= cost;
      case 2:
        gold3 -= cost;
      default:
        gold4 -= cost;
    }
    scales -= bathyscapheScaleCosts[next];
    pearls -= bathyscaphePearlCosts[next];
    blackNacre = max(0, blackNacre - bathyscapheNacreCosts[next]);
    bathyscapheStage++;
    _changed();
    return true;
  }

  /// Ajoute de l'or (flottant double jusqu'à 1e300).
  /// Par défaut, incrémente aussi [totalGoldEarned] (tout or confondu).
  void _addGold(num amount, {bool countTotal = true}) {
    if (amount <= 0) return;
    final sum = gold + amount.toDouble();
    gold = sum >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : sum.roundToDouble();
    if (gold > maxGoldHeld) maxGoldHeld = gold;
    if (countTotal) {
      final tot = totalGoldEarned + amount.toDouble();
      totalGoldEarned = tot >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : tot.roundToDouble();
    }
    _syncExchangerRecords();
  }

  static int _safeSum(int a, int b) =>
      a.toDouble() + b.toDouble() >= Upgrade.maxSafeInt ? Upgrade.maxSafeInt : a + b;

  static double _safeGoldSum(double a, num b) {
    final s = a + b.toDouble();
    return !s.isFinite || s >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : s;
  }

  /// Changeur du port : taux dynamique par monde basé sur les records personnels.
  /// Taux(monde) = maxGoldByWorld[monde] / maxScalesHeld.
  final List<double> maxGoldByWorld = List<double>.filled(4, 0);
  int maxScalesHeld = 0;

  /// Le plus d'écailles détenues pendant l'ascension en cours : les prix des paquets et des appâts le suivent,
  /// pour qu'un achat ne les fasse pas baisser.
  int cycleMaxScales = 0;
  int get _priceScales => cycleMaxScales = max(cycleMaxScales, scales);

  /// Or venu du changeur et encore en poche, par monde : il ne compte pas dans le record qui fixe le cours
  /// (sinon, vendre des écailles ferait monter le cours tout seul).
  final List<double> exchangedGold = List<double>.filled(4, 0);
  int maxBlackNacreHeld = 0;
  int maxPearlsHeld = 0;

  /// Le record tel qu'il compte dans les gains, divisé par [part] : voir [nacreRecordFloor].
  int nacreRecord([int part = nacrePart]) =>
      (max(min(maxBlackNacreHeld, nacreRecordFloor), maxBlackNacreHeld ~/ part) * companionNacreMult).round();
  final List<List<double>> exchangerHistory = List.generate(4, (_) => <double>[]);
  static const int _maxHistoryPts = 60;

  void _pushExchangerPoint(int w) {
    if (w < 0 || w >= 4) return;
    final r = exchangerRateOf(w);
    if (r <= 0) return;
    final hist = exchangerHistory[w];
    if (hist.isNotEmpty && (hist.last - r).abs() / max(1.0, hist.last) < 0.0005) return;
    hist.add(r);
    if (hist.length > _maxHistoryPts) {
      hist.removeRange(0, hist.length - _maxHistoryPts);
    }
  }

  void _syncExchangerRecords() {
    cycleMaxScales = max(cycleMaxScales, scales);
    var scalesUp = false;
    if (scales > maxScalesHeld) {
      maxScalesHeld = scales;
      scalesUp = true;
    }
    if (blackNacre > maxBlackNacreHeld) {
      maxBlackNacreHeld = blackNacre;
    }
    if (pearls > maxPearlsHeld) maxPearlsHeld = pearls;
    final w = world.clamp(0, 3);
    if (exchangedGold[w] > gold) exchangedGold[w] = gold;
    final wg = gold - exchangedGold[w];
    var worldUp = false;
    if (wg > maxGoldByWorld[w]) {
      maxGoldByWorld[w] = wg;
      worldUp = true;
    }
    if (scalesUp) {
      for (var i = 0; i < 4; i++) {
        if (maxGoldByWorld[i] > 0) _pushExchangerPoint(i);
      }
    } else if (worldUp) {
      _pushExchangerPoint(w);
    }
  }

  /// Taux de conversion du monde [w] : nombre d'or par écaille.
  double exchangerRateOf(int w) {
    final wi = w.clamp(0, 3);
    final mg = maxGoldByWorld[wi];
    final ms = maxScalesHeld;
    if (mg <= 0) return 0;
    if (ms <= 0) return max(1.0, mg.toDouble());
    return max(1.0, mg / ms);
  }

  double get currentExchangerRate => exchangerRateOf(world);

  /// Anciennes propriétés conservées pour compatibilité de sauvegarde.
  String _exchangerDay = '';
  int exchangerBuys = 0;
  void _syncExchangerDay([DateTime? now]) {
    final k = _dayKey(now ?? DateTime.now());
    if (_exchangerDay != k) {
      _exchangerDay = k;
      exchangerBuys = 0;
    }
  }

  int exchangerCost([DateTime? now]) {
    _syncExchangerDay(now);
    _syncExchangerRecords();
    final base = max(1000, (maxScalesHeld * 0.05).round());
    return min(Upgrade.maxSafeInt, base);
  }

  double get exchangerGoldReward {
    final cost = max(1, exchangerCost());
    final rate = max(1.0, currentExchangerRate);
    final raw = cost * rate;
    if (!raw.isFinite || raw >= Upgrade.maxSafeGold) return Upgrade.maxSafeGold;
    return max(1.0, raw.roundToDouble());
  }

  /// Le changeur rapporte bien plus que le cours brut, pour compenser son ouverture tardive (Romain, 23/12).
  static const double exchangerBonus = 2.5;

  /// Or reçu pour [scalesAmount] écailles, au cours du moment.
  double exchangeGain(int scalesAmount) {
    if (scalesAmount <= 0) return 0;
    final raw = scalesAmount * max(1.0, currentExchangerRate) * exchangerBonus;
    return (!raw.isFinite || raw >= Upgrade.maxSafeGold) ? Upgrade.maxSafeGold : max(1.0, raw.roundToDouble());
  }

  /// Le changeur n'ouvre qu'une fois au maximum toutes les améliorations achetables de la canne du monde en cours
  /// (sinon on surcharge sa canne en début de monde sans avoir pêché, Romain) ; il ferme aussi pendant un défi
  /// d'ascension. Comme pour la Surcharge de canne, le scaphandre des abysses ne compte pas.
  bool get exchangerClosed => oaths.isNotEmpty || !_buyableUpgradesMaxed;

  bool get _buyableUpgradesMaxed {
    final buyable = [
      for (final u in Upgrade.values)
        if (u.maxLevel > 0 && u != Upgrade.scaphandre && upgradeVisible(u) && upgradeOpen(u) && (level >= u.unlockLevel || levelOf(u) > 0)) u,
    ];
    // Au tout début d'un cycle, rien n'est encore achetable : fermé.
    return buyable.isNotEmpty && buyable.every((u) => levelOf(u) >= u.maxLevel);
  }

  bool exchangeScalesForGold(int scalesAmount) {
    if (exchangerClosed || scalesAmount <= 0 || scales < scalesAmount) return false;
    _syncExchangerRecords();
    final gain = exchangeGain(scalesAmount);
    scales -= scalesAmount;
    final w = world.clamp(0, 3);
    exchangedGold[w] = min(Upgrade.maxSafeGold, exchangedGold[w].toDouble() + gain >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : exchangedGold[w] + gain);
    _addGold(gain, countTotal: false);
    exchangerBuys++;
    _changed();
    return true;
  }

  bool buyExchangerGold([DateTime? now]) => exchangeScalesForGold(exchangerCost(now));

  final Map<String, BestiaryEntry> bestiary = {};

  /// Cartes possédées (conservées pour toujours) et nombre de choix de cartes déjà faits.
  final Set<String> cards = {};
  int cardPicksDone = 0;

  /// Niveau des cartes montées par des doublons (absente = niveau 1).
  final Map<String, int> cardLevels = {};
  int cardLevel(String id) => cards.contains(id) ? min(cardLevels[id] ?? 1, cardById(id)?.maxLevel ?? 5) : 0;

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

  /// Tuto du ferrage inversé (mer préhistorique).
  bool invertTutoSeen = false;

  /// Le combat de boss (points faibles) a déjà été expliqué.
  bool bossTutoSeen = false;

  /// Le harpon des boss profonds a déjà été expliqué.
  bool harpoonTutoSeen = false;

  /// Le frein à deux doigts a déjà été expliqué.
  bool brakeTutoSeen = false;

  /// Le requin de 1200 m a déjà avalé l'hameçon : la coque renforcée se montre (cadenassée).
  bool hullHintSeen = false;

  /// Réglage : les tirages de cartes ne s'ouvrent plus seuls, ils attendent sur le bouton carte de l'accueil.
  bool deferCardDraws = false;
  void setDeferCardDraws(bool v) {
    deferCardDraws = v;
    _changed();
  }

  /// L'étoile des variantes nouvelles a déjà été expliquée.
  bool starTutoSeen = false;

  /// Le tutoriel d'esquive des prédateurs (monde 2) a déjà été montré.
  bool predatorTutoSeen = false;

  /// Tutoriels des mécaniques de boss déjà vus (M2, M3, M4 et Abysses).
  final Set<String> bossTutosSeen = {};

  /// Doublons et perles pour passer du niveau N au niveau N+1 (index N-1).
  /// Doublons à dépenser pour monter d'un niveau (règle de Romain). Au niveau 1, la carte elle-même
  /// compte : l'écran montre 1/2 et un seul doublon suffit. Ensuite 0/3, 0/4, 0/5.
  /// Total pour le maximum : 5 exemplaires pour une légendaire, 14 pour une carte à 5 niveaux.
  static const upgradeCopies = [1, 3, 4, 5];

  /// Jauge affichée (possédés, nécessaires) : au niveau 1, la carte elle-même compte.
  (int, int?) copiesShown(String id, {int extra = 0}) {
    final cost = cardUpgradeCost(id);
    final self = cardLevel(id) <= 1 ? 1 : 0;
    return (copiesOf(id) + extra + self, cost == null ? null : cost.$1 + self);
  }

  /// Perles par amélioration (index = niveau actuel - 1). Décision de Romain : commune de 100 à 300,
  /// légendaire (3 niveaux, donc 2 améliorations) de 250 à 800, les autres entre les deux.
  static List<int> pearlCosts(CardRarity r) => switch (r) {
        CardRarity.depart || CardRarity.commune => const [100, 150, 220, 300],
        CardRarity.peuCommune => const [120, 180, 270, 400],
        CardRarity.rare => const [150, 230, 340, 500],
        CardRarity.epique => const [200, 300, 450, 650],
        CardRarity.legendaire || CardRarity.mythique => const [250, 800],
      };

  /// Coût pour monter la carte d'un niveau, ou null si elle est au maximum (ou non possédée).
  (int, int)? cardUpgradeCost(String id) {
    final c = cardById(id);
    final lv = cardLevel(id);
    if (c == null || lv == 0 || lv >= c.maxLevel) return null;
    final p = pearlCosts(c.rarity);
    return (upgradeCopies[lv - 1], p[min(lv - 1, p.length - 1)]);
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

  /// Niveau requis selon le nombre d'ascensions déjà faites :
  /// 25 + somme(10 * n) pour n = 1..asc (ex. 1re : 25, 2e : 35, 3e : 55, 16e : 1225).
  static int ascensionLevelFor(int asc) => ascensionLevelAt(asc);

  /// Niveau requis pour la prochaine ascension : 25 + somme(10 * n) pour n = 1..asc.
  int get currentAscensionLevel => ascensionLevelFor(ascensions);

  /// Étape de Bathyscaphe exigée pour la prochaine ascension : Bathy 1 bloque l'Ascension 16,
  /// Bathy 2 bloque la 21, Bathy 3 la 26, Bathy 4 la 31, Bathy 5 la 36, Bathy 6 la 41.
  int get bathyscapheStageRequired => bathyscapheMinAsc.where((a) => ascensions >= a).length;

  bool get ascensionNeedsBathyscaphe => bathyscapheStage < bathyscapheStageRequired;

  /// Prochain palier qui bloquera, à annoncer sur l'écran d'ascension dès que le Bathyscaphe est au port :
  /// le numéro de l'ascension et le niveau qu'elle demandera. Rien quand on est déjà bloqué.
  (int, int)? get nextBathyscapheGate => ascensions < bathyscapheMinAsc.first - 5 || bathyscapheStage >= bathyscapheMinAsc.length || ascensionNeedsBathyscaphe
      ? null
      : (bathyscapheMinAsc[bathyscapheStage] + 1, bathyscapheStage + 1);

  static const maxAscensions = 50;

  /// Niveau atteint, Bathyscaphe à jour et sous le plafond d'ascensions.
  bool get canAscend => ascensions < maxAscensions && level >= currentAscensionLevel && !ascensionNeedsBathyscaphe;

  /// Perles gagnées en faisant l'ascension maintenant.
  int get pearlsForAscension => (pearlsAt(level) * pearlGainMult).round();

  /// Bonus permanent sur l'or et l'XP : +50 % par ascension, plus 5 % par boss vaincu avant chaque ascension.
  double get ascensionGoldMult => 1 + 0.5 * ascensions + ascensionBossBonus;

  /// Cumul des +5 % gagnés par boss vaincu au moment des ascensions.
  double ascensionBossBonus = 0;

  /// Bonus de boss qui sera réellement ajouté à la prochaine ascension (formule douce).
  double get pendingAscensionBossBonus {
    var b = 0.0;
    for (final id in bossesBeaten) {
      b += trophyBosses.contains(id) ? 0.005 : 0.05;
    }
    return b;
  }

  /// Perles d'une ascension : les mêmes à tous les niveaux. Monter plus haut paie sur la route des récompenses.
  int pearlsAt(int lvl) => lvl < currentAscensionLevel ? 0 : (500 * ascensionScaleMult / 10).round() * 10;

  /// Bonus permanent sur les écailles et les perles : +25 % par ascension.
  double get ascensionScaleMult => 1 + 0.25 * ascensions;

  /// Bilan du dernier cycle avant ascension.
  double lastCycleDepth = 0;
  double lastCycleGold = 0;
  int lastCycleBosses = 0;
  /// Défis qui viennent d'être tenus, avec leur rang avant et après l'ascension (vide : pas de défi).
  List<(Oath, int, int)> lastOathResults = const [];

  /// Or gagné pendant le cycle en cours, et meilleure plongée du cycle dans chaque monde.
  /// Les quêtes et les cadeaux suivent ces montants : ils restent intéressants à tout moment du jeu.
  double cycleGoldEarned = 0;
  final List<double> cycleBestGold = List<double>.filled(4, 0);
  final List<int> cycleBestScales = List<int>.filled(4, 0);

  /// Repart au niveau 1 : on perd l'or, l'XP et la canne ; on garde les cartes, le bestiaire, les monuments et l'aquarium.
  void ascend({Voie? path}) {
    if (!canAscend) return;
    // Les cales pleines ne sont pas perdues : elles comptent dans le cycle qui se termine.
    for (final b in fleet.values) {
      collectBoat(b, save: false);
    }
    lastCycleDepth = cycleBestDepth.values.fold(0.0, max);
    lastCycleGold = _cappedGold(cycleGoldEarned);
    lastCycleBosses = bossesBeaten.length;
    lastAscensionStars = starsIfAscendNow;
    constellationStars = min(maxConstellationStars, constellationStars + lastAscensionStars);
    pearls += pearlsForAscension;
    bestAscensionLevel = max(bestAscensionLevel, level);
    // Option douce : +5 % par nouveau boss (trophée permanent), +0,5 % si déjà vaincu.
    for (final b in bossesBeaten) {
      ascensionBossBonus += trophyBosses.add(b) ? 0.05 : 0.005;
    }
    // Défis tenus jusqu'au bout : le niveau atteint donne son rang à chacun.
    lastOathResults = [for (final o in oaths) (o, oathRankOf(o), max(oathRankOf(o), Oath.rankAt(level)))];
    if (oaths.isNotEmpty) oathBestLevel = max(oathBestLevel, level);
    for (final (o, _, after) in lastOathResults) {
      oathRanks[o] = after;
    }
    if (oaths.isNotEmpty) oathCycles++;
    if (oaths.length == Oath.values.length) allOathsLevel = max(allOathsLevel, level);
    oaths = nextOaths;
    nextOaths = {};
    voie = path;
    nextVoie = null;
    ascensions++;
    final leftover = max(0, pendingCardPicks);
    xp = 0;
    gold0 = 0;
    gold2 = 0;
    gold3 = 0;
    gold4 = 0;
    gold5 = 0;
    upgrades.clear();
    upgrades2.clear();
    upgrades3.clear();
    upgrades4.clear();
    upgrades5.clear();
    for (var i = 0; i < 4; i++) {
      rodOvercharge[i] = 0;
    }
    startDepth = 0;
    cycleBestDepth.clear();
    _oldCycleReach.clear();
    cycleGoldEarned = 0;
    cycleBestGold.fillRange(0, 4, 0);
    cycleBestScales.fillRange(0, 4, 0);
    coop.bestXp.fillRange(0, 4, 0);
    exchangedGold.fillRange(0, 4, 0);
    // Mémoriser les étapes boss du Bathyscaphe et de l'Apex réussies dans cette ascension.
    _checkBathyBossSteps();
    _checkApexBossUnlocks();
    apexWorlds.clear();
    apexBossesBeaten.clear();
    // On réinitialise les appâts actifs à l'ascension.
    bait = null;
    bait2 = null;
    baitDives = 0;
    bait2Dives = 0;
    // On repart dans la mer : les mondes ouverts le restent.
    world = 0;
    // Les boss reviennent à chaque ascension.
    bossesBeaten.clear();
    // Les bateaux et leurs améliorations restent (Romain : sinon les perles partent dans le vide),
    // mais on vide leurs cales non récoltées sans créditer l'or ni l'XP au nouveau cycle.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final b in fleet.values) {
      if (b.excursion == null) b.since = nowMs;
    }
    town.ascend();
    _leviathanDay = '';
    cardPicksDone = 0;
    bonusCardPicks = leftover;
    if (unlocked(Feature.cartes) && canDrawMoreCards) bonusCardPicks++;
    ascensionPickPending = true;
    // +2 emplacements de cartes : on les remplit tout de suite. Sauf « Main légère », qui n'en laisse que dix.
    oaths.contains(Oath.mainLegere) ? _startLightHand() : _endLightHand();
    _autoEquip();
    // Le prix des paquets repart des écailles qu'on emporte.
    cycleMaxScales = 0;
    _changed();
  }

  // --- Voie du cycle ---

  /// La voie suivie pendant ce cycle (null : pas encore choisie). Elle se choisit juste après l'ascension ;
  /// [nextVoie] est celle qu'une ancienne version laissait cocher à l'avance.
  Voie? voie, nextVoie;

  /// Un cycle commencé sans voie peut encore en prendre une, une seule fois.
  void chooseVoie(Voie v) {
    if (voie != null || ascensions < 1) return;
    voie = v;
    if (startDepthForbidden) startDepth = 0;
    _changed();
  }

  // --- Défilé des boss ---

  /// Plus long défilé réussi dans chaque monde (historique, pour les skins et perles de record).
  final Map<int, int> gauntletBest = {};
  int get gauntletScore => gauntletBest.values.fold(0, (a, b) => a + b);

  /// Plus long défilé Apex réussi dans chaque monde.
  final Map<int, int> gauntletApexBest = {};
  int get gauntletApexScore => gauntletApexBest.values.fold(0, (a, b) => a + b);

  /// Plus long défilé réussi depuis la remise à zéro du classement (sans bonus entre les boss).
  final Map<int, int> gauntletBoardBest = {};
  int get gauntletBoardScore => gauntletBoardBest.values.fold(0, (a, b) => a + b);

  /// Les boss du défilé : ceux déjà rencontrés dans ce monde, dans l'ordre.
  List<Species> gauntletLadder(int w) => [for (final b in bossLadderOf(w)) if (bossStars.containsKey(b.id)) b];

  /// Ce que paie un boss battu au défilé, à chaque défilé. En Apex : gains doublés + nacre noire (voir [gauntletApexNacre]).
  Map<String, num> gauntletReward(int w, Species boss, {required bool record, bool apex = false}) {
    final rank = max(0, bossLadderOf(w).indexWhere((b) => b.id == boss.id));
    final share = gauntletShare(rank) * (apex ? 2.0 : 1.0);
    final i = w.clamp(0, 3);
    final nacre = apex
        ? (gauntletApexNacre(rank, bathyscapheStage) * companionNacreMult).round() * (record ? 2 : 1)
        : max(1, nacreRecord() ~/ gauntletRecordNacrePart);
    return {
      'coin': _scaledGold((150 * share * (1 + level * 0.5)).roundToDouble(), cycleBestGold[i], share),
      'scale': _scaled((100 * share * ascensionScaleMult).round(), cycleBestScales[i], share),
      'pearl': roadPearls((gauntletRankPearls(rank) + (record ? gauntletRecordPearls : 0)) * (apex ? 2 : 1)),
      if ((record || apex) && maxBlackNacreHeld > 0) 'black_nacre': nacre,
    };
  }

  /// Paie le boss numéro [wins] d'un défilé (noté tout de suite) et renvoie ses gains. L'or va dans la bourse du monde [w].
  Map<String, num> recordGauntlet(int w, int wins, Species boss, {bool apex = false}) {
    final bestMap = apex ? gauntletApexBest : gauntletBest;
    final record = wins > (bestMap[w] ?? 0);
    final gains = gauntletReward(w, boss, record: record, apex: apex);
    if (record) bestMap[w] = wins;
    if (!apex && wins > (gauntletBoardBest[w] ?? 0)) gauntletBoardBest[w] = wins;
    // Compte pour la maîtrise des boss (Romain, 29/12).
    bestiary.putIfAbsent(boss.id, BestiaryEntry.new).count++;
    final here = world;
    world = w;
    _addGold(gains['coin'] ?? 0);
    // Le changeur suit l'or de ce monde.
    _syncExchangerRecords();
    world = here;
    scales = _safeSum(scales, (gains['scale'] ?? 0).toInt());
    pearls = _safeSum(pearls, (gains['pearl'] ?? 0).toInt());
    blackNacre = _safeSum(blackNacre, (gains['black_nacre'] ?? 0).toInt());
    _changed();
    return gains;
  }

  /// Trois cartes possédées qui peuvent encore monter : l'une sera améliorée gratuitement.
  List<CardDef> ascensionChoices(Random rng) {
    final list = cards.map(cardById).whereType<CardDef>().where((c) => cardLevel(c.id) < c.maxLevel).toList()..shuffle(rng);
    return list.take(3).toList();
  }

  /// Reste-t-il une carte à monter d'un niveau ?
  bool get hasCardToBoost => cards.map(cardById).whereType<CardDef>().any((c) => cardLevel(c.id) < c.maxLevel);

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

  /// Deuxième pouvoir (carte « Deux mains »).
  String? equippedPower2;

  void equipPower(String? id) {
    equippedPower = id;
    if (equippedPower2 == id) equippedPower2 = null;
    _changed();
  }

  void equipPower2(String? id) {
    equippedPower2 = id == equippedPower ? null : id;
    _changed();
  }

  /// Pouvoirs emportés en plongée, avec leur niveau.
  List<(String, int)> get divePowers => [
        if (equippedPower != null && cards.contains(equippedPower)) (equippedPower!, cardLevel(equippedPower!)),
        if (stats.cards.twoPowers && equippedPower2 != null && cards.contains(equippedPower2) && equippedPower2 != equippedPower)
          (equippedPower2!, cardLevel(equippedPower2!)),
      ];

  /// Le défi qui coupe les pouvoirs en ce moment, ou null. Ils restent équipés : ils reviennent dès qu'il s'arrête.
  String? get powersBlockedBy => activeCurses.contains(Curse.sansFilet)
      ? Curse.sansFilet.label
      : oaths.contains(Oath.mainsNues)
          ? Oath.mainsNues.label
          : null;

  /// Caractéristiques recalculées à neuf : l'appelant peut modifier leurs effets sans toucher au reste du jeu.
  DiveStats freshStats() {
    _cachedStats = null;
    final s = stats;
    _cachedStats = null;
    return s;
  }

  DiveStats? _cachedStats;
  DiveStats get stats => _cachedStats ??= (() {
        final base = DiveStats.fromLevels(
            canne, activeCards, cardLevels, crewOnBoard, {for (final u in BoatUpgrade.values) u: fleetLevel(u)}, world);
        final oc = currentRodOvercharge;
        final ocMult = 1 + 0.03 * oc;
        return base.copyWith(
          diveTime: base.diveTime * ocMult,
          descentSpeed: min(DiveStats.maxDescentSpeed + base.leadOvercharge * 0.4, base.descentSpeed * ocMult),
          sellMultiplier: base.sellMultiplier * ocMult,
          pressureResist: min(0.75, base.pressureResist + 0.02 * activeLevel(Mascot.phoque)),
          abyssOpen: abyssUnlocked,
          startDepth: startDepth,
          curses: activeCurses.map((c) => c.name).toSet(),
          apexMode: apexMode,
          apexBossesBeaten: apexBossesBeaten,
          mascot: activeMascot?.name,
          mascotLevel: activeMascot != null ? mascotLevel(activeMascot!) : 0,
        );
      })();

  // --- Emplacements de cartes ---

  /// Cartes qui prennent un emplacement : gameplay et bonus (les pouvoirs, marins et méta restent à part).
  static bool usesSlot(CardDef c) => c.family == CardFamily.gameplay || c.family == CardFamily.bonus;

  /// Cartes équipées dans les emplacements (null : ancienne sauvegarde, tout est rempli au chargement).
  final Set<String> equippedCards = {};

  /// Début du défi « Main légère » : on retient les cartes portées, puis on n'en garde que dix.
  void _startLightHand() {
    if (_equippedKept.isEmpty) _equippedKept.addAll(equippedCards);
    _trimSlots();
  }

  /// Fin du défi : exactement les cartes d'avant. Faux si elles n'avaient pas été retenues.
  bool _endLightHand() {
    if (_equippedKept.isEmpty) return false;
    equippedCards
      ..clear()
      ..addAll(_equippedKept.where(cards.contains));
    _equippedKept.clear();
    return true;
  }

  /// Plafond de deck (30 cartes équipées au plus, choix de Romain).
  static const int maxDeckCards = 30;
  int get maxCardSlots => maxDeckCards;

  /// Trois decks sauvegardables pour basculer vite (Or/Nacre, Boss/Profondeur, Variantes…).
  final List<Set<String>> savedDecks = [{}, {}, {}];
  final List<String> deckNames = ['', '', ''];
  int activeDeck = 0;

  String deckLabel(int index) {
    final i = index.clamp(0, 2);
    final custom = deckNames[i].trim();
    return custom.isNotEmpty ? custom : tr('Deck ${i + 1}', 'Deck ${i + 1}');
  }

  void renameDeck(int index, String name) {
    final i = index.clamp(0, 2);
    final trimmed = name.trim();
    deckNames[i] = trimmed.length > 16 ? trimmed.substring(0, 16) : trimmed;
    _changed();
  }

  void switchDeck(int index) {
    final i = index.clamp(0, 2);
    if (i == activeDeck) return;
    savedDecks[activeDeck]
      ..clear()
      ..addAll(equippedCards);
    activeDeck = i;
    equippedCards
      ..clear()
      ..addAll(savedDecks[i].where(cards.contains));
    _trimSlots();
    _changed();
  }

  /// 10 emplacements, +2 par ascension (+1 avec la Statue du Kraken, +1 toutes les 3 ★), jusqu'à [maxCardSlots] (30).
  int get cardSlots {
    final k = monumentLevel(Monument.statueKraken);
    final krakenBonus = k <= 0 ? 0 : 1 + (k - 1) ~/ 3;
    final slots = min(10 + 2 * ascensions + krakenBonus + constellationBonuses.cardSlots, maxCardSlots);
    return oaths.contains(Oath.mainLegere) ? min(Oath.lightHandSlots, slots) : slots;
  }

  /// Les cartes portées quand le défi « Main légère » a commencé : elles reviennent quand il s'arrête.
  final Set<String> _equippedKept = {};

  /// Limite le deck actif à [cardSlots] (30 max, ou Main légère) en gardant les cartes les plus rares.
  void _trimSlots() {
    if (usedSlots <= cardSlots) return;
    final worn = equippedCards.where(cards.contains).map(cardById).whereType<CardDef>().where(usesSlot).toList()..sort(_bestFirst);
    equippedCards.removeAll([for (final c in worn.skip(cardSlots)) c.id]);
    savedDecks[activeDeck]
      ..clear()
      ..addAll(equippedCards);
  }
  int get usedSlots => equippedCards.where((id) {
        final c = cardById(id);
        return cards.contains(id) && c != null && usesSlot(c);
      }).length;

  /// Les cartes qui agissent vraiment : celles équipées, plus toutes celles qui ne prennent pas d'emplacement
  /// (sauf celles que le joueur a désactivées).
  Set<String> get activeCards {
    return {
      for (final id in cards)
        if (cardById(id) case final c? when (!usesSlot(c) || equippedCards.contains(id)) && !disabledCards.contains(id)) id,
    };
  }

  /// Cartes sans emplacement que le joueur peut couper (Main dorée : pour retrouver les communes).
  static const switchableCards = {'main_doree'};
  static bool canSwitchOff(CardDef c) => switchableCards.contains(c.id);
  final Set<String> disabledCards = {};
  void toggleCardOff(String id) {
    if (!disabledCards.remove(id)) disabledCards.add(id);
    _changed();
  }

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

  /// Bouton « Remplir » de l'écran des cartes : les cartes portées sont remplacées par les meilleures pour [goal]
  /// (sans but : les plus rares), puis les places restantes par les plus rares des autres.
  void fillSlots([CardGoal? goal]) {
    equippedCards.removeWhere((id) {
      final c = cardById(id);
      return c != null && usesSlot(c);
    });
    // Une carte d'un autre monde n'aide pas ici : elle passe après les autres.
    bool fits(CardDef c) => goal != null && goal.cards.contains(c.id) && (c.world == null || c.world == world);
    bool idle(CardDef c) => c.world != null && c.world != world;
    final list = cards.map(cardById).whereType<CardDef>().where(usesSlot).toList()
      ..sort((a, b) {
        if (fits(a) != fits(b)) return fits(a) ? -1 : 1;
        if (idle(a) != idle(b)) return idle(a) ? 1 : -1;
        return _bestFirst(a, b);
      });
    for (final c in list) {
      if (usedSlots >= cardSlots) break;
      equippedCards.add(c.id);
    }
    _changed();
  }

  /// Rareté, puis niveau.
  int _bestFirst(CardDef a, CardDef b) => a.rarity != b.rarity ? b.rarity.index - a.rarity.index : cardLevel(b.id) - cardLevel(a.id);

  /// Remplit les emplacements libres avec les meilleures cartes (rareté puis niveau).
  void _autoEquip() {
    final free = cards.map(cardById).whereType<CardDef>().where((c) => usesSlot(c) && !equippedCards.contains(c.id)).toList()..sort(_bestFirst);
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
      Upgrade.values.where((u) => upgradeVisible(u) && upgradeOpen(u) && level >= u.unlockLevel && !seenUpgrades.contains(u.name)).toList();

  /// La coque renforcée n'apparaît qu'après la première ascension ; le scaphandre seulement si les Abysses du monde sont ouverts.
  bool upgradeVisible(Upgrade u) =>
      u.worlds.contains(world) &&
      (u != Upgrade.coque || ascensions > 0 || hullHintSeen) &&
      (u != Upgrade.scaphandre || abyssUnlocked);

  /// Achetable un jour : la coque demande en plus une ascension.
  bool upgradeOpen(Upgrade u) => u != Upgrade.coque || ascensions > 0;

  void markUpgradesSeen() {
    final added = newUpgrades.map((u) => u.name).toList();
    if (added.isEmpty) return;
    seenUpgrades.addAll(added);
    _changed();
  }

  /// Le poisson du jour ne compte qu'une fois présenté au joueur.
  /// Vrai la première fois seulement pour [key] : ce que le capitaine a déjà expliqué.
  bool firstDepthHelp(String key) {
    if (!seenFeatures.add(key)) return false;
    _changed();
    return true;
  }

  bool get dailyActive => false;

  /// Le prologue ne se montre qu'à une partie qui n'a encore rien fait.
  bool get needsPrologue => dives == 0 && xp == 0 && ascensions == 0 && bestiary.isEmpty && !seenFeatures.contains('prologue');
  void markPrologue() {
    if (seenFeatures.add('prologue')) _changed();
  }

  // --- Bestiaire : récompenses de découverte ---

  static int discoveryReward(Species s) => 20 + s.value * 5;

  /// Découvrir une espèce paie au moins un quart de la meilleure plongée du cycle, et un peu du record d'écailles.
  static const discoveryGoldShare = 0.25, discoveryScaleShare = 0.002, zoneScaleShare = 0.02;
  static const discoveryScaleMin = 25;

  /// Or et écailles d'une découverte.
  (double, int) _discovery(Species s) {
    final k = stats.cards.discoveryMult;
    return (
      _cappedGold(max(discoveryReward(s).toDouble(), _bestGold * discoveryGoldShare) * k),
      _capped(max(discoveryScaleMin.toDouble(), max(maxScalesHeld, scales) * discoveryScaleShare) * k),
    );
  }

  /// Score du classement « Espèces et variantes ».
  int get speciesAndVariants => bestiary.length + bestiary.values.fold<int>(0, (a, e) => a + e.variants.length);

  int get unclaimedSpecies => bestiary.values.where((e) => !e.claimed).length;

  /// Ramasse la récompense d'une nouvelle espèce (or et écailles). Renvoie l'or gagné (0 si déjà ramassée).
  double claimSpecies(String id) {
    final e = bestiary[id];
    if (e == null || e.claimed) return 0;
    final (gold, shells) = _discovery(speciesById(id));
    e.claimed = true;
    _addGold(gold);
    scales = _safeSum(scales, shells);
    _changed();
    return gold;
  }

  /// Découvre d'un coup toutes les nouvelles espèces. Renvoie l'or gagné.
  double claimAllSpecies() {
    // Tout est compté sur les records d'avant : ramasser d'un coup ne fait pas grimper la mise.
    var gold = 0.0;
    var shells = 0;
    for (final e in bestiary.entries) {
      if (e.value.claimed) continue;
      final (g, s) = _discovery(speciesById(e.key));
      e.value.claimed = true;
      gold = _safeGoldSum(gold, g);
      shells = _safeSum(shells, s);
    }
    _addGold(gold);
    scales = _safeSum(scales, shells);
    _changed();
    return gold;
  }

  /// Cadeau envoyé par le développeur : de quoi dépenser, qui ne compte pas dans l'or gagné ni les classements.
  void receiveGift({num gold = 0, int scales = 0, int pearls = 0, int nacre = 0}) {
    _addGold(gold, countTotal: false);
    this.scales += scales;
    this.pearls += pearls;
    blackNacre += nacre;
    _changed();
  }

  /// Perles trouvées dans les poissons (carte Perlier).
  void addPearls(int n) {
    if (n <= 0) return;
    pearls += _boostPearls(n);
    _changed();
  }

  bool unlocked(Feature f) => level >= f.level || (ascensions > 0 && f != Feature.ascension);

  /// Débloqué mais pas encore présenté : on le met en valeur.
  bool isNew(Feature f) => unlocked(f) && !seenFeatures.contains(f.name);

  void markSeen(Feature f) {
    if (seenFeatures.add(f.name)) _changed();
  }

  /// Pastille du bouton Ascension : elle est devenue possible et l'écran n'a pas encore été ouvert.
  /// La marque porte le numéro du cycle : la pastille revient une fois au suivant.
  bool get ascensionDot => canAscend && !seenFeatures.contains('ascension:$ascensions');

  void markAscensionSeen() {
    if (canAscend && seenFeatures.add('ascension:$ascensions')) _changed();
  }

  /// Éléments débloqués entre deux niveaux (pour les annoncer après un gain de niveau).
  static List<Feature> unlockedBetween(int before, int after) =>
      Feature.values.where((f) => f.level > before && f.level <= after).toList();

  // --- Cartes ---

  /// Choix de cartes gagnés (paliers de niveau atteints) et pas encore faits.
  int get pendingCardPicks => cardMilestones.where((m) => level >= m).length + bonusCardPicks - cardPicksDone;

  /// Le tout premier choix propose les 3 cartes de départ.
  bool get nextPickIsStarter => cardPicksDone == 0 && ascensions == 0;

  // --- Route des récompenses ---

  /// Plus haut niveau jamais atteint : la route ne redescend pas avec une ascension.
  int get bestLevelEver => max(level, bestAscensionLevel);

  /// Récompenses déjà prises : niveau × 2 pour ce qui se ramasse, niveau × 2 + 1 pour ce qui s'ouvre.
  final Set<int> roadClaimed = {};

  static bool _hasPart(int lvl, bool opens) => roadRewardsAt(lvl).any((r) => r.gift.opens == opens);
  bool roadTaken(int lvl, {required bool opens}) => !_hasPart(lvl, opens) || roadClaimed.contains(lvl * 2 + (opens ? 1 : 0));
  bool roadReady(int lvl, {required bool opens}) => lvl <= bestLevelEver && !roadTaken(lvl, opens: opens);

  /// Tirage d'un palier de niveau : il revient à chaque ascension.
  bool milestoneDone(int lvl) => cardMilestones.indexOf(lvl) < cardPicksDone;

  /// Niveaux où quelque chose attend, du plus bas au plus haut.
  List<int> roadWaiting({required bool opens}) =>
      [for (var l = 1; l <= bestLevelEver; l++) if (roadReady(l, opens: opens)) l];
  bool get roadHasReward => roadWaiting(opens: false).isNotEmpty || roadWaiting(opens: true).isNotEmpty;

  /// Or, écailles et perles suivent la meilleure plongée du cycle : une récompense gardée pour plus tard ne perd rien.
  double roadGold(double dives) => _scaledGold((150 * dives * (1 + level * 0.5)).roundToDouble(), _bestGold, dives);
  int roadScales(double dives) => _scaled((100 * dives * ascensionScaleMult).round(), _bestScales, dives);
  int roadPearls(double n) => (n * ascensionScaleMult * pearlGainMult).round();

  /// Appât offert par la route.
  static const roadBait = Bait.shiny;

  /// Gains d'une récompense, tels qu'ils seraient donnés maintenant.
  Map<String, num> roadGains(RoadReward r) => switch (r.gift) {
        RoadGift.gold => {'coin': roadGold(r.amount)},
        RoadGift.scales => {'scale': roadScales(r.amount)},
        RoadGift.pearls => {'pearl': roadPearls(r.amount)},
        RoadGift.nacre => {'black_nacre': max(r.nacre, (nacreRecord() * r.amount).round())},
        // La première barque est offerte. Déjà achetée : son équivalent en or.
        RoadGift.boat => fleet.containsKey(BoatType.barque) ? {'coin': max(BoatType.barque.price.toDouble(), roadGold(2))} : const {},
        // Un autre appât est en place : son prix en écailles.
        RoadGift.bait => bait != null && bait != roadBait ? {'scale': (roadBait.price * r.amount).round()} : const {},
        RoadGift.chest => {
            'coin': roadGold(r.amount),
            if (r.scales > 0) 'scale': roadScales(r.scales),
            if (r.pearls > 0) 'pearl': roadPearls(r.pearls.toDouble()),
            if (r.nacre > 0) 'black_nacre': max(r.nacre, nacreRecord() ~/ 10),
          },
        RoadGift.duplicate => doublonTargets.isEmpty ? {'pearl': roadPearls(75)} : const {},
        RoadGift.draw || RoadGift.sailor => canDrawMoreCards ? const {} : {'pearl': roadPearls(75)},
      };

  /// Prend les récompenses d'un niveau. [opens] : celles qui s'ouvrent (tirages, coffres, choix).
  /// Un tirage gagné passe devant ceux qui attendent : l'écran l'ouvre tout de suite.
  Map<String, num> claimRoad(int lvl, {required bool opens}) {
    final gains = <String, num>{};
    if (!roadReady(lvl, opens: opens)) return gains;
    for (final r in roadRewardsAt(lvl).where((r) => r.gift.opens == opens)) {
      final g = roadGains(r);
      switch (r.gift) {
        case RoadGift.boat when g.isEmpty:
          fleet[BoatType.barque] = Boat(BoatType.barque, boatZones(BoatType.barque).last, DateTime.now().millisecondsSinceEpoch);
        case RoadGift.bait when g.isEmpty:
          bait = roadBait;
          baitDives += r.amount.round();
        case RoadGift.draw || RoadGift.chest when canDrawMoreCards:
          _drawFirst(r.min.index);
        case RoadGift.sailor when canDrawMoreCards:
          _drawFirst(-1);
        default:
          break;
      }
      g.forEach((k, v) => gains[k] = k == 'coin' ? _cappedGold((gains[k] ?? 0).toDouble() + v.toDouble()) : _capped((gains[k] ?? 0).toDouble() + v.toDouble()));
    }
    roadClaimed.add(lvl * 2 + (opens ? 1 : 0));
    _gain(gains);
    return gains;
  }

  /// Toute la route d'un coup. Les cartes gagnées sont mises de côté.
  ({Map<String, num> gains, int cards, int duplicates, bool boat, int bait}) claimWholeRoad() {
    final gains = <String, num>{};
    final picks = max(0, pendingCardPicks), baits = baitDives;
    final hadBoat = fleet.containsKey(BoatType.barque);
    var duplicates = 0;
    for (final opens in [false, true]) {
      for (final l in roadWaiting(opens: opens)) {
        if (opens && doublonTargets.isNotEmpty && roadRewardsAt(l).any((r) => r.gift == RoadGift.duplicate)) duplicates++;
        claimRoad(l, opens: opens).forEach((k, v) => gains[k] = k == 'coin' ? _cappedGold((gains[k] ?? 0).toDouble() + v.toDouble()) : _capped((gains[k] ?? 0).toDouble() + v.toDouble()));
      }
    }
    final won = max(0, pendingCardPicks) - picks;
    cardsAside += won;
    dupesAside += duplicates;
    _changed();
    return (gains: gains, cards: won, duplicates: duplicates, boat: !hadBoat && fleet.containsKey(BoatType.barque), bait: baitDives - baits);
  }

  void _gain(Map<String, num> gains) {
    _addGold(gains['coin'] ?? 0);
    scales += (gains['scale'] ?? 0).toInt();
    pearls += (gains['pearl'] ?? 0).toInt();
    blackNacre += (gains['black_nacre'] ?? 0).toInt();
    _changed();
  }

  /// Un tirage offert, ouvert avant ceux qui attendent déjà.
  void _drawFirst(int min) {
    bonusCardPicks++;
    packMins.insert(0, min);
  }

  /// Une carte offerte (coop) : elle prend un emplacement libre s'il y en a un.
  bool _grantCard(String id) {
    final c = cardById(id);
    if (c == null || !cards.add(id)) return false;
    if (usesSlot(c) && usedSlots < cardSlots) equippedCards.add(id);
    return true;
  }

  /// Un exemplaire de plus d'une carte possédée (doublon au choix de la route).
  void giveDuplicate(String id) {
    if (!cards.contains(id) || cardFull(id)) return;
    cardCopies[id] = copiesOf(id) + 1;
    _changed();
  }

  /// Prochain palier qui donnera une carte, ou null s'il n'y en a plus.
  int? get nextCardLevel {
    for (final m in cardMilestones) {
      if (m > level) return m;
    }
    return null;
  }

  /// Les mondes où chercher une carte : celui où l'on pêche, puis les autres mondes ouverts s'il n'a plus rien à donner.
  Iterable<int> get _cardWorlds sync* {
    yield world;
    for (var w = 0; w < playableWorlds; w++) {
      if (w != world && (w == 0 || worldUnlocked(w))) yield w;
    }
  }

  List<CardDef> drawCardChoice(Random rng) {
    if (nextPickIsStarter) return allCards.where((c) => c.starter).toList();
    final fx = stats.cards;
    final first = packMins.isEmpty ? 0 : packMins.first;
    // -1 : paquet de marins (que des marins).
    final onlySailors = first == -1 && sailorsUnlocked;
    final atLeast = first <= 0 ? null : CardRarity.values[first];
    final choiceCount = 3 + fx.extraChoices + constellationBonuses.extraChoices;
    final full = fullCards;
    List<CardDef> tryPass({required bool noCommons, required bool noUncommons, required bool allowFallback}) {
      for (final w in _cardWorlds) {
        var list = drawCards(rng, cards, choiceCount,
            noCommons: noCommons,
            noUncommons: noUncommons,
            allowFallback: allowFallback,
            rareBoost: fx.rareBoost,
            levels: cardLevels,
            atLeast: onlySailors ? CardRarity.rare : atLeast,
            sailors: sailorsUnlocked,
            onlySailors: onlySailors,
            world: w,
            ascensions: ascensions,
            full: full);
        // Plus aucun marin à gagner : les autres cartes, en respectant aussi Main dorée.
        if (list.isEmpty && onlySailors) {
          list = drawCards(rng, cards, choiceCount,
              noCommons: noCommons,
              noUncommons: noUncommons,
              allowFallback: allowFallback,
              rareBoost: fx.rareBoost,
              levels: cardLevels,
              sailors: sailorsUnlocked,
              world: w,
              ascensions: ascensions,
              full: full);
        }
        if (list.isNotEmpty) return list;
      }
      return const [];
    }

    // Tant qu'il reste une carte respectant Main dorée dans un monde ouvert, on la prend en priorité.
    if (fx.noUncommons) {
      final list = tryPass(noCommons: true, noUncommons: true, allowFallback: false);
      if (list.isNotEmpty) return list;
    }
    if (fx.noCommons) {
      final list = tryPass(noCommons: true, noUncommons: false, allowFallback: false);
      if (list.isNotEmpty) return list;
    }
    return tryPass(noCommons: fx.noCommons, noUncommons: fx.noUncommons, allowFallback: true);
  }

  /// Tirages et doublons au choix qui attendent.
  int get waitingCards => max(0, pendingCardPicks) + dupesAside;

  /// « Tout ouvrir aléatoirement » : chaque tirage en attente prend au hasard une des cartes qu'il aurait proposées
  /// puis les doublons au choix.
  /// Quand tout est gagné, les tirages restants sont vidés, avec la même compensation qu'un par un.
  ({Map<String, int> got, Set<String> fresh, int scales, int pearls, int forgeShards, int forgeTokens}) openAllCards(Random rng) {
    final got = <String, int>{};
    final owned = {...cards};
    final scalesBefore = scales, pearlsBefore = pearls;
    final shardsBefore = forgeShards, tokensBefore = forgeTokens;
    void add(String id) => got[id] = (got[id] ?? 0) + 1;
    _batching = true;
    while (pendingCardPicks > 0) {
      final choices = drawCardChoice(rng);
      final card = choices.isEmpty ? null : choices[rng.nextInt(choices.length)];
      pickCard(card, rng);
      if (card != null) {
        add(card.id);
        if (lastPickBonusCopy) add(card.id);
      }
    }
    while (dupesAside > 0) {
      final targets = doublonTargets;
      final id = targets.isEmpty ? null : targets[rng.nextInt(targets.length)].id;
      takeAsideDuplicate(id);
      if (id != null) add(id);
    }
    _batching = false;
    _changed();
    final tokensGain = forgeTokens - tokensBefore;
    final shardsGain = tokensGain * 10 + (forgeShards - shardsBefore);
    return (
      got: got,
      fresh: got.keys.toSet().difference(owned),
      scales: scales - scalesBefore,
      pearls: pearls - pearlsBefore,
      forgeShards: shardsGain,
      forgeTokens: tokensGain,
    );
  }

  /// Carte « Doublon » : parfois un doublon en plus de la carte choisie.
  bool _bonusCopy(CardDef card, Random rng) {
    final chance = stats.cards.doublonChance;
    if (chance <= 0 || rng.nextDouble() >= chance || cardFull(card.id)) return false;
    cardCopies[card.id] = copiesOf(card.id) + 1;
    return true;
  }

  /// Dernier tirage : un doublon en plus a été donné (pour l'afficher).
  bool lastPickBonusCopy = false;

  void pickCard(CardDef? card, [Random? rng]) {
    final wasStarter = nextPickIsStarter;
    lastPickBonusCopy = false;
    if (card != null) {
      if (!cards.add(card.id)) {
        // Doublon : il est mis de côté pour améliorer la carte (avec des perles).
        // Une carte sans niveaux, au maximum ou avec déjà assez de doublons se change en écailles.
        if (!cardFull(card.id)) {
          cardCopies[card.id] = copiesOf(card.id) + 1;
        } else {
          scales += 20;
        }
      }
      lastPickBonusCopy = _bonusCopy(card, rng ?? Random());
      // Premier pouvoir trouvé : il est équipé tout de suite (le 2e aussi avec « Deux mains »).
      if (card.isPower && equippedPower == null) {
        equippedPower = card.id;
      } else if (card.isPower && equippedPower2 == null && equippedPower != card.id && stats.cards.twoPowers) {
        equippedPower2 = card.id;
      }
      // Une nouvelle carte prend un emplacement libre s'il y en a un.
      if (usesSlot(card) && usedSlots < cardSlots) equippedCards.add(card.id);
    } else {
      scales += 50; // Plus aucune carte à gagner.
      if (forgeUnlocked) {
        forgeShards++;
        if (forgeShards >= 10) {
          forgeShards -= 10;
          forgeTokens++;
        }
      }
    }
    cardPicksDone++;
    cardsAside = max(0, min(cardsAside, pendingCardPicks));
    if (!wasStarter && packMins.isNotEmpty) packMins.removeAt(0);
    // Une légendaire (ou mieux) remet le compteur de pity à zéro.
    if (card != null && card.rarity.index >= CardRarity.legendaire.index) packPity = 0;
    _changed();
  }

  // --- Poisson du jour ---

  /// Une espèce tirée chaque jour (la même toute la journée), hors légendaires.
  static Species dailySpecies(DateTime now) {
    final pool = allSpecies.where((s) => s.rarity != Rarity.legendaire && !s.boss && s.world == 0).toList();
    final seed = now.year * 10000 + now.month * 100 + now.day;
    return pool[Random(seed).nextInt(pool.length)];
  }

  int levelOf(Upgrade u) => canne[u] ?? 0;

  // --- Niveaux ---

  static int xpForLevel(int level) => (12 * pow(level, 1.45)).round();

  // Dernier niveau calculé, et l'XP totale qu'il a fallu pour l'atteindre. Le niveau est lu des centaines de fois
  // par écran : le recompter depuis 1 à chaque lecture bloquait le navigateur plusieurs secondes à haut niveau.
  int _level = 1, _levelStart = 0;

  int get level {
    if (xp < _levelStart) {
      _level = 1;
      _levelStart = 0;
    }
    for (var need = xpForLevel(_level); xp - _levelStart >= need; need = xpForLevel(_level)) {
      _levelStart += need;
      _level++;
    }
    return _level;
  }

  /// XP déjà gagnée dans le niveau en cours, et XP nécessaire pour le finir.
  (int, int) get levelProgress {
    final lvl = level;
    return (xp - _levelStart, xpForLevel(lvl));
  }

  // --- Actions ---

  bool canBuy(Upgrade u) =>
      upgradeVisible(u) &&
      upgradeOpen(u) &&
      (level >= u.unlockLevel || levelOf(u) > 0) &&
      (levelOf(u) < u.maxLevel || u.canOvercharge) &&
      gold >= upgradeCost(u);

  void buy(Upgrade u) {
    if (!canBuy(u)) return;
    gold -= upgradeCost(u);
    canne[u] = levelOf(u) + 1;
    _changed();
  }

  /// Achète toutes les améliorations abordables de la canne du monde en cours (jusqu'à leur niveau max, par prix croissant).
  int buyAllUpgrades() {
    var count = 0;
    while (true) {
      Upgrade? best;
      var bestCost = double.infinity;
      for (final u in Upgrade.values) {
        if (levelOf(u) >= u.maxLevel || !canBuy(u)) continue;
        final c = upgradeCost(u);
        if (c < bestCost) {
          bestCost = c;
          best = u;
        }
      }
      if (best == null) break;
      gold -= bestCost;
      canne[best] = levelOf(best) + 1;
      count++;
    }
    if (count > 0) _changed();
    return count;
  }

  /// Enregistre une prise (vente automatique) et renvoie la prise annotée (nouvelle espèce, record).
  Catch registerCatch(Catch c, [int team = 1]) {
    final entry = bestiary[c.species.id];
    final isNew = entry == null;
    final isRecord = !isNew && c.sizeCm > entry.bestSize;
    final e = bestiary.putIfAbsent(c.species.id, BestiaryEntry.new);
    final isNewVariant = c.variant != Variant.normal && e.variants.add(c.variant.name);
    if (c.mutation != Mutation.aucune) e.mutations.add(c.mutation.name);
    if (c.species.id != skeletonId && (c.species.boss ? c.mutation == rarestMutation : c.variant == rarestVariant)) {
      rareCatches.add(firstKeyOf(c.species));
    }
    final starsBefore = masteryStars(c.species, e.count);
    e.count++;
    if (c.sizeCm > e.bestSize) e.bestSize = c.sizeCm;
    _addGold(c.value, countTotal: false);
    xp += c.xp;
    scales += c.scales;
    var nacreEarned = 0;
    if (c.species.minDepth >= abyssDepth) {
      final nMult = 1.0 + constellationBonuses.nacrePct / 100;
      if (c.species.boss) {
        final n = ((c.species.minDepth >= hadalDepth ? 15 : 8) * (apexMode ? 2.5 : 1.0) * nMult * companionNacreMult).round();
        nacreEarned = max(0, max(1, n) * (voie == Voie.marchand ? Voie.merchantNacre : 1) * team);
        blackNacre += nacreEarned;
      } else {
        final chance = (c.species.rarity == Rarity.legendaire ? 0.12 : 0.025) * nMult;
        if (Random().nextDouble() < chance) {
          nacreEarned = max(0, (companionNacreMult * (voie == Voie.marchand ? Voie.merchantNacre : 1) * team).round());
          blackNacre += nacreEarned;
        }
      }
    }
    _changed();
    return c.annotate(
        isNew: isNew,
        isNewVariant: isNewVariant,
        isRecord: isRecord,
        masteryUp: masteryStars(c.species, e.count) > starsBefore,
        speciesCount: e.count,
        blackNacre: nacreEarned);
  }

  /// La plongée d'un ami que j'ai faite avec lui compte comme la mienne : mêmes poissons, mêmes variantes et mutations,
  /// même boss et mêmes étoiles. Seuls les montants sont les miens : ils viennent de ma meilleure plongée, davantage
  /// s'il m'emmène plus profond que mon record, moins s'il reste en surface. Mes records de profondeur ne bougent pas.
  /// [fish] : la prise. [boss] : le combat de la plongée.
  ({List<Catch> catches, List<BossStar> stars, int pearls, List<String> newBosses}) shareDive(
      {required double depth, required List<(Species, Variant, Mutation)> fish, BossResult? boss, bool wanderer = false, int team = 1, int bubble = -1, Random? rng}) {
    rng ??= Random();
    if (fish.isEmpty) return (catches: const [], stars: const [], pearls: 0, newBosses: const []);
    // La récompense est multipliée par le nombre de joueurs.
    final share = (helpShare * depth / max(30.0, worldBest)).clamp(helpLeast, helpMost) * team.clamp(1, diveMaxPlayers);
    final w = world.clamp(0, 3), n = fish.length;
    final gold = max(cycleBestGold[w].toDouble(), town.diveGold) * share;
    final earned = max(coop.bestXp[w] * share, xpForLevel(level) * helpXpFloor) * crew.xpMult;
    final shells = max(cycleBestScales[w].toDouble(), town.diveScales) * share;
    // La bulle de l'hôte vaut pour toute la pêche, chez lui comme chez moi.
    final prize = bubble < 0 ? 1.0 : bubbleTiers[bubble].real;
    final part = gold * prize / n >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : max(1.0, (gold * prize / n).roundToDouble());
    final catches = [
      for (final (s, variant, mutation) in fish)
        registerCatch(Catch(
          species: s,
          sizeCm: Catch.roll(s, rng, 1, variant: variant, mutation: mutation).sizeCm,
          value: part,
          xp: max(1, (earned * (bubble < 0 ? 1 : bubbleXp(bubble)) / n).round()),
          scales: max(1, (shells * prize / n).round()),
          variant: variant,
          mutation: mutation,
        ), team.clamp(1, diveMaxPlayers)),
    ];
    for (final c in catches) {
      town.noteCatch(c.species.id);
      if (!c.species.boss) town.addCrates(Zone.at(c.species.minDepth, c.species.world), 4);
      totalGoldEarned = _safeGoldSum(totalGoldEarned, c.value);
      cycleGoldEarned = _safeGoldSum(cycleGoldEarned, c.value);
      if (c.sizeCm > biggestFishCm) {
        biggestFishCm = c.sizeCm;
        biggestFishId = c.species.id;
      }
    }
    totalCatches += catches.length;
    _countAbyss(bubble);
    countSkin(SkinGoal.groupe);
    countCoopFish(catches.length);
    crew.noteDive(catches: catches, chests: 0, depth: depth, record: worldBest);
    final newBosses = [
      for (final c in catches)
        if (c.species.boss && c.species.id != skeletonId && beatBoss(c.species.id, apex: boss?.apex ?? false)) c.species.name,
    ];
    final stars = boss == null ? const <BossStar>[] : recordBossFight(boss);
    final pearls = wanderer ? beatWanderer() : 0;
    _changed();
    return (catches: catches, stars: stars, pearls: pearls, newBosses: newBosses);
  }

  /// Ouvre les coffres ramenés : or et écailles, plus généreux en profondeur.
  List<ChestReward> openChests(List<(ChestTier, double)> found, [Random? rng, double goldBonus = 1, int team = 1]) {
    rng ??= Random();
    final fx = stats.cards;
    final rewards = [
      for (final (tier, depth) in found)
        ChestReward(
          tier,
          Upgrade.clampGold((tier.gold * (1 + depth / 60) * fx.chestGoldMult * goldBonus * ascensionGoldMult).roundToDouble() * team),
          (tier.scales * (1 + depth / 150) * fx.scaleMult * fx.chestScaleMult * ascensionScaleMult).round() * team,
          unlocked(Feature.cartes) && canDrawMoreCards && rng.nextDouble() < fx.chestCardChance * tier.weight,
        ),
    ];
    for (final r in rewards) {
      _addGold(r.gold);
      scales += r.scales;
      if (r.card) bonusCardPicks++;
    }
    if (rewards.isNotEmpty) _changed();
    return rewards;
  }

  void registerDive() {
    dives++;
    town.eatOne();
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
  double masteryOf(String id) => masteryMult(speciesById(id), bestiary[id]?.count ?? 0);
  double masteryXpOf(String id) => masteryXpMult(speciesById(id), bestiary[id]?.count ?? 0);

  // --- Défis du jour ---

  double bestDepth = 0;

  /// Records de profondeur par monde.
  double bestDepth2 = 0, bestDepth3 = 0, bestDepth4 = 0;

  /// Record du monde choisi.
  double get worldBest => bestDepthOf(world);

  /// La mer a doublé de profondeur le 22/12/2026. Régions, bateaux, succès et départs déjà gagnés avant restent
  /// acquis : on retient ici jusqu'où chaque record allait, en mètres d'aujourd'hui.
  final Map<int, double> _oldReach = {}, _oldCycleReach = {};
  static double stretchDepth(double d) => d <= 50 ? d * 1.6 : (d <= 100 ? 80 + (d - 50) * 2.4 : d * 2);
  double reachOf(int w) => max(bestDepthOf(w), _oldReach[w] ?? 0);
  double get worldCycleReach => max(worldCycleBest, _oldCycleReach[world] ?? 0);
  double bestDepthOf(int w) => switch (w) { 1 => bestDepth2, 2 => bestDepth3, 3 => bestDepth4, _ => bestDepth };

  /// Meilleure profondeur atteinte tous mondes confondus (classement et titres).
  double get bestDepthAll => max(max(bestDepth, bestDepth2), max(bestDepth3, bestDepth4));

  // --- Records (écran Classements) ---
  double totalGoldEarned = 0, maxGoldHeld = 0, bestDiveGold = 0;
  int bestCombo = 0;
  /// Meilleur combo depuis la remise à zéro du classement (sans esquives pendant un boost de vitesse).
  int comboBoardBest = 0;
  double biggestFishCm = 0;
  String? biggestFishId;

  /// Espèce recherchée par monde (marquée dans le bestiaire), signalée en plongée.
  final Map<int, String> wantedByWorld = {};
  // Un boss ne se recherche pas (il a son propre rendez-vous) : un ancien choix sur un boss est ignoré.
  String? get wanted {
    final id = wantedByWorld[world];
    return allSpecies.any((s) => s.id == id && !s.boss) ? id : null;
  }

  set wanted(String? id) {
    if (id == null) {
      wantedByWorld.remove(world);
    } else {
      wantedByWorld[world] = id;
    }
  }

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
      challenges = Challenge.forDay(now ?? DateTime.now(), bestiary.keys.toSet(), max(worldCycleBest, min(worldBest, 100)),
          hard: ascensions >= 4);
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
  /// Tout suit aussi la meilleure plongée du cycle : une quête facile en vaut environ la moitié, une dure plus d'une.
  int _scaled(int base, int best, double share) => _capped(max(base.toDouble(), best * share));
  static int _capped(double v) => !v.isFinite || v >= Upgrade.maxSafeInt ? Upgrade.maxSafeInt : v.round();
  static double _cappedGold(double v) => !v.isFinite || v >= Upgrade.maxSafeGold ? Upgrade.maxSafeGold : v.roundToDouble();
  double _scaledGold(double base, double best, double share) => _cappedGold(max(base, best * share));
  double get _bestGold => cycleBestGold[world.clamp(0, 3)];
  int get _bestScales => cycleBestScales[world.clamp(0, 3)];
  int questScales(int i) => _scaled((challenges[i].reward * 2 * ascensionScaleMult).round(), _bestScales, challenges[i].reward / 40);
  double questGold(int i) => _scaledGold((challenges[i].reward * 8 * (1 + level * 0.5)).roundToDouble(), _bestGold, challenges[i].reward / 40);
  int questPearls(int i) => (challenges[i].pearls * ascensionScaleMult).round();
  double get questBonusGold => _scaledGold((300 * (1 + level * 0.5)).roundToDouble(), _bestGold, 1.5);
  int get questBonusScales => _scaled((Challenge.allDoneBonus * ascensionScaleMult).round(), _bestScales, 1.5);
  int get questBonusPearls => (30 * ascensionScaleMult * pearlGainMult).round();

  /// Cadeau du jour : or et écailles réellement donnés.
  double streakGold(StreakGift r) => r.gold == 0 ? 0 : _scaledGold((r.gold * level * ascensionGoldMult).roundToDouble(), _bestGold, r.gold / 120);
  int streakScales(StreakGift r) => r.scales == 0 ? 0 : _scaled((r.scales * ascensionScaleMult).round(), _bestScales, 1 + r.scales / 60);

  int claimChallenge(int i) {
    if (!challengeDone(i) || challengeClaimed[i]) return 0;
    challengeClaimed[i] = true;
    countSkin(SkinGoal.quetes);
    final got = questScales(i);
    final gold = questGold(i);
    scales += got;
    pearls += questPearls(i);
    _addGold(gold);
    _changed();
    return got;
  }

  int claimChallengeBonus() {
    if (!allChallengesClaimed || challengeBonusClaimed) return 0;
    challengeBonusClaimed = true;
    final got = questBonusScales;
    scales += got;
    pearls += questBonusPearls;
    if (forgeUnlocked) forgeTokens++;
    _addGold(questBonusGold);
    _changed();
    return got;
  }

  /// Fait avancer les défis et le record de profondeur après une plongée.
  /// Enregistre la plongée. Renvoie les records battus (icône, intitulé, nouvelle valeur), hors premières plongées.
  static String _shortAmt(num n) {
    String f(double v, String u) {
      final t = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
      return '${t.dec}$u';
    }
    final abs = n.abs().toDouble();
    final sign = n < 0 ? '-' : '';
    if (!abs.isFinite) return '${sign}∞';
    if (abs >= 1e36) return '$sign${abs.toStringAsExponential(1).replaceAll('+', '').dec}';
    if (abs >= 1e33) return '$sign${f(abs / 1e33, 'Dc')}';
    if (abs >= 1e30) return '$sign${f(abs / 1e30, 'No')}';
    if (abs >= 1e27) return '$sign${f(abs / 1e27, 'Oc')}';
    if (abs >= 1e24) return '$sign${f(abs / 1e24, 'Sp')}';
    if (abs >= 1e21) return '$sign${f(abs / 1e21, 'Sx')}';
    if (abs >= 1e18) return '$sign${f(abs / 1e18, 'Qi')}';
    if (abs >= 1e15) return '$sign${f(abs / 1e15, 'Qa')}';
    if (abs >= 1e12) return '$sign${f(abs / 1e12, 'T')}';
    if (abs >= 1e9) return tr('$sign${f(abs / 1e9, 'Md')}', '$sign${f(abs / 1e9, 'B')}');
    if (abs >= 1e6) return '$sign${f(abs / 1e6, 'M')}';
    if (abs >= 10000) return '$sign${f(abs / 1000, 'k')}';
    return '${n.round()}';
  }

  List<(String, String, String)> recordDiveResults(
      {required List<Catch> catches, required double maxDepth, required int chests, required int dodges, int bestCombo = 0,
      bool? perfect, bool together = false, int schools = 0, int team = 1, double prize = 1, double prizeXp = 1}) {
    final broken = <(String, String, String)>[];
    _noteSkinDive(maxDepth, catches.length, perfect, together, schools, DateTime.now());
    // Radios de la flotte : petite chance d'un tirage de carte en fin de plongée.
    final radio = 0.005 * fleetLevel(BoatUpgrade.radio);
    if (radio > 0 && unlocked(Feature.cartes) && canDrawMoreCards && Random().nextDouble() < radio) bonusCardPicks++;
    // Les records, sur lesquels se calculent les récompenses suivantes, restent ceux d'un seul joueur.
    // La bulle d'un boss n'entre pas dans ces références : un ×100 gonflerait ensuite le port, la flotte et la coop.
    coop.noteDive(world, catches.fold(0, (a, c) => a + c.xp) ~/ team ~/ prizeXp);
    crew.noteDive(catches: catches, chests: chests, depth: maxDepth, record: worldBest);
    cycleBestDepth[world] = max(cycleBestDepth[world] ?? 0, maxDepth);
    switch (world) {
      case 1:
        if (bestDepth2 > 0 && maxDepth > bestDepth2 + 0.5) broken.add(('rank_depth', tr('Record de la mer préhistorique', 'Prehistoric Sea record'), '${maxDepth.round()} m'));
        bestDepth2 = max(bestDepth2, maxDepth);
      case 2:
        if (bestDepth3 > 0 && maxDepth > bestDepth3 + 0.5) broken.add(('rank_depth', tr('Record des mers volcaniques', 'Volcanic Seas record'), '${maxDepth.round()} m'));
        bestDepth3 = max(bestDepth3, maxDepth);
      case 3:
        if (bestDepth4 > 0 && maxDepth > bestDepth4 + 0.5) broken.add(('rank_depth', tr('Record de la mer astrale', 'Astral Sea record'), '${maxDepth.round()} m'));
        bestDepth4 = max(bestDepth4, maxDepth);
      default:
        if (bestDepth > 0 && maxDepth > bestDepth + 0.5) broken.add(('rank_depth', tr('Plongée la plus profonde', 'Deepest dive'), '${maxDepth.round()} m'));
        bestDepth = max(bestDepth, maxDepth);
    }
    final diveGold = catches.fold<double>(0, (a, c) => _safeGoldSum(a, c.value));
    totalGoldEarned = _safeGoldSum(totalGoldEarned, diveGold);
    cycleGoldEarned = _safeGoldSum(cycleGoldEarned, diveGold);
    final wi = world.clamp(0, 3);
    final refGold = diveGold / team / prize, refScales = catches.fold<int>(0, (a, c) => a + c.scales) ~/ team ~/ prize;
    town.noteDive(wi, refGold, refScales);
    for (final c in catches.where((c) => !c.species.boss)) {
      town.addCrates(Zone.at(c.species.minDepth, c.species.world), 4);
    }
    cycleBestGold[wi] = max(cycleBestGold[wi], refGold);
    cycleBestScales[wi] = max(cycleBestScales[wi], refScales);
    totalCatches += catches.length;
    totalChests += chests;
    if (bestDiveGold > 0 && diveGold > bestDiveGold) broken.add(('rank_dive', tr('Meilleure plongée', 'Best dive'), tr('${_shortAmt(diveGold)} or', '${_shortAmt(diveGold)} gold')));
    bestDiveGold = max(bestDiveGold, diveGold);
    if (comboBoardBest > 0 && bestCombo > comboBoardBest) broken.add(('rank_combo', tr('Meilleur combo', 'Best combo'), '×$bestCombo'));
    comboBoardBest = max(comboBoardBest, bestCombo);
    this.bestCombo = max(this.bestCombo, bestCombo);
    final biggestBefore = biggestFishCm;
    for (final c in catches) {
      if (c.sizeCm > biggestFishCm) {
        biggestFishCm = c.sizeCm;
        biggestFishId = c.species.id;
      }
    }
    if (biggestBefore > 0 && biggestFishCm > biggestBefore) {
      broken.add(('rank_size', tr('Plus gros poisson', 'Biggest fish'), '${biggestFishCm.round()} cm'));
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
          ChallengeKind.epiqueProfond =>
            maxDepth >= 500 ? catches.where((x) => x.species.rarity.index >= Rarity.epique.index).length : 0,
          ChallengeKind.boss => catches.where((x) => x.species.boss).length,
          ChallengeKind.mute => catches.where((x) => x.mutation != Mutation.aucune).length,
          ChallengeKind.prisesProfondes => maxDepth >= 800 ? catches.length : 0,
        };
        challengeProgress[i] = min(c.goal, challengeProgress[i] + add);
      }
    }
    _changed();
    return broken;
  }

  // --- Échoppe (écailles) ---

  /// Appât choisi pour la prochaine plongée (et 2e emplacement débloqué à l'Ascension 4+).
  Bait? bait;
  Bait? bait2;
  int cardPacksBought = 0;
  int bonusCardPicks = 0;

  /// « Tout ouvrir » de la route : les tirages (comptés dans [pendingCardPicks]) et les doublons au choix mis de côté.
  /// Ils ne s'ouvrent jamais tout seuls : le joueur les prend depuis l'accueil, un par un.
  int cardsAside = 0, dupesAside = 0;

  /// Tirages que le joueur ouvre quand il veut, avec le bouton carte de l'accueil.
  int get keptCardPicks => max(0, deferCardDraws && !nextPickIsStarter ? pendingCardPicks : min(cardsAside, pendingCardPicks));

  /// Tirages à proposer tout de suite.
  int get freshCardPicks => max(0, pendingCardPicks - keptCardPicks);

  /// Le joueur ouvre un des tirages mis de côté.
  void takeAsideCard() {
    if (cardsAside <= 0) return;
    cardsAside--;
    _changed();
  }

  /// Le joueur choisit un des doublons mis de côté. [id] : null s'il n'y a plus de carte à doubler (perles à la place).
  void takeAsideDuplicate(String? id) {
    if (dupesAside <= 0) return;
    dupesAside--;
    if (id == null) {
      pearls += roadPearls(75);
    } else {
      giveDuplicate(id);
    }
    _changed();
  }

  /// Plongées restantes pour l'appât en cours (Boîte à appâts : il dure plus longtemps).
  int baitDives = 0;
  int bait2Dives = 0;

  bool get doubleBaitUnlocked => constellationBonuses.doubleBait;
  int get maxBaitCharges => 1 + levelOf(Upgrade.boiteAppats);

  bool buyBait(Bait b, {int? charges, bool slot2 = false}) {
    if (slot2 && !doubleBaitUnlocked) return false;
    final cur = slot2 ? bait2 : bait;
    final curDives = slot2 ? bait2Dives : baitDives;
    if (cur != null && cur != b) return false;
    final want = charges ?? maxBaitCharges;
    final add = min(want, max(0, maxBaitCharges - curDives));
    if (add <= 0) return false;
    final totalPrice = baitPrice(b);
    if (scales < totalPrice) return false;
    scales -= totalPrice;
    if (slot2) {
      bait2 = b;
      bait2Dives += add;
    } else {
      bait = b;
      baitDives += add;
    }
    _changed();
    return true;
  }

  /// Retire un appât préparé (et décale le 2e emplacement vers le 1er si besoin).
  void removeBait({bool slot2 = false}) {
    if (slot2) {
      if (bait2 == null) return;
      bait2 = null;
      bait2Dives = 0;
    } else {
      if (bait == null) return;
      bait = bait2;
      baitDives = bait2Dives;
      bait2 = null;
      bait2Dives = 0;
    }
    _changed();
  }

  /// Les appâts actifs sont utilisés : renvoie la liste des appâts de cette plongée.
  List<Bait> useBaits() {
    final used = <Bait>[];
    if (bait != null) {
      used.add(bait!);
      baitDives--;
      if (baitDives <= 0) {
        bait = null;
        baitDives = 0;
      }
    }
    if (bait2 != null) {
      used.add(bait2!);
      bait2Dives--;
      if (bait2Dives <= 0) {
        bait2 = null;
        bait2Dives = 0;
      }
    }
    if (used.isNotEmpty) _changed();
    return used;
  }

  /// Plongée abandonnée : les appâts utilisés reviennent dans la boîte.
  void refundBaits(List<Bait> used) {
    for (final b in used) {
      if (bait == b || bait == null) {
        bait = b;
        baitDives++;
      } else if (bait2 == b || bait2 == null) {
        bait2 = b;
        bait2Dives++;
      }
    }
    if (used.isNotEmpty) _changed();
  }

  Bait? useBait() {
    final list = useBaits();
    return list.isEmpty ? null : list.first;
  }

  // --- Départ en profondeur (débloqué via les Constellations, désactivable : 0 m) ---
  double startDepth = 0;
  /// Meilleure profondeur atteinte dans l'ascension en cours, par monde.
  final Map<int, double> cycleBestDepth = {};
  double cycleBestDepthOf(int w) => cycleBestDepth[w] ?? 0;
  double get worldCycleBest => cycleBestDepthOf(world);

  /// Le défi « Souffle court » et la voie du Marchand obligent à partir de la surface.
  bool get startDepthForbidden => oaths.contains(Oath.souffleCourt) || voie == Voie.marchand;

  List<double> get availableStartDepths {
    if (startDepthForbidden) return const [0];
    final unlocked = constellationBonuses.startDepths;
    final depth = min(worldCycleReach, 4000.0);
    return [
      0,
      if (depth >= 300 && unlocked.contains(300)) 300,
      if (depth >= 800 && unlocked.contains(800)) 800,
      if (depth >= 1200 && unlocked.contains(1200)) 1200,
      if (depth >= 2000 && abyssUnlocked && unlocked.contains(2000)) 2000,
      if (depth >= 3000 && abyssUnlocked && unlocked.contains(3000)) 3000,
    ];
  }

  void setStartDepth(double d) {
    startDepth = availableStartDepths.contains(d) ? d : 0;
    _changed();
  }

  // --- Aquarium vivant (Ascension 3) : 10 bassins (7-10 abyssaux), niv. max 15 ---
  static const int aquariumMaxUses = 1;
  static const Duration aquariumCooldown = Duration(hours: 2);
  final List<String?> aquariumFish = List<String?>.filled(aquariumMaxTanks, null);
  final List<String?> aquariumVariants = List<String?>.filled(aquariumMaxTanks, null);
  final List<String?> aquariumMutations = List<String?>.filled(aquariumMaxTanks, null);
  final List<int> aquariumLevels = List<int>.filled(aquariumMaxTanks, 0);
  int aquariumDecor = 0;
  int aquariumFedUntil = 0; // timestamp ms fin de période Nourrir
  int aquariumFeedUses = 0; // 0..2 utilisations dans la période courante
  int aquariumDecorUntil = 0; // timestamp ms fin de période Décoration
  int aquariumDecorUses = 0; // 0..2 utilisations dans la période courante

  void _syncAquariumTimers() {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (aquariumFedUntil > 0 && now >= aquariumFedUntil) {
      aquariumFedUntil = 0;
      aquariumFeedUses = 0;
    }
    if (aquariumDecorUntil > 0 && now >= aquariumDecorUntil) {
      aquariumDecorUntil = 0;
      aquariumDecorUses = 0;
    }
  }

  int get aquariumFeedUsesActive {
    _syncAquariumTimers();
    return aquariumFeedUses;
  }

  int get aquariumDecorUsesActive {
    _syncAquariumTimers();
    return aquariumDecorUses;
  }

  Duration get aquariumFeedRemaining {
    _syncAquariumTimers();
    if (aquariumFedUntil <= 0) return Duration.zero;
    final ms = aquariumFedUntil - DateTime.now().millisecondsSinceEpoch;
    return ms > 0 ? Duration(milliseconds: ms) : Duration.zero;
  }

  Duration get aquariumDecorRemaining {
    _syncAquariumTimers();
    if (aquariumDecorUntil <= 0) return Duration.zero;
    final ms = aquariumDecorUntil - DateTime.now().millisecondsSinceEpoch;
    return ms > 0 ? Duration(milliseconds: ms) : Duration.zero;
  }

  bool get aquariumIsFed => aquariumFeedUsesActive > 0;
  bool get aquariumCanFeed => aquariumFeedUsesActive < aquariumMaxUses && gold >= aquariumFeedCost;
  bool get aquariumCanDecor => aquariumDecorUsesActive < aquariumMaxUses && gold >= aquariumDecorGoldCost;
  double get aquariumDecorGoldCost => aquariumDecorCost(0) * worldCostMult;
  double get aquariumFeedCost => max(100000.0, (gold * 0.05).roundToDouble());

  double tankUnlockCost(int i) {
    final raw = aquariumUnlockCosts[i.clamp(0, aquariumMaxTanks - 1)] * worldCostMult.toDouble();
    return Upgrade.clampGold(raw);
  }

  double tankUpgradeCost(int i) {
    final raw = aquariumUpgradeCost(i, aquariumLevels[i]) * worldCostMult;
    return Upgrade.clampGold(raw);
  }

  bool unlockTank(int i) {
    if (i < 0 || i >= aquariumMaxTanks || aquariumLevels[i] > 0) return false;
    final cost = tankUnlockCost(i);
    final nacre = aquariumNacreCost(i, 0);
    if (gold < cost || (nacre > 0 && blackNacre < nacre)) return false;
    gold -= cost;
    blackNacre = max(0, blackNacre - nacre);
    aquariumLevels[i] = 1;
    _changed();
    return true;
  }

  bool upgradeTank(int i) {
    if (i < 0 || i >= aquariumMaxTanks || aquariumLevels[i] <= 0 || aquariumLevels[i] >= aquariumMaxLevel) return false;
    final cost = tankUpgradeCost(i);
    final nacre = aquariumNacreCost(i, aquariumLevels[i]);
    if (gold < cost || (nacre > 0 && blackNacre < nacre)) return false;
    gold -= cost;
    blackNacre = max(0, blackNacre - nacre);
    aquariumLevels[i]++;
    _changed();
    return true;
  }

  /// Un bassin peut être ouvert ou amélioré : la pastille rouge de l'aquarium au port.
  bool get aquariumCanImprove => [for (var i = 0; i < aquariumMaxTanks; i++) i].any((i) {
        final lv = aquariumLevels[i];
        final nacre = aquariumNacreCost(i, lv);
        if (lv >= aquariumMaxLevel || (nacre > 0 && blackNacre < nacre)) return false;
        return gold >= (lv == 0 ? tankUnlockCost(i) : tankUpgradeCost(i));
      });

  Variant tankVariant(int i) {
    final id = (i >= 0 && i < aquariumMaxTanks) ? aquariumFish[i] : null;
    if (id == null) return Variant.normal;
    final e = bestiary[id];
    if (e == null) return Variant.normal;
    final chosenName = aquariumVariants[i];
    if (chosenName != null && (chosenName == Variant.normal.name || e.variants.contains(chosenName))) {
      return Variant.values.where((v) => v.name == chosenName).firstOrNull ?? Variant.normal;
    }
    if (e.variants.isEmpty) return Variant.normal;
    return e.variants
        .map((n) => Variant.values.where((v) => v.name == n).firstOrNull ?? Variant.normal)
        .reduce((a, b) => a.index > b.index ? a : b);
  }

  Mutation tankMutation(int i) {
    final id = (i >= 0 && i < aquariumMaxTanks) ? aquariumFish[i] : null;
    if (id == null) return Mutation.aucune;
    final e = bestiary[id];
    if (e == null) return Mutation.aucune;
    final chosenName = aquariumMutations[i];
    if (chosenName != null && (chosenName == Mutation.aucune.name || e.mutations.contains(chosenName))) {
      return Mutation.values.where((m) => m.name == chosenName).firstOrNull ?? Mutation.aucune;
    }
    return Mutation.aucune;
  }

  void setTankFish(int i, String? speciesId, {Variant? variant, Mutation? mutation}) {
    if (i < 0 || i >= aquariumMaxTanks || aquariumLevels[i] <= 0) return;
    if (speciesId != null) {
      final e = bestiary[speciesId];
      if (e == null) return;
      final sp = speciesById(speciesId);
      if (i >= 6 && sp.minDepth < abyssDepth) return;
      final validVar = variant != null && (variant == Variant.normal || e.variants.contains(variant.name))
          ? variant.name
          : null;
      final validMut = mutation != null && (mutation == Mutation.aucune || e.mutations.contains(mutation.name))
          ? mutation.name
          : null;
      aquariumFish[i] = speciesId;
      aquariumVariants[i] = validVar;
      aquariumMutations[i] = validMut;
    } else {
      aquariumFish[i] = null;
      aquariumVariants[i] = null;
      aquariumMutations[i] = null;
    }
    _changed();
  }

  bool buyAquariumDecor() {
    _syncAquariumTimers();
    if (aquariumDecorUses >= aquariumMaxUses) return false;
    final cost = aquariumDecorGoldCost;
    if (gold < cost) return false;
    gold -= cost;
    aquariumDecor++;
    aquariumDecorUses++;
    if (aquariumDecorUntil <= 0) {
      aquariumDecorUntil = DateTime.now().millisecondsSinceEpoch + aquariumCooldown.inMilliseconds;
    }
    _changed();
    return true;
  }

  bool feedAquarium() {
    _syncAquariumTimers();
    if (aquariumFeedUses >= aquariumMaxUses || gold <= 0) return false;
    final cost = aquariumFeedCost;
    if (gold < cost) return false;
    gold -= cost;
    aquariumFeedUses++;
    if (aquariumFedUntil <= 0) {
      aquariumFedUntil = DateTime.now().millisecondsSinceEpoch + aquariumCooldown.inMilliseconds;
    }
    _changed();
    return true;
  }

  double get aquariumGoldMult {
    var pct = 0.0;
    for (var i = 0; i < aquariumMaxTanks; i++) {
      final id = aquariumFish[i];
      if (id == null || aquariumLevels[i] <= 0) continue;
      if (!bestiary.containsKey(id)) continue;
      pct += aquariumGoldPct(speciesById(id), tankVariant(i), tankMutation(i), aquariumLevels[i]);
    }
    final feedBonus = aquariumFeedUsesActive > 0 ? 1.2 : 1.0;
    return 1 + (pct / 100) * feedBonus;
  }

  double get aquariumVariantMult {
    var pct = 0.0;
    for (var i = 0; i < aquariumMaxTanks; i++) {
      final id = aquariumFish[i];
      if (id == null || aquariumLevels[i] <= 0) continue;
      if (!bestiary.containsKey(id)) continue;
      pct += aquariumVariantPct(speciesById(id), tankVariant(i), aquariumLevels[i]);
    }
    final decorActiveBonus = aquariumDecorUsesActive > 0 ? 1.1 : 1.0;
    return 1 + (pct / 100) * decorActiveBonus;
  }

  // --- Monuments du Port (★1 → ★10) & Caisse Mystère ---
  final Set<Monument> monuments = {};
  final Map<Monument, int> monumentLevels = {};
  int monumentLevel(Monument m) => monumentLevels[m] ?? (monuments.contains(m) ? 1 : 0);

  double monumentUpgradeCost(Monument m) => Upgrade.clampGold(m.costAt(monumentLevel(m)) * worldCostMult);
  int monumentUpgradeNacre(Monument m) => m.nacreAt(monumentLevel(m));

  bool buyMonument(Monument m) {
    final lv = monumentLevel(m);
    if (lv >= Monument.maxStars) return false;
    final cost = monumentUpgradeCost(m);
    final nacre = monumentUpgradeNacre(m);
    if (gold < cost || (nacre > 0 && blackNacre < nacre)) return false;
    gold -= cost;
    blackNacre = max(0, blackNacre - nacre);
    monuments.add(m);
    monumentLevels[m] = lv + 1;
    _autoEquip();
    _changed();
    return true;
  }

  // --- Arbre d'Ascension : Constellations Marines (200 nœuds radiaux) ---
  final Set<String> constellationNodes = {'core'};
  ConstellationBonuses get constellationBonuses => computeConstellationBonuses(constellationNodes);
  /// Étoiles de Constellation : gagnées uniquement lors d'une Ascension,
  /// 1 ★ tous les 10 niveaux au-delà du meilleur niveau d'ascension (record). 100 ★ au niveau 1000.
  static const maxConstellationStars = 100;
  int constellationStars = 0;
  int bestAscensionLevel = 0;
  int lastAscensionStars = 0;
  int get starsIfAscendNow =>
      max(0, min(maxConstellationStars, level ~/ 10) - min(maxConstellationStars, bestAscensionLevel ~/ 10));
  /// Prochain niveau qui rapporterait une étoile supplémentaire à l'ascension.
  int get nextStarLevel => (max(level, bestAscensionLevel) ~/ 10 + 1) * 10;
  /// Étoiles de constellations bonus gagnées par les exploits de fin de jeu (au-delà des 100 ★ d'ascension).
  int get bonusConstellationStars {
    var b = 0;
    final totalBossStars = bossStars.values.fold<int>(0, (a, v) => a + (v & 1) + ((v >> 1) & 1) + ((v >> 2) & 1));
    b += totalBossStars ~/ 10; // +1 ★ toutes les 10 étoiles de boss
    b += bathyscapheStage * 5; // +5 ★ par palier de Bathyscaphe
    for (final r in oathRanks.values) {
      if (r >= 5) {
        b += 15;
      } else if (r >= 4) {
        b += 5;
      }
    }
    b += gauntletBest.values.where((v) => v >= 16).length * 3;
    b += gauntletApexBest.values.where((v) => v >= 16).length * 3;
    return b;
  }

  int get ascStarsTotal => constellationStars + bonusConstellationStars;

  // --- Phase 2 : La Forge des Reliques de canne (Ascension 20+, 100 % offensif & casino) ---
  final Map<RodRelicSlot, RodRelic> rodRelics = {};
  int forgeTokens = 0;
  /// Fragments de forge gagnés sur les cartes en trop (10 fragments = 1 Jeton de Forge).
  int forgeShards = 0;

  bool get forgeUnlocked => bathyscapheStage >= 5;

  double relicTotal(RelicEffect effect) {
    var sum = 0.0;
    for (final r in rodRelics.values) {
      if (r.effect == effect) sum += r.value;
    }
    return sum;
  }

  /// Coût d'un reroll : 2 % du record détenu (ne baisse jamais en dépensant, monte avec les records).
  int get forgeCostScales => max(2000, (max(scales, maxScalesHeld) * 0.02).round());
  int get forgeCostPearls => max(100, (max(pearls, maxPearlsHeld) * 0.02).round());
  int get forgeCostNacre => max(5, (max(blackNacre, maxBlackNacreHeld) * 0.02).round());

  bool get canForgeWithResources =>
      forgeUnlocked && scales >= forgeCostScales && pearls >= forgeCostPearls && blackNacre >= forgeCostNacre;

  bool get canForgeWithToken => forgeUnlocked && forgeTokens > 0;

  RodRelic? rerollRelic(RodRelicSlot slot, {bool useToken = false, Random? rng}) {
    if (!forgeUnlocked) return null;
    if (useToken) {
      if (forgeTokens <= 0) return null;
      forgeTokens--;
    } else {
      if (!canForgeWithResources) return null;
      scales -= forgeCostScales;
      pearls -= forgeCostPearls;
      blackNacre -= forgeCostNacre;
    }
    final r = rng ?? Random();
    final pool = useToken ? RelicRarity.values.where((x) => x.index >= RelicRarity.epique.index).toList() : RelicRarity.values;
    final totalW = pool.fold<int>(0, (a, x) => a + x.weight);
    var pick = r.nextInt(totalW);
    var rarity = pool.first;
    for (final x in pool) {
      pick -= x.weight;
      if (pick < 0) {
        rarity = x;
        break;
      }
    }
    final effect = RelicEffect.values[r.nextInt(RelicEffect.values.length)];
    final relic = RodRelic(slot: slot, effect: effect, rarity: rarity);
    rodRelics[slot] = relic;
    _changed();
    return relic;
  }

  // --- Phase 2 : La Fosse Infinie (Ascension 25 → 50+) ---
  int pitBestStage = 0;
  int pitBestDepth = 0;
  bool get pitUnlocked => bathyscapheStage >= 6;

  void recordPit(int stage, int depth, {double goldGain = 0, int scalesGain = 0, int pearlsGain = 0, int nacreGain = 0, int tokensGain = 0}) {
    if (stage > pitBestStage) pitBestStage = stage;
    if (depth > pitBestDepth) pitBestDepth = depth;
    if (goldGain > 0) {
      gold5 = Upgrade.clampGold(gold5 + goldGain);
      if (gold5 > maxGoldHeld) maxGoldHeld = gold5;
      totalGoldEarned = Upgrade.clampGold(totalGoldEarned + goldGain);
    }
    if (scalesGain > 0) scales = _safeSum(scales, scalesGain);
    if (pearlsGain > 0) pearls = _safeSum(pearls, pearlsGain);
    if (nacreGain > 0) blackNacre = _safeSum(blackNacre, nacreGain);
    if (tokensGain > 0) forgeTokens += tokensGain;
    _changed();
  }
  int get ascStarsSpent => constellationNodes.fold(0, (a, id) => a + (constellationNodeById(id)?.cost ?? 0));
  int get ascStarsFree => max(0, ascStarsTotal - ascStarsSpent);

  bool canBuyConstellationNode(String id) {
    final n = constellationNodeById(id);
    if (n == null || constellationNodes.contains(id) || ascStarsFree < n.cost) return false;
    return n.neighbors.any(constellationNodes.contains);
  }

  bool buyConstellationNode(String id) {
    if (!canBuyConstellationNode(id)) return false;
    constellationNodes.add(id);
    _changed();
    return true;
  }

  /// La branche « Écailles & Trésors » est devenue la branche Combat : ses étoiles sont rendues, avec celles qui n'y
  /// tenaient plus que par elle. Au joueur de les replacer.
  void _refundOldBranch() {
    final kept = <String>{'core'};
    final queue = <String>['core'];
    while (queue.isNotEmpty) {
      for (final id in constellationNodeById(queue.removeLast())!.neighbors) {
        if (!id.startsWith('s4_') && constellationNodes.contains(id) && kept.add(id)) queue.add(id);
      }
    }
    constellationNodes
      ..clear()
      ..addAll(kept);
  }

  static const constellationResetCost = 100;

  bool get canResetConstellations => constellationNodes.length > 1 && pearls >= constellationResetCost;

  bool resetConstellations({bool free = false}) {
    if (constellationNodes.length <= 1) return false;
    if (!free) {
      if (pearls < constellationResetCost) return false;
      pearls -= constellationResetCost;
    }
    constellationNodes
      ..clear()
      ..add('core');
    _changed();
    return true;
  }

  // --- Plongées Maudites (Ascension 6) ---
  final Set<Curse> activeCurses = {};
  void toggleCurse(Curse c) {
    if (ascensions < 6) return;
    if (!activeCurses.remove(c)) activeCurses.add(c);
    _changed();
  }

  // --- Défis d'ascension (Ascension 3+) : de une à quatre contraintes pour tout un cycle, un bonus permanent chacune ---

  /// Défis du cycle en cours, défis choisis pour le prochain (leurs contraintes s'additionnent), et rangs de chacun.
  Set<Oath> oaths = {}, nextOaths = {};
  final Map<Oath, int> oathRanks = {};
  int oathRankOf(Oath o) => oathRanks[o] ?? 0;

  /// Ascensions faites en tenant au moins un défi, quel que soit le rang.
  int oathCycles = 0;

  /// Plus haut niveau d'une ascension faite avec les quatre défis à la fois (bateau astral).
  int allOathsLevel = 0;

  /// Plus haut niveau d'une ascension faite avec au moins un défi (bateau volcan).
  int oathBestLevel = 0;

  /// Rangs gagnés avec les anciens paliers (100 à 4000) : leur bonus reste acquis.
  final Map<Oath, int> oathOld = {};

  /// Réussites d'avant les rangs (+10 % ou +3 s chacune) : elles restent acquises, en plus des rangs.
  final Map<Oath, int> oathLegacy = {};

  /// Bonus permanent d'un défi, tous rangs compris (en % ou en secondes d'air).
  int oathBonus(Oath o) => oathBonusAt(o, oathRankOf(o));

  /// Bonus qu'aurait le joueur avec le rang [rank]. Personne ne dépasse le total d'un nouveau joueur au rang V,
  /// sauf à l'avoir déjà gagné avant.
  int oathBonusAt(Oath o, int rank) {
    final old = oathOld[o] ?? 0;
    final legacy = (oathLegacy[o] ?? 0) * (o == Oath.souffleCourt ? 3 : 10);
    // Ce que l'ancien rang donnait de plus que le palier où il tombe aujourd'hui.
    final kept = old == 0 ? 0 : max(0, o.oldBonus(old) - o.bonusAt(Oath.rankAt(Oath.oldRankLevel(old))));
    final earned = (old == 0 ? 0 : o.oldBonus(old)) + legacy;
    return min(o.bonusAt(rank) + kept + legacy, max(o.bonusAt(Oath.maxRank), earned));
  }

  /// Rang qui compte pour le succès « Parole tenue » : l'ancien rang V vaut toujours un rang V.
  int oathMasteryOf(Oath o) => (oathOld[o] ?? 0) >= 5 ? Oath.maxRank : oathRankOf(o);

  /// Plus rien à gagner sur ce défi : ni bonus, ni rang pour le succès.
  bool oathMaxed(Oath o) => oathMasteryOf(o) >= Oath.maxRank && oathBonus(o) >= oathBonusAt(o, Oath.maxRank);
  static const oathMinAscension = 3;

  /// Les parties d'avant le format 9 n'ont qu'un défi, écrit seul (ou null) au lieu d'une liste.
  static Set<Oath> _readOaths(Object? saved) => {
        for (final name in saved is List ? saved : [saved]) ?Oath.byName(name as String?),
      };

  /// Coche ou décoche un défi pour le prochain cycle.
  void toggleNextOath(Oath o) {
    if (!nextOaths.remove(o)) nextOaths.add(o);
    _changed();
  }

  /// Abandonner un défi en cours : sa contrainte s'arrête, sa récompense aussi. Les autres continuent.
  void dropOath(Oath o) {
    // Défi commencé avant que les cartes d'avant soient retenues : les places rendues reçoivent les meilleures.
    if (oaths.remove(o) && o == Oath.mainLegere && !_endLightHand()) _autoEquip();
    _changed();
  }

  // --- Plongée de la semaine : même mer et même canne pour tout le monde ---
  String _weeklyKey = '';
  int _weeklyBest = 0, _weeklyMedals = 0;

  /// Lundi de la semaine en cours : la semaine change dans la nuit de dimanche à lundi.
  static DateTime weekStart(DateTime now) => DateTime(now.year, now.month, now.day - (now.weekday - 1));
  void _syncWeekly([DateTime? now]) {
    final k = _dayKey(weekStart(now ?? DateTime.now()));
    if (k == _weeklyKey) return;
    _weeklyKey = k;
    _weeklyBest = 0;
    _weeklyMedals = 0;
  }

  bool get weeklyUnlocked => ascensions >= 1;
  int get weeklyBest {
    _syncWeekly();
    return _weeklyBest;
  }

  /// Médailles déjà payées cette semaine (0 à 3).
  int get weeklyMedals {
    _syncWeekly();
    return _weeklyMedals;
  }

  (int scales, int pearls) weeklyReward(int medal) => (
        _scaled((const [450, 900, 1800][medal] * ascensionScaleMult).round(), _bestScales, const [2.0, 3.5, 6.0][medal]),
        (const [100, 250, 500][medal] * ascensionScaleMult * pearlGainMult).round(),
      );

  /// Enregistre un score. Renvoie les médailles gagnées pour la première fois (déjà payées).
  List<int> recordWeekly(int points) {
    _syncWeekly();
    _weeklyBest = max(_weeklyBest, points);
    final won = <int>[];
    while (_weeklyMedals < weeklyMedalPoints.length && points >= weeklyMedalPoints[_weeklyMedals]) {
      final (s, p) = weeklyReward(_weeklyMedals);
      scales += s;
      pearls += p;
      won.add(_weeklyMedals++);
    }
    if (won.contains(2)) {
      weeklyGolds++;
      if (canDrawMoreCards) bonusCardPicks++;
      if (bathyscapheStage > 0) blackNacre += max(10, (nacreRecord(30) * 0.04).round());
      if (forgeUnlocked) forgeTokens++;
    }
    _changed();
    return won;
  }

  // --- Habillages du bateau ---
  BoatSkin boatSkin = BoatSkin.classique;

  /// Médailles d'or gagnées à la plongée de la semaine, toutes semaines confondues.
  int weeklyGolds = 0;

  /// Avancée vers un habillage (plafonnée à son objectif).
  int skinGoal(BoatSkin s) => s.cent == null ? s.goal : centGoal(s.cent!);
  int skinProgress(BoatSkin s) => s.cent == null ? goalProgress(s.goalKind, s.goal) : centProgress(s.cent!);

  /// L'objectif d'un skin donné par un succès : celui du succès.
  int centGoal(String cent) => achievements.firstWhere((a) => a.id == cent).goal.toInt();

  /// Un succès ramassé garde son skin ; sinon on montre où l'on en est.
  int centProgress(String cent) {
    final a = achievements.firstWhere((a) => a.id == cent), goal = a.goal.toInt();
    return achClaimed.contains(cent) ? goal : min(goal, achValue(a.metric).floor());
  }

  /// Avancée vers une condition de skin (plafonnée à son objectif). Tout vient de compteurs gardés depuis le début.
  int goalProgress(SkinGoal kind, int goal) => min(
      goal,
      switch (kind) {
        SkinGoal.aucun => 0,
        SkinGoal.succes => achClaimed.length,
        SkinGoal.defi => oathCycles,
        SkinGoal.rangMax => oathBestLevel,
        SkinGoal.quatreDefis => allOathsLevel,
        SkinGoal.equipage => crew.best,
        SkinGoal.region => zoneCollections.length,
        SkinGoal.carnet => carnetStep,
        SkinGoal.bassins => aquariumLevels.where((l) => l > 0).length,
        SkinGoal.prises => totalCatches,
        SkinGoal.coop => coop.won.fold(0, max),
        // Le requin squelette. Ceux qui l'avaient gagnée avec 15 boss errants la gardent.
        SkinGoal.errants => bestiary.containsKey(skeletonId) || wanderersBeaten >= 15 ? 1 : 0,
        SkinGoal.medaillesOr => weeklyGolds,
        SkinGoal.marins => ownedSailors.length,
        SkinGoal.cartesMax => cards.where((id) => cardById(id) != null && cardLevel(id) >= cardById(id)!.maxLevel).length,
        SkinGoal.flotte => fleet.length,
        // Les étoiles viennent du meilleur niveau d'ascension : elles restent même redistribuées.
        SkinGoal.constellations => constellationStars,
        SkinGoal.bathyscaphe => bathyscapheStage,
        SkinGoal.sardine => ((bestiary['sardine']?.variants.contains(Variant.shiny.name) ?? false) ? 1 : 0) +
            ((bestiary['sardine']?.mutations.contains(Mutation.zebre.name) ?? false) ? 1 : 0),
        SkinGoal.fanionsOr =>
          Place.values.where((x) => (town.places[x]?.total ?? 0) >= TownFlag.or.from).length + (skinCounts['aquariumOr'] ?? 0),
        SkinGoal.monuments => Monument.values.fold(0, (n, m) => n + monumentLevel(m)),
        SkinGoal.apexTous => {...trophyApexBosses, ...apexBossesBeaten}.length,
        SkinGoal.plongees => dives,
        SkinGoal.geant => biggestFishCm.floor(),
        SkinGoal.mutations => bestiary.values.where((e) => Mutation.values.skip(1).every((m) => e.mutations.contains(m.name))).length,
        SkinGoal.defile => gauntletBest.values.fold(0, max),
        SkinGoal.defileTotal => gauntletScore,
        SkinGoal.ascensions => ascensions,
        SkinGoal.maitrises => bestiary.entries
            .where((e) => masteryStars(speciesById(e.key), e.value.count) >= masteryStepsOf(speciesById(e.key)).length)
            .length,
        SkinGoal.compagnons => mascotLevels.values.where((l) => l >= 10).length,
        SkinGoal.boss3 => bossStars.values.where((v) => starCount(v) >= 3).length,
        SkinGoal.livraisons || SkinGoal.groupe || SkinGoal.bancs || SkinGoal.quetes || SkinGoal.recoltes || SkinGoal.bravos ||
        SkinGoal.coffresEquipage || SkinGoal.jours || SkinGoal.filet || SkinGoal.profondes || SkinGoal.parfaites =>
          skinCounts[kind.name] ?? 0,
        SkinGoal.beta => betaSkinsDrawn && betaTester ? 1 : 0,
        SkinGoal.abordage || SkinGoal.aides => duelSkinsDrawn ? skinCounts[kind.name] ?? 0 : 0,
        SkinGoal.classement => duelSkinsDrawn && keptSkins.contains('char_numeroUn') ? 1 : 0,
        SkinGoal.grosses => crew.giantWins,
        SkinGoal.etoiles => [for (var w = 0; w < 4; w++) bossStarsOf(w).$1].fold(0, (a, b) => a + b),
      });

  /// Boss différents battus en Apex depuis la dernière ascension (le requin errant ne compte pas).
  int get _apexThisCycle => apexBossesBeaten.where((id) => id != skeletonId).length;

  /// Ce que certaines conditions de skin comptent, par nom de [SkinGoal]. « serie » : prises parfaites de suite en cours ;
  /// « jour » : le dernier jour compté.
  final Map<String, int> skinCounts = {};

  void countSkin(SkinGoal kind, [int n = 1]) {
    skinCounts[kind.name] = (skinCounts[kind.name] ?? 0) + n;
    _changed();
  }

  /// Poissons pêchés en coop (plongées à plusieurs et niveaux).
  void countCoopFish(int n) {
    if (n <= 0) return;
    skinCounts['coopPoissons'] = (skinCounts['coopPoissons'] ?? 0) + n;
    _changed();
  }

  void _noteSkinDive(double depth, int fish, bool? perfect, bool together, int schools, DateTime now) {
    void best(SkinGoal kind, int v) => skinCounts[kind.name] = max(skinCounts[kind.name] ?? 0, v);
    final day = now.year * 10000 + now.month * 100 + now.day;
    if (skinCounts['jour'] != day) {
      skinCounts['jour'] = day;
      countSkin(SkinGoal.jours);
    }
    best(SkinGoal.filet, fish);
    if (fish == 0) skinCounts['bredouilles'] = (skinCounts['bredouilles'] ?? 0) + 1;
    if (now.hour < 5) skinCounts['nuits'] = (skinCounts['nuits'] ?? 0) + 1;
    final streak = perfect == true ? (skinCounts['serie'] ?? 0) + 1 : 0;
    skinCounts['serie'] = streak;
    best(SkinGoal.parfaites, streak);
    if (depth > 2000) countSkin(SkinGoal.profondes);
    if (together) {
      countSkin(SkinGoal.groupe);
      countCoopFish(fish);
    }
    if (schools > 0) countSkin(SkinGoal.bancs, schools);
  }

  bool skinUnlocked(BoatSkin s) => skinProgress(s) >= skinGoal(s);
  void wearSkin(BoatSkin s) {
    if (!skinUnlocked(s)) return;
    boatSkin = s;
    _changed();
  }

  // --- Hameçons et traînées ---
  HookSkin hookSkin = HookSkin.classique;

  // --- Personnage sur le bateau ---
  CharSkin charSkin = CharSkin.classique;

  int charGoal(CharSkin s) => s.cent != null ? centGoal(s.cent!) : (s.boat != null ? skinGoal(s.boat!) : s.goal);
  int charProgress(CharSkin s) => s.cent != null
      ? centProgress(s.cent!)
      : s.boat != null
          ? skinProgress(s.boat!)
          : goalProgress(s.kind, s.goal);
  bool charUnlocked(CharSkin s) => charProgress(s) >= charGoal(s);
  void wearChar(CharSkin s) {
    if (!charUnlocked(s)) return;
    charSkin = s;
    _changed();
  }

  // --- Cannes ---
  RodSkin rodSkin = RodSkin.classique;

  int rodGoal(RodSkin s) => s.cent != null ? centGoal(s.cent!) : (s.boat != null ? skinGoal(s.boat!) : s.goal);
  int rodProgress(RodSkin s) => s.cent != null
      ? centProgress(s.cent!)
      : s.boat != null
      ? skinProgress(s.boat!)
      : s.kind != null
          ? goalProgress(s.kind!, s.goal)
          : 0;
  bool rodUnlocked(RodSkin s) => rodProgress(s) >= rodGoal(s);
  void wearRod(RodSkin s) {
    if (!rodUnlocked(s)) return;
    rodSkin = s;
    _changed();
  }

  int hookGoal(HookSkin s) => s.cent != null ? centGoal(s.cent!) : (s.boat != null ? skinGoal(s.boat!) : s.goal);

  /// Avancée vers un hameçon (plafonnée à son objectif).
  int hookProgress(HookSkin s) {
    if (s.cent case final cent?) return centProgress(cent);
    if (s.boat case final boat?) return skinProgress(boat);
    if (s == HookSkin.equipage) return min(s.goal, crew.best);
    if (keptSkins.contains('hook_${s.name}')) return s.goal;
    if (s == HookSkin.quatreDefis) return allOathsLevel > 0 ? 1 : 0;
    if (s.kind case final kind?) return goalProgress(kind, s.goal);
    return _lookProgress(s.metric, s.bossWorld, s.goal);
  }

  /// Compteur de succès, ou boss différents déjà ramenés d'un monde.
  int _lookProgress(AchMetric? metric, int? bossWorld, int goal) => min(
      goal, metric != null ? achValue(metric).floor() : bestiary.keys.map(speciesById).where((b) => b.boss && b.id != skeletonId && b.world == bossWorld).length);

  bool hookUnlocked(HookSkin s) => hookProgress(s) >= hookGoal(s);
  void wearHook(HookSkin s) {
    if (!hookUnlocked(s)) return;
    hookSkin = s;
    _changed();
  }

  TrailSkin _trail = TrailSkin.classique;

  /// Traînée portée. Une traînée choisie avant que sa condition durcisse attend d'être regagnée.
  TrailSkin get trailSkin => trailUnlocked(_trail) ? _trail : TrailSkin.classique;

  int trailGoal(TrailSkin s) => switch (s) {
        TrailSkin.etoiles => [for (var w = 0; w < 4; w++) bossStarsOf(w).$2].fold(0, (a, b) => a + b),
        TrailSkin(:final cent?) => centGoal(cent),
        TrailSkin(:final boat?) => skinGoal(boat),
        _ => s.goal,
      };
  int trailProgress(TrailSkin s) => keptSkins.contains('trail_${s.name}')
      ? trailGoal(s)
      : switch (s) {
          TrailSkin.equipage => min(s.goal, crew.best),
          TrailSkin(:final cent?) => centProgress(cent),
          TrailSkin(:final boat?) => skinProgress(boat),
          TrailSkin(:final kind?) => goalProgress(kind, trailGoal(s)),
          TrailSkin(:final metric?) => min(s.goal, achValue(metric).floor()),
          _ => 0,
        };
  bool trailUnlocked(TrailSkin s) => trailProgress(s) >= trailGoal(s);

  /// Skins gagnés avant que leur condition durcisse (« hook_… », « trail_… ») : ils restent à qui les avait.
  final Set<String> keptSkins = {};

  /// Avait une partie avant la sortie du jeu : marqué une fois pour toutes dans [keptSkins].
  bool get betaTester => keptSkins.contains('beta');

  /// Premier d'un classement, une fois suffit : « Le numéro un » reste, même dépassé.
  void keepFirstPlace() {
    if (keptSkins.add('char_numeroUn')) _changed();
  }

  /// L'ensemble des bêta-testeurs ne se montre qu'à eux, une fois dessiné.
  bool skinHidden(String name) => name == 'beta' && !(betaSkinsDrawn && betaTester);

  void _keepOldSkins() {
    if (totalChests >= 100) keptSkins.add('hook_bonbon');
    for (final (w, t) in const [TrailSkin.plancton, TrailSkin.flocons, TrailSkin.braises, TrailSkin.etoiles].indexed) {
      final (got, all) = bossStarsOf(w);
      if (got >= all) keptSkins.add('trail_${t.name}');
    }
  }
  void wearTrail(TrailSkin s) {
    if (!trailUnlocked(s)) return;
    _trail = s;
    _changed();
  }

  // --- Skins gagnés à ouvrir : cadenas et pastille rouge ---
  /// Skins gagnés dont le joueur a ouvert le cadenas (« boat_… », « char_… », « rod_… », « hook_… », « trail_… »).
  final Set<String> openedSkins = {};

  /// Skins gagnés encore sous cadenas, sans ceux de départ.
  Set<String> get newSkins => {
        for (final s in BoatSkin.values.skip(1))
          if (!openedSkins.contains('boat_${s.name}') && skinUnlocked(s)) 'boat_${s.name}',
        for (final s in CharSkin.values.skip(2))
          if (!openedSkins.contains('char_${s.name}') && charUnlocked(s)) 'char_${s.name}',
        for (final s in RodSkin.values.skip(1))
          if (!openedSkins.contains('rod_${s.name}') && rodUnlocked(s)) 'rod_${s.name}',
        for (final s in HookSkin.values.skip(1))
          if (!openedSkins.contains('hook_${s.name}') && hookUnlocked(s)) 'hook_${s.name}',
        for (final s in TrailSkin.values.skip(1))
          if (s != TrailSkin.aucune && !openedSkins.contains('trail_${s.name}') && trailUnlocked(s)) 'trail_${s.name}',
      };

  void openSkin(String key) {
    if (openedSkins.add(key)) _changed();
  }

  // --- Boss errant ---
  int wanderersBeaten = 0;

  /// Or de la dernière victoire contre un boss errant, pour l'annoncer.
  double wandererGold = 0;

  /// Un boss errant ramené : en plus de son butin multiplié, 10 % du record d'or détenu dans le monde où on l'a
  /// croisé, et 1 % des perles détenues (jamais moins que 500). Renvoie les perles.
  int beatWanderer() {
    wanderersBeaten++;
    wandererGold = _cappedGold(maxGoldByWorld[world.clamp(0, 3)] / 10);
    _addGold(wandererGold);
    final p = max((500 * ascensionScaleMult).round(), pearls ~/ 100);
    pearls += p;
    _changed();
    return p;
  }

  // --- Boss Apex (Ascension 7+, lié au monde) ---
  /// Mondes où le mode Boss Apex est actuellement activé.
  final Set<int> apexWorlds = {};
  /// Boss déjà vaincus en mode Apex dans ce cycle (ne réapparaissent plus avant la prochaine ascension).
  final Set<String> apexBossesBeaten = {};
  /// Mondes dont l'étape boss (hors engloutis) a été réussie en une seule ascension.
  /// Reste acquis définitivement pour débloquer le mode Apex dès l'ascension 7.
  final Set<int> apexBossUnlockWorlds = {};

  bool apexActiveIn(int w) => apexWorlds.contains(w);
  bool get apexMode => apexActiveIn(world);

  int apexTotalIn(int w) => bossLadderOf(w).length;
  int apexRemainingIn(int w) => bossLadderOf(w).where((b) => !apexBossesBeaten.contains(b.id)).length;
  int get apexTotal => apexTotalIn(world);
  int get apexRemaining => apexRemainingIn(world);

  /// Les boss déjà vaincus dans le mode où l'on pêche : ceux qui restent sont ceux que la plongée fait venir.
  Set<String> get huntedBeaten => apexMode ? apexBossesBeaten : bossesBeaten;

  /// Progression sur les boss classiques (hors mondes engloutis) d'un monde.
  (int, int) apexClassicProgressIn(int w) {
    final classic = bossLadderOf(w).where((b) => b.minDepth < abyssDepth).toList();
    if (apexBossStepDoneIn(w)) return (classic.length, classic.length);
    return (classic.where((b) => bossesBeaten.contains(b.id)).length, classic.length);
  }

  /// Vrai si tous les boss hors engloutis du monde ont déjà été battus en une ascension
  /// (ou si le bathyscaphe est au moins niveau 1, ce qui exige déjà tous les boss 1–4).
  bool apexBossStepDoneIn(int w) {
    if (bathyscapheStage >= 1 || apexBossUnlockWorlds.contains(w)) return true;
    final classic = bossLadderOf(w).where((b) => b.minDepth < abyssDepth);
    return classic.isNotEmpty && classic.every((b) => bossesBeaten.contains(b.id));
  }

  void _checkApexBossUnlocks() {
    for (var w = 0; w < 4; w++) {
      if (apexBossUnlockWorlds.contains(w)) continue;
      final classic = bossLadderOf(w).where((b) => b.minDepth < abyssDepth);
      if (classic.isNotEmpty && classic.every((b) => bossesBeaten.contains(b.id))) {
        apexBossUnlockWorlds.add(w);
      }
    }
  }

  bool get apexUnlocked => ascensions >= 7 && apexBossStepDoneIn(world);
  bool get canToggleApex => apexMode || apexUnlocked;

  void toggleApex() {
    if (apexWorlds.remove(world)) {
      _changed();
      return;
    }
    if (!apexUnlocked) return;
    apexWorlds.add(world);
    _changed();
  }

  // --- Mascottes (niv. max 25, Éveil en Nacre noire, 2e slot à P15, 3e à P25) ---
  Mascot? activeMascot;
  final List<Mascot> activeMascots = [];
  final Map<Mascot, int> mascotLevels = {};
  int mascotLevel(Mascot m) => mascotLevels[m] ?? 0;

  /// Le niveau d'un compagnon s'il est à bord, sinon 0.
  int activeLevel(Mascot m) => activeMascots.contains(m) ? mascotLevel(m) : 0;

  /// Narval et cachalot : production des lieux du port. Cachalot et Ouroboros : tous les gains de nacre noire.
  double get companionPortMult => 1 + 0.10 * (activeLevel(Mascot.narval) + activeLevel(Mascot.cachalot));
  double get companionNacreMult => 1 + 0.04 * activeLevel(Mascot.cachalot) + 0.20 * activeLevel(Mascot.ouroboros);
  int get maxActiveMascots => ascensions >= 25 ? 3 : (ascensions >= 15 ? 2 : 1);

  double mascotCost(Mascot m) {
    final raw = m.costAt(mascotLevel(m)) * worldCostMult;
    return Upgrade.clampGold(raw);
  }

  int mascotNacre(Mascot m) => m.nacreAt(mascotLevel(m));

  bool buyOrUpgradeMascot(Mascot m) {
    if (ascensions < m.ascensions) return false;
    final lv = mascotLevel(m);
    if (lv >= Mascot.maxLevel) return false;
    final cost = mascotCost(m);
    final nacre = mascotNacre(m);
    if (gold < cost || (nacre > 0 && blackNacre < nacre)) return false;
    gold -= cost;
    blackNacre = max(0, blackNacre - nacre);
    mascotLevels[m] = lv + 1;
    if (!activeMascots.contains(m) && activeMascots.length < maxActiveMascots) {
      activeMascots.add(m);
    }
    activeMascot ??= m;
    _changed();
    return true;
  }

  void selectMascot(Mascot? m) {
    if (m == null) {
      activeMascots.clear();
      activeMascot = null;
      _changed();
      return;
    }
    if (mascotLevel(m) <= 0) return;
    if (activeMascots.contains(m)) {
      activeMascots.remove(m);
    } else {
      if (activeMascots.length >= maxActiveMascots) {
        activeMascots.removeAt(0);
      }
      activeMascots.add(m);
    }
    activeMascot = activeMascots.isEmpty ? null : activeMascots.last;
    _changed();
  }

  // --- Carte du jour et doublon au choix (échoppe) ---

  /// Une carte précise en vente chaque jour (la même toute la journée).
  CardDef? get dailyShopCard {
    final pool = allCards.where((c) => !c.retired && !c.starter && (c.coop == null || cards.contains(c.id)) && (sailorsUnlocked || !c.isSailor) && (c.world == null || worldUnlocked(c.world!)) && ascensions >= c.minAscension && !cardFull(c.id)).toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    if (pool.isEmpty) return null;
    final now = DateTime.now();
    return pool[Random(now.year * 10000 + now.month * 100 + now.day + 7).nextInt(pool.length)];
  }

  static int dailyCardPrice(CardRarity r) => switch (r) {
        CardRarity.depart || CardRarity.commune => 300,
        CardRarity.peuCommune => 500,
        CardRarity.rare => 900,
        CardRarity.epique => 1800,
        CardRarity.legendaire => 4000,
        CardRarity.mythique => 8000,
      };

  String _dailyCardDay = '', _doublonDay = '';
  bool get dailyCardBought => _dailyCardDay == _dayKey(DateTime.now());
  bool get doublonBought => _doublonDay == _dayKey(DateTime.now());
  static const doublonPrice = 600;

  bool buyDailyCard() {
    final c = dailyShopCard;
    if (c == null || dailyCardBought || scales < dailyCardPrice(c.rarity) || !unlocked(Feature.cartes)) return false;
    scales -= dailyCardPrice(c.rarity);
    _dailyCardDay = _dayKey(DateTime.now());
    if (!cards.add(c.id)) {
      cardCopies[c.id] = copiesOf(c.id) + 1;
    } else {
      if (usesSlot(c) && usedSlots < cardSlots) equippedCards.add(c.id);
      if (c.isPower && equippedPower == null) equippedPower = c.id;
    }
    _changed();
    return true;
  }

  /// Cartes qui peuvent recevoir un doublon (possédées, pas au maximum, et pas déjà assez de doublons).
  List<CardDef> get doublonTargets =>
      cards.map(cardById).whereType<CardDef>().where((c) => !c.retired && !cardFull(c.id)).toList();

  /// Doublons qu'il faut encore pour amener la carte au niveau maximum.
  int copiesToMax(String id) {
    final c = cardById(id);
    if (c == null) return 0;
    var n = 0;
    for (var lv = max(1, cardLevel(id)); lv < c.maxLevel; lv++) {
      n += upgradeCopies[min(lv - 1, upgradeCopies.length - 1)];
    }
    return n;
  }

  /// Carte au maximum, ou qui a déjà assez de doublons pour y arriver : plus proposée (idée de Romain).
  bool cardFull(String id) => cards.contains(id) && copiesOf(id) >= copiesToMax(id);
  Set<String> get fullCards => {for (final id in cards) if (cardFull(id)) id};

  bool buyDoublon(String id) {
    final c = cardById(id);
    if (c == null || doublonBought || scales < doublonPrice || !doublonTargets.contains(c)) return false;
    scales -= doublonPrice;
    _doublonDay = _dayKey(DateTime.now());
    cardCopies[id] = copiesOf(id) + 1;
    _changed();
    return true;
  }

  // --- Premier lancer (première plongée de chaque heure) ---

  String _lastDiveHour = '';

  /// Multiplicateur d'or de cette plongée : la première de l'heure profite de « Premier lancer ».
  double takeFirstDiveBonus(double mult) {
    final now = DateTime.now();
    final key = '${_dayKey(now)}-${now.hour}';
    final first = key != _lastDiveHour;
    _lastDiveHour = key;
    return first ? mult : 1;
  }

  /// Reste-t-il des cartes (ou des niveaux de cartes) à gagner, ici ou dans un autre monde ouvert ?
  bool get canDrawMoreCards {
    final full = fullCards;
    return _cardWorlds.any((w) => drawCards(Random(0), cards, 1, levels: cardLevels, sailors: sailorsUnlocked, world: w, ascensions: ascensions, full: full).isNotEmpty);
  }

  /// Les marins sortent dans les tirages à partir du niveau 15 (le port).
  bool get sailorsUnlocked => unlocked(Feature.port);

  int get cardPackPrice => packPrice(CardPack.surprise);

  /// Paquets achetés de chaque sorte (pour les statistiques).
  final Map<CardPack, int> packsBought = {};

  /// Rareté minimale garantie des prochains tirages achetés (index de CardRarity), dans l'ordre.
  final List<int> packMins = [];

  /// Seuil à partir duquel les paquets de cartes et les appâts sont majorés d'un % du surplus d'écailles.
  static const int packScaleThreshold = 10000;

  /// Arrondit un prix en écailles vers le haut sur un chiffre rond (ex. 18 530 → 19 000, 35 842 921 → 36 000 000).
  static int roundNiceScalePrice(num raw) {
    if (!raw.isFinite || raw <= 0) return 0;
    if (raw >= Upgrade.maxSafeInt) return Upgrade.maxSafeInt;
    final v = raw.ceil();
    if (v < 1000) return v;
    if (v < 1000000) return ((v + 999) ~/ 1000) * 1000;
    if (v < 1000000000) return ((v + 999999) ~/ 1000000) * 1000000;
    return ((v + 999999999) ~/ 1000000000) * 1000000000;
  }

  /// Prix de base jusqu'à 10 000 écailles, puis + un pourcentage du surplus arrondi au chiffre rond.
  int packPrice(CardPack p) {
    final held = _priceScales;
    final excess = held > packScaleThreshold ? held - packScaleThreshold : 0;
    if (excess <= 0) return p.basePrice;
    final pct = switch (p) {
      CardPack.surprise => 0.02,
      CardPack.marins => 0.03,
      CardPack.rare => 0.04,
      CardPack.epique => 0.06,
      CardPack.legendaire => 0.12,
    };
    return roundNiceScalePrice(p.basePrice + excess * pct);
  }

  /// Réduction sur l'achat groupé de paquets : ×10 (-10 %).
  static double packBulkDiscount(int n) => n >= 10 ? 0.90 : 1.0;

  int packBundlePrice(CardPack p, int n) {
    if (n <= 1) return packPrice(p);
    final pct = n >= 10 ? 90 : 100;
    return roundNiceScalePrice(packPrice(p) * (n * pct / 100));
  }

  /// Prix d'un appât : base jusqu'à 10 000 écailles, puis +1 % du surplus arrondi au chiffre rond.
  int baitPrice(Bait b) {
    final held = _priceScales;
    final excess = held > packScaleThreshold ? held - packScaleThreshold : 0;
    if (excess <= 0) return b.price;
    return roundNiceScalePrice(b.price + excess * 0.01);
  }

  bool buyCardPack([CardPack p = CardPack.surprise, bool charge = true, int? priceOverride]) {
    final price = priceOverride ?? packPrice(p);
    if ((charge && scales < price) || !unlocked(Feature.cartes) || !canDrawMoreCards) return false;
    if (charge) scales -= price;
    packsBought[p] = (packsBought[p] ?? 0) + 1;
    cardPacksBought++;
    bonusCardPicks++;
    var min = p == CardPack.marins ? -1 : (p.atLeast?.index ?? 0);
    // Pity : après [pityPacks] paquets sans légendaire, le suivant en garantit une.
    if (p != CardPack.marins) {
      packPity++;
      if (packPity >= pityPacks) {
        min = CardRarity.legendaire.index;
        packPity = 0;
      }
    }
    // Ce paquet s'ouvre tout de suite : sa garantie passe devant les tirages en attente.
    packMins.insert(0, min);
    _changed();
    return true;
  }

  /// « Tirer le reste au hasard » après un achat en lot : achète jusqu'à [n] paquets et les ouvre, une carte au
  /// hasard par paquet. [pending] : le premier est déjà payé et attend son choix.
  /// Applique la réduction de lot et rembourse le prorata s'il n'y a plus de carte à gagner.
  ({Map<String, int> got, Set<String> fresh, int scales, int pearls, int forgeShards, int forgeTokens}) buyCardPacks(CardPack p, int n, Random rng, {bool pending = false, int? budgetOverride}) {
    final got = <String, int>{};
    final owned = {...cards};
    var bonus = 0;
    final pearlsBefore = pearls;
    final shardsBefore = forgeShards, tokensBefore = forgeTokens;
    final toBuy = pending ? max(0, n - 1) : n;
    final bundlePrice = budgetOverride ?? (toBuy > 0 ? packBundlePrice(p, toBuy) : 0);
    final useBundle = toBuy > 0 && unlocked(Feature.cartes) && canDrawMoreCards && (budgetOverride != null || toBuy > 1) && scales >= bundlePrice;
    var openedNew = 0;
    if (useBundle) scales -= bundlePrice;
    _batching = true;
    for (var i = 0; i < n && !nextPickIsStarter; i++) {
      if (pending && i == 0) {
        // Le premier paquet est déjà payé et prêt.
      } else if (useBundle) {
        if (!buyCardPack(p, false)) break;
        openedNew++;
      } else {
        if (!buyCardPack(p)) break;
        openedNew++;
      }
      final choices = drawCardChoice(rng);
      final card = choices.isEmpty ? null : choices[rng.nextInt(choices.length)];
      final before = scales;
      pickCard(card, rng);
      bonus += scales - before;
      if (card != null) got[card.id] = (got[card.id] ?? 0) + (lastPickBonusCopy ? 2 : 1);
    }
    if (useBundle && openedNew < toBuy) {
      scales += (bundlePrice * (toBuy - openedNew) / toBuy).round();
    }
    _batching = false;
    _changed();
    final tokensGain = forgeTokens - tokensBefore;
    final shardsGain = tokensGain * 10 + (forgeShards - shardsBefore);
    return (
      got: got,
      fresh: got.keys.toSet().difference(owned),
      scales: bonus,
      pearls: pearls - pearlsBefore,
      forgeShards: shardsGain,
      forgeTokens: tokensGain,
    );
  }

  /// Paquets achetés depuis la dernière légendaire (paquets de marins exclus).
  int packPity = 0;
  static const pityPacks = 10;

  /// Paquets restants avant la légendaire garantie (1 = le prochain).
  int get packsBeforePity => pityPacks - packPity;

  // --- Boss de zone ---

  final Set<String> bossesBeaten = {};

  /// Le crabe géant n'a encore jamais été battu, dans aucun cycle.
  bool get crabUnbeaten =>
      !bossesBeaten.contains(Species.firstCrabId) && !trophyBosses.contains(Species.firstCrabId) && !bestiary.containsKey(Species.firstCrabId);

  /// Le grondement a été entendu et le crabe attend toujours : il est plus près de la surface.
  bool get crabHunted => rumbleSeen && crabUnbeaten;

  /// Le grondement du fond ne se montre qu'une fois, à un joueur de niveau 2 qui n'a ni battu le crabe ni fait d'ascension.
  bool get needsRumble => level >= 2 && ascensions == 0 && world == 0 && crabUnbeaten && !rumbleSeen;
  /// Le tuto « Bestiaire puis carte des boss », une fois le crabe battu. Une partie qui a déjà ascensionné ou battu
  /// plusieurs boss connaît la carte : rien ne notait encore qu'elle l'avait ouverte.
  bool get bossMapTourDue =>
      !seenFeatures.contains('carteBoss') &&
      ascensions == 0 &&
      world == 0 &&
      !crabUnbeaten &&
      everBeatenBosses.length <= 2 &&
      unlocked(Feature.bestiaire);
  void markBossMapSeen() {
    if (seenFeatures.add('carteBoss')) _changed();
  }

  bool get rumbleSeen => seenFeatures.contains('grondement');
  void markRumble() {
    if (seenFeatures.add('grondement')) _changed();
  }
  String _leviathanDay = '';

  bool get leviathanAvailable => _leviathanDay != _dayKey(DateTime.now());

  static const apexBossPearls = 25;

  /// Étoiles des boss rencontrés, une par bit de [BossStar] : gardées à l'ascension.
  final Map<String, int> bossStars = {};

  bool hasBossStar(String id, BossStar s) => (bossStars[id] ?? 0) & s.bit != 0;

  /// Étoiles gagnées et possibles dans un monde.
  /// [sunken] : seulement les boss engloutis, ou seulement les autres (null : tous).
  (int, int) bossStarsOf(int w, {bool? sunken}) {
    final all = bossLadderOf(w).where((b) => sunken == null || (b.minDepth >= abyssDepth) == sunken).toList();
    return (all.fold(0, (n, b) => n + BossStar.values.where((s) => hasBossStar(b.id, s)).length), all.length * 3);
  }

  /// Note un combat de boss et paie les nouvelles étoiles. Renvoie celles qui sont nouvelles.
  List<BossStar> recordBossFight(BossResult r) {
    final had = bossStars[r.id] ?? 0;
    final won = [for (final s in BossStar.values) if (r.stars & s.bit & ~had != 0) s];
    bossStars[r.id] = had | r.stars;
    if (r.won) crew.noteBossWin(r.id, apex: r.apex);
    pearls += won.fold(0, (n, s) => n + s.pearls);
    _changed();
    return won;
  }

  /// Bulles de boss d'affilée sous Épique : au bout de [bubblePityMax], la suivante est au moins Épique.
  int bubblePity = 0;

  /// Nombre de bulles obtenues par rareté (indexé sur [bubbleTiers]).
  final List<int> bubbleCounts = List.filled(bubbleTiers.length, 0);
  int get totalBubbles => bubbleCounts.fold(0, (a, b) => a + b);

  void noteBubble(int tier) {
    bubblePity = tier >= bubbleEpic ? 0 : bubblePity + 1;
    if (tier >= 0 && tier < bubbleCounts.length) bubbleCounts[tier]++;
    _countAbyss(tier);
    _changed();
  }

  /// Bulles abyssales obtenues (classement), comptées depuis le format 35.
  int abyssBubbles = 0;

  void _countAbyss(int bubble) {
    if (bubble == bubbleTiers.length - 1) abyssBubbles++;
  }

  /// Le serveur en connaît davantage (bulle d'avant le classement, ancienne partie reprise) : on garde son compte.
  void keepAbyss(int known) {
    if (known <= abyssBubbles) return;
    abyssBubbles = known;
    final i = bubbleTiers.length - 1;
    if (bubbleCounts[i] < known) bubbleCounts[i] = known;
    _changed();
  }

  /// Prises les plus rares faites depuis le format 35 (clés des « premiers », lib/state/firsts.dart).
  final Set<String> rareCatches = {};

  /// Un boss ramené : chaque mode (normal / Apex) a sa propre liste par ascension.
  /// La première victoire du mode donne un tirage de carte. Renvoie true si c'est la première.
  /// [apex] : pour le combat d'un ami, son mode à lui et non le mien.
  bool beatBoss(String id, {bool? apex}) {
    if (id == 'boss_leviathan') _leviathanDay = _dayKey(DateTime.now());
    final isApex = apex ?? apexMode;
    final first = isApex ? apexBossesBeaten.add(id) : bossesBeaten.add(id);
    bossWins++;
    if (first) bonusCardPicks++;
    final firstApex = isApex && first;
    if (firstApex) {
      trophyApexBosses.add(id);
      // Retenu à part : l'ascension vide la liste, le Souverain reste gagné.
      skinCounts['apexCycle'] = max(skinCounts['apexCycle'] ?? 0, _apexThisCycle);
    }
    final bp = constellationBonuses.bossPearls + (firstApex ? apexBossPearls : 0);
    if (bp > 0) pearls += _boostPearls(activeCurses.contains(Curse.sansFilet) ? bp * 1.5 : bp);
    _checkBathyBossSteps();
    _checkApexBossUnlocks();
    _changed();
    return first;
  }

  /// La mouette baladeuse lâche une bouteille.
  /// S'y ajoute une part de la meilleure plongée du cycle dans ce monde.
  List<ChestReward> gullReward() {
    final loot = stats.cards.seagullLoot;
    final r = openChests([(ChestTier.bouteille, 25 + level * 4.0)], null, loot).single;
    final g = _cappedGold(_bestGold * gullShare * loot), s = _capped(_bestScales * gullShare * loot);
    _addGold(g);
    scales += s;
    _changed();
    return [ChestReward(r.tier, r.gold + g, r.scales + s, r.card)];
  }

  // --- Succès, collections et série de connexion ---

  int totalCatches = 0, totalChests = 0, bossWins = 0;
  final Set<String> achClaimed = {};
  final Set<String> zoneCollections = {};

  /// Série de connexion : jour atteint (sans limite), plus haut jour ramassé et dernier jour vu.
  int streakDay = 0, streakBest = 0;
  String _streakLast = '';

  num achValue(AchMetric m) => switch (m) {
        AchMetric.prises => totalCatches,
        AchMetric.profondeur => [for (var w = 0; w < 4; w++) reachOf(w)].reduce(max),
        AchMetric.especes => bestiary.keys.where((k) => !speciesById(k).boss).length,
        AchMetric.variantes => bestiary.values.fold<int>(0, (a, e) => a + e.variants.length),
        AchMetric.boss => bossWins,
        AchMetric.or => totalGoldEarned,
        AchMetric.combo => bestCombo,
        AchMetric.coffres => totalChests,
        AchMetric.niveau => max(max(level, bestAscensionLevel), ascensions > 0 ? Player.ascensionLevel : 0),
        AchMetric.ascensions => ascensions,
        AchMetric.cartes => cards.length,
        AchMetric.taille => biggestFishCm,
        AchMetric.especesSurface => completionSpecies(sunken: false).where((s) => bestiary.containsKey(s.id)).length,
        AchMetric.especesEnglouties => completionSpecies(sunken: true).where((s) => bestiary.containsKey(s.id)).length,
        AchMetric.variantesMer => _variantsFound(completionSpecies(world: 0, sunken: false)),
        AchMetric.variantesPrehistoire => _variantsFound(completionSpecies(world: 1, sunken: false)),
        AchMetric.variantesVolcan => _variantsFound(completionSpecies(world: 2, sunken: false)),
        AchMetric.variantesAstral => _variantsFound(completionSpecies(world: 3, sunken: false)),
        AchMetric.variantesToutes => _variantsFound(completionSpecies()),
        AchMetric.port => town.places.values.fold<int>(0, (n, t) => n + t.total),
        AchMetric.bathyscaphe => bathyscapheStage,
        AchMetric.compagnons => mascotLevels.values.where((l) => l >= Mascot.maxLevel).length,
        AchMetric.bossTous => everBeatenBosses.where((id) => id != skeletonId).length,
        AchMetric.bossApex => everBeatenApexBosses.where((id) => id != skeletonId).length,
        AchMetric.maitrise => completionSpecies().where((s) => masteryStars(s, bestiary[s.id]?.count ?? 0) >= masteryStepsOf(s).length).length,
        AchMetric.mutations => completionSpecies().fold<int>(
            0, (n, s) => n + Mutation.values.skip(1).where((m) => bestiary[s.id]?.mutations.contains(m.name) ?? false).length),
        AchMetric.etoilesBoss => [for (var w = 0; w < 4; w++) bossStarsOf(w).$1].fold<int>(0, (a, b) => a + b),
        AchMetric.defis => Oath.values.fold<int>(0, (n, o) => n + oathMasteryOf(o)),
        AchMetric.aquarium => aquariumLevels.fold<int>(0, (n, l) => n + l),
        AchMetric.monuments => Monument.values.fold<int>(0, (n, m) => n + monumentLevel(m)),
        AchMetric.constellations => constellationStars,
        AchMetric.combatsBoss => bossWins,
        AchMetric.comboParfait => bestCombo,
        AchMetric.niveauGivre => bestLevelEver,
        AchMetric.sardines => bestiary['sardine']?.count ?? 0,
        AchMetric.poissonsCoop => skinCounts['coopPoissons'] ?? 0,
        AchMetric.serieQuotidienne => max(streakDay, streakBest),
        AchMetric.bredouilles => skinCounts['bredouilles'] ?? 0,
        AchMetric.nuits => skinCounts['nuits'] ?? 0,
        AchMetric.apexAscension => max(skinCounts['apexCycle'] ?? 0, _apexThisCycle),
        AchMetric.toutLeReste => achClaimed.where((id) => id != lastAchievement.id).length,
      };

  int _variantsFound(List<Species> species) => species.fold(
      0, (n, s) => n + Variant.values.skip(1).where((v) => bestiary[s.id]?.variants.contains(v.name) ?? false).length);

  bool achDone(Achievement a) => achValue(a.metric) >= a.goal;
  int get claimableAchievements => achievements.where((a) => achDone(a) && !achClaimed.contains(a.id)).length;

  /// Ce que paie un succès maintenant : ses montants, ou sa part des records si c'est plus.
  (int, int) achReward(Achievement a) => (
        _capped(max(a.scales.toDouble(), max(maxScalesHeld, scales) * a.share / 100)),
        _capped(max(a.pearls.toDouble(), max(maxPearlsHeld, pearls) * a.share / 100)),
      );

  void claimAchievement(Achievement a) {
    if (!achDone(a) || achClaimed.contains(a.id)) return;
    final (s, p) = achReward(a);
    achClaimed.add(a.id);
    scales = _safeSum(scales, s);
    pearls = _safeSum(pearls, p);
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
      allSpecies.where((s) => !s.boss && s.world == z.world && Zone.at(s.minDepth, s.world) == z).toList();

  /// Collection complète : toutes les espèces de la région découvertes ET touchées dans le bestiaire (plus de silhouette).
  bool zoneCollectionDone(Zone z) => speciesOfZone(z).every((s) => bestiary[s.id]?.claimed ?? false);
  bool zoneCollectionClaimable(Zone z) => zoneCollectionDone(z) && !zoneCollections.contains(z.name);
  int get claimableCollections => Zone.values.where(zoneCollectionClaimable).length;

  /// Écailles d'une collection de région (en plus d'un tirage de carte).
  int zoneCollectionScales(Zone z) => _capped(max(80.0 * (z.index + 1), max(maxScalesHeld, scales) * zoneScaleShare));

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
    final yesterday = _dayKey(DateTime(now.year, now.month, now.day - 1));
    if (_streakLast.isEmpty) {
      streakDay = 1;
    } else if (_streakLast == yesterday) {
      streakDay++;
    } else {
      streakDay = max(1, streakDay - 1);
    }
    _streakLast = today;
    return streakDay;
  }

  /// Une série revenue au jour 1 après le jour 7, avant la série sans fin : il lui manque 7 jours.
  /// La partie ne garde pas la date de début : seule une très grosse partie (500 plongées) dont le petit compteur
  /// est reparti à partir du 24/12 est reconnue, pour ne pas offrir 7 jours à un joueur vraiment au jour 3.
  static bool _streakLooped(int day, String last, int dives) {
    final d = last.split('-').map(int.tryParse).toList();
    if (day < 1 || dives < 500 || d.length != 3 || d.contains(null)) return false;
    final since = DateTime.utc(d[0]!, d[1]!, d[2]!).difference(DateTime.utc(2026, 12, 24)).inDays;
    return since >= 0 && since <= 7 && day <= since + 1;
  }

  /// Le cadeau d'un jour de la série, tel que ce joueur le recevrait.
  StreakGift streakGift(int day) => StreakGift.forDay(day, milestones: day > streakBest);

  /// La carte dont le cadeau donne un exemplaire, ou null. Fixée par le jour, pour l'annoncer avant.
  CardDef? streakDuplicate(int day) {
    final targets = doublonTargets;
    return targets.isEmpty ? null : targets[(day * 31) % targets.length];
  }

  /// Gains chiffrés d'un jour de la série, tels qu'ils seraient donnés maintenant.
  Map<String, num> streakGains(int day) {
    final g = streakGift(day);
    var scalesGain = streakScales(g);
    var pearlsGain = (g.pearls * ascensionScaleMult).round();
    // Un autre appât est en place : son prix en écailles.
    if (g.bait > 0 && bait != null && bait != roadBait) scalesGain += roadBait.price * g.bait;
    // Carte impossible à tirer ou à doubler : remplacée.
    if (g.pack != null && !(unlocked(Feature.cartes) && canDrawMoreCards)) scalesGain += g.pack! > 4 ? 500 : 150;
    if (g.duplicate && streakDuplicate(day) == null) pearlsGain += (30 * ascensionScaleMult).round();
    final gold = streakGold(g);
    return {
      if (gold > 0) 'coin': gold,
      if (scalesGain > 0) 'scale': scalesGain,
      if (pearlsGain > 0) 'pearl': pearlsGain,
      if (g.nacre && maxBlackNacreHeld > 0) 'black_nacre': max(2, nacreRecord() ~/ 20),
    };
  }

  /// Donne la récompense du jour de la série.
  void claimStreak(int day) {
    final g = streakGift(day);
    final gains = streakGains(day);
    final copy = g.duplicate ? streakDuplicate(day) : null;
    if (g.bait > 0 && (bait == null || bait == roadBait)) {
      bait = roadBait;
      baitDives += g.bait;
    }
    if (g.pack != null && unlocked(Feature.cartes) && canDrawMoreCards) {
      bonusCardPicks++;
      while (packMins.length < pendingCardPicks - 1) {
        packMins.add(0);
      }
      // Plus de mythique à gagner : une légendaire.
      var min = g.pack!;
      if (min == CardRarity.mythique.index &&
          !drawCards(Random(0), cards, 1, levels: cardLevels, world: world, ascensions: ascensions, full: fullCards, atLeast: CardRarity.mythique)
              .any((c) => c.rarity == CardRarity.mythique)) {
        min = CardRarity.legendaire.index;
      }
      packMins.add(min);
    }
    if (copy != null) cardCopies[copy.id] = copiesOf(copy.id) + 1;
    streakBest = max(streakBest, day);
    _gain(gains);
  }

  // --- Le port ---

  late final Town town = Town(this);

  // --- Équipage ---
  late final CrewSave crew = CrewSave(this);
  late final CoopSave coop = CoopSave(this);

  /// Repères de lecture des discussions (synchronisés avec la sauvegarde cloud entre appareils).
  int chatRead = 0;
  final Map<String, int> dmRead = {};

  void setChatRead(int id, {String? from}) {
    if (from == null) {
      if (id <= chatRead) return;
      chatRead = id;
    } else {
      if (id <= (dmRead[from] ?? 0)) return;
      dmRead[from] = id;
    }
    _changed();
  }

  // --- La flotte (idle) ---

  final Map<BoatType, Boat> fleet = {};

  bool boatUnlocked(BoatType b) => b.ascensions > 0 ? ascensions >= b.ascensions : (level >= b.level || ascensions > 0);

  /// Régions où un bateau peut aller : atteintes en plongée et pas plus loin que ce qu'il permet.
  List<Zone> boatZones(BoatType b) {
    final maxIdx = b.maxZone.index;
    final out = <Zone>[];
    final maxWorld = constellationBonuses.interWorldFleet ? playableWorlds : 1;
    for (var w = 0; w < maxWorld; w++) {
      if (w > 0 && !worldUnlocked(w)) continue;
      final zones = Zone.of(w);
      final depth = reachOf(w);
      for (var i = 0; i < zones.length; i++) {
        if (i <= maxIdx && (zones[i].top <= depth || i == 0)) out.add(zones[i]);
      }
    }
    return out;
  }

  double boatCost(BoatType b) => Upgrade.clampGold(b.price * worldCostMult.toDouble());

  bool canBuyBoat(BoatType b) => boatUnlocked(b) && !fleet.containsKey(b) && gold >= boatCost(b);

  void buyBoat(BoatType b, [DateTime? now]) {
    if (!canBuyBoat(b)) return;
    gold -= boatCost(b);
    fleet[b] = Boat(b, boatZones(b).last, (now ?? DateTime.now()).millisecondsSinceEpoch);
    _changed();
  }

  /// Valeur de la carte du marin [id] s'il est sur ce bateau (0 sinon).
  /// Son métier l'augmente : +5 % par niveau.
  double _crewV(Boat b, String id) =>
      b.sailor == id ? (cardById(id)?.vAt(cardLevel(id)) ?? 0) * (1 + jobBonus * (town.jobLevel(id) - 1)) : 0;
  double _crewW(Boat b, String id) => b.sailor == id ? (cardById(id)?.wAt(cardLevel(id)) ?? 0) : 0;

  /// Marins au travail, sur un bateau ou dans un lieu du port, avec leur niveau : ceux qui aident en plongée.
  Map<String, int> get crewOnBoard => {
        for (final b in fleet.values)
          if (b.sailor != null && cards.contains(b.sailor)) b.sailor!: cardLevel(b.sailor!),
        for (final t in town.places.values)
          for (final id in t.posts.whereType<String>())
            if (cards.contains(id)) id: cardLevel(id),
      };

  /// Valeur la plus forte d'un marin embarqué n'importe où (bosco, chef de quai…).
  double _fleetV(String id) => fleet.values.fold<double>(0, (a, b) => max(a, _crewV(b, id)));

  double boatHoldHours(Boat b) => b.type.holdHoursAt(b.level(BoatUpgrade.cale));

  /// Contenu d'une cale pleine, en heures de pêche au rythme de base (le cuisinier en ajoute).
  double boatLoad(Boat b) => b.type.loadAt(b.level(BoatUpgrade.cale)) * (1 + _crewV(b, 'marin_cuisinier') / 100);

  /// Heures de pêche au rythme de base déjà dans la cale.
  double boatWork(Boat b, [DateTime? now]) => boatHours(b, now) / boatHoldHours(b) * boatLoad(b);
  /// Poissons par heure de travail (voir [boatWork]).
  double boatFishPerHour(Boat b) =>
      fleetFishPerHour *
      (1 + 0.4 * b.level(BoatUpgrade.filet)) *
      (1 + _crewV(b, 'marin_mousse') / 100) *
      (1 + _fleetV('marin_bosco') / 100);

  /// Bonus du capitaine sur tout ce que ramène son bateau.
  double _captain(Boat b) => 1 + _crewV(b, 'marin_capitaine') / 100;

  /// Marins possédés, et ceux qui ne sont sur aucun autre bateau.
  List<String> get ownedSailors => cards.where((id) => cardById(id)?.isSailor ?? false).toList();
  List<String> freeSailors(Boat b) =>
      ownedSailors.where((id) => town.postOf(id) == null && !fleet.values.any((o) => o != b && o.sailor == id)).toList();
  bool sailorBusy(String id) => town.postOf(id) != null || fleet.values.any((b) => b.sailor == id);

  void setSailor(Boat b, String? id) {
    if (id != null && !freeSailors(b).contains(id)) return;
    collectBoat(b, save: false);
    b.sailor = id;
    _changed();
  }

  /// Heures écoulées depuis la dernière récolte (plafonnées à la cale). Une horloge qui recule repart de zéro.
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

  /// Au moins un poisson dans la cale : il y a quelque chose à récolter.
  bool boatReady(Boat b) => !b.away() && boatWork(b) * boatFishPerHour(b) >= 1;

  double boatFill(Boat b, [DateTime? now]) => b.away(now) ? 0 : boatHours(b, now) / boatHoldHours(b);

  double boatUpgradeCost(Boat b, BoatUpgrade u) => Upgrade.clampGold(u.costAt(b.type, b.level(u)) * worldCostMult.toDouble());
  int boatUpgradePearls(Boat b, BoatUpgrade u) => u.pearlsFor(b.level(u));

  /// Coffre de nacre + Phare d'or : multiplicateur des perles gagnées.
  double get pearlGainMult {
    final phare = monumentLevel(Monument.phareOr);
    final phareMult = phare <= 0 ? 1.0 : 1.15 + 0.05 * (phare - 1);
    return (1 + BoatUpgrade.nacrePearlPct / 100 * fleetLevel(BoatUpgrade.nacre)) *
        phareMult *
        (1 + constellationBonuses.pearlPct / 100) *
        (activeMascots.contains(Mascot.pieuvre) ? 1 + 0.10 * mascotLevel(Mascot.pieuvre) : 1.0);
  }

  /// Arrondi au hasard : 1,3 perle donne 1 perle, ou 2 une fois sur trois.
  int _boostPearls(num n, [Random? rng]) {
    final x = n * pearlGainMult;
    final base = x.floor();
    return base + ((rng ?? Random()).nextDouble() < x - base ? 1 : 0);
  }

  /// Coffre de nacre d'un bateau : la récolte ou l'excursion est doublée ?
  bool _nacreRoll(Boat b, Random rng) => rng.nextDouble() * 100 < BoatUpgrade.nacreDouble(b.level(BoatUpgrade.nacre));
  bool canUpgradeBoat(Boat b, BoatUpgrade u) =>
      b.level(u) < BoatUpgrade.maxLevel && gold >= boatUpgradeCost(b, u) && pearls >= boatUpgradePearls(b, u);

  /// Somme des niveaux d'une amélioration sur toute la flotte (bonus de plongée).
  int fleetLevel(BoatUpgrade u) => fleet.values.fold(0, (a, b) => a + b.level(u));

  void upgradeBoat(Boat b, BoatUpgrade u) {
    if (!canUpgradeBoat(b, u)) return;
    // On vide la cale d'abord : la nouvelle vitesse compte à partir de maintenant.
    gold -= boatUpgradeCost(b, u); // L'or du monde où l'on est (Romain : les deux ors servent au port).
    pearls -= boatUpgradePearls(b, u);
    collectBoat(b, save: false);
    b.levels[u] = b.level(u) + 1;
    _changed();
  }

  /// La région où pêche un bateau : celle qui paie le plus par poisson parmi celles qu'il atteint (le joueur ne la
  /// choisit plus). Seules les espèces du bestiaire se pêchent : une région où l'on n'en connaît aucune est écartée.
  Zone boatZone(Boat b) {
    final zones = boatZones(b.type);
    var best = zones.first;
    var most = 0.0;
    for (final z in zones) {
      var gold = 0.0, weight = 0.0;
      for (final s in speciesOfZone(z)) {
        if (!bestiary.containsKey(s.id)) continue;
        final w = _fleetWeight(b, s);
        gold += w * ownGold(s) * goldCurve(s);
        weight += w;
      }
      // À égalité, la plus lointaine.
      if (weight > 0 && gold / weight >= most) {
        most = gold / weight;
        best = z;
      }
    }
    return best;
  }

  /// Chance relative qu'un bateau remonte cette espèce : le sonar et la vigie favorisent les rares.
  double _fleetWeight(Boat b, Species s) =>
      s.rarity.weight *
      (s.rarity.index >= Rarity.rare.index
          ? (1 + 0.5 * b.level(BoatUpgrade.sonar) + (b.type == BoatType.sousMarin ? 0.5 : 0)) * (1 + _crewV(b, 'marin_vigie') / 100)
          : 1);

  /// Pêche d'un bateau depuis la dernière fois, tirée d'un coup. La cale est vidée.
  IdleHaul collectBoat(Boat b, {DateTime? now, Random? rng, bool save = true}) {
    now ??= DateTime.now();
    rng ??= Random();
    final haul = IdleHaul();
    if (b.away(now)) return haul;
    final hours = boatHours(b, now);
    b.since = now.millisecondsSinceEpoch;
    b.zone = boatZone(b);
    // Espèces de la région déjà dans le bestiaire (la flotte ne découvre rien).
    final pool = Player.speciesOfZone(b.zone).where((s) => bestiary.containsKey(s.id)).toList();
    if (pool.isEmpty || hours <= 0) {
      if (save) _changed();
      return haul;
    }
    haul.hours = hours;
    haul.full = hours >= boatHoldHours(b) - 0.01;
    if (b.sailor != null) town._work([b.sailor], hours);
    town.visits[Place.quai] = (town.visits[Place.quai] ?? 0) + 1;
    final work = hours / boatHoldHours(b) * boatLoad(b);
    double w(Species s) => _fleetWeight(b, s);
    final total = pool.fold<double>(0, (a, s) => a + w(s));
    final count = (work * boatFishPerHour(b)).floor();
    town.addCrates(b.zone, count);
    final cap = _captain(b);
    final sell = stats.sellMultiplier *
        fleetValueShare *
        ascensionGoldMult *
        (1 + _crewV(b, 'marin_vieux_loup') / 100) *
        (1 + 0.25 * b.level(BoatUpgrade.treuil)) *
        (1 + constellationBonuses.fleetPct / 100) *
        (1 + constellationBonuses.goldPct / 100) *
        (monumentLevel(Monument.grandQuai) <= 0 ? 1.0 : 1.25 + 0.08 * (monumentLevel(Monument.grandQuai) - 1)) *
        cap;
    final daily = dailyActive ? Player.dailySpecies(now).id : null;
    final dailyMult = b.sailor == 'marin_mareyeur' ? _crewV(b, 'marin_mareyeur') : 1.0;
    Species pickOne() {
      var r = rng!.nextDouble() * total;
      for (final s in pool) {
        r -= w(s);
        if (r <= 0) return s;
      }
      return pool.last;
    }

    for (var i = 0; i < count; i++) {
      final pick = pickOne();
      haul.fish[pick.id] = (haul.fish[pick.id] ?? 0) + 1;
      haul.gold += ownGold(pick) * goldCurve(pick) * sell * (0.6 + 0.8 * rng.nextDouble()) * (pick.id == daily ? dailyMult : 1);
      haul.scales += Catch.scalesByRarity[pick.rarity.index] * 0.5;
      haul.xp += pick.xp * 0.1;
      // Le sous-marin ramène parfois une variante (argentée ou dorée).
      if (b.type == BoatType.sousMarin && rng.nextDouble() < 0.01) {
        final v = rng.nextDouble() < 0.8 ? Variant.argente : Variant.dore;
        final e = bestiary[pick.id];
        if (e != null && e.variants.add(v.name)) haul.newVariants.add('${pick.name} ${v.label.toLowerCase()}');
        haul.gold += (variantValue(pick, v) - ownGold(pick)) * goldCurve(pick) * sell;
      }
    }
    // Tirages par heure de travail : coffres (plongeur), gros poissons (harponneur), perles (mouettes).
    final whole = work.floor();
    for (var h = 0; h < whole; h++) {
      if (rng.nextDouble() < _crewV(b, 'marin_plongeur') / 100) {
        haul.chests++;
        haul.gold += 150 * (1 + b.type.index) * ascensionGoldMult * cap;
        haul.scales += 25 * (1 + b.type.index);
        if (rng.nextDouble() < stats.cards.chestCardChance && canDrawMoreCards) haul.cards++;
      }
      if (rng.nextDouble() < _crewV(b, 'marin_harponneur') / 100) {
        final big = pickOne();
        haul.bigFish++;
        haul.gold += big.value * sell * 10;
      }
      if (rng.nextDouble() < _crewV(b, 'marin_dresseur') / 100) {
        haul.pearls += (1 + rng.nextInt(3)) * (1 + b.type.index);
      }
    }
    haul.scales *= (1 + _crewV(b, 'marin_contrebandier') / 100) * (1 + 0.25 * b.level(BoatUpgrade.vivier)) * cap;
    haul.xp *= (1 + _crewV(b, 'marin_apprentie') / 100) * cap;
    haul.pearls = _boostPearls(haul.pearls, rng);
    if (_nacreRoll(b, rng)) {
      haul.doubled = true;
      haul.gold *= 2;
      haul.scales *= 2;
      haul.pearls *= 2;
    }
    _addGold(_cappedGold(haul.gold));
    scales += (haul.scales * ascensionScaleMult).round();
    xp += (haul.xp * ascensionGoldMult * crew.xpMult).round();
    pearls += haul.pearls;
    bonusCardPicks += haul.cards;
    if (save) _changed();
    return haul;
  }

  /// Vide toutes les cales (au retour dans le jeu ou depuis le port). Le chef de quai ajoute son bonus.
  IdleHaul collectFleet([DateTime? now]) {
    final all = IdleHaul();
    for (final b in fleet.values) {
      all.add(collectBoat(b, now: now, save: false));
    }
    final chef = _fleetV('marin_chef_quai') / 100;
    if (chef > 0 && !all.isEmpty) {
      final g = all.gold * chef, sc = all.scales * chef, x = all.xp * chef;
      _addGold(_cappedGold(g));
      scales += (sc * ascensionScaleMult).round();
      xp += (x * ascensionGoldMult * crew.xpMult).round();
      all.gold += g;
      all.scales += sc;
      all.xp += x;
    }
    _changed();
    return all;
  }

  /// Pastilles rouges déjà vues sur l'accueil (échoppe, ascension, cartes) : elles ne reviennent pas au redémarrage.
  final Map<String, String> seenDots = {};

  void seeDot(String button, String state) {
    seenDots[button] = state;
    _changed();
  }

  bool get anyHoldFull => fleet.values.any((b) => !b.away() && boatFill(b) >= 1);
  bool get anyExcursionBack => fleet.values.any((b) => b.excursion != null && !b.away());

  /// Durée réelle d'une excursion pour ce bateau (bonus timonier et moteur divisés par 2, plancher 20 %).
  double excursionHours(Boat b, Excursion e) {
    final crewMult = (1 - _crewV(b, 'marin_timonier') / 100).clamp(0.35, 1.0);
    final motorMult = (1 - 0.03 * b.level(BoatUpgrade.moteur)).clamp(0.35, 1.0);
    return e.hours * (crewMult * motorMult).clamp(0.20, 1.0);
  }

  /// Part de nacre noir ramenée en excursion : Bathyscaphe-Mère par défaut (1/100 du record max pour 2 h, mini 1),
  /// ou tous les bateaux une fois la clé de voûte du Port débloquée.
  int excursionNacrePreview(Boat b, Excursion e) {
    final isBathy = b.type == BoatType.bathyscapheMere;
    if (!isBathy && !constellationBonuses.allBoatsNacre) return 0;
    final ratio = isBathy ? 1.0 : ((b.type.index + 1) / BoatType.values.length) * 0.7;
    final nMult = 1.0 + constellationBonuses.nacrePct / 100;
    final raw = nacreRecord(nacreExcursionPart) * 0.01 * (e.hours / 2.0) * ratio * nMult;
    return max(1, raw.round());
  }

  /// Chance (0 à 1) de tirer une carte en excursion.
  double excursionCardChanceOf(Boat b, Excursion e) {
    final base = excursionCardChance[b.type]![e.index];
    final c = base + (base > 0 ? _crewW(b, 'marin_vigie') + 2 * b.level(BoatUpgrade.radio) : 0);
    return (c / 100).clamp(0.0, 1.0);
  }

  /// Répartition des raretés de la carte d'excursion (commune → légendaire), en %, avec les marins.
  List<double> excursionRarity(Boat b) {
    final r = [...excursionCardRarity[b.type]!];
    r[1] += _crewV(b, 'marin_matelot');
    r[2] += _crewV(b, 'marin_second');
    r[3] += _crewV(b, 'marin_cartographe');
    r[4] += _crewV(b, 'marin_amiral');
    final j = _crewV(b, 'marin_joueur');
    for (var i = 1; i < 5; i++) {
      r[i] += j;
    }
    // Ce qui est gagné sur les raretés est pris sur les communes (puis peu communes).
    final over = r.fold<double>(0, (a, x) => a + x) - 100;
    r[0] -= over;
    if (r[0] < 0) {
      r[1] += r[0];
      r[0] = 0;
    }
    return r;
  }

  /// Butin prévu d'une excursion (pour l'écran Excursions).
  /// Rapporte toujours au moins +50 % d'or et d'écailles de plus que de laisser le bateau au port.
  ExcursionLoot excursionPreview(Boat b, Excursion e) {
    final tier = b.type.index + 1;
    final cap = _captain(b);
    final baseGold = (b.type.price * 0.02 * e.hours * ascensionGoldMult * (1 + _crewV(b, 'marin_epaves') / 100) * (1 + 0.25 * b.level(BoatUpgrade.treuil)) * cap).round();
    final baseScales = ((30 + 10 * tier) * e.hours * ascensionScaleMult * (1 + 0.08 * b.level(BoatUpgrade.filet)) * (1 + 0.25 * b.level(BoatUpgrade.vivier)) * cap).round();

    // Estimation de ce que ce bateau rapporterait en restant au port pendant la même durée.
    final zone = boatZone(b);
    final pool = Player.speciesOfZone(zone).where((s) => bestiary.containsKey(s.id)).toList();
    var portGold = 0.0;
    var portScales = 0.0;
    if (pool.isNotEmpty) {
      final work = e.hours / boatHoldHours(b) * boatLoad(b);
      final count = work * boatFishPerHour(b);
      final totalW = pool.fold<double>(0, (a, s) => a + _fleetWeight(b, s));
      final avgFishGold = pool.fold<double>(0, (a, s) => a + ownGold(s) * goldCurve(s) * _fleetWeight(b, s)) / max(1e-9, totalW);
      final avgScales = pool.fold<double>(0, (a, s) => a + Catch.scalesByRarity[s.rarity.index] * 0.5 * _fleetWeight(b, s)) / max(1e-9, totalW);
      final sell = stats.sellMultiplier *
          fleetValueShare *
          ascensionGoldMult *
          (1 + _crewV(b, 'marin_vieux_loup') / 100) *
          (1 + 0.25 * b.level(BoatUpgrade.treuil)) *
          (1 + constellationBonuses.fleetPct / 100) *
          (1 + constellationBonuses.goldPct / 100) *
          (monumentLevel(Monument.grandQuai) <= 0 ? 1.0 : 1.25 + 0.08 * (monumentLevel(Monument.grandQuai) - 1)) *
          cap;
      portGold = count * avgFishGold * sell;
      portScales = count * avgScales;
    }

    return ExcursionLoot(
      gold: max(baseGold, (portGold * 1.50).round()),
      scales: max(baseScales, (portScales * 1.50).round()),
      pearls: ((e == Excursion.courte ? 3 : (e == Excursion.longue ? 12 : 30)) *
              tier *
              ascensionScaleMult *
              (1 + _crewV(b, 'marin_perliere') / 100) *
              (1 + 0.08 * b.level(BoatUpgrade.cale)) *
              cap)
          .round(),
      blackNacre: excursionNacrePreview(b, e),
      card: null,
    );
  }

  /// Envoie un bateau en excursion : il ne pêche pas, mais ramène un butin rare au retour.
  void startExcursion(Boat b, Excursion e, [DateTime? now]) {
    if (b.away(now) || b.excursion != null) return;
    collectBoat(b, now: now, save: false);
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    b.excursion = e;
    b.excursionEnd = t + (excursionHours(b, e) * 3600000).round();
    _changed();
  }

  /// Butin d'une excursion revenue. La carte n'est jamais garantie : elle dépend du bateau et de l'équipage.
  ExcursionLoot? claimExcursion(Boat b, {DateTime? now, Random? rng}) {
    final e = b.excursion;
    if (e == null || b.away(now)) return null;
    rng ??= Random();
    final p = excursionPreview(b, e);
    CardRarity? card;
    if (unlocked(Feature.cartes) && canDrawMoreCards && rng.nextDouble() < excursionCardChanceOf(b, e)) {
      final split = excursionRarity(b);
      var r = rng.nextDouble() * 100;
      var idx = 0;
      for (var i = 0; i < split.length; i++) {
        r -= split[i];
        if (r <= 0) {
          idx = i;
          break;
        }
      }
      card = CardRarity.values[CardRarity.commune.index + idx];
    }
    final k = _nacreRoll(b, rng) ? 2 : 1;
    final loot = ExcursionLoot(
        gold: p.gold * k,
        scales: p.scales * k,
        pearls: _boostPearls(p.pearls, rng) * k,
        blackNacre: p.blackNacre * k,
        card: card,
        doubled: k == 2);
    _addGold(loot.gold);
    scales += loot.scales;
    pearls += loot.pearls;
    blackNacre += loot.blackNacre;
    if (card != null) {
      bonusCardPicks++;
      while (packMins.length < pendingCardPicks - 1) {
        packMins.add(0);
      }
      packMins.add(card.index);
    }
    // La pêche reprend au retour du bateau, pas pendant le voyage.
    b.since = min((now ?? DateTime.now()).millisecondsSinceEpoch, max(b.since, b.excursionEnd));
    b.excursion = null;
    b.excursionEnd = 0;
    town.visits[Place.phare] = (town.visits[Place.phare] ?? 0) + 1;
    _changed();
    return loot;
  }

  // --- Sauvegarde ---

  Timer? _saveTimer;
  bool _batching = false;
  Future<void> _saveQueue = Future.value();

  void _changed() {
    if (blackNacre < 0) blackNacre = 0;
    _syncExchangerRecords();
    _cachedStats = null;
    // Une longue série de changements (tout ouvrir) n'est signalée et enregistrée qu'à la fin.
    if (_batching) return;
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 150), () {
      _saveTimer = null;
      save();
    });
  }

  /// Écrit tout de suite si une sauvegarde était en attente (ex. passage en arrière-plan).
  Future<void> flushSave() {
    if (_saveTimer != null) {
      _saveTimer!.cancel();
      _saveTimer = null;
      return save();
    }
    return _saveQueue;
  }

  /// La dernière écriture a échoué (mémoire du téléphone pleine…) : l'accueil prévient et on réessaie.
  bool saveFailing = false;

  Future<void> save() {
    final payload = jsonEncode(_toJson());
    _saveQueue = _saveQueue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(_key, payload);
      if (!ok) throw StateError('écriture refusée');
      if (saveFailing) {
        saveFailing = false;
        notifyListeners();
      }
    }).catchError((_) {
      if (!saveFailing) {
        saveFailing = true;
        notifyListeners();
      }
      _saveTimer ??= Timer(const Duration(seconds: 10), () {
        _saveTimer = null;
        save();
      });
    });
    return _saveQueue;
  }

  /// La partie entière, pour les sauvegardes en ligne.
  String exportSave() => jsonEncode(_toJson());

  /// Remplace la partie par une autre sauvegarde. L'ancienne reste en copie de secours.
  Future<bool> importSave(String raw) async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getString(_key);
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      _cachedStats = null;
    } catch (_) {
      if (before != null) {
        try {
          _fromJson(jsonDecode(before) as Map<String, dynamic>);
          _cachedStats = null;
        } catch (_) {}
      }
      return false;
    }
    if (before != null) await prefs.setString(_backupKey, before);
    await prefs.setString(_key, raw);
    notifyListeners();
    return true;
  }

  /// Copies datées (une par jour de jeu, les deux dernières), en plus de la copie de secours.
  static const _dayKeys = ['save_v1_jour_a', 'save_v1_jour_b'];
  static const _dayStampKey = 'save_v1_jour';

  /// Sauvegarde illisible, mise de côté sans jamais être écrasée par une partie neuve.
  static const brokenKey = 'save_v1_illisible';

  /// Sauvegarde en ligne ou Google écartée par le joueur : gardée au cas où il change d'avis.
  static const refusedKey = 'save_google_refusee';

  /// Message à montrer une fois à l'accueil quand la sauvegarde principale était abîmée.
  String? loadProblem;

  bool _tryLoad(String? raw) {
    if (raw == null) return false;
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return;
    if (_tryLoad(raw)) {
      // Sauvegarde lue sans problème : on en garde une copie de secours, et une copie par jour.
      await prefs.setString(_backupKey, raw);
      final today = _dayKey(DateTime.now());
      if (prefs.getString(_dayStampKey) != today) {
        final a = prefs.getString(_dayKeys[0]);
        if (a != null) await prefs.setString(_dayKeys[1], a);
        await prefs.setString(_dayKeys[0], raw);
        await prefs.setString(_dayStampKey, today);
      }
    } else {
      // Sauvegarde abîmée : on la met de côté, puis on essaie les copies, de la plus récente à la plus ancienne.
      await prefs.setString(brokenKey, raw);
      var found = false;
      for (final k in [_backupKey, ..._dayKeys]) {
        if (_tryLoad(prefs.getString(k))) {
          found = true;
          break;
        }
      }
      if (!found) _fromJson(const {});
      loadProblem = found
          ? tr('Ta sauvegarde était abîmée. Une copie récente a été remise en place.', 'Your save was damaged. A recent copy has been restored.')
          : tr('Ta sauvegarde est illisible, et ses copies aussi. Elle a été mise de côté : récupère ta partie avec ton compte, la sauvegarde Google ou une partie exportée (Réglages).', 'Your save can\'t be read, and neither can its copies. It has been set aside: recover your game with your account, the Google save or an exported game (Settings).');
    }
    _cachedStats = null;
    notifyListeners();
  }

  /// La partie en un texte compact, à garder où on veut (note, message…).
  String exportCode() => 'FE1:${base64Url.encode(GZipEncoder().encode(utf8.encode(exportSave())))}';

  /// Remet une partie exportée. Renvoie false si le texte n'est pas une sauvegarde valide.
  Future<bool> importCode(String code) async {
    try {
      final clean = code.replaceAll(RegExp(r'\s'), '');
      if (!clean.startsWith('FE1:')) return false;
      final raw = utf8.decode(GZipDecoder().decodeBytes(base64Url.decode(clean.substring(4))));
      final j = jsonDecode(raw);
      if (j is! Map<String, dynamic> || !j.containsKey('xp') || !j.containsKey('bestiary')) return false;
      return await importSave(raw);
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _toJson() => {
        'bubblePity': bubblePity,
        'bubbleCounts': bubbleCounts,
        'abyssBubbles': abyssBubbles,
        'rareCatches': rareCatches.toList(),
        'seenAt': DateTime.now().millisecondsSinceEpoch,
        'seenDots': seenDots,
        'power2': equippedPower2,
        'baitDives': baitDives,
        'bait2': bait2?.name,
        'bait2Dives': bait2Dives,
        'startDepth': startDepth,
        'aqFish': aquariumFish,
        'aqVar': aquariumVariants,
        'aqMut': aquariumMutations,
        'aqLv': aquariumLevels,
        'aqDecor': aquariumDecor,
        'aqFed': aquariumFedUntil,
        'aqFeedUses': aquariumFeedUses,
        'aqDecorUntil': aquariumDecorUntil,
        'aqDecorUses': aquariumDecorUses,
        'monuments': monuments.map((m) => m.name).toList(),
        'monLv': {for (final e in monumentLevels.entries) e.key.name: e.value},
        'bathy': bathyscapheStage,
        'bathyBossDone': bathyBossStepsDone.toList(),
        'apexBossOk': apexBossUnlockWorlds.toList(),
        'seenBathy': seenBathyscaphe,
        'nacre': blackNacre,
        'rodOc': rodOvercharge,
        'trBoss': trophyBosses.toList(),
        'trApex': trophyApexBosses.toList(),
        'bossStars': bossStars,
        'exDay': _exchangerDay,
        'exBuys': exchangerBuys,
        'exMaxGold': maxGoldByWorld,
        'exMaxScales': maxScalesHeld,
        'cyMaxS': cycleMaxScales,
        'exSold': exchangedGold,
        'exMaxNacre': maxBlackNacreHeld,
        'exMaxPearls': maxPearlsHeld,
        'exHist': exchangerHistory,
        'cNodes': constellationNodes.toList(),
        'cStars': constellationStars,
        'cTree': 2,
        'ascBestLv': bestAscensionLevel,
        'road': roadClaimed.toList(),
        'ascLastStars': lastAscensionStars,
        'curses': activeCurses.map((c) => c.name).toList(),
        'apexWorlds': apexWorlds.toList(),
        'apexBeaten': apexBossesBeaten.toList(),
        'mascot': activeMascot?.name,
        'mascots': activeMascots.map((m) => m.name).toList(),
        'mascotLv': {for (final e in mascotLevels.entries) e.key.name: e.value},
        'lcDepth': lastCycleDepth,
        'lcGold': lastCycleGold,
        'lcBoss': lastCycleBosses,
        'cyGold': cycleGoldEarned,
        'oath': [for (final o in oaths) o.name],
        'oathNext': [for (final o in nextOaths) o.name],
        'voie': voie?.name,
        'voieNext': nextVoie?.name,
        'gauntlet': {for (final e in gauntletBest.entries) '${e.key}': e.value},
        'gauntletApex': {for (final e in gauntletApexBest.entries) '${e.key}': e.value},
        'gauntletV2': {for (final e in gauntletBoardBest.entries) '${e.key}': e.value},
        'playSec': playSeconds,
        'deckNames': deckNames,
        'decks': [for (final d in savedDecks) d.toList()],
        'activeDeck': activeDeck,
        'relics': [for (final r in rodRelics.values) r.toJson()],
        'forgeShards': forgeShards,
        'forgeTokens': forgeTokens,
        'pitStage': pitBestStage,
        'pitDepth': pitBestDepth,
        'comboV2': comboBoardBest,
        'oathRanks': {for (final e in oathRanks.entries) e.key.name: e.value},
        'oathCycles': oathCycles,
        'oathAll': allOathsLevel,
        'oathBest': oathBestLevel,
        'oathOld': {for (final e in oathOld.entries) e.key.name: e.value},
        'oathWins': {for (final e in oathLegacy.entries) e.key.name: e.value},
        'week': {'k': _weeklyKey, 'b': _weeklyBest, 'm': _weeklyMedals, 'g': weeklyGolds},
        'skin': boatSkin.name,
        'perso': charSkin.name,
        'kept': keptSkins.toList(),
        'cent': 1,
        'beta': 1,
        'openSkins': openedSkins.toList(),
        'hook': hookSkin.name,
        'rod': rodSkin.name,
        'sk': skinCounts,
        'trail': _trail.name,
        'wander': wanderersBeaten,
        'cyBestG': cycleBestGold,
        'cyBestS': cycleBestScales,
        'dailyCardDay': _dailyCardDay,
        'doublonDay': _doublonDay,
        'lastDiveHour': _lastDiveHour,
        'gold': gold0,
        'gold2': gold2,
        'gold3': gold3,
        'gold4': gold4,
        'gold5': gold5,
        'xp': xp,
        'dives': dives,
        'scales': scales,
        'cards': cards.toList(),
        'cardPicks': cardPicksDone,
        'seen': seenFeatures.toList(),
        'seenUp': seenUpgrades.toList(),
        'bestDepth': bestDepth,
        'reach': {
          'a': {for (final e in _oldReach.entries) '${e.key}': e.value},
          'c': {for (final e in _oldCycleReach.entries) '${e.key}': e.value},
        },
        'bestDepth2': bestDepth2,
        'bestDepth3': bestDepth3,
        'bestDepth4': bestDepth4,
        'cycleBestDepth': {for (final e in cycleBestDepth.entries) '${e.key}': e.value},
        'wanted': wanted,
        'wantedByWorld': {for (final e in wantedByWorld.entries) '${e.key}': e.value},
        'rec': {'g': totalGoldEarned, 'mg': maxGoldHeld, 'd': bestDiveGold, 'c': bestCombo, 'f': biggestFishCm, 'fi': biggestFishId},
        'bait': bait?.name,
        'packs': cardPacksBought,
        'packsBy': {for (final e in packsBought.entries) e.key.name: e.value},
        'packMins': packMins,
        'pity': packPity,
        'ascBoss': ascensionBossBonus,
        'econV2': true,
        'bonusPicks': bonusCardPicks,
        'aside': cardsAside,
        'asideDup': dupesAside,
        'bosses': bossesBeaten.toList(),
        'cardLv': cardLevels,
        'power': equippedPower,
        'equipped': equippedCards.toList(),
        'equippedKept': _equippedKept.toList(),
        'cardsOff': disabledCards.toList(),
        'deferDraws': deferCardDraws,
        'copies': cardCopies,
        'pearls': pearls,
        'pearlsV2': true,
        'ascensions': ascensions,
        'ascPick': ascensionPickPending,
        'edgeTuto': tensionTutoSeen,
        'invertTuto': invertTutoSeen,
        'bossTuto': bossTutoSeen,
        'salvoTuto': harpoonTutoSeen,
        'brakeTuto': brakeTutoSeen,
        'hullHint': hullHintSeen,
        'starTuto': starTutoSeen,
        'predTuto': predatorTutoSeen,
        'bossTutos': bossTutosSeen.toList(),
        'leviathan': _leviathanDay,
        'town': town.toJson(),
        'crew': crew.toJson(),
        'coop': coop.toJson(),
        'chatRead': chatRead,
        if (dmRead.isNotEmpty) 'dmRead': dmRead,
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
          'sb': streakBest,
          'sl': _streakLast,
          'sf': true,
          'cp': carnetStep,
        },
        'defis': {
          'd': _challengeDay,
          'l': [
            for (final c in challenges) {'k': c.kind.name, 'g': c.goal, 'r': c.reward, 's': c.speciesId, 'pe': c.pearls}
          ],
          'p': challengeProgress,
          'c': challengeClaimed,
          'b': challengeBonusClaimed,
        },
        'upgrades': {for (final e in upgrades.entries) e.key.name: e.value},
        'upgrades2': {for (final e in upgrades2.entries) e.key.name: e.value},
        'upgrades3': {for (final e in upgrades3.entries) e.key.name: e.value},
        'upgrades4': {for (final e in upgrades4.entries) e.key.name: e.value},
        'upgrades5': {for (final e in upgrades5.entries) e.key.name: e.value},
        'world': world,
        'bestiary': {for (final e in bestiary.entries) e.key: e.value.toJson()},
      };

  static void _readInts(Object? raw, List<int> into) {
    final l = raw is List ? raw : const [];
    for (var i = 0; i < into.length; i++) {
      into[i] = i < l.length ? ((l[i] as num?)?.toInt() ?? 0) : 0;
    }
  }

  static void _readDoubles(Object? raw, List<double> into) {
    final l = raw is List ? raw : const [];
    for (var i = 0; i < into.length; i++) {
      into[i] = i < l.length ? Upgrade.clampGold(((l[i] as num?)?.toDouble() ?? 0)) : 0;
    }
  }

  /// Les champs d'or autorisent les flottants double jusqu'à [Upgrade.maxSafeGold] ; les autres compteurs entiers
  /// (xp, écailles, etc.) restent ramenés à [Upgrade.maxSafeInt] pour éviter qu'un nombre hors limite casse la lecture.
  static const _goldJsonKeys = {'gold', 'gold2', 'gold3', 'gold4', 'gold5', 'exMaxGold', 'exSold', 'cyBestG', 'cyGold', 'g', 'mg', 'd'};

  static Object? _bounded(Object? v, {bool isGold = false}) => switch (v) {
        double() when isGold && v.abs() >= Upgrade.maxSafeGold => v < 0 ? -Upgrade.maxSafeGold : Upgrade.maxSafeGold,
        double() when !isGold && v.abs() >= Upgrade.maxSafeInt => v < 0 ? -Upgrade.maxSafeInt : Upgrade.maxSafeInt,
        final Map<String, dynamic> m => {for (final e in m.entries) e.key: _bounded(e.value, isGold: _goldJsonKeys.contains(e.key))},
        final List<dynamic> l => [for (final x in l) _bounded(x, isGold: isGold)],
        _ => v,
      };

  void _fromJson(Map<String, dynamic> json) {
    final j = _bounded(json)! as Map<String, dynamic>;
    seenDots.clear();
    if (j['seenDots'] case final Map dots) {
      seenDots.addAll({for (final e in dots.entries) '${e.key}': '${e.value}'});
    }
    equippedPower2 = j['power2'] as String?;
    baitDives = j['baitDives'] as int? ?? 1;
    bait2 = Bait.values.where((b) => b.name == j['bait2']).firstOrNull;
    bait2Dives = j['bait2Dives'] as int? ?? 0;
    startDepth = (j['startDepth'] as num?)?.toDouble() ?? 0;
    final aqF = j['aqFish'] as List<dynamic>?;
    final aqV = j['aqVar'] as List<dynamic>?;
    final aqM = j['aqMut'] as List<dynamic>?;
    final aqL = j['aqLv'] as List<dynamic>?;
    for (var i = 0; i < aquariumMaxTanks; i++) {
      aquariumFish[i] = (aqF != null && i < aqF.length) ? aqF[i] as String? : null;
      aquariumVariants[i] = (aqV != null && i < aqV.length) ? aqV[i] as String? : null;
      aquariumMutations[i] = (aqM != null && i < aqM.length) ? aqM[i] as String? : null;
      aquariumLevels[i] = (aqL != null && i < aqL.length) ? (aqL[i] as int? ?? 0) : 0;
    }
    aquariumDecor = j['aqDecor'] as int? ?? 0;
    aquariumFedUntil = j['aqFed'] as int? ?? 0;
    aquariumFeedUses = j['aqFeedUses'] as int? ?? (aquariumFedUntil > DateTime.now().millisecondsSinceEpoch ? 1 : 0);
    aquariumDecorUntil = j['aqDecorUntil'] as int? ?? 0;
    aquariumDecorUses = j['aqDecorUses'] as int? ?? 0;
    monuments
      ..clear()
      ..addAll((j['monuments'] as List<dynamic>? ?? [])
          .map((n) => Monument.values.where((m) => m.name == n).firstOrNull)
          .whereType<Monument>());
    monumentLevels.clear();
    final rawMonLv = j['monLv'] as Map<String, dynamic>?;
    if (rawMonLv != null) {
      rawMonLv.forEach((k, v) {
        final m = Monument.values.where((m) => m.name == k).firstOrNull;
        if (m != null && v is num) {
          monumentLevels[m] = v.toInt();
          if (v > 0) monuments.add(m);
        }
      });
    } else {
      for (final m in monuments) {
        monumentLevels[m] = 1;
      }
    }
    bathyscapheStage = (j['bathy'] as int? ?? 0).clamp(0, bathyscapheMinAsc.length);
    bathyBossStepsDone
      ..clear()
      ..addAll((j['bathyBossDone'] as List<dynamic>? ?? []).whereType<num>().map((e) => e.toInt()).where((e) => e >= 0 && e < bathyscapheMinAsc.length));
    apexBossUnlockWorlds
      ..clear()
      ..addAll((j['apexBossOk'] as List<dynamic>? ?? []).whereType<num>().map((e) => e.toInt()).where((e) => e >= 0 && e < 4));
    seenBathyscaphe = j['seenBathy'] as bool? ?? false;
    blackNacre = max(0, j['nacre'] as int? ?? 0);
    final rawOc = j['rodOc'] as List<dynamic>?;
    for (var i = 0; i < 4; i++) {
      rodOvercharge[i] = (rawOc != null && i < rawOc.length) ? ((rawOc[i] as num?)?.toInt() ?? 0).clamp(0, 10) : 0;
    }
    trophyBosses
      ..clear()
      ..addAll((j['trBoss'] as List<dynamic>? ?? []).whereType<String>());
    trophyApexBosses
      ..clear()
      ..addAll((j['trApex'] as List<dynamic>? ?? []).whereType<String>());
    bossStars.clear();
    (j['bossStars'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (v is num) bossStars[k] = v.toInt() & 7;
    });
    _exchangerDay = j['exDay'] as String? ?? '';
    exchangerBuys = j['exBuys'] as int? ?? 0;
    final rawExGold = j['exMaxGold'] as List<dynamic>?;
    for (var i = 0; i < 4; i++) {
      final saved = (rawExGold != null && i < rawExGold.length) ? Upgrade.clampGold((rawExGold[i] as num?)?.toDouble() ?? 0) : 0.0;
      final wallet = switch (i) { 1 => gold2, 2 => gold3, 3 => gold4, _ => gold0 };
      maxGoldByWorld[i] = max(saved, wallet);
    }
    maxScalesHeld = max(j['exMaxScales'] as int? ?? 0, scales);
    cycleMaxScales = max(j['cyMaxS'] as int? ?? 0, scales);
    _readDoubles(j['exSold'], exchangedGold);
    _readDoubles(j['cyBestG'], cycleBestGold);
    _readInts(j['cyBestS'], cycleBestScales);
    cycleGoldEarned = Upgrade.clampGold((j['cyGold'] as num?)?.toDouble() ?? 0);
    bubblePity = j['bubblePity'] as int? ?? 0;
    abyssBubbles = j['abyssBubbles'] as int? ?? 0;
    final rawBubbles = j['bubbleCounts'] as List<dynamic>?;
    for (var i = 0; i < bubbleCounts.length; i++) {
      bubbleCounts[i] = (rawBubbles != null && i < rawBubbles.length && rawBubbles[i] is num) ? (rawBubbles[i] as num).toInt() : 0;
    }
    final abyssIdx = bubbleTiers.length - 1;
    if (bubbleCounts[abyssIdx] < abyssBubbles) bubbleCounts[abyssIdx] = abyssBubbles;
    rareCatches
      ..clear()
      ..addAll((j['rareCatches'] as List<dynamic>? ?? []).whereType<String>());
    maxBlackNacreHeld = max(j['exMaxNacre'] as int? ?? 0, blackNacre);
    maxPearlsHeld = max(j['exMaxPearls'] as int? ?? 0, pearls);
    final rawExHist = j['exHist'] as List<dynamic>?;
    for (var i = 0; i < 4; i++) {
      exchangerHistory[i].clear();
      if (rawExHist != null && i < rawExHist.length && rawExHist[i] is List) {
        for (final v in rawExHist[i] as List) {
          if (v is num && v.isFinite && v > 0) exchangerHistory[i].add(v.toDouble());
        }
      }
      if (exchangerHistory[i].isEmpty && maxGoldByWorld[i] > 0) {
        _pushExchangerPoint(i);
      }
    }
    constellationNodes
      ..clear()
      ..add('core');
    for (final id in (j['cNodes'] as List<dynamic>? ?? [])) {
      if (id is String && constellationNodeById(id) != null) {
        constellationNodes.add(id);
      }
    }
    if ((j['cTree'] as int? ?? 1) < 2) _refundOldBranch();
    lastAscensionStars = j['ascLastStars'] as int? ?? 0;
    roadClaimed
      ..clear()
      ..addAll((j['road'] as List<dynamic>? ?? []).whereType<int>());
    if (j['cStars'] is int) {
      constellationStars = j['cStars'] as int;
      bestAscensionLevel = j['ascBestLv'] as int? ?? 0;
    } else {
      // Anciennes sauvegardes : on estime un record cohérent (3 ★ par ascension passée, max 30).
      constellationStars = min(30, (j['ascensions'] as int? ?? 0) * 3);
      bestAscensionLevel = constellationStars * 10;
    }
    if (ascStarsSpent > ascStarsTotal) {
      constellationNodes
        ..clear()
        ..add('core');
    }
    activeCurses
      ..clear()
      ..addAll((j['curses'] as List<dynamic>? ?? [])
          .map((n) => Curse.values.where((c) => c.name == n).firstOrNull)
          .whereType<Curse>());
    apexWorlds
      ..clear()
      ..addAll((j['apexWorlds'] as List<dynamic>? ?? const []).whereType<int>());
    apexBossesBeaten
      ..clear()
      ..addAll((j['apexBeaten'] as List<dynamic>? ?? const []).whereType<String>());
    activeMascot = Mascot.values.where((m) => m.name == j['mascot']).firstOrNull;
    activeMascots.clear();
    final rawMascots = j['mascots'] as List<dynamic>?;
    if (rawMascots != null) {
      for (final n in rawMascots) {
        final m = Mascot.values.where((m) => m.name == n).firstOrNull;
        if (m != null && !activeMascots.contains(m)) activeMascots.add(m);
      }
    } else if (activeMascot != null) {
      activeMascots.add(activeMascot!);
    }
    mascotLevels.clear();
    (j['mascotLv'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final m = Mascot.values.where((x) => x.name == k).firstOrNull;
      if (m != null) mascotLevels[m] = v as int;
    });
    lastCycleDepth = (j['lcDepth'] as num?)?.toDouble() ?? 0;
    lastCycleGold = Upgrade.clampGold((j['lcGold'] as num?)?.toDouble() ?? 0);
    lastCycleBosses = j['lcBoss'] as int? ?? 0;
    oaths = _readOaths(j['oath']);
    nextOaths = _readOaths(j['oathNext']);
    voie = Voie.values.where((v) => v.name == j['voie']).firstOrNull;
    nextVoie = Voie.values.where((v) => v.name == j['voieNext']).firstOrNull;
    gauntletBest.clear();
    (j['gauntlet'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final w = int.tryParse(k);
      if (w != null && v is num) gauntletBest[w] = v.toInt();
    });
    gauntletApexBest.clear();
    (j['gauntletApex'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final w = int.tryParse(k);
      if (w != null && v is num) gauntletApexBest[w] = v.toInt();
    });
    gauntletBoardBest.clear();
    (j['gauntletV2'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final w = int.tryParse(k);
      if (w != null && v is num) gauntletBoardBest[w] = v.toInt();
    });
    playSeconds = max(0, j['playSec'] as int? ?? 0);
    activeDeck = (j['activeDeck'] as num? ?? 0).toInt().clamp(0, 2);
    final rawDeckNames = j['deckNames'] as List<dynamic>?;
    for (var i = 0; i < 3; i++) {
      final raw = (rawDeckNames != null && i < rawDeckNames.length && rawDeckNames[i] is String) ? (rawDeckNames[i] as String).trim() : '';
      deckNames[i] = raw.length > 16 ? raw.substring(0, 16) : raw;
    }
    rodRelics.clear();
    for (final raw in (j['relics'] as List<dynamic>? ?? const [])) {
      final r = RodRelic.fromJson(raw);
      if (r != null) rodRelics[r.slot] = r;
    }
    forgeShards = (j['forgeShards'] as num? ?? 0).toInt().clamp(0, 9);
    forgeTokens = (j['forgeTokens'] as num? ?? 0).toInt();
    pitBestStage = (j['pitStage'] as num? ?? 0).toInt();
    pitBestDepth = (j['pitDepth'] as num? ?? 0).toInt();
    comboBoardBest = (j['comboV2'] as num?)?.toInt() ?? 0;
    if (startDepthForbidden) startDepth = 0;
    oathLegacy.clear();
    oathRanks.clear();
    oathOld.clear();
    (j['oathRanks'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final o = Oath.byName(k);
      if (o != null) oathRanks[o] = v as int;
    });
    (j['oathWins'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final o = Oath.byName(k);
      if (o != null) oathLegacy[o] = v as int;
    });
    oathCycles = j['oathCycles'] as int? ?? oathLegacy.values.fold<int>(0, (a, b) => a + b);
    // Avant le format 11, le bateau astral se gagnait avec les quatre défis au rang V : qui l'avait le garde.
    // Avant le format 33, les rangs allaient de 100 à 4000 : ils sont replacés sur les nouveaux paliers.
    final old = j['oathOld'] as Map<String, dynamic>?;
    if (old == null) {
      for (final o in oathRanks.keys.toList()) {
        final rank = oathRanks[o]!;
        if (rank <= 0) continue;
        oathOld[o] = rank;
        oathRanks[o] = Oath.rankAt(Oath.oldRankLevel(rank));
      }
    } else {
      old.forEach((k, v) {
        final o = Oath.byName(k);
        if (o != null) oathOld[o] = v as int;
      });
    }
    allOathsLevel = j['oathAll'] as int? ??
        (Oath.values.every((o) => (oathOld[o] ?? 0) >= 5) ? Oath.skinLevel : 0);
    oathBestLevel = max(j['oathBest'] as int? ?? 0, allOathsLevel);
    if (oathOld.values.any((r) => r >= 5)) oathBestLevel = max(oathBestLevel, Oath.skinLevel);
    final week = j['week'] as Map<String, dynamic>?;
    _weeklyKey = week?['k'] as String? ?? '';
    _weeklyBest = week?['b'] as int? ?? 0;
    _weeklyMedals = week?['m'] as int? ?? 0;
    weeklyGolds = week?['g'] as int? ?? 0;
    boatSkin = BoatSkin.values.where((s) => s.name == j['skin']).firstOrNull ?? BoatSkin.classique;
    charSkin = CharSkin.values.where((s) => s.name == j['perso']).firstOrNull ?? CharSkin.marin;
    hookSkin = HookSkin.values.where((s) => s.name == j['hook']).firstOrNull ?? HookSkin.classique;
    // Avant les cannes à choisir, chaque vieux marin avait la sienne : une ancienne partie la garde en main.
    final held = j['rod'] ?? (charSkin == CharSkin.marin ? j['skin'] : j['perso']);
    rodSkin = RodSkin.values.where((s) => s.name == held).firstOrNull ?? RodSkin.classique;
    _trail = TrailSkin.values.where((s) => s.name == j['trail']).firstOrNull ?? TrailSkin.classique;
    wanderersBeaten = j['wander'] as int? ?? 0;
    skinCounts.clear();
    (j['sk'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (v is num) skinCounts[k] = v.toInt();
    });
    _dailyCardDay = j['dailyCardDay'] as String? ?? '';
    _doublonDay = j['doublonDay'] as String? ?? '';
    _lastDiveHour = j['lastDiveHour'] as String? ?? '';
    gold0 = Upgrade.clampGold((j['gold'] as num?)?.toDouble() ?? 0);
    gold2 = Upgrade.clampGold((j['gold2'] as num?)?.toDouble() ?? 0);
    gold3 = Upgrade.clampGold((j['gold3'] as num?)?.toDouble() ?? 0);
    gold4 = Upgrade.clampGold((j['gold4'] as num?)?.toDouble() ?? 0);
    gold5 = Upgrade.clampGold((j['gold5'] as num?)?.toDouble() ?? 0);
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
    bestDepth2 = (j['bestDepth2'] as num?)?.toDouble() ?? 0;
    bestDepth3 = (j['bestDepth3'] as num?)?.toDouble() ?? 0;
    bestDepth4 = (j['bestDepth4'] as num?)?.toDouble() ?? 0;
    cycleBestDepth.clear();
    (j['cycleBestDepth'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final w = int.tryParse(k);
      if (w != null && v is num) cycleBestDepth[w] = v.toDouble();
    });
    // Partie d'avant les 4000 m : tout ce que les records avaient ouvert reste ouvert.
    _oldReach.clear();
    _oldCycleReach.clear();
    final reach = j['reach'] as Map<String, dynamic>?;
    if (reach == null) {
      for (var w = 0; w < 4; w++) {
        if (bestDepthOf(w) > 0) _oldReach[w] = stretchDepth(bestDepthOf(w));
        if (cycleBestDepthOf(w) > 0) _oldCycleReach[w] = stretchDepth(cycleBestDepthOf(w));
      }
      startDepth = const {150: 300.0, 400: 800.0, 600: 1200.0, 1000: 2000.0, 1500: 3000.0}[startDepth.round()] ?? 0;
    } else {
      void read(String key, Map<int, double> into) => (reach[key] as Map<String, dynamic>? ?? {}).forEach((k, v) {
            final w = int.tryParse(k);
            if (w != null && v is num) into[w] = v.toDouble();
          });
      read('a', _oldReach);
      read('c', _oldCycleReach);
    }
    wantedByWorld.clear();
    final rawWanted = j['wantedByWorld'] as Map<String, dynamic>?;
    if (rawWanted != null) {
      rawWanted.forEach((k, v) {
        final wi = int.tryParse(k);
        if (wi != null && v is String && v.isNotEmpty) wantedByWorld[wi] = v;
      });
    } else {
      final legacy = j['wanted'] as String?;
      if (legacy != null && legacy.isNotEmpty) {
        final sp = allSpecies.where((s) => s.id == legacy).firstOrNull;
        if (sp != null) wantedByWorld[sp.world] = legacy;
      }
    }
    final rec = j['rec'] as Map<String, dynamic>?;
    totalGoldEarned = Upgrade.clampGold((rec?['g'] as num?)?.toDouble() ?? 0);
    maxGoldHeld = max(Upgrade.clampGold((rec?['mg'] as num?)?.toDouble() ?? 0), max(max(gold0, gold2), max(gold3, gold4)));
    bestDiveGold = Upgrade.clampGold((rec?['d'] as num?)?.toDouble() ?? 0);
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
    cardsAside = j['aside'] as int? ?? 0;
    dupesAside = j['asideDup'] as int? ?? 0;
    packPity = j['pity'] as int? ?? 0;
    ascensionBossBonus = (j['ascBoss'] as num?)?.toDouble() ?? 0;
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
    // Nouvelle clé : tout le monde voit le tuto des bords électrifiés une fois.
    tensionTutoSeen = j['edgeTuto'] as bool? ?? false;
    invertTutoSeen = j['invertTuto'] as bool? ?? false;
    bossTutoSeen = j['bossTuto'] as bool? ?? false;
    // La rafale (ronds numérotés) remplace le harpon : son explication est nouvelle pour tout le monde.
    harpoonTutoSeen = j['salvoTuto'] as bool? ?? false;
    brakeTutoSeen = j['brakeTuto'] as bool? ?? false;
    hullHintSeen = j['hullHint'] as bool? ?? false;
    starTutoSeen = j['starTuto'] as bool? ?? false;
    predatorTutoSeen = j['predTuto'] as bool? ?? false;
    bossTutosSeen
      ..clear()
      ..addAll((j['bossTutos'] as List<dynamic>? ?? const []).whereType<String>());
    // « Hameçon total » est devenu un pouvoir : ceux qui l'avaient reçoivent « Gros hameçon ».
    if (cards.remove('hamecon_total')) {
      cards.add('gros_hamecon');
      equippedPower ??= 'gros_hamecon';
    }
    if (equippedPower != null && !cards.contains(equippedPower)) equippedPower = null;
    if (equippedPower2 != null && !cards.contains(equippedPower2)) equippedPower2 = null;
    equippedCards
      ..clear()
      ..addAll((j['equipped'] as List<dynamic>? ?? []).cast<String>());
    deferCardDraws = j['deferDraws'] as bool? ?? false;
    disabledCards
      ..clear()
      ..addAll((j['cardsOff'] as List<dynamic>? ?? []).cast<String>());
    // Ancienne sauvegarde (pas encore d'emplacements) : on équipe les meilleures cartes.
    if (j['equipped'] == null) _autoEquip();
    _equippedKept
      ..clear()
      ..addAll((j['equippedKept'] as List<dynamic>? ?? []).cast<String>());
    // Les decks se lisent après les cartes possédées et équipées : lus avant, ils revenaient vides à chaque lancement.
    final rawDecks = j['decks'] as List<dynamic>?;
    for (var i = 0; i < 3; i++) {
      savedDecks[i].clear();
      if (rawDecks != null && i < rawDecks.length && rawDecks[i] is List) {
        savedDecks[i].addAll((rawDecks[i] as List).whereType<String>().where(cards.contains));
      }
    }
    _trimSlots();
    if (savedDecks[activeDeck].isEmpty && equippedCards.isNotEmpty) {
      savedDecks[activeDeck].addAll(equippedCards);
    }
    // Défi « Main légère » commencé avant que la limite ne bloque les emplacements.
    if (oaths.contains(Oath.mainLegere) && usedSlots > cardSlots) _startLightHand();
    final d = j['defis'] as Map<String, dynamic>?;
    if (d != null) {
      try {
        final list = [
          for (final c in d['l'] as List<dynamic>)
            Challenge(ChallengeKind.values.byName(c['k'] as String), c['g'] as int, c['r'] as int, speciesId: c['s'] as String?, pearls: c['pe'] as int? ?? 0)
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
    upgrades2.clear();
    (j['upgrades2'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades2[u.first] = v as int;
    });
    upgrades3.clear();
    (j['upgrades3'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades3[u.first] = v as int;
    });
    upgrades4.clear();
    (j['upgrades4'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades4[u.first] = v as int;
    });
    upgrades5.clear();
    (j['upgrades5'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades5[u.first] = v as int;
    });
    world = j['world'] as int? ?? 0;
    if (world < 0 || (world >= playableWorlds && !(world == pitWorld && pitUnlocked))) world = 0;
    // Éclat inédit passe à l'ascension 40 : retirée à tous ceux qui ne l'ont pas encore atteinte.
    if (ascensions < 40 && cards.remove('eclat_inedit')) {
      equippedCards.remove('eclat_inedit');
      for (final d in savedDecks) {
        d.remove('eclat_inedit');
      }
      cardLevels.remove('eclat_inedit');
      cardCopies.remove('eclat_inedit');
      disabledCards.remove('eclat_inedit');
      if (equippedPower == 'eclat_inedit') equippedPower = null;
      if (equippedPower2 == 'eclat_inedit') equippedPower2 = null;
    }
    // L'hameçon a été retiré : on rembourse ce qu'il a coûté.
    final hook = upgrades.remove(Upgrade.hamecon) ?? 0;
    for (var i = 0; i < hook; i++) {
      gold += Upgrade.hamecon.legacyCostAt(i);
    }
    bestiary.clear();
    (j['bestiary'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (k == skeletonId || allSpecies.any((s) => s.id == k)) {
        bestiary[k] = BestiaryEntry.fromJson(v as Map<String, dynamic>);
      }
    });
    town.fromJson(j['town'] as Map<String, dynamic>?);
    crew.fromJson(j['crew']);
    coop.fromJson(j['coop']);
    final savedChatRead = (j['chatRead'] as num?)?.toInt() ?? 0;
    if (savedChatRead > chatRead) chatRead = savedChatRead;
    if (j['dmRead'] case final Map<String, dynamic> dmMap) {
      dmMap.forEach((k, v) {
        final id = (v as num?)?.toInt() ?? 0;
        if (id > (dmRead[k] ?? 0)) dmRead[k] = id;
      });
    }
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
    // Une partie d'avant le jour 8 : les jours déjà atteints comptent comme ramassés.
    streakBest = ach?['sb'] as int? ?? streakDay;
    _streakLast = ach?['sl'] as String? ?? '';
    // Une seule fois par partie : la marque « sf » part avec la sauvegarde, en ligne aussi.
    if (ach != null && ach['sf'] != true && _streakLooped(streakDay, _streakLast, j['dives'] as int? ?? 0)) {
      streakDay += 7;
      streakBest = max(streakBest, streakDay);
    }
    carnetStep = ach?['cp'] as int? ?? 0;
    history
      ..clear()
      ..addAll([
        for (final h in (j['hist'] as List<dynamic>? ?? []))
          if (h is Map<String, dynamic>) DiveLog.fromJson(h),
      ]);
    goalSeen = j['goalSeen'] as String? ?? '';
    // Requin squelette battu avant d'avoir sa fiche : on la lui rend s'il reste une trace de la prise
    // (record de taille, ou carnet des dernières plongées).
    if (!bestiary.containsKey(skeletonId) &&
        (biggestFishId == skeletonId || history.any((h) => h.fish.any((n) => n == 'Requin squelette' || n == 'Skeleton Shark')))) {
      bestiary[skeletonId] = BestiaryEntry()
        ..count = 1
        ..bestSize = biggestFishId == skeletonId ? biggestFishCm : skeletonBoss.sizeCm;
    }
    // Anciennes sauvegardes : on reprend les records du bestiaire.
    if (j['rec'] == null) {
      for (final e in bestiary.entries) {
        if (e.value.bestSize > biggestFishCm) {
          biggestFishCm = e.value.bestSize;
          biggestFishId = e.key;
        }
      }
    }
    // Migration économie v2 : remplit les trophées permanents et recalcule le bonus de boss
    // avec la nouvelle formule douce (+5 % par boss unique, +0,5 % estimé par cycle répété).
    if (j['econV2'] != true) {
      for (final id in bestiary.keys) {
        if (id != skeletonId && speciesById(id).boss) trophyBosses.add(id);
      }
      trophyBosses.addAll(bossesBeaten);
      trophyApexBosses.addAll(apexBossesBeaten);
      final uniqueBosses = trophyBosses.length;
      final repeatBonus = 0.005 * max(0, ascensions - 1) * min(uniqueBosses, 20);
      ascensionBossBonus = 0.05 * uniqueBosses + repeatBonus;
    }
    // Partie d'avant les étoiles : chaque boss déjà vaincu a la première.
    if (j['bossStars'] == null) {
      for (final id in {...trophyBosses, ...bossesBeaten}) {
        bossStars[id] = BossStar.beaten.bit;
      }
    }
    // Partie d'avant le format 13 : ce qui était gagné aux anciennes conditions le reste.
    keptSkins
      ..clear()
      ..addAll((j['kept'] as List<dynamic>? ?? []).whereType<String>());
    if (j['kept'] == null) _keepOldSkins();
    // Les succès « 100 % » s'ajoutent : qui avait ramassé tous les anciens garde les confettis.
    if (j['cent'] == null && baseAchievements.every((a) => achClaimed.contains(a.id))) keptSkins.add('trail_confettis');
    // Partie commencée avant le format 32, donc avant la sortie : un bêta-testeur. Une partie neuve n'a rien à lire.
    if (j.isNotEmpty && j['beta'] == null) keptSkins.add('beta');
    // Cartes de coop des niveaux déjà réussis, une fois les emplacements connus.
    coop.grantCards();
    // Ancien choix « le marin du bateau » : on garde celui qu'on voyait, s'il est débloqué.
    if (charSkin == CharSkin.marin) {
      final own = CharSkin.values.where((s) => s.boat != null && s.boat == boatSkin).firstOrNull;
      charSkin = own != null && charUnlocked(own) ? own : CharSkin.classique;
    }
    // Partie d'avant le format 19 : les skins déjà gagnés restent ouverts.
    openedSkins
      ..clear()
      ..addAll((j['openSkins'] as List<dynamic>? ?? []).whereType<String>());
    if (j['openSkins'] == null) openedSkins.addAll(newSkins);
    _checkBathyBossSteps();
    _checkApexBossUnlocks();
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
  int pearls = 0, chests = 0, bigFish = 0, cards = 0;

  /// Heures de pêche (la plus longue des cales) et cale pleine.
  double hours = 0;
  bool full = false;

  /// Coffre de nacre : au moins une récolte doublée.
  bool doubled = false;
  final List<String> newVariants = [];

  int get count => fish.values.fold(0, (a, n) => a + n);
  bool get isEmpty => fish.isEmpty;

  void add(IdleHaul o) {
    o.fish.forEach((k, n) => fish[k] = (fish[k] ?? 0) + n);
    gold += o.gold;
    scales += o.scales;
    xp += o.xp;
    pearls += o.pearls;
    doubled |= o.doubled;
    chests += o.chests;
    bigFish += o.bigFish;
    cards += o.cards;
    hours = max(hours, o.hours);
    full = full || o.full;
    newVariants.addAll(o.newVariants);
  }
}

class ExcursionLoot {
  const ExcursionLoot({this.gold = 0, required this.scales, required this.pearls, this.blackNacre = 0, required this.card, this.doubled = false});
  final int gold, scales, pearls, blackNacre;

  /// Coffre de nacre : butin doublé.
  final bool doubled;

  /// Rareté minimale de la carte gagnée (null : pas de carte).
  final CardRarity? card;
}

/// Paquets de cartes de l'échoppe.
enum CardPack {
  surprise(Tr('Paquet surprise', 'Surprise pack'), Tr('Un tirage de carte de plus, tout de suite.', 'One more card draw, right now.'), 400, null),
  rare(Tr('Paquet rare', 'Rare pack'), Tr('Un tirage avec au moins une carte rare ou mieux.', 'A draw with at least one rare or better card.'), 1000, CardRarity.rare),
  epique(Tr('Paquet épique', 'Epic pack'), Tr('Un tirage avec au moins une carte épique ou mieux.', 'A draw with at least one epic or better card.'), 2500, CardRarity.epique),
  legendaire(Tr('Paquet légendaire', 'Legendary pack'), Tr('Un tirage avec au moins une carte légendaire.', 'A draw with at least one legendary card.'), 14000, CardRarity.legendaire),
  marins(Tr('Paquet de marins', 'Sailor pack'), Tr('Un tirage de marins, dont un rare ou mieux.', 'A draw of sailors, including one rare or better.'), 800, null);

  const CardPack(this._label, this._description, this.basePrice, this.atLeast);
  final Tr _label, _description;
  String get label => _label.text;
  String get description => _description.text;
  final int basePrice;
  final CardRarity? atLeast;
}


/// Une plongée de l'historique.
class DiveLog {
  DiveLog({required this.time, required this.depth, required this.gold, required this.fish, this.note = ''});

  final DateTime time;
  final double depth;
  final double gold;

  /// Noms des poissons ramenés.
  final List<String> fish;

  /// Ligne en plus : boss battu, coffre perdu, plongée abandonnée…
  final String note;

  Map<String, dynamic> toJson() => {'t': time.millisecondsSinceEpoch, 'd': depth, 'g': gold, 'f': fish, 'n': note};

  factory DiveLog.fromJson(Map<String, dynamic> j) => DiveLog(
        time: DateTime.fromMillisecondsSinceEpoch(j['t'] as int? ?? 0),
        depth: (j['d'] as num? ?? 0).toDouble(),
        gold: (j['g'] as num? ?? 0).toDouble(),
        fish: (j['f'] as List<dynamic>? ?? []).cast<String>(),
        note: j['n'] as String? ?? '',
      );
}
