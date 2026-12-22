import 'dart:convert';
import 'dart:ui';

import 'package:fishing_evolved/data/crew.dart';
import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

DiveGame _diver() => DiveGame(
      stats: DiveStats(diveTime: 30, descentSpeed: 8, follow: 8, lightRadius: 200, reelZone: 0.3, mouthRadius: 12, sellMultiplier: 1, cards: CardEffects(const {})),
      onEnd: (_) {},
      seed: 3,
    );

/// Comme en vrai : la photo part en texte.
Map<String, dynamic> _sent(DiveGame g) => jsonDecode(jsonEncode(g.liveFrame())) as Map<String, dynamic>;

void _run(DiveGame g, double seconds) {
  for (var i = 0; i < seconds * 60; i++) {
    g.update(1 / 60);
  }
}

void _draw(DiveGame g) {
  final recorder = PictureRecorder();
  g.render(Canvas(recorder));
  recorder.endRecording().dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('direct : le spectateur retrouve l\'hameçon et les poissons du plongeur', () async {
    final diver = _diver()..onGameResize(Vector2(400, 800));
    _run(diver, 0.5);
    diver.pointerDown(const Offset(200, 400), 1);
    _run(diver, 4);
    final first = _sent(diver);
    expect(jsonEncode(first).length, lessThan(8000), reason: 'le serveur refuse les photos plus grosses');
    final watcher = watchedDive(first)..onGameResize(Vector2(400, 800));
    _run(watcher, 0.3);
    _draw(watcher);
    expect(watcher.hookY, closeTo(diver.hookY, 1));
    expect(watcher.fishes.map((f) => f.s.id), (first['f'] as List).map((f) => (f as List)[1]));

    _run(diver, 1);
    watcher.watch(_sent(diver));
    _run(watcher, 0.3);
    _draw(watcher);
    expect(watcher.hookY, closeTo(diver.hookY, diver.hookY * 0.02));
  });

  test('direct : un combat de boss se voit aussi, et se termine', () async {
    final diver = _diver()..onGameResize(Vector2(400, 800));
    _run(diver, 0.2);
    diver.startBossTrial(speciesById('boss_espadon'));
    _run(diver, 0.5);
    final frame = _sent(diver);
    final watcher = watchedDive(frame)..onGameResize(Vector2(400, 800));
    _run(watcher, 0.3);
    _draw(watcher);
    expect(frame['b'], isNotNull);
    expect(watcher.report.boss, isNull);
    watcher.watch({...frame, 'b': null, 'p': 0});
    _run(watcher, 0.2);
    _draw(watcher);
  });

  test('direct : une photo abîmée ne casse rien', () async {
    final diver = _diver()..onGameResize(Vector2(400, 800));
    _run(diver, 1);
    final watcher = watchedDive(_sent(diver))..onGameResize(Vector2(400, 800));
    _run(watcher, 0.2);
    watcher.watch({'a': 'f', 'k': 3});
    _run(watcher, 0.2);
    _draw(watcher);
  });

  test('direct : une seule bulle d\'air par plongée, un bravo par ami', () {
    final diver = _diver()..onGameResize(Vector2(400, 800));
    _run(diver, 0.5);
    final before = diver.timeLeft;
    expect(_sent(diver)['x'], isNull);
    expect(diver.receiveCheer('Lila', air: false), isNotNull);
    expect(diver.receiveCheer('Lila', air: false), isNull);
    expect(diver.receiveCheer('Lila', air: true), isNotNull);
    expect(diver.receiveCheer('Tom', air: true), isNull);
    expect(_sent(diver)['x'], 1);
    _run(diver, 0.1);
    expect(diver.timeLeft, greaterThan(before + diver.stats.diveTime * friendBubbleShare - 0.5));
  });
}
