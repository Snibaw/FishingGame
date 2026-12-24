import 'dart:math';
import 'dart:typed_data';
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
  bool closed = false,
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
  if (!silhouette && variant != Variant.normal && variant != Variant.fantome && _spriteOf(s) == null) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: length * 1.15, height: h * 1.6),
      Paint()
        ..color = variant.color.withValues(alpha: 0.25 + 0.15 * sin(wobble * 0.7))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }
  if (s.id == 'boss_crabe' && Sprites.fish[s.id] == null) {
    _drawCrab(canvas, length, wobble, dark, light, silhouette);
    canvas.restore();
    return;
  }

  // Rentré dans sa coquille : un dessin entier à part, de mêmes dimensions que le poisson ouvert.
  final baseKey = s.spriteId ?? s.id;
  final closedSprite = closed ? Sprites.fish['${baseKey}_ferme'] : null;
  final sprite = closedSprite ?? _spriteOf(s);
  if (sprite != null) {
    final key = closedSprite != null ? '${baseKey}_ferme' : baseKey;
    final k = spriteStretch[baseKey];
    if (k != null) canvas.scale(1, k);
    _drawSprite(canvas, key, sprite, length, wobble, silhouette, variant, silhouetteColor, mutation, s.id.hashCode, closedSprite != null);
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
/// Image d'une espèce (null : dessin en code).
Image? _spriteOf(Species s) => Sprites.fish[s.spriteId ?? s.id];

double fishHeightRatio(Species s) {
  final key = s.spriteId ?? s.id;
  final img = _spriteOf(s);
  return img == null ? s.bodyRatio : img.height / img.width * (spriteStretch[key] ?? 1);
}

/// Sprites étirés en hauteur, en attendant un nouveau dessin (le Léviathan était trop fin).
const Map<String, double> spriteStretch = {};

/// Position de la bouche par rapport au centre du poisson, quand il regarde vers la droite.
Offset fishMouthOffset(Species s, double length) {
  final key = s.spriteId ?? s.id;
  final img = _spriteOf(s);
  if (img == null) return Offset(length * 0.47, length * s.bodyRatio * 0.08);
  final m = Sprites.fishMouth[key]!;
  final h = length * img.height / img.width * (spriteStretch[key] ?? 1);
  return Offset((m.dx / img.width - 0.5) * length, (m.dy / img.height - 0.5) * h);
}

/// Dessine l'image d'un poisson, teintée selon sa variante. Le canevas est déjà centré et orienté.
void _drawSprite(Canvas canvas, String id, Image img, double length, double wobble, bool silhouette, Variant v,
    [Color silhouetteColor = const Color(0xFF10202E), Mutation mutation = Mutation.aucune, int seed = 0, bool rigid = false]) {
  final h = length * img.height / img.width;
  final paint = Paint()..filterQuality = FilterQuality.medium;
  final vertical = img.height > img.width * 1.2;
  final activeImg = !silhouette && mutation.patterned ? _patternImage(id, img, mutation, seed) : img;
  final activeSrc = activeImg == img ? null : activeImg;
  void draw(Paint p, [Image? override]) {
    final src = override ?? img;
    if (vertical || rigid || length < 38) {
      canvas.drawImageRect(src, Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: length, height: h), p);
    } else {
      _drawSwimming(canvas, src, length, h, wobble, p);
    }
  }

  if (vertical) {
    // Silhouette verticale (hippocampe) : un léger balancement au lieu de l'ondulation.
    canvas.rotate(sin(wobble * 0.6) * 0.08);
  }
  if (silhouette) {
    paint.colorFilter = ColorFilter.mode(silhouetteColor, BlendMode.srcIn);
    // Sans le maillage de la nage : le moteur d'Android y perd le filtre et le poisson sort en couleurs.
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: length, height: h), paint);
    return;
  }
  if (v != Variant.normal) _variantOutline(canvas, id, img, length, h, wobble, v);
  if (v == Variant.fantome) {
    // Fantomatique : translucide et bleuté en une seule passe (sans saveLayer).
    paint.colorFilter = const ColorFilter.matrix(<double>[
      0.8, 0, 0, 0, 30, //
      0, 0.85, 0, 0, 40,
      0, 0, 0.9, 0, 55,
      0, 0, 0, 0.5, 0,
    ]);
  }
  draw(paint, activeSrc);
  if (v == Variant.dore || v == Variant.arcEnCiel || v == Variant.shiny) _sparkles(canvas, length, h, wobble, v);
}

/// Cache des sprites avec motif (zébré / tacheté) pré-rendus une seule fois par espèce et mutation.
final Map<String, Image> _patternCache = {};
const int _maxPatternCache = 40;

Image _patternImage(String id, Image img, Mutation m, int seed) {
  final key = '$id|${m.name}';
  final cached = _patternCache[key];
  if (cached != null) return cached;
  final k = min(1.0, 220 / img.width);
  final cw = max(1, (img.width * k).round());
  final ch = max(1, (img.height * k).round());
  final w = cw.toDouble(), h = ch.toDouble();
  final bounds = Rect.fromLTWH(0, 0, w, h);
  final rec = PictureRecorder();
  final c = Canvas(rec);
  c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), bounds, Paint()..filterQuality = FilterQuality.medium);
  c.saveLayer(bounds, Paint()..color = const Color(0xB0FFFFFF));
  c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), bounds, Paint());
  c.saveLayer(bounds, Paint()..blendMode = BlendMode.srcIn);
  final ink = Paint()..color = const Color(0xFF1A1426);
  c.translate(w / 2, h / 2);
  if (m == Mutation.zebre) {
    final step = w * 0.11, wd = w * 0.045, slant = h * 0.3;
    for (var x = -w * 0.75; x < w * 0.22; x += step) {
      c.drawPath(
          Path()
            ..moveTo(x, -h)
            ..lineTo(x + wd, -h)
            ..lineTo(x + wd + slant, h)
            ..lineTo(x + slant, h)
            ..close(),
          ink);
    }
  } else {
    final rng = Random(seed);
    for (var i = 0; i < 34; i++) {
      final pt = Offset((rng.nextDouble() * 0.78 - 0.5) * w, (rng.nextDouble() - 0.5) * h);
      final r = h * (0.05 + rng.nextDouble() * 0.06);
      c.drawOval(Rect.fromCenter(center: pt, width: r * 2.3, height: r * 1.9), ink);
    }
  }
  c.restore();
  c.restore();
  final out = rec.endRecording().toImageSync(cw, ch);
  if (_patternCache.length >= _maxPatternCache) {
    final oldestKey = _patternCache.keys.first;
    _patternCache.remove(oldestKey)?.dispose();
  }
  _patternCache[key] = out;
  return out;
}

/// Couleur du contour d'une variante (l'arc-en-ciel change de teinte en continu, sans nouveau cache).
Color _outlineColor(Variant v, double wobble) => switch (v) {
      Variant.dore => const Color(0xFFFFC107),
      Variant.argente => const Color(0xFFE3EAF0),
      Variant.arcEnCiel => HSVColor.fromAHSV(1, (wobble * 50) % 360, 0.85, 1).toColor(),
      Variant.fantome => const Color(0xFFB8F2FF),
      Variant.shiny => const Color(0xFFFF80CF),
      Variant.normal => const Color(0x00000000),
    };

/// Halo/liseré coloré autour du sprite en une seule passe (teinté via ColorFilter).
void _variantOutline(Canvas canvas, String id, Image img, double length, double h, double wobble, Variant v) {
  final col = _outlineColor(v, wobble);
  final glow = _glowImage(id, img);
  final a = (0.85 + 0.15 * sin(wobble * 0.8)).clamp(0.0, 1.0);
  canvas.drawImageRect(
    glow,
    Rect.fromLTWH(0, 0, glow.width.toDouble(), glow.height.toDouble()),
    Rect.fromCenter(center: Offset.zero, width: length * _glowW, height: h * _glowH),
    Paint()
      ..color = Color.fromRGBO(255, 255, 255, a)
      ..colorFilter = ColorFilter.mode(col, BlendMode.modulate)
      ..filterQuality = FilterQuality.low,
  );
}

/// Petites étincelles qui scintillent autour des variantes précieuses.
void _sparkles(Canvas canvas, double length, double h, double wobble, Variant v) {
  final color = switch (v) {
    Variant.dore => const Color(0xFFFFF8E1),
    Variant.shiny => const Color(0xFFFFE0F0),
    _ => const Color(0xFFFFFFFF),
  };
  for (var i = 0; i < 4; i++) {
    final phase = (wobble * 0.5 + i * 0.27) % 1.0;
    final a = sin(phase * pi);
    if (a <= 0.05) continue;
    final x = (((i * 0.37 + 0.11) % 1.0) - 0.5) * length * 0.8;
    final y = (((i * 0.61 + 0.3) % 1.0) - 0.5) * h * 0.8;
    final s = max(2.0, length * 0.03) * a;
    final col = v == Variant.arcEnCiel
        ? HSVColor.fromAHSV(1, (i * 90 + wobble * 60) % 360, 0.5, 1).toColor()
        : color;
    final star = Path()
      ..moveTo(x, y - s)
      ..lineTo(x + s * 0.25, y - s * 0.25)
      ..lineTo(x + s, y)
      ..lineTo(x + s * 0.25, y + s * 0.25)
      ..lineTo(x, y + s)
      ..lineTo(x - s * 0.25, y + s * 0.25)
      ..lineTo(x - s, y)
      ..lineTo(x - s * 0.25, y - s * 0.25)
      ..close();
    canvas.drawPath(star, Paint()..color = col.withValues(alpha: a));
  }
}

/// Nage : le sprite est posé sur un maillage continu qui ondule, de plus en plus fort vers la queue
/// (la tête est à droite dans les sprites). Comme les colonnes partagent leurs sommets, le dessin
/// n'est jamais découpé : aucun trou ni décalage visible, même sur un boss en grand.
const int _swimColumns = 18;
final Float32List _swimPos = Float32List((_swimColumns + 1) * 4);
final Float32List _swimTex = Float32List((_swimColumns + 1) * 4);
final Uint16List _swimIdx = Uint16List.fromList([
  for (var i = 0; i < _swimColumns; i++) ...[i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2],
]);

/// Un shader par image, libéré avec elle.
final Expando<ImageShader> _swimShaders = Expando();
final Float64List _identity = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

void _drawSwimming(Canvas canvas, Image img, double length, double h, double wobble, Paint paint) {
  final iw = img.width.toDouble(), ih = img.height.toDouble();
  final amp = h * 0.11;
  double wave(double u) => amp * u * u * sin(wobble - u * 2.6);
  for (var i = 0; i <= _swimColumns; i++) {
    final v = i / _swimColumns;
    final u = 1 - v; // 0 à la tête, 1 au bout de la queue.
    final dy = wave(u);
    // Chaque tranche reste perpendiculaire au corps : les nageoires suivent la courbe.
    final lean = (wave(u + 0.02) - wave(u - 0.02)) / (0.04 * length) * h / 2 * 0.6;
    final x = (v - 0.5) * length;
    final k = i * 4;
    _swimPos[k] = x - lean;
    _swimPos[k + 1] = dy - h / 2;
    _swimPos[k + 2] = x + lean;
    _swimPos[k + 3] = dy + h / 2;
    _swimTex[k] = _swimTex[k + 2] = v * iw;
    _swimTex[k + 1] = 0;
    _swimTex[k + 3] = ih;
  }
  final mesh = Vertices.raw(VertexMode.triangles, _swimPos, textureCoordinates: _swimTex, indices: _swimIdx);
  paint.shader = _swimShaders[img] ??=
      ImageShader(img, TileMode.clamp, TileMode.clamp, _identity, filterQuality: FilterQuality.medium);
  canvas.drawVertices(mesh, BlendMode.srcOver, paint);
  paint.shader = null;
  mesh.dispose();
}

/// Halos blancs pré-calculés une seule fois par espèce (unifié, borné, teinté à l'affichage via ColorFilter).
final Map<String, Image> _glowCache = {};
const int _maxGlowCache = 80;

/// Le halo fait [_glowW] × [_glowH] fois la taille du sprite.
const double _glowW = 1.6, _glowH = 2.0;

Image _glowImage(String id, Image img) {
  final cached = _glowCache[id];
  if (cached != null) return cached;
  // Petite résolution : un halo flou n'a pas besoin de détails.
  final k = min(1.0, 140 / img.width);
  final w = img.width * k, h = img.height * k;
  final cw = max(1, (w * _glowW).ceil()), ch = max(1, (h * _glowH).ceil());
  final cwf = cw.toDouble(), chf = ch.toDouble();
  final sigma = max(2.0, min(w, h * 2) * 0.065);
  final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
  final white = Paint()..colorFilter = const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);
  final rec = PictureRecorder();
  final c = Canvas(rec);
  // Halo doux autour du sprite.
  c.saveLayer(Rect.fromLTWH(0, 0, cwf, chf), Paint()..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma));
  c.drawImageRect(img, src, Rect.fromCenter(center: Offset(cwf / 2, chf / 2), width: w * 1.14, height: h * 1.3), white);
  c.restore();
  // Cœur net blanc légèrement plus grand pour un effet liseré sans redessiner 8 fois.
  c.drawImageRect(img, src, Rect.fromCenter(center: Offset(cwf / 2, chf / 2), width: w * 1.07, height: h * 1.14), white);
  final out = rec.endRecording().toImageSync(cw, ch);
  if (_glowCache.length >= _maxGlowCache) {
    final oldestKey = _glowCache.keys.first;
    _glowCache.remove(oldestKey)?.dispose();
  }
  _glowCache[id] = out;
  return out;
}

/// Le même contour autour d'une image posée dans [dest] (les morceaux de boss). [key] la désigne pour le cache.
void drawImageGlow(Canvas canvas, String key, Image img, Rect dest, {required Color color, double alpha = 0.8}) {
  final glow = _glowImage(key, img);
  canvas.drawImageRect(
    glow,
    Rect.fromLTWH(0, 0, glow.width.toDouble(), glow.height.toDouble()),
    Rect.fromCenter(center: dest.center, width: dest.width * _glowW, height: dest.height * _glowH),
    Paint()
      ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0))
      ..colorFilter = ColorFilter.mode(color.withValues(alpha: 1), BlendMode.modulate)
      ..filterQuality = FilterQuality.low,
  );
}

/// Contour lumineux qui épouse la forme du poisson (raretés, variantes), à sa taille.
void drawFishGlow(Canvas canvas, Species s, Offset center,
    {required double length, double dir = 1, required Color color, double alpha = 0.8}) {
  if (alpha <= 0.01) return;
  final h = length * fishHeightRatio(s);
  final img = _spriteOf(s);
  final a = alpha.clamp(0.0, 1.0);
  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(dir < 0 ? -1 : 1, 1);
  if (img != null) {
    final glow = _glowImage(s.id, img);
    canvas.drawImageRect(
      glow,
      Rect.fromLTWH(0, 0, glow.width.toDouble(), glow.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: length * _glowW, height: h * _glowH),
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, a)
        ..colorFilter = ColorFilter.mode(color.withValues(alpha: 1), BlendMode.modulate)
        ..filterQuality = FilterQuality.low,
    );
  } else {
    final sigma = max(2.5, min(length, h * 2) * 0.07);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: length * 1.14, height: h * 1.3),
        Paint()
          ..color = color.withValues(alpha: a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));
  }
  canvas.restore();
}


/// Le crabe géant, vu de face : carapace large, deux grosses pinces levées, huit pattes qui pianotent.
void _drawCrab(Canvas canvas, double length, double wobble, Color dark, Color light, bool silhouette) {
  final w = length * 0.62, hh = length * 0.4;
  final shell = Color.lerp(dark, light, 0.15)!;
  final deep = silhouette ? dark : Color.lerp(dark, const Color(0xFF000000), 0.35)!;
  final legPaint = Paint()
    ..color = deep
    ..strokeWidth = length * 0.045
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  // Pattes : quatre de chaque côté, en deux segments, qui bougent chacune à son tour.
  for (final side in [-1.0, 1.0]) {
    for (var i = 0; i < 4; i++) {
      final a = sin(wobble * 1.6 + i * 1.3 + (side > 0 ? 0.7 : 0)) * 0.12;
      final root = Offset(side * w * 0.38, hh * (-0.05 + i * 0.14));
      final knee = root + Offset(side * w * (0.32 + 0.04 * i), -hh * (0.22 - i * 0.05) + a * hh);
      final foot = knee + Offset(side * w * 0.12, hh * (0.45 + 0.05 * i) + a * hh * 0.5);
      canvas.drawPath(Path()..moveTo(root.dx, root.dy)..lineTo(knee.dx, knee.dy)..lineTo(foot.dx, foot.dy), legPaint);
    }
  }

  // Bras et pinces, levés, qui claquent doucement.
  for (final side in [-1.0, 1.0]) {
    final snap = (sin(wobble * 0.9 + (side > 0 ? 1.5 : 0)) + 1) / 2;
    final shoulder = Offset(side * w * 0.3, -hh * 0.25);
    final elbow = Offset(side * w * 0.62, -hh * 0.55);
    final wrist = Offset(side * w * 0.5, -hh * 0.95);
    canvas.drawPath(
        Path()..moveTo(shoulder.dx, shoulder.dy)..lineTo(elbow.dx, elbow.dy)..lineTo(wrist.dx, wrist.dy),
        Paint()
          ..color = deep
          ..strokeWidth = length * 0.07
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke);
    canvas.save();
    canvas.translate(wrist.dx, wrist.dy);
    canvas.rotate(side * -0.35);
    // Paume de la pince.
    final palm = Rect.fromCenter(center: Offset(0, -hh * 0.18), width: w * 0.36, height: hh * 0.5);
    canvas.drawOval(palm, Paint()..color = shell);
    // Doigt fixe et doigt mobile, qui s'ouvre et se ferme.
    final tip = Offset(0, palm.top);
    final fixed = Path()
      ..moveTo(tip.dx - w * 0.14, tip.dy + hh * 0.08)
      ..quadraticBezierTo(tip.dx - w * 0.12, tip.dy - hh * 0.3, tip.dx - w * 0.01, tip.dy - hh * 0.34)
      ..quadraticBezierTo(tip.dx - w * 0.04, tip.dy - hh * 0.1, tip.dx - w * 0.02, tip.dy + hh * 0.06)
      ..close();
    canvas.drawPath(fixed, Paint()..color = shell);
    canvas.save();
    canvas.translate(tip.dx + w * 0.08, tip.dy + hh * 0.06);
    canvas.rotate(0.15 + 0.35 * snap);
    final moving = Path()
      ..moveTo(-w * 0.06, 0)
      ..quadraticBezierTo(-w * 0.02, -hh * 0.34, -w * 0.08, -hh * 0.36)
      ..quadraticBezierTo(w * 0.07, -hh * 0.2, w * 0.06, 0)
      ..close();
    canvas.drawPath(moving, Paint()..color = deep);
    canvas.restore();
    if (!silhouette) {
      canvas.drawOval(Rect.fromCenter(center: palm.center.translate(-w * 0.05, -hh * 0.05), width: palm.width * 0.35, height: palm.height * 0.3),
          Paint()..color = const Color(0x55FFFFFF));
    }
    canvas.restore();
  }

  // Carapace : large, bombée, bord dentelé, reflets.
  final body = Path();
  const n = 14;
  for (var i = 0; i <= n; i++) {
    final t = pi + pi * i / n;
    final r = (i.isEven ? 1.0 : 0.94);
    final p = Offset(cos(t) * w * 0.5 * r, sin(t) * hh * 0.55 * r);
    i == 0 ? body.moveTo(p.dx, p.dy) : body.lineTo(p.dx, p.dy);
  }
  body.quadraticBezierTo(w * 0.42, hh * 0.45, 0, hh * 0.42);
  body.quadraticBezierTo(-w * 0.42, hh * 0.45, -w * 0.5, 0);
  body.close();
  canvas.drawPath(
      body,
      Paint()
        ..shader = silhouette
            ? null
            : Gradient.radial(Offset(-w * 0.08, -hh * 0.2), w * 0.6, [light, shell, deep], const [0, 0.55, 1])
        ..color = shell);
  if (!silhouette) {
    canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = length * 0.012
          ..color = deep);
    // Taches de la carapace.
    for (final (x, y, r) in [(-0.2, -0.2, 0.05), (0.18, -0.25, 0.04), (0.02, -0.05, 0.035), (-0.08, 0.12, 0.03), (0.22, 0.05, 0.03)]) {
      canvas.drawCircle(Offset(w * x, hh * y), w * r, Paint()..color = deep.withValues(alpha: 0.35));
    }
  }

  // Yeux sur pédoncules.
  for (final side in [-1.0, 1.0]) {
    final base = Offset(side * w * 0.09, -hh * 0.45);
    final eye = base + Offset(side * w * 0.03, -hh * 0.22);
    canvas.drawLine(base, eye, Paint()..color = deep..strokeWidth = length * 0.025..strokeCap = StrokeCap.round);
    canvas.drawCircle(eye, length * 0.032, Paint()..color = silhouette ? dark : const Color(0xFFFFFFFF));
    if (!silhouette) canvas.drawCircle(eye.translate(side * length * 0.006, 0), length * 0.018, Paint()..color = const Color(0xFF111111));
  }
}
