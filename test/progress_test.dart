import 'package:fishing_evolved/data/achievements.dart';
import 'dart:convert';
import 'dart:math';

import 'package:fishing_evolved/data/boss_stars.dart';
import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/endgame.dart';
import 'package:fishing_evolved/data/fleet.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/data/zones.dart';
import 'package:fishing_evolved/state/dive_setup.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Joueur au niveau demandé, avec un peu de tout.
Player playerAt(int level) {
  final p = Player();
  while (p.level < level) {
    final (cur, need) = p.levelProgress;
    p.xp += need - cur;
  }
  return p;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('défi Main légère : dix emplacements, même après chargement d\'une partie qui en portait plus', () async {
    final p = Player()..ascensions = 3;
    p.cards.addAll(allCards.where(Player.usesSlot).take(14).map((c) => c.id));
    p.equippedCards.addAll(p.cards);
    p.oaths = {Oath.mainLegere};

    final again = Player();
    expect(await again.importSave(p.exportSave()), isTrue);
    expect(again.cardSlots, Oath.lightHandSlots);
    expect(again.usedSlots, Oath.lightHandSlots);
    final spare = again.cards.firstWhere((id) => !again.isEquipped(id));
    expect(again.toggleEquip(spare), isFalse);

    // Pas d'or contre des écailles tant qu'un défi est en cours.
    again.scales = 1000;
    expect(again.exchangeScalesForGold(100), isFalse);
    expect(again.scales, 1000);

    // Abandonner le défi rend exactement les cartes d'avant, même après un changement et un rechargement.
    again
      ..toggleEquip(again.equippedCards.first)
      ..toggleEquip(spare);
    final later = Player();
    expect(await later.importSave(again.exportSave()), isTrue);
    later.dropOath(Oath.mainLegere);
    expect(later.equippedCards, p.equippedCards);
  });

  test('défi Main légère : commencé à une ascension, les cartes d\'avant reviennent à la suivante', () {
    final p = playerAt(5000)..ascensions = 3;
    p.cards.addAll(allCards.where(Player.usesSlot).take(14).map((c) => c.id));
    // Une carte laissée de côté exprès : elle le reste tant qu'il n'y a pas de place en plus.
    p.equippedCards.addAll(p.cards.skip(1));
    final before = {...p.equippedCards};

    p.toggleNextOath(Oath.mainLegere);
    p.ascend();
    expect(p.usedSlots, Oath.lightHandSlots);

    p.xp = playerAt(5000).xp;
    p.ascend();
    expect(p.equippedCards, containsAll(before));
  });

  test('chaque niveau d\'amélioration vendu a un effet', () {
    for (final u in Upgrade.values) {
      for (var l = 0; l < u.maxLevel; l++) {
        expect(u.effectAt(l + 1), isNot(u.effectAt(l)), reason: '${u.name} niveau ${l + 1}');
      }
    }
  });

  test('échangeur : seulement écailles vers or, et l\'or échangé ne compte pas comme pêché', () {
    final p = playerAt(12)..scales = 1000;
    // Fermé tant que les améliorations de la canne ne sont pas au maximum.
    expect(p.exchangeScalesForGold(400), isFalse);
    for (final u in Upgrade.values) {
      p.upgrades[u] = u.maxLevel;
    }
    final total = p.totalGoldEarned, gain = p.exchangeGain(400);
    expect(p.exchangeScalesForGold(400), isTrue);
    expect(p.scales, 600);
    expect(p.gold, gain);
    expect(p.totalGoldEarned, total);
    expect(p.exchangeScalesForGold(601), isFalse);
    expect(p.exchangeScalesForGold(0), isFalse);
    expect(p.scales, 600);
  });

  test('les quêtes suivent la meilleure plongée du cycle', () {
    final p = playerAt(12)..todayChallenges();
    final small = p.questGold(0);
    p.cycleBestGold[0] = 1000000;
    expect(p.questGold(0), greaterThan(max(small, 100000)));
    p.cycleBestGold[0] = 0;
    expect(p.questGold(0), small);
  });

  test('ascension : les cales comptent dans le cycle qui finit, le défi tenu paie, le suivant commence', () {
    final p = playerAt(Player.ascensionLevel)..gold0 = 50000000;
    p.buyBoat(BoatType.values.first, DateTime.now().subtract(const Duration(hours: 3)));
    p.bestiary['sardine'] = BestiaryEntry(count: 5, claimed: true);
    p.oaths = {Oath.mainsNues};
    p.toggleNextOath(Oath.souffleCourt);
    final scales = p.scales;
    p.ascend();
    expect(p.scales, greaterThan(scales));
    expect(p.gold0, 0);
    expect(p.oathCycles, 1);
    expect(p.lastOathResults, [(Oath.mainsNues, 0, 0)]);
    expect(p.oaths, {Oath.souffleCourt});
    p.dropOath(Oath.souffleCourt);
    expect(p.oaths, isEmpty);
    expect(p.oathCycles, 1);
  });

  test('défis : le niveau atteint donne le rang, plusieurs d\'un coup, et un rang gagné ne se perd pas', () {
    final p = playerAt(5000)..oaths = {Oath.plein};
    p.ascend();
    expect(p.lastOathResults, [(Oath.plein, 0, 3)]);
    expect(p.oathBonus(Oath.plein), 10 + 15 + 25);
    p.xp = playerAt(120).xp;
    p.oaths = {Oath.plein};
    p.ascend();
    expect(p.oathRankOf(Oath.plein), 3);
  });

  test('défis : air réduit et départ à la surface, jeu plus vite, seulement avec le bon défi', () {
    final p = playerAt(30);
    final air = p.prepareDive().diveTime;
    expect(p.prepareDive().gameSpeed, 1);
    p.oaths = {Oath.plein};
    expect(p.prepareDive().gameSpeed, 1.3);
    p.oaths = {Oath.souffleCourt};
    expect(p.prepareDive().diveTime, closeTo(air * 0.7, 1e-6));
    expect(p.availableStartDepths, [0]);
    p.setStartDepth(400);
    expect(p.startDepth, 0);
  });

  test('défis : les quatre à la fois s\'additionnent, et chacun gagne son rang', () async {
    final p = playerAt(300);
    final power = allCards.firstWhere((c) => c.family == CardFamily.pouvoir);
    p.cards.addAll([power.id, ...allCards.where((c) => Player.usesSlot(c) && !c.retired).map((c) => c.id).take(14)]);
    p
      ..equippedPower = power.id
      ..ascensions = 3
      ..equippedCards.addAll(p.cards.where((id) => Player.usesSlot(cardById(id)!)));
    int worn() => p.activeCards.where((id) => Player.usesSlot(cardById(id)!)).length;
    expect(p.prepareDive().cards.powers, isNotEmpty);
    expect(worn(), 14);
    Oath.values.forEach(p.toggleNextOath);
    p.toggleNextOath(Oath.plein);
    expect(p.nextOaths, hasLength(3));
    p.toggleNextOath(Oath.plein);
    p
      ..oaths = p.nextOaths
      ..nextOaths = {Oath.plein, Oath.mainsNues};
    final dive = p.prepareDive();
    expect(dive.cards.powers, isEmpty);
    expect(dive.gameSpeed, 1.3);
    final air = (p..oaths = {Oath.mainLegere}).prepareDive().diveTime;
    p.oaths = Oath.values.toSet();
    expect(dive.diveTime, closeTo(air * 0.7, 1e-6));
    expect(p.availableStartDepths, [0]);

    // La sauvegarde garde les défis en cours et les suivants.
    final again = Player();
    expect(await again.importSave(p.exportSave()), isTrue);
    expect(again.oaths, Oath.values.toSet());
    expect(again.usedSlots, 10);
    expect(again.nextOaths, {Oath.plein, Oath.mainsNues});

    p.ascend();
    expect(p.lastOathResults, [for (final o in p.oathRanks.keys) (o, 0, 1)]);
    expect(p.oathRanks, {for (final o in Oath.values) o: 1});
    expect(p.oathCycles, 1);
    expect(p.oaths, {Oath.plein, Oath.mainsNues});
    expect(p.nextOaths, isEmpty);
    p.dropOath(Oath.plein);
    expect(p.oaths, {Oath.mainsNues});
  });

  test('défis : les réussites d\'avant les rangs restent acquises, y compris sur « Mer agitée »', () async {
    final j = jsonDecode(playerAt(20).exportSave()) as Map<String, dynamic>
      ..remove('oathRanks')
      ..remove('oathCycles')
      ..['oath'] = 'merAgitee'
      ..['oathNext'] = null
      ..['oathWins'] = {'merAgitee': 1, 'souffleCourt': 2};
    final p = Player();
    expect(await p.importSave(jsonEncode(j)), isTrue);
    expect(p.oaths, {Oath.plein});
    expect(p.oathBonus(Oath.plein), 10);
    expect(p.oathBonus(Oath.souffleCourt), 6);
    expect(p.oathCycles, 3);
  });

  test('défis : les rangs des anciens paliers gardent leur bonus', () async {
    final j = jsonDecode(playerAt(20).exportSave()) as Map<String, dynamic>..remove('oathOld');
    j['oathRanks'] = {'plein': 5, 'mainsNues': 3};
    final p = Player();
    expect(await p.importSave(jsonEncode(j)), isTrue);
    expect(p.oathRankOf(Oath.plein), 2);
    expect(p.oathBonus(Oath.plein), Oath.plein.oldBonus(5));
    expect(p.oathRankOf(Oath.mainsNues), 1);
    expect(p.oathBonus(Oath.mainsNues), Oath.mainsNues.oldBonus(3));
    expect(p.skinUnlocked(BoatSkin.volcan), isTrue);
    // Le plafond est celui d'un nouveau joueur.
    expect(p.oathMaxed(Oath.plein), isFalse);
    p.oathRanks[Oath.plein] = 3;
    expect(p.oathBonus(Oath.plein), Oath.plein.bonusAt(Oath.maxRank));
    expect(p.oathMaxed(Oath.plein), isTrue);
  });

  test('plongée de la semaine : chaque médaille n\'est payée qu\'une fois', () {
    final p = playerAt(12)..ascensions = 1;
    expect(p.recordWeekly(weeklyMedalPoints[0]), [0]);
    expect(p.recordWeekly(weeklyMedalPoints[0]), isEmpty);
    expect(p.recordWeekly(weeklyMedalPoints[2] + 1), [1, 2]);
    expect(p.weeklyGolds, 1);
    final scales = p.scales;
    expect(p.recordWeekly(weeklyMedalPoints[2] + 1), isEmpty);
    expect(p.scales, scales);
  });

  test('apparences du bateau : gagnées, jamais portées avant', () {
    final p = Player()..wearSkin(BoatSkin.banquise);
    expect(p.boatSkin, BoatSkin.classique);
    p
      ..oathCycles = 1
      ..wearSkin(BoatSkin.banquise);
    expect(p.boatSkin, BoatSkin.banquise);
    p.oathBestLevel = Oath.skinLevel - 1;
    expect(p.skinUnlocked(BoatSkin.volcan), isFalse);
    p.oathBestLevel = Oath.skinLevel;
    expect(p.skinUnlocked(BoatSkin.volcan), isTrue);
    expect(p.skinUnlocked(BoatSkin.astral), isFalse);
  });

  test('bateau astral : les quatre défis dans la même ascension, et qui l\'avait déjà le garde', () async {
    final p = playerAt(4000)
      ..ascensions = 3
      ..oaths = {Oath.plein, Oath.mainsNues, Oath.mainLegere};
    p.ascend();
    expect(p.skinProgress(BoatSkin.astral), 0);
    p
      ..xp = playerAt(3999).xp
      ..oaths = Oath.values.toSet();
    p.ascend();
    expect(p.skinUnlocked(BoatSkin.astral), isFalse);
    p
      ..xp = playerAt(4000).xp
      ..oaths = Oath.values.toSet();
    p.ascend();
    expect(p.skinUnlocked(BoatSkin.astral), isTrue);
    final again = Player();
    expect(await again.importSave(p.exportSave()), isTrue);
    expect(again.skinUnlocked(BoatSkin.astral), isTrue);

    // Partie d'avant : quatre rangs V gagnés un par un. L'avoir au complet suffit, trois ne suffisent pas.
    final j = jsonDecode(playerAt(20).exportSave()) as Map<String, dynamic>
      ..remove('oathAll')
      ..remove('oathOld');
    for (final (ranks, kept) in [(Oath.values, true), (Oath.values.take(3), false)]) {
      j['oathRanks'] = {for (final o in ranks) o.name: 5};
      expect(await again.importSave(jsonEncode(j)), isTrue);
      expect(again.skinUnlocked(BoatSkin.astral), kept);
    }
  });

  test('conditions durcies : qui avait le skin le garde', () async {
    final old = jsonDecode(playerAt(20).exportSave()) as Map<String, dynamic>..remove('kept');
    (old['ach'] as Map<String, dynamic>)['ch'] = 100;
    final p = Player();
    expect(await p.importSave(jsonEncode(old)), isTrue);
    expect(p.hookUnlocked(HookSkin.bonbon), isTrue);
    expect(p.trailUnlocked(TrailSkin.flocons), isFalse);
    final again = Player();
    expect(await again.importSave(p.exportSave()), isTrue);
    expect(again.hookUnlocked(HookSkin.bonbon), isTrue);

    // Une partie neuve suit les nouvelles conditions.
    final fresh = Player()..totalChests = 100;
    expect(fresh.hookUnlocked(HookSkin.bonbon), isFalse);
  });

  test('marins et nouveaux skins : portés seulement une fois gagnés, gardés dans la partie', () async {
    final p = Player()..wearChar(CharSkin.ado);
    expect(p.charSkin, CharSkin.classique);
    p
      ..bestCombo = 0
      ..aquariumLevels.fillRange(0, 5, 1)
      ..wearSkin(BoatSkin.radeau)
      ..wearChar(CharSkin.classique);
    expect(p.boatSkin, BoatSkin.radeau);
    final again = Player();
    expect(await again.importSave(p.exportSave()), isTrue);
    expect(again.charSkin, CharSkin.classique);
    expect(again.boatSkin, BoatSkin.radeau);
  });

  test('hameçons : gagnés en jouant ou avec leur bateau, jamais portés avant', () {
    final p = Player()..wearHook(HookSkin.pirate);
    expect(p.hookSkin, HookSkin.classique);
    expect(HookSkin.values.where(p.hookUnlocked), [HookSkin.classique]);
    p.oathCycles = 1;
    expect(p.hookUnlocked(HookSkin.banquise), isTrue);
    p.bestDepth3 = 2999.9;
    expect(p.hookUnlocked(HookSkin.abysses), isFalse);
    p.bestDepth3 = 3000;
    expect(p.hookUnlocked(HookSkin.abysses), isTrue);
    for (final b in bossLadderOf(1).take(5)) {
      expect(p.hookUnlocked(HookSkin.prehistorique), isFalse);
      p.bestiary[b.id] = BestiaryEntry(count: 1);
    }
    p.wearHook(HookSkin.prehistorique);
    expect(p.hookSkin, HookSkin.prehistorique);
  });

  test('traînées : gagnées en jouant, jamais portées avant', () {
    final p = Player()..wearTrail(TrailSkin.braises);
    expect(p.trailSkin, TrailSkin.classique);
    expect(TrailSkin.values.where(p.trailUnlocked), [TrailSkin.classique, TrailSkin.aucune]);
    p.biggestFishCm = 1999;
    expect(p.trailUnlocked(TrailSkin.braises), isFalse);
    p.biggestFishCm = 2000;
    p.wearTrail(TrailSkin.braises);
    expect(p.trailSkin, TrailSkin.braises);
    // Condition perdue (elle a durci) : retour aux bulles, sans oublier le choix.
    p.biggestFishCm = 0;
    expect(p.trailSkin, TrailSkin.classique);
    p.biggestFishCm = 2000;
    expect(p.trailSkin, TrailSkin.braises);
    // Les étoiles : tous les boss des quatre mers.
    for (var w = 0; w < 4; w++) {
      for (final b in bossLadderOf(w)) {
        p.bossStars[b.id] = 7;
      }
    }
    expect(p.trailUnlocked(TrailSkin.etoiles), isTrue);
    p.bossStars[bossLadderOf(0).first.id] = 3;
    expect(p.trailUnlocked(TrailSkin.etoiles), isFalse);
    p.achClaimed.addAll(achievements.skip(1).take(65).map((a) => a.id));
    expect(p.trailUnlocked(TrailSkin.confettis), isFalse);
    p.achClaimed.add(achievements.first.id);
    expect(p.trailUnlocked(TrailSkin.confettis), isTrue);
  });

  test('« Tout découvrir » paie autant que les espèces une par une', () {
    Player fresh() => Player()
      ..bestiary['sardine'] = BestiaryEntry(count: 1)
      ..bestiary['thon'] = BestiaryEntry(count: 1);
    final a = fresh(), b = fresh();
    final all = a.claimAllSpecies();
    expect(all, b.claimSpecies('sardine') + b.claimSpecies('thon'));
    expect(a.gold, b.gold);
    expect(a.claimAllSpecies(), 0);
  });

  test('cartes de zone et de famille : elles servent dans les quatre mondes, jusqu\'au fond', () {
    final deep = CardEffects({'maitre_fosse'});
    for (final s in allSpecies.where((s) => !s.boss)) {
      expect(deep.valueFor(s), s.minDepth >= 1200 ? greaterThan(1) : 1, reason: s.id);
    }
    for (final MapEntry(key: card, value: ids) in cardSpecies.entries) {
      expect(ids.map((id) => speciesById(id).world).toSet(), {0, 1, 2, 3}, reason: card);
      expect(ids.every((id) => CardEffects({card}).valueFor(speciesById(id)) > 1), isTrue, reason: card);
    }
  });

  group('sauvegarde', () {
    Future<Player> saved(Map<String, Object> prefs) async {
      SharedPreferences.setMockInitialValues(prefs);
      final p = Player();
      await p.load();
      return p;
    }

    final rich = playerAt(20)
      ..scales = 4321
      ..oathCycles = 1
      ..wearSkin(BoatSkin.banquise)
      ..wearHook(HookSkin.banquise)
      ..ascensions = 40
      ..wearTrail(TrailSkin.eclairs)
      ..seenDots['shop'] = 'vu';
    final good = rich.exportSave();

    test('un nombre écrit hors limite par le navigateur ne rend pas la partie illisible', () async {
      final j = jsonDecode(good) as Map<String, dynamic>;
      final p = await saved({'save_v1': jsonEncode({...j, 'xp': 1.2e19, 'gold': 1e21, 'scales': 4321})});
      expect(p.loadProblem, isNull);
      expect(p.gold, 1e21);
      expect(p.xp, Upgrade.maxSafeInt);
      expect(p.scales, 4321);
    });

    test('relue à l\'identique', () async {
      final p = await saved({'save_v1': good});
      expect(p.level, 20);
      expect(p.scales, 4321);
      expect(p.boatSkin, BoatSkin.banquise);
      expect(p.hookSkin, HookSkin.banquise);
      expect(p.trailSkin, TrailSkin.eclairs);
      expect(p.seenDots['shop'], 'vu');
      expect(p.loadProblem, isNull);
    });

    test('abîmée : la copie de secours revient, l\'original est mis de côté', () async {
      final p = await saved({'save_v1': '{"xp": 12, coupée', 'save_v1_secours': good});
      expect(p.scales, 4321);
      expect(p.loadProblem, isNotNull);
      expect((await SharedPreferences.getInstance()).getString(Player.brokenKey), '{"xp": 12, coupée');
    });

    test('abîmée, secours aussi : la copie du jour prend le relais', () async {
      final p = await saved({'save_v1': 'x', 'save_v1_secours': 'y', 'save_v1_jour_a': good});
      expect(p.scales, 4321);
    });

    test('exportée en texte puis remise ailleurs ; un texte quelconque est refusé', () async {
      final code = rich.exportCode();
      final p = Player()..scales = 7;
      expect(await p.importCode('bonjour'), isFalse);
      expect(await p.importCode(code.substring(0, code.length ~/ 2)), isFalse);
      expect(p.scales, 7);
      // Les retours à la ligne ajoutés par une messagerie ne gênent pas.
      expect(await p.importCode('${code.substring(0, 40)}\n ${code.substring(40)}'), isTrue);
      expect(p.scales, 4321);
      expect(p.level, 20);
    });
  });

  test('une partie d\'avant les 4000 m garde ses régions, ses départs et ses records', () async {
    final p = Player();
    final j = jsonDecode(p.exportSave()) as Map<String, dynamic>
      ..remove('reach')
      ..addAll({'bestDepth': 612.0, 'cycleBestDepth': {'0': 410.0}, 'startDepth': 400.0});
    await p.importSave(jsonEncode(j));
    expect(p.bestDepthOf(0), 612);
    expect(p.reachOf(0), 1224);
    expect(p.worldCycleReach, 820);
    // Relue une deuxième fois, elle ne s'étire pas encore.
    final again = Player();
    await again.importSave(p.exportSave());
    expect(again.reachOf(0), 1224);
    expect(again.worldCycleReach, 820);
    expect(again.bestDepthOf(0), 612);
  });

  test('étoiles de boss : payées une fois, gardées à la sauvegarde, première offerte aux anciennes parties', () async {
    final p = Player();
    final before = p.pearls;
    expect(p.recordBossFight(const BossResult('boss_crabe', won: false, errors: 3, seconds: 9)), isEmpty);
    expect(p.recordBossFight(const BossResult('boss_crabe', won: true, errors: 2, seconds: 9)), [BossStar.beaten, BossStar.fast]);
    expect(p.recordBossFight(const BossResult('boss_crabe', won: true, errors: 0, seconds: 99)), [BossStar.clean]);
    expect(p.recordBossFight(const BossResult('boss_crabe', won: true, errors: 0, seconds: 9)), isEmpty);
    // En Apex, l'étoile de vitesse garde le temps du mode normal.
    final par = bossParOf('boss_helicoprion') + 0.0;
    expect(BossResult('boss_helicoprion', won: true, errors: 1, seconds: par, apex: true).stars & BossStar.fast.bit, isNot(0));
    expect(BossResult('boss_helicoprion', won: true, errors: 1, seconds: par + 1, apex: true).stars & BossStar.fast.bit, 0);
    expect(p.pearls - before, BossStar.values.fold(0, (n, s) => n + s.pearls));
    expect(p.bossStarsOf(0).$1, 3);
    final again = Player();
    await again.importSave(p.exportSave());
    expect(again.bossStars, p.bossStars);

    p.beatBoss('boss_dorade');
    final old = jsonDecode(p.exportSave()) as Map<String, dynamic>..remove('bossStars');
    await again.importSave(jsonEncode(old));
    expect(again.bossStars, {'boss_dorade': BossStar.beaten.bit});
  });

  test('Main dorée : respectée sur tous les mondes ouverts et dans le repli des paquets de marins', () {
    final p = playerAt(5000)
      ..ascensions = 25
      ..world = 0
      ..cards.add('main_doree')
      ..cardLevels['main_doree'] = 3
      ..cardPicksDone = cardMilestones.length;
    // Remplit toutes les cartes rares+ du monde 0 (et globales), en laissant des communes du monde 0
    // et des rares+ du monde 1 disponibles.
    for (final c in allCards) {
      if (c.world == null || c.world == 0) {
        if (c.rarity.index > CardRarity.peuCommune.index && c.id != 'main_doree') {
          p.cards.add(c.id);
          p.cardLevels[c.id] = c.maxLevel;
        }
      }
      if (c.isSailor) {
        p.cards.add(c.id);
        p.cardLevels[c.id] = c.maxLevel;
      }
    }
    p.cardLevels['main_doree'] = cardById('main_doree')!.maxLevel;
    // Vérifie qu'on va chercher les cartes rares+ d'un autre monde ouvert (même en repli d'un paquet de marins).
    p.packMins.add(-1);
    final rng = Random(42);
    final choices = p.drawCardChoice(rng);
    expect(choices, isNotEmpty);
    expect(choices.every((c) => c.rarity.index > CardRarity.peuCommune.index), isTrue);

    // Une fois toutes les rares+ remplies partout, Main dorée niv. 3 propose des peu communes avant les communes.
    for (final c in allCards) {
      if (c.rarity.index > CardRarity.peuCommune.index) {
        p.cards.add(c.id);
        p.cardLevels[c.id] = c.maxLevel;
      }
    }
    final fallbackChoices = p.drawCardChoice(rng);
    expect(fallbackChoices, isNotEmpty);
    expect(fallbackChoices.every((c) => c.rarity == CardRarity.peuCommune), isTrue);
  });

  test('Bathyscaphe : les étapes boss (normal et Apex) restent sauvegardées après ascension et chargement', () async {
    final p = playerAt(5000)..ascensions = 11;
    final classic = [
      for (var m = 0; m < 4; m++) ...bossLadderOf(m).where((b) => b.minDepth < abyssDepth).map((b) => b.id),
    ];
    // Mélange de boss normaux et Apex dans la même ascension.
    for (var i = 0; i < classic.length; i++) {
      p.beatBoss(classic[i], apex: i.isEven);
    }
    expect(p.bathyBossStepsDone, contains(0));
    expect(p.abyssBossProgress(0).$1, p.abyssBossProgress(0).$2);

    // Reste validé après une ascension et une sauvegarde/recharge.
    p.ascend();
    final reloaded = Player();
    expect(await reloaded.importSave(p.exportSave()), isTrue);
    expect(reloaded.bathyBossStepsDone, contains(0));
    expect(reloaded.abyssBossProgress(0).$1, reloaded.abyssBossProgress(0).$2);

    // Une sauvegarde d'avant la persistance contenant déjà les 40 boss valide aussi l'étape au chargement.
    final raw = jsonDecode(p.exportSave()) as Map<String, dynamic>
      ..['bathyBossDone'] = <int>[]
      ..['bosses'] = classic;
    final migrated = Player();
    expect(await migrated.importSave(jsonEncode(raw)), isTrue);
    expect(migrated.bathyBossStepsDone, contains(0));
  });
}
