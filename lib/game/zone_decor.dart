import 'dart:math';
import 'dart:ui';

import '../data/zones.dart';

/// Le décor de la mer, différent dans chaque zone : de grandes silhouettes au loin, des parois sur les côtés et,
/// de temps en temps, une scène qui passe. Tout est dessiné en code, en aplats sans flou ni couche transparente,
/// pour ne rien coûter au navigateur. Il reste derrière les poissons et ne se touche pas.

enum _Side { rochers, coraux, falaise, algues, cheminees, os, colonnes, lys, ammonites, eponges, oeufs, basalte, lave, cristaux, asteroides }

enum _Far { monts, baleine, banc, carcasse, arches, volcan, nebuleuse, constellation, eclipse, anneaux, aurore }

/// Parois, scène au loin et couleur lumineuse de chaque zone.
(_Side, _Far, Color) _look(Zone z) => switch (z) {
      Zone.lagon => (_Side.rochers, _Far.banc, const Color(0xFF7FE3D0)),
      Zone.recif => (_Side.coraux, _Far.banc, const Color(0xFFFF8FA3)),
      Zone.grandBleu => (_Side.falaise, _Far.baleine, const Color(0xFF6FC3FF)),
      Zone.crepuscule => (_Side.algues, _Far.monts, const Color(0xFF8E9BFF)),
      Zone.abysses => (_Side.cheminees, _Far.baleine, const Color(0xFF5CE1E6)),
      Zone.fosse => (_Side.falaise, _Far.arches, const Color(0xFF7C8CFF)),
      Zone.plaineAbyssale => (_Side.os, _Far.carcasse, const Color(0xFFB8E0FF)),
      Zone.fosseHadale => (_Side.colonnes, _Far.arches, const Color(0xFFC39BFF)),
      Zone.primitives => (_Side.eponges, _Far.banc, const Color(0xFFB6F09C)),
      Zone.lysDeMer => (_Side.lys, _Far.monts, const Color(0xFFFFB86B)),
      Zone.cuirassee => (_Side.ammonites, _Far.banc, const Color(0xFFE7D08A)),
      Zone.reptiles => (_Side.algues, _Far.baleine, const Color(0xFF8FE388)),
      Zone.cimetiere => (_Side.os, _Far.carcasse, const Color(0xFFD9F0C8)),
      Zone.primordiale => (_Side.falaise, _Far.arches, const Color(0xFF6FD6B0)),
      Zone.abyssesCambrien => (_Side.eponges, _Far.monts, const Color(0xFF66F0D0)),
      Zone.berceauPrimordial => (_Side.oeufs, _Far.arches, const Color(0xFF9CFFB0)),
      Zone.eauxSoufrees => (_Side.rochers, _Far.volcan, const Color(0xFFFFE066)),
      Zone.recifsBasalte => (_Side.basalte, _Far.volcan, const Color(0xFFFF9A4D)),
      Zone.chemineesNoires => (_Side.cheminees, _Far.volcan, const Color(0xFFFF7A3D)),
      Zone.ruinesOrichalque => (_Side.colonnes, _Far.arches, const Color(0xFFFFC94D)),
      Zone.failleMagma => (_Side.lave, _Far.monts, const Color(0xFFFF6A2B)),
      Zone.coeurVolcan => (_Side.lave, _Far.arches, const Color(0xFFFF4A24)),
      Zone.chambreMagmatique => (_Side.cristaux, _Far.monts, const Color(0xFFFF7FA0)),
      Zone.forgeNoyau => (_Side.basalte, _Far.anneaux, const Color(0xFFFFB13D)),
      Zone.surfaceAurore => (_Side.cristaux, _Far.aurore, const Color(0xFF6FFFD9)),
      Zone.merCometes => (_Side.asteroides, _Far.constellation, const Color(0xFF9FD8FF)),
      Zone.nebuleuseViolette => (_Side.cristaux, _Far.nebuleuse, const Color(0xFFE08BFF)),
      Zone.merConstellations => (_Side.asteroides, _Far.constellation, const Color(0xFFFFE9A8)),
      Zone.merEclipse => (_Side.colonnes, _Far.eclipse, const Color(0xFFFFC46B)),
      Zone.horizonEvenements => (_Side.asteroides, _Far.anneaux, const Color(0xFFFF8AD8)),
      Zone.videIntergalactique => (_Side.cristaux, _Far.nebuleuse, const Color(0xFF8FA8FF)),
      Zone.aubeCosmos => (_Side.oeufs, _Far.aurore, const Color(0xFFFFD9F0)),
    };

double _hash(int n) {
  final x = sin(n * 78.233 + 4.17) * 43758.5453;
  return x - x.floorToDouble();
}

final _fill = Paint();
final _line = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _disc(Canvas c, Offset o, double r, Color col) => c.drawCircle(o, r, _fill..color = col);
void _shape(Canvas c, Path p, Color col) => c.drawPath(p, _fill..color = col);
void _stroke(Canvas c, Path p, double width, Color col) => c.drawPath(
    p,
    _line
      ..strokeWidth = width
      ..color = col);
void _seg(Canvas c, Offset a, Offset b, double width, Color col) => c.drawLine(
    a,
    b,
    _line
      ..strokeWidth = width
      ..color = col);

/// Une paroi découpée, collée au bord gauche.
Path _cliff(List<double> xs, double height) {
  final p = Path()..moveTo(-4, -height / 2);
  for (var i = 0; i < xs.length; i++) {
    p.lineTo(xs[i], -height / 2 + height * (i + 0.5) / xs.length);
  }
  return p
    ..lineTo(-4, height / 2)
    ..close();
}

final _cliffs = [
  _cliff(const [18, 46, 34, 62, 40, 52, 22], 300),
  _cliff(const [30, 22, 58, 70, 30, 44, 16], 300),
];

/// Décor d'une plongée. [camY] en pixels du monde, [ppm] pixels par mètre.
/// [dark] à zéro : le décor lui-même ; au-dessus : seulement ce qui luit, redessiné par-dessus le noir.
void drawZoneDecor(Canvas canvas, double w, double h, double camY, double t, int world, double ppm, {double dark = 0}) {
  final glow = dark > 0;
  final surface = max(0.0, -camY);
  if (surface >= h) return;
  canvas.save();
  canvas.clipRect(Rect.fromLTWH(0, surface, w, h - surface));

  /// La zone que traverse l'hameçon quand un élément, vu avec la parallaxe [p], est au milieu de l'écran.
  Zone zoneOf(double layerY, double p) => Zone.at(max(0.0, ((layerY - h / 2) / p + h * 0.42) / ppm), world);

  // Au loin : une grande scène par case.
  const farP = 0.3, farCell = 430.0;
  for (var i = ((camY * farP - 260) / farCell).floor(); i * farCell < camY * farP + h + 260; i++) {
    final layerY = i * farCell + 120 + 160 * _hash(i * 3 + world);
    final y = layerY - camY * farP;
    if (y < -260 || y > h + 260) continue;
    final z = zoneOf(layerY, farP);
    final (_, far, accent) = _look(z);
    final col = glow ? accent.withValues(alpha: 0.12 * dark) : Color.lerp(z.color, const Color(0xFF000000), 0.42)!.withValues(alpha: 0.42);
    _drawFar(canvas, far, w, y, t, i * 17 + world, col, accent, glow ? dark : 0);
  }

  // Sur les côtés : les parois, plus proches et plus sombres.
  const sideP = 0.75, sideCell = 270.0;
  for (var i = ((camY * sideP - 200) / sideCell).floor(); i * sideCell < camY * sideP + h + 200; i++) {
    for (var s = 0; s < 2; s++) {
      final seed = i * 31 + s * 7 + world * 101;
      if (_hash(seed + 5) < 0.3) continue;
      final layerY = i * sideCell + s * 130 + 90 * _hash(seed);
      final y = layerY - camY * sideP;
      if (y < -200 || y > h + 200) continue;
      final z = zoneOf(layerY, sideP);
      final (side, _, accent) = _look(z);
      // Dans les zones noires, une pointe de la couleur de la zone pour que la forme se devine sous la lanterne.
      final rock = Color.lerp(Color.lerp(z.color, const Color(0xFF000000), 0.55)!, accent, z.top >= 400 ? 0.16 : 0.05)!;
      canvas.save();
      canvas.translate(s == 0 ? 0 : w, y);
      final k = 0.85 + 0.4 * _hash(seed + 11);
      canvas.scale(s == 0 ? k : -k, k);
      _drawSide(canvas, side, t, seed, rock.withValues(alpha: 0.88), accent, glow ? dark : 0);
      canvas.restore();
    }
  }
  canvas.restore();
}

/// Une paroi ou une plante, ancrée au bord gauche (x = 0), qui avance vers la droite.
void _drawSide(Canvas c, _Side kind, double t, int seed, Color rock, Color accent, double dark) {
  final glow = dark > 0;
  Color lit(double a) => accent.withValues(alpha: glow ? a * dark : a);
  double r(int n) => _hash(seed * 13 + n);
  switch (kind) {
    case _Side.rochers:
      if (!glow) {
        _disc(c, const Offset(-6, 30), 44, rock);
        _disc(c, const Offset(24, 52), 28, rock);
        _disc(c, const Offset(-2, -12), 26, rock);
      }
      for (var i = 0; i < 4; i++) {
        final x = 8.0 + i * 12, sway = sin(t * 1.2 + i + seed) * 7;
        final p = Path()
          ..moveTo(x, 22)
          ..quadraticBezierTo(x + sway, -8, x + sway * 1.4, -30 - 30 * r(i));
        _stroke(c, p, 4, glow ? lit(0.25) : lit(0.28));
      }
    case _Side.coraux:
      if (!glow) _disc(c, const Offset(-10, 40), 42, rock);
      for (var b = 0; b < 3; b++) {
        final base = Offset(4.0 + b * 17, 30.0 - b * 4);
        final tip = base + Offset(6 + 10 * r(b), -46 - 30 * r(b + 3));
        final p = Path()
          ..moveTo(base.dx, base.dy)
          ..lineTo(tip.dx, tip.dy)
          ..moveTo((base.dx + tip.dx) / 2, (base.dy + tip.dy) / 2)
          ..relativeLineTo(13, -16)
          ..moveTo(base.dx * 0.3 + tip.dx * 0.7, base.dy * 0.3 + tip.dy * 0.7)
          ..relativeLineTo(-11, -15);
        final col = Color.lerp(accent, const Color(0xFFFFB86B), r(b + 6))!;
        _stroke(c, p, 7, col.withValues(alpha: glow ? 0.22 * dark : 0.45));
      }
    case _Side.falaise:
      final p = _cliffs[seed.abs() % 2];
      if (!glow) _shape(c, p, rock);
      _stroke(c, p, 2, lit(glow ? 0.3 : 0.18));
      for (var i = 0; i < 4; i++) {
        _disc(c, Offset(6 + 26 * r(i), -120 + 70.0 * i), 1.6 + 1.6 * r(i + 4), lit(0.5 + 0.3 * sin(t * 1.5 + i + seed)));
      }
    case _Side.algues:
      for (var i = 0; i < 4; i++) {
        final x = 2.0 + i * 15;
        final top = -90.0 - 70 * r(i);
        final a = sin(t * 0.8 + i * 1.3 + seed) * 16;
        final p = Path()
          ..moveTo(x, 120)
          ..cubicTo(x + a, 60, x - a, top * 0.2, x + a * 0.8, top);
        _stroke(c, p, glow ? 2 : 8 - i.toDouble(), glow ? lit(0.16) : Color.lerp(rock, accent, 0.22)!.withValues(alpha: 0.8));
      }
    case _Side.cheminees:
      for (var i = 0; i < 3; i++) {
        final x = 4.0 + i * 22, top = -20.0 - 70 * r(i);
        if (!glow) {
          _shape(
              c,
              Path()
                ..moveTo(x - 13, 100)
                ..lineTo(x - 6, top)
                ..lineTo(x + 7, top)
                ..lineTo(x + 16, 100)
                ..close(),
              rock);
        }
        _disc(c, Offset(x, top), 5, lit(0.55));
        for (var k = 0; k < 3; k++) {
          final rise = (t * 0.22 + k / 3 + r(i)) % 1.0;
          _disc(c, Offset(x + sin(rise * 7 + i) * 9, top - 10 - 90 * rise), 4 + 11 * rise,
              glow ? accent.withValues(alpha: 0.10 * (1 - rise) * dark) : const Color(0xFF000000).withValues(alpha: 0.22 * (1 - rise)));
        }
      }
    case _Side.os:
      final bone = Color.lerp(rock, const Color(0xFFE8E2D0), glow ? 0 : 0.3)!;
      for (var i = 0; i < 5; i++) {
        final y = -70.0 + i * 32, len = 72.0 - (i - 2).abs() * 13;
        final p = Path()
          ..moveTo(-4, y)
          ..quadraticBezierTo(len * 1.1, y - 6, len * 0.8, y + 30);
        _stroke(c, p, glow ? 2 : 8, glow ? lit(0.3) : bone.withValues(alpha: 0.7));
      }
    case _Side.colonnes:
      for (var i = 0; i < 2; i++) {
        final x = 6.0 + i * 32, top = -110.0 + 70 * i + 30 * r(i);
        final shaft = Rect.fromLTRB(x, top, x + 20, 110);
        if (!glow) {
          c.drawRect(shaft, _fill..color = rock);
          c.drawRect(Rect.fromLTWH(x - 5, top - 8, 30, 10), _fill..color = rock);
        }
        for (var k = 1; k <= 2; k++) {
          _seg(c, Offset(x + k * 6.5, top + 8), Offset(x + k * 6.5, 104), 1.5, lit(glow ? 0.22 : 0.2));
        }
        _disc(c, Offset(x + 10, top + 24), 3, lit(0.55 + 0.3 * sin(t * 2 + i + seed)));
      }
    case _Side.lys:
      for (var i = 0; i < 3; i++) {
        final x = 8.0 + i * 24, a = sin(t * 0.7 + i + seed) * 9;
        final head = Offset(x + a, -30.0 - 60 * r(i));
        _stroke(
            c,
            Path()
              ..moveTo(x, 110)
              ..quadraticBezierTo(x - a, 30, head.dx, head.dy),
            glow ? 1.5 : 4,
            glow ? lit(0.18) : rock);
        for (var k = 0; k < 7; k++) {
          final an = -pi / 2 + (k - 3) * 0.34 + sin(t + k) * 0.05;
          _seg(c, head, head + Offset(cos(an), sin(an)) * 24, 2.5, lit(glow ? 0.28 : 0.38));
        }
      }
    case _Side.ammonites:
      if (!glow) _shape(c, _cliffs[seed.abs() % 2], rock);
      for (var i = 0; i < 2; i++) {
        final o = Offset(22.0 + 12 * r(i), -60.0 + 120 * i);
        final p = Path()..moveTo(o.dx, o.dy);
        for (var a = 0.4; a < pi * 5.2; a += 0.45) {
          p.lineTo(o.dx + cos(a) * a * 1.7, o.dy + sin(a) * a * 1.7);
        }
        _stroke(c, p, 3.5, lit(glow ? 0.3 : 0.32));
      }
    case _Side.eponges:
      for (var i = 0; i < 4; i++) {
        final x = 2.0 + i * 17, top = 10.0 - 70 * r(i);
        final wd = 13.0 + 6 * r(i + 8);
        if (!glow) {
          c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x, top, x + wd, 100), Radius.circular(wd / 2)), _fill..color = rock);
        }
        c.drawOval(Rect.fromLTWH(x + 1.5, top + 1, wd - 3, 7), _fill..color = lit(0.55));
      }
    case _Side.oeufs:
      for (var i = 0; i < 6; i++) {
        final o = Offset(6 + 44 * r(i), -80 + 180 * r(i + 6));
        final rad = 7 + 9 * r(i + 12), beat = 0.75 + 0.25 * sin(t * 1.4 + i * 2 + seed);
        _disc(c, o, rad * 1.7, lit(0.10 * beat));
        if (!glow) _disc(c, o, rad, rock);
        _disc(c, o, rad * 0.45, lit(0.6 * beat));
      }
    case _Side.basalte:
      for (var i = 0; i < 5; i++) {
        final x = -4.0 + i * 14, top = -70.0 + i * 24 + 18 * r(i);
        if (!glow) c.drawRect(Rect.fromLTRB(x, top, x + 12.5, 110), _fill..color = rock);
        _seg(c, Offset(x, top), Offset(x + 12.5, top), 2.5, lit(0.35));
      }
    case _Side.lave:
      final p = _cliffs[seed.abs() % 2];
      if (!glow) _shape(c, p, rock);
      final beat = 0.7 + 0.3 * sin(t * 1.8 + seed);
      for (var k = 0; k < 2; k++) {
        final y = -90.0 + 130 * k + 30 * r(k);
        final crack = Path()
          ..moveTo(-4, y)
          ..lineTo(14, y + 10)
          ..lineTo(22, y + 34)
          ..lineTo(38 + 12 * r(k + 2), y + 40);
        _stroke(c, crack, 7, const Color(0xFFFF5A1F).withValues(alpha: 0.22 * beat));
        _stroke(c, crack, 2.5, const Color(0xFFFFB13D).withValues(alpha: 0.8 * beat));
      }
    case _Side.cristaux:
      for (var i = 0; i < 4; i++) {
        final base = Offset(-4, -50.0 + i * 34);
        final an = -0.75 + 1.1 * r(i), len = 34 + 34 * r(i + 4);
        final dir = Offset(cos(an), sin(an)), side = Offset(-dir.dy, dir.dx) * 8;
        final p = Path()
          ..moveTo(base.dx + side.dx, base.dy + side.dy)
          ..lineTo(base.dx + dir.dx * len * 0.75 + side.dx * 0.7, base.dy + dir.dy * len * 0.75 + side.dy * 0.7)
          ..lineTo(base.dx + dir.dx * len, base.dy + dir.dy * len)
          ..lineTo(base.dx - side.dx, base.dy - side.dy)
          ..close();
        if (!glow) {
          _shape(c, p, rock);
          _shape(c, p, lit(0.16));
        }
        _stroke(c, p, 1.6, lit(0.45 + 0.25 * sin(t * 1.6 + i + seed)));
      }
    case _Side.asteroides:
      for (var i = 0; i < 3; i++) {
        final o = Offset(10 + 30 * r(i) + sin(t * 0.4 + i) * 5, -80 + i * 75 + cos(t * 0.5 + i) * 6);
        final rad = 13 + 16 * r(i + 3);
        if (!glow) {
          _disc(c, o, rad, rock);
          _disc(c, o + Offset(-rad * 0.3, rad * 0.2), rad * 0.28, const Color(0x44000000));
        }
        c.drawArc(Rect.fromCircle(center: o, radius: rad), -2.3, 1.8, false,
            _line
              ..strokeWidth = 2
              ..color = lit(0.45));
      }
  }
}

/// Les grandes formes du lointain, à la hauteur [y] de l'écran.
void _drawFar(Canvas c, _Far kind, double w, double y, double t, int seed, Color col, Color accent, double dark) {
  final glow = dark > 0;
  Color lit(double a) => accent.withValues(alpha: glow ? a * dark : a);
  double r(int n) => _hash(seed * 7 + n);
  final flip = r(0) < 0.5 ? 1.0 : -1.0;
  switch (kind) {
    case _Far.monts:
      final p = Path()..moveTo(-10, y + 130);
      for (var i = 0; i <= 6; i++) {
        p.lineTo(w * i / 6, y + (i.isEven ? 40 : -30) - 60 * r(i));
      }
      p
        ..lineTo(w + 10, y + 130)
        ..close();
      if (!glow) _shape(c, p, col);
      _stroke(c, p, 1.5, lit(0.14));
    case _Far.baleine:
      // Elle traverse lentement, loin derrière.
      final span = w + 420;
      final x = (t * 14 + r(1) * span) % span - 210;
      c.save();
      c.translate(flip > 0 ? x : w - x, y + sin(t * 0.3 + seed) * 12);
      c.scale(flip, 1);
      final tail = sin(t * 1.1 + seed) * 10;
      final p = Path()
        ..moveTo(120, 0)
        ..cubicTo(105, -48, -10, -52, -90, -6)
        ..lineTo(-138, -30 + tail)
        ..quadraticBezierTo(-124, tail, -140, 24 + tail)
        ..lineTo(-90, 10)
        ..cubicTo(-10, 44, 90, 36, 120, 0)
        ..close();
      if (!glow) _shape(c, p, col);
      _stroke(c, p, 1.5, lit(0.18));
      _disc(c, const Offset(84, -6), 3, lit(0.55));
      c.restore();
    case _Far.banc:
      // Un banc immense, au loin, qui tourne sur lui-même.
      final span = w + 300;
      final x = (t * 22 + r(1) * span) % span - 150;
      final cx = flip > 0 ? x : w - x;
      for (var i = 0; i < 46; i++) {
        final a = r(i + 2) * pi * 2 + t * (0.15 + 0.2 * r(i + 60));
        final d = sqrt(r(i + 120));
        final o = Offset(cx + cos(a) * d * 120, y + sin(a) * d * 46);
        c.drawOval(Rect.fromCenter(center: o, width: 13, height: 4.5), _fill..color = glow ? lit(0.3) : col);
        _seg(c, o - Offset(flip * 6, 0), o - Offset(flip * 10, 0), 4, glow ? lit(0.18) : col);
      }
    case _Far.carcasse:
      final cx = w * (0.3 + 0.4 * r(1));
      final spine = Path()
        ..moveTo(cx - 150, y + 30)
        ..quadraticBezierTo(cx, y - 46, cx + 150, y + 10);
      final bone = glow ? lit(0.2) : col;
      _stroke(c, spine, glow ? 2 : 11, bone);
      for (var i = -4; i <= 4; i++) {
        final x = cx + i * 28.0, top = y - 16 + i * i * 2.4 - i * 1.5;
        _stroke(
            c,
            Path()
              ..moveTo(x, top)
              ..quadraticBezierTo(x + 26, top + 36, x + 4, top + 82 - i.abs() * 8),
            glow ? 1.5 : 7,
            bone);
      }
      c.drawOval(Rect.fromCenter(center: Offset(cx - 168, y + 34), width: 62, height: 40), _fill..color = bone);
      _disc(c, Offset(cx - 178, y + 28), 6, lit(0.4));
    case _Far.arches:
      final cx = w * (0.25 + 0.5 * r(1));
      final p = Path()
        ..moveTo(cx - 130, y + 160)
        ..cubicTo(cx - 120, y - 120, cx + 110, y - 140, cx + 135, y + 160)
        ..lineTo(cx + 92, y + 160)
        ..cubicTo(cx + 72, y - 60, cx - 78, y - 50, cx - 88, y + 160)
        ..close();
      if (!glow) _shape(c, p, col);
      _stroke(c, p, 1.5, lit(0.16));
    case _Far.volcan:
      final cx = w * (0.2 + 0.6 * r(1));
      final p = Path()
        ..moveTo(cx - 190, y + 150)
        ..lineTo(cx - 34, y - 50)
        ..lineTo(cx + 30, y - 50)
        ..lineTo(cx + 190, y + 150)
        ..close();
      if (!glow) _shape(c, p, col);
      c.drawOval(Rect.fromCenter(center: Offset(cx - 2, y - 50), width: 66, height: 14), _fill..color = lit(0.5));
      for (var i = 0; i < 7; i++) {
        final k = (t * 0.14 + i / 7) % 1.0;
        _disc(c, Offset(cx + sin(k * 6 + i) * 26, y - 55 - 130 * k), 3 + 9 * k, lit(0.22 * (1 - k)));
      }
    case _Far.nebuleuse:
      final o = Offset(w * (0.2 + 0.6 * r(1)), y);
      final tints = [accent, const Color(0xFF5A7BFF), const Color(0xFFFF6FB5)];
      for (var i = 0; i < 9; i++) {
        final d = Offset((r(i + 2) - 0.5) * 220, (r(i + 20) - 0.5) * 140);
        _disc(c, o + d, 30 + 50 * r(i + 40), tints[i % 3].withValues(alpha: glow ? 0.05 * dark : 0.07));
      }
      for (var i = 0; i < 24; i++) {
        _disc(c, o + Offset((r(i + 60) - 0.5) * 300, (r(i + 90) - 0.5) * 200), 0.8 + 1.4 * r(i),
            Color.fromRGBO(255, 250, 230, (0.35 + 0.35 * sin(t * 2 + i)) * (glow ? dark : 1)));
      }
    case _Far.constellation:
      var last = Offset(w * 0.12, y + (r(1) - 0.5) * 120);
      for (var i = 0; i < 6; i++) {
        final next = Offset(w * (0.24 + 0.13 * i), y + (r(i + 2) - 0.5) * 170);
        _seg(c, last, next, 1.2, lit(0.25));
        _disc(c, last, 2.5 + 1.5 * sin(t * 2 + i).abs(), lit(0.75));
        last = next;
      }
      _disc(c, last, 3, lit(0.75));
    case _Far.eclipse:
      final o = Offset(w * (0.25 + 0.5 * r(1)), y);
      _disc(c, o, 96, lit(0.07));
      _disc(c, o, 74, lit(0.11));
      _disc(c, o, 60 + 2 * sin(t * 1.3), lit(0.5));
      _disc(c, o, 55, const Color(0xFF06040F));
    case _Far.anneaux:
      final o = Offset(w * (0.3 + 0.4 * r(1)), y);
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(-0.3);
      c.scale(1, 0.38);
      for (var i = 0; i < 4; i++) {
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 60.0 + i * 30), t * (0.5 - i * 0.09) + i, 5.1, false,
            _line
              ..strokeWidth = 10.0 - i * 2
              ..color = lit(0.28 - i * 0.05));
      }
      c.restore();
      if (!glow) _disc(c, o, 30, const Color(0x99000000));
    case _Far.aurore:
      for (var k = 0; k < 3; k++) {
        final p = Path();
        for (var x = -10.0; x <= w + 10; x += 16) {
          final yy = y + k * 26 + sin(x / 70 + t * 0.5 + k * 2) * 26 + sin(x / 33 + t * 0.8) * 7;
          x == -10 ? p.moveTo(x, yy) : p.lineTo(x, yy);
        }
        final col = [accent, const Color(0xFF9C7CF2), const Color(0xFF40D9FF)][k];
        _stroke(c, p, 18 - k * 4, col.withValues(alpha: glow ? 0.07 * dark : 0.10));
        _stroke(c, p, 3, col.withValues(alpha: glow ? 0.18 * dark : 0.22));
      }
  }
}
