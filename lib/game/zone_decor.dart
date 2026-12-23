import 'dart:math';
import 'dart:ui';

import '../data/zones.dart';
import 'sprites.dart';

/// La vie au loin : des bancs et de grands animaux qui traversent l'écran, différents selon la zone.
/// Ce sont des images (assets/sprites/decor), assombries à la couleur de l'eau. Rien de posé ni de collé aux bords :
/// Romain trouve que des morceaux de décor qui défilent font bricolé. Ils restent derrière les poissons et ne se touchent pas.

/// Qui passe au loin dans chaque zone (noms d'images, sans le numéro du monde).
List<String> _look(Zone z) => switch (z) {
      Zone.lagon || Zone.recif || Zone.crepuscule => const ['banc'],
      Zone.grandBleu => const ['baleine', 'banc', 'baleine2'],
      Zone.abysses => const ['baleine2', 'baleine'],
      Zone.primitives || Zone.lysDeMer || Zone.cuirassee => const ['banc'],
      Zone.reptiles => const ['plesiosaure', 'mosasaure'],
      Zone.primordiale => const ['mosasaure'],
      Zone.berceauPrimordial => const ['plesiosaure'],
      Zone.aubeCosmos => const ['baleine'],
      _ => const [],
    };

double _hash(int n) {
  final x = sin(n * 78.233 + 4.17) * 43758.5453;
  return x - x.floorToDouble();
}

final _paint = Paint()..filterQuality = FilterQuality.medium;

/// Ce qui passe au loin pendant une plongée. [camY] en pixels du monde, [ppm] pixels par mètre.
/// [dark] à zéro : le dessin lui-même ; au-dessus : son reflet, redessiné par-dessus le noir pour qu'on le devine.
void drawZoneDecor(Canvas canvas, double w, double h, double camY, double t, int world, double ppm, {double dark = 0}) {
  final glow = dark > 0;
  final surface = max(0.0, -camY);
  if (surface >= h) return;
  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, surface, w, h - surface));

  const farP = 0.3, farCell = 430.0;
  for (var i = ((camY * farP - 320) / farCell).floor(); i * farCell < camY * farP + h + 320; i++) {
    final seed = i * 17 + world;
    final layerY = i * farCell + 120 + 160 * _hash(i * 3 + world);
    final y = layerY - camY * farP;
    if (y < -320 || y > h + 320) continue;
    // La zone que traverse l'hameçon quand l'animal est au milieu de l'écran.
    final z = Zone.at(max(0.0, ((layerY - h / 2) / farP + h * 0.42) / ppm), world);
    final names = _look(z);
    if (names.isEmpty) continue;
    final name = names[(_hash(seed + 3) * names.length).floor()];
    final img = Sprites.decor['${world + 1}_$name'];
    if (img == null) continue;
    final flip = _hash(seed * 7) < 0.5;
    final wd = w * (name.startsWith('baleine') ? 0.68 : 0.56);
    final ht = wd * img.height / img.width;
    final span = w + wd;
    final run = (t * (name == 'banc' ? 22 : 14) + _hash(seed * 7 + 2) * span) % span - wd / 2;
    canvas.save();
    canvas.translate(flip ? w - run : run, y + sin(t * 0.3 + seed) * 12);
    if (flip) canvas.scale(-1, 1);
    _paint
      ..color = Color.fromRGBO(255, 255, 255, glow ? 0.10 * dark : 0.6)
      ..colorFilter = ColorFilter.mode(Color.lerp(z.color, const Color(0xFF000000), 0.45)!.withValues(alpha: 0.55), BlendMode.srcATop);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: wd, height: ht), _paint);
    canvas.restore();
  }
  canvas.restore();
}
