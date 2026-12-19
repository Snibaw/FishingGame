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

  /// Charge double : il rebondit tout de suite d'en dessous, sous l'hameçon.
  bool _again = false;

  double get _hookScreenY => g.size.y * 0.42;
  double get _restY => g.size.y + _len * 0.12;

  // Lent au début pour comprendre, puis de plus en plus vite : à la fin, la colonne rouge
  // apparaît quand il est déjà en train de charger.
  double get _warn => max(0.08, 0.85 - 0.1 * lunges);
  double get _lungeSpeed => g.size.y * min(8.0, 2.2 + 0.55 * lunges);
  double get _rest => max(0.12, 1.3 - 0.16 * lunges);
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
        bossX += (g.hookX - bossX) * min(1.0, dt * (2.2 + 0.6 * lunges));
        bossY = _restY + sin(t * 2) * 10;
        if (stateT > _rest) {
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
            _gain(0.065, 'Esquivé !', Offset(g.hookX, _hookScreenY - 40));
            // Plus tard dans le combat, il enchaîne parfois une deuxième charge tout de suite.
            if (!_again && lunges >= 4 && g.rng.nextDouble() < min(0.7, 0.15 * (lunges - 3))) _again = true;
          }
        }
        if (bossY + _len / 2 < -40) {
          if (_again && capture < 1 && capture > 0) {
            _again = false;
            state = 1;
            stateT = 0;
            bossY = _restY;
            lockX = g.hookX;
            bossX = lockX;
          } else {
            _again = false;
            state = 3;
            stateT = 0;
            bossY = h + _len * 0.7;
            bossX = g.size.x * (0.15 + 0.7 * g.rng.nextDouble());
          }
        }
      case 3:
        bossY += (_restY - bossY) * min(1.0, dt * 3);
        if ((bossY - _restY).abs() < 8) {
          state = 0;
          stateT = 0;
        }
    }
    // Jamais de fin de combat au milieu d'une charge : on attend qu'il soit reparti.
    if (state == 0 || state == 3 || capture <= 0) _checkEnd();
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

/// Une zone rouge : là où il va mordre. Un cercle blanc se referme dessus ; quand il touche le bord rouge, il mord.
class _RedZone {
  _RedZone(this.c, this.r, this.born, this.bite);
  final Offset c;
  final double r, born, bite;
  bool done = false;
}

/// Boss profonds (450 m et plus), les plus durs : de grandes zones rouges, d'abord plusieurs d'un coup
/// puis l'une après l'autre, chacune avec son cercle qui se referme. Il faut timer : se cacher dans une zone
/// qui mordra plus tard, puis en sortir à temps. Mordu une seule fois : il s'échappe. Après chaque vague,
/// il reste sonné à sa place un court instant : on le touche pour le capturer.
class _RedZoneFight extends _HuntFight {
  _RedZoneFight(super.g, super.fish) {
    hook = Offset(g.size.x / 2, g.size.y * 0.55);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;

  /// 0 il tourne, 1 vague de zones, 2 sonné.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_RedZone> zones = [];
  final List<(Offset, double, double)> _bites = [];
  bool tapped = false;
  Offset bossAt = Offset.zero;

  double get _stunLife => max(0.75, 1.3 - 0.06 * waves);
  Rect get _area => Rect.fromLTRB(20, 170, g.size.x - 20, g.size.y - 40);

  /// Temps entre l'apparition d'une zone et sa morsure (de plus en plus court).
  double get _fuse => max(1.0, 2.0 - 0.12 * waves);

  /// Où il nage, à sa place (il ne se téléporte jamais).
  Offset get _bossPos => Offset(g.size.x / 2 + sin(t * 0.6) * g.size.x * 0.25, g.size.y * 0.62 + sin(t * 1.1) * g.size.y * 0.1);

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(_area.left, _area.right), hook.dy.clamp(_area.top, _area.bottom));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
    stateT += dt;
    for (var i = _bites.length - 1; i >= 0; i--) {
      final (c, r, a) = _bites[i];
      if (a + dt > 0.35) {
        _bites.removeAt(i);
      } else {
        _bites[i] = (c, r, a + dt);
      }
    }
    if (state != 2) bossAt = _bossPos;
    switch (state) {
      case 0:
        if (stateT > max(0.3, 0.8 - 0.05 * waves)) _startWave();
      case 1:
        for (final z in zones) {
          if (z.done || stateT < z.bite) continue;
          z.done = true;
          _bites.add((z.c, z.r, 0));
          Feel.medium();
          if ((hook - z.c).distance < z.r) {
            // Mordu une seule fois : il s'échappe.
            capture = 0;
            _bitten('Croqué !');
            break;
          }
        }
        if (capture > 0 && zones.every((z) => z.done)) {
          zones.clear();
          capture += 0.06;
          state = 2;
          stateT = 0;
          tapped = false;
          waves++;
        }
      case 2:
        if (tapped || stateT >= _stunLife) {
          state = 0;
          stateT = 0;
        }
    }
    if (state != 1 || capture <= 0) _checkEnd();
  }

  /// Une vague : plusieurs grandes zones d'un coup, puis d'autres l'une après l'autre.
  void _startWave() {
    state = 1;
    stateT = 0;
    zones.clear();
    final a = _area;
    final first = min(4, 2 + waves ~/ 2);
    final later = min(7, 2 + waves);
    final gap = max(0.28, 0.55 - 0.03 * waves);
    var bite = _fuse;
    for (var i = 0; i < first + later; i++) {
      final born = i < first ? 0.0 : (i - first + 1) * gap;
      // Celles du début mordent l'une après l'autre, les suivantes après leur propre mèche.
      bite = i < first ? _fuse + i * gap : max(bite + gap, born + _fuse);
      final r = min(a.width * 0.42, 95 + g.rng.nextDouble() * 55);
      Offset c = Offset.zero;
      for (var tries = 0; tries < 30; tries++) {
        c = Offset(a.left + g.rng.nextDouble() * a.width, a.top + g.rng.nextDouble() * a.height);
        // Pas deux zones presque au même endroit qui mordent presque en même temps.
        if (zones.every((z) => (z.bite - bite).abs() > 0.25 || (z.c - c).distance > (z.r + r) * 0.6)) break;
      }
      // Une sur trois vise l'hameçon là où il est : il faut bouger.
      if (i % 3 == 1) c = Offset(hook.dx.clamp(a.left, a.right), hook.dy.clamp(a.top, a.bottom));
      zones.add(_RedZone(c, r, born, bite));
    }
    Feel.light();
  }

  @override
  void down(Offset p) {
    if (state == 2 && !tapped && (p - bossAt).distance < max(70.0, _len * 0.3)) {
      tapped = true;
      _gain(0.14, 'Touché !', p - const Offset(0, 40));
      shake = 0.3;
      return;
    }
    target = p;
  }

  @override
  void move(Offset p) => target = p;

  @override
  void render(Canvas canvas, double w, double h) {
    final stunned = state == 2;
    final s = shake > 0 ? Offset(sin(t * 60) * 5 * shake, 0) : Offset.zero;
    if (stunned) {
      drawFishGlow(canvas, fish.s, bossAt + s, length: _len * 0.8, dir: 1, color: const Color(0xFFFFD166), alpha: 0.7);
      drawFish(canvas, fish.s, bossAt + s, length: _len * 0.8, dir: 1, wobble: 0, showMouth: false);
      for (var i = 0; i < 3; i++) {
        final a = t * 4 + i * 2 * pi / 3;
        canvas.drawCircle(bossAt + Offset(cos(a) * 34, -_len * 0.16 - 18 + sin(a) * 8), 5, Paint()..color = const Color(0xFFFFF59D));
      }
    } else {
      // Il tourne dans l'ombre, toujours à sa place.
      canvas.saveLayer(null, Paint()..color = const Color(0x66FFFFFF));
      drawFish(canvas, fish.s, bossAt, length: _len * 0.8, dir: cos(t * 0.6) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
      canvas.restore();
    }
    for (final z in zones) {
      if (z.done || stateT < z.born) continue;
      final k = ((stateT - z.born) / max(0.01, z.bite - z.born)).clamp(0.0, 1.0);
      final appear = Curves.easeOutBack.transform(((stateT - z.born) / 0.15).clamp(0.0, 1.0));
      canvas.drawCircle(z.c, z.r * appear, Paint()..color = Color.fromRGBO(255, 50, 40, 0.16 + 0.2 * k));
      canvas.drawCircle(
          z.c,
          z.r * appear,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Color.fromRGBO(255, 82, 82, k > 0.8 ? 0.6 + 0.4 * sin(t * 30) : 0.9));
      // Cercle extérieur qui se referme : quand il touche le rouge, ça mord.
      canvas.drawCircle(
          z.c,
          z.r + (1 - k) * z.r * 1.1,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xDDFFFFFF));
    }
    // Morsure : un éclair rouge qui s'efface.
    for (final (c, r, a) in _bites) {
      final k = a / 0.35;
      canvas.drawCircle(c, r * (1 + 0.15 * k), Paint()..color = Color.fromRGBO(255, 40, 30, 0.55 * (1 - k)));
    }
    _drawBar(canvas, w, stunned ? 'Il est sonné : touche-le !' : 'Sors des zones rouges avant que le cercle blanc les touche !');
  }
}
