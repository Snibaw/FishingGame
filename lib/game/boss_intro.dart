part of 'dive_game.dart';

/// Un boss se présente : tout s'assombrit, son ombre monte du fond, il surgit et son nom s'écrase. Le combat est
/// figé pendant ce temps (chronomètre compris) et un toucher passe la scène.
extension BossIntro on DiveGame {
  static const _surge = 1.45, _slam = 1.95, _end = 2.9, _fadeTime = .45;

  void _startIntro() {
    _bossShow = 0;
    _introOut = -1;
    Feel.scene(boss: true, apex: _apexBoss, deep: hookY / ppm >= abyssDepth);
  }

  void _updateIntro(double dt) {
    final before = _bossShow;
    _bossShow += dt;
    bool passes(double at) => before < at && _bossShow >= at;
    if (passes(.1) || passes(.7)) Feel.bubble('bulle_casse_3');
    if (passes(_surge)) {
      Feel.cry(bossCry(_foe!));
      Feel.heavy();
    }
    if (passes(_slam)) {
      Feel.play(Sfx.rebond, rate: .5);
      Feel.medium();
    }
    if (_bossShow >= _end) _endIntro();
  }

  /// La présentation s'efface en fondu : sans lui, le boss avait l'air de se téléporter à sa place de combat.
  void _endIntro() {
    _introLeft = _bossShow;
    _introOut = 0;
    _bossShow = -1;
  }

  void _updateIntroOut(double dt) {
    if (_introOut >= 0 && (_introOut += dt) >= _fadeTime) _introOut = -1;
  }

  void _drawIntroOut(Canvas canvas, double w, double h) {
    final alpha = 1 - Curves.easeInOut.transform((_introOut / _fadeTime).clamp(0.0, 1.0));
    canvas.saveLayer(Rect.fromLTWH(0, 0, w, h), Paint()..color = Color.fromRGBO(255, 255, 255, alpha));
    // Passée sur l'ombre qui monte, elle reste une ombre : pas d'éclair au milieu du fondu.
    _drawIntro(canvas, w, h, _introLeft < _surge ? _introLeft : _introLeft + _introOut);
    canvas.restore();
  }

  /// Le toucher passe la scène.
  void _skipIntro() {
    if (_bossShow < _surge) Feel.cry(bossCry(_foe!));
    _endIntro();
    _frameDirty = true;
  }

  void _drawIntro(Canvas canvas, double w, double h, double t) {
    final s = _foe!, k = w / 390, cy = h * .46;
    final screen = Rect.fromLTWH(0, 0, w, h);
    // Opaque dès le contact : aucune image du combat avant la présentation (Romain, 26/12).
    canvas.drawRect(screen, Paint()..shader = Gradient.linear(Offset.zero, Offset(0, h), const [Color(0xFF0A4266), Color(0xFF021A33)]));
    double length(double wide) => min(wide * k, h * .34 / max(.25, fishHeightRatio(s)));
    void text(String value, Offset at, double size, {double alpha = 1, Color edge = const Color(0xFF021A33)}) {
      TextPainter paint(Paint? stroke) {
        final tp = TextPainter(
          text: TextSpan(
              text: value,
              style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: size * k,
                  fontWeight: FontWeight.w900,
                  color: stroke == null ? const Color(0xFFFFFFFF).withValues(alpha: alpha) : null,
                  foreground: stroke)),
          textDirection: TextDirection.ltr,
        )..layout();
        // Un nom trop long rapetisse au lieu de sortir de l'écran.
        final fit = min(1.0, w * .94 / tp.width);
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.scale(fit);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
        return tp;
      }

      paint(Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * k * .2
        ..strokeJoin = StrokeJoin.round
        ..color = edge.withValues(alpha: alpha)).dispose();
      paint(null).dispose();
    }

    if (t < _surge) {
      final q = Curves.easeOutCubic.transform(((t - .1) / (_surge - .1)).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(w / 2 + sin(t * 5) * 8 * k, h + 130 * k + (cy - h - 130 * k) * q);
      canvas.rotate(-.1 + sin(t * 8) * .03);
      drawFish(canvas, s, Offset.zero,
          length: length(130 + 290 * q), silhouette: true, silhouetteColor: const Color(0xFF000A14), showMouth: false, wobble: t * 5);
      canvas.restore();
      return;
    }
    final q = t - _surge;
    // Les rayons rouges, puis le boss qui surgit.
    final rays = Paint()
      ..shader = Gradient.radial(Offset(w / 2, cy), w * .9, [
        const Color(0xFFFF5A46).withValues(alpha: .65 * (1 - ((q - .5) / 1.1).clamp(0.0, 1.0)) + .12),
        const Color(0x00FF5A46),
      ]);
    for (var i = 0; i < 14; i++) {
      canvas.drawArc(Rect.fromCircle(center: Offset(w / 2, cy), radius: w * .9), q * .25 + i * 2 * pi / 14, pi / 14 * .9, true, rays);
    }
    final near = 1 + (1 - Curves.easeOutCubic.transform((q / .4).clamp(0.0, 1.0))) * .5;
    canvas.save();
    canvas.translate(w / 2, cy + sin(t * 2.4) * 6 * k);
    canvas.rotate(sin(t * 3) * .025);
    canvas.scale(near);
    drawFish(canvas, s, Offset.zero, length: length(350), wobble: t * 6);
    canvas.restore();
    if (!Feel.calmEffects && q < .2) canvas.drawRect(screen, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: .9 * (1 - q / .2)));
    final slam = ((t - 1.75) / .2).clamp(0.0, 1.0);
    if (slam > 0) {
      final shake = t < _slam ? 0.0 : sin((t - _slam) * 26) * exp(-(t - _slam) * 8) * .14;
      final grow = 3 - 2 * slam;
      final band = Offset(w / 2, h * .73);
      canvas.save();
      canvas.translate(band.dx, band.dy);
      canvas.rotate(-.04);
      canvas.scale(grow + shake, grow - shake);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w * 1.1, height: 60 * k), Paint()..color = const Color(0xFFE0573A).withValues(alpha: slam));
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w * 1.1, height: 48 * k), Paint()..color = const Color(0xFFFF7A59).withValues(alpha: slam));
      text(s.name.toUpperCase(), Offset.zero, 27, alpha: slam, edge: const Color(0xFF7A2214));
      canvas.restore();
      final depth = ((t - 2) / .3).clamp(0.0, 1.0);
      if (depth > 0) text('${(hookY / ppm).round()} m', band + Offset(0, 52 * k), 18, alpha: depth);
    }
  }
}
