import 'dart:convert';
import 'dart:math';

import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/titles.dart';
import 'package:fishing_evolved/data/town.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/data/zones.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/state/visit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// Joueur niveau 60 après 20 ascensions, riche, avec tout le port construit.
  Player rich({int ascensions = 20}) {
    final p = Player()..ascensions = ascensions;
    while (p.level < 60) {
      final (cur, need) = p.levelProgress;
      p.xp += need - cur;
    }
    p.cards.addAll(sailorPlace.keys);
    for (final x in Place.values) {
      p.gold = Upgrade.maxSafeGold;
      p.town.build(x);
    }
    return p;
  }

  DateTime later(double h) => DateTime.now().add(Duration(minutes: (h * 60).round()));

  test('les lieux s\'ouvrent avec le niveau puis les ascensions', () {
    final p = Player();
    expect(Place.values.where(p.town.open), isEmpty);
    final q = rich(ascensions: 0);
    expect(Place.values.where(q.town.open), Place.values.where((x) => x.ascensions == 0));
    expect(Place.values.where((x) => x.works).every((x) => rich().town.has(x)), isTrue);
  });

  test('chaque récolte donne sa ressource, plafonnée à 12 h au plus', () {
    final p = rich();
    for (final t in p.town.places.values.where((t) => t.place != Place.criee && t.place != Place.fumoir)) {
      for (final lv in [0, TownUpgrade.maxLevel]) {
        t.levels[TownUpgrade.stock] = lv;
        expect(p.town.hours(t), lessThanOrEqualTo(12));
        final r = p.town.yieldOf(t, 1);
        expect(r.values.single, greaterThan(0), reason: '${t.place.name} $lv');
      }
      t.since.fillRange(0, t.since.length, DateTime.now().millisecondsSinceEpoch);
      final a = p.town.yieldOf(t, p.town.fill(t, 0, later(50)));
      expect(a, p.town.yieldOf(t, 1));
      final before = (p.gold, p.scales, p.pearls, p.blackNacre, p.town.shards);
      p.gold = 0;
      final got = p.town.collect(t, now: later(50), rng: Random(1));
      expect(got.gains.values.single, greaterThan(0));
      expect((p.gold, p.scales, p.pearls, p.blackNacre, p.town.shards), isNot((0, before.$2, before.$3, before.$4, before.$5)));
      expect(p.town.fill(t, 0, later(50)), closeTo(0, 0.001));
    }
  });

  test('chaque niveau d\'amélioration a un effet', () {
    for (var l = 0; l < TownUpgrade.maxLevel; l++) {
      expect(TownUpgrade.productionMult(l + 1), greaterThan(TownUpgrade.productionMult(l)));
      expect(TownUpgrade.doubleChance(l + 1), greaterThan(TownUpgrade.doubleChance(l)));
      expect(orderMinutes(l + 1), lessThan(orderMinutes(l)));
      expect(mealHours(l + 1), lessThan(mealHours(l)));
    }
  });

  test('l\'ascension relève le plafond des améliorations et garde la ville', () {
    final p = rich(ascensions: 0);
    final t = p.town.places[Place.casiers]!;
    p.gold = Upgrade.maxSafeGold;
    p.pearls = 1000000;
    while (p.town.canUpgrade(t, TownUpgrade.production)) {
      p.town.upgrade(t, TownUpgrade.production);
      p.gold = Upgrade.maxSafeGold;
    }
    expect(t.level(TownUpgrade.production), 10);
    p.ascensions = 2;
    expect(p.town.cap, 20);
    p.town.ascend();
    expect(p.town.places[Place.casiers]!.level(TownUpgrade.production), 10);
  });

  test('marins : au moins +50 %, le double chez eux, un seul travail à la fois, duos', () {
    final p = rich();
    final t = p.town.places[Place.criee]!;
    for (final id in sailorPlace.keys) {
      expect(cardById(id)?.family, CardFamily.marin);
      for (final x in Place.values) {
        expect(p.town.sailorBonusOf(id, x), greaterThanOrEqualTo(0.5));
      }
    }
    expect(sailorPlace.keys.toSet(), {for (final c in allCards) if (c.family == CardFamily.marin) c.id});
    t.levels[TownUpgrade.production] = secondPostLevel;
    final duo = Duo.values.firstWhere((d) => d.place == Place.criee);
    p.town.hire(t, 0, duo.a);
    final alone = p.town.mult(t);
    p.town.hire(t, 1, duo.b);
    expect(p.town.duoOf(t), duo);
    expect(p.town.mult(t), greaterThan(alone * 1.9));
    // Changer de lieu libère l'ancien poste.
    p.town.hire(p.town.places[Place.casiers]!, 0, duo.a);
    expect(t.posts.contains(duo.a), isFalse);
    expect(p.sailorBusy(duo.a), isTrue);
  });

  test('criée : les commandes arrivent une par une, se livrent et paient', () {
    final p = rich();
    p.town.refreshOrders(now: DateTime.now());
    expect(p.town.orders.length, 1);
    p.town.refreshOrders(now: later(5));
    expect(p.town.orders.length, 3);
    final o = p.town.orders.first;
    p.gold = 0;
    expect(p.town.deliver(o), isNull);
    for (final z in Zone.values) {
      p.town.addCrates(z, 1000);
    }
    expect(p.town.deliver(o, now: later(5))!.gains['coin'], greaterThan(0));
    expect(p.gold, greaterThan(0));
    expect(p.town.orders.contains(o), isFalse);
  });

  test('fumoir : un repas dure cinq plongées', () {
    final p = rich();
    expect(p.town.serve(Dish.cafe, now: later(24)), isTrue);
    expect(p.town.activeDish, Dish.cafe);
    for (var i = 0; i < Dish.dives; i++) {
      p.town.eatOne();
    }
    expect(p.town.activeDish, isNull);
  });

  test('carnet : cinq objectifs par lieu, un coffre une seule fois', () {
    final p = rich();
    for (final x in Place.values) {
      expect(p.town.goalsOf(x).length, 5);
    }
    final t = p.town.places[Place.casiers]!;
    p.town.visits[Place.casiers] = 20;
    p.town.hire(t, 0, sailorPlace.keys.first);
    t.levels[TownUpgrade.production] = 5;
    expect(p.town.goalReady, Place.casiers);
    p.gold = 0;
    expect(p.town.takeChest(Place.casiers)['coin'], greaterThan(0));
    expect(p.town.takeChest(Place.casiers), isEmpty);
  });

  test('la ville survit à la sauvegarde, et une ancienne partie en reçoit une vide', () async {
    // Les parties des tests précédents s'enregistrent 150 ms après coup : les laisser finir, sinon l'une d'elles écrase celle-ci.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final p = rich();
    final t = p.town.places[Place.huitres]!;
    t.levels[TownUpgrade.qualite] = 7;
    p.town.hire(t, 0, 'marin_ligne');
    p.town.refreshOrders(now: DateTime.now());
    p.town.addCrates(Zone.values.first, 12);
    p.town.shards = 4;
    p.town.visits[Place.phare] = 9;
    p.town.chestsTaken.add(Place.quai);
    p.bestiary[allSpecies[3].id] = BestiaryEntry(count: 1, bestSize: 12);
    p.town.show(fish: allSpecies[3], title: TownTitle.batisseur, closed: true);
    await p.flushSave();
    final q = Player();
    await q.load();
    expect(jsonEncode(q.town.toJson()), jsonEncode(p.town.toJson()));
    expect((q.town.closed, q.town.favourite, q.town.shownTitle), (true, allSpecies[3], TownTitle.batisseur));

    final prefs = await SharedPreferences.getInstance();
    final old = jsonDecode(prefs.getString('save_v1')!) as Map<String, dynamic>
      ..remove('town');
    await prefs.setString('save_v1', jsonEncode(old));
    final r = Player();
    await r.load();
    expect(r.town.places, isEmpty);
    expect(r.gold, p.gold);
  });

  test('visite : le port envoyé se relit, et rien d\'abîmé ne le casse', () {
    final p = rich();
    p.town.places[Place.casiers]!.levels[TownUpgrade.stock] = 23;
    p.bestiary[allSpecies[5].id] = BestiaryEntry(count: 2, bestSize: 340);
    for (final s in allSpecies.where((s) => s.boss)) {
      p.bossStars[s.id] = 7;
    }
    p.aquariumFish[0] = allSpecies[5].id;
    p.town.show(title: TownTitle.legende);
    expect(p.town.shownTitle, TownTitle.mousse, reason: 'titre pas encore gagné');
    final sent = jsonEncode(TownView.of(p));
    expect(sent.length, lessThan(8000), reason: 'le serveur refuse au-delà');
    final v = TownView.read(jsonDecode(sent) as Map<String, dynamic>);
    expect((v.level, v.ascensions, v.total(Place.casiers)), (60, 20, 23));
    expect((v.fish, v.fishCm, v.aquarium.single.$1), (allSpecies[5], 340, allSpecies[5]));
    expect(v.starTotal, p.bossStars.length * 3);
    p.town.show(closed: true);
    expect(TownView.of(p), isNull);

    final odd = TownView.read({
      'n': 'x', 'a': -4, 'l': {'futur': [1], 'casiers': ['a', 999, null, 5]}, 'b': [3, 'zeppelin'], 'k': 9, 't': null,
      'f': ['inconnu', 3], 'q': [1, ['x', '', ''], []], 'o': {'inconnu': 7},
    });
    expect((odd.level, odd.ascensions, odd.total(Place.casiers)), (0, 0, TownUpgrade.maxLevel));
    expect((odd.fish, odd.boats.length, odd.aquarium.length, odd.trophies.length), (null, 0, 0, 0));
    expect(TownView.read(const {}).levels, isEmpty);
  });

  test('coup de pouce : une caisse, ou un lieu qui avance de moitié', () {
    final p = Player()..ascensions = 3;
    p.gold = 1000000000;
    final now = DateTime(2026, 12, 23, 12);
    p.town.build(Place.huitres, now);
    final t = p.town.places[Place.huitres]!;
    expect(p.town.receiveBoost('huitres', now).place, Place.huitres);
    expect(p.town.fill(t, 0, now), closeTo(boostSpeed, 0.001));
    p.town.receiveBoost('huitres', now);
    expect(p.town.fill(t, 0, now), 1);
    // Un lieu que je n'ai pas : une caisse à la place.
    final before = p.gold;
    final got = p.town.receiveBoost('cale', now);
    expect(got.place, isNull);
    expect(p.gold, before + got.gains['coin']!);
    expect(p.town.thankBoost()['coin'], greaterThan(0));
  });
}
