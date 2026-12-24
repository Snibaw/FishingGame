part of 'dive_game.dart';

/// La bulle du boss pendant la remontée, et le quitte ou double de la Ligne jumelle.
extension _Prize on DiveGame {
  /// Durée de la montée des rangs : un commun est vite dit, un gros coup se fait attendre.
  double get _bubbleTime => const [2.0, 2.2, 2.5, 3.0, 3.4, 3.8, 4.2][_bubble];
  bool get _bubbleRising => _bubble >= 0 && _bubbleAge < _bubbleTime;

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

  /// Le boss suivant qu'on peut atteindre, plus profond que [from].
  Species? _nextBoss(Species from) {
    if (!stats.cards.bosses) return null;
    final beaten = stats.apexMode ? stats.apexBossesBeaten : stats.cards.bossesBeaten;
    final open = [
      for (final b in _realmBosses)
        if (b.minDepth > max(from.minDepth, hookY / ppm) &&
            !beaten.contains(b.id) &&
            !_bossSpawned.contains(b.id) &&
            (b.minDepth < trenchDepth || stats.hull) &&
            (b.minDepth < abyssDepth || stats.abyssOpen))
          b,
    ]..sort((a, b) => a.minDepth.compareTo(b.minDepth));
    return open.firstOrNull;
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
    _dropTo = max(hookY, (next.minDepth - 8) * ppm);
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
      _bubble = rollBubble(rng, pity: stats.cards.bubblePity, boost: _doubling != null ? stats.cards.twinBoost : 1);
      _bubbleAge = 0;
      _bubbleStep = 0;
    }
    _bubbleAge += dt;
    // Chaque cran franchi s'entend, de plus en plus fort.
    final step = _bubbleShown;
    if (step > _bubbleStep) {
      _bubbleStep = step;
      flash = max(flash, 0.1 + 0.05 * step);
      step >= bubbleEpic ? Feel.heavy() : Feel.medium();
      Feel.play(step >= bubbleEpic ? Sfx.parfait : Sfx.combo);
    }
  }

  /// Le rang affiché à cet instant : il grimpe cran par cran jusqu'au bon.
  int get _bubbleShown {
    final k = (_bubbleAge / (_bubbleTime * 0.85)).clamp(0.0, 1.0);
    return min(_bubble, (k * (_bubble + 1)).floor());
  }

  void _skipBubble() {
    if (_bubbleAge < _bubbleTime - 0.35) _bubbleAge = _bubbleTime - 0.35;
  }

  void _popBubble() {
    _bubbleAge = max(_bubbleAge, _bubbleTime);
    flash = max(flash, 0.4);
    Feel.play(_bubble >= bubbleEpic ? Sfx.legendaire : Sfx.pieces);
  }

  /// Le milieu du corps du boss pendu, à l'écran.
  Offset _bubbleCenter(SwimmingFish f) {
    final onTwin = f == _trophy;
    final len = onTwin ? _trophyLength : _hangLength(f);
    final mouth = onTwin ? twinHook : Offset(hookX, hookY) + _hangOffset(max(0, caughtFish.indexOf(f)));
    final m = fishMouthOffset(f.s, len), a = _hangAngle(f);
    return mouth - Offset(m.dx * cos(a) - m.dy * sin(a), m.dx * sin(a) + m.dy * cos(a)) - Offset(0, camY);
  }

  void _drawBubble(Canvas canvas, double w, double h) {
    final f = _bubbleBoss;
    if (_bubble < 0 || f == null || _boss != null || (phase != DivePhase.ascending && phase != DivePhase.done)) return;
    final rank = _bubbleShown, tier = bubbleTiers[rank];
    final len = f == _trophy ? _trophyLength : _hangLength(f);
    final c = _bubbleCenter(f);
    final grown = Curves.easeOutBack.transform((_bubbleAge / 0.35).clamp(0.0, 1.0));
    final radius = len * (0.52 + 0.04 * rank) * grown;
    if (phase == DivePhase.done) {
      // Éclatée : des gouttes de sa couleur partent tout autour.
      final k = (1 - endDelay / 1.4).clamp(0.0, 1.0);
      final drop = Paint()..color = tier.color.withValues(alpha: 1 - k);
      for (var i = 0; i < 18; i++) {
        final a = i * pi / 9;
        canvas.drawCircle(c + Offset(cos(a), sin(a)) * (radius + 110 * k), (4 + rank) * (1 - k), drop);
      }
    } else {
      // Elle tremble tant qu'elle monte, plus fort à chaque cran.
      final shiver = _bubbleRising ? sin(clock * 40) * (1 + rank) * 0.8 : 0.0;
      final at = c + Offset(shiver, 0);
      canvas.drawCircle(at, radius, Paint()..color = tier.color.withValues(alpha: 0.16 + 0.03 * rank));
      canvas.drawCircle(
          at,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 + rank * 0.7
            ..color = tier.color);
      canvas.drawArc(
          Rect.fromCircle(center: at, radius: radius * 0.82),
          pi * 1.1,
          pi * 0.3,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xCCFFFFFF));
    }
    // L'étiquette reste dans son cadre, au-dessus de la prise.
    final box = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h * 0.17), width: 230, height: 92), const Radius.circular(18));
    canvas.drawRRect(box, Paint()..color = const Color(0xF2FFFDF7));
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = tier.color);
    final top = box.top;
    _text(canvas, tier.name.text, Offset(w / 2, top + 8), size: 17, bold: true, center: true, color: const Color(0xFF0F8EA0), shadow: false);
    _text(canvas, '×${tier.shown}', Offset(w / 2, top + 28), size: 32, bold: true, center: true, color: const Color(0xFF123C4C), shadow: false);
    if (tier.odds > 0) {
      _text(canvas, tr('1 chance sur ${tier.odds}', '1 in ${tier.odds} chance'), Offset(w / 2, top + 68), size: 13, center: true, color: const Color(0xFF4F7380), shadow: false);
    }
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
