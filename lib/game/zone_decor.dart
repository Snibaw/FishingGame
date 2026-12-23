import 'dart:math';
import 'dart:ui';

import '../data/zones.dart';
import 'sprites.dart';

/// Le décor de la mer, différent dans chaque zone : des parois sur les côtés et, au loin, de grandes scènes.
/// Ce sont des images (assets/sprites/decor), assombries à la couleur de l'eau : rien n'est dessiné en code.
/// Il reste derrière les poissons et ne se touche pas.

/// Parois et scènes au loin de chaque zone (noms d'images, sans le numéro du monde).
(List<String>, List<String>) _look(Zone z) => switch (z) {
      Zone.lagon => (['rochers', 'coraux'], ['banc']),
      Zone.recif => (['coraux'], ['banc']),
      Zone.grandBleu => (['falaise'], ['baleine', 'banc', 'baleine2']),
      Zone.crepuscule => (['algues'], ['monts', 'banc']),
      Zone.abysses => (['cheminees'], ['baleine2', 'baleine']),
      Zone.fosse => (['falaise'], ['arche', 'monts']),
      Zone.plaineAbyssale => (['rochers', 'colonnes'], ['carcasse']),
      Zone.fosseHadale => (['colonnes'], ['arche', 'carcasse']),
      Zone.primitives => (['eponges'], ['banc']),
      Zone.lysDeMer => (['lys'], ['monts', 'banc']),
      Zone.cuirassee => (['ammonites'], ['banc']),
      Zone.reptiles => (['fougeres'], ['plesiosaure', 'mosasaure']),
      Zone.cimetiere => (['cotes'], ['carcasse']),
      Zone.primordiale => (['ammonites', 'cotes'], ['arche', 'mosasaure']),
      Zone.abyssesCambrien => (['eponges', 'fougeres'], ['monts']),
      Zone.berceauPrimordial => (['oeufs'], ['arche', 'plesiosaure']),
      Zone.eauxSoufrees => (['soufre'], ['volcan2']),
      Zone.recifsBasalte => (['basalte'], ['volcan', 'volcan2']),
      Zone.chemineesNoires => (['fumeurs'], ['volcan']),
      Zone.ruinesOrichalque => (['colonnes'], ['arche']),
      Zone.failleMagma => (['lave'], ['monts']),
      Zone.coeurVolcan => (['lave'], ['arche', 'volcan']),
      Zone.chambreMagmatique => (['cristaux'], ['monts', 'dragon']),
      Zone.forgeNoyau => (['basalte', 'lave'], ['anneau', 'dragon']),
      Zone.surfaceAurore => (['aurore'], ['galaxie', 'planete']),
      Zone.merCometes => (['asteroides'], ['constellation']),
      Zone.nebuleuseViolette => (['violet'], ['nebuleuse']),
      Zone.merConstellations => (['asteroides2'], ['constellation']),
      Zone.merEclipse => (['colonnes'], ['eclipse']),
      Zone.horizonEvenements => (['asteroides', 'asteroides2'], ['planete', 'galaxie']),
      Zone.videIntergalactique => (['violet'], ['nebuleuse', 'galaxie']),
      Zone.aubeCosmos => (['oeufs'], ['baleine', 'galaxie']),
    };

/// Ces scènes traversent l'écran.
const _swimmers = {'banc', 'baleine', 'baleine2', 'plesiosaure', 'mosasaure'};

/// Ces dessins ont le bord gauche coupé droit : on les colle au bord de l'écran.
const _onEdge = {'1_monts', '1_arche', '1_carcasse', '2_monts', '2_arche', '2_carcasse'};

/// Les plantes qui ondulent.
const _plants = {'algues', 'lys', 'fougeres'};

double _hash(int n) {
  final x = sin(n * 78.233 + 4.17) * 43758.5453;
  return x - x.floorToDouble();
}

final _paint = Paint()..filterQuality = FilterQuality.medium;

/// Dessine l'image dans [dst], recouverte de [veil] (la teinte de l'eau), avec l'opacité [alpha].
void _image(Canvas c, Image img, Rect dst, Color veil, double alpha) {
  _paint
    ..color = Color.fromRGBO(255, 255, 255, alpha)
    ..colorFilter = ColorFilter.mode(veil, BlendMode.srcATop);
  c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, _paint);
}

/// Décor d'une plongée. [camY] en pixels du monde, [ppm] pixels par mètre.
/// [dark] à zéro : le décor lui-même ; au-dessus : son reflet, redessiné par-dessus le noir pour qu'on le devine.
void drawZoneDecor(Canvas canvas, double w, double h, double camY, double t, int world, double ppm, {double dark = 0}) {
  final glow = dark > 0;
  final surface = max(0.0, -camY);
  if (surface >= h) return;
  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, surface, w, h - surface));

  /// La zone que traverse l'hameçon quand un élément, vu avec la parallaxe [p], est au milieu de l'écran.
  Zone zoneOf(double layerY, double p) => Zone.at(max(0.0, ((layerY - h / 2) / p + h * 0.42) / ppm), world);

  Color veil(Zone z, double a) => Color.lerp(z.color, const Color(0xFF000000), 0.45)!.withValues(alpha: a);

  // Au loin : une grande scène par case.
  const farP = 0.3, farCell = 430.0;
  for (var i = ((camY * farP - 320) / farCell).floor(); i * farCell < camY * farP + h + 320; i++) {
    final seed = i * 17 + world;
    final layerY = i * farCell + 120 + 160 * _hash(i * 3 + world);
    final y = layerY - camY * farP;
    if (y < -320 || y > h + 320) continue;
    final z = zoneOf(layerY, farP);
    final far = _look(z).$2;
    final name = far[(_hash(seed + 3) * far.length).floor()];
    final key = '${world + 1}_$name';
    final img = Sprites.decor[key];
    if (img == null) continue;
    final flip = _hash(seed * 7) < 0.5;
    final wd = w * (name.startsWith('baleine') || _onEdge.contains(key) ? 0.68 : 0.56);
    final ht = wd * img.height / img.width;
    var x = w * (0.22 + 0.56 * _hash(seed * 7 + 1));
    var cy = y;
    if (_swimmers.contains(name)) {
      final span = w + wd;
      final run = (t * (name == 'banc' ? 22 : 14) + _hash(seed * 7 + 2) * span) % span - wd / 2;
      x = flip ? w - run : run;
      cy += sin(t * 0.3 + seed) * 12;
    } else if (_onEdge.contains(key)) {
      x = flip ? w - wd / 2 : wd / 2;
    }
    canvas.save();
    canvas.translate(x, cy);
    if (flip) canvas.scale(-1, 1);
    _image(canvas, img, Rect.fromCenter(center: Offset.zero, width: wd, height: ht), veil(z, 0.55), glow ? 0.10 * dark : 0.6);
    canvas.restore();
  }

  // Sur les côtés : les parois, plus proches.
  const sideP = 0.75, sideCell = 270.0;
  for (var i = ((camY * sideP - 250) / sideCell).floor(); i * sideCell < camY * sideP + h + 250; i++) {
    for (var s = 0; s < 2; s++) {
      final seed = i * 31 + s * 7 + world * 101;
      if (_hash(seed + 5) < 0.3) continue;
      final layerY = i * sideCell + s * 130 + 90 * _hash(seed);
      final y = layerY - camY * sideP;
      if (y < -250 || y > h + 250) continue;
      final z = zoneOf(layerY, sideP);
      final sides = _look(z).$1;
      final name = sides[(_hash(seed + 3) * sides.length).floor()];
      final img = Sprites.decor['${world + 1}_$name'];
      if (img == null) continue;
      final wd = 96 * (0.85 + 0.4 * _hash(seed + 11));
      final ht = wd * img.height / img.width;
      canvas.save();
      canvas.translate(s == 0 ? 0 : w, y);
      if (s == 1) canvas.scale(-1, 1);
      // Le pied reste en place, le haut penche.
      if (_plants.contains(name)) {
        canvas.translate(0, ht / 2);
        canvas.skew(sin(t * 0.8 + seed) * 0.035, 0);
        canvas.translate(0, -ht / 2);
      }
      _image(canvas, img, Rect.fromLTWH(-2, -ht / 2, wd, ht), veil(z, z.top >= 400 ? 0.5 : 0.3), glow ? 0.16 * dark : 0.95);
      canvas.restore();
    }
  }
  canvas.restore();
}
