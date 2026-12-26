part of 'dive_game.dart';

/// Le grondement du fond : une seule fois, à la première plongée d'un joueur de niveau 2. La caméra descend seule
/// jusqu'au repaire du premier boss, son ombre passe, puis elle remonte et la plongée commence. Tout est figé
/// pendant ce temps (l'air compris). Un toucher passe la scène, mais pas la première seconde.
extension RumbleIntro on DiveGame {
  static const _down = 2.0, _shadow = 1.8, _up = 3.9, _end = 5.1;

  double get _surfaceCam => -size.y * 0.36;
  double get _lairCam => Species.firstCrabDepth * ppm - size.y * 0.55;

  void _updateRumble(double dt) {
    final before = _rumble;
    _rumble += dt;
    clock += dt;
    bool passes(double at) => before < at && _rumble >= at;
    if (passes(.05)) {
      Feel.play(Sfx.rebond, rate: .35);
      Feel.heavy();
    }
    if (passes(.9)) Feel.play(Sfx.coeur);
    if (passes(_shadow + .4)) {
      Feel.cry(bossCry(speciesById(Species.firstCrabId)));
      Feel.heavy();
    }
    if (passes(_up)) Feel.bubble('bulle_casse_3');
    final dive = Curves.easeInOut.transform(seg(_rumble, .2, _down)) * (1 - Curves.easeInOut.transform(seg(_rumble, _up, _end)));
    camY = lerpDouble(_surfaceCam, _lairCam, dive)!;
    if (_rumble >= _end) _endRumble();
  }

  /// Le toucher passe la scène, passé la première seconde : avant, il serait accidentel.
  void _tapRumble() {
    if (_rumble >= rareSkipAfter) _endRumble();
  }

  void _endRumble() {
    _rumble = -1;
    rumble?.call();
    camY = _surfaceCam;
    _frameDirty = true;
  }

  void _drawRumble(Canvas canvas, double w, double h) {
    final t = _rumble, k = w / 390;
    final screen = Rect.fromLTWH(0, 0, w, h);
    final dark = seg(t, .3, _down) * (1 - seg(t, _up, _end));
    canvas.drawRect(screen, Paint()..color = const Color(0xFF010A16).withValues(alpha: .72 * dark));
    // L'ombre monte du bas, immense, traverse et replonge.
    final pass = seg(t, _shadow, _up + .2);
    if (pass > 0 && pass < 1) {
      final rise = sin(pass * pi);
      final crab = speciesById(Species.firstCrabId);
      canvas.save();
      canvas.translate(w * (.34 + .32 * pass), h * (1.2 - .58 * rise) + sin(t * 4) * 5 * k);
      canvas.rotate(-.08 + .16 * pass);
      drawFish(canvas, crab, Offset.zero,
          length: w * 1.25, silhouette: true, silhouetteColor: const Color(0xFF000306), showMouth: false, wobble: t * 4);
      canvas.restore();
    }
    // La phrase, lettre par lettre dans l'eau noire.
    final said = seg(t, .5, 1.1) * (1 - seg(t, _up, _up + .5));
    if (said > 0) {
      final tp = TextPainter(
        text: TextSpan(
            text: tr('Il y a un bruit au fond\nde cette mer…', 'There is a noise at the bottom\nof this sea…'),
            style: TextStyle(
                fontFamily: 'serif',
                fontSize: 25 * k,
                height: 1.35,
                fontWeight: FontWeight.w900,
                color: const Color(0xFFFFFFFF).withValues(alpha: said),
                shadows: [Shadow(color: const Color(0xFF000000).withValues(alpha: said), blurRadius: 10)])),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: w * .9);
      tp.paint(canvas, Offset((w - tp.width) / 2, h * .2));
      tp.dispose();
    }
  }
}
