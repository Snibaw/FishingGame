part of 'dive_game.dart';

/// Mécanique de capture du Monde 3 (poissons de base + boss 50/100/150 m) :
/// Forge Thermique — maintiens pour chauffer la jauge circulaire et relâche dans la zone dorée (« Clac ! »).
class _ThermalForgeFight extends _HuntFight {
  _ThermalForgeFight(super.g, super.fish) {
    capture = fish.s.boss ? 0.25 : 0.35;
    _pickZone();
  }

  double _heat = 0;
  bool _holding = false;
  double _zoneStart = 0.55;
  double _flash = 0;
  int _hits = 0;

  double get _zoneWidth =>
      (g.stats.thermalZone * (fish.s.boss ? 0.78 : 1.0)).clamp(0.14, 0.42);
  double get _heatSpeed =>
      (fish.s.boss ? 0.78 : (0.52 + 0.08 * fish.s.rarity.index)) + 0.03 * _hits;

  void _pickZone() {
    _zoneStart = 0.28 + g.rng.nextDouble() * (0.94 - 0.28 - _zoneWidth);
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_flash > 0) _flash = max(0, _flash - dt * 3);
    capture -= (fish.s.boss ? 0.022 : 0.015) * dt;
    if (_holding) {
      _heat += _heatSpeed * dt;
      if (_heat >= 1.0) {
        _holding = false;
        _heat = 0;
        capture -= fish.s.boss ? 0.20 : 0.16;
        _bitten('Surchauffe !');
        _pickZone();
      }
    } else if (_heat > 0) {
      _heat = max(0, _heat - 0.85 * dt);
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    _holding = true;
    Feel.light();
  }

  @override
  void move(Offset p) {}

  @override
  void up() {
    if (!_holding) return;
    _holding = false;
    final inZone = _heat >= _zoneStart && _heat <= _zoneStart + _zoneWidth;
    if (inZone) {
      _hits++;
      _flash = 1.0;
      _heat = 0;
      Feel.play(Sfx.pieces);
      _gain(fish.s.boss ? 0.18 : 0.34, 'Trempe parfaite !', Offset(g.size.x / 2, g.size.y * 0.42));
      _pickZone();
    } else if (_heat > 0.12) {
      _heat = 0;
      capture -= fish.s.boss ? 0.16 : 0.12;
      _bitten('Raté !');
      _pickZone();
    }
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final c = Offset(w / 2, h * 0.56);
    final r = min(w * 0.34, 126.0);
    final rect = Rect.fromCircle(center: c, radius: r);
    // Poisson pris au centre de la forge.
    drawFish(canvas, fish.s, c, length: min(r * 1.4, 160), dir: sin(t * 2.2) >= 0 ? 1 : -1, wobble: t * 8, showMouth: false);
    // Anneau de fond.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..color = const Color(0xAA26120E),
    );
    // Arc doré (zone idéale de relâchement).
    const startBase = -pi / 2;
    canvas.drawArc(
      rect,
      startBase + _zoneStart * 2 * pi,
      _zoneWidth * 2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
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
    canvas.drawCircle(tip, 13, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(tip, 8, Paint()..color = _holding ? const Color(0xFFFF5722) : const Color(0xFFFFC107));
    g._text(
      canvas,
      _holding ? 'RELÂCHE DANS L\'OR !' : 'MAINTIENS POUR CHAUFFER',
      Offset(w / 2, c.dy + r + 32),
      size: 14,
      outline: true,
      center: true,
      color: const Color(0xFFFFE082),
    );
    _drawBar(canvas, w, 'Forge thermique : maintiens et relâche dans la zone dorée !');
  }
}

/// Boss moyens des mers volcaniques (200–350 m) : colonnes de magma/vapeur + orbes de refroidissement bleus.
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
            _bitten('Brûlé !');
            break;
          }
        }
        if (_orb != null && (hook - _orb!).distance < 34) {
          _orb = null;
          _gain(0.11, 'Refroidi !', hook - const Offset(0, 45));
        }
        if (capture > 0 && _stateT >= _erupt) {
          _waves++;
          _gain(0.055, 'Esquivé !', hook - const Offset(0, 45));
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
    drawFish(canvas, fish.s, bossAt, length: _len * 0.65, dir: cos(t * 0.8) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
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
                  [const Color(0xCCFFEB3B), const Color(0xEEFF5722), const Color(0xFFB71C1C)]));
      }
    }
    if (_orb != null) {
      final pulse = 1 + 0.12 * sin(t * 8);
      canvas.drawCircle(_orb!, 22 * pulse, Paint()..color = const Color(0x554FC3F7));
      canvas.drawCircle(_orb!, 13 * pulse, Paint()..color = const Color(0xFF4FC3F7));
      canvas.drawCircle(_orb!, 6, Paint()..color = const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w, 'Évite les geysers de magma et touche l\'orbe bleu !');
  }
}

/// Boss profonds des mers volcaniques (450–950 m) : ondes circulaires à brèche + rayons de lave rotatifs.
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
        _bitten('Onde de choc !');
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
          _bitten('Rayon de lave !');
          break;
        }
      }
    }

    if (_ringR > max(g.size.x, g.size.y) * 0.62) {
      _ringR = 30;
      _ringHit = false;
      _gapAngle = g.rng.nextDouble() * 2 * pi;
      _waves++;
      _gain(0.062 - 0.008 * _rank, 'Vague franchie !', hook - const Offset(0, 42));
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
    drawFish(canvas, fish.s, c, length: _len * 0.56, dir: 1, wobble: t * 8, showMouth: false);
    _drawBar(canvas, w, 'Passe dans la brèche et évite les rayons de lave !');
  }
}
