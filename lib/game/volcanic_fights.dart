
part of 'dive_game.dart';

bool _inArc(double pos, double start, double width) {
  final p = ((pos % 1.0) + 1.0) % 1.0;
  final s = ((start % 1.0) + 1.0) % 1.0;
  final d = ((p - s) % 1.0 + 1.0) % 1.0;
  return d <= width;
}

/// Chronomètre bien visible au milieu du cercle + jauge de temps + compteur de coups.
void _drawRingTimer(
  Canvas canvas,
  DiveGame g,
  Offset c,
  double r, {
  required double timer,
  required double maxTimer,
  required int hits,
  required int goalHits,
  required int phase,
  required bool flash,
}) {
  final ratio = (timer / maxTimer).clamp(0.0, 1.0);
  final innerR = r * 0.54;
  // Médaillon sombre semi-transparent pour garder le chrono lisible par-dessus le poisson.
  canvas.drawCircle(
    c,
    innerR,
    Paint()..color = flash ? const Color(0xBB3E2723) : const Color(0xB8140C10),
  );
  // Anneau de chronomètre coloré (vert -> orange -> rouge pulsant).
  final timerCol = ratio > 0.55
      ? const Color(0xFF4ADE80)
      : (ratio > 0.25 ? const Color(0xFFFFB74D) : const Color(0xFFFF5252));
  canvas.drawCircle(
    c,
    innerR,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = const Color(0x44FFFFFF),
  );
  canvas.drawArc(
    Rect.fromCircle(center: c, radius: innerR),
    -pi / 2,
    ratio * 2 * pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = timerCol,
  );
  // Temps restant en gros chiffre au centre.
  final secText = '${timer.clamp(0.0, 99.9).toStringAsFixed(1).dec}\u00A0s';
  g._text(
    canvas,
    secText,
    c + const Offset(0, -18),
    size: 24,
    outline: true,
    center: true,
    color: ratio <= 0.25 ? const Color(0xFFFF8A80) : const Color(0xFFFFFFFF),
  );
  // Petite barre horizontale de temps sous le chiffre.
  final bw = innerR * 1.18;
  final bar = Rect.fromCenter(center: c + const Offset(0, 10), width: bw, height: 7);
  canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(4)), Paint()..color = const Color(0x66000000));
  canvas.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height), const Radius.circular(4)),
    Paint()..color = timerCol,
  );
  // Compteur de coups + phase.
  g._text(
    canvas,
    phase > 1 ? '$hits/$goalHits - P$phase' : '$hits/$goalHits',
    c + const Offset(0, 20),
    size: 13,
    outline: true,
    center: true,
    color: const Color(0xFFFFE082),
  );
}

/// Mécanique de capture du Monde 3 (poissons de base + boss type 1 : 50/100/150 m) :
/// Forge Thermique — maintiens pour chauffer, relâche dans la zone dorée qui rétrécit à chaque coup,
/// avec chronomètre au centre qui ne fait que descendre (malus sur erreur/surchauffe).
class _ThermalForgeFight extends _HuntFight {
  @override
  bool get exclusive => true;
  _ThermalForgeFight(super.g, super.fish) {
    final apex = g.stats.apexMode && fish.s.boss;
    capture = 0.0;
    _maxTimer = apex ? 34.0 : (fish.s.boss ? 40.0 : 15.0);
    _timer = _maxTimer;
    _goalHits = (fish.s.boss
            ? (bossRank(fish.s) >= 2 ? 16 : (bossRank(fish.s) >= 1 ? 14 : 12))
            : (fish.s.rarity.index >= Rarity.rare.index ? 4 : 3)) +
        (apex ? 4 : 0);
    _pickZone();
  }

  double _heat = 0;
  bool _holding = false;
  double _zoneStart = 0.55;
  double _flash = 0;
  double _armDelay = 0.28;
  int _hits = 0;
  int _lastPhase = 1;
  late final int _goalHits;
  late final double _maxTimer;
  late double _timer;
  bool _armed = false;

  /// Aucune trempe ratée : la prise vaut plus d'or (Trempe dorée, Maître de trempe).
  bool _clean = true;

  @override
  bool get spotless => _clean;

  bool get _apex => g.stats.apexMode && fish.s.boss;
  int get _phase => !fish.s.boss
      ? 1
      : (_hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1));

  /// Cartes et canne élargissent la zone des poissons ; celle d'un boss ne dépend que de la canne.
  double get _baseZone => fish.s.boss
      ? (g.stats.thermalZone * (_apex ? 0.56 : 0.74)).clamp(0.14, 0.34)
      : (g.stats.thermalZone * 0.90).clamp(0.14, 0.34) * (1 + g.stats.cards.forgeZone);
  double get _zoneWidth {
    final shrink = fish.s.boss ? (_apex ? 0.011 : 0.010) : 0.032;
    final minW = fish.s.boss ? (_apex ? 0.052 : 0.068) : 0.105;
    return (_baseZone - _hits * shrink).clamp(minW, 0.5);
  }

  double get _heatSpeed =>
      ((fish.s.boss ? 0.68 : (0.52 + 0.06 * fish.s.rarity.index)) + (fish.s.boss ? 0.022 : 0.04) * _hits) *
      (_apex ? 1.32 : 1.0);

  void _pickZone() {
    _zoneStart = 0.24 + g.fightRng.nextDouble() * (0.94 - 0.24 - _zoneWidth);
  }

  void _miss(String msg) {
    _heat = 0;
    // À plusieurs : pénalité réduite (1 s) pour empêcher le spam sans punir durement la latence.
    if (g.sharedFight) {
      _timer = max(0, _timer - 1.0);
      shake = 0.25;
      g._floaters.add(_Floater(msg, g.hookX, g.hookY - 30, const Color(0xFFFF8A65), big: true));
      return;
    }
    _clean = false;
    _timer = max(0, _timer - (fish.s.boss ? 3.0 : 2.6));
    // La barre de capture reflète strictement _hits / _goalHits (ne baisse pas sur une erreur).
    shake = 0.4;
    g.flash = max(g.flash, 0.25);
    g._floaters.add(_Floater(msg, g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond);
    _pickZone();
  }

  @override
  double get _secondBar => min(1.0, _hits * g.coopGain / _goalHits);

  @override
  void onSecondChance() {
    _timer = min(_maxTimer, max(_timer, 10.0));
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    if (_armDelay > 0) _armDelay = max(0, _armDelay - dt);
    if (fish.s.boss && !_armed) return;
    _timer -= dt;
    if (_timer <= 0) {
      _timer = 0;
      capture = 0;
      _checkEnd();
      return;
    }
    if (_holding) {
      _heat += _heatSpeed * dt;
      if (_heat >= 1.0) {
        _holding = false;
        _miss(tr('Surchauffe ! -3s', 'Overheating! -3s'));
      }
    } else if (_heat > 0) {
      _heat = max(0, _heat - 0.90 * dt);
    }
    if (capture >= 1) _checkEnd();
  }

  @override
  void down(Offset p) {
    if (fish.s.boss && !_armed) {
      if (_armDelay > 0) return;
      _armed = true;
      Feel.light();
      return;
    }
    _holding = true;
    Feel.light();
  }

  @override
  void move(Offset p) {}

  @override
  void up() {
    if (fish.s.boss && !_armed) return;
    if (!_holding) return;
    _holding = false;
    // Le doigt levé par un invité arrive un peu tard : la chauffe d'il y a un instant compte aussi.
    final inZone = _inArc(_heat, _zoneStart, _zoneWidth + _heatSpeed * g.netSlack);
    if (inZone) {
      _hits++;
      _flash = 1.0;
      _heat = 0;
      capture = min(1.0, _hits * g.coopGain / _goalHits);
      Feel.play(Sfx.pieces);
      if (fish.s.boss && _phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! La forge s\'embrase !', 'Phase $_phase! The forge ignites!'), 1.4, const Color(0xFFFF8A65));
      }
      final done = _hits * g.coopGain >= _goalHits;
      _gain(0, done ? tr('Parfait !', 'Perfect!') : tr('Trempe !', 'Quenched!'), Offset(g.size.x / 2, g.size.y * 0.36));
      if (done && _clean && !fish.s.boss) {
        for (final f in g.caughtFish) {
          if (!f.s.boss) f.mult *= 1 + g.stats.temperBonus;
        }
        final pc = (g.stats.temperBonus * 100).round();
        g._floaters.add(_Floater(tr('Trempe parfaite ! +$pc %', 'Perfect quench! +$pc%'), g.hookX, g.hookY - 60, const Color(0xFFFFD166), big: true));
      }
      if (!done) _pickZone();
    } else if (_heat > 0.10) {
      if (g.hitched) {
        _heat = 0;
        return;
      }
      _miss(fish.s.boss ? tr('Raté ! -3s', 'Missed! -3s') : tr('Raté ! -2,6s', 'Missed! -2.6s'));
    }
  }

  @override
  String get _hint => tr('Maintiens, puis relâche dans l\'or', 'Hold, then release in the gold');

  @override
  void arm() => _armed = true;

  @override
  void render(Canvas canvas, double w, double h) {
    final c = Offset(w / 2, h * 0.56);
    final r = min(w * 0.36, 134.0);
    final rect = Rect.fromCircle(center: c, radius: r);
    // Poisson pris au centre.
    g._drawBossFish(canvas, fish.s, c, length: min(r * 1.4, 155), dir: sin(t * 2.2) >= 0 ? 1 : -1, wobble: t * 8, showMouth: false);
    // Anneau de fond.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..color = const Color(0xCC26120E),
    );
    // Zone dorée (rétrécit à chaque coup réussi).
    const startBase = -pi / 2;
    canvas.drawArc(
      rect,
      startBase + _zoneStart * 2 * pi,
      _zoneWidth * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round
        ..color = _flash > 0 ? const Color(0xFFFFFFFF) : const Color(0xFFFFD54F),
    );
    // Arc de chauffe actif.
    if (_heat > 0.01) {
      canvas.drawArc(
        rect,
        startBase,
        _heat * 2 * pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round
          ..color = Color.lerp(const Color(0xFFFF9800), const Color(0xFFFF1744), _heat)!,
      );
    }
    // Aiguille.
    final ang = startBase + _heat * 2 * pi;
    final tip = c + Offset(cos(ang) * r, sin(ang) * r);
    canvas.drawCircle(tip, 14, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(tip, 8.5, Paint()..color = _holding ? const Color(0xFFFF5722) : const Color(0xFFFFC107));
    _drawRingTimer(canvas, g, c, r, timer: _timer, maxTimer: _maxTimer, hits: _hits, goalHits: _goalHits, phase: _phase, flash: _flash > 0.3);
    g._text(
      canvas,
      (fish.s.boss && !_armed)
          ? tr('APPUIE POUR COMMENCER', 'TAP TO START')
          : (_holding ? tr('RELÂCHE DANS L\'OR !', 'RELEASE IN THE GOLD!') : tr('MAINTIENS POUR CHAUFFER', 'HOLD TO HEAT UP')),
      Offset(w / 2, c.dy + r + 32),
      size: 14,
      outline: true,
      center: true,
      color: (fish.s.boss && !_armed) ? const Color(0xFFFFFFFF) : const Color(0xFFFFE082),
    );
    _drawBar(canvas, w);
  }
}

/// Boss moyens du Monde 3 (200–350 m) :
/// L'aiguille tourne en continu. Tape quand elle passe dans la zone dorée.
/// À chaque réussite, la rotation accélère, la zone rétrécit et se déplace.
class _VolcanicPulseRingFight extends _HuntFight {
  @override
  bool get anywhere => true;
  _VolcanicPulseRingFight(super.g, super.fish) {
    final apex = g.stats.apexMode;
    capture = 0.0;
    // Le gardien demande deux touches par coup.
    _goalHits = ((const [18, 18, 12, 21][(bossRank(fish.s) - 3).clamp(0, 3)] + (apex ? (_double || _eased ? 2 : 4) : 0)) * _stamina).round() + _added;
    _maxTimer = (apex ? 37.0 : 40.0) * _stamina;
    _timer = _maxTimer;
    _baseSpeed = (0.46 + ((bossRank(fish.s) - 3) / 3).clamp(0.0, 1.0) * 0.14) * (apex ? (_eased ? 1.15 : 1.32) : 1.0);
    _speed = _baseSpeed;
    _pickZone();
  }

  late final int _goalHits;
  late final double _maxTimer;
  late double _timer;
  late final double _baseSpeed;
  double _speed = 0.50;
  double _pos = 0;
  double _zoneStart = 0.45;
  double _flash = 0;
  /// Après une réussite, un double appui ne compte pas. L'aiguille, elle, ne s'arrête jamais : un arrêt se
  /// voyait comme un à-coup et faisait rater le coup suivant (Romain, 30/12).
  double _lock = 0;
  int _hits = 0;
  int _lastPhase = 1;
  double _armDelay = 0.28;
  bool _armed = false;

  /// Surprise du boss : la tortue a une aiguille très rapide et une zone large, la raie cache de cendre l'approche
  /// de l'or, le gardien a deux zones à toucher dans l'ordre, le requin accélère d'un coup à mi-tour.
  bool get _turtle => fish.s.id == 'boss_tortue_caldeira';
  bool get _ash => fish.s.id == 'boss_raie_cendre';
  bool get _double => fish.s.id == 'boss_golem_orichalque';
  bool get _burst => fish.s.id == 'boss_requin_obsidienne';

  /// Adoucis par Romain (raie le 24/12, requin le 25/12) : zone qui rétrécit moins, aiguille moins rapide.
  bool get _eased => _ash || _burst;

  /// Réglage de Romain en Apex seulement (1/1) : réussites en plus ou en moins.
  int get _added => !g.stats.apexMode ? 0 : (_turtle ? -3 : (_ash ? 3 : (_double ? 2 : (_burst ? 1 : 0))));

  /// Gardien : deuxième zone, et si la première est déjà touchée.
  double _second = 0;
  bool _half = false;
  double _paceAt(double pos) => _speed * (_turtle ? 1.6 : 1) * (_burst ? (pos % 1 >= 0.5 ? 1.45 : 0.8) : 1);

  @override
  Offset? ideal() {
    if (!_armed) return Offset(g.size.x / 2, 500);
    var at = _pos;
    for (var i = 0; i < 6; i++) {
      at += _paceAt(at) * _ForgeFight.lead / 6;
    }
    final goal = _half ? _second : _zoneStart;
    return _lock <= 0 && _inArc(at, goal + _zoneWidth * 0.3, _zoneWidth * 0.45) ? Offset(g.size.x / 2, 500) : null;
  }

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.56 : 0.74)).clamp(0.14, 0.24);
    // La raie cache l'approche et le requin accélère : leur zone rétrécit moins vite (presque impossibles en Apex).
    final shrink = _eased ? 0.006 : (_apex ? 0.009 : 0.008);
    final least = _apex ? (_eased ? 0.072 : 0.048) : 0.064;
    // Les boss qui ont des réussites en plus (raie, gardien, requin) : leur zone rétrécit sur toute la longueur,
    // et finit 10 % plus petite qu'avant cet ajout.
    final more = max(0, _added);
    final done = _hits / (_goalHits - 1);
    final hits = done * (_goalHits - 1 - more);
    return (startW - hits / _stamina * shrink).clamp(least, 0.24) * (_turtle ? 1.7 : (more > 0 ? 1 - 0.1 * done : 1));
  }

  void _pickZone() {
    _half = false;
    _pickFirst();
    // La deuxième zone vient toujours après la première, sans la toucher.
    _second = (_zoneStart + _zoneWidth + 0.14 + 0.22 * g.fightRng.nextDouble()) % 1.0;
  }

  void _pickFirst() {
    for (var i = 0; i < 20; i++) {
      final candidate = g.fightRng.nextDouble();
      final dist = (((candidate + _zoneWidth / 2 - _pos) % 1.0) + 1.0) % 1.0;
      if (dist >= 0.26 && dist <= 0.85) {
        _zoneStart = candidate;
        return;
      }
    }
    _zoneStart = (_pos + 0.45) % 1.0;
  }

  @override
  double get _secondBar => min(1.0, _hits * g.coopGain / _goalHits);

  @override
  void onSecondChance() {
    _timer = min(_maxTimer, max(_timer, 10.0));
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    if (_armDelay > 0) _armDelay = max(0, _armDelay - dt);
    if (!_armed) return;
    if (_lock > 0) _lock -= dt;
    _timer -= dt;
    if (_timer <= 0) {
      _timer = 0;
      capture = 0;
      _checkEnd();
      return;
    }
    _pos = (_pos + _paceAt(_pos) * dt) % 1.0;
    if (capture >= 1) _checkEnd();
  }

  @override
  void down(Offset p) {
    if (!_armed) {
      if (_armDelay > 0) return;
      _armed = true;
      Feel.light();
      return;
    }
    if (_lock > 0) return;
    // Accélération avec la barre.
    _speed = min(_eased ? 1.05 : 1.28, _baseSpeed + _hits / _stamina * 0.025);
    // À plusieurs, l'aiguille qui vient de sortir de la zone compte encore.
    final late = _paceAt(_pos) * g.netSlack;
    if (_double && !_half && _inArc(_pos, _zoneStart, _zoneWidth + late)) {
      _half = true;
      Feel.medium();
      Feel.play(Sfx.clic);
    } else if (_inArc(_pos, _double ? _second : _zoneStart, _zoneWidth + late) && (!_double || _half)) {
      _hits++;
      _flash = 1.0;
      _lock = 0.08;
      capture = min(1.0, _hits * g.coopGain / _goalHits);
      Feel.play(Sfx.pieces);
      if (_phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! Plus vite !', 'Phase $_phase! Faster!'), 1.4, const Color(0xFFFF8A65));
      }
      final done = _hits * g.coopGain >= _goalHits;
      _gain(0, done ? tr('Brisé !', 'Broken!') : tr('Touché !', 'Hit!'), Offset(g.size.x / 2, g.size.y * 0.36));
      if (!done) _pickZone();
    } else if (!g.sharedFight && !g.hitched) {
      errors++;
      _half = false;
      _timer = max(0, _timer - 2.5);
      // La barre de capture reflète strictement _hits / _goalHits (ne baisse pas sur une erreur).
      shake = 0.4;
      g.flash = max(g.flash, 0.25);
      g._floaters.add(_Floater(tr('Raté ! -2,5s', 'Missed! -2.5s'), g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
      Feel.heavy();
      Feel.play(Sfx.rebond);
    }
  }

  @override
  void move(Offset p) {}

  @override
  String get _hint => _ash
      ? tr('Tape dans l\'or, même caché par la cendre', 'Tap in gold, even hidden by ash')
      : _double
          ? tr('Deux zones dorées : la 1, puis la 2', 'Two gold zones: 1, then 2')
          : _burst
              ? tr('Tape dans l\'or. Attention, l\'aiguille accélère', 'Tap in gold. Watch out, the needle speeds up')
              : tr('Tape quand l\'aiguille est dans l\'or', 'Tap when the needle is in the gold');

  @override
  void arm() => _armed = true;

  @override
  void render(Canvas canvas, double w, double h) {
    final c = Offset(w / 2, h * 0.56);
    final r = min(w * 0.36, 134.0);
    final rect = Rect.fromCircle(center: c, radius: r);
    g._drawBossFish(canvas, fish.s, c, length: min(r * 1.4, 155), dir: sin(t * 2.6) >= 0 ? 1 : -1, wobble: t * 9, showMouth: false);
    // Anneau principal.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..color = _phase > 1 ? const Color(0xCC3B130B) : const Color(0xCC26120E),
    );
    const startBase = -pi / 2;
    // Zone cible dorée (se déplace et rétrécit).
    canvas.drawArc(
      rect,
      startBase + _zoneStart * 2 * pi,
      _zoneWidth * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round
        ..color = _flash > 0 ? const Color(0xFFFFFFFF) : (_phase > 1 ? const Color(0xFFFF9800) : const Color(0xFFFFD54F)),
    );
    if (_double) {
      // Deux zones, à toucher dans l'ordre.
      canvas.drawArc(
          rect,
          startBase + _second * 2 * pi,
          _zoneWidth * 2 * pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 24
            ..strokeCap = StrokeCap.round
            ..color = _half ? const Color(0xFFFFD54F) : const Color(0xFFB08D3A));
      for (final (i, z) in [_zoneStart, _second].indexed) {
        final a = startBase + (z + _zoneWidth / 2) * 2 * pi;
        g._text(canvas, i == 0 && _half ? '✓' : '${i + 1}', c + Offset(cos(a), sin(a)) * (r + 30) - const Offset(0, 11), size: 18, bold: true, outline: true, center: true);
      }
    }
    if (_burst) {
      // Le demi-tour où il accélère.
      canvas.drawArc(Rect.fromCircle(center: c, radius: r + 20), pi / 2, pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xAAFF5252));
    }
    // Traînée derrière l'aiguille pour la lisibilité du sens horaire.
    canvas.drawArc(
      rect,
      startBase + (_pos - 0.12) * 2 * pi,
      0.12 * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..color = const Color(0x99FF5722),
    );
    final ang = startBase + _pos * 2 * pi;
    final tip = c + Offset(cos(ang) * r, sin(ang) * r);
    canvas.drawCircle(tip, 14, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(tip, 8.5, Paint()..color = const Color(0xFFFF3D00));
    if (_ash) {
      // La cendre couvre le chemin de l'aiguille juste avant l'or.
      for (var i = 0; i < 9; i++) {
        final a = startBase + (_zoneStart - 0.04 - i * 0.032) * 2 * pi;
        final q = c + Offset(cos(a) * r + sin(t * 1.3 + i) * 4, sin(a) * r + cos(t * 1.1 + i) * 4);
        canvas.drawCircle(q, 34, Paint()..shader = Gradient.radial(q, 34, const [Color(0xFF55525A), Color(0xF24A474E), Color(0x004A474E)], const [0, 0.6, 1]));
      }
    }
    _drawRingTimer(canvas, g, c, r, timer: _timer, maxTimer: _maxTimer, hits: _hits, goalHits: _goalHits, phase: _phase, flash: _flash > 0.3);
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, c.dy + r + 32), size: 14, outline: true, center: true);
    }
    _drawBar(canvas, w);
  }
}

/// Boss profonds du Monde 3 (400 m+) :
/// L'aiguille tourne en continu et INVERSE SON SENS à chaque clic !
/// La zone dorée se déplace en permanence et rétrécit à chaque réussite.
class _VolcanicReverseRingFight extends _HuntFight {
  @override
  bool get anywhere => true;
  _VolcanicReverseRingFight(super.g, super.fish) {
    final apex = g.stats.apexMode;
    capture = 0.0;
    _goalHits = (((bossRank(fish.s) >= 7 ? 22 : 18) + (apex ? 2 : 0)) * _long).round() + _added;
    _maxTimer = (apex ? 37.0 : 40.0) * _long * (_slide && apex ? 1.04 : 1.15);
    _timer = _maxTimer;
    _baseSpeed = 0.9 * (0.42 + ((bossRank(fish.s) - 6) / 2).clamp(0.0, 1.0) * 0.10) * (apex ? 1.32 : 1.0);
    _speed = _baseSpeed;
    _zoneStart = 0.48;
  }

  late final int _goalHits;
  late final double _maxTimer;
  late double _timer;
  late final double _baseSpeed;
  double _speed = 0.45;
  double _pos = 0;
  double _dir = 1; // +1 horaire, -1 antihoraire (s'inverse à chaque clic).
  double _zoneStart = 0.48;
  double _flash = 0;
  /// Après une réussite, un double appui ne compte pas. L'aiguille, elle, ne s'arrête jamais : un arrêt se
  /// voyait comme un à-coup et faisait rater le coup suivant (Romain, 30/12).
  double _lock = 0;
  double _armDelay = 0.28;
  int _hits = 0;
  int _lastPhase = 1;
  bool _armed = false;

  /// Surprise du boss : l'hydre n'a que l'inversion, pour l'apprendre. La zone du kraken glisse pendant qu'on vise,
  /// Ignis a une deuxième aiguille qui ne compte pas : elles échangent leur rôle à chaque touche.
  bool get _slide => fish.s.id == 'boss_kraken_lave';
  bool get _twin => fish.s.id == 'boss_ignis_leviathan';
  double _other = 0.5;

  /// L'hydre en Apex demande plus de réussites : le chrono suit, et la vitesse comme la zone finissent pareil.
  double get _long => _stamina * (g.stats.apexMode && fish.s.id == 'boss_hydre_soufre' ? 1.18 : 1);

  /// En Apex, l'hydre et le kraken demandent 2 réussites de plus (Romain, 1/1).
  int get _added => g.stats.apexMode && !_twin ? 2 : 0;

  /// Réussites qui comptent pour la vitesse et la zone : les ajoutées s'étalent sur tout le combat, la dernière
  /// étape garde la même difficulté, 2 réussites plus loin.
  double get _progress => _hits * (_goalHits - 1 - _added) / (_goalHits - 1);

  @override
  Offset? ideal() {
    if (!_armed) return Offset(g.size.x / 2, 500);
    final at = _pos + _dir * _speed * _ForgeFight.lead;
    return _lock <= 0 && _inArc(at, _zoneStart + _zoneWidth * 0.28, _zoneWidth * 0.45) ? Offset(g.size.x / 2, 500) : null;
  }

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.54 : 0.72)).clamp(0.14, 0.23);
    return (startW - _progress / _long * (_apex ? 0.0075 : 0.007)).clamp(_apex ? 0.052 : 0.062, 0.23) * (_twin ? 1.15 : 1.2);
  }

  /// Téléporte instantanément la zone dorée à un tout autre endroit du cercle (loin de l'ancienne et de l'aiguille).
  void _teleportZone() {
    for (var i = 0; i < 24; i++) {
      final candidate = g.fightRng.nextDouble();
      final center = (candidate + _zoneWidth / 2) % 1.0;
      final oldCenter = (_zoneStart + _zoneWidth / 2) % 1.0;
      final dOld = (center - oldCenter).abs();
      final distOld = min(dOld, 1.0 - dOld);
      final dPos = (center - _pos).abs();
      final distPos = min(dPos, 1.0 - dPos);
      if (distOld >= 0.28 && distPos >= 0.24) {
        _zoneStart = candidate;
        return;
      }
    }
    _zoneStart = (_zoneStart + 0.48) % 1.0;
  }

  @override
  double get _secondBar => min(1.0, _hits * g.coopGain / _goalHits);

  @override
  void onSecondChance() {
    _timer = min(_maxTimer, max(_timer, 10.0));
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    if (_armDelay > 0) _armDelay = max(0, _armDelay - dt);
    if (!_armed) return;
    if (_lock > 0) _lock -= dt;
    _timer -= dt;
    if (_timer <= 0) {
      _timer = 0;
      capture = 0;
      _checkEnd();
      return;
    }
    _pos = ((_pos + _dir * _speed * dt) % 1.0 + 1.0) % 1.0;
    _other = ((_other - _dir * _speed * 0.8 * dt) % 1.0 + 1.0) % 1.0;
    if (_slide) _zoneStart = (_zoneStart + sin(t * 0.9) * 0.16 * dt) % 1.0;
    if (capture >= 1) _checkEnd();
  }

  @override
  void down(Offset p) {
    if (!_armed) {
      if (_armDelay > 0) return;
      _armed = true;
      Feel.light();
      return;
    }
    if (_lock > 0) return;
    // À plusieurs, seul un appui réussi agit : un raté n'inverse rien et ne coûte rien.
    final late = _speed * g.netSlack;
    final good = _inArc(_pos, _zoneStart - (_dir < 0 ? late : 0), _zoneWidth + late);
    if ((g.sharedFight || g.hitched) && !good) return;
    // Inversion du sens à chaque appui, plus vite à mesure que la barre monte.
    _dir = -_dir;
    _speed = min(1.22, _baseSpeed + _progress / _long * (_apex ? 0.018 : 0.022));
    if (good) {
      _hits++;
      _flash = 1.0;
      _lock = 0.08;
      capture = min(1.0, _hits * g.coopGain / _goalHits);
      Feel.play(Sfx.pieces);
      if (_phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! La forge s\'emballe !', 'Phase $_phase! The forge goes wild!'), 1.4, const Color(0xFFFF5252));
      }
      final done = _hits * g.coopGain >= _goalHits;
      _gain(0, done ? tr('Vaincu !', 'Beaten!') : tr('Revers !', 'Reversed!'), Offset(g.size.x / 2, g.size.y * 0.36));
      if (_twin) {
        // L'autre aiguille prend le relais, d'où elle se trouve.
        final mine = _pos;
        _pos = _other;
        _other = mine;
      }
      // Un seul saut, après l'échange : la zone ne peut pas retomber à son ancienne place.
      if (!done) _teleportZone();
    } else {
      errors++;
      _timer = max(0, _timer - 3.0);
      // La barre de capture reflète strictement _hits / _goalHits (ne baisse pas sur une erreur).
      shake = 0.4;
      g.flash = max(g.flash, 0.25);
      g._floaters.add(_Floater(tr('Raté ! -3,0s', 'Missed! -3.0s'), g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
      Feel.heavy();
      Feel.play(Sfx.rebond);
      // La zone change de place à chaque appui, raté compris.
      _teleportZone();
    }
  }

  @override
  void move(Offset p) {}

  @override
  String get _hint => _twin
      ? tr('Seule l\'aiguille blanche compte : tape dans l\'or', 'Only the white needle counts: tap in gold')
      : _slide
          ? tr('Tape dans l\'or : la zone glisse, l\'aiguille repart à l\'envers', 'Tap in gold: the zone slides, the needle reverses')
          : tr('Tape dans l\'or : l\'aiguille change de sens', 'Tap in gold: the needle reverses');

  @override
  void arm() => _armed = true;

  @override
  void render(Canvas canvas, double w, double h) {
    final c = Offset(w / 2, h * 0.56);
    final r = min(w * 0.36, 134.0);
    final rect = Rect.fromCircle(center: c, radius: r);
    g._drawBossFish(canvas, fish.s, c, length: min(r * 1.4, 155), dir: _dir >= 0 ? 1 : -1, wobble: t * 10, showMouth: false);
    // Anneau principal.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..color = _phase >= 3 ? const Color(0xCC4A0E0E) : const Color(0xCC26120E),
    );
    const startBase = -pi / 2;
    // Zone mobile dorée.
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..strokeCap = StrokeCap.round
      ..color = _phase >= 3 ? const Color(0xFFFF6D00) : const Color(0xFFFFD54F);
    canvas.drawArc(rect, startBase + _zoneStart * 2 * pi, _zoneWidth * 2 * pi, false, _flash > 0 ? (gold..color = const Color(0xFFFFFFFF)) : gold);
    if (_twin) {
      // La deuxième aiguille : éteinte, elle ne compte pas encore.
      final a = startBase + _other * 2 * pi;
      final q = c + Offset(cos(a) * r, sin(a) * r);
      canvas.drawCircle(q, 13, Paint()..color = const Color(0xFF6D5A55));
      canvas.drawCircle(q, 7, Paint()..color = const Color(0xFF3B2A27));
    }
    // Traînée indiquant le sens actuel.
    final tailLen = 0.13 * _dir;
    canvas.drawArc(
      rect,
      startBase + (_pos - tailLen) * 2 * pi,
      tailLen * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round
        ..color = _dir > 0 ? const Color(0xAA4FC3F7) : const Color(0xAAFF4081),
    );
    final ang = startBase + _pos * 2 * pi;
    final tip = c + Offset(cos(ang) * r, sin(ang) * r);
    canvas.drawCircle(tip, 14, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(tip, 8.5, Paint()..color = _dir > 0 ? const Color(0xFF00B0FF) : const Color(0xFFFF1744));
    _drawRingTimer(canvas, g, c, r, timer: _timer, maxTimer: _maxTimer, hits: _hits, goalHits: _goalHits, phase: _phase, flash: _flash > 0.3);
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, c.dy + r + 32), size: 13, outline: true, center: true);
    }
    _drawBar(canvas, w);
  }
}
