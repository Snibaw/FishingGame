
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
  _ThermalForgeFight(super.g, super.fish) {
    final apex = g.stats.apexMode && fish.s.boss;
    capture = 0.0;
    _maxTimer = apex ? 34.0 : (fish.s.boss ? 40.0 : 15.0);
    _timer = _maxTimer;
    _goalHits = (fish.s.boss
            ? (fish.s.minDepth >= 140 ? 16 : (fish.s.minDepth >= 90 ? 14 : 12))
            : (fish.s.rarity.index >= Rarity.rare.index ? 4 : 3)) +
        (apex ? 4 : 0);
    _pickZone();
  }

  double _heat = 0;
  bool _holding = false;
  double _zoneStart = 0.55;
  double _flash = 0;
  double _pause = 0;
  double _armDelay = 0.28;
  int _hits = 0;
  int _lastPhase = 1;
  late final int _goalHits;
  late final double _maxTimer;
  late double _timer;
  bool _armed = false;

  /// Aucune trempe ratée : la prise vaut plus d'or (Trempe dorée, Maître de trempe).
  bool _clean = true;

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
    _zoneStart = 0.24 + g.rng.nextDouble() * (0.94 - 0.24 - _zoneWidth);
  }

  void _miss(String msg) {
    _clean = false;
    _heat = 0;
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
  void onSecondChance() {
    _timer = min(_maxTimer, max(_timer, 10.0));
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    if (_armDelay > 0) _armDelay = max(0, _armDelay - dt);
    if (fish.s.boss && !_armed) return;
    if (_pause > 0) {
      _pause -= dt;
      if (capture >= 1 || _timer <= 0) _checkEnd();
      return;
    }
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
    if (_pause > 0) return;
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
    final inZone = _inArc(_heat, _zoneStart, _zoneWidth);
    if (inZone) {
      _hits++;
      _flash = 1.0;
      _pause = 0.06;
      _heat = 0;
      capture = min(1.0, _hits / _goalHits);
      Feel.play(Sfx.pieces);
      if (fish.s.boss && _phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! La forge s\'embrase !', 'Phase $_phase! The forge ignites!'), 1.4, const Color(0xFFFF8A65));
      }
      final done = _hits >= _goalHits;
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
      _miss(fish.s.boss ? tr('Raté ! -3s', 'Missed! -3s') : tr('Raté ! -2,6s', 'Missed! -2.6s'));
    }
  }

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
    _drawBar(canvas, w, tr('Maintiens et relâche dans l\'or - zone rétrécit', 'Hold and release in the gold - the zone shrinks'));
  }
}

/// Boss moyens du Monde 3 (200–350 m) :
/// L'aiguille tourne en continu. Tape quand elle passe dans la zone dorée.
/// À chaque appui, la rotation accélère ; à chaque réussite, la zone rétrécit et se déplace.
class _VolcanicPulseRingFight extends _HuntFight {
  _VolcanicPulseRingFight(super.g, super.fish) {
    final apex = g.stats.apexMode;
    capture = 0.0;
    _goalHits = (fish.s.minDepth >= 340
            ? 22
            : (fish.s.minDepth >= 290 ? 20 : (fish.s.minDepth >= 240 ? 18 : 16))) +
        (apex ? 4 : 0);
    _maxTimer = apex ? 34.0 : 40.0;
    _timer = _maxTimer;
    _baseSpeed = (0.46 + ((fish.s.minDepth - 200) / 150).clamp(0.0, 1.0) * 0.14) * (apex ? 1.32 : 1.0);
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
  double _pause = 0;
  int _hits = 0;
  int _taps = 0;
  int _lastPhase = 1;
  double _armDelay = 0.28;
  bool _armed = false;

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.56 : 0.74)).clamp(0.14, 0.24);
    return (startW - _hits * (_apex ? 0.009 : 0.008)).clamp(_apex ? 0.048 : 0.064, 0.24);
  }

  void _pickZone() {
    for (var i = 0; i < 20; i++) {
      final candidate = g.rng.nextDouble();
      final dist = (((candidate + _zoneWidth / 2 - _pos) % 1.0) + 1.0) % 1.0;
      if (dist >= 0.26 && dist <= 0.85) {
        _zoneStart = candidate;
        return;
      }
    }
    _zoneStart = (_pos + 0.45) % 1.0;
  }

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
    if (_pause > 0) {
      _pause -= dt;
      if (capture >= 1 || _timer <= 0) _checkEnd();
      return;
    }
    _timer -= dt;
    if (_timer <= 0) {
      _timer = 0;
      capture = 0;
      _checkEnd();
      return;
    }
    _pos = (_pos + _speed * dt) % 1.0;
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
    if (_pause > 0) return;
    _taps++;
    // Accélération à chaque appui !
    _speed = min(1.28, _baseSpeed + _taps * 0.025);
    if (_inArc(_pos, _zoneStart, _zoneWidth)) {
      _hits++;
      _flash = 1.0;
      _pause = 0.08;
      capture = min(1.0, _hits / _goalHits);
      Feel.play(Sfx.pieces);
      if (_phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! Plus vite !', 'Phase $_phase! Faster!'), 1.4, const Color(0xFFFF8A65));
      }
      final done = _hits >= _goalHits;
      _gain(0, done ? tr('Brisé !', 'Broken!') : tr('Touché !', 'Hit!'), Offset(g.size.x / 2, g.size.y * 0.36));
      if (!done) _pickZone();
    } else {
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
    _drawRingTimer(canvas, g, c, r, timer: _timer, maxTimer: _maxTimer, hits: _hits, goalHits: _goalHits, phase: _phase, flash: _flash > 0.3);
    g._text(
      canvas,
      !_armed ? tr('APPUIE POUR COMMENCER', 'TAP TO START') : tr('TAPE DANS LA ZONE DORÉE !', 'TAP IN THE GOLDEN ZONE!'),
      Offset(w / 2, c.dy + r + 32),
      size: 14,
      outline: true,
      center: true,
      color: !_armed ? const Color(0xFFFFFFFF) : const Color(0xFFFFE082),
    );
    _drawBar(canvas, w, tr('Rotation continue - accélère à chaque appui', 'Constant spin - each tap speeds it up'));
  }
}

/// Boss profonds du Monde 3 (400 m+) :
/// L'aiguille tourne en continu et INVERSE SON SENS à chaque clic !
/// La zone dorée se déplace en permanence et rétrécit à chaque réussite.
class _VolcanicReverseRingFight extends _HuntFight {
  _VolcanicReverseRingFight(super.g, super.fish) {
    final apex = g.stats.apexMode;
    capture = 0.0;
    _goalHits = (fish.s.minDepth >= 450 ? 22 : 18) + (apex ? 4 : 0);
    _maxTimer = apex ? 34.0 : 40.0;
    _timer = _maxTimer;
    _baseSpeed = (0.42 + ((fish.s.minDepth - 400) / 100).clamp(0.0, 1.0) * 0.10) * (apex ? 1.32 : 1.0);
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
  double _pause = 0;
  double _armDelay = 0.28;
  int _hits = 0;
  int _taps = 0;
  int _lastPhase = 1;
  bool _armed = false;

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.54 : 0.72)).clamp(0.14, 0.23);
    return (startW - _hits * (_apex ? 0.008 : 0.007)).clamp(_apex ? 0.048 : 0.062, 0.23);
  }

  /// Téléporte instantanément la zone dorée à un tout autre endroit du cercle (loin de l'ancienne et de l'aiguille).
  void _teleportZone() {
    for (var i = 0; i < 24; i++) {
      final candidate = g.rng.nextDouble();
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
  void onSecondChance() {
    _timer = min(_maxTimer, max(_timer, 10.0));
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    if (_armDelay > 0) _armDelay = max(0, _armDelay - dt);
    if (!_armed) return;
    if (_pause > 0) {
      _pause -= dt;
      if (capture >= 1 || _timer <= 0) _checkEnd();
      return;
    }
    _timer -= dt;
    if (_timer <= 0) {
      _timer = 0;
      capture = 0;
      _checkEnd();
      return;
    }
    _pos = ((_pos + _dir * _speed * dt) % 1.0 + 1.0) % 1.0;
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
    if (_pause > 0) return;
    _taps++;
    // Inversion du sens + accélération à chaque appui !
    _dir = -_dir;
    _speed = min(1.22, _baseSpeed + _taps * 0.022);
    if (_inArc(_pos, _zoneStart, _zoneWidth)) {
      _hits++;
      _flash = 1.0;
      _pause = 0.08;
      capture = min(1.0, _hits / _goalHits);
      Feel.play(Sfx.pieces);
      if (_phase > _lastPhase) {
        _lastPhase = _phase;
        g._showBanner(tr('Phase $_phase ! La forge s\'emballe !', 'Phase $_phase! The forge goes wild!'), 1.4, const Color(0xFFFF5252));
      }
      final done = _hits >= _goalHits;
      _gain(0, done ? tr('Vaincu !', 'Beaten!') : tr('Revers !', 'Reversed!'), Offset(g.size.x / 2, g.size.y * 0.36));
      if (!done) _teleportZone();
    } else {
      _timer = max(0, _timer - 3.0);
      // La barre de capture reflète strictement _hits / _goalHits (ne baisse pas sur une erreur).
      shake = 0.4;
      g.flash = max(g.flash, 0.25);
      g._floaters.add(_Floater(tr('Raté ! -3,0s', 'Missed! -3.0s'), g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
      Feel.heavy();
      Feel.play(Sfx.rebond);
    }
  }

  @override
  void move(Offset p) {}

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
    canvas.drawArc(
      rect,
      startBase + _zoneStart * 2 * pi,
      _zoneWidth * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round
        ..color = _flash > 0
            ? const Color(0xFFFFFFFF)
            : (_phase >= 3 ? const Color(0xFFFF6D00) : const Color(0xFFFFD54F)),
    );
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
    g._text(
      canvas,
      !_armed
          ? tr('APPUIE POUR COMMENCER', 'TAP TO START')
          : (_dir > 0 ? tr('SENS HORAIRE ↻ - INVERSE AU CLIC', 'CLOCKWISE ↻ - REVERSES ON TAP') : tr('SENS INVERSE ↺ - INVERSE AU CLIC', 'COUNTERCLOCKWISE ↺ - REVERSES ON TAP')),
      Offset(w / 2, c.dy + r + 32),
      size: 13,
      outline: true,
      center: true,
      color: !_armed
          ? const Color(0xFFFFFFFF)
          : (_dir > 0 ? const Color(0xFF81D4FA) : const Color(0xFFFF80AB)),
    );
    _drawBar(canvas, w, tr('Cible mobile - chaque clic inverse le sens', 'Moving target - each tap reverses direction'));
  }
}

/// Conservé pour un futur monde : colonnes de magma/vapeur + orbes de refroidissement bleus.
// ignore: unused_element
class _VolcanicGeyserFight extends _HuntFight {
  _VolcanicGeyserFight(super.g, super.fish) {
    capture = 0.20;
    hook = Offset(g.size.x / 2, g.size.y * 0.45);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.5;
  }

  late Offset hook, target;
  late double camY0;
  int _state = 0; // 0 attente, 1 préavis, 2 éruption
  double _stateT = 0;
  int _waves = 0;
  final List<double> _cols = [];
  Offset? _orb;

  int get _rank => ((fish.s.minDepth - 200) / 50).round().clamp(0, 3);
  double get _colW => max(42.0, g.size.x * 0.14);
  double get _warn => max(0.55, 1.15 - 0.10 * _rank - 0.05 * _waves);
  double get _erupt => 0.75;

  @override
  void onSecondChance() {
    _cols.clear();
    _orb = null;
    _state = 0;
    _stateT = 0;
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(18, g.size.x - 18), hook.dy.clamp(160, g.size.y - 30));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
    _stateT += dt;
    switch (_state) {
      case 0:
        if (_stateT > max(0.25, 0.65 - 0.06 * _rank)) {
          _startWave();
        }
      case 1:
        if (_stateT >= _warn) {
          _state = 2;
          _stateT = 0;
          Feel.medium();
        }
      case 2:
        for (final cx in _cols) {
          if ((hook.dx - cx).abs() < _colW * 0.46) {
            capture = 0;
            _bitten(tr('Brûlé !', 'Burned!'));
            break;
          }
        }
        if (_orb != null && (hook - _orb!).distance < 34) {
          _orb = null;
          _gain(0.11, tr('Refroidi !', 'Cooled down!'), hook - const Offset(0, 45));
        }
        if (capture > 0 && _stateT >= _erupt) {
          _waves++;
          _gain(0.055, tr('Esquivé !', 'Dodged!'), hook - const Offset(0, 45));
          _cols.clear();
          _orb = null;
          _state = 0;
          _stateT = 0;
        }
    }
    if (_state == 0 || capture <= 0) _checkEnd();
  }

  void _startWave() {
    _state = 1;
    _stateT = 0;
    _cols.clear();
    final slots = max(4, (g.size.x / (_colW + 14)).floor());
    final step = g.size.x / slots;
    final count = min(slots - 1, 2 + (_waves + _rank) ~/ 2);
    final idx = List.generate(slots, (i) => i)..shuffle(g.rng);
    final taken = idx.take(count).toList();
    final safe = idx.skip(count).first;
    for (final i in taken) {
      _cols.add((i + 0.5) * step);
    }
    _orb = Offset((safe + 0.5) * step, g.size.y * (0.35 + g.rng.nextDouble() * 0.35));
    Feel.light();
  }

  @override
  void down(Offset p) => target = p;

  @override
  void move(Offset p) => target = p;

  @override
  void render(Canvas canvas, double w, double h) {
    final bossAt = Offset(w / 2 + sin(t * 0.8) * w * 0.2, h * 0.28);
    g._drawBossFish(canvas, fish.s, bossAt, length: _len * 0.65, dir: cos(t * 0.8) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
    for (final cx in _cols) {
      final r = Rect.fromLTWH(cx - _colW / 2, 150, _colW, h - 150);
      if (_state == 1) {
        final k = (_stateT / _warn).clamp(0.0, 1.0);
        canvas.drawRect(r, Paint()..color = Color.fromRGBO(255, 110, 30, 0.14 + 0.28 * k));
        canvas.drawRect(
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..color = Color.fromRGBO(255, 140, 40, 0.75));
      } else if (_state == 2) {
        canvas.drawRect(
            r,
            Paint()
              ..shader = Gradient.linear(r.topCenter, r.bottomCenter,
                  [const Color(0xCCFFEB3B), const Color(0xEEFF5722), const Color(0xFFB71C1C)], const [0, 0.45, 1]));
      }
    }
    if (_orb != null) {
      final pulse = 1 + 0.12 * sin(t * 8);
      canvas.drawCircle(_orb!, 22 * pulse, Paint()..color = const Color(0x554FC3F7));
      canvas.drawCircle(_orb!, 13 * pulse, Paint()..color = const Color(0xFF4FC3F7));
      canvas.drawCircle(_orb!, 6, Paint()..color = const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w, tr('Évite les geysers de magma et touche l\'orbe bleu !', 'Avoid the magma geysers and touch the blue orb!'));
  }
}

/// Boss profonds des mers volcaniques (450–950 m) : ondes circulaires à brèche + rayons de lave rotatifs.
/// Conservé pour un futur monde : ondes de cratère avec brèche à traverser.
// ignore: unused_element
class _VolcanicCraterFight extends _HuntFight {
  _VolcanicCraterFight(super.g, super.fish) {
    capture = 0.14;
    hook = Offset(g.size.x / 2, g.size.y * 0.75);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.5;
  }

  late Offset hook, target;
  late double camY0;
  double _ringR = 0;
  double _gapAngle = 0;
  double _beamAngle = 0;
  int _waves = 0;
  bool _ringHit = false;

  int get _rank => fish.s.minDepth >= 900 ? 2 : (fish.s.minDepth >= 650 ? 1 : 0);
  Offset get _center => Offset(g.size.x / 2, g.size.y * 0.54);
  double get _ringSpeed => 115.0 + 22 * _rank + 6 * _waves;
  double get _beamCount => (2 + _rank).toDouble();

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(18, g.size.x - 18), hook.dy.clamp(160, g.size.y - 30));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;

    final dir = _waves % 2 == 0 ? 1.0 : -1.0;
    _beamAngle += dt * (0.48 + 0.12 * _rank + (capture > 0.7 ? 0.25 : 0)) * dir;
    _ringR += _ringSpeed * dt;

    final dist = (hook - _center).distance;
    final ang = atan2(hook.dy - _center.dy, hook.dx - _center.dx);

    // Onde circulaire avec brèche.
    if (!_ringHit && (dist - _ringR).abs() < 12) {
      var diff = (ang - _gapAngle).abs() % (2 * pi);
      if (diff > pi) diff = 2 * pi - diff;
      if (diff > 0.52) {
        _ringHit = true;
        capture = 0;
        _bitten(tr('Onde de choc !', 'Shockwave!'));
      }
    }

    // Rayons de lave.
    if (dist > 34 && dist < g.size.x * 0.65) {
      final n = _beamCount.toInt();
      for (var i = 0; i < n; i++) {
        final ba = _beamAngle + i * (2 * pi / n);
        var d = (ang - ba).abs() % (2 * pi);
        if (d > pi) d = 2 * pi - d;
        if (d * dist < 10) {
          capture = 0;
          _bitten(tr('Rayon de lave !', 'Lava beam!'));
          break;
        }
      }
    }

    if (_ringR > max(g.size.x, g.size.y) * 0.62) {
      _ringR = 30;
      _ringHit = false;
      _gapAngle = g.rng.nextDouble() * 2 * pi;
      _waves++;
      _gain(0.062 - 0.008 * _rank, tr('Vague franchie !', 'Wave cleared!'), hook - const Offset(0, 42));
    }
    _checkEnd();
  }

  @override
  void down(Offset p) => target = p;

  @override
  void move(Offset p) => target = p;

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _center;
    final n = _beamCount.toInt();
    final maxR = max(w, h) * 0.62;
    for (var i = 0; i < n; i++) {
      final ba = _beamAngle + i * (2 * pi / n);
      final end = c + Offset(cos(ba) * maxR, sin(ba) * maxR);
      canvas.drawLine(c, end, Paint()..strokeWidth = 16..color = const Color(0x55FF5722));
      canvas.drawLine(c, end, Paint()..strokeWidth = 6..color = const Color(0xEEFFEB3B));
    }
    // Onde circulaire avec brèche ouverte.
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFF7043);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: _ringR),
      _gapAngle + 0.52,
      2 * pi - 1.04,
      false,
      arcPaint,
    );
    g._drawBossFish(canvas, fish.s, c, length: _len * 0.56, dir: 1, wobble: t * 8, showMouth: false);
    _drawBar(canvas, w, tr('Passe dans la brèche et évite les rayons de lave !', 'Go through the gap and avoid the lava beams!'));
  }
}
