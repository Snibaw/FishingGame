part of 'dive_game.dart';

/// Point faible d'un boss : position à l'écran, figée dès qu'il apparaît (il ne bouge plus, même
/// quand le boss tourne), durée de vie et âge. Le cercle se resserre jusqu'à la fin de sa vie.
class _WeakPoint {
  _WeakPoint(this.pos, this.life);
  final Offset pos;
  final double life;
  double age = 0;

  /// Petit délai de grâce après la fin du cercle : on peut encore le toucher.
  static const grace = 0.3;
}

/// Combat des boss « évolués » (espadon, calmar géant, Léviathan) : le boss entraîne l'hameçon
/// vers le fond, on touche ses points faibles avant que le cercle se ferme. Les « Parfait »
/// font monter le combo et la jauge de Harpon (double tap = gros coup). Trois phases ; dans la
/// dernière, il charge et il faut glisser pour esquiver. Trois cœurs de fil.
class _BossFight {
  _BossFight(this.g, this.fish, this.tier, {required this.tutorial}) : startY = g.hookY {
    if (tutorial) {
      tuto = 1;
      // Premier point faible, figé tant que le tuto l'explique.
      points.add(_WeakPoint(_onBody(0.1, 0), 99));
    }
  }

  final DiveGame g;
  final SwimmingFish fish;

  /// 0 espadon, 1 calmar géant, 2 Léviathan : plus profond = plus évolué = plus dur.
  final int tier;
  final bool tutorial;
  final double startY;

  double hp = 1;
  int hearts = 3;
  double t = 0;
  final List<_WeakPoint> points = [];
  double spawnTimer = 0.9;
  int streak = 0;
  double harpoon = 0;
  double stagger = 0, shake = 0, hitFlash = 0;
  double lastTap = -1, lastMissTap = -9;

  /// Charge de la phase 3 : avertissement en cours (> 0), direction à glisser, prochaine charge.
  double chargeWarn = 0, nextCharge = 2.5;
  int chargeDir = 1;
  double? swipeFrom;

  /// Tuto : 0 terminé, 1 toucher le point, 2 descente et cœurs, 3 Harpon.
  int tuto = 0;
  double tutoTime = 0;

  /// Profondeur maximale où il peut nous entraîner (en mètres sous le point de départ).
  static const maxDragM = 40.0;

  int get phase => hp > 0.66 ? 1 : (hp > 0.33 ? 2 : 3);
  int get comboMult => min(3, 1 + streak ~/ 2);
  double get draggedM => (g.hookY - startY) / ppm;

  double get _life => (2.5 - 0.15 * tier) * const [1.0, 0.9, 0.8][phase - 1];
  double get _gap => (1.1 - 0.1 * tier) * const [1.0, 0.85, 0.75][phase - 1];

  /// Le cercle devient doré à partir de cette part de sa vie : c'est le moment « Parfait ».
  static const perfectFrom = 0.55;
  double get _dragMps => (1.0 + 0.5 * tier) * const [1.0, 1.25, 1.45][phase - 1];
  double get _damage => 0.075 / (1 + 0.3 * tier);

  // --- Géométrie (coordonnées écran) ---

  double get _len => min(g.size.x * 0.8, 300);
  Offset get center {
    final w = g.size.x, h = g.size.y;
    // Il bouge peu, pour que ses points faibles restent lisibles.
    final amp = const [0.03, 0.06, 0.08][phase - 1];
    final sp = 0.4 + 0.15 * phase;
    final freeze = tuto > 0 ? 0.0 : 1.0;
    final s = Offset(sin(t * 3) * 4, cos(t * 2.4) * 3) * (shake > 0 ? shake * 10 : 0);
    return Offset(w / 2 + sin(t * sp) * w * amp * freeze, h * 0.6 + sin(t * sp * 1.7) * h * 0.05 * freeze) + s;
  }

  /// Il ne se retourne jamais pendant le combat (ses points faibles ne sautent pas d'un côté à l'autre).
  double get dir => 1;

  /// Un point du corps (en parts de sa longueur et de sa hauteur), à l'écran.
  Offset _onBody(double u, double v) {
    final h = _len * fishHeightRatio(fish.s);
    return center + Offset(u * _len * dir, v * h);
  }

  Offset pointPos(_WeakPoint p) => p.pos;

  Offset get mouth {
    final m = fishMouthOffset(fish.s, _len);
    return center + Offset(m.dx * dir, m.dy);
  }

  // --- Boucle ---

  void update(double dt) {
    t += dt;
    if (shake > 0) shake -= dt;
    if (hitFlash > 0) hitFlash -= dt;
    // La caméra suit l'hameçon, que le boss tire vers le bas.
    g.camY = g.hookY - g.size.y * 0.35;
    g.hookX = mouth.dx;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
    if (tuto > 0) {
      tutoTime += dt;
      return;
    }

    // Il nous entraîne vers le fond, sauf juste après un coup.
    if (stagger > 0) {
      stagger -= dt;
    } else {
      g.hookY += _dragMps * ppm * dt;
    }
    g.maxDepthPx = max(g.maxDepthPx, g.hookY);
    // Le combat essouffle : l'air part plus vite.
    g.timeLeft -= dt * 1.4;

    // Points faibles.
    spawnTimer -= dt;
    if (spawnTimer <= 0 && points.length < (phase == 1 ? 1 : 2) && chargeWarn <= 0) {
      spawnTimer = _gap * (0.8 + g.rng.nextDouble() * 0.4);
      // Pas collé à un autre point : on doit pouvoir viser chacun.
      for (var tries = 0; tries < 8; tries++) {
        final at = _onBody(-0.32 + g.rng.nextDouble() * 0.6, -0.22 + g.rng.nextDouble() * 0.44);
        if (points.every((o) => (o.pos - at).distance > 80) || tries == 7) {
          points.add(_WeakPoint(at, _life));
          break;
        }
      }
    }
    for (var i = points.length - 1; i >= 0; i--) {
      final p = points[i];
      p.age += dt;
      if (p.age >= p.life + _WeakPoint.grace) {
        // Trop tard : il se dégage un peu, le combo retombe, mais pas de cœur perdu.
        points.removeAt(i);
        _late(p.pos);
      }
    }

    // Phase 3 : il charge. Il faut glisser dans le sens de la flèche.
    if (phase == 3) {
      if (chargeWarn > 0) {
        chargeWarn -= dt;
        if (chargeWarn <= 0) {
          _miss('Il te percute !');
          nextCharge = 3.2 - 0.3 * tier;
        }
      } else {
        nextCharge -= dt;
        if (nextCharge <= 0) {
          chargeWarn = 1.1 - 0.12 * tier;
          chargeDir = g.rng.nextBool() ? 1 : -1;
          swipeFrom = null;
          Feel.medium();
          g._showBanner('Il charge !', 1.0, const Color(0xFFFF8A65));
        }
      }
    }

    if (hp <= 0) {
      _win();
    } else if (hearts <= 0) {
      _lose('Le fil a cassé…');
    } else if (draggedM >= maxDragM) {
      _lose('Il t\'a entraîné trop profond…');
    } else if (g.timeLeft <= 0) {
      _lose('Plus d\'air… il s\'échappe');
    }
  }

  // --- Entrées ---

  void down(Offset p) {
    final now = g.clock;
    final doubleTap = now - lastTap < 0.3;
    lastTap = now;
    swipeFrom = p.dx;

    if (tuto == 1) {
      // Il faut toucher le point montré.
      if ((pointPos(points.first) - p).distance < 50) {
        points.clear();
        hp -= _damage;
        hitFlash = 0.3;
        Feel.medium();
        g._floaters.add(_Floater('Touché !', p.dx, p.dy + g.camY - 30, const Color(0xFFFFD166), big: true));
        tuto = 2;
        tutoTime = 0;
      }
      return;
    }
    if (tuto >= 2) {
      if (tutoTime < 0.6) return;
      tuto = tuto == 2 ? 3 : 0;
      tutoTime = 0;
      if (tuto == 0) g.bossTutoSeen = true;
      return;
    }

    if (doubleTap && harpoon >= 1) {
      _harpoon();
      return;
    }

    // Le point faible le plus proche du doigt.
    _WeakPoint? best;
    var bestD = double.infinity;
    for (final w in points) {
      final d = (pointPos(w) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = w;
      }
    }
    if (best != null && bestD < 60) {
      points.remove(best);
      final perfect = best.age / best.life >= perfectFrom;
      final dmg = _damage * (perfect ? 1 : 0.6) * comboMult;
      hp = max(0, hp - dmg);
      stagger = 0.6;
      hitFlash = 0.25;
      if (perfect) {
        streak++;
        harpoon = min(1.0, harpoon + 0.2);
        Feel.medium();
        Feel.play(Sfx.ferre, volume: 0.6);
      } else {
        streak = 0;
        Feel.light();
      }
      g._floaters.add(_Floater(perfect ? (comboMult > 1 ? 'Parfait ! ×$comboMult' : 'Parfait !') : 'Bien', p.dx, p.dy + g.camY - 30,
          perfect ? const Color(0xFFFFD166) : const Color(0xFFFFFFFF),
          big: perfect));
    } else if (best != null && harpoon < 1 && bestD > 110 && t - lastMissTap > 0.8) {
      // Taper loin du point faible le fait tirer plus fort (une fois par rafale, pas à chaque doigt).
      lastMissTap = t;
      _miss('À côté !');
    }
  }

  void move(Offset p) {
    final from = swipeFrom;
    if (chargeWarn > 0 && from != null && (p.dx - from) * chargeDir > 60) {
      chargeWarn = 0;
      nextCharge = 3.2 - 0.3 * tier;
      Feel.light();
      g._floaters.add(_Floater('Esquivé !', p.dx, p.dy + g.camY - 30, const Color(0xFF80DEEA), big: true));
    }
  }

  void _harpoon() {
    harpoon = 0;
    hp = max(0, hp - 0.25);
    stagger = 1.2;
    hitFlash = 0.5;
    g.flash = 0.5;
    g.hookY = max(startY, g.hookY - 4 * ppm);
    Feel.heavy();
    Feel.play(Sfx.ferre);
    g._showBanner('Coup de harpon !', 1.2, const Color(0xFFFFD166));
  }

  void _miss(String text) {
    hearts--;
    streak = 0;
    harpoon *= 0.5;
    g.hookY += 3 * ppm;
    shake = 0.4;
    Feel.heavy();
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.45, const Color(0xFFFF8A80), big: true));
  }

  void _late(Offset at) {
    streak = 0;
    g.hookY += 2 * ppm;
    Feel.light();
    g._floaters.add(_Floater('Trop tard', at.dx, at.dy + g.camY - 30, const Color(0xFFFFCCBC), big: false));
  }

  void _win() {
    g._boss = null;
    g.hooked = null;
    g.flash = 0.8;
    Feel.heavy();
    Feel.play(Sfx.legendaire);
    g._showBanner('Boss vaincu !', 2.4, const Color(0xFFFFD166));
    g.phase = DivePhase.ascending;
  }

  void _lose(String text) {
    g._boss = null;
    for (final f in g.caughtFish) {
      g._release(f);
    }
    g.caughtFish.clear();
    g.hooked = null;
    Feel.heavy();
    Feel.play(Sfx.echappe);
    g._showBanner(text, 2.2, const Color(0xFFFF8A80));
    g.phase = DivePhase.ascending;
  }

  // --- Dessin (écran) ---

  void render(Canvas canvas, double w, double h) {
    final c = center;
    // Voile qui rougit pendant une charge.
    if (chargeWarn > 0) {
      canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = Color.fromRGBO(255, 60, 40, 0.12 + 0.1 * sin(t * 20)));
    }
    // Le fil, de l'hameçon à sa gueule.
    final hook = Offset(g.hookX, g.hookY - g.camY);
    canvas.drawLine(hook, mouth, Paint()..color = const Color(0xCCFFFFFF)..strokeWidth = 1.5);

    // Le boss, grand, au centre.
    if (hitFlash > 0 || chargeWarn > 0) {
      drawFishGlow(canvas, fish.s, c,
          length: _len, dir: dir, color: chargeWarn > 0 ? const Color(0xFFFF5252) : const Color(0xFFFFFFFF), alpha: 0.9);
    }
    drawFish(canvas, fish.s, c, length: _len, dir: dir, wobble: t * 8, variant: fish.variant, showMouth: false);

    // Points faibles : un cœur lumineux et un cercle qui se resserre (doré quand c'est le moment parfait).
    for (final p in points) {
      final at = pointPos(p);
      final k = tuto == 1 ? 0.5 + 0.3 * sin(tutoTime * 4) : (p.age / p.life).clamp(0.0, 1.0);
      const r = 18.0;
      // Apparition en douceur, et clignote pendant le délai de grâce.
      final appear = Curves.easeOutBack.transform((p.age / 0.2).clamp(0.0, 1.0));
      if (appear < 1) {
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.scale(max(0.01, appear));
        canvas.translate(-at.dx, -at.dy);
      }
      final pulse = 0.7 + 0.3 * sin(t * 12);
      canvas.drawCircle(at, r * 1.6, Paint()
        ..color = const Color(0xFFFF7A59).withValues(alpha: 0.35 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(at, r, Paint()..color = const Color(0xFFFF7A59));
      canvas.drawCircle(at, r * 0.45, Paint()..color = const Color(0xFFFFF1C1));
      final perfect = k >= perfectFrom;
      // Repère fixe : l'anneau doré à atteindre.
      canvas.drawCircle(
          at,
          r + 6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0x88FFD166));
      canvas.drawCircle(
          at,
          r + 6 + (1 - k) * r * 2.4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = perfect ? 5 : 3
            ..color = perfect ? const Color(0xFFFFD166) : const Color(0xEEFFFFFF));
      if (perfect && tuto == 0) {
        g._text(canvas, 'Maintenant !', at + const Offset(0, -r - 40), size: 14, outline: true, center: true, color: const Color(0xFFFFD166));
      }
      if (appear < 1) canvas.restore();
    }

    _drawHud(canvas, w, h);
    if (chargeWarn > 0) _drawCharge(canvas, w, h);
    if (tuto > 0) _drawTuto(canvas, w, h);
  }

  void _drawHud(Canvas canvas, double w, double h) {
    // Nom et barre de vie (marques des phases à 1/3 et 2/3).
    final top = 96.0;
    g._text(canvas, fish.s.name, Offset(w / 2, top), size: 16, outline: true, center: true, color: const Color(0xFFFF8A65));
    final bar = Rect.fromLTWH(24, top + 26, w - 48, 16);
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(11)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(8)), Paint()..color = const Color(0xFF3A1F24));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * hp.clamp(0.0, 1.0), bar.height), const Radius.circular(8)),
        Paint()..shader = Gradient.linear(bar.topLeft, bar.bottomLeft, [const Color(0xFFFF8A65), const Color(0xFFE0402A)]));
    for (final m in [1 / 3, 2 / 3]) {
      final x = bar.left + bar.width * m;
      canvas.drawLine(Offset(x, bar.top), Offset(x, bar.bottom), Paint()..color = const Color(0xAA0B2B36)..strokeWidth = 2);
    }
    // Cœurs du fil.
    for (var i = 0; i < 3; i++) {
      final tp = TextPainter(
        text: TextSpan(
            text: String.fromCharCode(Icons.favorite_rounded.codePoint),
            style: TextStyle(
                fontFamily: 'MaterialIcons',
                fontSize: 24,
                color: i < hearts ? const Color(0xFFFF5A6E) : const Color(0x55FFFFFF),
                shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 3)])),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(24 + i * 26, bar.bottom + 8));
    }
    if (comboMult > 1) {
      g._text(canvas, '×$comboMult', Offset(w - 24, bar.bottom + 6), size: 20, outline: true, alignRight: true, color: const Color(0xFFFFD166));
    }

    // Jauge de profondeur : jusqu'où il peut nous entraîner.
    final depthBar = Rect.fromLTWH(w - 22, h * 0.3, 8, h * 0.4);
    canvas.drawRRect(RRect.fromRectAndRadius(depthBar, const Radius.circular(4)), Paint()..color = const Color(0x55000000));
    final k = (draggedM / maxDragM).clamp(0.0, 1.0);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(depthBar.left, depthBar.top, depthBar.width, depthBar.height * k), const Radius.circular(4)),
        Paint()..color = Color.lerp(const Color(0xFF80DEEA), const Color(0xFFFF5252), k)!);
    g._text(canvas, '-${draggedM.round()} m', Offset(w - 18, depthBar.bottom + 6), size: 12, outline: true, center: true);

    // Harpon : se remplit avec les « Parfait ». Plein : double tap.
    final hb = Rect.fromLTWH(w / 2 - 90, h - 70, 180, 14);
    canvas.drawRRect(RRect.fromRectAndRadius(hb.inflate(3), const Radius.circular(10)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(hb.left, hb.top, hb.width * harpoon, hb.height), const Radius.circular(7)),
        Paint()..color = harpoon >= 1 ? Color.lerp(const Color(0xFFFFD166), const Color(0xFFFFFFFF), (sin(t * 10) + 1) / 4)! : const Color(0xFFFFB74D));
    g._text(canvas, harpoon >= 1 ? 'Harpon prêt : double tap !' : 'Harpon', Offset(w / 2, hb.top - 24), size: harpoon >= 1 ? 16 : 13,
        outline: true, center: true, color: harpoon >= 1 ? const Color(0xFFFFD166) : const Color(0xFFFFFFFF));
  }

  void _drawCharge(Canvas canvas, double w, double h) {
    final y = h * 0.42;
    final x = w / 2;
    final d = chargeDir.toDouble();
    final path = Path()
      ..moveTo(x - 60 * d, y - 22)
      ..lineTo(x + 30 * d, y - 22)
      ..lineTo(x + 30 * d, y - 40)
      ..lineTo(x + 75 * d, y)
      ..lineTo(x + 30 * d, y + 40)
      ..lineTo(x + 30 * d, y + 22)
      ..lineTo(x - 60 * d, y + 22)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF0B2B36)..style = PaintingStyle.stroke..strokeWidth = 8..strokeJoin = StrokeJoin.round);
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFD166));
    g._text(canvas, 'Glisse !', Offset(x, y + 50), size: 24, outline: true, center: true);
  }

  void _drawTuto(Canvas canvas, double w, double h) {
    final (title, text) = switch (tuto) {
      1 => ('Ses points faibles', 'Le cercle se resserre puis devient doré :\ntouche le point à ce moment-là. Parfait !\nTrop tôt, ça compte quand même un peu.'),
      2 => ('Il t\'entraîne au fond', 'Trop tard, il t\'entraîne plus bas.\nTaper loin du point te coûte un cœur.\nPlus de cœurs, d\'air ou trop profond : il fuit.'),
      _ => ('Le harpon', 'Enchaîne les Parfait pour monter le combo\net remplir le Harpon, puis double tap\npour un énorme coup.'),
    };
    final box = Rect.fromLTWH(20, h * 0.25, w - 40, 128);
    final rr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(rr.deflate(1.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF7A59));
    g._text(canvas, title, Offset(box.center.dx, box.top + 12), size: 17, bold: true, center: true, color: const Color(0xFFE0573A), shadow: false);
    g._text(canvas, text, Offset(box.center.dx, box.top + 38), size: 13, center: true, color: const Color(0xFF123C4C), shadow: false);
    if (tuto == 1) {
      // Le doigt qui montre le point.
      final at = pointPos(points.first);
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
          style: const TextStyle(fontFamily: 'MaterialIcons', fontSize: 54, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at + Offset(-tp.width * 0.42, 6 + 8 * sin(tutoTime * 5).abs()));
    } else if (tutoTime > 0.6) {
      final blink = (sin(tutoTime * 5) + 1) / 2;
      g._text(canvas, 'Touche l\'écran pour continuer', Offset(box.center.dx, box.bottom + 10), size: 14, outline: true, center: true,
          color: Color.fromRGBO(255, 209, 102, 0.5 + 0.5 * blink));
    }
  }
}
