part of 'dive_game.dart';

/// Un combat de boss en cours (monde 1 : points faibles et rafale ; mer préhistorique : poursuite, zones rouges).
abstract class _Fight {
  void update(double dt);
  void render(Canvas canvas, double w, double h);
  void down(Offset p);
  void move(Offset p);
  void up();
}

/// Base des combats de la mer préhistorique : « on est chassé ». Une barre de capture comme
/// dans le monde 1 (pleine : il est pris, vide : il s'échappe), et aucune carte ne les rend plus faciles.
abstract class _HuntFight implements _Fight {
  _HuntFight(this.g, this.fish) : startY = g.hookY;

  final DiveGame g;
  final SwimmingFish fish;
  final double startY;
  double capture = 0.35;
  double t = 0, shake = 0;

  double get _len => min(g.size.x * 0.8, 320);
  double get _thick => max(46.0, _len * fishHeightRatio(fish.s));

  void _common(double dt) {
    t += dt;
    if (shake > 0) shake -= dt;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
  }

  void _gain(double x, String text, Offset at) {
    capture += x;
    g._floaters.add(_Floater(text, at.dx, at.dy + g.camY, const Color(0xFFFFD166), big: true));
    Feel.medium();
  }

  void _bitten(String text) {
    capture -= 0.2;
    shake = 0.5;
    g.flash = max(g.flash, 0.3);
    g._floaters.add(_Floater(text, g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond);
  }

  /// Fin du combat : renvoie true si c'est terminé.
  bool _checkEnd() {
    if (capture >= 1) {
      g._boss = null;
      g.hooked = null;
      g.flash = 0.8;
      Feel.heavy();
      Feel.play(Sfx.legendaire);
      g._showBanner('Boss vaincu !', 2.4, const Color(0xFFFFD166));
      g.phase = DivePhase.ascending;
      return true;
    }
    if (capture <= 0) {
      g._boss = null;
      for (final f in g.caughtFish) {
        g._release(f);
      }
      g.caughtFish.clear();
      g.hooked = null;
      Feel.heavy();
      Feel.play(Sfx.echappe);
      g._showBanner('Il s\'est échappé…', 2.2, const Color(0xFFFF8A80));
      g.phase = DivePhase.ascending;
      return true;
    }
    return false;
  }

  void _drawBar(Canvas canvas, double w, String hint) {
    const top = 96.0;
    g._text(canvas, fish.s.name, Offset(w / 2, top), size: 16, outline: true, center: true, color: const Color(0xFFFF8A65));
    final bar = Rect.fromLTWH(24, top + 26, w - 48, 18);
    final k = capture.clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(12)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(9)), Paint()..color = const Color(0xFF16323D));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * k, bar.height), const Radius.circular(9)),
        Paint()
          ..shader = Gradient.linear(bar.topLeft, bar.bottomLeft,
              k > 0.75 ? [const Color(0xFFFFE08A), const Color(0xFFFFB300)] : [const Color(0xFF9CF0B0), const Color(0xFF3BC46B)]));
    g._text(canvas, 'Capture', Offset(bar.center.dx, bar.top + 1), size: 13, outline: true, center: true);
    g._text(canvas, hint, Offset(w / 2, bar.bottom + 10), size: 13, outline: true, center: true, maxWidth: w - 40);
  }

  /// Le boss dessiné verticalement, la gueule vers le haut.
  void _drawUpright(Canvas canvas, Offset c, {Color? glow}) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-pi / 2);
    if (glow != null) drawFishGlow(canvas, fish.s, Offset.zero, length: _len, dir: 1, color: glow, alpha: 0.9);
    drawFish(canvas, fish.s, Offset.zero, length: _len, dir: 1, wobble: t * 8, variant: fish.variant, showMouth: false);
    canvas.restore();
  }

  @override
  void up() {}
}

/// Boss moyens (200 à 350 m) : il rôde sous l'hameçon, se prépare (lueur rouge, colonne de danger),
/// puis bondit vers le haut. On esquive en glissant sur le côté ; chaque bond esquivé le fatigue.
/// Ses bonds sont de plus en plus rapides.
class _ChaseFight extends _HuntFight {
  _ChaseFight(super.g, super.fish) {
    bossX = g.hookX;
    g.targetX = g.hookX;
  }

  /// 0 rôde, 1 se prépare, 2 bondit, 3 redescend.
  int state = 0;
  double stateT = 0, bossX = 0, bossY = 0, lockX = 0;
  bool checked = false;
  int lunges = 0;

  double get _hookScreenY => g.size.y * 0.42;
  double get _restY => g.size.y + _len * 0.12;
  double get _warn => max(0.32, 0.85 - 0.06 * lunges);
  double get _lungeSpeed => g.size.y * (2.2 + 0.18 * lunges);
  double get _hitHalf => _thick * 0.5 + 12;

  @override
  void update(double dt) {
    _common(dt);
    final h = g.size.y;
    g.hookY = startY;
    g.camY = g.hookY - _hookScreenY;
    g.hookX += (g.targetX - g.hookX) * min(1.0, dt * 14);
    g.hookX = g.hookX.clamp(14.0, g.size.x - 14.0);
    stateT += dt;
    switch (state) {
      case 0:
        // Il suit l'hameçon par en dessous, avec retard.
        bossX += (g.hookX - bossX) * min(1.0, dt * 2.2);
        bossY = _restY + sin(t * 2) * 10;
        if (stateT > max(0.5, 1.3 - 0.07 * lunges)) {
          state = 1;
          stateT = 0;
          lockX = bossX;
          Feel.light();
        }
      case 1:
        bossX += (lockX - bossX) * min(1.0, dt * 8);
        bossY = _restY - 20 * (stateT / _warn);
        if (stateT >= _warn) {
          state = 2;
          stateT = 0;
          checked = false;
          Feel.medium();
        }
      case 2:
        bossY -= _lungeSpeed * dt;
        // La gueule passe la ligne de l'hameçon : touché ou esquivé.
        if (!checked && bossY - _len / 2 < _hookScreenY) {
          checked = true;
          if ((g.hookX - lockX).abs() < _hitHalf) {
            _bitten('Croqué !');
          } else {
            lunges++;
            _gain(0.12, 'Esquivé !', Offset(g.hookX, _hookScreenY - 40));
          }
        }
        if (bossY + _len / 2 < -40) {
          state = 3;
          stateT = 0;
          bossY = h + _len * 0.7;
          bossX = g.size.x * (0.15 + 0.7 * g.rng.nextDouble());
        }
      case 3:
        bossY += (_restY - bossY) * min(1.0, dt * 3);
        if ((bossY - _restY).abs() < 8) {
          state = 0;
          stateT = 0;
        }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) => g.targetX = p.dx;

  @override
  void move(Offset p) => g.targetX = p.dx;

  @override
  void render(Canvas canvas, double w, double h) {
    if (state == 1) {
      // Colonne de danger : c'est là qu'il va bondir.
      final k = stateT / _warn;
      final col = Rect.fromLTWH(lockX - _hitHalf, 0, _hitHalf * 2, h);
      canvas.drawRect(
          col,
          Paint()
            ..shader = Gradient.linear(col.bottomCenter, col.topCenter,
                [Color.fromRGBO(255, 60, 40, 0.15 + 0.3 * k), Color.fromRGBO(255, 60, 40, 0.0)]));
      final arrow = Paint()
        ..color = Color.fromRGBO(255, 82, 82, 0.6 + 0.4 * sin(t * 25))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 2; i++) {
        final y = h * 0.62 - i * 26 - k * 30;
        canvas.drawPath(
            Path()
              ..moveTo(lockX - 18, y + 12)
              ..lineTo(lockX, y)
              ..lineTo(lockX + 18, y + 12),
            arrow);
      }
    }
    final s = shake > 0 ? Offset(sin(t * 60) * 6 * shake, 0) : Offset.zero;
    _drawUpright(canvas, Offset(bossX, bossY) + s, glow: state == 1 ? const Color(0xFFFF5252) : null);
    _drawBar(canvas, w, 'Il bondit d\'en dessous : glisse sur le côté !');
  }
}

/// Une zone rouge : là où il va mordre.
class _RedZone {
  _RedZone(this.c, this.r);
  final Offset c;
  final double r;
}

/// Boss profonds (450 m et plus), les plus durs : de grosses zones rouges couvrent l'écran,
/// l'hameçon doit en sortir avant que les mâchoires ne claquent. Ensuite le boss reste sonné
/// un court instant : on le touche pour le capturer.
class _RedZoneFight extends _HuntFight {
  _RedZoneFight(super.g, super.fish) {
    hook = Offset(g.size.x / 2, g.size.y * 0.55);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;

  /// 0 il tourne, 1 zones affichées, 2 mâchoires qui claquent, 3 sonné.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_RedZone> zones = [];
  Offset stunAt = Offset.zero;
  bool tapped = false;

  double get _warn => max(0.55, 1.25 - 0.07 * waves);
  double get _stunLife => max(0.7, 1.2 - 0.04 * waves);
  Rect get _area => Rect.fromLTRB(20, 170, g.size.x - 20, g.size.y - 40);

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(_area.left, _area.right), hook.dy.clamp(_area.top, _area.bottom));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
    stateT += dt;
    switch (state) {
      case 0:
        if (stateT > max(0.35, 0.9 - 0.05 * waves)) _spawnZones();
      case 1:
        if (stateT >= _warn) {
          state = 2;
          stateT = 0;
          Feel.heavy();
          final hit = zones.any((z) => (hook - z.c).distance < z.r);
          if (hit) {
            _bitten('Croqué !');
          } else {
            capture += 0.05;
          }
          final z = zones[g.rng.nextInt(zones.length)].c;
          final m = _len * 0.3 + 10;
          stunAt = Offset(z.dx.clamp(m, g.size.x - m), z.dy.clamp(_area.top + 30, _area.bottom - 30));
          if (hit) stunAt = Offset.infinite;
        }
      case 2:
        if (stateT >= 0.28) {
          zones.clear();
          stateT = 0;
          tapped = false;
          state = stunAt.isFinite ? 3 : 0;
          waves++;
        }
      case 3:
        if (tapped || stateT >= _stunLife) {
          state = 0;
          stateT = 0;
        }
    }
    _checkEnd();
  }

  void _spawnZones() {
    state = 1;
    stateT = 0;
    zones.clear();
    final a = _area;
    // Un coin sûr, caché parmi les zones : il y a toujours un endroit où se mettre.
    final safe = Offset(a.left + 50 + g.rng.nextDouble() * (a.width - 100), a.top + 50 + g.rng.nextDouble() * (a.height - 100));
    final n = min(7, 4 + waves ~/ 2);
    for (var tries = 0; zones.length < n && tries < 80; tries++) {
      final r = 62 + g.rng.nextDouble() * 38;
      final c = Offset(a.left + g.rng.nextDouble() * a.width, a.top + g.rng.nextDouble() * a.height);
      if ((c - safe).distance < r + 55) continue;
      zones.add(_RedZone(c, r));
    }
    // L'une d'elles vise toujours l'hameçon : il faut bouger.
    if (zones.isEmpty || (hook - safe).distance > 120 && !zones.any((z) => (hook - z.c).distance < z.r)) {
      zones.add(_RedZone(hook, 70));
    }
    Feel.light();
  }

  @override
  void down(Offset p) {
    if (state == 3 && !tapped && (p - stunAt).distance < max(60.0, _len * 0.28)) {
      tapped = true;
      _gain(0.18, 'Touché !', p - const Offset(0, 40));
      shake = 0.3;
      return;
    }
    target = p;
  }

  @override
  void move(Offset p) => target = p;

  @override
  void render(Canvas canvas, double w, double h) {
    // Le boss tourne au loin, dans l'ombre, entre deux attaques.
    if (state <= 1) {
      final c = Offset(w / 2 + sin(t * 0.7) * w * 0.3, h * 0.6 + sin(t * 1.3) * h * 0.15);
      canvas.saveLayer(null, Paint()..color = const Color(0x66FFFFFF));
      drawFish(canvas, fish.s, c, length: _len * 0.8, dir: cos(t * 0.7) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
      canvas.restore();
    }
    for (final z in zones) {
      final k = state == 1 ? (stateT / _warn).clamp(0.0, 1.0) : 1.0;
      canvas.drawCircle(z.c, z.r, Paint()..color = Color.fromRGBO(255, 50, 40, 0.18 + 0.22 * k));
      canvas.drawCircle(
          z.c,
          z.r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Color.fromRGBO(255, 82, 82, 0.7 + 0.3 * sin(t * 20)));
      // Anneau qui se resserre : quand il touche le bord, ça claque.
      if (state == 1) {
        canvas.drawCircle(
            z.c,
            z.r + (1 - k) * 60,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..color = const Color(0xCCFFFFFF));
      }
      if (state == 2) _drawJaws(canvas, z, (stateT / 0.28).clamp(0.0, 1.0));
    }
    if (state == 3) {
      final s = shake > 0 ? Offset(sin(t * 60) * 5 * shake, 0) : Offset.zero;
      drawFishGlow(canvas, fish.s, stunAt + s, length: _len * 0.6, dir: 1, color: const Color(0xFFFFD166), alpha: 0.7);
      drawFish(canvas, fish.s, stunAt + s, length: _len * 0.6, dir: 1, wobble: 0, showMouth: false);
      // Étoiles de sonné.
      for (var i = 0; i < 3; i++) {
        final a = t * 4 + i * 2 * pi / 3;
        final p = stunAt + Offset(cos(a) * 34, -_len * 0.12 - 18 + sin(a) * 8);
        canvas.drawCircle(p, 5, Paint()..color = const Color(0xFFFFF59D));
      }
    }
    _drawBar(canvas, w, state == 3 ? 'Il est sonné : touche-le !' : 'Sors des zones rouges avant qu\'il morde !');
  }

  /// Deux rangées de dents qui se referment sur la zone.
  void _drawJaws(Canvas canvas, _RedZone z, double k) {
    final gap = z.r * (1 - k);
    final tooth = Paint()..color = const Color(0xFFFFF8E1);
    final jaw = Paint()..color = const Color(0xFF4E1A1A);
    for (final sgn in [-1.0, 1.0]) {
      final y = z.c.dy + sgn * gap;
      canvas.drawRect(Rect.fromLTRB(z.c.dx - z.r, sgn < 0 ? y - 14 : y, z.c.dx + z.r, sgn < 0 ? y : y + 14), jaw);
      for (var i = 0; i < 6; i++) {
        final x = z.c.dx - z.r + (i + 0.5) * z.r / 3;
        canvas.drawPath(
            Path()
              ..moveTo(x - 9, y)
              ..lineTo(x + 9, y)
              ..lineTo(x, y - sgn * 16)
              ..close(),
            tooth);
      }
    }
  }
}
