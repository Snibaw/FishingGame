import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/ui/cards_sheet.dart';
import 'package:fishing_evolved/ui/fx.dart' show CardFace;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  WidgetController.hitTestWarningShouldBeFatal = true;

  testWidgets('chaque carte ouvre son détail, quel que soit le tri et après défilement', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Une ascension ouvre tout, les marins compris, donc leur tri aussi.
    final p = Player()
      ..pearls = 1000000
      ..ascensions = 1;
    for (final c in allCards.where((c) => !c.retired)) {
      p.cards.add(c.id);
      if (c.maxLevel > 1 && c.id.hashCode.isEven) p.cardCopies[c.id] = 50;
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showCardsSheet(c, p), child: const Text('ouvrir')))),
    ));
    await tester.tap(find.text('ouvrir'));
    // Les cartes brillent en continu : pumpAndSettle n'aboutirait pas.
    Future<void> settle() async {
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await settle();
    final grid = find.descendant(of: find.byType(SliverGrid), matching: find.byType(CardFace));
    Future<void> openVisible(String filter) async {
      final n = grid.evaluate().length;
      var tried = 0;
      for (var i = 0; i < n && tried < 9; i++) {
        final at = tester.getCenter(grid.at(i));
        if (at.dy < 80 || at.dy > 1150) continue;
        tried++;
        await tester.tapAt(at);
        await settle();
        expect(find.byTooltip('Fermer'), findsWidgets, reason: '$filter, carte $i');
        expect(tester.takeException(), isNull, reason: '$filter, carte $i');
        await tester.tapAt(const Offset(10, 1000));
        await settle();
      }
      expect(tried, greaterThan(0), reason: filter);
    }

    for (final filter in ['Toutes', 'À améliorer', 'Pouvoirs', 'Passives', 'Marins', 'Toutes']) {
      final chip = find.text(filter);
      expect(chip, findsOneWidget, reason: 'filtre $filter');
      await tester.ensureVisible(chip);
      await settle();
      await tester.tap(chip);
      await settle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
      await settle();
      await openVisible(filter);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await settle();
      await openVisible('$filter (plus bas)');
      tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!.jumpTo(0);
      await settle();
    }
  });

  testWidgets('glisser sur une carte passe à la suivante ou la précédente, sans dépasser les bouts', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cards = allCards.where((c) => !c.retired && !c.isSailor).take(3).toList();
    final p = Player()..cards.addAll(cards.map((c) => c.id));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showCardDetail(c, p, cards[0], among: cards), child: const Text('ouvrir')))),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await tester.tap(find.text('ouvrir'));
    await settle();
    Future<void> swipe(double dx, String expected) async {
      await tester.drag(find.byType(CardFace), Offset(dx, 0));
      await settle();
      expect(find.text(expected), findsOneWidget);
      expect(find.byType(CardFace), findsOneWidget);
    }

    expect(find.text('1 / 3'), findsOneWidget);
    await swipe(200, '1 / 3');
    await swipe(-200, '2 / 3');
    await swipe(-200, '3 / 3');
    await swipe(-200, '3 / 3');
    await swipe(200, '2 / 3');
  });

  testWidgets('après une amélioration au niveau max, la carte qui prend la place s\'ouvre', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cards = allCards.where((c) => !c.retired && !c.isSailor && c.maxLevel > 1).take(6).toList();
    final p = Player()..pearls = 1000000;
    for (final c in cards) {
      p.cards.add(c.id);
      p.cardCopies[c.id] = 50;
      p.cardLevels[c.id] = c.maxLevel - 1;
    }
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showCardsSheet(c, p), child: const Text('ouvrir')))),
    ));
    Future<void> settle() async {
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await tester.tap(find.text('ouvrir'));
    await settle();
    await tester.tap(find.text('À améliorer'));
    await settle();
    final grid = find.descendant(of: find.byType(SliverGrid), matching: find.byType(CardFace));
    // Chaque amélioration retire la première carte : les suivantes avancent d'une place.
    for (var left = cards.length; left > 0; left--) {
      expect(grid, findsNWidgets(left));
      final first = tester.widget<CardFace>(grid.first).card;
      await tester.tapAt(tester.getCenter(grid.first));
      await settle();
      expect(find.byTooltip('Fermer'), findsOneWidget, reason: 'il restait $left cartes');
      expect(tester.takeException(), isNull);
      p.upgradeCard(first.id);
      expect(p.cardLevel(first.id), first.maxLevel);
      await tester.tap(find.byTooltip('Fermer'));
      await settle();
    }
  });
}
