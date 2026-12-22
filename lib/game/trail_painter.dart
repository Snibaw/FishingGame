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
    if (!emit || trailSkinName == 'classique' || _wait < _minWait) return;
    if ((hook - _last).distance < _step && _wait < _maxWait) return;
    _wait = 0;
    _last = hook;
    _grains.add(_Grain(hook + const Offset(3, -14), _rng.nextDouble()));
  }

  void paint(Canvas canvas) => _paint(canvas, trailSkinName, _grains);

  /// Aperçu immobile pour le menu : la traînée d'un hameçon qui descend tout droit et se trouve en [hook].
  static void preview(Canvas canvas, String skin, Offset hook, {double height = 60}) {
    const n = 13;
    final rng = Random(4);
    _paint(canvas, skin, [
      for (var i = n - 1; i >= 0; i--) _Grain(hook + Offset(sin(i * 0.5) * 3, -14 - height * i / n), rng.nextDouble(), _life * 0.8 * i / n),
    ], still: true);
  }

  static const _rainbow = [Color(0xFFFF5A5F), Color(0xFFFFA53C), Color(0xFFFFE14D), Color(0xFF4CD97B), Color(0xFF3FA9F5), Color(0xFFA56BFF)];
  static const _party = [Color(0xFFFF5A7A), Color(0xFFFFD447), Color(0xFF3FD0C9), Color(0xFFB57BFF), Color(0xFFFFFFFF)];

  static void _paint(Canvas canvas, String skin, List<_Grain> grains, {bool still = false}) {
    if (skin == 'arcEnCiel') return _ribbon(canvas, grains, still);
    for (final g in grains) {
      final k = g.age / _life, fade = 1 - k * k, side = g.luck * 2 - 1;
      // Tout remonte un peu, pour que la traînée reste longue même au frein ; les braises filent, les pièces traînent.
      final rise = still ? 0.0 : switch (skin) { 'braises' => -62.0, 'pieces' => -36.0, _ => -48.0 };
      final p = g.from + Offset(side * (5 + 13 * k) + sin(g.age * 5 + g.luck * 9) * 2, rise * g.age);
      if (p.dy < 0 && !still) continue; // Rien au-dessus de l'eau.
      canvas.save();
      canvas.translate(p.dx, p.dy);
      if (!still) canvas.scale(1.25);
      switch (skin) {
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

  /// L'arc-en-ciel est un ruban continu : six fils côte à côte qui ondulent et s'effacent.
  static void _ribbon(Canvas canvas, List<_Grain> grains, bool still) {
    for (var i = 1; i < grains.length; i++) {
      final a = grains[i - 1], b = grains[i];
      if ((a.from - b.from).distance > 160 || a.from.dy < 0 || b.from.dy < 0) continue; // Départ différé, sortie de l'eau.
      final k = a.age / _life, fade = 1 - k * k;
      for (var c = 0; c < _rainbow.length; c++) {
        Offset at(_Grain g) => g.from + Offset((c - 2.5) * 2.4 + sin(g.age * 6) * 3 * g.age, still ? 0 : -48 * g.age);
        canvas.drawLine(at(a), at(b), _stroke(_rainbow[c], fade * 0.9, 2.6, cap: StrokeCap.butt));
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
