import 'dart:math';
import 'dart:ui';

/// Boss dessinés en code, chacun avec la silhouette de son animal (vus de profil, tête à droite).
/// Le canevas est déjà centré sur le boss et orienté. Renvoie false si ce boss n'a pas de dessin ici.
const Set<String> vectorBosses = {'boss_requin', 'boss_orque', 'boss_baleine', 'boss_leviathan', 'boss_kraken'};

bool drawVectorBoss(Canvas canvas, String id, double length, double wobble, Color dark, Color light, bool silhouette) {
  final b = _Boss(canvas, length, wobble, dark, light, silhouette);
  switch (id) {
    case 'boss_requin':
      b.shark();
    case 'boss_orque':
      b.orca();
    case 'boss_baleine':
      b.whale();
    case 'boss_leviathan':
      b.serpent();
    case 'boss_kraken':
      b.kraken();
    default:
      return false;
  }
  return true;
}

/// Couronne dorée posée sur la tête (dorade royale géante).
void drawCrown(Canvas canvas, Offset base, double w, bool silhouette, Color silhouetteColor) {
  final h = w * 0.62;
  final crown = Path()
    ..moveTo(base.dx - w / 2, base.dy)
    ..lineTo(base.dx - w / 2, base.dy - h * 0.55)
    ..lineTo(base.dx - w * 0.32, base.dy - h * 0.3)
    ..lineTo(base.dx - w * 0.2, base.dy - h)
    ..lineTo(base.dx - w * 0.06, base.dy - h * 0.38)
    ..lineTo(base.dx + w * 0.06, base.dy - h * 1.08)
    ..lineTo(base.dx + w * 0.16, base.dy - h * 0.38)
    ..lineTo(base.dx + w * 0.3, base.dy - h)
    ..lineTo(base.dx + w * 0.38, base.dy - h * 0.3)
    ..lineTo(base.dx + w / 2, base.dy - h * 0.55)
    ..lineTo(base.dx + w / 2, base.dy)
    ..close();
  if (silhouette) {
    canvas.drawPath(crown, Paint()..color = silhouetteColor);
    return;
  }
  canvas.drawPath(
      crown,
      Paint()
        ..shader = Gradient.linear(Offset(0, base.dy - h), Offset(0, base.dy),
            [const Color(0xFFFFF3A0), const Color(0xFFFFC928), const Color(0xFFC98A0B)], [0, 0.5, 1]));
  canvas.drawPath(
      crown,
      Paint()
        ..color = const Color(0xFF7A4E05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.2, w * 0.045)
        ..strokeJoin = StrokeJoin.round);
  // Bandeau et pierres.
  canvas.drawRect(Rect.fromLTRB(base.dx - w / 2, base.dy - h * 0.22, base.dx + w / 2, base.dy),
      Paint()..color = const Color(0xFFE0A21A));
  for (final (x, c) in [(-0.3, const Color(0xFFE53935)), (0.0, const Color(0xFF1E88E5)), (0.3, const Color(0xFF43A047))]) {
    canvas.drawCircle(Offset(base.dx + w * x, base.dy - h * 0.11), w * 0.07, Paint()..color = c);
    canvas.drawCircle(Offset(base.dx + w * x - w * 0.02, base.dy - h * 0.14), w * 0.025, Paint()..color = const Color(0xCCFFFFFF));
  }
  for (final x in [-0.2, 0.06, 0.3]) {
    canvas.drawCircle(Offset(base.dx + w * x, base.dy - h * (x == 0.06 ? 1.08 : 1.0)), w * 0.055, Paint()..color = const Color(0xFFFFF8E1));
  }
}

class _Boss {
  _Boss(this.c, this.L, this.t, this.dark, this.light, this.sil);

  final Canvas c;
  final double L, t;
  final Color dark, light;
  final bool sil;

  Offset p(double x, double y) => Offset(x * L, y * L);

  Paint fill(Color col) => Paint()..color = col;

  /// Dégradé dos foncé, ventre clair, entre deux hauteurs (en fractions de longueur).
  Paint body(double top, double bottom, {Color? back, Color? belly}) {
    if (sil) return fill(dark);
    final a = back ?? dark, b = belly ?? light;
    return Paint()
      ..shader = Gradient.linear(p(0, top), p(0, bottom), [Color.lerp(a, const Color(0xFF000000), 0.15)!, a, Color.lerp(a, b, 0.55)!, b],
          [0, 0.35, 0.62, 1]);
  }

  Paint line(Color col, double w) => Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(1.0, w * L)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void eye(Offset at, double r, {Color iris = const Color(0xFF111111), bool glow = false}) {
    if (sil) return;
    final rr = max(1.5, r * L);
    if (glow) {
      c.drawCircle(at, rr * 2.4, Paint()
        ..color = iris.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rr));
    }
    c.drawCircle(at, rr, fill(iris));
    c.drawCircle(at + Offset(-rr * 0.3, -rr * 0.35), rr * 0.35, fill(const Color(0xDDFFFFFF)));
  }

  /// Queue qui bat : tout ce qui est dessiné dans [draw] pivote autour de [pivot].
  void swing(Offset pivot, double amp, void Function() draw, {bool vertical = false}) {
    c.save();
    c.translate(pivot.dx, pivot.dy);
    if (vertical) {
      c.translate(0, sin(t) * amp * L);
    } else {
      c.rotate(sin(t) * amp);
    }
    c.translate(-pivot.dx, -pivot.dy);
    draw();
    c.restore();
  }

  // ---------------------------------------------------------------------------
  // Requin bouledogue : corps en torpille trapu, museau court et arrondi, grand aileron triangulaire,
  // queue en croissant au lobe haut plus long, fentes branchiales, ventre blanc.
  void shark() {
    final back = dark, belly = light;
    // Queue (derrière le corps).
    swing(p(-0.33, 0), 0.22, () {
      final tail = Path()
        ..moveTo(-0.3 * L, -0.045 * L)
        ..quadraticBezierTo(-0.42 * L, -0.12 * L, -0.53 * L, -0.25 * L)
        ..quadraticBezierTo(-0.5 * L, -0.08 * L, -0.43 * L, -0.005 * L)
        ..quadraticBezierTo(-0.48 * L, 0.06 * L, -0.49 * L, 0.13 * L)
        ..quadraticBezierTo(-0.4 * L, 0.07 * L, -0.3 * L, 0.04 * L)
        ..close();
      c.drawPath(tail, body(-0.25, 0.13, back: back, belly: Color.lerp(back, belly, 0.4)));
    });
    // Nageoires du côté caché.
    c.drawPath(
        Path()
          ..moveTo(0.16 * L, 0.09 * L)
          ..quadraticBezierTo(0.09 * L, 0.2 * L, 0.0, 0.25 * L)
          ..quadraticBezierTo(0.07 * L, 0.15 * L, 0.06 * L, 0.1 * L)
          ..close(),
        fill(sil ? dark : Color.lerp(back, const Color(0xFF000000), 0.35)!));
    // Grand aileron dorsal.
    final dorsal = Path()
      ..moveTo(0.1 * L, -0.115 * L)
      ..quadraticBezierTo(0.05 * L, -0.2 * L, -0.03 * L, -0.29 * L)
      ..quadraticBezierTo(-0.04 * L, -0.18 * L, -0.1 * L, -0.105 * L)
      ..close();
    c.drawPath(dorsal, body(-0.29, -0.1, back: back, belly: back));
    // Petit deuxième aileron et anale.
    c.drawPath(
        Path()
          ..moveTo(-0.2 * L, -0.065 * L)
          ..lineTo(-0.25 * L, -0.11 * L)
          ..lineTo(-0.26 * L, -0.055 * L)
          ..close(),
        fill(back));
    c.drawPath(
        Path()
          ..moveTo(-0.18 * L, 0.07 * L)
          ..lineTo(-0.23 * L, 0.11 * L)
          ..lineTo(-0.25 * L, 0.055 * L)
          ..close(),
        fill(Color.lerp(back, belly, 0.3)!));
    // Corps.
    final hull = Path()
      ..moveTo(0.5 * L, 0.025 * L)
      ..cubicTo(0.5 * L, -0.06 * L, 0.42 * L, -0.11 * L, 0.3 * L, -0.12 * L)
      ..cubicTo(0.12 * L, -0.135 * L, -0.1 * L, -0.12 * L, -0.33 * L, -0.045 * L)
      ..lineTo(-0.33 * L, 0.04 * L)
      ..cubicTo(-0.15 * L, 0.11 * L, 0.05 * L, 0.14 * L, 0.25 * L, 0.115 * L)
      ..cubicTo(0.38 * L, 0.1 * L, 0.47 * L, 0.08 * L, 0.5 * L, 0.025 * L)
      ..close();
    c.drawPath(hull, body(-0.13, 0.13, back: back, belly: back));
    if (!sil) {
      // Ventre blanc net, comme chez les vrais requins.
      c.save();
      c.clipPath(hull);
      final bellyPath = Path()
        ..moveTo(0.52 * L, 0.03 * L)
        ..cubicTo(0.35 * L, 0.0, 0.2 * L, 0.05 * L, 0.0, 0.03 * L)
        ..cubicTo(-0.15 * L, 0.02 * L, -0.25 * L, 0.03 * L, -0.35 * L, 0.02 * L)
        ..lineTo(-0.35 * L, 0.2 * L)
        ..lineTo(0.52 * L, 0.2 * L)
        ..close();
      c.drawPath(bellyPath, fill(belly));
      // Reflet sur le dos.
      c.drawOval(Rect.fromCenter(center: p(0.1, -0.08), width: 0.42 * L, height: 0.03 * L), fill(const Color(0x30FFFFFF)));
      c.restore();
      // Fentes branchiales.
      for (var i = 0; i < 5; i++) {
        final x = 0.27 - i * 0.022;
        c.drawPath(
            Path()
              ..moveTo(x * L, -0.045 * L)
              ..quadraticBezierTo((x - 0.012) * L, 0.0, x * L, 0.05 * L),
            line(Color.lerp(back, const Color(0xFF000000), 0.45)!, 0.006));
      }
      // Gueule et dents.
      final mouth = Path()
        ..moveTo(0.45 * L, 0.06 * L)
        ..quadraticBezierTo(0.4 * L, 0.095 * L, 0.33 * L, 0.075 * L);
      c.drawPath(mouth, line(const Color(0xFF3A1A1A), 0.009));
      for (var i = 0; i < 5; i++) {
        final x = 0.44 - i * 0.022;
        final y = 0.068 + 0.012 * sin(i / 4 * pi);
        c.drawPath(
            Path()
              ..moveTo(x * L, y * L)
              ..lineTo((x - 0.007) * L, (y + 0.016) * L)
              ..lineTo((x - 0.014) * L, y * L)
              ..close(),
            fill(const Color(0xFFFFFFFF)));
      }
      // Narine.
      c.drawCircle(p(0.465, -0.01), max(1.0, 0.006 * L), fill(const Color(0xFF263238)));
    }
    // Nageoire pectorale visible.
    final pec = Path()
      ..moveTo(0.2 * L, 0.08 * L)
      ..quadraticBezierTo(0.12 * L, 0.18 * L, 0.03 * L, 0.27 * L)
      ..quadraticBezierTo(0.1 * L, 0.15 * L, 0.08 * L, 0.1 * L)
      ..close();
    c.drawPath(pec, body(0.08, 0.27, back: back, belly: Color.lerp(back, belly, 0.25)));
    eye(p(0.38, -0.035), 0.016);
  }

  // ---------------------------------------------------------------------------
  // Orque : noire et blanche, tête ronde, très grand aileron droit, tache blanche derrière l'œil,
  // ventre blanc qui remonte sur le flanc, selle grise, nageoires larges et arrondies.
  void orca() {
    const black = Color(0xFF15181C), white = Color(0xFFF4F6F8);
    final bk = sil ? dark : black;
    // Caudale (vue un peu de dessus pour qu'on lise bien les deux lobes).
    swing(p(-0.36, 0), 0.05, () {
      final fluke = Path()
        ..moveTo(-0.34 * L, -0.03 * L)
        ..quadraticBezierTo(-0.45 * L, -0.06 * L, -0.55 * L, -0.13 * L)
        ..quadraticBezierTo(-0.52 * L, -0.03 * L, -0.46 * L, 0.0)
        ..quadraticBezierTo(-0.52 * L, 0.03 * L, -0.55 * L, 0.13 * L)
        ..quadraticBezierTo(-0.45 * L, 0.06 * L, -0.34 * L, 0.03 * L)
        ..close();
      c.drawPath(fluke, fill(bk));
    }, vertical: true);
    // Corps.
    final hull = Path()
      ..moveTo(0.5 * L, 0.02 * L)
      ..cubicTo(0.5 * L, -0.07 * L, 0.42 * L, -0.13 * L, 0.28 * L, -0.145 * L)
      ..cubicTo(0.1 * L, -0.16 * L, -0.15 * L, -0.12 * L, -0.36 * L, -0.035 * L)
      ..lineTo(-0.36 * L, 0.035 * L)
      ..cubicTo(-0.15 * L, 0.13 * L, 0.05 * L, 0.17 * L, 0.25 * L, 0.14 * L)
      ..cubicTo(0.4 * L, 0.12 * L, 0.5 * L, 0.09 * L, 0.5 * L, 0.02 * L)
      ..close();
    // Grand aileron dorsal (droit et haut).
    final dorsal = Path()
      ..moveTo(0.1 * L, -0.15 * L)
      ..quadraticBezierTo(0.06 * L, -0.3 * L, 0.02 * L, -0.4 * L)
      ..quadraticBezierTo(-0.02 * L, -0.27 * L, -0.08 * L, -0.135 * L)
      ..close();
    c.drawPath(dorsal, fill(bk));
    c.drawPath(hull, fill(bk));
    if (!sil) {
      c.save();
      c.clipPath(hull);
      // Ventre blanc du menton au ventre, qui remonte en pointe sur le flanc arrière.
      final belly = Path()
        ..moveTo(0.48 * L, 0.06 * L)
        ..cubicTo(0.35 * L, 0.06 * L, 0.2 * L, 0.11 * L, 0.05 * L, 0.11 * L)
        ..cubicTo(-0.05 * L, 0.1 * L, -0.1 * L, 0.04 * L, -0.2 * L, 0.0)
        ..cubicTo(-0.14 * L, 0.08 * L, -0.08 * L, 0.14 * L, 0.0, 0.2 * L)
        ..lineTo(0.5 * L, 0.2 * L)
        ..close();
      c.drawPath(belly, fill(white));
      // Selle grise derrière l'aileron.
      c.drawOval(Rect.fromCenter(center: p(-0.1, -0.12), width: 0.2 * L, height: 0.06 * L), fill(const Color(0xFF6B7480)));
      // Reflet.
      c.drawOval(Rect.fromCenter(center: p(0.15, -0.11), width: 0.35 * L, height: 0.03 * L), fill(const Color(0x26FFFFFF)));
      c.restore();
      // Tache blanche derrière l'œil, la marque de l'orque.
      c.save();
      c.translate(0.27 * L, -0.05 * L);
      c.rotate(-0.12);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 0.13 * L, height: 0.045 * L), fill(white));
      c.restore();
      // Bouche.
      c.drawPath(
          Path()
            ..moveTo(0.49 * L, 0.04 * L)
            ..quadraticBezierTo(0.43 * L, 0.06 * L, 0.36 * L, 0.05 * L),
          line(const Color(0xFF2A2E33), 0.006));
    }
    // Nageoire pectorale large et ronde.
    final pec = Path()
      ..moveTo(0.22 * L, 0.1 * L)
      ..cubicTo(0.2 * L, 0.2 * L, 0.12 * L, 0.26 * L, 0.07 * L, 0.24 * L)
      ..cubicTo(0.06 * L, 0.18 * L, 0.1 * L, 0.13 * L, 0.13 * L, 0.11 * L)
      ..close();
    c.drawPath(pec, fill(bk));
    eye(p(0.36, -0.03), 0.012, iris: const Color(0xFF000000));
  }

  // ---------------------------------------------------------------------------
  // Baleine noire (baleine franche) : énorme tête, bouche en arc, callosités blanches sur la tête,
  // pas d'aileron sur le dos, grandes nageoires en palette, caudale très large.
  void whale() {
    final back = dark, belly = light;
    // Caudale large, battant de haut en bas.
    swing(p(-0.37, 0), 0.04, () {
      final fluke = Path()
        ..moveTo(-0.35 * L, -0.03 * L)
        ..cubicTo(-0.42 * L, -0.06 * L, -0.5 * L, -0.12 * L, -0.56 * L, -0.2 * L)
        ..quadraticBezierTo(-0.54 * L, -0.06 * L, -0.47 * L, 0.0)
        ..quadraticBezierTo(-0.54 * L, 0.06 * L, -0.56 * L, 0.2 * L)
        ..cubicTo(-0.5 * L, 0.12 * L, -0.42 * L, 0.06 * L, -0.35 * L, 0.03 * L)
        ..close();
      c.drawPath(fluke, body(-0.2, 0.2, back: back, belly: Color.lerp(back, belly, 0.3)));
    }, vertical: true);
    // Corps massif : la tête fait presque un tiers de la longueur.
    final hull = Path()
      ..moveTo(0.5 * L, -0.03 * L)
      ..cubicTo(0.48 * L, -0.12 * L, 0.38 * L, -0.16 * L, 0.24 * L, -0.15 * L)
      ..cubicTo(0.05 * L, -0.15 * L, -0.15 * L, -0.11 * L, -0.37 * L, -0.03 * L)
      ..lineTo(-0.37 * L, 0.03 * L)
      ..cubicTo(-0.2 * L, 0.12 * L, 0.0, 0.17 * L, 0.2 * L, 0.17 * L)
      ..cubicTo(0.36 * L, 0.17 * L, 0.48 * L, 0.1 * L, 0.5 * L, -0.03 * L)
      ..close();
    c.drawPath(hull, body(-0.16, 0.17, back: back, belly: back));
    if (!sil) {
      c.save();
      c.clipPath(hull);
      // Plaque claire sous le ventre.
      c.drawOval(Rect.fromCenter(center: p(-0.02, 0.16), width: 0.34 * L, height: 0.09 * L), fill(Color.lerp(back, belly, 0.6)!));
      // Lèvre inférieure : grande bouche en arc, typique de la baleine franche.
      final lip = Path()
        ..moveTo(0.5 * L, -0.02 * L)
        ..cubicTo(0.44 * L, -0.12 * L, 0.3 * L, -0.11 * L, 0.2 * L, 0.02 * L)
        ..cubicTo(0.15 * L, 0.09 * L, 0.12 * L, 0.15 * L, 0.06 * L, 0.2 * L)
        ..lineTo(0.55 * L, 0.2 * L)
        ..close();
      c.drawPath(lip, fill(Color.lerp(back, belly, 0.22)!));
      c.restore();
      // Ligne de la bouche (fanons) bien visible.
      c.drawPath(
          Path()
            ..moveTo(0.5 * L, -0.02 * L)
            ..cubicTo(0.44 * L, -0.12 * L, 0.3 * L, -0.11 * L, 0.2 * L, 0.02 * L),
          line(Color.lerp(back, belly, 0.7)!, 0.007));
      // Callosités blanches sur le dessus de la tête et le menton.
      final callus = fill(const Color(0xFFE8E2D6));
      for (final (x, y, r) in [(0.47, -0.07, 0.016), (0.44, -0.1, 0.012), (0.4, -0.125, 0.014), (0.36, -0.14, 0.01), (0.47, 0.02, 0.012), (0.24, 0.0, 0.01)]) {
        c.drawCircle(p(x, y), r * L, callus);
        c.drawCircle(p(x + 0.008, y + 0.005), r * 0.6 * L, callus);
      }
      // Évent et souffle.
      c.drawOval(Rect.fromCenter(center: p(0.27, -0.152), width: 0.03 * L, height: 0.008 * L), fill(const Color(0xFF0A0F14)));
      // Reflet sur le dos.
      c.drawOval(Rect.fromCenter(center: p(0.05, -0.11), width: 0.4 * L, height: 0.03 * L), fill(const Color(0x22FFFFFF)));
    }
    // Grande nageoire en palette.
    final pec = Path()
      ..moveTo(0.14 * L, 0.1 * L)
      ..cubicTo(0.16 * L, 0.2 * L, 0.1 * L, 0.29 * L, 0.03 * L, 0.29 * L)
      ..cubicTo(0.01 * L, 0.22 * L, 0.04 * L, 0.14 * L, 0.06 * L, 0.11 * L)
      ..close();
    c.drawPath(pec, fill(sil ? dark : Color.lerp(back, const Color(0xFF000000), 0.2)!));
    eye(p(0.2, 0.045), 0.011);
  }

  // ---------------------------------------------------------------------------
  // Léviathan : serpent de mer géant, corps qui ondule, crête de piquants, tête de dragon cornue,
  // ventre et yeux qui luisent.
  void serpent() {
    const n = 40;
    final top = <Offset>[], bottom = <Offset>[], mid = <Offset>[];
    double yAt(double u) => sin(t * 1.4 - u * 8) * 0.085 * (0.3 + 0.7 * u);
    for (var i = 0; i <= n; i++) {
      final u = i / n; // 0 : cou, 1 : bout de la queue.
      final x = 0.26 - u * 0.76;
      final y = yAt(u);
      final dy = (yAt(u + 0.01) - yAt(u - 0.01)) / 0.016;
      final nx = -dy / sqrt(1 + dy * dy), ny = 1 / sqrt(1 + dy * dy);
      final th = 0.1 * (1 - u * 0.85) + 0.008;
      mid.add(p(x, y));
      top.add(p(x - nx * th, y - ny * th));
      bottom.add(p(x + nx * th, y + ny * th));
    }
    // Crête de piquants le long du dos.
    final spines = Path();
    for (var i = 2; i < n - 3; i += 3) {
      final a = top[i], b = top[i + 3];
      final m = mid[i + 1];
      final dir = (top[i + 1] - m);
      final len = dir.distance;
      final out = len == 0 ? Offset.zero : dir / len * (0.075 * L * (1 - i / n * 0.7));
      spines
        ..moveTo(a.dx, a.dy)
        ..lineTo(top[i + 1].dx + out.dx - 0.012 * L, top[i + 1].dy + out.dy)
        ..lineTo(b.dx, b.dy)
        ..close();
    }
    c.drawPath(spines, fill(sil ? dark : const Color(0xFF2F8F86)));
    final hull = Path()..moveTo(top.first.dx, top.first.dy);
    for (final q in top.skip(1)) {
      hull.lineTo(q.dx, q.dy);
    }
    for (final q in bottom.reversed) {
      hull.lineTo(q.dx, q.dy);
    }
    hull.close();
    c.drawPath(hull, body(-0.09, 0.09, back: dark, belly: Color.lerp(dark, light, 0.5)));
    if (!sil) {
      // Écailles du ventre qui luisent.
      final glow = Paint()
        ..color = light
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, max(1.5, 0.006 * L));
      for (var i = 1; i < n - 4; i += 2) {
        final q = Offset.lerp(mid[i], bottom[i], 0.55)!;
        c.drawCircle(q, max(1.2, 0.007 * L * (1 - i / n * 0.6)), glow);
      }
      // Lignes d'écailles sur le dos.
      for (var i = 1; i < n - 2; i += 2) {
        c.drawLine(Offset.lerp(top[i], mid[i], 0.2)!, Offset.lerp(top[i], mid[i], 0.65)!, line(const Color(0x33000000), 0.004));
      }
    }
    // Tête de dragon.
    final neck = mid.first;
    c.save();
    c.translate(neck.dx, neck.dy);
    c.scale(1.35);
    final head = Path()
      ..moveTo(-0.02 * L, -0.07 * L)
      ..cubicTo(0.05 * L, -0.1 * L, 0.12 * L, -0.07 * L, 0.2 * L, -0.03 * L)
      ..lineTo(0.2 * L, 0.0)
      ..lineTo(0.08 * L, 0.01 * L)
      ..lineTo(0.18 * L, 0.03 * L)
      ..cubicTo(0.12 * L, 0.07 * L, 0.04 * L, 0.08 * L, -0.02 * L, 0.07 * L)
      ..close();
    // Cornes.
    final horns = Path()
      ..moveTo(0.02 * L, -0.075 * L)
      ..quadraticBezierTo(-0.04 * L, -0.15 * L, -0.1 * L, -0.15 * L)
      ..quadraticBezierTo(-0.04 * L, -0.11 * L, -0.01 * L, -0.06 * L)
      ..close()
      ..moveTo(0.06 * L, -0.085 * L)
      ..quadraticBezierTo(0.03 * L, -0.15 * L, -0.02 * L, -0.17 * L)
      ..quadraticBezierTo(0.03 * L, -0.12 * L, 0.04 * L, -0.075 * L)
      ..close();
    c.drawPath(horns, fill(sil ? dark : const Color(0xFFCFC3A8)));
    c.drawPath(head, body(-0.1, 0.08, back: dark, belly: Color.lerp(dark, light, 0.45)));
    if (!sil) {
      // Dents.
      for (var i = 0; i < 5; i++) {
        final x = 0.18 - i * 0.022;
        c.drawPath(
            Path()
              ..moveTo(x * L, -0.002 * L)
              ..lineTo((x - 0.006) * L, 0.016 * L)
              ..lineTo((x - 0.012) * L, -0.002 * L)
              ..close(),
            fill(const Color(0xFFFFFFFF)));
      }
      // Barbillons.
      c.drawPath(
          Path()
            ..moveTo(0.19 * L, -0.025 * L)
            ..quadraticBezierTo(0.24 * L, -0.06 * L + sin(t) * 0.01 * L, 0.28 * L, -0.02 * L),
          line(light.withValues(alpha: 0.8), 0.005));
      // Narine et arcade.
      c.drawCircle(p(0.185, -0.04), max(1.0, 0.005 * L), fill(const Color(0xFF000000)));
      c.drawPath(
          Path()
            ..moveTo(0.04 * L, -0.065 * L)
            ..quadraticBezierTo(0.08 * L, -0.08 * L, 0.11 * L, -0.06 * L),
          line(const Color(0x66000000), 0.006));
    }
    eye(p(0.085, -0.05), 0.013, iris: light, glow: true);
    c.restore();
  }

  // ---------------------------------------------------------------------------
  // Kraken : pieuvre géante, gros manteau bombé, yeux énormes, huit bras épais aux ventouses claires
  // qui ondulent devant lui.
  void kraken() {
    final back = dark, belly = light;
    final arm = Paint()..color = sil ? dark : Color.lerp(back, belly, 0.18)!;
    final sucker = fill(sil ? dark : Color.lerp(belly, const Color(0xFFFFFFFF), 0.4)!);
    // Huit bras épais, du plus caché au plus visible : chacun part en éventail et s'enroule au bout.
    for (var k = 0; k < 8; k++) {
      final spread = (k - 3.5) / 3.5; // -1 en haut, 1 en bas
      const seg = 30;
      final upper = <Offset>[], lower = <Offset>[], centers = <Offset>[];
      var x = 0.06, y = 0.0 + spread * 0.03;
      var heading = spread * 0.55;
      final curlDir = spread >= 0 ? -1.0 : 1.0;
      final reach = 0.62 + 0.08 * (1 - spread.abs());
      for (var i = 0; i <= seg; i++) {
        final u = i / seg;
        final w = 0.05 * (1 - u * 0.82);
        final nx = -sin(heading), ny = cos(heading);
        centers.add(p(x, y));
        upper.add(p(x + nx * -w, y + ny * -w));
        lower.add(p(x + nx * w, y + ny * w));
        final step = reach / seg * (1 - u * 0.45);
        heading += sin(t * 1.3 + k * 0.9 - u * 4) * 0.05 + curlDir * pow(u, 4) * 0.42;
        x += cos(heading) * step;
        y += sin(heading) * step;
      }
      final path = Path()..moveTo(upper.first.dx, upper.first.dy);
      for (final q in upper.skip(1)) {
        path.lineTo(q.dx, q.dy);
      }
      for (final q in lower.reversed) {
        path.lineTo(q.dx, q.dy);
      }
      path.close();
      final front = k.isOdd;
      c.drawPath(path, Paint()..color = Color.lerp(arm.color, const Color(0xFF000000), front ? 0.0 : 0.35)!);
      if (!sil) {
        // Ventouses sur le côté qui regarde vers l'intérieur de l'enroulement.
        for (var i = 3; i < seg - 1; i += 2) {
          final q = Offset.lerp(centers[i], curlDir < 0 ? upper[i] : lower[i], 0.5)!;
          c.drawCircle(q, max(0.8, 0.011 * L * (1 - i / seg * 0.8)), sucker);
        }
      }
    }
    // Manteau (la grosse tête), penché vers l'arrière.
    final mantle = Path()
      ..moveTo(0.12 * L, 0.06 * L)
      ..cubicTo(0.16 * L, -0.08 * L, 0.06 * L, -0.2 * L, -0.12 * L, -0.22 * L)
      ..cubicTo(-0.34 * L, -0.24 * L, -0.5 * L, -0.12 * L, -0.48 * L, -0.02 * L)
      ..cubicTo(-0.46 * L, 0.06 * L, -0.3 * L, 0.08 * L, -0.15 * L, 0.06 * L)
      ..cubicTo(-0.05 * L, 0.1 * L, 0.06 * L, 0.11 * L, 0.12 * L, 0.06 * L)
      ..close();
    c.save();
    c.translate(0.0, sin(t * 0.8) * 0.01 * L);
    c.drawPath(mantle, body(-0.24, 0.1, back: back, belly: Color.lerp(back, belly, 0.6)));
    if (!sil) {
      // Taches et reflets du manteau.
      final spot = fill(Color.lerp(back, const Color(0xFF000000), 0.3)!);
      for (final (x, y, r) in [(-0.3, -0.15, 0.025), (-0.2, -0.18, 0.018), (-0.38, -0.06, 0.02), (-0.12, -0.12, 0.015), (-0.25, -0.05, 0.022)]) {
        c.drawCircle(p(x, y), r * L, spot);
      }
      c.drawOval(Rect.fromCenter(center: p(-0.2, -0.17), width: 0.22 * L, height: 0.05 * L), fill(const Color(0x26FFFFFF)));
    }
    // Œil énorme, jaune à pupille fendue.
    if (!sil) {
      final eyeC = p(0.04, -0.03);
      c.drawCircle(eyeC, 0.05 * L, fill(Color.lerp(back, const Color(0xFF000000), 0.4)!));
      c.drawCircle(eyeC, 0.038 * L, Paint()
        ..shader = Gradient.radial(eyeC, 0.038 * L, [const Color(0xFFFFF59D), const Color(0xFFFFB300)]));
      c.drawOval(Rect.fromCenter(center: eyeC, width: 0.05 * L, height: 0.014 * L), fill(const Color(0xFF111111)));
      c.drawCircle(eyeC + Offset(-0.012 * L, -0.014 * L), 0.008 * L, fill(const Color(0xCCFFFFFF)));
      // Paupière lourde.
      c.drawPath(
          Path()
            ..moveTo(eyeC.dx - 0.052 * L, eyeC.dy - 0.005 * L)
            ..quadraticBezierTo(eyeC.dx, eyeC.dy - 0.075 * L, eyeC.dx + 0.052 * L, eyeC.dy - 0.005 * L),
          line(Color.lerp(back, const Color(0xFF000000), 0.5)!, 0.012));
    }
    c.restore();
  }
}
