import 'dart:math';
import 'dart:ui';

import 'flag_painter.dart';

/// Traînée portée (nom de TrailSkin). « classique » : les bulles habituelles de l'hameçon, dessinées par la plongée.
String trailSkinName = 'classique';

/// Un grain de la traînée : là où il est né, son âge en secondes et un tirage de 0 à 1 qui le rend unique.
class _Grain {
  _Grain(this.from, this.luck, [this.age = 0]);
  final Offset from;
  final double luck;
  double age;
}

/// Ce que l'hameçon laisse derrière lui. Purement décoratif : son hasard est à part, pour ne pas changer la plongée.
class HookTrail {
  /// Sans [skin], la traînée portée par le joueur ; en coop, celle de chacun.
  HookTrail([this.skin]);
  final String? skin;
  String get _skin => skin ?? trailSkinName;

  static const _life = 2.0;

  /// Un grain tous les 14 points parcourus, sans jamais dépasser 20 par seconde.
  static const _step = 14.0, _minWait = 0.05, _maxWait = 0.12;

  final _rng = Random();
  final List<_Grain> _grains = [];
  double _wait = 0;
  Offset _last = Offset.zero;

  /// [hook] : le point qui touche les poissons. Sans [emit], la traînée finit de s'effacer.
  void update(double dt, Offset hook, {required bool emit}) {
    for (final g in _grains) {
      g.age += dt;
    }
    _grains.removeWhere((g) => g.age >= _life);
    _wait += dt;
    // Les bulles de la plongée sont dessinées à part ; en coop, c'est ici.
    if (!emit || _skin == 'aucune' || (skin == null && _skin == 'classique') || _wait < _minWait) return;
    if ((hook - _last).distance < _step && _wait < _maxWait) return;
    _wait = 0;
    _last = hook;
    _grains.add(_Grain(hook + const Offset(3, -14), _rng.nextDouble()));
  }

  void paint(Canvas canvas) => _paint(canvas, _skin, _grains);

  /// Aperçu immobile pour le menu : la traînée d'un hameçon qui descend tout droit et se trouve en [hook].
  static void preview(Canvas canvas, String skin, Offset hook, {double height = 60}) {
    const n = 13;
    final rng = Random(4);
    _paint(canvas, skin, [
      for (var i = n - 1; i >= 0; i--) _Grain(hook + Offset(sin(i * 0.5) * 3, -14 - height * i / n), rng.nextDouble(), _life * 0.8 * i / n),
    ], still: true);
  }

  static const _rainbow = [Color(0xFFFF5A5F), Color(0xFFFFA53C), Color(0xFFFFE14D), Color(0xFF4CD97B), Color(0xFF3FA9F5), Color(0xFFA56BFF)];
  static const _royal = [Color(0xFF1E3A8A), Color(0xFFE8A92C), Color(0xFFFFE9A8), Color(0xFFE8A92C), Color(0xFF1E3A8A)];
  static const _party = [Color(0xFFFF5A7A), Color(0xFFFFD447), Color(0xFF3FD0C9), Color(0xFFB57BFF), Color(0xFFFFFFFF)];

  static void _paint(Canvas canvas, String skin, List<_Grain> grains, {bool still = false}) {
    if (skin == 'arcEnCiel') return _ribbon(canvas, grains, _rainbow, still);
    // Le sillage royal : un ruban d'or, puis des couronnes et des perles par-dessus.
    if (skin == 'souverain') _ribbon(canvas, grains, _royal, still);
    for (final g in grains) {
      final k = g.age / _life, fade = 1 - k * k, side = g.luck * 2 - 1;
      // Tout remonte un peu, pour que la traînée reste longue même au frein ; les braises filent, les pièces traînent.
      final rise = still ? 0.0 : switch (skin) { 'braises' => -62.0, 'pieces' => -36.0, 'savon' => -58.0, 'meduses' => -34.0, _ => -48.0 };
      final p = g.from + Offset(side * (5 + 13 * k) + sin(g.age * 5 + g.luck * 9) * 2, rise * g.age);
      if (p.dy < 0 && !still) continue; // Rien au-dessus de l'eau.
      canvas.save();
      canvas.translate(p.dx, p.dy);
      if (!still) canvas.scale(1.25);
      switch (skin) {
        case 'classique':
          canvas.drawCircle(Offset.zero, 2 + 2.2 * g.luck, _stroke(const Color(0xFFFFFFFF), fade * 0.8, 1.2));
        case 'equipage':
          // De petits fanions aux couleurs de l'équipage, qui battent en remontant.
          final (a, b) = crewColors;
          canvas.rotate(side * 0.5 + sin(g.age * 6 + g.luck * 9) * 0.35);
          final w = 7.0 + 4 * g.luck;
          canvas.drawPath(
              Path()
                ..moveTo(-w / 2, -w * 0.42)
                ..lineTo(w / 2, 0)
                ..lineTo(-w / 2, w * 0.42)
                ..close(),
              _fill(g.luck < 0.5 ? a : b, fade));
          canvas.drawLine(Offset(-w / 2, -w * 0.5), Offset(-w / 2, w * 0.6), _stroke(const Color(0xFFFFFFFF), fade, 1.1));
        case 'flocons':
          canvas.rotate(g.luck * 6 + g.age);
          final r = 3.5 + 2.5 * g.luck;
          final line = _stroke(const Color(0xFFEAF8FF), fade, 1.3);
          for (var i = 0; i < 3; i++) {
            canvas.rotate(pi / 3);
            canvas.drawLine(Offset(-r, 0), Offset(r, 0), line);
          }
        case 'braises':
          final r = (2.2 + 1.8 * g.luck) * (1 - 0.5 * k);
          final hot = Color.lerp(const Color(0xFFFFD75A), const Color(0xFFE8361C), k)!;
          canvas.drawCircle(Offset.zero, r * 2.3, _fill(const Color(0xFFFF6A1F), fade * 0.3));
          canvas.drawCircle(Offset.zero, r, _fill(hot, fade));
        case 'etoiles':
          canvas.rotate(side * 0.5);
          final r = (4 + 3 * g.luck) * (0.75 + 0.25 * sin(g.age * 9 + g.luck * 6));
          canvas.drawPath(_star(r), _fill(g.luck < 0.65 ? const Color(0xFFFFE07A) : const Color(0xFFC9A6FF), fade));
        case 'pieces':
          final wide = 4.2 * max(0.25, cos(g.age * 7 + g.luck * 6).abs());
          final coin = Rect.fromCenter(center: Offset.zero, width: wide * 2, height: 8.4);
          canvas.drawOval(coin, _fill(const Color(0xFFFFC928), fade));
          canvas.drawOval(coin, _stroke(const Color(0xFF9A5B00), fade, 1.2));
        case 'confettis':
          canvas.rotate(g.luck * 6 + g.age * 4);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 6, height: 3.4), _fill(_party[(g.luck * 97).floor() % _party.length], fade));
        case 'plancton':
          final r = 1.6 + 1.8 * g.luck, glow = 0.7 + 0.3 * sin(g.age * 8 + g.luck * 6);
          canvas.drawCircle(Offset.zero, r * 2.8, _fill(const Color(0xFF1FE5D2), fade * 0.28 * glow));
          canvas.drawCircle(Offset.zero, r, _fill(const Color(0xFFB8FFF4), fade * glow));
        case 'coeurs':
          canvas.rotate(side * 0.4);
          final r = 4 + 2.5 * g.luck;
          final heart = Path()
            ..moveTo(0, r)
            ..cubicTo(-r * 1.6, -r * 0.1, -r * 0.8, -r * 1.3, 0, -r * 0.35)
            ..cubicTo(r * 0.8, -r * 1.3, r * 1.6, -r * 0.1, 0, r);
          canvas.drawPath(heart, _fill(g.luck < 0.6 ? const Color(0xFFFF5A7A) : const Color(0xFFFF9EC4), fade));
          canvas.drawPath(heart, _stroke(const Color(0xFF8A1F3D), fade, 1.1));
        case 'notes':
          canvas.rotate(sin(g.age * 5 + g.luck * 9) * 0.35);
          final ink = g.luck < 0.5 ? const Color(0xFFFFF3B0) : const Color(0xFFB8E8FF);
          canvas.drawOval(Rect.fromCenter(center: const Offset(-2, 4), width: 6.4, height: 4.8), _fill(ink, fade));
          canvas.drawLine(const Offset(1, 4), const Offset(1, -7), _stroke(ink, fade, 1.5));
          canvas.drawLine(const Offset(1, -7), const Offset(5.5, -3.5), _stroke(ink, fade, 2));
        case 'savon':
          final r = 3 + 5 * g.luck;
          final hue = _rainbow[(g.luck * 97).floor() % _rainbow.length];
          canvas.drawCircle(Offset.zero, r, _fill(hue, fade * 0.22));
          canvas.drawCircle(Offset.zero, r, _stroke(hue, fade * 0.9, 1.2));
          canvas.drawCircle(Offset(-r * 0.35, -r * 0.35), r * 0.2, _fill(const Color(0xFFFFFFFF), fade));
        case 'meduses':
          // La cloche se gonfle et se referme, les filaments suivent.
          final r = 3.5 + 2.5 * g.luck, pulse = 1 + 0.18 * sin(g.age * 9 + g.luck * 9);
          final body = g.luck < 0.5 ? const Color(0xFFFF9EE5) : const Color(0xFFC3A6FF);
          canvas.drawArc(Rect.fromCenter(center: Offset.zero, width: r * 2 * pulse, height: r * 2 / pulse), pi, pi, true, _fill(body, fade));
          for (var i = -1; i <= 1; i++) {
            canvas.drawLine(Offset(i * r * 0.5, 0), Offset(i * r * 0.5 + sin(g.age * 7 + i) * 2, r * 1.4), _stroke(body, fade * 0.8, 1));
          }
        case 'lauriers':
          canvas.rotate(side * 1.2 + sin(g.age * 4 + g.luck * 9) * 0.5);
          final r = 5 + 2.5 * g.luck;
          final leaf = Path()
            ..moveTo(0, -r)
            ..quadraticBezierTo(r * 0.75, 0, 0, r)
            ..quadraticBezierTo(-r * 0.75, 0, 0, -r);
          canvas.drawPath(leaf, _fill(g.luck < 0.7 ? const Color(0xFFFFCE45) : const Color(0xFF7FC65A), fade));
          canvas.drawPath(leaf, _stroke(const Color(0xFF7A4B00), fade, 1));
        case 'mille':
          // Des poissons miniatures de toutes les couleurs, qui frétillent derrière l'hameçon.
          final r = 4 + 2.5 * g.luck, color = _rainbow[(g.luck * 97).floor() % _rainbow.length];
          if (side < 0) canvas.scale(-1, 1);
          canvas.rotate(sin(g.age * 10 + g.luck * 9) * 0.25);
          final fish = Path()
            ..moveTo(r, 0)
            ..quadraticBezierTo(0, -r * 0.85, -r * 0.6, 0)
            ..lineTo(-r * 1.3, -r * 0.55)
            ..lineTo(-r * 1.3, r * 0.55)
            ..lineTo(-r * 0.6, 0)
            ..quadraticBezierTo(0, r * 0.85, r, 0);
          canvas.drawPath(fish, _fill(color, fade));
          canvas.drawPath(fish, _stroke(const Color(0xFF12314A), fade, 1));
          canvas.drawCircle(Offset(r * 0.45, -r * 0.12), r * 0.14, _fill(const Color(0xFF12314A), fade));
        case 'metamorphose':
          // Une double hélice dont les perles changent de couleur en remontant.
          final turn = g.age * 7 + g.luck * 2, w = 7 * sin(turn);
          final a = _rainbow[(g.age * 4).floor() % _rainbow.length], b = _rainbow[((g.age * 4).floor() + 3) % _rainbow.length];
          canvas.drawLine(Offset(-w, 0), Offset(w, 0), _stroke(const Color(0xFFFFFFFF), fade * 0.6, 1));
          canvas.drawCircle(Offset(-w, 0), 2.6 + cos(turn) * 0.8, _fill(a, fade));
          canvas.drawCircle(Offset(w, 0), 2.6 - cos(turn) * 0.8, _fill(b, fade));
        case 'souverain':
          final r = 4 + 2 * g.luck, edge = _stroke(const Color(0xFF7A4B00), fade, 1);
          if (g.luck < 0.45) {
            canvas.rotate(side * 0.35);
            final crown = Path()
              ..moveTo(-r, r * 0.6)
              ..lineTo(-r * 1.15, -r * 0.7)
              ..lineTo(-r * 0.45, -r * 0.05)
              ..lineTo(0, -r)
              ..lineTo(r * 0.45, -r * 0.05)
              ..lineTo(r * 1.15, -r * 0.7)
              ..lineTo(r, r * 0.6)
              ..close();
            canvas.drawPath(crown, _fill(const Color(0xFFFFCE45), fade));
            canvas.drawPath(crown, edge);
          } else if (g.luck < 0.7) {
            canvas.drawCircle(Offset.zero, r * 0.65, _fill(const Color(0xFFFFF6E6), fade));
            canvas.drawCircle(Offset.zero, r * 0.65, edge);
          } else {
            canvas.drawPath(_star(r * (0.8 + 0.35 * sin(g.age * 9 + g.luck * 9))), _fill(const Color(0xFFFFF1B0), fade));
          }
        case 'eclairs':
          canvas.rotate(side * 0.9);
          final bolt = Path()
            ..moveTo(1.5, -8)
            ..lineTo(-3, 0.5)
            ..lineTo(1.5, -0.5)
            ..lineTo(-1.5, 8);
          canvas.drawPath(bolt, _stroke(const Color(0xFF4FA8FF), fade * 0.55, 4));
          canvas.drawPath(bolt, _stroke(const Color(0xFFF6FBFF), fade, 1.5));
      }
      canvas.restore();
    }
  }

  /// Un ruban continu : des fils côte à côte qui ondulent et s'effacent (l'arc-en-ciel, et l'or du sillage royal).
  static void _ribbon(Canvas canvas, List<_Grain> grains, List<Color> colors, bool still) {
    for (var i = 1; i < grains.length; i++) {
      final a = grains[i - 1], b = grains[i];
      if ((a.from - b.from).distance > 160 || a.from.dy < 0 || b.from.dy < 0) continue; // Départ différé, sortie de l'eau.
      final k = a.age / _life, fade = 1 - k * k;
      for (var c = 0; c < colors.length; c++) {
        Offset at(_Grain g) => g.from + Offset((c - (colors.length - 1) / 2) * 2.4 + sin(g.age * 6) * 3 * g.age, still ? 0 : -48 * g.age);
        canvas.drawLine(at(a), at(b), _stroke(colors[c], fade * 0.9, 2.6, cap: StrokeCap.butt));
      }
    }
  }

  static Paint _fill(Color c, double a) => Paint()..color = c.withValues(alpha: a.clamp(0.0, 1.0));
  static Paint _stroke(Color c, double a, double width, {StrokeCap cap = StrokeCap.round}) => _fill(c, a)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = cap
    ..strokeJoin = StrokeJoin.round;

  static Path _star(double r) {
    final path = Path()..moveTo(0, -r);
    for (var i = 1; i < 8; i++) {
      final d = i.isEven ? r : r * 0.36, a = i * pi / 4;
      path.lineTo(sin(a) * d, -cos(a) * d);
    }
    return path..close();
  }
}
