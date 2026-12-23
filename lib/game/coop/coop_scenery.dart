import 'dart:math';
import 'dart:ui';

import '../scenery.dart';
import '../sprites.dart';

/// Le décor d'aquarium d'un niveau de coop : le fond du menu principal, des rochers et des ruines sur les côtés, des
/// bulles. Le milieu reste libre pour jouer, et aucun poisson : on ne doit pas le prendre pour une cible.

/// Les grands décors de chaque monde, et les petits objets posés à mi-hauteur.
const _big = [
  ['1_arche', '1_carcasse', '1_monts'],
  ['2_arche', '2_carcasse', '2_monts'],
  ['3_arche', '3_volcan', '3_volcan2', '3_monts'],
  ['4_planete', '4_eclipse', '4_nebuleuse', '4_galaxie'],
];
const _small = ['5_grotte', '5_nid', '5_perle', '5_grotte', '5_coffre'];

/// [area] : tout l'écran, dans les unités du terrain. Le choix et la place des décors changent à chaque niveau.
void drawCoopAquarium(Canvas canvas, Rect area, int level, int world, double t) {
  final big = _big[world.clamp(0, 3)];
  // Au fond, à peine visibles.
  _decor(canvas, big[(level + 2) % big.length], Offset(area.center.dx + (level.isEven ? -60 : 60), area.bottom - 70), 340, 0.22, flip: level % 3 == 0);
  // Les deux côtés, jamais le même ni à la même hauteur.
  _decor(canvas, big[level % big.length], Offset(area.left + 36, area.bottom - 46 - (level % 4) * 14), 215, 0.9);
  _decor(canvas, big[(level + 1) % big.length], Offset(area.right - 30, area.bottom - 30 - ((level + 2) % 4) * 12), 180, 0.9, flip: true);
  final left = level.isOdd;
  _decor(canvas, _small[level % _small.length], Offset(left ? area.left + 18 : area.right - 18, area.top + area.height * (0.42 + (level % 3) * 0.07)), 92, 0.8, flip: !left);
  _decor(canvas, _small[(level + 2) % _small.length], Offset(left ? area.right - 58 : area.left + 62, area.bottom - 18), 70, 1);
  drawSeabed(canvas, area, t, world: world);
  // Des bulles qui montent le long des bords.
  final rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..color = const Color(0x55FFFFFF);
  for (var i = 0; i < 14; i++) {
    final k = (t / (7 + i % 5) + i * 0.173) % 1;
    final x = i.isEven ? area.left + 14 + (i * 7) % 40 : area.right - 14 - (i * 11) % 40;
    canvas.drawCircle(Offset(x + sin(t * 1.5 + i) * 5, area.bottom - k * area.height), 2.5 + i % 4, rim);
  }
}

/// Un décor posé par le milieu de son bas.
void _decor(Canvas canvas, String id, Offset foot, double width, double alpha, {bool flip = false}) {
  final img = Sprites.decor[id];
  if (img == null) return;
  canvas.save();
  canvas.translate(foot.dx, foot.dy);
  if (flip) canvas.scale(-1, 1);
  canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(-width / 2, -width * img.height / img.width, width, width * img.height / img.width),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, alpha)
        ..filterQuality = FilterQuality.medium);
  canvas.restore();
}
