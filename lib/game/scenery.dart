import 'dart:math';
import 'dart:ui';

import 'sprites.dart';

/// Décor commun à la surface et à la plongée, dans le style « réaliste » (style 2).

const skyColors = [Color(0xFF2F7FD0), Color(0xFF7DBDEB), Color(0xFFCFE9F6)];
const surfaceWater = Color(0xFF0F6A8F);

/// Ciel et montagnes enneigées au-dessus de [horizon] (coordonnées écran).
void drawSky(Canvas canvas, double w, double horizon, double t) {
  final sky = Rect.fromLTWH(0, 0, w, horizon);
  final img = Sprites.bgSurface;
  if (img != null) {
    final k = w / img.width;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(0, horizon - img.height * k, w, img.height * k), Paint()..filterQuality = FilterQuality.medium);
    if (horizon - img.height * k > 0) {
      canvas.drawRect(Rect.fromLTWH(0, 0, w, horizon - img.height * k + 1), Paint()..color = const Color(0xFF0062DD));
    }
    return;
  }
  canvas.drawRect(sky, Paint()..shader = Gradient.linear(Offset.zero, Offset(0, horizon), skyColors, [0, 0.6, 1]));

  // Soleil voilé.
  final sun = Offset(w * 0.82, horizon * 0.3);
  canvas.drawCircle(sun, 70, Paint()..shader = Gradient.radial(sun, 70, [const Color(0x88FFF6E0), const Color(0x00FFF6E0)]));
  canvas.drawCircle(sun, 22, Paint()..color = const Color(0xFFFFF8E8));

  // Deux chaînes de montagnes : la plus lointaine plus claire.
  _range(canvas, w, horizon, [0.0, 0.18, 0.34, 0.55, 0.72, 0.9, 1.05], [0.0, 0.42, 0.25, 0.55, 0.3, 0.48, 0.1],
      const Color(0xFFB7D3E6), const Color(0xFFF4F8FB), horizon * 0.55);
  _range(canvas, w, horizon, [-0.05, 0.12, 0.3, 0.46, 0.66, 0.86, 1.05], [0.0, 0.3, 0.12, 0.36, 0.15, 0.28, 0.05],
      const Color(0xFF7FA8C2), const Color(0xFFE8F0F5), horizon * 0.5);

  // Petits sapins sur la rive gauche.
  final pine = Paint()..color = const Color(0xFF2F6B4A);
  for (var i = 0; i < 6; i++) {
    final x = w * (0.02 + i * 0.045);
    final ht = 26.0 + (i * 7 % 13);
    canvas.drawPath(
      Path()
        ..moveTo(x, horizon - ht)
        ..lineTo(x - ht * 0.32, horizon)
        ..lineTo(x + ht * 0.32, horizon)
        ..close(),
      pine,
    );
  }
}

void _range(Canvas canvas, double w, double horizon, List<double> xs, List<double> hs, Color rock, Color snow, double maxH) {
  final path = Path()..moveTo(xs.first * w, horizon);
  for (var i = 0; i < xs.length; i++) {
    path.lineTo(xs[i] * w, horizon - hs[i] * maxH * 1.6);
  }
  path
    ..lineTo(xs.last * w, horizon)
    ..close();
  canvas.drawPath(
    path,
    Paint()..shader = Gradient.linear(Offset(0, horizon - maxH), Offset(0, horizon), [rock, rock.withValues(alpha: 0.85)]),
  );
  // Neige sur les sommets les plus hauts.
  final snowP = Paint()..color = snow;
  for (var i = 1; i < xs.length - 1; i++) {
    if (hs[i] < 0.3) continue;
    final top = Offset(xs[i] * w, horizon - hs[i] * maxH * 1.6);
    final l = Offset(xs[i - 1] * w, horizon - hs[i - 1] * maxH * 1.6);
    final r = Offset(xs[i + 1] * w, horizon - hs[i + 1] * maxH * 1.6);
    const k = 0.28;
    canvas.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..lineTo(top.dx + (l.dx - top.dx) * k, top.dy + (l.dy - top.dy) * k)
        ..lineTo(top.dx + (l.dx - top.dx) * k * 0.5 + 6, top.dy + (l.dy - top.dy) * k * 0.8)
        ..lineTo(top.dx + (r.dx - top.dx) * k * 0.6, top.dy + (r.dy - top.dy) * k * 0.9)
        ..lineTo(top.dx + (r.dx - top.dx) * k, top.dy + (r.dy - top.dy) * k)
        ..close(),
      snowP,
    );
  }
}

/// Rayons de lumière qui descendent en biais sous la surface. [strength] de 0 à 1.
void drawLightRays(Canvas canvas, Rect area, double t, double strength) {
  if (strength <= 0.01) return;
  for (var i = 0; i < 5; i++) {
    final x = area.left + area.width * (0.05 + i * 0.24) + sin(t * 0.4 + i * 1.7) * 18;
    final wd = 40.0 + (i * 37 % 50);
    final a = strength * (0.10 + 0.05 * sin(t * 0.7 + i));
    canvas.drawPath(
      Path()
        ..moveTo(x, area.top)
        ..lineTo(x + wd, area.top)
        ..lineTo(x + wd + area.height * 0.35, area.bottom)
        ..lineTo(x + area.height * 0.35 - wd * 0.3, area.bottom)
        ..close(),
      Paint()
        ..shader = Gradient.linear(
          Offset(0, area.top),
          Offset(0, area.bottom),
          [Color.fromRGBO(220, 245, 255, a), const Color(0x00DCF5FF)],
        ),
    );
  }
}

/// Fond marin : sable, rochers et algues, posé sur le bas de [area].
void drawSeabed(Canvas canvas, Rect area, double t, {int world = 0}) {
  final img = Sprites.seabed;
  if (img != null) {
    final k = area.width / img.width;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    // Le même fond, à la lumière du monde : braise dans les mers volcaniques, nuit violette dans la mer astrale.
    final tint = switch (world) { 2 => const Color(0xFFC9705A), 3 => const Color(0xFF8E86E0), _ => null };
    if (tint != null) paint.colorFilter = ColorFilter.mode(tint, BlendMode.modulate);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(area.left, area.bottom - img.height * k, area.width, img.height * k), paint);
    return;
  }
  final w = area.width, b = area.bottom;
  // Sable ondulé.
  final sand = Path()..moveTo(area.left, b);
  for (double x = 0; x <= w; x += 12) {
    sand.lineTo(area.left + x, b - 60 - sin(x / 70) * 10 - cos(x / 23) * 4);
  }
  sand
    ..lineTo(area.right, b)
    ..close();
  canvas.drawPath(sand, Paint()..shader = Gradient.linear(Offset(0, b - 80), Offset(0, b), [const Color(0xFFB9A27A), const Color(0xFF7D6A4C)]));
  // Rochers.
  for (final (cx, r) in [(0.12, 46.0), (0.55, 64.0), (0.9, 40.0)]) {
    final c = Offset(area.left + w * cx, b - 58);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: r * 2.2, height: r * 1.5),
      Paint()..shader = Gradient.linear(c - Offset(0, r), c + Offset(0, r), [const Color(0xFF5A6C70), const Color(0xFF34444B)]),
    );
  }
  // Algues qui ondulent.
  final weed = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 5;
  for (var i = 0; i < 9; i++) {
    final x = area.left + w * (0.04 + i * 0.115);
    final ht = 70.0 + (i * 29 % 60);
    weed.color = [const Color(0xFF2E7A4A), const Color(0xFF3E8A50), const Color(0xFF24663E)][i % 3];
    canvas.drawPath(
      Path()
        ..moveTo(x, b - 50)
        ..quadraticBezierTo(x + sin(t + i) * 18, b - 50 - ht * 0.5, x + sin(t * 1.3 + i) * 12, b - 50 - ht),
      weed,
    );
  }
}

/// Volcan : silhouette, cratère rougeoyant, panache de fumée.
void _volcano(Canvas canvas, double t, double cx, double base, double hw, double ht, Color col) {
  final top = base - ht;
  final path = Path()
    ..moveTo(cx - hw, base)
    ..quadraticBezierTo(cx - hw * 0.35, top + ht * 0.25, cx - hw * 0.14, top)
    ..lineTo(cx + hw * 0.14, top)
    ..quadraticBezierTo(cx + hw * 0.35, top + ht * 0.25, cx + hw, base)
    ..close();
  canvas.drawPath(path, Paint()..color = col);
  canvas.drawOval(Rect.fromCenter(center: Offset(cx, top + 2), width: hw * 0.3, height: 8),
      Paint()..color = Color.fromRGBO(255, 120, 40, 0.75 + 0.2 * sin(t * 3 + cx))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
  for (var i = 0; i < 6; i++) {
    final k = ((t * 0.12 + i / 6) % 1.0);
    canvas.drawCircle(Offset(cx + sin(k * 4 + i) * 10 + k * 40, top - 10 - k * 120), 10 + k * 26,
        Paint()..color = Color.fromRGBO(70, 55, 65, 0.45 * (1 - k)));
  }
}

/// Ciel de la mer préhistorique : couchant orangé, volcans fumants à l'horizon, ptérosaures au loin.
void drawPrehistoricSky(Canvas canvas, double w, double horizon, double t) {
  canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizon),
      Paint()
        ..shader = Gradient.linear(Offset(0, horizon - 520), Offset(0, horizon),
            const [Color(0xFF5B3A52), Color(0xFFD9764A), Color(0xFFF6C27A)], [0, 0.65, 1]));
  // Soleil voilé.
  canvas.drawCircle(Offset(w * 0.72, horizon - 150), 34, Paint()..color = const Color(0xCCFFE0A3));
  canvas.drawCircle(Offset(w * 0.72, horizon - 150), 60,
      Paint()..color = const Color(0x55FFD08A)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
  _volcano(canvas, t, w * 0.22, horizon, w * 0.3, 120, const Color(0xFF4A2F45));
  _volcano(canvas, t, w * 0.86, horizon, w * 0.22, 78, const Color(0xFF5C3A4E));
  // Ptérosaures qui planent.
  final wing = Paint()
    ..color = const Color(0xFF3B2638)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 3; i++) {
    final x = ((t * (14 + i * 5) + i * 160) % (w + 80)) - 40;
    final y = horizon - 230 + i * 34 + sin(t + i) * 6;
    final flap = sin(t * 2.5 + i) * 4;
    canvas.drawPath(
        Path()
          ..moveTo(x - 14, y - flap)
          ..quadraticBezierTo(x - 6, y - 6, x, y)
          ..quadraticBezierTo(x + 6, y - 6, x + 14, y - flap),
        wing);
  }
  // Ligne d'horizon brumeuse.
  canvas.drawRect(Rect.fromLTWH(0, horizon - 14, w, 14),
      Paint()..shader = Gradient.linear(Offset(0, horizon - 14), Offset(0, horizon), const [Color(0x00F6C27A), Color(0xAAF6C27A)]));
}

/// Débris flottants de la mer préhistorique (pas de fond : tout dérive) — fougères et crinoïdes fondus dans l'eau.
void drawPrehistoricDrift(Canvas canvas, int kind, Offset c, double s, double t, double alpha) {
  final colTop = Color.fromRGBO(16, 42, 34, 0);
  final colMid = Color.fromRGBO(18, 48, 38, alpha * 0.85);
  final colBot = Color.fromRGBO(16, 42, 34, 0);
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  canvas.save();
  canvas.translate(c.dx, c.dy);
  switch (kind) {
    case 0: // Grande fronde de fougère étirée avec fondu doux en haut et en bas
      final sway = sin(t * 0.65 + c.dx * 0.01) * 0.10;
      canvas.rotate(-0.22 + sway);
      final h = 155.0 * s;
      stroke
        ..strokeWidth = 3.2 * s
        ..shader = Gradient.linear(Offset(0, h * 0.45), Offset(0, -h * 0.55), [colBot, colMid, colTop], [0, 0.48, 1]);
      canvas.drawLine(Offset(0, h * 0.45), Offset(0, -h * 0.55), stroke);
      for (var i = -5; i <= 7; i++) {
        final f = 1.0 - (i.abs() / 8.5);
        final y = -i * 12.0 * s;
        final l = (38.0 * f + 6.0) * s;
        final leafCol = Color.fromRGBO(18, 48, 38, alpha * 0.72 * f.clamp(0.1, 1.0));
        final lp = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * s
          ..strokeCap = StrokeCap.round
          ..shader = Gradient.linear(
            Offset(-l, y),
            Offset(l, y),
            [leafCol.withValues(alpha: 0), leafCol, leafCol, leafCol.withValues(alpha: 0)],
            [0.0, 0.25, 0.75, 1.0],
          );
        canvas.drawLine(Offset(-l, y - 5 * s), Offset(l, y - 5 * s), lp);
      }
    default: // Crinoïde / algue longue élargie avec fondu haut/bas et latéral
      final h = 175.0 * s;
      final path = Path()..moveTo(0, h * 0.48);
      for (var k = 1; k <= 10; k++) {
        final frac = k / 10.0;
        path.lineTo(sin(t * 0.8 + k * 0.7 + c.dx * 0.01) * 14 * s, h * 0.48 - frac * h);
      }
      stroke
        ..strokeWidth = 3.4 * s
        ..shader = Gradient.linear(Offset(0, h * 0.48), Offset(0, -h * 0.52), [colBot, colMid, colTop], [0, 0.5, 1]);
      canvas.drawPath(path, stroke);
      for (var i = 0; i < 9; i++) {
        final frac = i / 8.0;
        final fade = sin(frac * pi);
        final a = -pi / 2 + (i - 4) * 0.28 + sin(t * 1.1 + i) * 0.07;
        final tip = Offset(0, -h * 0.08) + Offset(cos(a), sin(a)) * (44.0 * s * (0.65 + 0.35 * fade));
        final lp = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * s
          ..strokeCap = StrokeCap.round
          ..shader = Gradient.linear(
            Offset(0, -h * 0.08),
            tip,
            [Color.fromRGBO(18, 48, 38, alpha * 0.75 * fade), const Color(0x00123026)],
          );
        canvas.drawLine(Offset(0, -h * 0.08), tip, lp);
      }
  }
  canvas.restore();
}

/// Ciel des mers volcaniques (Monde 3) : ciel ambré/braise, volcans actifs et cendres dorées.
void drawVolcanicSky(Canvas canvas, double w, double horizon, double t) {
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, horizon),
    Paint()
      ..shader = Gradient.linear(
        Offset(0, horizon - 520),
        Offset(0, horizon),
        const [Color(0xFF2B0F0E), Color(0xFF7A261B), Color(0xFFD96A26), Color(0xFFF5B85B)],
        const [0, 0.45, 0.8, 1],
      ),
  );
  // Lueur volcanique.
  final glow = Offset(w * 0.52, horizon - 20);
  canvas.drawCircle(
    glow,
    w * 0.48,
    Paint()..shader = Gradient.radial(glow, w * 0.48, const [Color(0x66FF8F33), Color(0x00FF5722)]),
  );
  // Silhouettes de volcans.
  _volcano(canvas, t, w * 0.1, horizon, w * 0.26, 70, const Color(0xFF4A1D17));
  _volcano(canvas, t, w * 0.92, horizon, w * 0.3, 96, const Color(0xFF3A1613));
  _volcano(canvas, t, w * 0.5, horizon, w * 0.36, 170, const Color(0xFF291210));
  // Braises flottantes.
  final ember = Paint()..color = const Color(0xCCFFD166);
  for (var i = 0; i < 14; i++) {
    final x = (i * 73.0 + t * 18 * (i.isEven ? 1 : -0.6)) % w;
    final y = horizon - ((i * 41.0 + t * 28) % max(40.0, horizon));
    canvas.drawCircle(Offset(x, y), 1.8 + (i % 3) * 0.8, ember);
  }
}

/// Ciel de la mer astrale (Monde 4) : nuit indigo, aurore boréale, planète à anneaux et étoiles.
void drawAstralSky(Canvas canvas, double w, double horizon, double t) {
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, horizon),
    Paint()
      ..shader = Gradient.linear(
        Offset(0, horizon - 520),
        Offset(0, horizon),
        const [Color(0xFF07061A), Color(0xFF1A1447), Color(0xFF3A2470), Color(0xFF2C5B8C)],
        const [0, 0.45, 0.78, 1],
      ),
  );
  // Aurore : deux voiles ondulants qui se fondent vers le haut.
  for (final (y0, tall, speed, color) in [
    (horizon * 0.52, 110.0, 0.45, const Color(0xFF9C7CF2)),
    (horizon * 0.4, 90.0, 0.6, const Color(0xFF40FFD9)),
  ]) {
    double wave(double x) => y0 + sin(x / 65 + t * speed) * 20 + sin(x / 31 + t * speed * 1.7) * 6;
    final veil = Path()..moveTo(-10, wave(-10));
    for (double x = 0; x <= w + 12; x += 12) {
      veil.lineTo(x, wave(x));
    }
    for (double x = w + 12; x >= -12; x -= 12) {
      veil.lineTo(x, wave(x) - tall);
    }
    veil.close();
    canvas.drawPath(
        veil,
        Paint()
          ..shader = Gradient.linear(Offset(0, y0 - tall), Offset(0, y0 + 26),
              [color.withValues(alpha: 0), color.withValues(alpha: 0.42), color.withValues(alpha: 0.10)], const [0, 0.75, 1])
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
  }
  // Planète à anneau : l'arrière de l'anneau passe derrière elle.
  final p = Offset(w * 0.76, horizon * 0.28);
  final ringBox = Rect.fromCenter(center: p, width: 88, height: 20);
  final ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.5
    ..color = const Color(0xCCFFE08A);
  canvas.drawArc(ringBox, pi, pi, false, ring);
  canvas.drawCircle(
      p, 26, Paint()..shader = Gradient.radial(p - const Offset(9, 10), 40, const [Color(0xFFD9C6FF), Color(0xFF9C7CF2), Color(0xFF4B3A94)], const [0, 0.5, 1]));
  canvas.drawArc(ringBox, 0, pi, false, ring);
  // Étoiles scintillantes.
  for (var i = 0; i < 28; i++) {
    final x = (i * 59.0) % w;
    final y = (i * 37.0) % max(40.0, horizon - 10);
    final a = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.2 + i));
    canvas.drawCircle(Offset(x, y), i % 5 == 0 ? 2.4 : 1.4, Paint()..color = Color.fromRGBO(255, 250, 220, a));
  }
}

