import 'dart:math';
import 'dart:ui';

import 'package:fishing_evolved/data/zones.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';

import 'dive_test.dart' show rod;

DiveGame _game(int world, double depth, {bool hull = true}) {
  final g = DiveGame(stats: rod(world).copyWith(startDepth: depth, hull: hull), onEnd: (_) {}, seed: 3)..onGameResize(Vector2(400, 860));
  // Un record de 1600 m : un boost fait 400 m, le premier un peu plus.
  g.stats.cards.recordDepth = 1600;
  // Le départ différé dure deux secondes.
  _run(g, 2.4);
  g.pointerDown(const Offset(200, 400), 1);
  return g;
}

void _run(DiveGame g, double seconds, [Offset Function(double t)? finger]) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    if (finger != null) g.pointerMove(finger(t), 1);
    g.update(1 / 60);
    g.render(Canvas(PictureRecorder()));
  }
}

double _depth(DiveGame g) => g.hookY / ppm;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('le plongeon descend d\'un coup et vide la jauge', () {
    final g = _game(0, 850);
    g.stats.cards.bosses = false;
    final from = _depth(g), meters = g.boosts.boostMeters;
    g.boosts.debugStart('plongeon');
    _run(g, 2.2);
    expect(_depth(g) - from, closeTo(meters, 5));
    expect(g.boosts.elan, lessThan(0.5));
  });

  test('un plongeon traverse la profondeur d\'un boss, qui n\'arrive qu\'après', () {
    final boss = bossLadderOf(0)[7];
    final g = _game(0, boss.minDepth - 70);
    g.boosts.debugStart('plongeon');
    for (var i = 0; i < 125; i++) {
      g.update(1 / 60);
      expect(g.fishes.where((f) => f.s.boss), isEmpty);
    }
    expect(_depth(g), greaterThan(boss.minDepth + 200));
    _run(g, 1);
    expect(g.fishes.where((f) => f.s.id == boss.id), isNotEmpty);
  });

  test('un appui bref lance le plongeon, un appui long non', () {
    final g = _game(0, 850);
    g.boosts.elan = 1;
    _run(g, 0.5);
    g.pointerUp(1);
    _run(g, 0.4);
    expect(g.boosts.gliding, isFalse);
    g.pointerDown(const Offset(200, 400), 1);
    _run(g, 0.1);
    g.pointerUp(1);
    _run(g, 0.1);
    expect(g.boosts.gliding, isTrue);
  });

  for (final (world, what) in const [(0, 'courant'), (2, 'lave')]) {
    test('$what : plus vite en suivant le passage, sans toucher les poissons', () {
      final slow = _game(world, 850), fast = _game(world, 850);
      fast.stats.cards.bosses = false;
      slow.stats.cards.bosses = false;
      fast.boosts.debugStart(what);
      final from = _depth(fast), from0 = _depth(slow);
      for (var i = 0; i < 120; i++) {
        final p = fast.boosts.paths.first;
        fast.pointerMove(Offset(p.xAt(fast.hookY + 60), 400), 1);
        fast.update(1 / 60);
        slow.update(1 / 60);
      }
      expect(fast.boosts.path, isNotNull);
      expect(fast.caughtFish.where((f) => !f.isAnnounced), isEmpty);
      expect(_depth(fast) - from, greaterThan((_depth(slow) - from0) * 1.25));
    });
  }

  test('trou noir : cinq tours lancent bien plus loin que deux, aucun tour coûte de l\'air', () {
    double launch(double turnsPerSecond) {
      final g = _game(3, 1240);
      g.stats.cards.bosses = false;
      final from = _depth(g);
      g.boosts.debugStart('trou');
      _run(g, 4.5, turnsPerSecond == 0 ? null : (t) => Offset(200 + 60 * cos(t * turnsPerSecond * 2 * pi), 600 + 60 * sin(t * turnsPerSecond * 2 * pi)));
      return _depth(g) - from;
    }

    expect(launch(2.6), greaterThan(launch(1) + 60));
    final g = _game(3, 1240);
    g.boosts.debugStart('trou');
    final air = g.timeLeft;
    _run(g, 6.6);
    expect(g.boosts.orbiting, isFalse);
    expect(g.timeLeft, lessThan(air - 1));
  });

  for (final (world, what) in const [(0, 'courant'), (0, 'grotte'), (2, 'lave')]) {
    test('$what : 400 m en quelques secondes, en suivant les virages avec un doigt ordinaire', () {
      final g = _game(world, 850);
      g.stats.cards.bosses = false;
      g.boosts.debugStart(what);
      final p = g.boosts.paths.first, from = _depth(g);
      for (var i = 0; i < 60 * 8 && g.hookY < p.bottom; i++) {
        g.timeLeft = 30;
        // Le doigt vise là où il voit le passage, sans deviner plus loin.
        g.pointerMove(Offset(p.xAt(g.hookY + 120), 400), 1);
        g.update(1 / 60);
        if (i > 20 && g.hookY < p.bottom - 100) expect(g.boosts.path, same(p), reason: 'sorti à ${_depth(g) - from} m');
      }
      expect(_depth(g) - from, greaterThan(380));
    });
  }

  test('deux chemins : le couloir pris descend de 400 m', () {
    final g = _game(0, 805);
    g.stats.cards.bosses = false;
    g.pointerMove(const Offset(350, 400), 1);
    _run(g, 0.5);
    g.boosts.debugStart('chemins');
    final p = g.boosts.paths.first, top = p.top;
    for (var i = 0; i < 60 * 8 && g.hookY < p.bottom; i++) {
      g.timeLeft = 30;
      g.update(1 / 60);
    }
    expect((g.hookY - top) / ppm, greaterThan(380));
  });

  test('Turbo et Coup de plomb emmènent loin', () {
    // Parti assez haut pour que la ligne ne soit pas au bout avant la fin de la mesure.
    final g = _game(0, 500);
    g.stats.cards.bosses = false;
    var from = _depth(g);
    expect(g.boosts.dive(300), isTrue);
    _run(g, 2);
    expect(_depth(g) - from, greaterThan(290));
    g.slots.add(PowerSlot('turbo', 1, 1, 0));
    from = _depth(g);
    g.usePowerForTest(g.slots.last);
    _run(g, 5);
    expect(_depth(g) - from, greaterThan(380));
  });

  test('géant et portails emmènent plus bas, la salle au trésor donne des pièces', () {
    for (final (world, what) in const [(1, 'geant'), (3, 'portail')]) {
      final g = _game(world, 1240);
      g.stats.cards.bosses = false;
      final from = _depth(g);
      g.boosts.debugStart(what);
      for (var i = 0; i < 260; i++) {
        final f = g.boosts.giant;
        if (f != null) g.pointerMove(Offset(f.x, 400), 1);
        g.update(1 / 60);
      }
      expect(_depth(g) - from, greaterThan(380), reason: what);
    }
    final g = _game(3, 1240);
    g.boosts.debugStart('tresor');
    _run(g, 8.4, (t) => Offset(200 + 150 * sin(t * 2), 400));
    expect(g.chests.where((c) => c.taken), isNotEmpty);
    expect(g.boosts.inRoom, isFalse);
  });

  test('un bouclier ne bloque pas un portail, et un portail qui ne mènerait nulle part ne se montre pas', () {
    final g = _game(3, 1240);
    g.stats.cards.bosses = false;
    g.shield = true;
    final from = _depth(g);
    g.hazards.add(HazardObj(Hazard.portails, g.hookX = g.targetX = 200, g.hookY + 30));
    _run(g, 2);
    expect(_depth(g) - from, greaterThan(60));
    expect(g.shield, isTrue);
    final low = _game(3, 600, hull: false);
    low.stats.cards.bosses = false;
    // Aucun boss à l'écran : devant lui, un portail ne se montre pas de toute façon.
    low.fishes.removeWhere((f) => f.s.boss);
    expect(low.boosts.works(HazardObj(Hazard.portails, 200, low.hookY + 30)), isTrue);
    expect(low.boosts.works(HazardObj(Hazard.portails, 200, (trenchDepth - 5) * ppm)), isFalse);
  });

  test('sans coque renforcée, une accélération s\'arrête 100 m avant la fosse', () {
    final g = _game(0, 850, hull: false);
    g.boosts.debugStart('plongeon');
    _run(g, 2.2);
    expect(_depth(g), lessThan(1110));
  });

  for (var world = 0; world < 4; world++) {
    test('monde $world, deux chemins : le couloir descend plus vite, l\'autre garde les poissons', () {
      DiveGame through(double x) {
        final g = _game(world, 805);
        g.stats.cards.bosses = false;
        g.hookLocked = true;
        g.pointerMove(Offset(x, 400), 1);
        _run(g, 0.5);
        g.boosts.debugStart('chemins');
        final p = g.boosts.paths.first;
        for (var i = 0; i < 190; i++) {
          g.timeLeft = 30;
          g.pointerMove(Offset(g.hookY < p.top + 60 ? x : 400 - x, 400), 1);
          g.update(1 / 60);
          if (!g.boosts.paths.contains(p) || !p.holds(g.hookY)) continue;
          // Aucun mur traversé, même en tirant de l'autre côté.
          expect(g.hookX, x > 200 ? greaterThan(p.xAt(g.hookY) - p.halfAt(g.hookY)) : lessThan(p.wallAt(g.hookY)));
          for (final f in g.fishes.where((f) => !f.s.boss && !f.mount && f.carrier == null && p.holds(f.y) && f.y < g.camY + 860)) {
            expect(f.x, lessThan(p.wallAt(f.y) + 12));
          }
        }
        return g;
      }

      final fast = through(350), slow = through(60);
      expect(_depth(fast), greaterThan(_depth(slow) + 6));
    });
  }

  test('la mer se sépare d\'elle-même pendant une plongée', () {
    var seen = 0;
    for (var world = 0; world < 4; world++) {
      final g = _game(world, 300);
      g.stats.cards.bosses = false;
      g.hookLocked = true;
      final met = <BoostPath>{};
      for (var i = 0; i < 60 * 150; i++) {
        g.timeLeft = 30;
        g.update(1 / 60);
        met.addAll(g.boosts.paths.where((p) => p.kind == PathKind.couloir));
      }
      seen += met.length;
    }
    expect(seen, greaterThan(3));
  });
}
