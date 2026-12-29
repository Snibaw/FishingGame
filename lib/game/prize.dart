part of 'dive_game.dart';

/// La bulle du boss pendant la remontée, et le quitte ou double de la Ligne jumelle.
extension _Prize on DiveGame {
  /// La bulle occupe l'écran : du début de la remontée jusqu'à la fin de l'explosion.
  bool get _bubbleRunning => _bubble >= 0 && _bubbleAge < bubbleTotal(_bubble);

  double get _trophyLength => min(size.x * 0.46, 180.0);

  /// Le boss de la bulle : le dernier ramené.
  SwimmingFish? get _bubbleBoss {
    SwimmingFish? last;
    for (final f in caughtFish) {
      if (f.s.boss) last = f;
    }
    return last;
  }

  /// Vrai si ce boss, tout juste battu, va se ranger sur le deuxième hameçon.
  bool _toTwin(SwimmingFish f) => stats.cards.twinBoost > 0 && _doubling == null;

  /// La prise animée est finie : deuxième hameçon, puis la question.
  void _afterBoss(SwimmingFish f) {
    if (!_toTwin(f)) return;
    _trophy = f;
    if (_trial || prologueEnd != null || spectating || helpers.isNotEmpty || f.wanderer || f.s.id == skeletonId || _hookEaten) return;
    final next = _nextBoss(f.s);
    if (next == null) return;
    _offer = next;
    _offerT = 0;
    bannerTime = 0;
    Feel.medium();
  }

  /// Le boss qui suit [from] dans le monde, parmi ceux qu'on peut atteindre. L'ordre est celui de leurs places : la
  /// profondeur où [from] a été combattu (courant, boost, descente) ne compte pas, et un boss déjà dépassé reste le suivant.
  Species? _nextBoss(Species from) {
    if (!stats.cards.bosses) return null;
    final beaten = stats.apexMode ? stats.apexBossesBeaten : stats.cards.bossesBeaten;
    return _realmBosses
        .skip(_realmBosses.indexWhere((b) => b.id == from.id) + 1)
        .where((b) =>
            !beaten.contains(b.id) &&
            (b.minDepth < trenchDepth || stats.hull) &&
            (b.minDepth < abyssDepth || stats.abyssOpen))
        .firstOrNull;
  }

  /// Les deux boutons de la question, en bas de l'écran.
  (Rect, Rect) get _offerButtons {
    final w = min(size.x - 32, 360.0), x = (size.x - w) / 2, y = size.y * 0.66 + 92;
    final half = (w - 36) / 2;
    return (Rect.fromLTWH(x + 12, y, half, 52), Rect.fromLTWH(x + 24 + half, y, half, 52));
  }

  void _tapOffer(Offset p) {
    // Le doigt du combat traîne encore : il ne doit rien choisir.
    if (_offerT < 0.7) return;
    final (up, again) = _offerButtons;
    if (up.inflate(6).contains(p)) {
      _offer = null;
      Feel.light();
    } else if (again.inflate(6).contains(p)) {
      _goDouble(_offer!);
    }
  }

  void _goDouble(Species next) {
    _offer = null;
    _doubling = next;
    _firstResult = _bossResult;
    _bossResult = null;
    _bossSpawned.add(next.id);
    _bossQueue
      ..clear()
      ..add(next);
    // Une descente d'un trait jusqu'au-dessus de lui, l'air refait.
    _dropFrom = hookY;
    _dropTo = max(hookY, (next.minDepth - _bossLead) * ppm);
    _fastDropT = 0;
    _fastDropDur = 2.0;
    timeLeft = stats.diveTime * (stats.curses.contains('pressionMortelle') ? 0.65 : 1.0);
    fishes.removeWhere((f) => !caughtFish.contains(f));
    hazards.clear();
    chests.removeWhere((c) => !c.taken);
    nextSpawnY = _dropTo + size.y;
    hookCooldown = 0;
    phase = DivePhase.descending;
    Feel.heavy();
    Feel.play(Sfx.plouf);
  }

  /// Plus d'air avant de l'avoir touché : le combat commence quand même.
  void _forceDouble() {
    final s = _doubling!;
    _bossQueue.clear();
    final f = fishes.where((f) => f.s.id == s.id).firstOrNull ??
        SwimmingFish(s, hookX, hookY + 30, 1, s.speed * 0.5, min(s.length * 0.75, size.x * 0.62));
    if (!fishes.contains(f)) fishes.add(f);
    _hookFish(f);
  }

  void _updateBubble(double dt) {
    if (_bubble < 0) {
      // Celui qui regarde reçoit la bulle du plongeur, il n'en tire pas.
      if (_trial || prologueEnd != null || spectating || _bubbleBoss == null) return;
      _bubbleBoost = (_doubling != null ? stats.cards.twinBoost : 1) * stats.cards.epicBoost;
      _bubble = rollBubble(rng, pity: stats.cards.bubblePity, boost: _bubbleBoost, pityMax: stats.cards.pityMax);
      // Phase 2 : Bulle têtue (relance Commun) et Saut de bulle / Relique (saute un rang !).
      if (_bubble == 0 && stats.cards.bubbleRerollCommon > 0 && rng.nextDouble() < stats.cards.bubbleRerollCommon) {
        _bubble = 1;
      }
      if (stats.cards.bubbleSkipChance > 0 && rng.nextDouble() < stats.cards.bubbleSkipChance) {
        _bubble = min(bubbleTiers.length - 1, _bubble + 1);
      }
      _bubbleAge = 0;
      _bubbleHeard = -1;
      Feel.duck(true);
    }
    _bubbleAge += dt;
    _bubbleSounds();
    if (_bubbleAge >= bubbleTotal(_bubble)) Feel.duck(false);
  }

  /// Sons et vibrations tombés depuis l'image d'avant. Avant que la coque casse ou tienne, rien ne dépend du rang.
  void _bubbleSounds() {
    final from = _bubbleHeard, to = _bubbleAge, rank = _bubble;
    bool due(double at) => from < at && at <= to;
    for (var i = 0; i <= min(rank, bubbleStep.length); i++) {
      final last = i == bubbleStep.length;
      if (due(bubbleAt(i))) {
        if (i > 0) {
          Feel.bubble('bulle_casse_$i');
          i >= bubbleEpic ? Feel.heavy() : Feel.medium();
        }
        Feel.bubble('bulle_monte_$i');
      }
      if (!last && bubbleBeats.any((b) => due(bubbleAt(i) + b * bubbleStep[i]))) i >= bubbleEpic ? Feel.medium() : Feel.light();
    }
    if (due(bubbleReveal(rank))) {
      Feel.bubble('bulle_fin_$rank');
      Feel.heavy();
    }
    _bubbleHeard = to;
  }

  /// Un toucher passe : d'abord à l'explosion, puis à la fin.
  void _skipBubble() {
    // Courte garde pour ne pas avaler le dernier toucher du combat.
    if (_bubbleAge < 0.15) return;
    final reveal = bubbleReveal(_bubble);
    if (_bubbleAge < reveal - 0.05) {
      Feel.stopBubble();
      _bubbleAge = reveal - 0.05;
      _bubbleHeard = _bubbleAge;
    } else if (_bubbleAge > reveal + 0.25) {
      _bubbleAge = max(_bubbleAge, bubbleTotal(_bubble) - 0.15);
    }
  }

  /// Le milieu du corps du boss pendu, à l'écran.
  Offset _bubbleCenter(SwimmingFish f) {
    final onTwin = f == _trophy;
    final len = onTwin ? _trophyLength : _hangLength(f);
    final mouth = onTwin ? twinHook : Offset(hookX, hookY) + _hangOffset(max(0, caughtFish.indexOf(f)));
    final m = fishMouthOffset(f.s, len), a = _hangAngle(f);
    return mouth - Offset(m.dx * cos(a) - m.dy * sin(a), m.dx * sin(a) + m.dy * cos(a)) - Offset(0, camY);
  }

  void _drawOffer(Canvas canvas, double w, double h) {
    final next = _offer!;
    final pw = min(w - 32, 360.0);
    final panel = RRect.fromRectAndRadius(Rect.fromLTWH((w - pw) / 2, h * 0.66, pw, 158), const Radius.circular(22));
    canvas.drawRRect(panel, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(
        panel,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF8FDCD3));
    _text(canvas, tr('Quitte ou double ?', 'Double or nothing?'), Offset(w / 2, panel.top + 12),
        size: 22, bold: true, center: true, color: const Color(0xFF0F8EA0), shadow: false);
    _text(canvas, tr('${next.name}, à ${next.minDepth.round()} m.\nRaté, toute la pêche est perdue.', '${next.name}, at ${next.minDepth.round()} m.\nMiss it and the whole catch is lost.'),
        Offset(w / 2, panel.top + 44), size: 13, center: true, color: const Color(0xFF123C4C), shadow: false);
    final (up, again) = _offerButtons;
    void button(Rect r, String label, Color fill, Color edge) {
      final shape = RRect.fromRectAndRadius(r, const Radius.circular(14));
      canvas.drawRRect(shape.shift(const Offset(0, 4)), Paint()..color = edge);
      canvas.drawRRect(shape, Paint()..color = fill);
      _text(canvas, label, Offset(r.center.dx, r.center.dy - 10), size: 16, bold: true, center: true, shadow: false);
    }

    button(up, tr('Remonter', 'Head up'), const Color(0xFF20C3B5), const Color(0xFF11998D));
    button(again, tr('Doubler', 'Double'), const Color(0xFFFF7A59), const Color(0xFFE0573A));
  }
}
