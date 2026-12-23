import 'dart:math';
import 'dart:ui';

import '../data/zones.dart';
import 'sprites.dart';

/// L'arrière-plan lointain : de grands paysages (montagnes, volcans, arches, astres) et des animaux qui passent.
/// Ce sont des images (assets/sprites/decor), assombries à la couleur de l'eau. Rien au second plan ni collé aux bords :
/// Romain trouve ces morceaux petits, répétitifs et coupés. Ils restent derrière les poissons et ne se touchent pas.

/// Ce qu'on peut voir au loin dans chaque monde (noms d'images, sans le numéro du monde).
const _pools = [
  ['banc', 'baleine', 'baleine2', 'monts', 'arche', 'carcasse'],
  ['banc', 'plesiosaure', 'mosasaure', 'monts', 'arche', 'carcasse'],
  ['volcan', 'volcan2', 'monts', 'arche', 'anneau', 'dragon'],
  ['baleine', 'constellation', 'nebuleuse', 'eclipse', 'planete', 'galaxie'],
];

const _swimmers = {'banc', 'baleine', 'baleine2', 'plesiosaure', 'mosasaure'};

/// Les astres, plus petits que les paysages.
const _sky = {'constellation', 'nebuleuse', 'eclipse', 'planete', 'galaxie'};

/// Écart entre deux apparitions, en mètres de plongée : tiré au hasard, pour qu'il n'y ait aucun rythme.
const _minGap = 200.0, _maxGap = 500.0;

/// Une apparition : sa hauteur dans l'arrière-plan, son image et son placement.
typedef _Scene = ({double y, String name, bool flip, double x, double start});

/// Les apparitions de la plongée en cours, tirées au fur et à mesure de la descente.
final List<_Scene> _scenes = [];
var _random = Random();
(int, int)? _dive;

/// Complète la liste jusqu'à [until] (pixels d'arrière-plan). Une image déjà vue parmi les 2 dernières ne revient pas.
void _fill(int seed, int world, double until, double perMetre) {
  if (_dive != (seed, world)) {
    _dive = (seed, world);
    _random = Random(seed);
    _scenes.clear();
  }
  while (_scenes.isEmpty || _scenes.last.y < until) {
    final recent = _scenes.reversed.take(2).map((s) => s.name).toSet();
    final names = _pools[world].where((n) => !recent.contains(n)).toList();
    final gap = _scenes.isEmpty ? 40 + 200 * _random.nextDouble() : _minGap + (_maxGap - _minGap) * _random.nextDouble();
    _scenes.add((
      y: (_scenes.isEmpty ? 0 : _scenes.last.y) + gap * perMetre,
      name: names[_random.nextInt(names.length)],
      flip: _random.nextBool(),
      x: _random.nextDouble(),
      start: _random.nextDouble(),
    ));
  }
}

final _paint = Paint()..filterQuality = FilterQuality.medium;

/// Ce qui passe au loin pendant une plongée. [camY] en pixels du monde, [ppm] pixels par mètre.
/// [dark] à zéro : le dessin lui-même ; au-dessus : son reflet, redessiné par-dessus le noir pour qu'on le devine.
/// [seed] change à chaque plongée : ce qu'on croise n'est jamais dans le même ordre.
void drawZoneDecor(Canvas canvas, double w, double h, double camY, double t, int world, double ppm,
    {required int seed, double dark = 0}) {
  final glow = dark > 0;
  final surface = max(0.0, -camY);
  if (surface >= h) return;
  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, surface, w, h - surface));

  const farP = 0.3;
  _fill(seed, world, camY * farP + h + 450, ppm * farP);
  for (final scene in _scenes) {
    final y = scene.y - camY * farP;
    if (y < -450 || y > h + 450) continue;
    // La zone que traverse l'hameçon quand l'image est au milieu de l'écran : elle donne la couleur de l'eau.
    final z = Zone.at(max(0.0, ((scene.y - h / 2) / farP + h * 0.42) / ppm), world);
    final name = scene.name;
    final img = Sprites.decor['${world + 1}_$name'];
    if (img == null) continue;
    final flip = scene.flip;
    final swims = _swimmers.contains(name);
    // Les paysages tiennent presque toute la largeur : grands, donc lointains.
    final wd = w * (swims ? (name.startsWith('baleine') ? 0.68 : 0.56) : (_sky.contains(name) ? 0.7 : 0.96));
    final ht = wd * img.height / img.width;
    var x = w * (0.48 + 0.04 * scene.x), cy = y;
    if (swims) {
      final span = w + wd;
      final run = (t * (name == 'banc' ? 22 : 14) + scene.start * span) % span - wd / 2;
      x = flip ? w - run : run;
      cy += sin(t * 0.3 + scene.start * 6) * 12;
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
