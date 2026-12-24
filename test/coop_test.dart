import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/coop.dart';
import 'package:fishing_evolved/data/crew.dart';
import 'package:fishing_evolved/game/coop/coop_run.dart';
import 'package:fishing_evolved/game/coop/stages.dart';
import 'package:fishing_evolved/state/coop.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/ui/coop_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'coop_table.dart';

/// Une liaison sans serveur : le test dit ce que le groupe envoie, et relève ce que le jeu répond.
class Line implements WebSocketChannel {
  final input = StreamController<dynamic>();
  final said = <Map<String, dynamic>>[];
  @override
  Stream<dynamic> get stream => input.stream;
  @override
  WebSocketSink get sink => _Sink(said);
  @override
  Future<void> get ready => Future.value();
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Sink implements WebSocketSink {
  _Sink(this.said);
  final List<Map<String, dynamic>> said;
  @override
  void add(dynamic data) => said.add(jsonDecode(data as String) as Map<String, dynamic>);
  @override
  Future<void> close([int? code, String? reason]) => Future.value();
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('tirage : les mêmes nombres partout', () {
    final d = CoopDice(12345);
    expect([for (var i = 0; i < 4; i++) d.upTo(1000)], [for (var i = 0, e = CoopDice(12345); i < 4; i++) e.upTo(1000)]);
    expect([for (var i = 0; i < 2000; i++) d.next()].every((v) => v >= 0 && v < 1), isTrue);
  });

  test('boss : la barre gardée après un échec compte, et repart dans la défaite suivante', () {
    for (final level in coopLevels.where((l) => const [5, 10, 15, 20].contains(l.number))) {
      final said = <Map<String, dynamic>>[];
      final run = CoopRun(level: level, seed: 3, names: ['A', 'B'], me: 0, time: () => 0, send: said.add, kept: 4);
      final stage = coopStage(run);
      expect(stage.progress(0), greaterThan(0), reason: '${level.number}');
      run.hit('boss');
      expect(said.single['bar'], 4, reason: '${level.number}');
    }
  });

  test('tous les téléphones voient la même chose', () {
    for (final level in coopLevels) {
      final g = CoopTable(level, 3, 99, lag: 0.3);
      while (g.end == null && g.t < 25) {
        g.step(1 / 30);
        expect({for (final s in g.stages) s.progress(g.t)}.length, 1);
      }
    }
  });

  test('récompenses : première victoire, trois en entier par jour, puis un quart, et jamais deux fois le même essai', () async {
    final p = Player();
    p.cycleBestGold[0] = 1000000;
    p.coop.noteDive(0, 5000);
    final l = coopLevels.first;
    final first = p.coop.win(l, 1)!;
    expect(first['coin'], 1000000);
    expect(first['xp'], 5000);
    expect(p.coop.win(l, 1), isNull);
    expect(p.coop.next, 2);
    final again = p.coop.win(l, 2)!;
    expect(again['coin'], 1000000);
    expect(again['pearl'], lessThan(first['pearl']!));
    p.coop.win(l, 3);
    expect(p.coop.win(l, 4)!['coin'], 250000);
    // Une première victoire paie toujours en entier, même après les trois du jour.
    expect(p.coop.gains(coopLevels[4])['coin'], greaterThan(1000000));

    final q = Player();
    expect(await q.importSave(p.exportSave()), isTrue);
    expect(jsonEncode(q.coop.toJson()), jsonEncode(p.coop.toJson()));
    expect(q.coop.wonBits, 1);
  });

  test('cartes de coop : offertes au bon niveau, tirées seulement en doublon, gardées dans la sauvegarde', () async {
    final p = Player();
    for (var i = 0; i < 40; i++) {
      expect(drawCards(Random(i), p.cards, 20).any((c) => c.coop != null), isFalse);
    }
    p.coop.win(coopLevels[1], 1);
    expect(p.coop.lastCard, 'esprit_equipe');
    expect(p.isEquipped('esprit_equipe'), isTrue);
    expect(p.copiesOf('esprit_equipe'), 0);
    p.coop.win(coopLevels[4], 2);
    expect(p.coop.lastCopy, 'esprit_equipe');
    expect(p.copiesOf('esprit_equipe'), 1);
    // Débloquée, elle sort en doublon dans les paquets ; les autres cartes de coop n'y sortent toujours pas.
    expect(p.doublonTargets.where((c) => c.coop != null).map((c) => c.id), ['esprit_equipe']);
    final drawn = {for (var i = 0; i < 200; i++) ...drawCards(Random(i), p.cards, 20).where((c) => c.coop != null).map((c) => c.id)};
    expect(drawn, {'esprit_equipe'});

    // Un niveau réussi avant que sa carte existe la donne au chargement.
    final old = jsonDecode(p.exportSave()) as Map<String, dynamic>;
    old['cards'] = <String>[];
    old['equipped'] = <String>[];
    final q = Player();
    expect(await q.importSave(jsonEncode(old)), isTrue);
    expect(q.cards, contains('esprit_equipe'));

    // Trésor partagé : limité par jour, à l'envoi comme à la réception, y compris après rechargement.
    q.cycleBestGold[0] = 1000000;
    expect(q.coop.takeGift(1), isTrue);
    expect(q.coop.takeGift(1), isFalse);
    for (var i = 0; i < CoopSave.giftsReceivedPerDay; i++) {
      expect(q.coop.openGift()!['coin'], 250000);
    }
    final r = Player();
    expect(await r.importSave(q.exportSave()), isTrue);
    expect(r.coop.openGift(), isNull);
    expect(r.coop.takeGift(1), isFalse);
  });

  test('les signes spéciaux suivent ceux qu\'on choisit', () {
    expect(coopInviteSign, 4);
    expect(crewGiftSign, crewSigns.length - 1);
  });

  testWidgets('écrans de coop sur un petit téléphone : groupe de quatre, essai, défaite, victoire payée une fois', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final p = Player(), line = Line();
    final room = CoopRoom(token: 't', me: 'Capitaine Nemo 1', host: 'Capitaine Nemo 1', next: 1, won: 0, open: (_, _) => line);
    Future<void> say(Map<String, dynamic> m) async {
      line.input.add(jsonEncode(m));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: '$m');
    }

    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => MediaQuery.withClampedTextScaling(minScaleFactor: 1.2, maxScaleFactor: 1.2, child: child!),
      home: CoopScreen(player: p, room: room),
    ));
    final names = [for (var i = 1; i <= 4; i++) 'Capitaine Nemo $i'];
    Map<String, dynamic> group(int level, String phase) => {
          'a': 'room', 'level': level, 'top': coopLevels.length, 'phase': phase,
          'players': [for (final (i, n) in names.indexed) {'name': n, 'look': 'x', 'next': i == 3 ? 5 : 1, 'won': 0, 'here': true}],
        };
    for (var level = 1; level <= coopLevels.length; level++) {
      await say(group(level, 'lobby'));
      await say({'a': 'go', 'n': level, 'level': level, 'seed': level, 'at': DateTime.now().millisecondsSinceEpoch - 6000, 'names': names, 'looks': <Object>[], 'takes': <Object>[], 'phase': 'run'});
      // Des noms de prises qui ne veulent rien dire ne cassent rien.
      await say({'a': 'take', 'n': level, 'id': 'f99999', 'i': 1, 't': 1});
      await say({'a': 'take', 'n': level, 'id': 'zz', 'i': 2, 't': 1});
      await say({'a': 'lost', 'n': level, 'who': names[2], 'why': 'temps'});
    }
    await say({'a': 'won', 'n': coopLevels.length, 'level': 5, 'seed': 123});
    final gold = p.gold0;
    expect(p.coop.won, {5});
    await say({'a': 'won', 'n': coopLevels.length, 'level': 5, 'seed': 123});
    expect(p.gold0, gold);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
    await tester.pump(const Duration(seconds: 10));
  });
}
