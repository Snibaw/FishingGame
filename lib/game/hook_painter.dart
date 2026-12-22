import 'dart:ui';

import 'sprites.dart';

/// Hameçon porté (nom de HookSkin). Sans image, c'est l'hameçon d'acier dessiné en code.
String hookSkinName = 'classique';

/// Taille des dessins à l'écran : environ 46 points de haut.
const double _spriteScale = 0.18;

/// Centre de l'anneau par rapport au point qui touche les poissons, placé dans le creux de l'hameçon.
const Offset _ring = Offset(6, -26);

/// Haut de l'anneau, où s'attache le fil.
const Offset hookEye = Offset(6, -31);

/// Dessine l'hameçon [skin] (celui du joueur par défaut) ; [p] est le point qui touche les poissons.
void drawHook(Canvas canvas, Offset p, {double alpha = 1, String? skin}) {
  final a = alpha.clamp(0.0, 1.0);
  final sprite = Sprites.hooks[skin ?? hookSkinName];
  if (sprite != null) {
    final (img, ring) = sprite;
    final at = p + _ring - ring * _spriteScale;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(at.dx, at.dy, img.width * _spriteScale, img.height * _spriteScale),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, a)
        ..filterQuality = FilterQuality.medium,
    );
    return;
  }
  canvas.save();
  canvas.translate(p.dx, p.dy);
  final body = Path()
    ..addOval(Rect.fromCircle(center: _ring, radius: 3.6))
    ..moveTo(6, -22)
    ..lineTo(7, 4)
    ..arcToPoint(const Offset(-9, 3), radius: const Radius.circular(8))
    ..lineTo(-10, -5)
    ..lineTo(-5.5, 0);
  for (final (width, r, g, b) in const [(6.0, 38, 50, 64), (3.2, 205, 214, 222)]) {
    canvas.drawPath(
      body,
      Paint()
        ..color = Color.fromRGBO(r, g, b, a)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
  canvas.restore();
}
