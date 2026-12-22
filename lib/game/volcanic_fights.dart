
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
            ? (bossRank(fish.s) >= 2 ? 16 : (bossRank(fish.s) >= 1 ? 14 : 12))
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
  double get _secondBar => _hits / _goalHits;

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
/// À chaque réussite, la rotation accélère, la zone rétrécit et se déplace.
class _VolcanicPulseRingFight extends _HuntFight {
  _VolcanicPulseRingFight(super.g, super.fish) {
    final apex = g.stats.apexMode;
    capture = 0.0;
    // Le gardien demande deux touches par coup.
    _goalHits = ((const [18, 18, 12, 21][(bossRank(fish.s) - 3).clamp(0, 3)] + (apex ? (_double ? 2 : 4) : 0)) * _stamina).round();
    _maxTimer = (apex ? 37.0 : 40.0) * _stamina;
    _timer = _maxTimer;
    _baseSpeed = (0.46 + ((bossRank(fish.s) - 3) / 3).clamp(0.0, 1.0) * 0.14) * (apex ? 1.32 : 1.0);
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
  int _lastPhase = 1;
  double _armDelay = 0.28;
  bool _armed = false;

  /// Surprise du boss : la tortue a une aiguille très rapide et une zone large, la raie cache de cendre l'approche
  /// de l'or, le gardien a deux zones à toucher dans l'ordre, le requin accélère d'un coup à mi-tour.
  bool get _turtle => fish.s.id == 'boss_tortue_caldeira';
  bool get _ash => fish.s.id == 'boss_raie_cendre';
  bool get _double => fish.s.id == 'boss_golem_orichalque';
  bool get _burst => fish.s.id == 'boss_requin_obsidienne';

  /// Gardien : deuxième zone, et si la première est déjà touchée.
  double _second = 0;
  bool _half = false;
  double _paceAt(double pos) => _speed * (_turtle ? 1.6 : 1) * (_burst ? (pos % 1 >= 0.5 ? 1.6 : 0.8) : 1);

  @override
  Offset? ideal() {
    if (!_armed) return Offset(g.size.x / 2, 500);
    var at = _pos;
    for (var i = 0; i < 6; i++) {
      at += _paceAt(at) * _ForgeFight.lead / 6;
    }
    final goal = _half ? _second : _zoneStart;
    return _pause <= 0 && _inArc(at, goal + _zoneWidth * 0.3, _zoneWidth * 0.45) ? Offset(g.size.x / 2, 500) : null;
  }

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.56 : 0.74)).clamp(0.14, 0.24);
    return (startW - _hits / _stamina * (_apex ? 0.009 : 0.008)).clamp(_apex ? 0.048 : 0.064, 0.24) * (_turtle ? 1.7 : 1);
  }

  void _pickZone() {
    _half = false;
    _pickFirst();
    // La deuxième zone vient toujours après la première, sans la toucher.
    _second = (_zoneStart + _zoneWidth + 0.14 + 0.22 * g.rng.nextDouble()) % 1.0;
  }

  void _pickFirst() {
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
  double get _secondBar => _hits / _goalHits;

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
    if (_pause > 0) return;
    // Accélération avec la barre.
    _speed = min(1.28, _baseSpeed + _hits / _stamina * 0.025);
    if (_double && !_half && _inArc(_pos, _zoneStart, _zoneWidth)) {
      _half = true;
      Feel.medium();
      Feel.play(Sfx.clic);
    } else if (_inArc(_pos, _double ? _second : _zoneStart, _zoneWidth) && (!_double || _half)) {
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
    _goalHits = (((bossRank(fish.s) >= 7 ? 22 : 18) + (apex ? 4 : 0)) * _stamina).round();
    _maxTimer = (apex ? 37.0 : 40.0) * _stamina * (_twin ? 1.15 : 1);
    _timer = _maxTimer;
    _baseSpeed = (_twin ? 0.9 : 1) * (0.42 + ((bossRank(fish.s) - 6) / 2).clamp(0.0, 1.0) * 0.10) * (apex ? 1.32 : 1.0);
    _speed = _baseSpeed;
    _zoneStart = 0.48;
    _fake = 0.2;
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
  int _lastPhase = 1;
  bool _armed = false;

  /// Surprise du boss : l'hydre a une deuxième aiguille qui ne compte pas (celle de l'autre tête, elles échangent
  /// à chaque touche), la zone du kraken glisse pendant qu'on vise, Ignis a une fausse zone rouge qui brûle.
  bool get _twin => fish.s.id == 'boss_hydre_soufre';
  bool get _slide => fish.s.id == 'boss_kraken_lave';
  bool get _burn => fish.s.id == 'boss_ignis_leviathan';
  double _other = 0.5, _fake = 0;

  @override
  Offset? ideal() {
    if (!_armed) return Offset(g.size.x / 2, 500);
    final at = _pos + _dir * _speed * _ForgeFight.lead;
    return _pause <= 0 && _inArc(at, _zoneStart + _zoneWidth * 0.28, _zoneWidth * 0.45) ? Offset(g.size.x / 2, 500) : null;
  }

  bool get _apex => g.stats.apexMode;
  int get _phase => _hits >= (_goalHits * 0.7).ceil() ? 3 : (_hits >= (_goalHits * 0.35).ceil() ? 2 : 1);

  double get _zoneWidth {
    final startW = (g.stats.thermalZone * (_apex ? 0.54 : 0.72)).clamp(0.14, 0.23);
    return (startW - _hits / _stamina * (_apex ? 0.008 : 0.007)).clamp(_apex ? 0.048 : 0.062, 0.23) * (_twin ? 1.2 : 1);
  }

  /// Trois cassures en zigzag à travers l'anneau.
  void _drawCracks(Canvas canvas, Offset c, double r, double from, double sweep) {
    Offset at(double a, double d) => c + Offset(cos(a), sin(a)) * (r + d);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF26120E);
    for (final k in const [0.18, 0.5, 0.82]) {
      final a = from + sweep * k;
      canvas.drawPath(
          Path()
            ..addPolygon([at(a - 0.02, -13), at(a + 0.035, -4), at(a - 0.03, 3), at(a + 0.025, 13)], false)
            ..addPolygon([at(a + 0.035, -4), at(a + 0.075, 1)], false),
          paint);
    }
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
        // La fausse zone se met du côté d'où vient l'aiguille : on la croise avant la bonne.
        _fake = (candidate - _dir * (_zoneWidth + 0.09) + 1) % 1.0;
        return;
      }
    }
    _zoneStart = (_zoneStart + 0.48) % 1.0;
  }

  @override
  double get _secondBar => _hits / _goalHits;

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
    if (_pause > 0) return;
    // Inversion du sens à chaque appui, plus vite à mesure que la barre monte.
    _dir = -_dir;
    _speed = min(1.22, _baseSpeed + _hits / _stamina * 0.022);
    final burnt = _burn && _inArc(_pos, _fake, _zoneWidth);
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
      if (_twin) {
        // L'autre tête prend le relais, d'où elle se trouve.
        final mine = _pos;
        _pos = _other;
        _other = mine;
        if (!done) _teleportZone();
      }
    } else {
      errors++;
      _timer = max(0, _timer - (burnt ? 4.5 : 3.0));
      // La barre de capture reflète strictement _hits / _goalHits (ne baisse pas sur une erreur).
      shake = 0.4;
      g.flash = max(g.flash, 0.25);
      g._floaters.add(_Floater(burnt ? tr('Brûlé ! -4,5s', 'Burnt! -4.5s') : tr('Raté ! -3,0s', 'Missed! -3.0s'), g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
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
    // Zone mobile dorée. Ignis en pose une fausse, de la même couleur : seules ses fêlures la trahissent.
    final gold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24
      ..strokeCap = StrokeCap.round
      ..color = _phase >= 3 ? const Color(0xFFFF6D00) : const Color(0xFFFFD54F);
    if (_burn) {
      canvas.drawArc(rect, startBase + _fake * 2 * pi, _zoneWidth * 2 * pi, false, gold);
      _drawCracks(canvas, c, r, startBase + _fake * 2 * pi, _zoneWidth * 2 * pi);
    }
    canvas.drawArc(rect, startBase + _zoneStart * 2 * pi, _zoneWidth * 2 * pi, false, _flash > 0 ? (gold..color = const Color(0xFFFFFFFF)) : gold);
    if (_twin) {
      // L'aiguille de l'autre tête : éteinte, elle ne compte pas encore.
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
    _drawBar(canvas, w, _burn ? tr('La zone fêlée est un leurre : elle brûle !', 'The cracked zone is a decoy: it burns!') : tr('Cible mobile - chaque clic inverse le sens', 'Moving target - each tap reverses direction'));
  }
}

/// Combat du boss errant des mers volcaniques : colonnes de magma et de vapeur à esquiver, orbes bleus à toucher.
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
  final List<double> _cols = [];
  Offset? _orb;

  int get _rank => (bossRank(fish.s) - 3).clamp(0, 3);
  double get _colW => max(42.0, g.size.x * 0.14);
  double get _warn => max(0.55, 1.15 - 0.10 * _rank - 0.05 * _ramp(7));

  @override
  bool get _midRound => _state != 0;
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
    final count = min(slots - 1, 2 + (_ramp(7) + _rank) ~/ 2);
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
