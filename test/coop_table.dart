import 'dart:math';

import 'package:fishing_evolved/data/coop.dart';
import 'package:fishing_evolved/game/coop/coop_run.dart';
import 'package:fishing_evolved/game/coop/stages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Un groupe entier sur une seule machine : chaque joueur a son propre calcul, et un petit serveur les relie avec du retard.
class CoopTable {
  CoopTable(this.level, this.players, int seed, {this.lag = 0.08}) {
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
void steer(CoopTable g, int i, double dt, Random rng) {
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

/// Chaque niveau à [players] : un fichier par nombre de joueurs, pour que les trois tournent en même temps.
void botTests(int players) {
  // Les défis qui se jouent du doigt n'ont pas de joueur automatique.
  final played = coopLevels.where((l) => !coopStage(CoopRun(level: l, seed: 1, names: ['A', 'B'], me: 0, time: () => 0, send: (_) {})).direct);
  for (final level in played) {
    test('niveau ${level.number} à $players : des joueurs corrects finissent par gagner, et ne rien faire perd', () {
      var wins = 0;
      final log = <String>[];
      const tries = 12;
      // On s'arrête à la première victoire : une seule suffit, et jouer les douze parties prenait 23 minutes.
      // Les niveaux durs commencent par un tirage qui gagne ; l'ordre ne change pas le résultat du test.
      final first = const {2: 2, 7: 9, 12: 2, 16: 11}[level.number] ?? 1;
      for (final seed in [first, for (var s = 1; s <= tries; s++) if (s != first) s]) {
        final g = CoopTable(level, players, seed * 7919), rng = Random(seed);
        while (g.end == null && g.t < level.seconds + 5) {
          for (var i = 0; i < players; i++) {
            steer(g, i, 1 / 30, rng);
          }
          g.step(1 / 30);
        }
        if (g.end?['a'] == 'won') wins++;
        log.add('$seed:${g.end?['a']}${g.end?['why'] ?? ''}@${g.t.round()}');
        if (wins > 0) break;
      }
      // ignore: avoid_print
      print('niveau ${level.number} à $players : $log');
      expect(wins, greaterThan(0), reason: '$log');
      final idle = CoopTable(level, players, 4242);
      while (idle.end == null && idle.t < level.seconds + 5) {
        idle.step(1 / 30);
      }
      expect(idle.end?['a'], isNot('won'));
    });
  }
}
