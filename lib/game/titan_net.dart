part of 'dive_game.dart';

/// Le Filet titan (carte mythique) : un filet immense monte du fond, se referme sur l'écran et remonte tous les
/// poissons. Dessiné ici en attendant ses images : [_drawTitanNet] et [_drawNetBag] sont les deux seuls dessins.

const titanNetId = 'filet_titan';

/// Instants de l'animation, en secondes : le filet monte, se referme, se serre, puis le ferrage commence.
const _netRise = 0.8, _netClose = 1.55, _netEnd = 2.3;

/// Au-delà, les poissons du sac ne sont plus dessinés (ils comptent tous).
const _netShown = 18;

/// Place du poisson [i] sur [n] dans un sac rond de rayon [r] : bien répartis, sans hasard.
Offset _netSpot(int i, int n, double r) {
  final d = sqrt((i + 0.5) / n) * r, a = i * 2.39996;
  return Offset(cos(a) * d, sin(a) * d * 0.8);
}

extension TitanNet on DiveGame {
  bool _inNet(SwimmingFish f) => _netPrey.any((p) => identical(p.$1, f));

  // Chez un spectateur, la liste n'est pas connue : une taille moyenne.
  double get _netRadius => _netPrey.isEmpty ? 90 : min(size.x * 0.36, 34 + 13 * sqrt(_netPrey.length));

  /// Lance le filet sur tout ce qui est à l'écran ; faux s'il n'y a rien à prendre. [gold] : bonus d'or en %.
  bool _castNet(double gold) {
    final prey = [
      for (final f in fishes)
        if (!f.s.boss &&
            !f.mount &&
            !(f.swarm?.school ?? false) &&
            !caughtFish.contains(f) &&
            f.x > -f.len * 0.3 &&
            f.x < size.x + f.len * 0.3 &&
            f.y > camY - 20 &&
            f.y < camY + size.y + 20)
          (f, Offset(f.x, f.y)),
    ];
    if (prey.isEmpty) return false;
    _netPrey
      ..clear()
      ..addAll(prey);
    _netGoldMult = 1 + gold / 100;
    _netT = 0;
    _showBanner(tr('FILET TITAN !', 'TITAN NET!'), _netEnd, const Color(0xFFFFD166));
    Feel.play(Sfx.legendaire);
    Feel.play(Sfx.plouf);
    Feel.heavy();
    return true;
  }

  void _updateNet(double dt) {
    final before = _netT;
    _netT += dt;
    bool passed(double at) => before < at && _netT >= at;
    // La vibration monte avec le filet, de plus en plus serrée.
    if (passed(0.25) || passed(0.5) || passed(1.0) || passed(1.15) || passed(1.3)) Feel.medium();
    if (passed(_netRise)) {
      Feel.play(Sfx.rebond);
      Feel.heavy();
    }
    if (passed(_netClose)) {
      Feel.play(Sfx.coffre);
      Feel.heavy();
      flash = 0.6;
    }
    // Une fois le filet passé sur eux, les poissons sont ramenés vers l'hameçon.
    final k = Curves.easeInOutCubic.transform(((_netT - _netRise * 0.7) / (_netClose - _netRise * 0.7)).clamp(0.0, 1.0));
    final r = _netRadius;
    for (final (i, (f, from)) in _netPrey.indexed) {
      final to = Offset(hookX, hookY + r) + _netSpot(i, _netPrey.length, r * 0.85);
      f.x = from.dx + (to.dx - from.dx) * k;
      f.y = from.dy + (to.dy - from.dy) * k;
      f.wobble += dt * (6 + 14 * k);
    }
    if (_netT >= _netEnd) _haulNet();
  }

  /// Tout ce que le filet a pris passe sur la ligne, puis on ferre le plus coriace.
  void _haulNet() {
    _netT = -1;
    _netBag = true;
    for (final (f, from) in _netPrey) {
      // Sa valeur se compte là où il nageait, pas au fond du sac.
      f.x = from.dx;
      f.y = from.dy;
      _take(f, quiet: true);
    }
    _netPrey.clear();
    for (final f in caughtFish) {
      f.netGold = _netGoldMult;
    }
    hookCooldown = 0.8;
    bumpTimer = 0.8;
    // Encore un filet en réserve : la prise reste pendue et la descente continue. Le ferrage viendra après le dernier,
    // ou quand l'air manquera.
    if (timeLeft > 1 && slots.any((s) => s.id == titanNetId && s.uses > 0)) {
      _showBanner(tr('${caughtFish.length} dans le filet ! Encore un filet', '${caughtFish.length} in the net! One more net'), 2.4, const Color(0xFFFFD166));
      return;
    }
    _startFinalReel();
    _showBanner(tr('${caughtFish.length} dans le filet ! Ferre le plus coriace', '${caughtFish.length} in the net! Reel in the toughest one'), 2.4, const Color(0xFFFFD166));
  }

  /// Un sac de filet : une bouche de [left] à [right], profond de [depth], large de [foot] au fond et ventru de
  /// [belly]. [point] donne la place d'une maille (u en travers, v en profondeur, de 0 à 1).
  void _drawMesh(Canvas canvas, Offset left, Offset right,
      {required double depth, required double foot, double belly = 0, double cells = 12, double alpha = 1, double thick = 1}) {
    final mid = (left.dx + right.dx) / 2;
    Offset point(double u, double v) {
      final top = Offset.lerp(left, right, u)!;
      final bottom = mid + (u - 0.5) * foot;
      return Offset(
        top.dx + (bottom - top.dx) * v + sin(pi * v) * belly * (u - 0.5) * 2 + sin(clock * 7 + v * 5 + u * 9) * 2 * v,
        top.dy + depth * v * (0.45 + 0.55 * sin(pi * u)),
      );
    }

    // Des fils en biais, dans les deux sens : les mailles en losange d'un vrai filet.
    final mesh = Path();
    for (var k = -6; k <= cells + 6; k++) {
      for (final way in const [1.0, -1.0]) {
        var pen = false;
        for (var j = 0; j <= 10; j++) {
          final v = j / 10, u = k / cells + way * v * 0.45;
          if (u < 0 || u > 1) {
            pen = false;
            continue;
          }
          final p = point(u, v);
          pen ? mesh.lineTo(p.dx, p.dy) : mesh.moveTo(p.dx, p.dy);
          pen = true;
        }
      }
    }
    // La bordure du sac.
    for (final u in const [0.0, 1.0]) {
      mesh.moveTo(point(u, 0).dx, point(u, 0).dy);
      for (var j = 1; j <= 10; j++) {
        mesh.lineTo(point(u, j / 10).dx, point(u, j / 10).dy);
      }
    }
    mesh.moveTo(point(0, 1).dx, point(0, 1).dy);
    for (var j = 1; j <= 16; j++) {
      mesh.lineTo(point(j / 16, 1).dx, point(j / 16, 1).dy);
    }
    Paint line(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * thick
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: color.a * alpha);
    canvas.drawPath(mesh, line(const Color(0x55FF5252), 7));
    canvas.drawPath(mesh, line(const Color(0xF2FFD166), 2));

    // La grosse corde de la bouche, avec ses flotteurs.
    final rope = Path()..moveTo(left.dx, left.dy);
    for (var j = 1; j <= 16; j++) {
      rope.lineTo(point(j / 16, 0).dx, point(j / 16, 0).dy);
    }
    canvas.drawPath(rope, line(const Color(0xFF6D4220), 9));
    canvas.drawPath(rope, line(const Color(0xFFC98E4B), 4));
    for (var j = 0; j <= 8; j++) {
      final p = point(j / 8, 0);
      canvas.drawCircle(p, 8 * thick, Paint()..color = const Color(0xFF7A1F1F).withValues(alpha: alpha));
      canvas.drawCircle(p, 6 * thick, Paint()..color = const Color(0xFFFF5252).withValues(alpha: alpha));
      canvas.drawCircle(p.translate(-2 * thick, -2 * thick), 2 * thick, Paint()..color = const Color(0xCCFFFFFF).withValues(alpha: 0.8 * alpha));
    }
  }

  /// L'animation, par-dessus le noir des profondeurs : elle doit se voir à toute profondeur.
  void _drawTitanNet(Canvas canvas, double w, double h) {
    if (_netT < 0) return;
    final t = _netT;
    final hook = Offset(hookX, hookY - camY);
    final rise = Curves.easeOutCubic.transform((t / _netRise).clamp(0.0, 1.0));
    final close = Curves.easeInOutCubic.transform(((t - _netRise) / (_netClose - _netRise)).clamp(0.0, 1.0));
    final haul = ((t - _netClose) / (_netEnd - _netClose)).clamp(0.0, 1.0);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0xFF1A0508).withValues(alpha: 0.45 * min(1.0, t * 4)));

    // Des rayons dorés partent de l'hameçon.
    final rays = Path();
    for (var i = 0; i < 12; i++) {
      final a = i * pi / 6 + clock * 0.6;
      rays
        ..moveTo(hook.dx, hook.dy)
        ..lineTo(hook.dx + cos(a) * h, hook.dy + sin(a) * h)
        ..lineTo(hook.dx + cos(a + 0.13) * h, hook.dy + sin(a + 0.13) * h)
        ..close();
    }
    canvas.drawPath(rays, Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.05 + 0.09 * close * (1 - haul)));

    for (final (f, _) in _netPrey) {
      drawFish(canvas, f.s, Offset(f.x, f.y - camY),
          length: f.len * (1 - 0.3 * close), dir: f.dir, wobble: f.wobble, variant: f.variant, mutation: f.mutation);
    }

    final r = _netRadius;
    // Il se serre d'un coup sec une fois refermé.
    final squeeze = 1 - 0.08 * sin(pi * min(1.0, haul * 2));
    double mix(double a, double b) => a + (b - a) * close;
    final top = mix(h + 50 - (h + 10) * rise, hook.dy + 6);
    final mouth = mix(w * 1.04, r * 1.1) * squeeze;
    final mx = mix(w / 2, hook.dx);
    _drawMesh(canvas, Offset(mx - mouth / 2, top), Offset(mx + mouth / 2, top),
        depth: mix(h * 0.8, r * 2.2),
        foot: mix(w * 0.55, r * 0.9) * squeeze,
        belly: mix(w * 0.04, r * 0.85) * squeeze,
        cells: 13,
        thick: mix(1.3, 1));

    // Les deux cordes qui le tirent.
    final cord = Paint()
      ..strokeWidth = 4
      ..color = const Color(0xFFC98E4B);
    canvas.drawLine(rodTip - Offset(0, camY), Offset(mx - mouth / 2, top), cord);
    canvas.drawLine(rodTip - Offset(0, camY), Offset(mx + mouth / 2, top), cord);

    // L'onde au moment où il se ferme.
    if (t >= _netClose) {
      final c = hook.translate(0, r);
      for (var i = 0; i < 2; i++) {
        final k = (haul * 1.6 - i * 0.25).clamp(0.0, 1.0);
        if (k <= 0 || k >= 1) continue;
        canvas.drawCircle(
            c,
            r + k * w * 0.8,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 10 * (1 - k)
              ..color = const Color(0xFFFFF3C4).withValues(alpha: 1 - k));
      }
    }
    // Des étincelles remontent avec lui.
    for (var i = 0; i < 24; i++) {
      final x = w * ((i * 0.618) % 1), y = h - ((t * (180 + 14 * (i % 7)) + i * 53) % h);
      canvas.drawCircle(Offset(x, y), 1.5 + i % 3, Paint()..color = const Color(0xFFFFE082).withValues(alpha: 0.7 * (1 - haul)));
    }
  }

  /// La prise pendue sous l'hameçon, serrée dans le sac : même à quarante, elle reste lisible et légère à dessiner.
  void _drawNetBag(Canvas canvas, Offset hook, SwimmingFish? skip) {
    final prey = [for (final f in caughtFish) if (f != skip && f != _trophy) f];
    if (prey.isEmpty) return;
    final shown = min(prey.length, _netShown);
    final r = min(62.0, 22 + 9 * sqrt(shown));
    final centre = hook.translate(0, r + 12);
    for (var i = 0; i < shown; i++) {
      final f = prey[i];
      final len = min(f.len, 40.0);
      drawFish(canvas, f.s, centre + _netSpot(i, shown, r * 0.75), length: len, dir: i.isEven ? 1 : -1, wobble: f.wobble, variant: f.variant, mutation: f.mutation, showMouth: false);
    }
    _drawMesh(canvas, hook.translate(-9, 8), hook.translate(9, 8), depth: r * 2.1, foot: r * 0.8, belly: r * 0.95, cells: 8, alpha: 0.85, thick: 0.6);
    _text(canvas, '×${prey.length}', centre.translate(0, r + 8), size: 18, center: true, outline: true, color: const Color(0xFFFFD166));
  }
}
