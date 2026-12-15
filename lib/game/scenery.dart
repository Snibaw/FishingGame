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
      canvas.drawRect(Rect.fromLTWH(0, 0, w, horizon - img.height * k + 1), Paint()..color = skyColors.first);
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
void drawSeabed(Canvas canvas, Rect area, double t) {
  final img = Sprites.seabed;
  if (img != null) {
    final k = area.width / img.width;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(area.left, area.bottom - img.height * k, area.width, img.height * k), Paint()..filterQuality = FilterQuality.medium);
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
