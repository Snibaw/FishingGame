import 'dart:math';
import 'dart:ui';

import 'sprites.dart';

/// Largeur à l'écran du bateau dessiné à partir de l'image.
const double boatSpriteWidth = 270;

/// Bout de la canne par rapport au centre de la ligne de flottaison du bateau.
Offset get boatRodTip {
  final img = Sprites.boat;
  if (img == null) return const Offset(78, -66);
  final k = boatSpriteWidth / img.width;
  return Offset((Sprites.boatRodTip.dx - img.width / 2) * k, (Sprites.boatRodTip.dy - Sprites.boatWaterline) * k);
}

/// Petite barque de pêche, dessinée en formes plates. [c] est le centre à la ligne de flottaison.
/// Renvoie la position du bout de la canne, d'où part le fil.
Offset drawBoat(Canvas canvas, Offset c, {double tilt = 0}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(tilt);
  final img = Sprites.boat;
  if (img != null) {
    final k = boatSpriteWidth / img.width;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(-boatSpriteWidth / 2, -Sprites.boatWaterline * k, boatSpriteWidth, img.height * k),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
    final t = boatRodTip;
    return c + Offset(t.dx * cos(tilt) - t.dy * sin(tilt), t.dx * sin(tilt) + t.dy * cos(tilt));
  }

  // Ombre douce sous la coque.
  canvas.drawOval(
    const Rect.fromLTWH(-66, 2, 132, 12),
    Paint()
      ..color = const Color(0x33000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );

  // Coque : bordé foncé, liseré clair, fond rouge.
  final hull = Path()
    ..moveTo(-68, -16)
    ..lineTo(68, -16)
    ..quadraticBezierTo(60, 10, 34, 12)
    ..lineTo(-36, 12)
    ..quadraticBezierTo(-58, 10, -68, -16)
    ..close();
  canvas.drawPath(
    hull,
    Paint()
      ..shader = Gradient.linear(const Offset(0, -16), const Offset(0, 12), [const Color(0xFFE76F51), const Color(0xFFB5483A)]),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(-70, -21, 140, 7), const Radius.circular(3.5)),
    Paint()..color = const Color(0xFFF4E9D8),
  );
  canvas.drawLine(const Offset(-60, -4), const Offset(58, -4), Paint()..color = const Color(0x33FFFFFF)..strokeWidth = 2);

  // Pêcheur stylisé (corps arrondi, bonnet) assis à l'arrière.
  canvas.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(4, -46, 20, 27), const Radius.circular(9)),
    Paint()..color = const Color(0xFFF4A261),
  );
  canvas.drawCircle(const Offset(14, -53), 8, Paint()..color = const Color(0xFFFFDDB8));
  canvas.drawPath(
    Path()
      ..moveTo(5, -54)
      ..quadraticBezierTo(14, -68, 23, -54)
      ..close(),
    Paint()..color = const Color(0xFF264653),
  );

  // Canne : légèrement courbée, du pêcheur jusqu'au bout.
  final rod = Path()
    ..moveTo(18, -34)
    ..quadraticBezierTo(52, -58, boatRodTip.dx, boatRodTip.dy);
  canvas.drawPath(
    rod,
    Paint()
      ..color = const Color(0xFF3D2B1F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round,
  );
  canvas.restore();

  // Position du bout de la canne en tenant compte de l'inclinaison.
  return c + Offset(boatRodTip.dx * cos(tilt) - boatRodTip.dy * sin(tilt), boatRodTip.dx * sin(tilt) + boatRodTip.dy * cos(tilt));
}
