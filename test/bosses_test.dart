import 'dart:math';

import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';

import 'dive_test.dart' show rod;

/// Joue un combat comme un humain attentif : il réagit en [delay] secondes, tremble de [noise] pixels et son doigt
/// va à [speed] pixels par seconde. Renvoie s'il a gagné, et la durée du combat.
(bool, double) fight(Species b, int seed,
    {double delay = 0.12, double noise = 10, double speed = 1400, bool apex = false, void Function(DiveGame)? after}) {
  final g = DiveGame(stats: rod(b.world).copyWith(apexMode: apex), onEnd: (_) {}, seed: seed)..onGameResize(Vector2(400, 860));
  final rng = Random(seed);
  g.startBossTrial(b);
  final seen = <Offset?>[];
  var finger = const Offset(200, 470);
  var down = false;
  var soon = 0.0, rest = 0.0, last = 0.0;
  for (var i = 0; i < 200 * 60; i++) {
    const dt = 1 / 60;
    // Le joueur automatique est très sensible à l'instant où le combat part pour lui : on garde la demi-seconde qu'il
    // mettait à fermer l'ancienne explication (à 0 s, l'Archelon tombait une fois sur deux au lieu de toujours).
    final t = i * dt + 0.47;
    g.update(dt);
    final f = g.debugFight;
    if (f == null) {
      if (t < 4) continue;
      break;
    }
    last = t;
    seen.add(f.at);
    final late = (delay * 60).round();
    final want = seen.length > late ? seen[seen.length - 1 - late] : null;
    rest -= dt;
    if (f.beat) {
      // En rythme : on voit venir le moment, avec une petite erreur autour.
      if (soon > 0 && (soon -= dt) <= 0) {
        g.pointerDown(finger, 1);
        g.pointerUp(1);
      } else if (f.at != null && rest <= 0 && soon <= 0) {
        soon = max(dt, 0.12 + (rng.nextDouble() + rng.nextDouble() - 1) * noise / 200);
        rest = 0.2;
      }
      continue;
    }
    if (f.tap) {
      if (want == null || f.at == null || rest > 0) continue;
      rest = 0.2 + rng.nextDouble() * 0.06;
      g.pointerDown(want + Offset((rng.nextDouble() - 0.5) * noise * 2, (rng.nextDouble() - 0.5) * noise * 2), 1);
      g.pointerUp(1);
    } else if (want == null) {
      if (down) g.pointerUp(1);
      down = false;
    } else {
      final to = want + Offset(sin(t * 5), cos(t * 7)) * noise * 0.5;
      if (down) {
        final d = to - finger;
        if (d.distance > 0.1) finger += d / d.distance * min(d.distance, speed * dt);
        g.pointerMove(finger, 1);
      } else {
        finger = to;
        g.pointerDown(to, 1);
        down = true;
      }
    }
  }
  after?.call(g);
  return (g.phase == DivePhase.ascending && g.caughtFish.isNotEmpty, last);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final w in const [0, 1, 2, 3]) {
    test('monde ${w + 1} : un joueur attentif bat chaque boss, sans que ce soit expédié', () {
      for (final b in bossLadderOf(w)) {
        final runs = [for (var seed = 0; seed < 4; seed++) fight(b, seed)];
        // Monde 2 : une seule touche suffit à perdre, le joueur automatique ne gagne pas à chaque fois.
        // Le Serpent des Étoiles : sur 40 parties il n'en gagne que 7 sur 10, quatre essais ne suffisent pas à en exiger 3.
        expect(runs.where((r) => r.$1).length, greaterThanOrEqualTo(w == 1 || b.id == 'boss_hydre_constellation' ? 2 : 3), reason: b.id);
        expect(runs.map((r) => r.$2).reduce(max), inInclusiveRange(6, w == 1 ? 180 : 90), reason: b.id);
      }
    });
  }
}
