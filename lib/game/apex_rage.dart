part of 'dive_game.dart';

/// Mode Apex : le boss est furieux. Avant le combat, une courte scène le montre qui s'énerve et rugit ;
/// pendant le combat, il garde ses yeux de braise, sa vapeur et l'écran rougeoie.
extension _ApexRage on DiveGame {
  static const length = 2.3;

  /// Moment du rugissement, depuis le début de la scène.
  static const roarAt = 1.15;

  /// Le son démarre avant : ses trois coups de tambour annoncent le grand, qui tombe sur le rugissement
  /// (HIT dans tool/make_apex_sound.py).
  static const soundAt = roarAt - 0.66;

  bool get _apexBoss => stats.apexMode && (hooked?.s.boss ?? false);

  /// La couleur d'un morceau de boss dessiné par le code : en Apex, il rougit comme le reste.
  Color _furious(Color c) => _apexBoss ? Color.lerp(c, const Color(0xFFFF3A22), 0.32)! : c;

  /// Un morceau de boss en image, rougi en Apex. La version rouge est faite une seule fois.
  Image? _part(String name) {
    final img = Sprites.parts[name];
    if (img == null || !_apexBoss) return img;
    return _reddened[img] ??= () {
      final rec = PictureRecorder();
      Canvas(rec).drawImage(img, Offset.zero, Paint()..colorFilter = _toRed);
      return rec.endRecording().toImageSync(img.width, img.height);
    }();
  }

  static final Expando<Image> _reddened = Expando();

  /// Deux tiers de rouge selon la clarté du dessin, un tiers de ses couleurs : les détails restent lisibles.
  static const _toRed = ColorFilter.matrix([
    0.633, 0.556, 0.104, 0, 29, //
    0.074, 0.496, 0.027, 0, 0, //
    0.055, 0.107, 0.370, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  void _startRage() {
    _rageIn = length;
    _roared = false;
    Feel.play(Sfx.accroche, volume: 0.6);
  }

  void _updateRage(double dt) {
    final before = length - _rageIn;
    _rageIn = max(0.0, _rageIn - dt);
    final now = length - _rageIn;
    // Il gronde de plus en plus vite, puis rugit.
    for (final beat in const [0.35, 0.62, 0.84, 1.0]) {
      if (before < beat && now >= beat) Feel.light();
    }
    // Un son rien qu'à l'Apex : le cri du boss a déjà retenti à la rencontre (Romain, 27/12).
    if (before < soundAt && now >= soundAt) {
      final foe = hooked;
      if (foe != null) Feel.hushCry(bossCry(foe.s));
      Feel.play(Sfx.apex);
    }
    if (!_roared && now >= roarAt) {
      _roared = true;
      Feel.heavy();
    }
  }

  /// Un doigt posé abrège la scène, une fois le rugissement passé.
  void _skipRage() {
    if (length - _rageIn > roarAt + 0.35) _rageIn = min(_rageIn, 0.25);
  }

  void _drawRageIntro(Canvas canvas, double w, double h) {
    final f = hooked;
    if (f == null) return;
    final t = length - _rageIn;
    final out = (_rageIn / 0.3).clamp(0.0, 1.0);
    final anger = (t / roarAt).clamp(0.0, 1.0);
    final roar = ((t - roarAt) / 0.9).clamp(0.0, 1.0);
    final roaring = t >= roarAt;
    final calm = Feel.calmEffects ? 0.35 : 1.0;

    canvas.save();
    // L'écran tremble de plus en plus, puis d'un grand coup au rugissement.
    final shake = (roaring ? 11 * (1 - roar) : 3.5 * anger * anger) * calm;
    canvas.translate(sin(t * 71) * shake, cos(t * 63) * shake);
    final all = Rect.fromLTWH(-30, -30, w + 60, h + 60);
    canvas.drawRect(all, Paint()..color = Color.lerp(const Color(0xFF04101C), const Color(0xFF3A0505), anger)!.withValues(alpha: 0.88 * out));

    final c = Offset(w / 2, h * 0.46);
    // Rayons de colère derrière lui, au rugissement.
    if (roaring) {
      final ray = Paint()..color = const Color(0xFFFF3D2E).withValues(alpha: 0.34 * out * (1 - 0.4 * roar));
      for (var i = 0; i < 14; i++) {
        final a = i * 2 * pi / 14 + t * 0.35;
        canvas.drawPath(
            Path()
              ..moveTo(c.dx, c.dy)
              ..lineTo(c.dx + cos(a - 0.09) * h, c.dy + sin(a - 0.09) * h)
              ..lineTo(c.dx + cos(a + 0.09) * h, c.dy + sin(a + 0.09) * h)
              ..close(),
            ray);
      }
      // Ondes du cri.
      for (var i = 0; i < 4; i++) {
        final k = (t - roarAt) / 0.7 - i * 0.18;
        if (k <= 0 || k >= 1) continue;
        canvas.drawCircle(
            c,
            60 + k * w * 0.95,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 12 * (1 - k)
              ..color = const Color(0xFFFFB199).withValues(alpha: 0.75 * (1 - k) * out));
      }
    }

    // Il enfle, se ramasse juste avant de rugir, puis bondit vers nous.
    final appear = Curves.easeOutBack.transform((t / 0.35).clamp(0.0, 1.0));
    final crouch = t > 0.9 && !roaring ? 1 - 0.14 * ((t - 0.9) / 0.25) : 1.0;
    final leap = roaring ? 1 + 0.5 * sin(pi * min(1.0, (t - roarAt) / 0.55)) * 0.7 + 0.12 : 1.0;
    final len = w * 0.74 * max(0.05, appear) * crouch * leap;
    final p = c + Offset(sin(t * 58) * 5 * anger * calm, cos(t * 49) * 3 * anger * calm);
    _drawBossFish(canvas, f.s, p, length: len, wobble: t * (5 + 16 * anger), variant: f.variant, showMouth: false, rage: anger, time: t);

    // Le signe de colère tape au-dessus de sa tête.
    if (t > 0.3) {
      final pop = Curves.elasticOut.transform(((t - 0.3) / 0.6).clamp(0.0, 1.0));
      final s = len * fishHeightRatio(f.s);
      DiveGame.drawAnger(canvas, p + Offset(len * 0.3, -s * 0.5 - 20), 26 * pop * (1 + 0.15 * sin(t * 22)));
    }

    if (roaring) {
      // Le nom, tamponné en grand.
      final k = ((t - roarAt) / 0.22).clamp(0.0, 1.0);
      final scale = 2.4 - 1.4 * Curves.easeOutCubic.transform(k);
      canvas.save();
      canvas.translate(w / 2, h * 0.2);
      canvas.rotate(-0.05);
      canvas.scale(scale);
      _text(canvas, 'APEX', const Offset(0, -34), size: 58, outline: true, center: true, color: const Color(0xFFFF5340).withValues(alpha: k * out));
      canvas.restore();
      _text(canvas, tr('${f.s.name} est furieux !', '${f.s.name} is furious!'), Offset(w / 2, h * 0.2 + 40),
          size: 19, outline: true, center: true, maxWidth: w - 40, color: const Color(0xFFFFE0B2).withValues(alpha: k * out));
      if (roar < 0.35) {
        canvas.drawRect(all, Paint()..color = const Color(0xFFFFF1E6).withValues(alpha: (Feel.calmEffects ? 0.15 : 0.6) * (1 - roar / 0.35)));
      }
    }
    canvas.restore();
  }

  /// Le boss pendant un combat. En Apex : contour de braise, vapeur et signe de colère.
  void _drawBossFish(Canvas canvas, Species s, Offset c,
      {required double length,
      double dir = 1,
      double wobble = 0,
      Variant variant = Variant.normal,
      Mutation mutation = Mutation.aucune,
      bool showMouth = true,
      double? rage,
      double? time}) {
    _bossPose = _BossPose.of(canvas.getTransform(), c, length, dir, wobble);
    if (_hideBoss) return;
    final k = rage ?? (_apexBoss ? 1.0 : 0.0);
    final t = time ?? clock;
    if (k > 0.02) {
      final beat = 0.75 + 0.25 * sin(t * 9);
      drawFishGlow(canvas, s, c, length: length * 1.07, dir: dir, color: const Color(0xFFFF2A1A), alpha: k * beat);
    }
    drawFish(canvas, s, c, length: length, dir: dir, wobble: wobble, variant: variant, mutation: mutation, showMouth: showMouth);
    if (k <= 0.02) return;
    drawFishGlow(canvas, s, c, length: length, dir: dir, color: const Color(0xFFFF5A2A), alpha: 0.22 * k);
    // Deux jets de vapeur sortent de sa gueule par bouffées.
    final m = fishMouthOffset(s, length);
    final mouth = c + Offset(m.dx * dir, m.dy);
    for (var side = 0; side < 2; side++) {
      for (var i = 0; i < 5; i++) {
        final a = (t * 1.5 + i / 5 + side * 0.5) % 1.0;
        final dist = length * 0.34 * a;
        final ang = (side == 0 ? -0.75 : -0.25);
        final p = mouth + Offset(cos(ang) * dist * dir, sin(ang) * dist);
        canvas.drawCircle(p, length * (0.018 + 0.05 * a), Paint()..color = const Color(0xFFFFE3D6).withValues(alpha: 0.5 * k * (1 - a)));
      }
    }
    if (rage == null && length > 70) {
      final hh = length * fishHeightRatio(s);
      DiveGame.drawAnger(canvas, c + Offset(dir * length * 0.3, -hh * 0.5 - 8), length.clamp(70, 200) * 0.07 * (1 + 0.18 * sin(t * 10)));
    }
  }

  /// Bords de l'écran en feu et braises qui montent, pendant tout le combat.
  void _drawRageAura(Canvas canvas, double w, double h, [double fade = 1]) {
    final beat = 0.5 + 0.5 * sin(clock * 5);
    final red = const Color(0xFFFF2A1A).withValues(alpha: (Feel.calmEffects ? 0.2 : 0.28 + 0.14 * beat) * fade);
    const none = Color(0x00FF2A1A);
    const band = 46.0;
    void edge(Rect r, Offset from, Offset to) => canvas.drawRect(r, Paint()..shader = Gradient.linear(from, to, [red, none]));
    edge(Rect.fromLTWH(0, 0, band, h), Offset.zero, const Offset(band, 0));
    edge(Rect.fromLTWH(w - band, 0, band, h), Offset(w, 0), Offset(w - band, 0));
    edge(Rect.fromLTWH(0, h - band * 1.6, w, band * 1.6), Offset(0, h), Offset(0, h - band * 1.6));
    for (var i = 0; i < 16; i++) {
      final a = (clock * (0.16 + (i % 5) * 0.03) + i * 0.137) % 1.0;
      final left = i.isEven;
      final x = (left ? 6.0 : w - 6) + (left ? 1 : -1) * ((i * 37) % 48) + sin(clock * 2 + i) * 6;
      canvas.drawCircle(Offset(x, h * (1 - a)), 1.4 + i % 3, Paint()..color = const Color(0xFFFFA04D).withValues(alpha: 0.8 * (1 - a) * fade));
    }
  }
}
