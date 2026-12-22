part of 'dive_game.dart';

/// La prise, après un combat de boss gagné : un instant de calme, puis l'hameçon vient se planter dans sa gueule
/// et le remonte. Le combat est déjà joué (étoiles et temps comptés), le doigt n'a plus d'effet.
class _LandFight implements _Fight {
  _LandFight(this.g, this.fish);

  final DiveGame g;
  final SwimmingFish fish;
  double t = 0;
  bool _hooked = false;

  /// Calme, puis l'hameçon arrive, puis il le remonte.
  static const _calm = 0.5, _bite = 0.95, _end = 1.55;

  @override
  double get capture => 1;

  @override
  void update(double dt) {
    t += dt;
    // Un seul hameçon à l'écran : celui de la plongée reste au-dessus.
    g.camY = g.hookY + 200;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
    if (!_hooked && t >= _bite) {
      _hooked = true;
      g.flash = 0.5;
      Feel.heavy();
      Feel.play(Sfx.ferre);
    }
    if (t < _end) return;
    g._boss = null;
    g.hooked = null;
    g.flash = 0.8;
    Feel.heavy();
    Feel.play(Sfx.legendaire);
    g._showBanner(tr('Boss vaincu !', 'Boss beaten!'), 2.4, const Color(0xFFFFD166));
    g.phase = DivePhase.ascending;
  }

  @override
  void down(Offset p) {}
  @override
  void move(Offset p) {}
  @override
  void up() {}
  @override
  Offset? ideal() => null;

  @override
  void render(Canvas canvas, double w, double h) {
    final len = min(w * 0.72, 290.0);
    final pull = Curves.easeInCubic.transform(((t - _bite) / (_end - _bite)).clamp(0.0, 1.0));
    final shake = _hooked ? sin(t * 45) * 7 * (1 - pull) : 0.0;
    final c = Offset(w / 2 - len * 0.08 + shake, h * 0.52 - pull * h * 0.2 + sin(t * 3) * 4);
    final mouth = c + fishMouthOffset(fish.s, len);
    g._drawBossFish(canvas, fish.s, c, length: len, wobble: _hooked ? t * 22 : t * 3, variant: fish.variant, showMouth: false);

    // L'hameçon descend devant lui, puis se plante d'un coup sec.
    final wait = Offset(min(w - 24, mouth.dx + 44), mouth.dy + 10);
    final Offset at;
    if (t < _calm) {
      at = Offset(wait.dx, -30 + (wait.dy + 30) * Curves.easeOutCubic.transform(t / _calm));
    } else {
      at = Offset.lerp(wait, mouth + const Offset(2, 6), Curves.easeInBack.transform(((t - _calm) / (_bite - _calm)).clamp(0.0, 1.0)))!;
    }
    canvas.drawLine(Offset(at.dx + hookEye.dx, -20), at + hookEye, Paint()..color = const Color(0xDDFFFFFF)..strokeWidth = 2);
    drawHook(canvas, at);
    if (_hooked) {
      final k = ((t - _bite) / 0.4).clamp(0.0, 1.0);
      final spark = Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 1 - k)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        canvas.drawLine(mouth + Offset(cos(a), sin(a)) * (14 + 40 * k), mouth + Offset(cos(a), sin(a)) * (26 + 56 * k), spark);
      }
      g._text(canvas, tr('Ferré !', 'Hooked!'), Offset(w / 2, h * 0.3), size: 30, bold: true, outline: true, center: true, color: const Color(0xFFFFD166));
    }
  }
}
