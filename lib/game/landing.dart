part of 'dive_game.dart';

/// La prise arrive à la surface : la canne plie, les poissons sautent sur le pont, puis grandissent jusqu'à l'écran
/// de prise (ou filent vers le butin). Avec le Filet titan, c'est le sac plein qu'on hisse. Seulement à l'écran de plongée, seul à bord, et un toucher passe.
extension Landing on DiveGame {
  /// Les instants de la scène, comptés depuis le décollage de l'hameçon ([_start] : il est arrivé en haut).
  static const _start = .55, _jump = .8, _down = 1.22, _up = 1.62, _finish = 2.12;
  static const _length = _finish - _start;

  bool get _landing => _land >= 0;
  double get _landT => _land + _start;

  /// Écart entre deux poissons : [each] jusqu'à six, puis les départs se resserrent pour tenir dans [all].
  double _stagger(int n, double each, double all) => min(each, all / max(1, n - 1));

  void _startLanding() {
    _land = 0;
    endDelay = _length + .05;
    _landStar = grows == null ? -1 : caughtFish.indexWhere(grows!);
  }

  void _updateLanding(double dt) {
    final before = _landT;
    _land = min(_length, _land + dt);
    bool passes(double at) => before < at && _landT >= at;
    if (passes(_jump - .08)) Feel.play(Sfx.ferre, rate: 1.1, volume: .7);
    final n = caughtFish.length;
    if (_netBag) {
      // Le sac tombe sur le pont d'un seul bloc.
      if (passes(_down)) {
        Feel.play(Sfx.rebond, rate: .8);
        Feel.heavy();
        _landSplash(28);
      }
    } else {
      // Six bruits au plus, même avec quarante poissons.
      final every = (n / 6).ceil();
      for (var i = 0; i < n; i += every) {
        if (!passes(_down + i * _stagger(n, .12, .6))) continue;
        Feel.play(Sfx.rebond, rate: 1 + i ~/ every * .15);
        Feel.light();
        _landSplash(8);
      }
    }
    if (passes(_up + .1)) Feel.play(Sfx.pieces);
  }

  void _landSplash(int drops) {
    for (var k = 0; k < drops; k++) {
      final a = -pi / 2 + (rng.nextDouble() - .5) * 2.4, v = 90 + rng.nextDouble() * 120;
      splash.add([boatX + (k.isEven ? -80 : 90), 0, cos(a) * v, sin(a) * v, 0]);
    }
  }

  /// Le toucher passe la scène.
  void _skipLanding() {
    _land = _length;
    endDelay = 0;
  }

  /// Le bateau s'enfonce et tangue quand la prise tombe sur le pont.
  double get _landDip => _landing ? wob(_landT - _down, 9, 3) * (8 + min(caughtFish.length, 6) * 4) : 0;
  double get _landTilt => _landing ? wob(_landT - _down, 8, 2.6) * (.08 + min(caughtFish.length, 6) * .025) : 0;

  /// La canne plie sous le poids, puis se détend d'un coup.
  double get _landBend {
    if (!_landing) return 0;
    final t = _landT;
    if (t < _jump) return 8 + 34 * pow(seg(t, _start, _jump), 3).toDouble();
    return wob(t - _jump, 26, 6) * -30;
  }

  /// Le voile et les poissons, en coordonnées de l'écran.
  void _drawLanding(Canvas canvas, double w, double h) {
    final t = _landT, n = caughtFish.length, star = _landStar;
    final veil = seg(t, _up, _finish);
    if (veil > 0) {
      final screen = Rect.fromLTWH(0, 0, w, h);
      canvas.drawRect(screen, Paint()..color = const Color(0xFF03111F).withValues(alpha: (star >= 0 ? .87 : .55) * veil));
      if (star >= 0) {
        final c = Offset(w / 2, h * .33), r = h * .7;
        final rays = Path();
        for (var i = 0; i < 16; i++) {
          rays
            ..moveTo(c.dx, c.dy)
            ..arcTo(Rect.fromCircle(center: c, radius: r), t * .35 + i * pi / 8, pi / 16, false)
            ..close();
        }
        canvas.drawPath(rays,
            Paint()..shader = Gradient.radial(c, r, [const Color(0xFF4FC3F7).withValues(alpha: .5 * veil), const Color(0x004FC3F7)]));
      }
    }
    final tip = rodTip - Offset(0, camY - _landBend), water = -camY;
    if (_netBag) return _drawNetLanding(canvas, w, h, tip, water);
    // Beaucoup de poissons : plus petits, et entassés sur la largeur du pont.
    final shrink = n > 6 ? max(.45, sqrt(6 / n)) : 1.0;
    for (var i = 0; i < n; i++) {
      final f = caughtFish[i];
      final deckLength = f.s.boss ? min(w * .46, 190.0) : min(f.len * 1.4, 120.0) * shrink;
      final jump = _jump + i * _stagger(n, .09, .45), down = _down + i * _stagger(n, .12, .6);
      // Le boss de la Ligne jumelle part de son hameçon à lui.
      final hang = f == _trophy
          ? Offset(twinHook.dx, twinHook.dy - camY + deckLength * .42)
          : Offset(tip.dx + (i - (n - 1) / 2) * _stagger(n, 7, 42), water + 6 + deckLength * .42 + i * _stagger(n, 16, 80));
      final deck = n > 6
          ? Offset(boatX - 75 + i * 150 / (n - 1), water + boatBob - 46 - i % 3 * 14)
          : Offset(boatX + 45 - n * 20 + i * 30, water + boatBob - 46 - i * 8);
      var at = hang;
      var turn = -pi / 2 + sin(clock * 9 + i) * .08, length = deckLength, squash = 1.0;
      if (t >= jump && t < down) {
        final q = seg(t, jump, down);
        at = Offset.lerp(hang, deck, q)! - Offset(0, sin(q * pi) * (150 + i * _stagger(n, 30, 150)));
        turn = -pi / 2 + (pi / 2 + .25) * Curves.easeInOut.transform(q);
      } else if (t >= down) {
        final q = t - down, flop = max(0.0, wob(q - .12, 12, 4));
        at = deck - Offset(0, flop * 26);
        turn = .1 + flop * .4;
        squash = 1 - max(0.0, wob(q, 26, 9)) * .45;
      }
      final u = Curves.easeInOut.transform(seg(t, _up + i * _stagger(n, .06, .3), _finish + i * _stagger(n, .02, .1)));
      var alpha = 1.0;
      if (u > 0) {
        // La belle prise grandit au milieu, là où l'écran de prise la reprend ; les autres filent vers le butin.
        final target = star == i ? Offset(w / 2, h * .33) : Offset(w * .17, h * .11 + 106 + i * _stagger(n, 60, 300));
        final size = star == i ? min(280.0, w * .7) * .9 : (star >= 0 ? 0.0 : 62.0);
        at = Offset.lerp(at, target, u)! - Offset(0, sin(u * pi) * 30);
        length += (size - length) * u;
        turn *= 1 - u;
        if (star >= 0 && star != i) alpha = 1 - u;
      }
      if (length < 2 || alpha <= .05) continue;
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(turn);
      canvas.scale(1, squash);
      drawFish(canvas, f.s, Offset.zero, length: length, wobble: f.wobble + clock * 4, variant: f.variant, mutation: f.mutation, showMouth: false);
      canvas.restore();
    }
  }

  /// Le Filet titan : le sac fermé sort de l'eau, on le hisse sur le pont, puis la belle prise en sort (ou il file
  /// entier vers le butin).
  void _drawNetLanding(Canvas canvas, double w, double h, Offset tip, double water) {
    final t = _landT, star = _landStar;
    final width = min(w * .48, 190.0), height = width * 638 / 480;
    final hang = Offset(tip.dx, water + 6);
    final deck = Offset(boatX + 10, water + boatBob - 30 - height * .82);
    final q = Curves.easeInOut.transform(seg(t, _jump, _down));
    var top = Offset.lerp(hang, deck, q)! - Offset(0, sin(q * pi) * 90);
    // Il se balance au bout de la corde, puis s'écrase sur le pont.
    var turn = t < _down ? sin(clock * 6) * .07 : 0.0;
    final squash = t < _down ? 1.0 : 1 - max(0.0, wob(t - _down, 22, 8)) * .3;
    final u = Curves.easeInOut.transform(seg(t, _up, _finish));
    var scale = 1.0, alpha = 1.0;
    if (u > 0) {
      if (star >= 0) {
        alpha = 1 - u;
      } else {
        top = Offset.lerp(top, Offset(w * .17, h * .11 + 80), u)!;
        scale = 1 - .7 * u;
      }
    }
    if (alpha > .05) {
      if (t < _down) {
        canvas.drawLine(
            tip,
            top,
            Paint()
              ..strokeWidth = 3
              ..color = const Color(0xFFC98E4B));
      }
      // Le même sac que sous l'hameçon, en plus grand.
      final shown = min(caughtFish.where((f) => f != _trophy).length, _netShown);
      final zoom = width / (min(62.0, 22 + 9 * sqrt(shown)) * 2.4) * scale;
      canvas.save();
      canvas.translate(top.dx, top.dy);
      canvas.rotate(turn);
      canvas.scale(zoom, zoom * squash);
      if (alpha < 1) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, alpha));
      _drawNetBag(canvas, Offset.zero, null);
      if (alpha < 1) canvas.restore();
      canvas.restore();
      // L'eau qui s'en égoutte.
      if (t > _jump && t < _down) {
        for (var i = 0; i < 14; i++) {
          final drop = (t * 2.2 + i * .618) % 1;
          canvas.drawCircle(top + Offset((i * .37 % 1 - .5) * width * .8, height * (.7 + drop * .9)), 2.6 * (1 - drop),
              Paint()..color = const Color(0xCCE1F5FF));
        }
      }
    }
    if (star >= 0 && u > 0) {
      final f = caughtFish[star];
      final at = Offset.lerp(top + Offset(0, height * .6), Offset(w / 2, h * .33), u)! - Offset(0, sin(u * pi) * 30);
      final length = 40 + (min(280.0, w * .7) * .9 - 40) * u;
      drawFish(canvas, f.s, at, length: length, wobble: f.wobble + clock * 4, variant: f.variant, mutation: f.mutation, showMouth: false);
    }
  }
}
