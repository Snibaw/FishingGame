import 'dart:math';

import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/endgame.dart' show bathyscapheMinAsc;
import 'package:fishing_evolved/data/fleet.dart';
import 'package:fishing_evolved/data/road.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/state/dive_setup.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/ui/road.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void reach(Player p, int level) {
  while (p.level < level) {
    final (cur, need) = p.levelProgress;
    p.xp += need - cur;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('chaque récompense de la route se prend une seule fois, même après une ascension et un rechargement', () async {
    final p = Player();
    reach(p, 25);
    expect(p.roadWaiting(opens: false), [5, 8, 12, 15, 22]);
    expect(p.roadWaiting(opens: true), [17, 25]);

    final gold = p.gold;
    expect(p.claimRoad(5, opens: false)['coin'], greaterThan(0));
    expect(p.gold, greaterThan(gold));
    expect(p.claimRoad(5, opens: false), isEmpty);
    expect(p.claimRoad(30, opens: false), isEmpty, reason: 'niveau pas encore atteint');
    p.claimRoad(15, opens: false);
    expect(p.fleet.containsKey(BoatType.barque), isTrue);

    p.ascend();
    expect(p.level, 1);
    // Ce qui n'a pas été pris attend toujours ; ce qui a été pris ne revient pas.
    expect(p.roadWaiting(opens: false), [8, 12, 22]);
    final r = Player();
    expect(await r.importSave(p.exportSave()), isTrue);
    expect(r.roadClaimed, p.roadClaimed);
    expect(r.roadWaiting(opens: true), [17, 25]);
  });

  test('une ancienne partie trouve toutes les récompenses de son meilleur niveau', () async {
    final p = Player()..bestAscensionLevel = 90;
    final old = p.exportSave().replaceFirst('"road":[],', '');
    expect(old.contains('"road"'), isFalse);
    final r = Player();
    expect(await r.importSave(old), isTrue);
    expect(r.roadWaiting(opens: true), contains(50));
    expect(r.roadWaiting(opens: false), contains(90));
  });

  test('un tirage de la route s\'ouvre avant ceux qui attendent, avec sa rareté', () {
    final p = Player();
    reach(p, 50);
    p.pickCard(allCards.firstWhere((c) => c.starter));
    final before = p.pendingCardPicks;
    p.claimRoad(50, opens: true);
    expect(p.pendingCardPicks, before + 1);
    expect(p.drawCardChoice(Random(1)).first.rarity.index, greaterThanOrEqualTo(CardRarity.rare.index));
  });

  test('les mondes engloutis sont au niveau de l\'ascension qui les ouvre', () {
    final sunken = RoadRegion.values.where((r) => r.sunken).toList();
    expect([for (final r in sunken) r.world], [0, 1, 2, 3]);
    expect([for (final r in sunken) r.from], [for (final a in bathyscapheMinAsc) ascensionLevelAt(a - 1)]);
    final p = Player();
    expect(p.bossStarsOf(0, sunken: true).$2 + p.bossStarsOf(0, sunken: false).$2, p.bossStarsOf(0).$2);
  });

  test('mondes engloutis : un coffre avec de la nacre à chaque entrée, puis de la nacre en chemin', () async {
    final p = Player()..bestAscensionLevel = 4400;
    for (final r in RoadRegion.values.where((r) => r.sunken)) {
      final chest = roadRewardsAt(r.from).singleWhere((x) => x.gift == RoadGift.chest);
      expect(chest.sunken, isTrue);
      final had = p.blackNacre;
      final gains = p.claimRoad(r.from, opens: true);
      expect(gains['black_nacre'], greaterThanOrEqualTo(chest.nacre));
      expect(p.blackNacre, had + gains['black_nacre']!);
      expect(p.claimRoad(r.from, opens: true), isEmpty);
    }
    final had = p.blackNacre;
    expect(p.claimRoad(1125, opens: false)['black_nacre'], greaterThanOrEqualTo(10));
    expect(p.blackNacre, greaterThan(had));
    expect([for (var l = 1; l < 1075; l++) ...roadRewardsAt(l)].any((r) => r.nacre > 0), isFalse);
    final q = Player();
    expect(await q.importSave(p.exportSave()), isTrue);
    expect(q.blackNacre, p.blackNacre);
    expect(q.claimRoad(1075, opens: true), isEmpty);
  });

  testWidgets('la route s\'ouvre sur le bateau, et le bandeau du grand coffre y ramène', (tester) async {
    final p = Player()..bestAscensionLevel = 400;
    reach(p, 120);
    await tester.pumpWidget(MaterialApp(home: RoadScreen(player: p)));
    final boat = find.text('Niv. 120');
    expect(boat, findsOneWidget);
    for (final dy in [6000.0, -6000.0]) {
      await tester.drag(find.byType(ListView), Offset(0, dy));
      await tester.pump();
      expect(boat, findsNothing);
      await tester.tap(find.textContaining('Grand coffre dans'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(boat, findsOneWidget);
    }
    // Déjà sur le bateau : un autre toucher monte au record.
    await tester.tap(find.textContaining('Grand coffre dans'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ton record : niveau 400'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('la route : un grand coffre tous les 50 puis 100 niveaux, sans fin', () {
    bool chest(int l) => roadRewardsAt(l).any((r) => r.gift == RoadGift.chest);
    expect([for (var l = 1; l <= 600; l++) if (chest(l)) l], [25, 50, 100, 150, 200, 250, 300, 400, 500, 600]);
    expect(nextBigChest(1000), 1075, reason: 'coffre du premier monde englouti');
    expect(nextBigChest(1075), 1100);
    expect(nextBigChest(8123), 8200);
    // Dépasser le minimum d'une ascension de 10, 20 ou 30 niveaux donne une carte garantie.
    expect(roadRewardsAt(35).where((r) => r.gift == RoadGift.draw).single.min, CardRarity.rare);
    expect(roadRewardsAt(55).where((r) => r.gift == RoadGift.draw).single.min, CardRarity.legendaire);
  });

  test('cales : 12 h seulement pour le bateau le plus avancé, au maximum', () {
    for (final b in BoatType.values) {
      for (var lv = 1; lv <= BoatUpgrade.maxLevel; lv++) {
        expect(b.holdHoursAt(lv), greaterThan(b.holdHoursAt(lv - 1)));
        // Améliorer la cale rapporte toujours plus, par passage comme par heure.
        expect(b.loadAt(lv) / b.holdHoursAt(lv), greaterThan(b.loadAt(lv - 1) / b.holdHoursAt(lv - 1)), reason: '$b $lv');
      }
      expect(b.holdHoursAt(BoatUpgrade.maxLevel), b == BoatType.values.last ? 12 : lessThanOrEqualTo(7));
    }
  });

  test('essayer un boss ne change rien à la partie', () {
    final p = Player();
    reach(p, 30);
    final before = p.exportSave().replaceAll(RegExp(r'"seenAt":[^,}]*'), '');
    final s = p.trialDive(2, apex: true);
    expect((s.world, s.apexMode), (2, true));
    expect(bossLadderOf(2), hasLength(16));
    expect(p.exportSave().replaceAll(RegExp(r'"seenAt":[^,}]*'), ''), before);
  });
}
