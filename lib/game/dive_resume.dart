part of 'dive_game.dart';

/// Reprendre une pêche après un rechargement de la page (site seulement, voir lib/state/dive_slip.dart).
///
/// Règle de Romain (30/12) : recharger ne doit jamais rien rapporter. On rend donc la pêche telle qu'elle était
/// (profondeur, air, prises, pouvoirs, barre, erreurs, vies, temps), et la reprise coûte quelque chose : de l'air
/// pendant la descente, un morceau de barre au ferrage, une erreur ou une vie contre un boss. La mer, les dangers et
/// les gestes en cours d'un combat repartent à neuf.
extension DiveResume on DiveGame {
  /// L'état à garder, ou null quand cette pêche ne se reprend pas (à plusieurs, essai, finie).
  Map<String, dynamic>? snapshot() {
    if (!_ready || _ended || _trial || spectating || helpers.isNotEmpty || prologueEnd != null || stats.pitMode) return null;
    final fight = _boss;
    final reeling = phase == DivePhase.reeling && fight is! _LandFight;
    final waiting = {
      for (final b in _bossQueue) b.id,
      for (final f in fishes)
        if (f.s.boss && !f.wanderer && !caughtFish.contains(f)) f.s.id,
    };
    double cents(double v) => (v * 100).roundToDouble() / 100;
    return {
      'phase': phase == DivePhase.descending ? 'd' : (reeling ? 'f' : 'r'),
      'y': (hookY / 50).round() * 50.0,
      'max': (maxDepthPx / 50).round() * 50.0,
      'air': timeLeft.floor(),
      'prises': [
        for (final f in caughtFish) [f.s.id, f.variant.index, f.mutation.index, f.mult, f.twin, f.wanderer ? 1 : 0],
      ],
      'coffres': [for (final c in chests) if (c.taken && !c.dropped) [c.tier.index, c.y]],
      'coffre_bonus': chestBonus,
      'butin': lootMult,
      'combo': bestCombo,
      'esquives': perfectDodges,
      'bancs': schoolsCrossed,
      'pouvoirs': [for (final p in slots) p.uses],
      'chances': secondChancesLeft,
      'sauve': secondChanceUsed,
      'coupes': cutsLeft,
      'ricochets': ricochetsLeft,
      'coups': freeHitsLeft,
      'dore': _goldenNext,
      'jumeau': _twinNext,
      'filet': _netBag,
      'elan': cents(boosts.elan),
      'boosts': boosts._used,
      'errant_fait': _wandererDone,
      'requin': _shark < 0 ? -1 : (_shark < 0.95 ? 0 : 3),
      'avale': _hookEaten,
      'boss_vus': _bossSpawned.difference(waiting).toList()..sort(),
      'boss_attente': waiting.toList()..sort(),
      'bulle': _bubble,
      'bulle_bonus': _bubbleBoost,
      'double': _doubling?.id,
      'resultat': _result(_bossResult),
      'premier': _result(_firstResult),
      if (reeling) 'ferrage': cents(reelProgress),
      if (reeling && fight != null) ...{
        'barre': cents(fight.capture),
        'erreurs': switch (fight) { _BossFight b => b.errors, _HuntFight h => h.errors, _ => 0 },
        'duree': _bossSeconds.floor(),
        'extra': switch (fight) {
          _BreakerFight b => [b._lives, ...b._seg],
          _DuelFight d => [d._lives, d._act],
          _LivesFight l => [l._lives],
          _ThermalForgeFight v => [v._hits, v._timer.floor()],
          _VolcanicPulseRingFight v => [v._hits, v._timer.floor()],
          _VolcanicReverseRingFight v => [v._hits, v._timer.floor()],
          _ => const <num>[],
        },
      },
    };
  }

  List<Object>? _result(BossResult? r) => r == null ? null : [r.id, r.won, r.errors, r.seconds, r.apex, r.rescued];

  BossResult? _readResult(Object? raw) => switch (raw) {
        [String id, bool won, num errors, num seconds, bool apex, bool rescued] =>
          BossResult(id, won: won, errors: errors.toInt(), seconds: seconds.toDouble(), apex: apex, rescued: rescued),
        _ => null,
      };

  /// Remet la pêche où [s] l'a laissée. À appeler une fois le jeu chargé.
  void restore(Map<String, dynamic> s) {
    if (!_ready) _init();
    double n(String key) => (s[key] as num).toDouble();
    int i(String key) => (s[key] as num).toInt();
    List<dynamic> list(String key) => s[key] as List<dynamic>;

    hookY = n('y');
    maxDepthPx = n('max');
    camY = hookY - size.y * 0.36;
    _fastDropT = 0;
    _fastDropDur = 0;
    _prevDepth = hookY / ppm;
    zone = Zone.at(hookY / ppm, realm);
    fishes.clear();
    timeLeft = n('air');
    nextSpawnY = hookY + stats.descentSpeed * ppm * 0.6 + 30;
    for (final [id as String, v as int, m as int, mult as num, twin as int, wanderer as int] in list('prises').cast<List<dynamic>>()) {
      final ref = stats.wandererId;
      final species = wanderer == 1 ? (ref == null ? skeletonBoss : skeletonLike(speciesById(ref))) : speciesById(id);
      final f = SwimmingFish(species, hookX, hookY + 30, 1, species.speed * 0.5, min(species.length * 0.75, size.x * 0.62),
          variant: Variant.values[v], mutation: Mutation.values[m])
        ..mult = mult.toDouble()
        ..twin = twin
        ..wanderer = wanderer == 1;
      fishes.add(f);
      caughtFish.add(f);
    }
    for (final [tier as int, y as num] in list('coffres').cast<List<dynamic>>()) {
      chests.add(Chest(ChestTier.values[tier], hookX, y.toDouble())..taken = true);
    }
    chestBonus = n('coffre_bonus');
    lootMult = n('butin');
    bestCombo = i('combo');
    perfectDodges = i('esquives');
    schoolsCrossed = i('bancs');
    final uses = list('pouvoirs');
    for (var k = 0; k < min(uses.length, slots.length); k++) {
      slots[k].uses = uses[k] as int;
    }
    secondChancesLeft = i('chances');
    secondChanceUsed = s['sauve'] as bool;
    cutsLeft = i('coupes');
    ricochetsLeft = i('ricochets');
    freeHitsLeft = i('coups');
    _goldenNext = n('dore');
    _twinNext = i('jumeau');
    _netBag = s['filet'] as bool;
    boosts.elan = n('elan');
    boosts._used = i('boosts');
    // Plus de boss errant tiré pour cette pêche : il ne s'en tire pas un nouveau.
    _wandererDone = (s['errant_fait'] as bool) || stats.wandererId == null;
    _shark = n('requin');
    _hookEaten = s['avale'] as bool;
    if (_shark >= 0) Sprites.loadShark();
    _bossSpawned.addAll(list('boss_vus').cast<String>());
    for (final id in list('boss_attente').cast<String>()) {
      _bossSpawned.add(id);
      _bossQueue.add(speciesById(id));
    }
    _bubble = i('bulle');
    _bubbleBoost = n('bulle_bonus');
    if (s['double'] case final String id) _doubling = speciesById(id);
    _bossResult = _readResult(s['resultat']);
    _firstResult = _readResult(s['premier']);
    // Le premier boss battu pend au deuxième hameçon ; au ferrage, celui qu'on combat n'y est pas encore.
    final bosses = [for (final f in caughtFish) if (f.s.boss) f];
    if (stats.cards.twinBoost > 0 && bosses.length > (s['phase'] == 'f' ? 1 : 0)) _trophy = bosses.first;

    switch (s['phase']) {
      case 'r':
        phase = DivePhase.ascending;
      case 'f' when caughtFish.isNotEmpty:
        _startFinalReel();
        final progress = (s['ferrage'] as num).toDouble();
        reelProgress = max(min(progress, 0.05), progress - 0.2);
        _restoreFight(s);
      default:
        timeLeft = max(min(timeLeft, 1.0), timeLeft - stats.diveTime * 0.1);
    }
    _showBanner(tr('Pêche reprise', 'Fishing resumed'), 2.2, const Color(0xFFFFD166));
  }

  void _restoreFight(Map<String, dynamic> s) {
    final fight = _boss;
    if (fight == null || s['barre'] == null) return;
    final saved = (s['barre'] as num).toDouble(), errors = (s['erreurs'] as num).toInt() + 1;
    // La reprise coûte un cinquième de la barre, sans jamais la remonter.
    final less = max(min(saved, 0.05), saved - 0.2);
    final extra = (s['extra'] as List<dynamic>).cast<num>().map((v) => v.toInt()).toList();
    _bossSeconds = (s['duree'] as num).toDouble();
    if (fight case final _BossFight b) b.errors = errors;
    if (fight case final _HuntFight h) h.errors = errors;
    switch (fight) {
      // Les combats à vies perdent une vie, pas de barre.
      case _LivesFight l when extra.isNotEmpty:
        l._lives = extra.first;
        if (l case final _BreakerFight b) {
          b._seg
            ..clear()
            ..addAll(extra.skip(1));
        }
        if (l case final _DuelFight d) d._act = extra[1];
        l.capture = saved;
        l._loseLife();
      // Les combats à coups réussis en perdent un sur cinq, et gardent leur chronomètre.
      case _ThermalForgeFight v when extra.length == 2:
        v._hits = max(0, extra[0] - max(1, v._goalHits ~/ 5));
        v._timer = extra[1].toDouble();
        v.capture = min(1.0, v._hits * coopGain / v._goalHits);
      case _VolcanicPulseRingFight v when extra.length == 2:
        v._hits = max(0, extra[0] - max(1, v._goalHits ~/ 5));
        v._timer = extra[1].toDouble();
        v.capture = min(1.0, v._hits * coopGain / v._goalHits);
      case _VolcanicReverseRingFight v when extra.length == 2:
        v._hits = max(0, extra[0] - max(1, v._goalHits ~/ 5));
        v._timer = extra[1].toDouble();
        v.capture = min(1.0, v._hits * coopGain / v._goalHits);
      default:
        fight.capture = less;
    }
  }
}
