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

  @override
  void up() {}
}

/// Une zone rouge : là où il va mordre. Un cercle blanc se referme dessus ; quand il touche le bord rouge, il mord.
class _RedZone {
  _RedZone(this.c, this.r, this.born, this.bite);
  final Offset c;
  final double r, born, bite;
  bool done = false;
}

/// Boss moyens (200 à 350 m) : des zones rouges rondes, d'abord plusieurs d'un coup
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
      final r = min(a.width * 0.3, 80 + g.rng.nextDouble() * 40);
      // Zones bien séparées (Romain) : jamais deux zones présentes en même temps qui se touchent,
      // et jamais plus de 3 à la fois, pour toujours laisser une place libre.
      bool fits(Offset c) => zones.where((z) => z.born < bite && born < z.bite).every((z) => (z.c - c).distance > z.r + r + 16);
      final alive = zones.where((z) => z.born < bite && born < z.bite).length;
      if (alive >= 3) continue;
      Offset? c;
      // Une sur trois vise l'hameçon là où il est : il faut bouger.
      final aim = Offset(hook.dx.clamp(a.left, a.right), hook.dy.clamp(a.top, a.bottom));
      if (i % 3 == 1 && fits(aim)) c = aim;
      for (var tries = 0; c == null && tries < 40; tries++) {
        final p = Offset(a.left + r * 0.6 + g.rng.nextDouble() * (a.width - r * 1.2), a.top + r * 0.6 + g.rng.nextDouble() * (a.height - r * 1.2));
        if (fits(p)) c = p;
      }
      if (c == null) continue;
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


/// Une ligne de charge : bande horizontale ou verticale que le boss traverse d'un bord à l'autre.
class _Lane {
  _Lane(this.vertical, this.pos, this.dir);
  final bool vertical;

  /// Centre de la bande (x si verticale, y si horizontale) et sens de la charge (+1 ou -1).
  final double pos, dir;
  double head = 0;
  bool hit = false;
}

/// Boss profonds (450 m et plus), les plus durs (choix de Romain) : il charge en ligne droite, d'en haut,
/// d'en bas, de gauche ou de droite. La ligne rouge s'affiche avant (0,5 s minimum à la fin), le boss
/// attend au bord, puis traverse. D'abord une ligne, puis 2, 3, 4 à la fois, toujours séparées et avec
/// une place libre. Mordu une fois : il s'échappe. Chaque vague esquivée le fatigue.
class _LaneFight extends _HuntFight {
  _LaneFight(super.g, super.fish) {
    hook = Offset(g.size.x / 2, g.size.y * 0.55);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;

  /// 0 repos, 1 lignes affichées, 2 charge.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_Lane> lanes = [];

  Rect get _area => Rect.fromLTRB(16, 160, g.size.x - 16, g.size.y - 30);
  double get _bodyLen => min(g.size.x * 0.55, 220);
  double get _band => max(56.0, _bodyLen * fishHeightRatio(fish.s)) + 22;

  /// Progressif : lent et long au début, 0,5 s minimum de préavis à la fin.
  double get _warn => max(0.5, 1.5 - 0.09 * waves);
  double get _speed => g.size.y * min(6.0, 1.4 + 0.35 * waves);
  double get _rest => max(0.15, 0.9 - 0.07 * waves);
  int get _count => min(4, 1 + waves ~/ 3);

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
        if (stateT > _rest) _startWave();
      case 1:
        if (stateT >= _warn) {
          state = 2;
          stateT = 0;
          Feel.medium();
        }
      case 2:
        var allOut = true;
        for (final l in lanes) {
          l.head += _speed * dt;
          final span = l.vertical ? g.size.y : g.size.x;
          if (l.head - _bodyLen < span + 40) allOut = false;
          if (l.hit) continue;
          // Position de la gueule et de la queue le long de la bande.
          final along = l.vertical ? hook.dy : hook.dx;
          final across = l.vertical ? hook.dx : hook.dy;
          final a = l.dir > 0 ? along : span - along;
          if ((across - l.pos).abs() < _band / 2 && a < l.head && a > l.head - _bodyLen) {
            l.hit = true;
            capture = 0;
            _bitten('Croqué !');
          }
        }
        if (capture > 0 && allOut) {
          waves++;
          _gain(0.045 + 0.015 * lanes.length, 'Esquivé !', hook - const Offset(0, 50));
          lanes.clear();
          state = 0;
          stateT = 0;
        }
    }
    if (state == 0 || capture <= 0) _checkEnd();
  }

  /// Une vague : toutes les lignes dans le même sens (horizontales ou verticales), séparées,
  /// avec toujours au moins une bande libre.
  void _startWave() {
    state = 1;
    stateT = 0;
    lanes.clear();
    final vertical = g.rng.nextBool();
    final a = _area;
    final lo = vertical ? a.left : a.top, hi = vertical ? a.right : a.bottom;
    final slots = max(2, ((hi - lo) / _band).floor());
    final slotW = (hi - lo) / slots;
    final free = List.generate(slots, (i) => i)..shuffle(g.rng);
    final taken = <int>[];
    // D'abord des cases sans voisine prise (bien séparées), sinon n'importe laquelle, en laissant une case libre.
    for (final pass in [true, false]) {
      for (final i in free) {
        if (taken.length >= min(_count, slots - 1) || taken.contains(i)) continue;
        if (pass && (taken.contains(i - 1) || taken.contains(i + 1))) continue;
        taken.add(i);
      }
    }
    // Une ligne sur l'hameçon au début de chaque vague : il faut bouger.
    final hookSlot = (((vertical ? hook.dx : hook.dy) - lo) / slotW).floor().clamp(0, slots - 1);
    if (!taken.contains(hookSlot) && taken.isNotEmpty) taken[0] = hookSlot;
    for (final i in taken) {
      final l = _Lane(vertical, lo + (i + 0.5) * slotW, g.rng.nextBool() ? 1 : -1);
      l.head = 0;
      lanes.add(l);
    }
    Feel.light();
  }

  @override
  void down(Offset p) => target = p;

  @override
  void move(Offset p) => target = p;

  /// Point sur l'écran à une distance [d] du bord de départ de la ligne.
  Offset _at(_Lane l, double d) {
    final span = l.vertical ? g.size.y : g.size.x;
    final along = l.dir > 0 ? d : span - d;
    return l.vertical ? Offset(l.pos, along) : Offset(along, l.pos);
  }

  @override
  void render(Canvas canvas, double w, double h) {
    for (final l in lanes) {
      final k = state == 1 ? (stateT / _warn).clamp(0.0, 1.0) : 1.0;
      final band = l.vertical
          ? Rect.fromCenter(center: Offset(l.pos, h / 2), width: _band, height: h)
          : Rect.fromCenter(center: Offset(w / 2, l.pos), width: w, height: _band);
      canvas.drawRect(band, Paint()..color = Color.fromRGBO(255, 50, 40, state == 2 ? 0.18 : 0.14 + 0.22 * k));
      final edge = Paint()
        ..color = Color.fromRGBO(255, 82, 82, state == 1 && k > 0.7 ? 0.6 + 0.4 * sin(t * 30) : 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawRect(band, edge);
      // Flèches dans le sens de la charge.
      if (state == 1) {
        final arrow = Paint()
          ..color = Color.fromRGBO(255, 120, 100, 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        final span = l.vertical ? h : w;
        for (var i = 1; i < 4; i++) {
          final c = _at(l, span * i / 4 + ((t * 120) % 40));
          final f = Offset(l.vertical ? 0 : l.dir * 12.0, l.vertical ? l.dir * 12.0 : 0);
          final side = Offset(l.vertical ? 14 : 0, l.vertical ? 0 : 14);
          canvas.drawPath(Path()..moveTo((c - f + side).dx, (c - f + side).dy)..lineTo(c.dx, c.dy)..lineTo((c - f - side).dx, (c - f - side).dy), arrow);
        }
      }
      // Le boss : au bord pendant le préavis (on le voit arriver), puis il traverse.
      final head = state == 1 ? _bodyLen * 0.45 * Curves.easeOut.transform(k) : l.head;
      final centre = _at(l, head - _bodyLen / 2);
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      if (l.vertical) canvas.rotate(l.dir > 0 ? pi / 2 : -pi / 2);
      drawFish(canvas, fish.s, Offset.zero,
          length: _bodyLen, dir: l.vertical ? 1 : (l.dir > 0 ? 1 : -1), wobble: t * 10, variant: fish.variant, showMouth: false);
      canvas.restore();
    }
    _drawBar(canvas, w, 'Il charge en ligne droite : sors des lignes rouges !');
  }
}
