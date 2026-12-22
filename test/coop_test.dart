import 'dart:async';
import 'dart:convert';
import 'dart:math';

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

/// Un groupe entier sur une seule machine : chaque joueur a son propre calcul, et un petit serveur les relie avec du retard.
class Table {
  Table(this.level, this.players, int seed, {this.lag = 0.08}) {
    final names = [for (var i = 0; i < players; i++) 'J$i'];
    for (var i = 0; i < players; i++) {
      final run = CoopRun(level: level, seed: seed, names: names, me: i, time: () => t, send: (m) => _mail.add((t + lag / 2, i, m)));
      runs.add(run);
      stages.add(coopStage(run));
    }
  }
  final CoopLevel level;
  final int players;
  final double lag;
  final List<CoopRun> runs = [];
  final List<CoopStage> stages = [];
  final Map<int, Offset> aims = {};
  final List<(double, int, Map<String, dynamic>)> _mail = [];
  final List<(double, String, int, double)> _news = [];
  final Set<String> _taken = {};
  double t = 0;
  Map<String, dynamic>? end;
  int loser = -1;

  void step(double dt) {
    t += dt;
    for (final m in [..._mail.where((m) => m.$1 <= t)]) {
      _mail.remove(m);
      final (_, i, j) = m;
      if (j['a'] == 'take') {
        if (_taken.add(j['id'] as String)) _news.add((t + lag / 2, j['id'] as String, i, t));
      } else {
        end ??= j;
        if (loser < 0) loser = i;
      }
    }
    for (final n in [..._news.where((n) => n.$1 <= t)]) {
      _news.remove(n);
      for (final r in runs) {
        r.takes[n.$2] = (n.$3, n.$4);
      }
    }
    for (final (i, s) in stages.indexed) {
      for (final (k, r) in runs.indexed) {
        if (k != i) runs[i].hooks[k] = r.hook;
      }
      s.tick(t);
    }
  }
}

/// Un joueur correct : il regarde autour de lui et va vers l'endroit le plus sûr, à la vitesse d'un pouce.
void steer(Table g, int i, double dt, Random rng) {
  final s = g.stages[i], run = g.runs[i], from = run.hook;
  const speed = 420.0;
  Offset? best;
  var bestCost = double.infinity;
  for (var k = 0; k < 40; k++) {
    final a = k * 2.399, d = k == 0 ? 0.0 : 12.0 + 170 * sqrt(k / 40);
    final p = Offset((from.dx + cos(a) * d).clamp(14, coopW - 14), (from.dy + sin(a) * d).clamp(70, coopH - 16));
    final c = s.cost(p, g.t, (p - from).distance / speed) + (p - from).distance * 0.0004;
    if (c < bestCost) {
      bestCost = c;
      best = p;
    }
  }
  // Comme un humain : il garde son cap tant que celui-ci reste bon, sans hésiter entre deux abris.
  final aim = g.aims[i];
  if (aim != null && s.cost(aim, g.t, (aim - from).distance / speed) < bestCost + 0.03) best = aim;
  g.aims[i] = best!;
  final to = best - from, far = to.distance;
  run.hooks[run.me] = far < speed * dt ? best : from + to / far * speed * dt;
}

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

  for (final level in coopLevels) {
    for (final players in [2, 3, 4]) {
      test('niveau ${level.number} à $players : des joueurs corrects finissent par gagner, et ne rien faire perd', () {
        var wins = 0;
        final log = <String>[];
        const tries = 12;
        for (var seed = 1; seed <= tries; seed++) {
          final g = Table(level, players, seed * 7919), rng = Random(seed);
          while (g.end == null && g.t < level.seconds + 5) {
            for (var i = 0; i < players; i++) {
              steer(g, i, 1 / 30, rng);
            }
            g.step(1 / 30);
          }
          if (g.end?['a'] == 'won') wins++;
          log.add('${g.end?['a']}${g.end?['why'] ?? ''}@${g.t.round()}');
        }
        // ignore: avoid_print
        print('niveau ${level.number} à $players : $wins/$tries $log');
        expect(wins, greaterThan(0), reason: '$log');
        final idle = Table(level, players, 4242);
        while (idle.end == null && idle.t < level.seconds + 5) {
          idle.step(1 / 30);
        }
        expect(idle.end?['a'], isNot('won'));
      });
    }
  }

  test('tous les téléphones voient la même chose', () {
    for (final level in coopLevels) {
      final g = Table(level, 3, 99, lag: 0.3);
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

  test('l\'invitation en coop est toujours le dernier signe', () => expect(crewSigns.length, coopInviteSign + 1));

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
          'a': 'room', 'level': level, 'top': 5, 'phase': phase,
          'players': [for (final (i, n) in names.indexed) {'name': n, 'look': 'x', 'next': i == 3 ? 5 : 1, 'won': 0, 'here': true}],
        };
    for (var level = 1; level <= 5; level++) {
      await say(group(level, 'lobby'));
      await say({'a': 'go', 'n': level, 'level': level, 'seed': level, 'at': DateTime.now().millisecondsSinceEpoch - 6000, 'names': names, 'looks': <Object>[], 'takes': <Object>[], 'phase': 'run'});
      // Des noms de prises qui ne veulent rien dire ne cassent rien.
      await say({'a': 'take', 'n': level, 'id': 'f99999', 'i': 1, 't': 1});
      await say({'a': 'take', 'n': level, 'id': 'zz', 'i': 2, 't': 1});
      await say({'a': 'lost', 'n': level, 'who': names[2], 'why': 'temps'});
    }
    await say({'a': 'won', 'n': 5, 'level': 5, 'seed': 123});
    final gold = p.gold0;
    expect(p.coop.won, {5});
    await say({'a': 'won', 'n': 5, 'level': 5, 'seed': 123});
    expect(p.gold0, gold);
    await tester.pumpWidget(const SizedBox());
    room.dispose();
    await tester.pump(const Duration(seconds: 10));
  });
}
