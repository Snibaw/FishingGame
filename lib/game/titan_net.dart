part of 'dive_game.dart';

/// Le Filet titan (carte mythique) : un filet immense monte du fond, se referme sur l'écran et remonte tous les
/// poissons. Ses deux images (ouvert, refermé) sont dans assets/sprites/fx ; les mailles du refermé sont translucides.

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

  /// Lance le filet sur tout ce qui est à l'écran ; faux s'il n'y a rien à prendre. [mutation] et [variant] : la chance
  /// de chaque poisson sans l'une ou sans l'autre d'en recevoir une.
  bool _castNet(double mutation, double variant) {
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
    _netMutation = mutation;
    _netVariant = variant;
    _netLucky.clear();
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
      _netBless();
    }
    // Une fois le filet passé sur eux, les poissons sont ramenés vers l'hameçon.
    final k = Curves.easeInOutCubic.transform(((_netT - _netRise * 0.7) / (_netClose - _netRise * 0.7)).clamp(0.0, 1.0));
    final r = _netRadius;
    for (final (i, (f, from)) in _netPrey.indexed) {
      final to = Offset(hookX, hookY + r * 1.7) + _netSpot(i, _netPrey.length, r * 0.75);
      f.x = from.dx + (to.dx - from.dx) * k;
      f.y = from.dy + (to.dy - from.dy) * k;
      f.wobble += dt * (6 + 14 * k);
    }
    if (_netT >= _netEnd) _haulNet();
  }

  /// Le filet se referme : des mutations et des variantes apparaissent, avec les proportions habituelles du jeu.
  /// Un poisson qui en a déjà une la garde, sans nouveau tirage.
  void _netBless() {
    var mutations = 0, variants = 0;
    for (final (f, _) in _netPrey) {
      if (f.mutation == Mutation.aucune && rng.nextDouble() < _netMutation) {
        f.mutation = Mutation.rollSure(rng);
        f.len = (f.len * f.mutation.sizeMult).clamp(14.0, size.x * 0.6);
        mutations++;
        _netLucky.add(f);
      }
      if (f.variant == Variant.normal && rng.nextDouble() < _netVariant) {
        f.variant = Variant.rollSure(rng);
        variants++;
        _netLucky.add(f);
      }
    }
    if (_netLucky.isEmpty) return;
    Feel.play(Sfx.rarete);
    void shout(String text, double dy) => _floaters.add(_Floater(text, size.x / 2, camY + size.y * 0.22 + dy, const Color(0xFFFFD166), big: true));
    if (mutations > 0) shout(tr('$mutations mutation${mutations > 1 ? 's' : ''} !', '$mutations mutation${mutations > 1 ? 's' : ''}!'), 0);
    if (variants > 0) shout(tr('$variants variante${variants > 1 ? 's' : ''} !', '$variants variant${variants > 1 ? 's' : ''}!'), 26);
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
    _netLucky.clear();
    hookCooldown = 0.8;
    bumpTimer = 0.8;
    _startFinalReel();
    _showBanner(tr('${caughtFish.length} dans le filet ! Ferre le plus coriace', '${caughtFish.length} in the net! Reel in the toughest one'), 2.4, const Color(0xFFFFD166));
  }

  /// Une des deux images du filet, large de [width] et haute de [height] (sinon ses proportions), [top] au milieu du haut.
  void _drawNetImage(Canvas canvas, String name, Offset top, double width, {double? height, double alpha = 1}) {
    final img = Sprites.fx[name];
    if (img == null || alpha <= 0) return;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(top.dx - width / 2, top.dy, width, height ?? width * img.height / img.width),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, alpha));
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
      // Une étoile sur ceux que le filet vient de changer.
      if (_netLucky.contains(f)) _drawNewStar(canvas, Offset(f.x, f.y - camY - f.h * 0.5 - 8));
    }

    final r = _netRadius;
    // Il se serre d'un coup sec une fois refermé.
    final squeeze = 1 - 0.08 * sin(pi * min(1.0, haul * 2));
    double mix(double a, double b) => a + (b - a) * close;
    final top = mix(h + 50 - (h + 10) * rise, hook.dy - r * 0.2);
    final mouth = mix(w * 1.08, r * 1.6) * squeeze;
    final mx = mix(w / 2, hook.dx);

    // Les deux cordes qui le tirent, d'un bord à l'autre puis réunies au col du sac.
    final cord = Paint()
      ..strokeWidth = 4
      ..color = const Color(0xFFC98E4B);
    final rim = mix(mouth * 0.47, 0);
    canvas.drawLine(rodTip - Offset(0, camY), Offset(mx - rim, top + 8), cord);
    canvas.drawLine(rodTip - Offset(0, camY), Offset(mx + rim, top + 8), cord);

    // Grand ouvert, puis il se resserre et laisse la place au sac fermé.
    final shut = ((close - 0.35) / 0.4).clamp(0.0, 1.0);
    _drawNetImage(canvas, 'filet_titan_ouvert', Offset(mx, top), mouth, height: mix(w * 0.55, r * 2.2), alpha: 1 - shut);
    _drawNetImage(canvas, 'filet_titan_ferme', Offset(mx, top), r * 2.4 * squeeze * mix(1.6, 1), alpha: shut);

    // L'onde au moment où il se ferme.
    if (t >= _netClose) {
      final c = hook.translate(0, r * 1.7);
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
    final width = r * 2.4, height = width * 638 / 480;
    final centre = hook.translate(0, height * 0.66);
    for (var i = 0; i < shown; i++) {
      final f = prey[i];
      final len = min(f.len, 40.0);
      drawFish(canvas, f.s, centre + _netSpot(i, shown, r * 0.75), length: len, dir: i.isEven ? 1 : -1, wobble: f.wobble, variant: f.variant, mutation: f.mutation, showMouth: false);
    }
    _drawNetImage(canvas, 'filet_titan_ferme', hook, width);
    _text(canvas, '×${prey.length}', hook.translate(0, height + 8), size: 18, center: true, outline: true, color: const Color(0xFFFFD166));
  }
}
