import 'dart:math';

import 'package:fishing_evolved/data/bubble.dart';
import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/daily.dart';
import 'package:fishing_evolved/data/endgame.dart';
import 'package:fishing_evolved/data/fleet.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/data/variants.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test("Niveau : le calcul gardé en mémoire donne le même résultat que le compte depuis 1", () {
    (int, (int, int)) count(int xp) {
      var lvl = 1, rest = xp;
      while (rest >= Player.xpForLevel(lvl)) {
        rest -= Player.xpForLevel(lvl);
        lvl++;
      }
      return (lvl, (rest, Player.xpForLevel(lvl)));
    }

    final p = Player();
    // L'XP monte, reste sur un seuil exact, puis retombe (ascension, partie importée).
    for (final xp in [0, 11, 12, 13, 5000, 5001, 109517354, 1500000000, 200, 12, 0, 7000]) {
      p.xp = xp;
      expect((p.level, p.levelProgress), count(xp), reason: 'xp $xp');
    }
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  test('chaque profondeur jusqu\'à 450 m a au moins une espèce', () {
    for (var d = 0; d <= 450; d += 5) {
      expect(allSpecies.any((s) => d >= s.minDepth && d <= s.maxDepth), isTrue, reason: '$d m');
    }
  });

  test('les identifiants d\'espèces sont uniques', () {
    expect(allSpecies.map((s) => s.id).toSet().length, allSpecies.length);
  });

  test('les améliorations rendent la plongée meilleure', () {
    final base = DiveStats.fromLevels({});
    final up = DiveStats.fromLevels({for (final u in Upgrade.values) u: 5});
    expect(up.diveTime, greaterThan(base.diveTime));
    expect(up.descentSpeed, greaterThan(base.descentSpeed));
    expect(up.reelZone, lessThan(1));
  });

  test('une prise a une taille et une valeur positives', () {
    final rng = Random(1);
    for (final s in allSpecies) {
      final c = Catch.roll(s, rng, 1);
      expect(c.sizeCm, greaterThan(0));
      expect(c.value, greaterThan(0));
    }
  });

  test('le niveau augmente avec l\'XP', () {
    final p = Player()..xp = 0;
    expect(p.level, 1);
    p.xp = 1000;
    expect(p.level, greaterThan(5));
  });

  test('les variantes restent rares, et la chance les rend plus fréquentes', () {
    int count(double luck) {
      final rng = Random(3);
      var n = 0;
      for (var i = 0; i < 20000; i++) {
        if (Variant.roll(rng, luck) != Variant.normal) n++;
      }
      return n;
    }

    final base = count(1);
    expect(base, lessThan(20000 * 0.1));
    expect(count(3), greaterThan(base * 2));
  });

  test('une variante dorée vaut plus qu\'un poisson normal', () {
    final s = allSpecies.first;
    final normal = Catch.roll(s, Random(5), 1);
    final dore = Catch.roll(s, Random(5), 1, variant: Variant.dore);
    expect(dore.value, greaterThan(normal.value));
    expect(dore.scales, greaterThan(normal.scales));
  });

  test('les identifiants de cartes sont uniques et il y a 3 cartes de départ', () {
    expect(allCards.map((c) => c.id).toSet().length, allCards.length);
    expect(allCards.where((c) => c.starter).length, 3);
  });

  test('un tirage de cartes ne propose ni doublon ni carte possédée', () {
    final rng = Random(7);
    final owned = {'sonar', 'relance'};
    for (var i = 0; i < 200; i++) {
      final draw = drawCards(rng, owned, 4, levels: {'sonar': 5, 'relance': 5});
      expect(draw.map((c) => c.id).toSet().length, draw.length);
      expect(draw.any((c) => owned.contains(c.id)), isFalse);
    }
    final golden = drawCards(rng, {}, 3, noCommons: true);
    expect(golden.any((c) => c.rarity == CardRarity.commune), isFalse);
  });

  test('le premier choix de carte arrive au niveau 3 et propose les cartes de départ', () {
    final p = Player();
    expect(p.pendingCardPicks, 0);
    while (p.level < cardMilestones.first) {
      p.xp += 5;
    }
    expect(p.pendingCardPicks, 1);
    expect(p.drawCardChoice(Random(1)).every((c) => c.starter), isTrue);
  });

  test('les cartes de crochets s\'additionnent', () {
    expect(CardEffects({}).hooks, 1);
    expect(CardEffects({'double_crochet', 'crochet_sup'}).hooks, 3);
  });

  test('les défis du jour sont les mêmes toute la journée et changent le lendemain', () {
    final a = Challenge.forDay(DateTime(2026, 12, 16, 8), {'sardine'}, 50);
    final b = Challenge.forDay(DateTime(2026, 12, 16, 22), {'sardine'}, 50);
    expect(a.map((c) => c.text), b.map((c) => c.text));
    expect(a.length, 3);
    expect(a.map((c) => c.kind).toSet().length, 3);
    for (final c in a) {
      expect(c.text, isNotEmpty);
    }
  });

  test('maîtrise : 5 étoiles pour un poisson, 3 pour un boss', () {
    final fish = allSpecies.firstWhere((s) => !s.boss);
    final boss = allSpecies.firstWhere((s) => s.boss);
    expect(masteryStars(fish, 2), 0);
    expect(masteryStars(fish, 3), 1);
    expect(masteryStars(fish, 50), 5);
    expect(masteryStars(boss, 30), 3);
    expect(masteryMult(fish, 10), closeTo(1.2, 1e-9));
    expect(masteryMult(boss, 30), closeTo(1.2, 1e-9));
    expect(masteryXpMult(boss, 30), closeTo(2, 1e-9));
    expect(masteryMutationMult(fish, 10), closeTo(1.3, 1e-9));
    expect(masteryVariantMult(fish, 49), 1);
    expect(masteryVariantMult(fish, 50), 2);
  });

  test('une carte au niveau maximum ou sans niveaux ne revient plus', () {
    final rng = Random(3);
    for (var i = 0; i < 100; i++) {
      final draw = drawCards(rng, {'poumons_acier', 'sonar'}, 4, levels: {'poumons_acier': 5, 'sonar': 5});
      expect(draw.any((c) => c.id == 'poumons_acier' || c.id == 'sonar' || c.id == 'crochet_sup'), isFalse);
    }
    expect(CardEffects({'poumons_acier'}, {'poumons_acier': 2}).extraDiveTime, 8);
    expect(CardEffects({'double_crochet'}, {'double_crochet': 3}).hooks, 4);
  });

  test('pouvoirs : premier pouvoir équipé, cartes retirées jamais tirées', () {
    final p = Player();
    p.pickCard(cardById('turbo'));
    expect(p.equippedPower, 'turbo');
    p.pickCard(cardById('bouclier'));
    expect(p.equippedPower, 'turbo');
    final turbo = cardById('turbo')!;
    expect(turbo.usesAt(1), greaterThanOrEqualTo(1));
    expect(turbo.usesAt(turbo.maxLevel), greaterThanOrEqualTo(turbo.usesAt(1)));
    expect(p.divePowers.first.$1, 'turbo');
    final rng = Random(5);
    for (var i = 0; i < 200; i++) {
      for (final c in drawCards(rng, {}, 3)) {
        expect(c.retired, isFalse);
      }
    }
  });

  test('doublons + perles améliorent une carte ; ascension', () {
    final p = Player();
    p.pickCard(cardById('lest'));
    p.pickCard(cardById('lest'));
    expect(p.cardLevel('lest'), 1);
    expect(p.copiesOf('lest'), 1);
    expect(p.copiesShown('lest'), (2, 2));
    expect(p.canUpgradeCard('lest'), isFalse);
    p.pearls = p.cardUpgradeCost('lest')!.$2;
    expect(p.canUpgradeCard('lest'), isTrue);
    p.upgradeCard('lest');
    expect(p.cardLevel('lest'), 2);
    expect(p.copiesOf('lest'), 0);
    expect(p.copiesShown('lest'), (0, 3));
    expect(p.copiesToMax('lest'), 12);
    expect(p.pearls, 0);
    void levelUp(Player p) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }

    while (p.level < Player.ascensionLevel) {
      levelUp(p);
    }
    p.gold = 999;
    final gain = p.pearlsForAscension;
    p.ascend();
    expect(p.level, 1);
    expect(p.gold, 0);
    expect(p.pearls, gain);
    expect(p.cards.contains('lest'), isTrue);
    expect(p.nextPickIsStarter, isFalse);
    expect(p.ascensionGoldMult, 1.5);
    expect(p.ascensionScaleMult, 1.25);
    final choices = p.ascensionChoices(Random(1));
    expect(choices, isNotEmpty);
    p.pickAscensionCard(choices.first);
    expect(p.ascensionPickPending, isFalse);
  });

  test('cartes de zone et d\'espèce', () {
    final fx = CardEffects({'sardinier', 'roi_lagon'});
    expect(fx.valueFor(speciesById('sardine')), closeTo(2 * 1.4, 1e-9));
    expect(fx.valueFor(speciesById('thon')), 1);
    expect(allCards.where((c) => !c.retired).length, greaterThanOrEqualTo(45));
  });

  test('ascension : remet à zéro les deux mondes et vide les cales sans créditer or/XP', () {
    final p = Player();
    while (p.level < Player.ascensionLevel) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    p.gold0 = 50000;
    p.gold2 = 75000;
    final boatType = BoatType.values.first;
    final twoHoursAgo = DateTime.now().subtract(const Duration(hours: 2));
    p.buyBoat(boatType, twoHoursAgo);
    expect(p.fleet.containsKey(boatType), isTrue);

    p.ascend();
    expect(p.gold0, 0);
    expect(p.gold2, 0);
    expect(p.xp, 0);
    expect(p.level, 1);
    expect(p.fleet.containsKey(boatType), isTrue);
    expect(p.boatHours(p.fleet[boatType]!), lessThan(0.05));
  });

  test('port monde 2 : achat bateau déduit gold2 et récoltes créditent gold2', () {
    final p = Player();
    while (p.level < 16) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    p.world = 1;
    p.gold0 = 100;
    p.gold2 = 500000;
    p.registerCatch(Catch.roll(speciesById('sardine'), Random(1), 1));
    p.gold0 = 100;
    p.gold2 = 500000;
    final boatType = BoatType.values.first;
    final twoHoursAgo = DateTime.now().subtract(const Duration(hours: 2));

    expect(p.canBuyBoat(boatType), isTrue);
    p.buyBoat(boatType, twoHoursAgo);
    expect(p.gold0, 100);
    expect(p.gold2, 500000 - p.boatCost(boatType));

    final goldBefore = p.gold2;
    final haul = p.collectBoat(p.fleet[boatType]!);
    expect(haul.gold, greaterThan(0));
    expect(p.gold0, 100);
    expect(p.gold2, greaterThan(goldBefore));

    // Récolte flotte en monde 2.
    p.fleet[boatType]!.since = DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
    final beforeFleet = p.gold2;
    final fleetHaul = p.collectFleet();
    expect(fleetHaul.gold, greaterThan(0));
    expect(p.gold0, 100);
    expect(p.gold2, greaterThan(beforeFleet));
  });

  test('buyCardPack met la garantie devant les tirages en attente et starter ne consomme pas packMins', () {
    final p = Player();
    while (p.level < 5) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    p.bonusCardPicks = 2;
    p.scales = 10000;
    expect(p.nextPickIsStarter, isTrue);

    expect(p.buyCardPack(CardPack.epique), isTrue);
    expect(p.packMins.first, CardRarity.epique.index);

    // Le choix de départ ne doit pas consommer la garantie du paquet acheté.
    final starter = allCards.firstWhere((c) => c.starter);
    p.pickCard(starter, Random(1));
    expect(p.packMins.first, CardRarity.epique.index);
  });

  test('canDrawMoreCards tient compte du monde actif', () {
    final p = Player();
    // Possède et maximise toutes les cartes disponibles dans le monde 0 (y compris les cartes communes aux mondes).
    for (final c in allCards.where((c) => !c.retired && (c.world == null || c.world == 0))) {
      p.cards.add(c.id);
      p.cardLevels[c.id] = c.maxLevel;
    }
    p.world = 0;
    expect(p.canDrawMoreCards, isFalse);
    p.world = 1;
    expect(p.canDrawMoreCards, isTrue);
  });

  test('sauvegarde et restauration conservent predTuto', () async {
    final p = Player()
      ..gold0 = 123
      ..gold2 = 456
      ..predatorTutoSeen = true;
    final data = p.exportSave();

    final restored = Player();
    expect(await restored.importSave(data), isTrue);
    expect(restored.gold0, 123);
    expect(restored.gold2, 456);
    expect(restored.predatorTutoSeen, isTrue);
  });

  test('mondes 3 et 4 : couverture jusqu\'à 450 m, 16 boss chacun (10 + 6 abysses), vitesse plafonnée', () {
    for (final w in [2, 3]) {
      expect(bossLadderOf(w).length, 16);
      for (var d = 0.0; d <= 2000; d += 25) {
        expect(allSpecies.any((s) => !s.boss && s.world == w && d >= s.minDepth && d <= s.maxDepth), isTrue,
            reason: 'monde $w à $d m');
      }
    }
    final maxRod = DiveStats.fromLevels({for (final u in Upgrade.values) u: u.maxLevel});
    expect(maxRod.descentSpeed, lessThanOrEqualTo(DiveStats.maxDescentSpeed));
    expect(Upgrade.boiteAppats.worlds.containsAll([0, 1, 2, 3]), isTrue);
  });

  test('abysses 2000-4000 m : couverture des 4 mondes, déblocages P15/P20/P25/P30, surcharge de canne et trophées', () {
    for (var w = 0; w < 4; w++) {
      expect(bossLadderOf(w).where((b) => b.minDepth >= 2000).length, 6);
      for (var d = 2000.0; d <= 4000; d += 50) {
        expect(allSpecies.any((s) => !s.boss && s.world == w && d >= s.minDepth && d <= s.maxDepth), isTrue,
            reason: 'monde $w abysses à $d m');
      }
    }
    final p = Player()..ascensions = 15..bathyscapheStage = 0;
    expect(p.abyssUnlockedOf(0), isFalse);
    p.bathyscapheStage = 1;
    expect(p.abyssUnlockedOf(0), isTrue);
    // Une fois débloqué via le Bathyscaphe, le monde étendu reste ouvert même après un prestige.
    p.bossesBeaten.clear();
    p.rodOvercharge[0] = 0;
    expect(p.abyssUnlockedOf(0), isTrue);
    expect(p.abyssUnlockedOf(1), isFalse);
    p.bathyscapheStage = 2;
    expect(p.abyssUnlockedOf(1), isTrue);
    expect(DiveStats.abyssPressureMult(2000, 0), closeTo(3.0, 0.01));
    expect(DiveStats.abyssPressureMult(4000, 0), closeTo(9.0, 0.01));
    expect(DiveStats.abyssPressureMult(4000, 0.5), closeTo(5.0, 0.01));
  });

  test('surcharge, départ en profondeur, aquarium, monuments et arbre d\'ascension', () async {
    final p = Player();
    while (p.level < Player.ascensionLevel) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    p.ascend();
    p.ascend(); // just test increment via level up
    p.ascensions = 5;
    p.constellationStars = 10;
    p.bestDepth = 1400;
    expect(p.availableStartDepths, [0.0]);
    p.constellationStars = 20;
    for (final id in ['s1_n0', 's1_n1', 's1_n5', 's1_n7', 's1_n11', 's1_n16']) {
      expect(p.buyConstellationNode(id), isTrue, reason: 'achat de $id');
    }
    // Record d'avant l'ascension ne suffit pas : il faut atteindre la profondeur dans ce cycle et ce monde.
    expect(p.availableStartDepths, [0.0]);
    p.cycleBestDepth[0] = 1400;
    expect(p.availableStartDepths, containsAll([0.0, 300.0, 800.0, 1200.0]));
    p.world = 1;
    expect(p.availableStartDepths, [0.0]);
    p.world = 0;
    p.setStartDepth(800);
    expect(p.startDepth, 800);
    p.setStartDepth(0);
    expect(p.startDepth, 0);

    // Surcharge
    p.upgrades[Upgrade.criee] = Upgrade.criee.maxLevel;
    p.gold0 = 1000000000000;
    expect(p.canBuy(Upgrade.criee), isTrue);
    p.buy(Upgrade.criee);
    expect(p.levelOf(Upgrade.criee), Upgrade.criee.maxLevel + 1);

    // Aquarium + Monument permanents à l'ascension
    p.registerCatch(Catch.roll(speciesById('sardine'), Random(1), 1));
    expect(p.unlockTank(0), isTrue);
    p.setTankFish(0, 'sardine');
    expect(p.aquariumGoldMult, greaterThan(1));
    final data = p.exportSave();
    final r = Player();
    expect(await r.importSave(data), isTrue);
    expect(r.aquariumLevels[0], 1);
    expect(r.aquariumFish[0], 'sardine');
  });

  test('arbre radial des constellations : 199 nœuds connectés, prérequis, reset et sauvegarde', () async {
    expect(constellationTree.length, 199);
    final ids = constellationTree.map((n) => n.id).toSet();
    expect(ids.length, constellationTree.length);
    expect(constellationTree.where((n) => n.isNotable).length, 24);
    expect(constellationTree.where((n) => n.isKeystone).length, 6);
    expect(constellationTree.where((n) => n.nacrePct > 0).length, 2);

    // Tous les nœuds doivent être atteignables depuis le cœur 'core' et chaque arête symétrique.
    final visited = <String>{'core'};
    final queue = <String>['core'];
    while (queue.isNotEmpty) {
      final cur = constellationNodeById(queue.removeLast())!;
      for (final nbId in cur.neighbors) {
        final nb = constellationNodeById(nbId);
        expect(nb, isNotNull, reason: 'voisin inconnu $nbId');
        expect(nb!.neighbors, contains(cur.id), reason: 'arête asymétrique ${cur.id} -> $nbId');
        if (visited.add(nbId)) queue.add(nbId);
      }
    }
    expect(visited.length, constellationTree.length);

    final p = Player()
      ..ascensions = 4
      ..constellationStars = 12;
    expect(p.constellationNodes, contains('core'));
    // Impossible d'acheter un nœud éloigné avant son voisin.
    expect(p.canBuyConstellationNode('s0_n5'), isFalse);
    expect(p.buyConstellationNode('s0_n5'), isFalse);

    // Chemin valide jusqu'au notable Or & Vente.
    expect(p.buyConstellationNode('s0_n0'), isTrue);
    expect(p.buyConstellationNode('s0_n1'), isTrue);
    expect(p.buyConstellationNode('s0_n5'), isTrue);
    expect(p.constellationBonuses.goldPct, greaterThan(15));
    final spent = p.ascStarsSpent;
    expect(spent, 5);

    // Sauvegarde / rechargement.
    final saved = p.exportSave();
    final loaded = Player();
    expect(await loaded.importSave(saved), isTrue);
    expect(loaded.constellationNodes, containsAll(['core', 's0_n0', 's0_n1', 's0_n5']));
    expect(loaded.constellationStars, 12);

    // Reset complet (coûte 100 perles, garde uniquement 'core').
    loaded.pearls = 50;
    expect(loaded.resetConstellations(), isFalse);
    expect(loaded.constellationNodes.length, 4);
    loaded.pearls = 150;
    expect(loaded.resetConstellations(), isTrue);
    expect(loaded.pearls, 50);
    expect(loaded.constellationNodes, {'core'});
    expect(loaded.ascStarsSpent, 0);
  });

  test('étoiles d\'ascension : 1 ★ par 10 niveaux au-delà du record et seuils +25 niveaux / moitié du record', () async {
    expect(Player.ascensionLevelFor(0), 25);
    expect(Player.ascensionLevelFor(1), 35);
    expect(Player.ascensionLevelFor(2), 55);
    expect(Player.ascensionLevelFor(10), 575);

    final p = Player();
    while (p.level < 35) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    expect(p.starsIfAscendNow, 3);
    p.ascend();
    expect(p.constellationStars, 3);
    expect(p.bestAscensionLevel, 35);
    expect(p.currentAscensionLevel, 35);

    // Refaire l'ascension au niveau 50 rapporte +2 ★ (nouveau record 50).
    while (p.level < 50) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    expect(p.starsIfAscendNow, 2);
    p.ascend();
    expect(p.constellationStars, 5);
    expect(p.bestAscensionLevel, 50);

    // Formule 25 + somme(10*n) : 3e ascension (asc=2) -> 25+10+20 = 55, 16e (asc=15) -> 1225.
    expect(Player.ascensionLevelFor(2), 55);
    expect(Player.ascensionLevelFor(15), 1225);
    p.ascensions = 10;
    p.bestAscensionLevel = 275;
    expect(p.currentAscensionLevel, Player.ascensionLevelFor(10)); // 575
    p.bestAscensionLevel = 2000;
    expect(p.currentAscensionLevel, Player.ascensionLevelFor(10)); // plus de record ÷ 2

    // Arrondi des prix en écailles (cartes et appâts).
    expect(Player.roundNiceScalePrice(18530), 19000);
    expect(Player.roundNiceScalePrice(35842921), 36000000);
    p.scales = 10000;
    expect(p.packPrice(CardPack.surprise), 400);
    expect(p.baitPrice(Bait.shiny), Bait.shiny.price);
    p.scales = 1000000;
    expect(p.baitPrice(Bait.shiny) % 1000, 0);
    expect(p.baitPrice(Bait.shiny), greaterThan(Bait.shiny.price));

    // Sauvegarde / rechargement conserve cStars et ascBestLv.
    p.ascensions = 2;
    p.bestAscensionLevel = 50;
    final raw = p.exportSave();
    final r = Player();
    expect(await r.importSave(raw), isTrue);
    expect(r.constellationStars, 5);
    expect(r.bestAscensionLevel, 50);
  });

  test('mode boss apex : lié au monde, 1 seule victoire Apex par boss et sauvegarde', () async {
    final p = Player()..ascensions = 7;
    final ladder0 = bossLadderOf(0);
    for (final b in ladder0) {
      p.bossesBeaten.add(b.id);
    }
    expect(p.apexUnlocked, isTrue);
    expect(p.apexRemaining, ladder0.length);
    p.toggleApex();
    expect(p.apexMode, isTrue);
    // Changer de monde désactive la vue Apex (lié au monde).
    p.world = 1;
    expect(p.apexMode, isFalse);
    expect(p.apexActiveIn(0), isTrue);
    p.world = 0;
    expect(p.apexMode, isTrue);

    // Battre un boss en Apex le retire définitivement du compteur et donne les perles une seule fois.
    final before = p.pearls;
    p.beatBoss(ladder0.first.id);
    expect(p.pearls, greaterThanOrEqualTo(before + Player.apexBossPearls));
    expect(p.apexRemaining, ladder0.length - 1);

    // Désactiver puis réactiver ne réinitialise pas le compteur.
    p.toggleApex();
    expect(p.apexMode, isFalse);
    p.toggleApex();
    expect(p.apexMode, isTrue);
    expect(p.apexRemaining, ladder0.length - 1);

    // Le re-battre une 2e fois en Apex ne redonne pas les perles Apex.
    final afterFirst = p.pearls;
    p.beatBoss(ladder0.first.id);
    expect(p.pearls, afterFirst);

    // Sauvegarde / rechargement conserve apexWorlds et apexBossesBeaten.
    final saved = p.exportSave();
    final r = Player();
    expect(await r.importSave(saved), isTrue);
    expect(r.apexActiveIn(0), isTrue);
    expect(r.apexBossesBeaten, contains(ladder0.first.id));
    expect(r.apexRemainingIn(0), ladder0.length - 1);
  });

  test('changeur dynamique par monde et limites aquarium', () {
    final p = Player();
    p.world = 0;
    p.gold0 = 1000000000;
    p.scales = 1000;
    p.maxGoldByWorld[0] = 1000000;
    p.maxScalesHeld = 1000;
    expect(p.exchangerRateOf(0), closeTo(1000.0, 0.01));

    // Aquarium : 1 utilisation max par action toutes les 2 h.
    expect(p.feedAquarium(), isTrue);
    expect(p.feedAquarium(), isFalse);
    expect(p.aquariumFeedUsesActive, 1);
    expect(p.aquariumFeedRemaining > Duration.zero, isTrue);

    expect(p.buyAquariumDecor(), isTrue);
    expect(p.buyAquariumDecor(), isFalse);
    expect(p.aquariumDecorUsesActive, 1);
    expect(p.aquariumDecorRemaining > Duration.zero, isTrue);
  });

  test('bulles : probabilités normalisées, boost compagnon et compteurs sauvegardés', () async {
    SharedPreferences.setMockInitialValues({});
    final baseSum = List.generate(bubbleTiers.length, (i) => bubbleProb(i)).reduce((a, b) => a + b);
    expect(baseSum, closeTo(1.0, 1e-9));

    final boostSum = List.generate(bubbleTiers.length, (i) => bubbleProb(i, boost: 1.8, pityMax: 6)).reduce((a, b) => a + b);
    expect(boostSum, closeTo(1.0, 1e-9));

    // Le compagnon (boost > 1, pityMax plus court) augmente la probabilité d'Épique et mieux.
    expect(bubbleProb(bubbleTiers.length - 1, boost: 1.8, pityMax: 6), greaterThan(bubbleProb(bubbleTiers.length - 1)));
    expect(bubbleOdds(0), greaterThan(0));

    final p = Player();
    p.noteBubble(0);
    p.noteBubble(3);
    p.noteBubble(bubbleTiers.length - 1);
    expect(p.bubbleCounts[0], 1);
    expect(p.bubbleCounts[3], 1);
    expect(p.bubbleCounts[bubbleTiers.length - 1], 1);
    expect(p.totalBubbles, 3);
    expect(p.abyssBubbles, 1);

    final saved = p.exportSave();
    final r = Player();
    expect(await r.importSave(saved), isTrue);
    expect(r.bubbleCounts, p.bubbleCounts);
    expect(r.totalBubbles, 3);

    // Ancienne sauvegarde sans bubbleCounts : récupère au moins abyssBubbles.
    final legacy = Player()..abyssBubbles = 4;
    final legacyJson = legacy.exportSave().replaceAll(RegExp(r',"bubbleCounts":\[[^\]]*\]'), '');
    final r2 = Player();
    expect(await r2.importSave(legacyJson), isTrue);
    expect(r2.bubbleCounts[bubbleTiers.length - 1], 4);
  });
}
