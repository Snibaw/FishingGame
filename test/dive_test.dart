import 'dart:math';
import 'dart:ui';

import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Joue une plongée entière au hasard (doigt compris), en dessinant chaque image. Renvoie son résultat.
DiveOutcome? playDive(DiveStats stats, int seed, {Species? boss, void Function(DiveGame)? each}) {
  DiveOutcome? end;
  final game = DiveGame(stats: stats, onEnd: (o) => end = o, seed: seed)..onGameResize(Vector2(400, 860));
  final rng = Random(seed);
  if (boss != null) game.startBossTrial(boss);
  for (var i = 0; i < 60 * 240 && end == null; i++) {
    if (i % 25 == 0) {
      final p = Offset(40 + rng.nextDouble() * 320, 200 + rng.nextDouble() * 500);
      if (i % 100 == 0) {
        game.pointerDown(p, 1);
      } else if (i % 100 == 75) {
        game.pointerUp(1);
      } else {
        game.pointerMove(p, 1);
      }
    }
    game.update(1 / 60);
    if (i % 6 == 0) {
      final rec = PictureRecorder();
      game.render(Canvas(rec));
      rec.endRecording().dispose();
    }
    each?.call(game);
  }
  return end;
}

DiveStats rod(int world) => DiveStats.fromLevels({
      for (final u in Upgrade.values)
        if (u.maxLevel > 0 && u.worlds.contains(world)) u: u.maxLevel,
    }, const {}, const {}, const {}, const {}, world);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (var w = 0; w < 4; w++) {
    test('monde ${w + 1} : une plongée va au bout sans erreur', () {
      for (var seed = 0; seed < 3; seed++) {
        expect(playDive(rod(w), seed), isNotNull, reason: 'graine $seed');
      }
    });

    test('monde ${w + 1} : chaque combat de boss se termine', () {
      for (final b in allSpecies.where((s) => s.boss && s.world == w)) {
        for (var seed = 0; seed < 3; seed++) {
          expect(playDive(rod(w), seed, boss: b), isNotNull, reason: '${b.id}, graine $seed');
        }
      }
    });
  }

  test('« Pleine vitesse » : tous les boss se jouent jusqu\'au bout à 1,3', () {
    for (final b in allSpecies.where((s) => s.boss)) {
      expect(playDive(rod(b.world).copyWith(gameSpeed: 1.3), 5, boss: b), isNotNull, reason: b.id);
    }
  });

  test('le boss errant se montre une fois à sa profondeur', () {
    final id = allSpecies.firstWhere((s) => s.boss && s.world == 0).id;
    var seen = false;
    // Une plongée au hasard peut finir avant 60 m : on en joue trois.
    for (var seed = 1; seed < 4; seed++) {
      playDive(rod(0).copyWith(wandererId: id, wandererDepth: 60), seed,
          each: (g) => seen = seen || g.fishes.any((f) => f.s.id == skeletonId && f.wanderer));
    }
    expect(seen, isTrue);
  });
}
