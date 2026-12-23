import 'dart:math';
import 'dart:ui';

import '../data/zones.dart';
import 'sprites.dart';

/// L'arrière-plan lointain : de grands paysages (montagnes, volcans, arches, astres) et des animaux qui passent.
/// Ce sont des images (assets/sprites/decor), assombries à la couleur de l'eau. Rien au second plan ni collé aux bords :
/// Romain trouve ces morceaux petits, répétitifs et coupés. Ils restent derrière les poissons et ne se touchent pas.

/// Ce qu'on voit au loin dans chaque zone, à tour de rôle (noms d'images, sans le numéro du monde).
List<String> _look(Zone z) => switch (z) {
      Zone.lagon || Zone.recif => const ['banc'],
      Zone.grandBleu => const ['baleine', 'banc', 'baleine2'],
      Zone.crepuscule => const ['monts', 'banc'],
      Zone.abysses => const ['baleine2', 'baleine'],
      Zone.fosse => const ['arche', 'monts'],
      Zone.plaineAbyssale => const ['carcasse'],
      Zone.fosseHadale => const ['arche', 'carcasse'],
      Zone.primitives || Zone.cuirassee => const ['banc'],
      Zone.lysDeMer => const ['monts', 'banc'],
      Zone.reptiles => const ['plesiosaure', 'mosasaure'],
      Zone.cimetiere => const ['carcasse'],
      Zone.primordiale => const ['arche', 'mosasaure'],
      Zone.abyssesCambrien => const ['monts'],
      Zone.berceauPrimordial => const ['arche', 'plesiosaure'],
      Zone.eauxSoufrees => const ['volcan2'],
      Zone.recifsBasalte => const ['volcan', 'volcan2'],
      Zone.chemineesNoires => const ['volcan'],
      Zone.ruinesOrichalque => const ['arche'],
      Zone.failleMagma => const ['monts'],
      Zone.coeurVolcan => const ['arche', 'volcan'],
      Zone.chambreMagmatique => const ['monts', 'dragon'],
      Zone.forgeNoyau => const ['anneau', 'dragon'],
      Zone.surfaceAurore => const ['galaxie', 'planete'],
      Zone.merCometes || Zone.merConstellations => const ['constellation'],
      Zone.nebuleuseViolette => const ['nebuleuse'],
      Zone.merEclipse => const ['eclipse'],
      Zone.horizonEvenements => const ['planete', 'galaxie'],
      Zone.videIntergalactique => const ['nebuleuse', 'galaxie'],
      Zone.aubeCosmos => const ['baleine', 'galaxie'],
    };

const _swimmers = {'banc', 'baleine', 'baleine2', 'plesiosaure', 'mosasaure'};

/// Les astres, plus petits que les paysages.
const _sky = {'constellation', 'nebuleuse', 'eclipse', 'planete', 'galaxie'};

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

  const farP = 0.3, farCell = 800.0;
  for (var i = ((camY * farP - 450) / farCell).floor(); i * farCell < camY * farP + h + 450; i++) {
    final seed = i * 17 + world;
    final layerY = i * farCell + 120 + 160 * _hash(i * 3 + world);
    final y = layerY - camY * farP;
    if (y < -450 || y > h + 450) continue;
    // La zone que traverse l'hameçon quand l'image est au milieu de l'écran.
    final z = Zone.at(max(0.0, ((layerY - h / 2) / farP + h * 0.42) / ppm), world);
    final names = _look(z);
    if (names.isEmpty) continue;
    final name = names[i % names.length];
    final img = Sprites.decor['${world + 1}_$name'];
    if (img == null) continue;
    final flip = _hash(seed * 7) < 0.5;
    final swims = _swimmers.contains(name);
    // Les paysages tiennent presque toute la largeur : grands, donc lointains.
    final wd = w * (swims ? (name.startsWith('baleine') ? 0.68 : 0.56) : (_sky.contains(name) ? 0.7 : 0.96));
    final ht = wd * img.height / img.width;
    var x = w * (0.48 + 0.04 * _hash(seed * 7 + 1)), cy = y;
    if (swims) {
      final span = w + wd;
      final run = (t * (name == 'banc' ? 22 : 14) + _hash(seed * 7 + 2) * span) % span - wd / 2;
      x = flip ? w - run : run;
      cy += sin(t * 0.3 + seed) * 12;
    }
    canvas.save();
    canvas.translate(x, cy);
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
