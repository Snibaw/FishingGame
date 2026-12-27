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
  static const _party = [Color(0xFFFF5A7A), Color(0xFFFFD447), Color(0xFF3FD0C9), Color(0xFFB57BFF), Color(0xFFFFFFFF)];

  static void _paint(Canvas canvas, String skin, List<_Grain> grains, {bool still = false}) {
    if (skin == 'arcEnCiel') return _ribbon(canvas, grains, _rainbow, still);
    // Les grandes traînées : un voile de lumière continu, puis les motifs par-dessus.
    if (_veils[skin] case final veil?) _veil(canvas, grains, veil, still);
    if (skin == 'samourai') _lightning(canvas, grains, still);
    if (skin == 'metamorphose') _helix(canvas, grains, still);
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
          final r = 5 + 3 * g.luck, color = _rainbow[(g.luck * 97).floor() % _rainbow.length];
          _glow(canvas, Offset.zero, r * 0.6, color, fade);
          if (g.luck > 0.75) canvas.drawPath(_star(3.5), _fill(const Color(0xFFFFFFFF), fade));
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
          // Les perles de la double hélice, qui changent de couleur en remontant.
          final turn = g.age * 7, w = 9 * sin(turn);
          final a = _rainbow[(g.age * 4).floor() % _rainbow.length], b = _rainbow[((g.age * 4).floor() + 3) % _rainbow.length];
          for (final (x, c, r) in [(-w, a, 2.6 + cos(turn) * 0.9), (w, b, 2.6 - cos(turn) * 0.9)]) {
            _glow(canvas, Offset(x, 0), r, c, fade);
            canvas.drawCircle(Offset(x, 0), r, _fill(c, fade));
            canvas.drawCircle(Offset(x - r * 0.3, -r * 0.3), r * 0.3, _fill(const Color(0xFFFFFFFF), fade));
          }
          if (g.luck < 0.2) canvas.drawPath(_star(4 + 8 * g.luck), _fill(const Color(0xFFFFFFFF), fade));
        case 'beta':
          canvas.rotate(g.luck * 6 + g.age * (side < 0 ? -3 : 3));
          final ink = const Color(0xFF241014);
          if (g.luck < 0.4) {
            // La mire des essais de choc : un rond en quartiers noirs et blancs.
            final r = 4.5 + 4 * g.luck;
            final dial = Rect.fromCircle(center: Offset.zero, radius: r);
            canvas.drawCircle(Offset.zero, r, _fill(const Color(0xFFFFF8E8), fade));
            canvas.drawArc(dial, 0, pi / 2, true, _fill(ink, fade));
            canvas.drawArc(dial, pi, pi / 2, true, _fill(ink, fade));
            canvas.drawCircle(Offset.zero, r, _stroke(const Color(0xFFFFC928), fade, 1.6));
          } else if (g.luck < 0.75) {
            // Un écrou qui se desserre.
            final r = 3.5 + 2.5 * (g.luck - 0.4) / 0.35;
            final nut = Path()..addPolygon([for (var i = 0; i < 6; i++) Offset(cos(i * pi / 3), sin(i * pi / 3)) * r], true);
            canvas.drawPath(nut, _fill(const Color(0xFFC9CFD6), fade));
            canvas.drawPath(nut, _stroke(ink, fade, 1.1));
            canvas.drawCircle(Offset.zero, r * 0.4, _fill(ink, fade));
          } else {
            // Un bout de ruban de chantier, jaune à rayures noires.
            final tape = Rect.fromCenter(center: Offset.zero, width: 12, height: 5);
            canvas.drawRect(tape, _fill(const Color(0xFFFFC928), fade));
            for (final x in const [-3.0, 1.0]) {
              canvas.drawLine(Offset(x, 2.5), Offset(x + 2.5, -2.5), _stroke(ink, fade, 1.8));
            }
            canvas.drawRect(tape, _stroke(ink, fade, 0.9));
          }
        case 'maudit':
          if (g.luck < 0.22) {
            _soul(canvas, g, side, fade);
          } else {
            // Une flamme verte qui danse, au cœur presque blanc.
            canvas.rotate(sin(g.age * 9 + g.luck * 12) * 0.4);
            final r = (3 + 3 * g.luck) * (1 - 0.45 * k);
            final tongue = Color.lerp(const Color(0xFFB6FF6E), const Color(0xFF0FA968), k)!;
            _glow(canvas, Offset.zero, r, const Color(0xFF20E088), fade * 0.8);
            canvas.drawPath(_flame(r), _fill(tongue, fade));
            canvas.drawPath(_flame(r * 0.48), _fill(const Color(0xFFEFFFE4), fade));
          }
        case 'guerrier':
          if (g.luck < 0.35) {
            // Une plume de cimier qui tournoie.
            canvas.rotate(side * 1.6 + sin(g.age * 5 + g.luck * 20) * 0.6);
            final r = 8 + 9 * g.luck;
            final feather = Path()
              ..moveTo(0, -r)
              ..quadraticBezierTo(r * 0.55, -r * 0.35, r * 0.28, r * 0.15)
              ..lineTo(r * 0.12, r * 0.12)
              ..quadraticBezierTo(r * 0.3, r * 0.45, 0, r * 0.75)
              ..quadraticBezierTo(-r * 0.55, 0, 0, -r);
            canvas.drawPath(feather, _fill(const Color(0xFFD7262B), fade));
            canvas.drawPath(feather, _stroke(const Color(0xFF5E0A0E), fade, 1.1));
            canvas.drawLine(Offset(0, -r * 0.75), Offset(0, r), _stroke(const Color(0xFFFFD36A), fade, 1.2));
          } else {
            // Des braises qui montent du bouclier, et parfois une étincelle d'or.
            final r = (1.6 + 2 * g.luck) * (1 - 0.5 * k);
            final drift = Offset(sin(g.age * 8 + g.luck * 31) * 5 * g.age, 0);
            _glow(canvas, drift, r, const Color(0xFFFF6A1F), fade);
            canvas.drawCircle(drift, r, _fill(Color.lerp(const Color(0xFFFFE08A), const Color(0xFFE8361C), k)!, fade));
            if (g.luck > 0.86) canvas.drawPath(_star(6.5 * (0.7 + 0.3 * sin(g.age * 12))), _fill(const Color(0xFFFFF1B0), fade));
          }
        case 'samourai':
          if (g.luck < 0.45) {
            // Un pétale de cerisier emporté par l'orage, qui se retourne en tombant.
            canvas.rotate(g.luck * 14 + g.age * 3);
            canvas.scale(max(0.3, cos(g.age * 6 + g.luck * 11).abs()), 1);
            final r = 5 + 4 * g.luck;
            final petal = Path()
              ..moveTo(0, r)
              ..cubicTo(-r * 1.1, r * 0.2, -r * 0.75, -r * 1.05, -r * 0.2, -r * 0.8)
              ..lineTo(0, -r * 0.5)
              ..lineTo(r * 0.2, -r * 0.8)
              ..cubicTo(r * 0.75, -r * 1.05, r * 1.1, r * 0.2, 0, r);
            canvas.drawPath(petal, _fill(const Color(0xFFFFB7CF), fade));
            canvas.drawPath(petal, _stroke(const Color(0xFFD45C86), fade, 0.9));
          } else if (g.luck > 0.8) {
            final spark = 2.5 + 4 * (g.luck - 0.8) * sin(g.age * 20).abs() * 5;
            _glow(canvas, Offset.zero, spark * 0.5, const Color(0xFF4FA8FF), fade);
            canvas.drawPath(_star(spark), _fill(const Color(0xFFE6F6FF), fade));
          }
        case 'glace':
          if (g.luck < 0.35) {
            // Un éclat de cristal taillé.
            canvas.rotate(side * 1.4 + g.age * 2);
            final r = 6 + 8 * g.luck;
            final shard = Path()
              ..moveTo(0, -r)
              ..lineTo(r * 0.42, -r * 0.35)
              ..lineTo(r * 0.3, r * 0.5)
              ..lineTo(0, r)
              ..lineTo(-r * 0.3, r * 0.5)
              ..lineTo(-r * 0.42, -r * 0.35)
              ..close();
            _glow(canvas, Offset.zero, r * 0.45, const Color(0xFF86D8FF), fade);
            canvas.drawPath(shard, _fill(const Color(0xFFA9E2FF), fade * 0.95));
            canvas.drawLine(Offset(0, -r), Offset(0, r), _stroke(const Color(0xFFFFFFFF), fade, 1.1));
            canvas.drawPath(shard, _stroke(const Color(0xFF2F6FA8), fade, 1.1));
          } else if (g.luck < 0.65) {
            // Un flocon à six branches.
            canvas.rotate(g.luck * 9 + g.age * 1.5);
            final r = 4 + 6 * (g.luck - 0.35);
            final line = _stroke(const Color(0xFFF4FCFF), fade, 1.2);
            for (var i = 0; i < 6; i++) {
              canvas.rotate(pi / 3);
              canvas.drawLine(Offset.zero, Offset(r, 0), line);
              canvas.drawLine(Offset(r * 0.55, 0), Offset(r * 0.85, -r * 0.3), line);
              canvas.drawLine(Offset(r * 0.55, 0), Offset(r * 0.85, r * 0.3), line);
            }
          } else {
            final twinkle = max(0.0, sin(g.age * 8 + g.luck * 40));
            canvas.drawPath(_star(2 + 5 * twinkle), _fill(const Color(0xFFFFFFFF), fade));
          }
        case 'souverain':
          final r = 4.5 + 2.5 * g.luck, edge = _stroke(const Color(0xFF7A4B00), fade, 1.1);
          if (g.luck < 0.3) {
            // Une couronne, avec son rubis.
            canvas.rotate(side * 1.1);
            final crown = Path()
              ..moveTo(-r, r * 0.6)
              ..lineTo(-r * 1.15, -r * 0.7)
              ..lineTo(-r * 0.45, -r * 0.05)
              ..lineTo(0, -r)
              ..lineTo(r * 0.45, -r * 0.05)
              ..lineTo(r * 1.15, -r * 0.7)
              ..lineTo(r, r * 0.6)
              ..close();
            _glow(canvas, Offset.zero, r, const Color(0xFFFFC928), fade);
            canvas.drawPath(crown, _fill(const Color(0xFFFFCE45), fade));
            canvas.drawPath(crown, edge);
            canvas.drawCircle(Offset(0, r * 0.15), r * 0.22, _fill(const Color(0xFFD7262B), fade));
          } else if (g.luck < 0.55) {
            canvas.drawCircle(Offset.zero, r * 0.6, _fill(const Color(0xFFFFF6E6), fade));
            canvas.drawCircle(Offset.zero, r * 0.6, edge);
            canvas.drawCircle(Offset(-r * 0.18, -r * 0.18), r * 0.18, _fill(const Color(0xFFFFFFFF), fade));
          } else {
            final twinkle = 0.65 + 0.45 * sin(g.age * 9 + g.luck * 40);
            canvas.drawPath(_star(r * 1.25 * twinkle), _fill(const Color(0xFFFFF1B0), fade));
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

  /// Le voile de chaque grande traînée, du halo large au cœur fin : (demi-largeur à la naissance, couleur).
  static const _veils = <String, List<(double, Color)>>{
    'maudit': [(13, Color(0x2620FF9A)), (7, Color(0x7317C96B)), (2, Color(0xE0DDFFEA))],
    'guerrier': [(12, Color(0x26FF5A1F)), (6, Color(0x99B3141A)), (2, Color(0xE6FFC24A))],
    'samourai': [(13, Color(0x26309BFF)), (6, Color(0x801C3FA8))],
    'glace': [(14, Color(0x2686D8FF)), (7, Color(0x66A9E6FF)), (2, Color(0xE6FFFFFF))],
    'souverain': [(14, Color(0x2EFFC928)), (9, Color(0xB31E3A8A)), (5.5, Color(0xF0E8A92C)), (1.8, Color(0xFFFFF6D0))],
    'mille': [(12, Color(0x1FFFFFFF)), (6, Color(0x403FA9F5))],
    'metamorphose': [(12, Color(0x1FA56BFF))],
  };

  /// Où un grain du voile se trouve : il monte et ondule.
  static Offset _drift(_Grain g, bool still) => g.from + Offset(sin(g.age * 6) * 3 * g.age, still ? 0 : -48 * g.age);

  /// Deux grains voisins que le voile peut relier (ni départ différé, ni sortie de l'eau).
  static bool _joined(_Grain a, _Grain b, bool still) =>
      (a.from - b.from).distance <= 160 && (still || (_drift(a, still).dy >= 0 && _drift(b, still).dy >= 0));

  static void _veil(Canvas canvas, List<_Grain> grains, List<(double, Color)> layers, bool still) {
    for (final (half, color) in layers) {
      for (var i = 1; i < grains.length; i++) {
        final a = grains[i - 1], b = grains[i];
        if (!_joined(a, b, still)) continue;
        final left = 1 - a.age / _life; // Le voile s'affine et s'efface vers sa queue.
        canvas.drawLine(_drift(a, still), _drift(b, still), _stroke(color, color.a * left, 2 * half * left, cap: StrokeCap.butt));
      }
    }
  }

  /// La foudre du samouraï : une ligne brisée qui change de forme douze fois par seconde.
  static void _lightning(Canvas canvas, List<_Grain> grains, bool still) {
    Offset at(_Grain g) => _drift(g, still) + Offset(sin(g.luck * 91 + (g.age * 12).floor() * 7.3) * 9, 0);
    for (var i = 1; i < grains.length; i++) {
      final a = grains[i - 1], b = grains[i];
      if (!_joined(a, b, still)) continue;
      final fade = 1 - a.age / _life;
      canvas.drawLine(at(a), at(b), _stroke(const Color(0xFF4FA8FF), fade * 0.55, 6));
      canvas.drawLine(at(a), at(b), _stroke(const Color(0xFFF6FBFF), fade, 1.6));
    }
  }

  /// La métamorphose : deux brins de couleur qui s'enroulent.
  static void _helix(Canvas canvas, List<_Grain> grains, bool still) {
    for (var i = 1; i < grains.length; i++) {
      final a = grains[i - 1], b = grains[i];
      if (!_joined(a, b, still)) continue;
      final fade = 1 - a.age / _life, color = (a.age * 4).floor();
      for (final (side, shift) in const [(-1.0, 0), (1.0, 3)]) {
        Offset at(_Grain g) => _drift(g, still) + Offset(side * 11 * sin(g.age * 7), 0);
        canvas.drawLine(at(a), at(b), _stroke(_rainbow[(color + shift) % _rainbow.length], fade * 0.85, 1 + 2.5 * fade));
      }
    }
  }

  /// Une âme de poisson : pâle, l'œil creux, la queue qui s'effiloche.
  static void _soul(Canvas canvas, _Grain g, double side, double fade) {
    if (side < -0.56) canvas.scale(-1, 1);
    canvas.rotate(sin(g.age * 8 + g.luck * 30) * 0.3);
    const r = 9.0;
    _glow(canvas, Offset.zero, r * 0.8, const Color(0xFF39FFA8), fade);
    final body = Path()
      ..moveTo(r, 0)
      ..quadraticBezierTo(r * 0.1, -r * 0.8, -r * 0.6, -r * 0.1)
      ..lineTo(-r * 1.5, -r * 0.6)
      ..quadraticBezierTo(-r * 1.1, 0, -r * 1.6, r * 0.55)
      ..lineTo(-r * 0.6, r * 0.12)
      ..quadraticBezierTo(r * 0.1, r * 0.8, r, 0);
    canvas.drawPath(body, _fill(const Color(0xFFD6FFEA), fade * 0.85));
    canvas.drawPath(body, _stroke(const Color(0xFF0E7A50), fade * 0.9, 1));
    canvas.drawCircle(const Offset(r * 0.45, -r * 0.1), r * 0.18, _fill(const Color(0xFF063D28), fade));
  }

  /// La pointe en haut.
  static Path _flame(double r) => Path()
    ..moveTo(0, -r * 2.2)
    ..quadraticBezierTo(r * 0.2, -r, r * 0.95, -r * 0.1)
    ..quadraticBezierTo(r * 1.2, r, 0, r)
    ..quadraticBezierTo(-r * 1.2, r, -r * 0.95, -r * 0.1)
    ..quadraticBezierTo(-r * 0.6, -r * 0.7, 0, -r * 2.2);

  /// Un halo sans flou (un flou coûte trop cher sur le web) : deux disques pâles.
  static void _glow(Canvas canvas, Offset at, double r, Color color, double fade) {
    canvas.drawCircle(at, r * 2.3, _fill(color, fade * 0.14));
    canvas.drawCircle(at, r * 1.5, _fill(color, fade * 0.24));
  }

  /// Un ruban continu : des fils côte à côte qui ondulent et s'effacent (l'arc-en-ciel).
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
