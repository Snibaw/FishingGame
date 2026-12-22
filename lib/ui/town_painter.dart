import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/town.dart';
import '../game/sprites.dart';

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
  voyage(null);

  const TownSpot(this.place);
  final Place? place;
  static TownSpot of(Place p) => values.firstWhere((s) => s.place == p);
}

enum SpotState { closed, toBuild, open }

/// Petit moteur de dessin en relief : tout est fait de blocs vus de haut, la lumière vient de la gauche.
/// x descend vers la droite, y descend vers la gauche, z monte. Une île fait 10 sur 10.
class _Iso {
  _Iso(this.c, this.origin, this.k, this.grey);
  final Canvas c;
  final Offset origin;
  final double k;

  /// Lieu fermé : tout est gris.
  final bool grey;

  Offset at(double x, double y, [double z = 0]) => origin + Offset((x - y) * k, (x + y) * k * 0.5 - z * k * 1.1);

  Color _tone(Color a, double light) {
    var out = light >= 0 ? Color.lerp(a, Colors.white, light)! : Color.lerp(a, const Color(0xFF0B2B45), -light)!;
    if (grey) {
      final l = out.computeLuminance();
      out = Color.lerp(const Color(0xFF7FA3AC), const Color(0xFFCFE0E2), l)!.withValues(alpha: out.a);
    }
    return out;
  }

  void face(List<Offset> pts, Color color, [double light = 0]) =>
      c.drawPath(Path()..addPolygon(pts, true), Paint()..color = _tone(color, light));

  void line(Offset a, Offset b, Color color, double w) => c.drawLine(
      a,
      b,
      Paint()
        ..color = _tone(color, 0)
        ..strokeWidth = w * k
        ..strokeCap = StrokeCap.round);

  void box(double x, double y, double z, double dx, double dy, double dz, Color color, {Color? top}) {
    face([at(x, y + dy, z), at(x + dx, y + dy, z), at(x + dx, y + dy, z + dz), at(x, y + dy, z + dz)], color, -0.06);
    face([at(x + dx, y, z), at(x + dx, y + dy, z), at(x + dx, y + dy, z + dz), at(x + dx, y, z + dz)], color, -0.28);
    face([at(x, y, z + dz), at(x + dx, y, z + dz), at(x + dx, y + dy, z + dz), at(x, y + dy, z + dz)], top ?? color, 0.16);
  }

  /// Rectangle sur le mur de gauche (y = [wall]).
  void onLeft(double wall, double x, double z, double w, double h, Color color, [double light = 0]) =>
      face([at(x, wall, z), at(x + w, wall, z), at(x + w, wall, z + h), at(x, wall, z + h)], color, light);

  /// Rectangle sur le mur de droite (x = [wall]).
  void onRight(double wall, double y, double z, double w, double h, Color color, [double light = 0]) =>
      face([at(wall, y, z), at(wall, y + w, z), at(wall, y + w, z + h), at(wall, y, z + h)], color, light);

  void window(double wall, double u, double z, {required bool left, double w = 0.9, double h = 1.1}) {
    if (left) {
      onLeft(wall, u - 0.12, z - 0.12, w + 0.24, h + 0.24, const Color(0xFFFFF8E8));
      onLeft(wall, u, z, w, h, const Color(0xFFFFC95C), 0.1);
    } else {
      onRight(wall, u - 0.12, z - 0.12, w + 0.24, h + 0.24, const Color(0xFFE9DFCB));
      onRight(wall, u, z, w, h, const Color(0xFFFFB63D));
    }
  }

  /// Toit à deux pans, faîtage le long de x.
  void roof(double x, double y, double z, double dx, double dy, double h, Color color, {double over = 0.45, bool stripes = false}) {
    final x0 = x - over, x1 = x + dx + over, y0 = y - over, y1 = y + dy + over, m = y + dy / 2;
    face([at(x0, y0, z), at(x1, y0, z), at(x1, m, z + h), at(x0, m, z + h)], color, -0.2);
    face([at(x + dx, y, z), at(x + dx, y + dy, z), at(x + dx, m, z + h)], const Color(0xFFF3E3C6), -0.2);
    if (stripes) {
      const n = 8;
      for (var i = 0; i < n; i++) {
        final a = x0 + (x1 - x0) * i / n, b = x0 + (x1 - x0) * (i + 1) / n;
        face([at(a, y1, z - 0.25), at(b, y1, z - 0.25), at(b, m, z + h), at(a, m, z + h)], i.isEven ? color : const Color(0xFFFFFBF0), 0.05);
      }
    } else {
      face([at(x0, y1, z - 0.25), at(x1, y1, z - 0.25), at(x1, m, z + h), at(x0, m, z + h)], color, 0.05);
      for (var i = 1; i < 4; i++) {
        final t = i / 4, yy = y1 + (m - y1) * t, zz = z - 0.25 + (h + 0.25) * t;
        line(at(x0 + 0.1, yy, zz), at(x1 - 0.1, yy, zz), Color.lerp(color, Colors.black, 0.14)!, 0.09);
      }
    }
    face([at(x1, y1, z - 0.25), at(x1, m, z + h), at(x1, m, z + h - 0.35), at(x1, y1, z - 0.6)], color, -0.35);
    face([at(x1, y0, z), at(x1, m, z + h), at(x1, m, z + h - 0.35), at(x1, y0, z - 0.35)], color, -0.42);
  }

  void cylinder(double x, double y, double z, double r, double h, Color color, {Color? top, double? r2}) {
    final a = at(x, y, z), b = at(x, y, z + h);
    final rx = r * k * 1.35, ry = rx * 0.5, tx = (r2 ?? r) * k * 1.35, ty = tx * 0.5;
    final path = Path()
      ..moveTo(a.dx - rx, a.dy)
      ..arcTo(Rect.fromCenter(center: a, width: rx * 2, height: ry * 2), pi, -pi, false)
      ..lineTo(b.dx + tx, b.dy)
      ..lineTo(b.dx - tx, b.dy)
      ..close();
    c.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(a - Offset(rx, 0), a + Offset(rx, 0), [_tone(color, 0.08), _tone(color, -0.02), _tone(color, -0.32)], [0, 0.4, 1]));
    c.drawOval(Rect.fromCenter(center: b, width: tx * 2, height: ty * 2), Paint()..color = _tone(top ?? color, 0.18));
  }

  void ball(Offset o, double r, Color color) => c.drawCircle(
      o,
      r * k,
      Paint()..shader = ui.Gradient.radial(o - Offset(r * k * 0.35, r * k * 0.4), r * k * 1.5, [_tone(color, 0.45), _tone(color, 0), _tone(color, -0.3)], [0, 0.5, 1]));

  void tree(double x, double y, [double s = 1]) {
    cylinder(x, y, 0, 0.14 * s, 1.0 * s, const Color(0xFF9A6B3F));
    ball(at(x, y, 1.5 * s), 0.95 * s, const Color(0xFF45A85C));
    ball(at(x, y, 2.4 * s), 0.65 * s, const Color(0xFF62C472));
  }

  void crate(double x, double y, double z, [double s = 1.1]) {
    box(x, y, z, s, s, s * 0.8, const Color(0xFFD59A58));
    line(at(x, y + s, z), at(x + s, y + s, z + s * 0.8), const Color(0xFFA56F35), 0.1);
    line(at(x + s, y + s, z), at(x + s, y, z + s * 0.8), const Color(0xFF8A5B2A), 0.1);
  }

  void lamp(double x, double y) {
    line(at(x, y), at(x, y, 2.4), const Color(0xFF45606B), 0.16);
    if (!grey) c.drawCircle(at(x, y, 2.6), k * 0.95, Paint()..color = const Color(0x33FFD36B));
    ball(at(x, y, 2.6), 0.36, const Color(0xFFFFD76E));
  }

  void flag(double x, double y, double z, Color color) {
    line(at(x, y, z), at(x, y, z + 2.6), const Color(0xFF5B4632), 0.14);
    final a = at(x, y, z + 2.6), b = at(x, y, z + 1.6);
    face([a, a + Offset(k * 1.9, k * 0.35), b], color);
  }

  /// L'île : le dessus, puis la tranche.
  void island(Color top, Color side, {double h = 1.3}) {
    c.drawPath(
        Path()..addPolygon([at(-0.7, 4.7, -h - 0.5), at(5, -0.4, -h - 0.5), at(10.8, 5.4, -h - 0.5), at(5.3, 10.9, -h - 0.5)], true),
        Paint()
          ..color = const Color(0x33063A4A)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, k * 0.5));
    Path plate(double z) {
      final p = [at(0, 0, z), at(10, 0, z), at(10, 10, z), at(0, 10, z)];
      return _rounded(p, k * 1.6);
    }

    for (var i = 0; i < 6; i++) {
      c.drawPath(plate(-h + h * i / 6), Paint()..color = _tone(side, -0.14 + 0.02 * i));
    }
    c.drawPath(plate(0), Paint()..color = _tone(top, 0));
    c.drawPath(
        plate(0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = k * 0.22
          ..color = _tone(top, 0.35));
  }

  static Path _rounded(List<Offset> p, double r) {
    final path = Path();
    for (var i = 0; i < p.length; i++) {
      final a = p[(i + p.length - 1) % p.length], b = p[i], n = p[(i + 1) % p.length];
      final from = b + (a - b) / (a - b).distance * r, to = b + (n - b) / (n - b).distance * r;
      i == 0 ? path.moveTo(from.dx, from.dy) : path.lineTo(from.dx, from.dy);
      path.quadraticBezierTo(b.dx, b.dy, to.dx, to.dy);
    }
    return path..close();
  }

  void house(double x, double y, double dx, double dy, int floors, Color wall, Color roofColor, {double roofH = 2.4}) {
    final h = 2.2 * floors;
    box(x, y, 0, dx, dy, h, wall);
    for (var f = 0; f < floors; f++) {
      final z = 0.6 + 2.2 * f;
      for (var u = 0.6; u + 0.9 < dx; u += 1.7) {
        if (f == 0 && u < 1) continue;
        window(y + dy, x + u, z, left: true);
      }
      for (var u = 0.6; u + 0.9 < dy; u += 1.7) {
        window(x + dx, y + u, z, left: false);
      }
    }
    onLeft(y + dy, x + 0.5, 0, 1.1, 1.7, const Color(0xFF8A5A33));
    roof(x, y, h, dx, dy, roofH, roofColor);
  }
}

/// Dessin d'un lieu. [look] de 0 à 5 : plus haut, mieux éclairé, plus décoré.
class SpotPainter extends CustomPainter {
  SpotPainter(this.spot, {required this.look, required this.state, this.trophies = const [], this.stars = 0});
  final TownSpot spot;
  final int look;
  final SpotState state;
  final List<String> trophies;
  final int stars;

  static const _sand = Color(0xFFF6E2B3), _sandSide = Color(0xFFD9B57A), _grass = Color(0xFF93D17B), _soil = Color(0xFFB98D5A);
  static const _pave = Color(0xFFE8DCC8), _stone = Color(0xFFB7A98F), _wood = Color(0xFFCB9560), _woodSide = Color(0xFF8F6237);
  static const _pool = Color(0xFF4FC6D6);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 21;
    final g = _Iso(canvas, Offset(size.width / 2, size.height - k * 12.2), k, state != SpotState.open);
    if (state == SpotState.toBuild) return _site(g);
    switch (spot) {
      case TownSpot.quai:
        _quay(g);
      case TownSpot.casiers:
        _pots(g);
      case TownSpot.criee:
        _market(g);
      case TownSpot.auberge:
        _inn(g);
      case TownSpot.phare:
        _light(g);
      case TownSpot.fumoir:
        _smoke(g);
      case TownSpot.huitres:
        _oysters(g);
      case TownSpot.aquarium:
        _aquarium(g);
      case TownSpot.atelier:
        _workshop(g);
      case TownSpot.cale:
        _dock(g);
      case TownSpot.trophees:
        _trophies(g);
      case TownSpot.voyage:
        _travel(g);
    }
    if (look >= 1 && state == SpotState.open && spot != TownSpot.casiers && spot != TownSpot.huitres) {
      g.lamp(0.9, 9.3);
      if (look >= 3) g.lamp(9.3, 0.9);
    }
  }

  /// Terrain à bâtir : des piquets, des planches.
  void _site(_Iso g) {
    final i = _Iso(g.c, g.origin, g.k, false)..island(_sand, _sandSide);
    for (final (x, y) in const [(2.0, 2.0), (8.0, 2.0), (2.0, 8.0), (8.0, 8.0)]) {
      i.box(x - 0.2, y - 0.2, 0, 0.4, 0.4, 2.2, _wood);
    }
    for (final (a, b) in [((2.0, 8.0), (8.0, 8.0)), ((8.0, 2.0), (8.0, 8.0))]) {
      i.line(i.at(a.$1, a.$2, 1.7), i.at(b.$1, b.$2, 1.7), const Color(0xFFFF7A59), 0.24);
    }
    i.box(3.4, 3.6, 0, 3, 1, 0.5, _wood);
    i.box(3.7, 3.7, 0.5, 2.6, 0.8, 0.4, _wood);
  }

  void _quay(_Iso g) {
    g.island(_wood, _woodSide, h: 0.8);
    for (var i = 1; i < 10; i++) {
      g.line(g.at(i.toDouble(), 0.4), g.at(i.toDouble(), 9.6), const Color(0xFFAE7B48), 0.08);
    }
    g.house(0.8, 0.8, 4.2, 3.2, 1 + look ~/ 3, const Color(0xFFFFF1D8), const Color(0xFFE0573A), roofH: 1.9);
    g.crate(6.6, 1, 0, 1.4);
    g.crate(8.1, 1.4, 0, 1.2);
    if (look >= 1) g.crate(6.9, 1.2, 1.1, 1.1);
    // La grue.
    if (look >= 2) {
      g.box(1.2, 6.8, 0, 0.7, 0.7, 5, const Color(0xFFF2A81D));
      g.line(g.at(1.5, 7.1, 5), g.at(6, 7.1, 5.6), const Color(0xFFF2A81D), 0.45);
      g.line(g.at(6, 7.1, 5.6), g.at(6, 7.1, 3.4), const Color(0xFF45606B), 0.1);
      g.crate(5.5, 6.6, 2.4, 1);
    }
    if (look >= 4) g.flag(5, 2.4, 6, const Color(0xFFFF7A59));
  }

  void _pots(_Iso g) {
    g.island(_pool, const Color(0xFF2E9DB4), h: 0.5);
    final wave = Paint()
      ..color = const Color(0x66FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = g.k * 0.16;
    for (final (x, y) in const [(5.0, 1.2), (1.6, 5.4), (8.6, 5.2), (5.0, 9.0)]) {
      g.c.drawArc(Rect.fromCenter(center: g.at(x, y), width: g.k * 2, height: g.k * 0.9), pi * 1.1, pi * 0.8, false, wave);
    }
    for (final (x, y) in const [(1.4, 1.4), (6.0, 1.4), (1.4, 6.0), (6.0, 6.0)]) {
      g.box(x - 0.3, y - 0.3, 0, 3.2, 3.2, 0.25, _wood);
      final cage = look >= 3 ? const Color(0xFFF2A81D) : const Color(0xFF3E7C8C);
      g.box(x + 0.2, y + 0.2, 0.25, 2.2, 2.2, 1.3 + 0.12 * look, cage);
      final h = 1.3 + 0.12 * look;
      for (var i = 0.3; i < 2.2; i += 0.55) {
        g.line(g.at(x + 0.2 + i, y + 2.4, 0.3), g.at(x + 0.2 + i, y + 2.4, 0.25 + h), const Color(0xFFE6F6F6), 0.09);
        g.line(g.at(x + 2.4, y + 0.2 + i, 0.3), g.at(x + 2.4, y + 0.2 + i, 0.25 + h), const Color(0xFFBFDDE0), 0.09);
      }
      g.ball(g.at(x + 1.3, y + 1.3, 0.55 + h), 0.42, const Color(0xFFFF7A59));
    }
  }

  void _market(_Iso g) {
    g.island(_pave, _stone);
    final h = 2.4 + 0.25 * look;
    g.box(1.6, 1.4, 0, 6.6, 4.6, 0.4, _stone);
    for (final (x, y) in const [(1.8, 5.6), (7.8, 5.6), (7.8, 1.6)]) {
      g.box(x, y, 0.4, 0.35, 0.35, h, _wood);
    }
    g.box(2.2, 3.6, 0.4, 5.2, 1.5, 1.0, _wood, top: const Color(0xFFE6F7FA));
    for (var i = 0; i < 4; i++) {
      final o = g.at(2.9 + i * 1.3, 4.3, 1.5);
      g.c.drawOval(Rect.fromCenter(center: o, width: g.k * 1.3, height: g.k * 0.55), Paint()..color = g._tone(const [Color(0xFFFF8F6B), Color(0xFF59B5E8), Color(0xFFFFD166), Color(0xFF8FD3A6)][i], 0));
    }
    g.roof(1.6, 1.4, h + 0.4, 6.6, 4.6, 2, look >= 4 ? const Color(0xFFF2A81D) : const Color(0xFF20C3B5), stripes: true);
    g.crate(1.4, 7.4, 0, 1.3);
    g.crate(3.1, 7.7, 0, 1.2);
    if (look >= 2) g.crate(4.8, 7.8, 0, 1.2);
    if (look >= 3) g.crate(1.6, 7.6, 1.05, 1);
  }

  void _inn(_Iso g) {
    g.island(_grass, _soil);
    g.house(1.6, 1.4, 6, 4.4, 2 + look ~/ 3, const Color(0xFFFFE9CF), const Color(0xFFD9694B));
    g.box(6.2, 2, 4.4 + 2.2 * (look ~/ 3), 0.8, 0.8, 2.5, const Color(0xFFB98A6A));
    // L'enseigne : une ancre dorée.
    final o = g.at(2.6, 5.9, 3.4);
    g.c.drawCircle(o, g.k * 0.85, Paint()..color = g._tone(const Color(0xFF0F8EA0), 0));
    _glyph(g.c, Icons.anchor_rounded, o, g.k * 1.2, Colors.white);
    g.tree(1.2, 8.2);
    if (look >= 1) g.tree(8.8, 1.2, 0.9);
    g.cylinder(5.4, 8, 0, 0.9, 0.6, _wood);
    if (look >= 2) g.cylinder(7.6, 7.6, 0, 0.8, 0.6, _wood);
  }

  void _light(_Iso g) {
    g.island(const Color(0xFFCFC6B4), const Color(0xFF9B917E));
    for (final (x, y, r) in const [(1.6, 7.4, 0.9), (8.4, 2.0, 0.8), (7.9, 7.9, 0.6)]) {
      g.ball(g.at(x, y, 0.3), r, const Color(0xFFA79E8B));
    }
    final n = 4 + look ~/ 2;
    g.cylinder(4.6, 4.6, 0, 2.3, 0.7, const Color(0xFFD9CDB6));
    for (var i = 0; i < n; i++) {
      final a = 1.75 - 0.75 * i / n, b = 1.75 - 0.75 * (i + 1) / n;
      g.cylinder(4.6, 4.6, 0.7 + i * 1.5, a, 1.5, i.isEven ? const Color(0xFFFFFBF0) : const Color(0xFFE8543A), r2: b);
    }
    final top = 0.7 + n * 1.5;
    g.cylinder(4.6, 4.6, top, 1.5, 0.3, const Color(0xFF45606B));
    if (!g.grey) g.c.drawCircle(g.at(4.6, 4.6, top + 1), g.k * 2.6, Paint()..shader = ui.Gradient.radial(g.at(4.6, 4.6, top + 1), g.k * 2.6, const [Color(0x99FFE08A), Color(0x00FFE08A)]));
    g.cylinder(4.6, 4.6, top + 0.3, 0.8, 1.3, const Color(0xFFFFDF80));
    g.cylinder(4.6, 4.6, top + 1.6, 1.15, 0.9, const Color(0xFFE8543A), r2: 0.12);
  }

  void _smoke(_Iso g) {
    g.island(_sand, _sandSide);
    g.house(2, 1.6, 5.4, 4.2, 1 + look ~/ 4, const Color(0xFFC9785A), const Color(0xFF6B4B3E));
    final h = 2.2 * (1 + look ~/ 4);
    g.box(5.4, 2.2, h, 1.1, 1.1, 3.2 + 0.2 * look, const Color(0xFFA6593F));
    // Le séchoir à poissons.
    g.line(g.at(1.6, 8.6), g.at(1.6, 8.6, 2.4), _woodSide, 0.2);
    g.line(g.at(7.6, 8.6), g.at(7.6, 8.6, 2.4), _woodSide, 0.2);
    g.line(g.at(1.6, 8.6, 2.4), g.at(7.6, 8.6, 2.4), _woodSide, 0.16);
    for (var i = 0; i < 4 + min(2, look); i++) {
      final o = g.at(2.3 + i * 0.9, 8.6, 1.7);
      g.c.drawOval(Rect.fromCenter(center: o, width: g.k * 0.55, height: g.k * 1.3), Paint()..color = g._tone(const Color(0xFFFF9E6B), i.isEven ? 0 : -0.1));
    }
  }

  void _oysters(_Iso g) {
    g.island(_pool, const Color(0xFF2E9DB4), h: 0.5);
    g.box(0.6, 0.6, 0, 8.8, 1.2, 0.35, _wood);
    g.house(0.9, 0.7, 2.2, 1.8, 1, const Color(0xFFEFF9F8), const Color(0xFF0F8EA0), roofH: 1.3);
    final rows = 3 + min(1, look ~/ 3);
    for (var r = 0; r < rows; r++) {
      final y = 3.4 + r * 1.75;
      g.line(g.at(0.9, y, 0.15), g.at(9.2, y, 0.15), const Color(0xFF8F6237), 0.14);
      for (var i = 0; i < 5; i++) {
        final o = g.at(1.4 + i * 1.8, y, 0.35);
        g.c.drawOval(Rect.fromCenter(center: o, width: g.k * 1.5, height: g.k * 0.85), Paint()..color = g._tone(const Color(0xFF8D7FA8), -0.05));
        g.c.drawOval(Rect.fromCenter(center: o - Offset(0, g.k * 0.12), width: g.k * 1.15, height: g.k * 0.55), Paint()..color = g._tone(const Color(0xFFF3E8F7), 0));
        if ((i + r).isEven || look >= 2) g.ball(o - Offset(0, g.k * 0.2), 0.26, look >= 4 ? const Color(0xFFFFD166) : const Color(0xFFFFF4F8));
      }
    }
  }

  void _aquarium(_Iso g) {
    g.island(_pave, _stone);
    final h = 4.2 + 0.4 * look;
    g.box(1.2, 1.2, 0, 7.6, 7.6, 0.8, const Color(0xFF0F8EA0));
    // La cuve : on voit l'eau et les poissons à travers.
    g.box(1.8, 1.8, 0.8, 6.4, 6.4, h, const Color(0xFF57CFE0), top: const Color(0xFFBDF1F6));
    if (!g.grey) {
      final fish = Sprites.fish.entries.where((e) => !e.key.startsWith('boss')).take(6).toList();
      for (final (i, e) in fish.indexed.take(3 + look ~/ 2)) {
        final o = i.isEven ? g.at(2.8 + i * 1.0, 8.2, 1.9 + (i % 3) * 1.1) : g.at(8.2, 2.6 + i * 1.0, 1.8 + (i % 2) * 1.4);
        final w = g.k * 2.2, hh = w * e.value.height / e.value.width;
        g.c.drawImageRect(e.value, Rect.fromLTWH(0, 0, e.value.width.toDouble(), e.value.height.toDouble()),
            Rect.fromCenter(center: o, width: w, height: hh), Paint()..filterQuality = FilterQuality.medium);
      }
    }
    for (final (x, y) in const [(1.8, 7.9), (7.9, 7.9), (7.9, 1.8)]) {
      g.box(x, y, 0.8, 0.35, 0.35, h, const Color(0xFFFFFBF0));
    }
    g.box(1.5, 1.5, h + 0.8, 7, 7, 0.45, look >= 4 ? const Color(0xFFF2A81D) : const Color(0xFFFFFBF0), top: const Color(0xFFBDF1F6));
  }

  void _workshop(_Iso g) {
    g.island(_grass, _soil);
    g.house(1.4, 1.4, 5.8, 4.6, 1 + (look + 1) ~/ 3, const Color(0xFFEDE3FA), const Color(0xFF8A63C9));
    // Des cartes géantes devant la porte.
    for (var i = 0; i < 2 + min(2, look ~/ 2); i++) {
      final x = 2.0 + i * 1.75;
      final color = const [Color(0xFFFF7A59), Color(0xFF20C3B5), Color(0xFFF2A81D), Color(0xFF7C5CD6)][i];
      g.onLeft(8.4, x, 0, 1.4, 2.2, const Color(0xFFFFFDF7));
      g.onLeft(8.4, x + 0.15, 0.15, 1.1, 1.9, color);
      _glyph(g.c, Icons.star_rounded, g.at(x + 0.7, 8.4, 1.1), g.k * 1.0, Colors.white);
    }
    if (look >= 1) g.tree(8.6, 1.6, 0.9);
  }

  void _dock(_Iso g) {
    g.island(const Color(0xFF123A55), const Color(0xFF0A2436), h: 0.6);
    g.box(0.4, 0.4, 0, 9.2, 1.6, 0.5, const Color(0xFF6B8794));
    g.box(0.4, 2.0, 0, 1.6, 7.4, 0.5, const Color(0xFF6B8794));
    // Le portique et la cloche du robot.
    for (final (x, y) in const [(1.0, 8.4), (8.6, 0.8)]) {
      g.box(x, y, 0.5, 0.7, 0.7, 6, const Color(0xFFF2A81D));
    }
    g.line(g.at(1.4, 8.7, 6.5), g.at(8.9, 1.1, 6.5), const Color(0xFFF2A81D), 0.6);
    final o = g.at(5.1, 5.1, 2.7);
    g.line(g.at(5.1, 4.9, 6.4), o, const Color(0xFFBFD2D5), 0.14);
    g.ball(o, 1.9 + 0.1 * look, const Color(0xFF7FA3AC));
    g.c.drawCircle(o, g.k * 1.0, Paint()..color = g._tone(const Color(0xFF0B2B3B), 0));
    g.c.drawCircle(o, g.k * 0.8, Paint()..color = g._tone(const Color(0xFF7CF5E8), 0));
    g.box(6.8, 6.4, 0, 1.4, 1.4, 0.9, const Color(0xFF2B2140));
    g.ball(g.at(7.5, 7.1, 1.3), 0.5, const Color(0xFF5A3FA0));
  }

  void _trophies(_Iso g) {
    g.island(_pave, _stone);
    g.box(1.0, 1.0, 0, 8, 8, 0.5, const Color(0xFFF2E6CC));
    final list = [...trophies.take(3)];
    // Trois socles : le plus haut au fond, au milieu.
    for (final (i, s) in const [(1, (1.6, 5.2, 1.3)), (0, (3.6, 3.0, 2.6)), (2, (6.0, 1.6, 0.9))]) {
      final (x, y, h) = s;
      g.box(x, y, 0.5, 2.6, 2.6, h, i == 0 ? const Color(0xFFF2C24E) : (i == 1 ? const Color(0xFFD5DEE2) : const Color(0xFFD99B6C)));
      final img = i < list.length ? Sprites.fish[list[i]] : null;
      final o = g.at(x + 1.3, y + 1.3, 0.5 + h);
      if (img == null) {
        _glyph(g.c, Icons.star_rounded, o - Offset(0, g.k * 0.9), g.k * 2, const Color(0x55123C4C));
        continue;
      }
      final w = g.k * 6.2, hh = w * img.height / img.width;
      g.c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(o.dx - w / 2, o.dy - hh * 0.92, w, hh), Paint()..filterQuality = FilterQuality.medium);
    }
  }

  void _travel(_Iso g) {
    g.island(_wood, _woodSide, h: 0.8);
    for (var i = 1; i < 10; i++) {
      g.line(g.at(i.toDouble(), 0.4), g.at(i.toDouble(), 9.6), const Color(0xFFAE7B48), 0.08);
    }
    // Une montgolfière amarrée.
    g.box(4, 4, 1.0, 2, 2, 1.3, _wood);
    final o = g.at(5, 5, 7.6), r = g.k * 3.9;
    for (final dx in const [-0.62, 0.62]) {
      g.c.drawLine(o + Offset(r * dx, r * 0.72), g.at(5, 5, 2.4) + Offset(g.k * dx * 2, 0), Paint()..color = const Color(0xFF8F6237)..strokeWidth = g.k * 0.12);
    }
    g.ball(o, 3.9, const Color(0xFFFF7A59));
    for (final (dx, w) in const [(-0.52, 0.36), (0.0, 0.42), (0.52, 0.36)]) {
      g.c.drawOval(Rect.fromCenter(center: o + Offset(r * dx, 0), width: r * w, height: r * (dx == 0 ? 2 : 1.7)), Paint()..color = const Color(0x66FFF6E6));
    }
  }

  static void _glyph(Canvas c, IconData icon, Offset at, double size, Color color) {
    final t = TextPainter(
        text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
    t.paint(c, at - Offset(t.width / 2, t.height / 2));
  }

  @override
  bool shouldRepaint(SpotPainter o) => o.look != look || o.state != state || o.stars != stars || o.trophies.join() != trophies.join();
}
