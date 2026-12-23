import 'package:fishing_evolved/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// Ouvre un grand menu, avec les monnaies affichées par-dessus.
  Future<void> open(WidgetTester tester) async {
    Wallet.read = () => (1200, 300, 45);
    addTearDown(() => Wallet.read = null);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showWoodSheet<void>(context: c, isScrollControlled: true, builder: (_) => TallSheet(builder: (_, s) => ListView(controller: s, children: const [Text('contenu')]))),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text('contenu'), findsOneWidget);
  }

  testWidgets('un menu se ferme par sa croix, à côté, sur les monnaies et sur son bord, pas au milieu', (tester) async {
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final close in <Future<void> Function()>[
      () => tester.tap(find.byIcon(Icons.close_rounded)),
      () => tester.tapAt(Offset(size.width / 2, 20)),
      () => tester.tapAt(tester.getCenter(find.byType(WalletRow))),
      () => tester.tapAt(Offset(3 + (size.width - tester.getSize(find.byType(ClosablePanel)).width) / 2, size.height / 2)),
    ]) {
      await open(tester);
      await tester.tapAt(size.center(Offset.zero));
      await tester.pumpAndSettle();
      expect(find.text('contenu'), findsOneWidget);
      await close();
      await tester.pumpAndSettle();
      expect(find.text('contenu'), findsNothing);
    }
  });

  testWidgets('garder le doigt achète en rafale, s\'arrête à la limite, et un toucher simple achète une fois', (tester) async {
    var level = 0;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (_, set) => Center(
          child: HoldToRepeat(
            can: () => level < 20,
            stage: () => level >= 8,
            act: () => set(() => level++),
            builder: (onTap) => FilledButton(onPressed: onTap, child: const Text('acheter')),
          ),
        ),
      ),
    ));
    final at = tester.getCenter(find.text('acheter'));
    await tester.tapAt(at);
    expect(level, 1);

    var finger = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(level, greaterThan(2));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(level, 8);
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
    expect(level, 8, reason: 'lâcher après une rafale n\'achète rien de plus');

    // Dans la surcharge : un nouvel appui long repart en boucle, tant qu'on peut payer.
    finger = await tester.startGesture(at);
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(level, 20);
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
    expect(level, 20);

    // Faire défiler en partant du bouton n'achète rien.
    level = 0;
    finger = await tester.startGesture(at);
    await finger.moveBy(const Offset(0, 60));
    await tester.pump(const Duration(seconds: 2));
    await finger.up();
    expect(level, 0);
  });
}
