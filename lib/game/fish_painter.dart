import 'dart:math';
import 'dart:ui';

import '../data/species.dart';

/// Dessine un poisson centré sur [center], tourné vers la droite si [dir] > 0.
/// La bouche est au bout du museau, en (center.x + dir * length / 2).
void drawFish(
  Canvas canvas,
  Species s,
  Offset center, {
  required double length,
  double dir = 1,
  double wobble = 0,
  bool silhouette = false,
  bool showMouth = true,
}) {
  final h = length * s.bodyRatio;
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(dir < 0 ? -1 : 1, 1);

  final dark = silhouette ? const Color(0xFF10202E) : s.color;
  final light = silhouette ? const Color(0xFF10202E) : s.belly;

  // Queue, qui ondule.
  canvas.save();
  canvas.translate(-length * 0.42, 0);
  canvas.rotate(sin(wobble) * 0.25);
  final tail = Path()
    ..moveTo(0, 0)
    ..lineTo(-length * 0.2, -h * 0.5)
    ..quadraticBezierTo(-length * 0.13, 0, -length * 0.2, h * 0.5)
    ..close();
  canvas.drawPath(tail, Paint()..color = dark);
  canvas.restore();

  // Nageoire dorsale.
  final fin = Path()
    ..moveTo(-length * 0.15, -h * 0.4)
    ..quadraticBezierTo(0, -h * 0.85, length * 0.12, -h * 0.42)
    ..close();
  canvas.drawPath(fin, Paint()..color = dark.withValues(alpha: 0.9));

  // Corps, en dégradé dos foncé / ventre clair.
  final body = Rect.fromCenter(center: Offset.zero, width: length * 0.95, height: h);
  canvas.drawOval(
    body,
    Paint()
      ..shader = Gradient.linear(
        Offset(0, -h / 2),
        Offset(0, h / 2),
        [dark, Color.lerp(dark, light, 0.5)!, light],
        [0, 0.55, 1],
      ),
  );

  if (!silhouette) {
    // Reflet.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(length * 0.05, -h * 0.18), width: length * 0.5, height: h * 0.18),
      Paint()..color = const Color(0x33FFFFFF),
    );
    // Œil.
    final eye = Offset(length * 0.3, -h * 0.1);
    final eyeR = max(2.5, h * 0.11);
    canvas.drawCircle(eye, eyeR, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(eye + Offset(eyeR * 0.25, 0), eyeR * 0.55, Paint()..color = const Color(0xFF111111));
    // Bouche : un petit anneau clair, pour que le joueur la voie bien.
    if (showMouth) {
      final mouth = Offset(length * 0.47, h * 0.08);
      canvas.drawCircle(mouth, max(2.5, h * 0.09), Paint()..color = const Color(0xFF3A1A1A));
      canvas.drawCircle(
        mouth,
        max(3.5, h * 0.12),
        Paint()
          ..color = const Color(0x88FFE0B2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    // Points lumineux des espèces des abysses.
    if (s.glows) {
      final glow = Paint()
        ..color = s.belly
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      for (var i = 0; i < 4; i++) {
        canvas.drawCircle(Offset(-length * 0.25 + i * length * 0.15, h * 0.28), 2.2, glow);
      }
    }
  }
  canvas.restore();
}
