import 'dart:math';
import 'dart:ui';

import '../data/crew.dart';
import 'flag_painter.dart' show crewFlag, drawFlag;
import 'sprites.dart';

/// Largeur à l'écran du bateau dessiné à partir de l'image.
const double boatSpriteWidth = 270;

/// Habillage porté par le bateau (nom de BoatSkin). Sans image, le bateau garde son dessin habituel.
String boatSkinName = 'classique';

/// Équipiers connectés, assis sur le bateau : leur personnage et ce qu'ils font. Trois au plus.
List<({String character, MateDoing doing})> boatMates = const [];

/// Places à bord : deux à la poupe, une à la proue. Le bas du buste, puis le bout de la canne, dans un bateau de 900 de large.
const _seats = [
  (Offset(192, 428), Offset(-34, 262)),
  (Offset(792, 384), Offset(985, 300)),
  (Offset(74, 430), Offset(4, 300)),
];
const _bustHeight = 160.0;

/// Milieu du visage de l'équipier numéro [i], par rapport au centre du bateau à la ligne de flottaison.
Offset mateFace(int i) => (_seats[i].$1 - Offset(450, _bustHeight * 0.55 + (_worn?.$3 ?? 525))) * (boatSpriteWidth / 900);

/// Dessine les équipiers dans le repère de l'image du bateau, puis remet la coque devant eux.
void _drawMates(Canvas canvas, Image boat, double time) {
  // Le bord du pont : presque plat, il remonte vers la proue.
  final hull = Path()
    ..moveTo(0, 418)
    ..lineTo(430, 424)
    ..lineTo(660, 402)
    ..lineTo(870, 372)
    ..lineTo(900, 372)
    ..lineTo(900, 640)
    ..lineTo(0, 640)
    ..close();
  for (var i = 0; i < boatMates.length && i < _seats.length; i++) {
    final (seat, tip) = _seats[i];
    final m = boatMates[i], sprite = Sprites.sailors[m.character];
    if (sprite == null) continue;
    final left = tip.dx < seat.dx, fishing = m.doing == MateDoing.dive || m.doing == MateDoing.boss;
    if (fishing) {
      final fight = m.doing == MateDoing.boss;
      // Face à un boss, la canne plie et tremble.
      final end = tip + (fight ? Offset(left ? 26 : -26, 66 + sin(time * 21 + i) * 9) : Offset(0, sin(time * 1.7 + i * 2) * 4));
      final hand = seat + Offset(left ? -44 : 44, -52);
      final rod = Path()
        ..moveTo(hand.dx, hand.dy)
        ..quadraticBezierTo((hand.dx * 0.35 + end.dx * 0.65), min(hand.dy, end.dy) - (fight ? 96 : 34), end.dx, end.dy);
      canvas.drawPath(
          rod,
          Paint()
            ..color = const Color(0xFF5B3A26)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 7);
      canvas.drawLine(end, Offset(end.dx + (fight ? sin(time * 13 + i) * 12 : 0), 700), Paint()
        ..color = const Color(0xBBFFFFFF)
        ..strokeWidth = 3.4);
    }
    final w = _bustHeight * sprite.width / sprite.height;
    canvas.save();
    canvas.translate(seat.dx, seat.dy + sin(time * 1.9 + i * 1.3) * 2.5);
    // Les portraits regardent à droite : à la poupe, on se tourne vers sa ligne.
    if (left) canvas.scale(-1, 1);
    canvas.drawImageRect(sprite, Offset.zero & Size(sprite.width.toDouble(), sprite.height.toDouble()), Rect.fromLTWH(-w / 2, -_bustHeight, w, _bustHeight),
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }
  canvas.save();
  canvas.clipPath(hull);
  canvas.drawImage(boat, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
}

/// Image à dessiner avec ses repères : bout de la canne et ligne de flottaison.
(Image, Offset, double)? get _worn {
  final img = Sprites.boats['skin_$boatSkinName'];
  final marks = Sprites.skinMarks[boatSkinName];
  if (img != null && marks != null) return (img, marks.$1, marks.$2);
  final base = Sprites.boat;
  return base == null ? null : (base, Sprites.boatRodTip, Sprites.boatWaterline);
}

/// Bout de la canne par rapport au centre de la ligne de flottaison du bateau.
Offset get boatRodTip {
  final worn = _worn;
  if (worn == null) return const Offset(78, -66);
  final (img, tip, water) = worn;
  final k = boatSpriteWidth / img.width;
  return Offset((tip.dx - img.width / 2) * k, (tip.dy - water) * k);
}

/// Petite barque de pêche, dessinée en formes plates. [c] est le centre à la ligne de flottaison.
/// Renvoie la position du bout de la canne, d'où part le fil.
/// [time] : l'horloge de la scène, pour le fanion et les équipiers ; sans elle, le bateau est seul.
Offset drawBoat(Canvas canvas, Offset c, {double tilt = 0, double? time}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(tilt);
  if (_worn case (final img, _, final water)) {
    final k = boatSpriteWidth / img.width;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(-boatSpriteWidth / 2, -water * k, boatSpriteWidth, img.height * k),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final mast = Sprites.flagMarks[boatSkinName];
    final mates = time != null && boatMates.isNotEmpty;
    if (mast != null || mates) {
      canvas.scale(k);
      canvas.translate(-img.width / 2, -water);
      if (mast != null) drawFlag(canvas, mast, const Size(118, 78), crewFlag, wind: time ?? 1);
      if (mates) _drawMates(canvas, img, time);
    }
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
