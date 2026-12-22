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
}
