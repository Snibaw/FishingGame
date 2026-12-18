import 'dart:math';

import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/daily.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/data/variants.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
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

  test('les variantes restent rares, et la chance les rend plus fréquentes', () {
    int count(double luck) {
      final rng = Random(3);
      var n = 0;
      for (var i = 0; i < 20000; i++) {
        if (Variant.roll(rng, luck) != Variant.normal) n++;
      }
      return n;
    }

    final base = count(1);
    expect(base, lessThan(20000 * 0.1));
    expect(count(3), greaterThan(base * 2));
  });

  test('une variante dorée vaut plus qu\'un poisson normal', () {
    final s = allSpecies.first;
    final normal = Catch.roll(s, Random(5), 1);
    final dore = Catch.roll(s, Random(5), 1, variant: Variant.dore);
    expect(dore.value, greaterThan(normal.value));
    expect(dore.scales, greaterThan(normal.scales));
  });

  test('les identifiants de cartes sont uniques et il y a 3 cartes de départ', () {
    expect(allCards.map((c) => c.id).toSet().length, allCards.length);
    expect(allCards.where((c) => c.starter).length, 3);
  });

  test('un tirage de cartes ne propose ni doublon ni carte possédée', () {
    final rng = Random(7);
    final owned = {'sonar', 'relance'};
    for (var i = 0; i < 200; i++) {
      final draw = drawCards(rng, owned, 4, levels: {'sonar': 5, 'relance': 5});
      expect(draw.map((c) => c.id).toSet().length, draw.length);
      expect(draw.any((c) => owned.contains(c.id)), isFalse);
    }
    final golden = drawCards(rng, {}, 3, noCommons: true);
    expect(golden.any((c) => c.rarity == CardRarity.commune), isFalse);
  });

  test('le premier choix de carte arrive au niveau 3 et propose les cartes de départ', () {
    final p = Player();
    expect(p.pendingCardPicks, 0);
    while (p.level < cardMilestones.first) {
      p.xp += 5;
    }
    expect(p.pendingCardPicks, 1);
    expect(p.drawCardChoice(Random(1)).every((c) => c.starter), isTrue);
  });

  test('les cartes de crochets s\'additionnent', () {
    expect(CardEffects({}).hooks, 1);
    expect(CardEffects({'double_crochet', 'crochet_sup'}).hooks, 3);
  });

  test('les défis du jour sont les mêmes toute la journée et changent le lendemain', () {
    final a = Challenge.forDay(DateTime(2026, 12, 16, 8), {'sardine'}, 50);
    final b = Challenge.forDay(DateTime(2026, 12, 16, 22), {'sardine'}, 50);
    expect(a.map((c) => c.text), b.map((c) => c.text));
    expect(a.length, 3);
    expect(a.map((c) => c.kind).toSet().length, 3);
    for (final c in a) {
      expect(c.text, isNotEmpty);
    }
  });

  test('la marée dure 5 minutes par heure', () {
    expect(Tide.at(DateTime(2026, 12, 16, 10, 2)).active, isTrue);
    expect(Tide.at(DateTime(2026, 12, 16, 10, 7)).active, isFalse);
    expect(Tide.at(DateTime(2026, 12, 16, 10, 7)).wait.inMinutes, 53);
    expect(Tide.at(DateTime(2026, 12, 16, 10, 2)).effect, isNot(Tide.at(DateTime(2026, 12, 16, 11, 2)).effect));
  });

  test('maîtrise : une étoile à 10, 50 et 100 prises', () {
    expect(masteryStars(9), 0);
    expect(masteryStars(10), 1);
    expect(masteryStars(100), 3);
    expect(masteryMult(50), closeTo(1.2, 1e-9));
  });

  test('une carte au niveau maximum ou sans niveaux ne revient plus', () {
    final rng = Random(3);
    for (var i = 0; i < 100; i++) {
      final draw = drawCards(rng, {'poumons_acier', 'sonar'}, 4, levels: {'poumons_acier': 5, 'sonar': 5});
      expect(draw.any((c) => c.id == 'poumons_acier' || c.id == 'sonar' || c.id == 'crochet_sup'), isFalse);
    }
    expect(CardEffects({'poumons_acier'}, {'poumons_acier': 2}).extraDiveTime, 8);
    expect(CardEffects({'double_crochet'}, {'double_crochet': 3}).hooks, 4);
  });

  test('pouvoirs : premier pouvoir équipé, cartes retirées jamais tirées', () {
    final p = Player();
    p.pickCard(cardById('turbo'));
    expect(p.equippedPower, 'turbo');
    p.pickCard(cardById('bouclier'));
    expect(p.equippedPower, 'turbo');
    final turbo = cardById('turbo')!;
    expect(turbo.usesAt(1), greaterThanOrEqualTo(1));
    expect(turbo.usesAt(turbo.maxLevel), greaterThanOrEqualTo(turbo.usesAt(1)));
    expect(p.divePowers.first.$1, 'turbo');
    final rng = Random(5);
    for (var i = 0; i < 200; i++) {
      for (final c in drawCards(rng, {}, 3)) {
        expect(c.retired, isFalse);
      }
    }
  });

  test('doublons + perles améliorent une carte ; ascension', () {
    final p = Player();
    p.pickCard(cardById('lest'));
    p.pickCard(cardById('lest'));
    expect(p.cardLevel('lest'), 1);
    expect(p.copiesOf('lest'), 1);
    expect(p.canUpgradeCard('lest'), isFalse);
    p.pearls = p.cardUpgradeCost('lest')!.$2;
    expect(p.canUpgradeCard('lest'), isTrue);
    p.upgradeCard('lest');
    expect(p.cardLevel('lest'), 2);
    expect(p.copiesOf('lest'), 0);
    expect(p.pearls, 0);
    while (p.level < Player.ascensionLevel) {
      p.debugLevelUp();
    }
    p.gold = 999;
    final gain = p.pearlsForAscension;
    p.ascend();
    expect(p.level, 1);
    expect(p.gold, 0);
    expect(p.pearls, gain);
    expect(p.cards.contains('lest'), isTrue);
    expect(p.nextPickIsStarter, isFalse);
    expect(p.ascensionGoldMult, 1.25);
    final choices = p.ascensionChoices(Random(1));
    expect(choices, isNotEmpty);
    p.pickAscensionCard(choices.first);
    expect(p.ascensionPickPending, isFalse);
  });

  test('cartes de zone et d\'espèce', () {
    final fx = CardEffects({'sardinier', 'roi_lagon'});
    expect(fx.valueFor(speciesById('sardine')), closeTo(2 * 1.4, 1e-9));
    expect(fx.valueFor(speciesById('thon')), 1);
    expect(allCards.where((c) => !c.retired).length, greaterThanOrEqualTo(45));
  });
}
