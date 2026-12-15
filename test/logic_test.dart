import 'dart:math';

import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chaque profondeur jusqu\'à 450 m a au moins une espèce', () {
    for (var d = 0; d <= 450; d += 5) {
      expect(allSpecies.any((s) => d >= s.minDepth && d <= s.maxDepth), isTrue, reason: '$d m');
    }
  });

  test('les identifiants d\'espèces sont uniques', () {
    expect(allSpecies.map((s) => s.id).toSet().length, allSpecies.length);
  });

  test('les améliorations rendent la plongée meilleure', () {
    final base = DiveStats.fromLevels({});
    final up = DiveStats.fromLevels({for (final u in Upgrade.values) u: 5});
    expect(up.diveTime, greaterThan(base.diveTime));
    expect(up.descentSpeed, greaterThan(base.descentSpeed));
    expect(up.reelZone, lessThan(1));
  });

  test('une prise a une taille et une valeur positives', () {
    final rng = Random(1);
    for (final s in allSpecies) {
      final c = Catch.roll(s, rng, 1);
      expect(c.sizeCm, greaterThan(0));
      expect(c.value, greaterThan(0));
    }
  });

  test('le niveau augmente avec l\'XP', () {
    final p = Player()..xp = 0;
    expect(p.level, 1);
    p.xp = 1000;
    expect(p.level, greaterThan(5));
  });
}
