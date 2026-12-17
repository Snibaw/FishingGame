import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show HSVColor;

import '../data/species.dart';
import '../data/variants.dart';
import 'sprites.dart';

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
  Color silhouetteColor = const Color(0xFF10202E),
  bool showMouth = true,
  Variant variant = Variant.normal,
  Mutation mutation = Mutation.aucune,
}) {
  final h = length * s.bodyRatio;
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(dir < 0 ? -1 : 1, 1);

  final (dark, light) = silhouette ? (silhouetteColor, silhouetteColor) : variantColors(s, variant, wobble);

  if (!silhouette && mutation == Mutation.lumineux) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: length * 1.4, height: h * 2.2),
      Paint()
        ..color = light.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
  }
  if (!silhouette && variant != Variant.normal && variant != Variant.fantome) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: length * 1.15, height: h * 1.6),
      Paint()
        ..color = variant.color.withValues(alpha: 0.25 + 0.15 * sin(wobble * 0.7))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }
  if (!silhouette && mutation == Mutation.deuxTetes) {
    // Une deuxième tête, juste au-dessus de la première.
    final head = Offset(length * 0.3, -h * 0.42);
    canvas.drawCircle(head, h * 0.28, Paint()..color = Color.lerp(dark, light, 0.4)!);
    canvas.drawCircle(head + Offset(h * 0.06, -h * 0.04), max(2.0, h * 0.08), Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(head + Offset(h * 0.08, -h * 0.04), max(1.2, h * 0.045), Paint()..color = const Color(0xFF111111));
  }

  final sprite = Sprites.fish[s.id];
  if (sprite != null) {
    final k = spriteStretch[s.id];
    if (k != null) canvas.scale(1, k);
    _drawSprite(canvas, sprite, length, wobble, silhouette, variant, silhouetteColor);
    canvas.restore();
    return;
  }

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

/// Couleurs (dos, ventre) d'une espèce selon sa variante.
(Color, Color) variantColors(Species s, Variant v, double t) {
  switch (v) {
    case Variant.normal:
      return (s.color, s.belly);
    case Variant.argente:
      return (const Color(0xFF9AA7B5), const Color(0xFFF7FAFC));
    case Variant.dore:
      return (const Color(0xFFC9940E), const Color(0xFFFFF1A8));
    case Variant.arcEnCiel:
      final hue = (t * 40) % 360;
      return (
        HSVColor.fromAHSV(1, hue, 0.75, 0.95).toColor(),
        HSVColor.fromAHSV(1, (hue + 120) % 360, 0.45, 1).toColor(),
      );
    case Variant.fantome:
      return (const Color(0x88B8F2FF), const Color(0x66FFFFFF));
    case Variant.shiny:
      // Couleur alternative : la teinte de l'espèce tournée de 150°.
      Color rot(Color c) {
        final hsv = HSVColor.fromColor(c);
        return hsv.withHue((hsv.hue + 150) % 360).withSaturation(min(1.0, hsv.saturation + 0.35)).toColor();
      }
      return (rot(s.color), rot(s.belly));
  }
}

/// Hauteur du poisson par rapport à sa longueur (image si elle existe, sinon la table d'espèces).
double fishHeightRatio(Species s) {
  final img = Sprites.fish[s.id];
  return img == null ? s.bodyRatio : img.height / img.width * (spriteStretch[s.id] ?? 1);
}

/// Sprites étirés en hauteur, en attendant un nouveau dessin (le Léviathan était trop fin).
const Map<String, double> spriteStretch = {};

/// Position de la bouche par rapport au centre du poisson, quand il regarde vers la droite.
Offset fishMouthOffset(Species s, double length) {
  final img = Sprites.fish[s.id];
  if (img == null) return Offset(length * 0.47, length * s.bodyRatio * 0.08);
  final m = Sprites.fishMouth[s.id]!;
  final h = length * img.height / img.width * (spriteStretch[s.id] ?? 1);
  return Offset((m.dx / img.width - 0.5) * length, (m.dy / img.height - 0.5) * h);
}

/// Dessine l'image d'un poisson, teintée selon sa variante. Le canevas est déjà centré et orienté.
void _drawSprite(Canvas canvas, Image img, double length, double wobble, bool silhouette, Variant v, [Color silhouetteColor = const Color(0xFF10202E)]) {
  final h = length * img.height / img.width;
  final paint = Paint()..filterQuality = FilterQuality.medium;
  if (silhouette) {
    paint.colorFilter = ColorFilter.mode(silhouetteColor, BlendMode.srcIn);
  } else {
    switch (v) {
      case Variant.normal:
        break;
      case Variant.argente:
        paint.colorFilter = const ColorFilter.matrix(<double>[
          0.33, 0.33, 0.33, 0, 40, //
          0.33, 0.33, 0.33, 0, 45,
          0.33, 0.33, 0.33, 0, 55,
          0, 0, 0, 1, 0,
        ]);
      case Variant.dore:
        paint.colorFilter = const ColorFilter.matrix(<double>[
          0.45, 0.45, 0.2, 0, 70, //
          0.35, 0.35, 0.15, 0, 40,
          0.1, 0.1, 0.05, 0, 0,
          0, 0, 0, 1, 0,
        ]);
      case Variant.arcEnCiel:
        paint.colorFilter = ColorFilter.mode(HSVColor.fromAHSV(1, (wobble * 40) % 360, 0.7, 1).toColor(), BlendMode.modulate);
      case Variant.fantome:
        paint.color = const Color(0x77FFFFFF);
        paint.colorFilter = const ColorFilter.mode(Color(0xFFB8F2FF), BlendMode.modulate);
      case Variant.shiny:
        // Rotation de teinte d'environ 150°.
        paint.colorFilter = const ColorFilter.matrix(<double>[
          -0.33, 0.67, 0.67, 0, 0, //
          0.67, -0.33, 0.67, 0, 0,
          0.67, 0.67, -0.33, 0, 0,
          0, 0, 0, 1, 0,
        ]);
    }
  }
  if (img.height > img.width * 1.2) {
    // Silhouette verticale (hippocampe, raie vue de dessus) : un léger balancement au lieu de l'ondulation.
    canvas.rotate(sin(wobble * 0.6) * 0.08);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: length, height: h), paint);
    return;
  }
  _drawSwimming(canvas, img, length, h, wobble, paint);
}

/// Nage : le sprite est découpé en bandes verticales qui ondulent, de plus en plus fort vers la queue
/// (la tête est à droite dans les sprites).
void _drawSwimming(Canvas canvas, Image img, double length, double h, double wobble, Paint paint) {
  const strips = 10;
  final iw = img.width.toDouble(), ih = img.height.toDouble();
  final scale = length / iw;
  final sw = iw / strips;
  final amp = h * 0.11;
  double wave(double u) => amp * u * u * sin(wobble - u * 2.6);
  final transforms = <RSTransform>[];
  final rects = <Rect>[];
  for (var i = 0; i < strips; i++) {
    final x0 = i * sw;
    final xc = x0 + sw / 2;
    final u = 1 - xc / iw; // 0 à la tête, 1 au bout de la queue.
    final dy = wave(u);
    final slope = (wave(u + 0.02) - wave(u - 0.02)) / (0.04 * length);
    // Les bandes se chevauchent un peu pour ne laisser aucune ligne entre elles.
    final l = max(0.0, x0 - 3), r = min(iw, x0 + sw + 3);
    rects.add(Rect.fromLTRB(l, 0, r, ih));
    transforms.add(RSTransform.fromComponents(
      rotation: -atan(slope),
      scale: scale,
      anchorX: xc - l,
      anchorY: ih / 2,
      translateX: -length / 2 + xc * scale,
      translateY: dy,
    ));
  }
  canvas.drawAtlas(img, transforms, rects, null, null, null, paint);
}

/// Contour lumineux qui épouse la forme du poisson (raretés, variantes), à sa taille.
void drawFishGlow(Canvas canvas, Species s, Offset center,
    {required double length, double dir = 1, required Color color, double alpha = 0.8}) {
  if (alpha <= 0.01) return;
  final h = length * fishHeightRatio(s);
  final img = Sprites.fish[s.id];
  final sigma = max(2.5, min(length, h * 2) * 0.07);
  final bounds = Rect.fromCenter(center: center, width: length * 1.6 + sigma * 6, height: h * 1.8 + sigma * 6);
  canvas.saveLayer(bounds, Paint()..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma));
  canvas.translate(center.dx, center.dy);
  canvas.scale(dir < 0 ? -1 : 1, 1);
  final paint = Paint()..colorFilter = ColorFilter.mode(color.withValues(alpha: alpha.clamp(0.0, 1.0)), BlendMode.srcIn);
  final dst = Rect.fromCenter(center: Offset.zero, width: length * 1.14, height: h * 1.3);
  if (img != null) {
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, paint);
  } else {
    canvas.drawOval(dst, Paint()..color = color.withValues(alpha: alpha.clamp(0.0, 1.0)));
  }
  canvas.restore();
}
