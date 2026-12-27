part of 'dive_game.dart';

/// Où et comment le boss a été dessiné en dernier : c'est de là que part la prise.
class _BossPose {
  const _BossPose(this.center, this.length, this.angle, this.flip, this.wobble);
  final Offset center;
  final double length, angle, wobble;

  /// 1 tourné vers la droite, -1 vers la gauche. Entre les deux, il est en train de se retourner.
  final double flip;

  /// Ce que donne `drawFish(c, length, dir)` à travers la transformation [m] du dessin en cours.
  factory _BossPose.of(Float64List m, Offset c, double length, double dir, double wobble) {
    final at = Offset(m[0] * c.dx + m[4] * c.dy + m[12], m[1] * c.dx + m[5] * c.dy + m[13]);
    // Le bas du poisson donne son inclinaison, sa tête dit de quel côté il regarde.
    final angle = atan2(-m[4], m[5]);
    final head = Offset(m[0] * dir, m[1] * dir);
    final flip = head.dx * cos(angle) + head.dy * sin(angle) < 0 ? -1.0 : 1.0;
    return _BossPose(at, length * head.distance, angle, flip, wobble);
  }
}

/// La prise, après un combat de boss gagné : le boss revient sans à-coup au milieu, l'hameçon vient se planter dans
/// sa gueule et le remonte. La fin de l'animation est exactement la première image de la remontée. Le combat est
/// déjà joué (étoiles et temps comptés), le doigt n'a plus d'effet.
class _LandFight implements _Fight {
  @override
  bool get steered => false;
  @override
  bool get exclusive => false;
  @override
  bool get anywhere => false;
  @override
  set capture(double v) {}
  @override
  String get brief => '';
  @override
  void arm() {}
  _LandFight(this.g, this.fish, _Fight from) : camY0 = g.camY, hookX0 = g.hookX {
    // La dernière image du combat, sans le boss : elle s'efface en fondu pendant qu'il bouge.
    final rec = PictureRecorder();
    g._bossPose = null;
    g._hideBoss = true;
    from.render(Canvas(rec), g.size.x, g.size.y);
    g._hideBoss = false;
    _arena = rec.endRecording();
    start = g._bossPose;
    fish.wobble = start?.wobble ?? fish.wobble;
  }

  final DiveGame g;
  final SwimmingFish fish;
  final double camY0, hookX0;
  late final Picture _arena;
  late final _BossPose? start;
  double t = 0;
  bool _hooked = false;

  /// Il revient au milieu, l'hameçon se plante, puis le remonte.
  static const _calm = 0.55, _bite = 0.95, _end = 1.8;

  /// De 0 (l'hameçon vient de mordre) à 1 (la remontée commence).
  double get pull => Curves.easeInOutSine.transform(((t - _bite) / (_end - _bite)).clamp(0.0, 1.0));

  @override
  double get capture => 1;

  @override
  void update(double dt) {
    t = min(_end, t + dt);
    final k = pull;
    g.hookX = hookX0 + (g.size.x * 0.62 - hookX0) * k;
    g.targetX = g.hookX;
    g.camY = camY0 + (g.hookY - g.size.y * 0.36 - camY0) * k;
    for (final f in g.caughtFish) {
      f.wobble += dt * (_hooked && f == fish ? 22 - 6 * k : 6);
    }
    if (!_hooked && t >= _bite) {
      _hooked = true;
      g.flash = 0.35;
      Feel.heavy();
      Feel.play(Sfx.ferre);
    }
    if (t < _end) return;
    g._boss = null;
    g.hooked = null;
    g._ascentEase = 0;
    _arena.dispose();
    Feel.heavy();
    Feel.play(Sfx.legendaire);
    g._showBanner(tr('Boss vaincu !', 'Boss beaten!'), 2.4, const Color(0xFFFFD166));
    g.phase = DivePhase.ascending;
    g._afterBoss(fish);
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
    final fade = (1 - t / 0.4).clamp(0.0, 1.0);
    if (fade > 0) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, fade));
      canvas.drawPicture(_arena);
      canvas.restore();
    }

    final k = pull;
    final glide = Curves.easeInOutCubic.transform((t / _calm).clamp(0.0, 1.0));
    final midLen = min(w * 0.72, 290.0);
    final mid = _BossPose(Offset(w / 2 - midLen * 0.08, h * 0.52), midLen, 0, 1, 0);
    final from = start ?? mid;

    // Sa place au bout de la ligne, celle que dessine la remontée.
    final index = max(0, g.caughtFish.indexOf(fish));
    // Avec la Ligne jumelle, le premier boss va sur le deuxième hameçon.
    final twin = g._toTwin(fish);
    final rest = twin ? Offset.zero : g._hangOffset(index);
    final hangLen = twin ? g._trophyLength : g._hangLength(fish);
    final hook = twin ? g.twinHook - Offset(0, g.camY) : Offset(g.hookX, g.hookY - g.camY);

    // Retour au milieu, puis montée vers l'hameçon.
    var length = from.length + (mid.length - from.length) * glide;
    var angle = atan2(sin(from.angle), cos(from.angle)) * (1 - glide);
    final flip = from.flip + (1 - from.flip) * glide;
    var center = Offset.lerp(from.center, mid.center, glide)!;
    final shake = _hooked ? sin(t * 45) * 7 * (1 - k) * min(1.0, (t - _bite) * 8) : 0.0;
    final midMouth = center + fishMouthOffset(fish.s, length);
    var mouth = midMouth + Offset(shake, 0);
    if (k > 0) {
      length += (hangLen - length) * k;
      angle = g._hangAngle(fish) * k;
      mouth = Offset.lerp(midMouth, hook + rest, k)! + Offset(shake, 0);
      final m = fishMouthOffset(fish.s, length);
      center = mouth - Offset(m.dx * cos(angle) - m.dy * sin(angle), m.dx * sin(angle) + m.dy * cos(angle));
    }

    // Un boss que le combat ne montrait pas à cet instant apparaît en fondu.
    final veiled = start == null && t < _calm;
    if (veiled) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, glide));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    // Jamais tout à fait plat au moment de se retourner.
    canvas.scale(flip.abs() < 0.08 ? (flip < 0 ? -0.08 : 0.08) : flip, 1);
    g._drawBossFish(canvas, fish.s, Offset.zero,
        length: length,
        wobble: fish.wobble,
        variant: fish.variant,
        mutation: _hooked ? fish.mutation : Mutation.aucune,
        showMouth: false,
        rage: g._apexBoss && k > 0 ? 1 - k : null);
    canvas.restore();
    if (veiled) canvas.restore();

    // Les prises déjà au bout de la ligne reviennent avec la remontée.
    if (g.caughtFish.length > 1 && k > 0) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, k));
      g._drawHanging(canvas, hook, skip: fish);
      canvas.restore();
    }

    // L'hameçon descend devant lui, se plante d'un coup sec, puis reste dans sa gueule.
    final wait = Offset(min(w - 24, midMouth.dx + 44), midMouth.dy + 10);
    final Offset at;
    if (t < _calm) {
      at = Offset(wait.dx, -30 + (wait.dy + 30) * Curves.easeOutCubic.transform(t / _calm));
    } else if (!_hooked) {
      at = Offset.lerp(wait, mouth + const Offset(2, 6), Curves.easeInBack.transform(((t - _calm) / (_bite - _calm)).clamp(0.0, 1.0)))!;
    } else {
      at = mouth - Offset(0, rest.dy) * k + Offset(2, 6) * (1 - k);
    }
    final tip = g.rodTip - Offset(0, g.camY);
    canvas.drawLine(
      Offset.lerp(Offset(at.dx + hookEye.dx, -20), tip, k)!,
      at + hookEye,
      Paint()
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = 2 - 0.8 * k,
    );
    g._drawHook(canvas, at);

    if (_hooked) {
      final s = ((t - _bite) / 0.4).clamp(0.0, 1.0);
      final spark = Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 1 - s)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        canvas.drawLine(mouth + Offset(cos(a), sin(a)) * (14 + 40 * s), mouth + Offset(cos(a), sin(a)) * (26 + 56 * s), spark);
      }
      g._text(canvas, tr('Ferré !', 'Hooked!'), Offset(w / 2, h * 0.24),
          size: 30, bold: true, outline: true, center: true, color: const Color(0xFFFFD166).withValues(alpha: 1 - k));
    }
  }
}
