import 'package:material_ui/material_ui.dart';

import '../data/town.dart';
import '../game/sprites.dart';
import '../lang.dart';

/// Ce qu'on voit dans la ville : les lieux du port, la place des trophées et l'embarcadère des visites.
enum TownSpot {
  quai(Place.quai),
  casiers(Place.casiers),
  criee(Place.criee),
  auberge(Place.auberge),
  phare(Place.phare),
  fumoir(Place.fumoir),
  huitres(Place.huitres),
  aquarium(Place.aquarium),
  atelier(Place.atelier),
  cale(Place.cale),
  trophees(null),
  voyage(null),
  // L'ancien Domaine : des bâtiments sans production, ouverts par les ascensions.
  monuments(null, 3),
  constellations(null, 3),
  compagnons(null, 3),
  bathyscaphe(null, 10);

  const TownSpot(this.place, [this.ascensions = 0]);
  final Place? place;
  final int ascensions;

  /// Nom d'un bâtiment sans lieu de production.
  String get label => switch (this) {
        monuments => 'Monuments',
        constellations => 'Constellations',
        compagnons => tr('Compagnons', 'Companions'),
        bathyscaphe => 'Bathyscaphe',
        _ => place?.label ?? '',
      };
  static TownSpot of(Place p) => values.firstWhere((s) => s.place == p);
}

enum SpotState { closed, toBuild, open }

/// Dessin d'un lieu : son image, grise s'il est fermé, un terrain à bâtir s'il reste à construire.
class SpotPainter extends CustomPainter {
  SpotPainter(this.spot, {required this.state, this.flag, this.trophies = const []});
  final TownSpot spot;
  final SpotState state;

  /// Fanion du niveau, planté au bord du plateau.
  final TownFlag? flag;

  /// Boss exposés sur le podium, le meilleur d'abord.
  final List<String> trophies;

  /// Lieu fermé : gris bleuté, comme dans la brume.
  static const _closed = ColorFilter.matrix([
    0.15, 0.29, 0.06, 0, 92, //
    0.13, 0.26, 0.05, 0, 122, //
    0.12, 0.24, 0.05, 0, 132, //
    0, 0, 0, 1, 0,
  ]);

  /// Pieds des trois trophées, en part de la largeur du plateau depuis le haut de l'image : or, argent, bronze.
  static const _podium = [(0.523, 0.055), (0.312, 0.145), (0.755, 0.16)];

  @override
  void paint(Canvas canvas, Size size) {
    final img = Sprites.town[state == SpotState.toBuild ? 'chantier' : spot.name];
    if (img == null) return;
    // Tous les plateaux ont la même largeur et la même base ; les hauts bâtiments dépassent vers le haut.
    final w = size.width * 0.95, h = w * img.height / img.width, left = (size.width - w) / 2, base = size.height * 0.97;
    final half = w / 2, mid = base - w * 0.31;
    canvas.drawPath(
        Path()..addPolygon([Offset(left + 6, mid + 10), Offset(left + half, mid - half * 0.5), Offset(left + w - 6, mid + 10), Offset(left + half, base + 8)], true),
        Paint()
          ..color = const Color(0x3D063A4A)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.025));
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(left, base - h, w, h),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = state == SpotState.closed ? _closed : null);
    if (flag != null && state == SpotState.open) _flag(canvas, Offset(left + w * 0.66, base - w * 0.13), w, flag!.color);
    if (spot != TownSpot.trophees) return;
    // Le meilleur en dernier : il passe devant les deux autres.
    for (final (i, id) in trophies.take(3).indexed.toList().reversed) {
      final fish = Sprites.fish[id];
      if (fish == null) continue;
      final (x, y) = _podium[i];
      final fw = w * (i == 0 ? 0.32 : 0.26), fh = fw * fish.height / fish.width;
      canvas.drawImageRect(fish, Rect.fromLTWH(0, 0, fish.width.toDouble(), fish.height.toDouble()), Rect.fromLTWH(left + w * x - fw / 2, base - h + w * y - fh * 0.92, fw, fh),
          Paint()..filterQuality = FilterQuality.medium);
    }
  }

  /// Un mât et son fanion à deux pointes, au trait comme les images.
  static void _flag(Canvas canvas, Offset foot, double w, Color color) {
    final ink = Paint()
      ..color = const Color(0xFF2A1B12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.011
      ..strokeJoin = StrokeJoin.round;
    void part(Path p, Color c) {
      canvas.drawPath(p, Paint()..color = c);
      canvas.drawPath(p, ink);
    }

    canvas.save();
    canvas.translate(foot.dx, foot.dy);
    final h = w * 0.27, l = w * 0.18, t = w * 0.12;
    part(Path()..addRRect(RRect.fromLTRBR(-w * 0.012, -h, w * 0.012, 0, Radius.circular(w * 0.01))), const Color(0xFF9A6A3E));
    final top = -h + w * 0.012;
    part(
        Path()
          ..moveTo(w * 0.012, top)
          ..quadraticBezierTo(l * 0.45, top - t * 0.18, l, top + t * 0.08)
          ..lineTo(l * 0.76, top + t * 0.54)
          ..lineTo(l, top + t * 1.04)
          ..quadraticBezierTo(l * 0.45, top + t * 0.8, w * 0.012, top + t)
          ..close(),
        color);
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.018, top + t * 0.72)
          ..quadraticBezierTo(l * 0.45, top + t * 0.52, l * 0.83, top + t * 0.72)
          ..lineTo(l * 0.95, top + t * 0.95)
          ..quadraticBezierTo(l * 0.45, top + t * 0.72, w * 0.018, top + t * 0.93)
          ..close(),
        Paint()..color = const Color(0x33000000));
    part(Path()..addOval(Rect.fromCircle(center: Offset(0, -h), radius: w * 0.02)), color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SpotPainter o) => o.state != state || o.flag != flag || o.trophies.join() != trophies.join();
}
