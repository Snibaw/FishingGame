part of 'dive_game.dart';

/// La prise arrive à la surface : la canne plie, les poissons sautent sur le pont, puis grandissent jusqu'à l'écran
/// de prise (ou filent vers le butin). Seulement à l'écran de plongée, seul à bord, et un toucher passe.
extension Landing on DiveGame {
  /// Les instants de la scène, comptés depuis le décollage de l'hameçon ([_start] : il est arrivé en haut).
  static const _start = .55, _jump = .8, _down = 1.22, _up = 1.62, _finish = 2.12;
  static const _length = _finish - _start;

  bool get _landing => _land >= 0;
  double get _landT => _land + _start;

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
    for (var i = 0; i < min(caughtFish.length, 6); i++) {
      if (!passes(_down + i * .12)) continue;
      Feel.play(Sfx.rebond, rate: 1 + i * .15);
      Feel.light();
      for (var k = 0; k < 8; k++) {
        final a = -pi / 2 + (rng.nextDouble() - .5) * 2.4, v = 90 + rng.nextDouble() * 120;
        splash.add([boatX + (k.isEven ? -80 : 90), 0, cos(a) * v, sin(a) * v, 0]);
      }
    }
    if (passes(_up + .1)) Feel.play(Sfx.pieces);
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
    final t = _landT, n = min(caughtFish.length, 6), star = _landStar;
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
    for (var i = 0; i < n; i++) {
      final f = caughtFish[i];
      final deckLength = f.s.boss ? min(w * .46, 190.0) : min(f.len * 1.4, 120.0);
      final jump = _jump + i * .09, down = _down + i * .12;
      final hang = Offset(tip.dx + (i - (n - 1) / 2) * 7, water + 6 + deckLength * .42 + i * 16);
      final deck = Offset(boatX + 45 - n * 20 + i * 30, water + boatBob - 46 - i * 8);
      var at = hang;
      var turn = -pi / 2 + sin(clock * 9 + i) * .08, length = deckLength, squash = 1.0;
      if (t >= jump && t < down) {
        final q = seg(t, jump, down);
        at = Offset.lerp(hang, deck, q)! - Offset(0, sin(q * pi) * (150 + 30 * i));
        turn = -pi / 2 + (pi / 2 + .25) * Curves.easeInOut.transform(q);
      } else if (t >= down) {
        final q = t - down, flop = max(0.0, wob(q - .12, 12, 4));
        at = deck - Offset(0, flop * 26);
        turn = .1 + flop * .4;
        squash = 1 - max(0.0, wob(q, 26, 9)) * .45;
      }
      final u = Curves.easeInOut.transform(seg(t, _up + i * .06, _finish + i * .02));
      var alpha = 1.0;
      if (u > 0) {
        // La belle prise grandit au milieu, là où l'écran de prise la reprend ; les autres filent vers le butin.
        final target = star == i ? Offset(w / 2, h * .33) : Offset(w * .17, h * .11 + 106 + i * 60);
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
}
