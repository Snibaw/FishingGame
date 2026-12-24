part of 'dive_game.dart';

/// Le dessin de la bulle des boss (« l'abîme », choisi par Romain le 24/12) : la mer s'assombrit à chaque coque, la
/// foudre frappe à chaque « toum », au Légendaire quelque chose ouvre les yeux, puis tout explose.
///
/// Tout est posé autour du milieu de l'écran, dans un repère large de 390. Rien, avant que la coque casse ou tienne,
/// ne dépend du rang tiré.
extension _BubbleScene on DiveGame {
  /// Le boss [f] est dessiné par la bulle, plus à son hameçon.
  bool _inBubble(SwimmingFish f) =>
      _bubble >= 0 && _boss == null && (phase == DivePhase.ascending || phase == DivePhase.done) && f == _bubbleBoss;

  static const _white = Color(0xFFFFFFFF), _night = Color(0xFF020A1C);

  /// Un nombre « au hasard » mais toujours le même pour [i] : rien à garder en mémoire d'une image à l'autre.
  static double _rnd(int i) {
    final v = sin(i * 127.1 + 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  static double _unit(double v) => v.clamp(0.0, 1.0);
  static double _ease(double v) => 1 - pow(1 - _unit(v), 3).toDouble();
  static double _back(double v) => max(0.0, Curves.easeOutBack.transform(_unit(v)));

  // Les dégradés ne sont construits qu'une fois par couleur, dans un rayon de 1 agrandi au dessin.
  static final _glowShaders = <int, Shader>{}, _rayShaders = <int, Shader>{};
  static final _rayPaths = <int, Path>{};

  void _glow(Canvas canvas, Offset at, double r, Color color, double a) {
    if (a <= 0.01 || r <= 0) return;
    final shader = _glowShaders[color.toARGB32()] ??= Gradient.radial(
        Offset.zero, 1, [color, color.withValues(alpha: 0.47), color.withValues(alpha: 0)], const [0, 0.4, 1]);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(r);
    canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.plus
          ..color = _white.withValues(alpha: _unit(a)));
    canvas.restore();
  }

  /// Des traits de lumière. [len] dépasse le coin de l'écran : on ne voit jamais leur bout, à aucun rang (Romain, 24/12).
  void _rays(Canvas canvas, Offset at, Color color, double turn, int n, double len, double a) {
    if (a <= 0.01 || len <= 0) return;
    final shader = _rayShaders[color.toARGB32()] ??= Gradient.radial(
        Offset.zero, 1, [color, color.withValues(alpha: 0.75), color.withValues(alpha: 0.45)], const [0, 0.45, 1]);
    final path = _rayPaths[n] ??= () {
      final p = Path();
      for (var j = 0; j < n; j++) {
        final angle = (j + 1) * 2 * pi / n;
        final c = cos(angle), s = sin(angle), side = j.isOdd ? 0.045 : 0.085;
        p
          ..moveTo(0, 0)
          ..lineTo(c + s * side, s - c * side)
          ..lineTo(c - s * side, s + c * side)
          ..close();
      }
      return p;
    }();
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(turn);
    canvas.scale(len);
    canvas.drawPath(
        path,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.plus
          ..color = _white.withValues(alpha: _unit(a)));
    canvas.restore();
  }

  void _ring(Canvas canvas, Offset at, double r, Color color, double width, double a) {
    if (r <= 0 || a <= 0.01 || width <= 0) return;
    canvas.drawCircle(
        at,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: _unit(a)));
  }

  void _dot(Canvas canvas, Offset at, double r, Color color, double a) {
    if (r <= 0 || a <= 0.01) return;
    canvas.drawCircle(at, r, Paint()..color = color.withValues(alpha: _unit(a)));
  }

  /// Des éclats qui partent en tous sens et retombent.
  void _burst(Canvas canvas, Offset at, double k, int rank, Color color, int seed, int n, double speed, double life) {
    final trail = Paint()..strokeCap = StrokeCap.round;
    for (var j = 0; j < n; j++) {
      final q = k / (life * (0.7 + _rnd(seed + j + 99) * 0.5));
      if (q < 0 || q >= 1) continue;
      final a = _rnd(seed + j) * 2 * pi, v = speed * (0.5 + _rnd(seed + j + 50)), d = v * _ease(q);
      final dir = Offset(cos(a), sin(a)), p = at + dir * d + Offset(0, 130 * q * q);
      final r = (3 + _rnd(seed + j + 7) * (3 + rank)) * (1 - q * q), fade = 1 - q * q;
      canvas.drawLine(
          p,
          p - dir * (v * 0.06 * (1 - q)),
          trail
            ..strokeWidth = r
            ..color = color.withValues(alpha: fade));
      _dot(canvas, p, r * 0.7, j % 3 == 0 ? _white : color, fade);
    }
  }

  /// Les fissures d'une coque de rayon [r] : la couleur du rang suivant perce au travers.
  void _cracks(Canvas canvas, Offset at, double r, int seed, double grow, Color color) {
    final path = Path();
    for (var b = 0; b < 5; b++) {
      var a = _rnd(seed + b) * 2 * pi;
      path.moveTo(at.dx + cos(a) * r, at.dy + sin(a) * r);
      for (var j = 1; j <= (6 * grow).ceil(); j++) {
        a += (_rnd(seed + b * 9 + j) - 0.5) * 0.55;
        final d = r * (1 - min(j.toDouble(), 6 * grow) * 0.11);
        path.lineTo(at.dx + cos(a) * d, at.dy + sin(a) * d);
      }
    }
    _bright(canvas, path, color, 11, 6, 2.5, 1);
  }

  /// Un trait de lumière : halo, couleur, cœur blanc.
  void _bright(Canvas canvas, Path path, Color color, double wide, double mid, double core, double a) {
    for (final (width, c, k) in [(wide, color, 0.5), (mid, color, 1.0), (core, _white, 1.0)]) {
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..blendMode = BlendMode.plus
            ..color = c.withValues(alpha: _unit(a * k)));
    }
  }

  void _bolt(Canvas canvas, Offset from, Offset to, int seed, Color color, double a) {
    final path = Path()..moveTo(from.dx, from.dy);
    for (var j = 1; j < 9; j++) {
      final p = Offset.lerp(from, to, j / 9)!;
      path.lineTo(p.dx + (_rnd(seed + j) - 0.5) * 50, p.dy + (_rnd(seed + j + 40) - 0.5) * 30);
    }
    path.lineTo(to.dx, to.dy);
    _bright(canvas, path, color, 14, 6, 2, a);
  }

  /// La coque qui vient de casser vole en morceaux.
  void _shards(Canvas canvas, Offset at, double r, Color color, double q, int seed, int n) {
    if (q >= 1) return;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * (1 - q * 0.5)
      ..color = color.withValues(alpha: 1 - q * q);
    for (var j = 0; j < n; j++) {
      final a = j * 2 * pi / n + _rnd(seed + j) * 0.3, d = _ease(q) * (80 + _rnd(seed + j + 20) * 100);
      canvas.save();
      canvas.translate(at.dx + cos(a) * (r + d), at.dy + sin(a) * (r + d) + 130 * q * q);
      canvas.rotate(a + (_rnd(j) - 0.5) * q * 9);
      canvas.drawArc(Rect.fromCircle(center: Offset(-r, 0), radius: r), -0.2, 0.4, false, paint);
      canvas.restore();
    }
  }

  void _shell(Canvas canvas, Offset at, double r, Color color, int rank) {
    if (r <= 1) return;
    canvas.drawCircle(
        at,
        r,
        Paint()
          ..shader = Gradient.radial(
              at,
              r,
              [color.withValues(alpha: 0.12), color.withValues(alpha: 0.05), color.withValues(alpha: 0.3), color.withValues(alpha: 0.72)],
              const [0, 0.45, 0.8, 1]));
    _ring(canvas, at, r, color, 3 + rank * 0.7, 1);
    final shine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(2.0, r * 0.045)
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xCCFFFFFF);
    final inner = Rect.fromCircle(center: at, radius: r * 0.82);
    canvas.drawArc(inner, pi * 1.1, pi * 0.3, false, shine);
    canvas.drawArc(inner, pi * 0.18, pi * 0.12, false, shine);
  }

  /// Le boss pêché, sa gueule à l'hameçon et la ligne qui monte. [dark] l'assombrit avant le coup.
  void _bubbleFish(Canvas canvas, SwimmingFish f, Offset at, double length, double angle, double dark, double top) {
    final m = fishMouthOffset(f.s, length);
    final mouth = at + Offset(m.dx * cos(angle) - m.dy * sin(angle), m.dx * sin(angle) + m.dy * cos(angle));
    canvas.drawLine(
        Offset(mouth.dx + 6, top),
        mouth + const Offset(4, -30),
        Paint()
          ..strokeWidth = 2
          ..color = const Color(0xD9FFFFFF));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    drawFish(canvas, f.s, Offset.zero, length: length, wobble: f.wobble + _bubbleAge * 8, variant: f.variant, mutation: f.mutation, showMouth: false);
    if (dark > 0.02) {
      drawFish(canvas, f.s, Offset.zero,
          length: length, wobble: f.wobble + _bubbleAge * 8, silhouette: true, silhouetteColor: _night.withValues(alpha: _unit(dark)), showMouth: false);
    }
    canvas.restore();
    _drawHook(canvas, mouth);
  }

  void _drawBubble(Canvas canvas, double w, double h) {
    final f = _bubbleBoss;
    if (f == null || !_inBubble(f)) return;
    final age = _bubbleAge, rank = _bubble, reveal = bubbleReveal(rank), done = age >= reveal, k = age - reveal;

    // Où l'on en est : le rang atteint, et l'attente de la coque suivante.
    var i = 0;
    while (i < rank && age >= bubbleAt(i + 1)) {
      i++;
    }
    final top = i == bubbleStep.length; // plus rien au-dessus
    final d = top ? 1.2 : bubbleStep[i], u = age - bubbleAt(i), p = _unit(u / d);
    var beats = 0;
    var pulse = 0.0;
    for (final b in bubbleBeats) {
      if (u < b * d) continue;
      beats++;
      pulse = max(pulse, exp(-(u - b * d) * 9));
    }
    // La coque qui tient : après le dernier « toum », elle tremble de toutes ses forces, et personne ne sait.
    final hold = i == rank && !top ? _unit((u - d) / 0.5) : 0.0;
    final grow = top ? 0.0 : beats / 3 * 0.9 + (beats > 0 ? 0.1 * (1 - pulse) : 0);
    final charge = top ? p : _unit((p - 0.42) / 0.58);
    final pop = i > 0 && u < 0.3 ? 1 - u / 0.3 : 0.0;
    final color = bubbleTiers[i].color, next = bubbleTiers[min(bubbleTiers.length - 1, i + 1)].color;

    final calm = Feel.calmEffects ? 0.3 : 1.0;
    final s = min(w / 390, h / 700), half = w / 2 / s, up = h * 0.52 / s, down = h * 0.48 / s;
    final screen = Rect.fromLTRB(-half - 40, -up - 40, half + 40, down + 40);
    // Jusqu'où vont les traits de lumière : plus loin que le coin de l'écran, même sur un grand écran secoué.
    final reach = Offset(half + 40, max(up, down) + 40).distance;
    void veil(Color c, double a) {
      if (a > 0.01) canvas.drawRect(screen, Paint()..color = c.withValues(alpha: _unit(a)));
    }

    canvas.save();
    canvas.translate(w / 2, h * 0.52);
    canvas.scale(s);
    const at = Offset.zero;

    // La mer s'assombrit, le plancton s'allume, quelque chose ouvre les yeux.
    veil(_night, done ? 0.8 * (1 - _ease(k / 0.5) * (rank >= 4 ? 0.3 : 0.75)) : min(0.88, 0.25 + i * 0.11 + charge * 0.12) * _unit(age / 0.4));
    for (var j = 0; j < 30; j++) {
      final x = _rnd(j + 60) * 2 * half - half + sin(age + j) * 12;
      final y = (_rnd(j + 80) * h / s - age * 18) % (h / s) - up;
      _glow(canvas, Offset(x, y), 5 + _rnd(j) * 7, color, (0.4 + 0.6 * sin(age * 3 + j).abs()) * (0.25 + 0.1 * i));
    }
    if (i >= 4 && !done) {
      final open = _unit((u - 0.2) / 0.6);
      for (final side in const [-1, 1]) {
        final eye = Offset(side * 134, -108);
        _glow(canvas, eye, 75 * open, color, open);
        canvas.save();
        canvas.translate(eye.dx, eye.dy);
        canvas.rotate(side * -0.3);
        canvas.scale(1, max(0.01, open * 0.5));
        _dot(canvas, Offset.zero, 30, color, open);
        _dot(canvas, Offset.zero, 9, _night, open);
        canvas.restore();
      }
    }
    if (done) {
      if (rank >= 4) veil(_night, (0.3 + 0.2 * (rank - 4)) * _unit(k / 0.2));
      // La rareté se voit à leur couleur, leur nombre et leur éclat ; à la fin, ils s'effacent en douceur.
      final spread = _back(k / 0.55), settle = 1 - 0.45 * _unit((k - 1.2) / 1.6), shine = bubbleTiers[rank].color;
      final fade = settle * _unit(bubbleTotal(rank) + 0.6 - age);
      _rays(canvas, at, shine, age * 0.5, 9 + rank * 2, reach * spread, (0.3 + rank * 0.06) * fade);
      if (rank >= 3) _rays(canvas, at, shine, -age * 0.8, 7, reach * spread, 0.2 * fade);
      if (rank >= 5) _rays(canvas, at, _white, -age * 1.6, 8, reach * spread, 0.2 * fade);
    }

    canvas.save();
    final punch = done && k <= 0.7 ? (1 - k / 0.7) * (rank * rank * 0.6 + 4) : 0.0;
    final shake = calm * (done ? punch : pulse * (2 + i * 1.4) + hold * (3 + i * 1.2) + pop * i * 2 + (top ? p * 7 : 0));
    if (shake > 0) canvas.translate(sin(age * 71) * shake, cos(age * 93) * shake * 0.7);

    // Le boss quitte son hameçon pour le milieu de l'écran.
    final move = _ease(age / 0.35);
    final from = (_bubbleCenter(f) - Offset(w / 2, h * 0.52)) / s;
    final hangLength = (f == _trophy ? _trophyLength : _hangLength(f)) / s;
    final length = lerpDouble(hangLength, done ? 240 : 188.0 + i * 8, move)!;
    final angle = lerpDouble(_hangAngle(f), -0.62 + sin(age * 7) * 0.05, move)!;
    final fishAt = Offset.lerp(from, at, move)!;

    final radius = (90.0 + i * 11) * (i > 0 ? 0.65 + 0.35 * _back(u / 0.35) : _back(age / 0.35)) * (1 + 0.09 * pulse);
    if (!done) {
      _glow(canvas, at, radius * (1.7 + pulse * 0.4), color, 0.2 + 0.06 * i + charge * 0.3);
      if (top) {
        _rays(canvas, at, color, age * 1.4, 12, reach, 0.15 + 0.3 * p);
      } else {
        _rays(canvas, at, next, age * 0.7, 9, reach, grow * 0.3 + pulse * 0.15);
      }
      _bubbleFish(canvas, f, fishAt, length, angle, 0.7 * charge, -up);
      _dot(canvas, at, radius, color, 0.13 + i * 0.015);
      _shell(canvas, at, radius, color, i);
      for (var j = 1; j <= i; j++) {
        _ring(canvas, at, radius - 8 * j, bubbleTiers[j - 1].color, 1.5, 0.4);
      }
      if (grow > 0) _cracks(canvas, at, radius, i * 31 + 3, grow, next);
      // La foudre à chaque « toum ».
      for (var b = 0; b < beats; b++) {
        final a = u - bubbleBeats[b] * d;
        if (a < 0.2) {
          _bolt(canvas, Offset(_rnd(i * 3 + b) * 2 * half - half, b.isOdd ? -up : down), Offset(0, b.isOdd ? -radius : radius),
              i * 13 + b * 5 + (a * 20).floor(), next, 1 - a / 0.2);
        }
        if (a < 0.35) _ring(canvas, at, radius + _ease(a / 0.35) * (30 + i * 10), next, 5 * (1 - a / 0.35), 1 - a / 0.35);
      }
      if (hold > 0) _glow(canvas, at, radius * 1.3, _white, hold * 0.7);
    } else {
      _bubbleFish(canvas, f, fishAt, length, angle, 0, -up);
    }
    // La coque précédente vole en éclats : toujours dans le même temps.
    if (i > 0 && u < 0.7 && !done) {
      _shards(canvas, at, 90.0 + (i - 1) * 11, bubbleTiers[i - 1].color, u / 0.7, i * 7, 11 + i);
      _ring(canvas, at, 90 + i * 11 + _ease(u / 0.45) * (90 + i * 25), color, 12 * (1 - u / 0.45), 1 - u / 0.45);
      _burst(canvas, at, u, i, color, i * 53, 12 + i * 5, 120.0 + i * 22, 0.75);
      _glow(canvas, at, 120.0 + i * 20, _white, 1 - u / 0.22);
    }
    if (done) {
      _shards(canvas, at, radius, color, k / 0.9, 77, 18);
      _drawFinale(canvas, rank, k, half, up, down);
    }
    canvas.restore();

    if (done) {
      veil(_white, calm * (0.55 + rank * 0.08) * (1 - k / 0.35));
    } else if (pop > 0 && u < 0.14) {
      veil(color, calm * (0.15 + 0.07 * i) * (1 - u / 0.14));
    }
    canvas.restore();
    _bubbleCard(canvas, Offset(w / 2, h * 0.52 - min(232 * s, h * 0.35)), s, i, done, pop);
  }

  /// Le bouquet : halo, ondes, éclats, feux d'artifice, pluie de pièces et le chiffre géant.
  void _drawFinale(Canvas canvas, int rank, double k, double half, double up, double down) {
    const at = Offset.zero;
    final color = bubbleTiers[rank].color;
    _glow(canvas, at, 120.0 + rank * 45, color, (1 - k / 1.1) * (0.5 + rank * 0.1));
    _glow(canvas, at, 90.0 + rank * 20, _white, 1 - k / 0.35);
    for (var n = 0; n < 2 + rank ~/ 2; n++) {
      final q = (k - n * 0.14) / 0.7;
      if (q > 0 && q < 1) _ring(canvas, at, 40 + _ease(q) * (200 + rank * 45), n.isOdd ? _white : color, (10 + rank * 2.5) * (1 - q), 1 - q);
    }
    _burst(canvas, at, k, rank, color, 1, 24 + rank * rank * 3, 160.0 + rank * 40, 0.9 + rank * 0.12);
    if (rank >= 3) _burst(canvas, at, k - 0.45, rank, _white, 400, 20 + rank * 6, 150.0 + rank * 30, 1);
    for (var n = 0; n < const [0, 0, 0, 2, 4, 7, 11][rank]; n++) {
      final q = k - 0.35 - n * 0.19;
      if (q <= 0 || q >= 0.8) continue;
      final spot = Offset((_rnd(n + 700) - 0.5) * 310, (_rnd(n + 800) - 0.5) * 420);
      _glow(canvas, spot, 70, bubbleTiers[n.isOdd ? rank : max(1, rank - 1)].color, 1 - q / 0.45);
      _burst(canvas, spot, q, 2, n.isOdd ? color : const Color(0xFFFFF3B0), 900 + n * 40, 18, 90, 0.8);
    }
    for (var j = 0; j < const [0, 6, 12, 20, 34, 52, 80][rank]; j++) {
      final q = k - _rnd(j + 200) * (0.5 + rank * 0.15);
      if (q < 0) continue;
      final y = -up - 30 + q * (180 + _rnd(j + 400) * 160) + 340 * q * q;
      final icon = Sprites.icons[const ['coin', 'coin', 'scale', 'xp'][j % 4]];
      if (y > down + 30 || icon == null) continue;
      final size = 22 + _rnd(j + 500) * 20, spin = cos(q * 7 + j) * 0.7 + 0.3;
      canvas.save();
      canvas.translate(_rnd(j + 300) * 2 * half - half, y);
      canvas.scale(spin == 0 ? 0.1 : spin, 1);
      canvas.drawImageRect(icon, Rect.fromLTWH(0, 0, icon.width.toDouble(), icon.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: size, height: size), Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    }
    // Le chiffre géant qui claque, puis bat doucement.
    final size = 50.0 + rank * 9, bottom = min(168.0, down - 92);
    if (rank >= 2) _glow(canvas, Offset(0, bottom), 150.0 + rank * 12, color, 0.55);
    canvas.save();
    canvas.translate(0, bottom);
    if (rank >= 4) canvas.rotate(-0.06);
    canvas.scale(lerpDouble(3.6, 1, _back(k / 0.32))! * (1 + (rank > 0 ? 0.045 * sin(k * 9) : 0)));
    _text(canvas, '×${bubbleTiers[rank].shown}', Offset(0, -size * 0.6), size: size, color: rank > 0 ? color : _white, outline: true, center: true);
    canvas.restore();
    if (rank >= 1 && k > 0.2) {
      final label = 18.0 + rank * 2;
      canvas.save();
      canvas.translate(0, bottom + 32 + rank * 4.5);
      canvas.scale(max(0.01, _back((k - 0.2) / 0.3)));
      _text(canvas, '${bubbleTiers[rank].name.text.toUpperCase()} !', Offset(0, -label * 0.6), size: label, outline: true, center: true);
      canvas.restore();
    }
  }

  /// L'étiquette du haut : le rang atteint, son chiffre et les sept crans.
  void _bubbleCard(Canvas canvas, Offset at, double s, int i, bool done, double bump) {
    final tier = bubbleTiers[i];
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(s * (1 + 0.12 * bump));
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(-122, -52, 244, 108), const Radius.circular(20));
    canvas.drawRRect(box, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = tier.color);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-66, -45, 132, 23), const Radius.circular(11)), Paint()..color = tier.color);
    _text(canvas, tier.name.text, const Offset(0, -43), size: 15, bold: true, center: true, color: const Color(0xFF123C4C), shadow: false);
    _text(canvas, '×${tier.shown}', const Offset(0, -23), size: 36, bold: true, center: true, color: const Color(0xFF0F8EA0), shadow: false);
    // La chance ne s'affiche qu'une fois le rang connu pour de bon.
    if (done && i > 0) {
      final odds = bubbleOdds(i, boost: _bubbleBoost, pityMax: stats.cards.pityMax);
      _text(canvas, tr('1 chance sur $odds', '1 in $odds chance'), const Offset(0, 21),
          size: 12, center: true, color: const Color(0xFF4F7380), shadow: false);
    }
    for (var j = 0; j < bubbleTiers.length; j++) {
      final c = Offset(-54.0 + j * 18, 45), r = j == i ? 6.5 : 4.5;
      canvas.drawCircle(c, r, Paint()..color = j <= i ? bubbleTiers[j].color : const Color(0xFFD7EEF0));
      _ring(canvas, c, r, j == i ? const Color(0xFF123C4C) : const Color(0xFF8FDCD3), 1.5, 1);
    }
    canvas.restore();
  }
}
