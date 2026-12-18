part of 'dive_game.dart';

/// Point faible d'un boss : position sur son corps (en parts de sa longueur et de sa hauteur),
/// durée de vie et âge. Il suit le boss quand il bouge (sans jamais sauter de côté : le boss ne
/// se retourne pas). Le cercle se resserre jusqu'à la fin de sa vie.
class _WeakPoint {
  _WeakPoint(this.u, this.v, this.life);
  final double u, v;
  final double life;
  double age = 0;

  /// Petit délai de grâce après la fin du cercle : on peut encore le toucher.
  static const grace = 0.25;
}

/// Combat des boss « évolués » (espadon 200 m, calmar géant 350 m, Léviathan 500 m).
/// Le boss tire en continu vers le fond et plonge d'un coup de temps en temps : on descend
/// vraiment, et il bouge à l'écran. On touche ses points faibles quand leur cercle devient doré
/// (« Parfait », combo). Calmar et Léviathan ont en plus le Harpon : un bouton doré qui se charge
/// avec les Parfait. Trois phases ; dans la dernière, il charge et il faut glisser. Trois cœurs.
class _BossFight {
  _BossFight(this.g, this.fish, this.tier, {required this.tutorial, this.harpoonTutorial = false}) : startY = g.hookY {
    if (tutorial) {
      tuto = 1;
      // Premier point faible, figé tant que le tuto l'explique.
      points.add(_WeakPoint(0.1, 0, 99));
    }
  }

  final DiveGame g;
  final SwimmingFish fish;

  /// 0 espadon, 1 calmar géant, 2 Léviathan : plus profond = plus évolué = plus dur.
  final int tier;
  final bool tutorial;
  final bool harpoonTutorial;
  final double startY;

  /// Le harpon n'arrive qu'à partir du calmar (350 m).
  bool get hasHarpoon => tier >= 1;

  /// Barre de capture, façon Stardew Valley : elle se vide toute seule, les « Parfait » la remplissent.
  /// Pleine : il est pris. Vide : il s'échappe. Plus de cœurs ni d'air pendant le combat.
  double capture = 0.35;
  double get hp => 1 - capture;
  double t = 0;
  final List<_WeakPoint> points = [];
  double spawnTimer = 0.5;
  int streak = 0;
  double harpoon = 0;

  // --- Mini-jeu du harpon ---
  /// Visée en cours : le boss file sur tout l'écran, on tire une seule fois.
  bool aiming = false;
  double aimT = 0, lastTapT = -9;
  Offset? aimStart, aimNow;
  Offset? shotPos, shotVel;
  bool aimTutorial = false;
  static const aimTime = 5.0;
  double shake = 0, hitFlash = 0;

  /// Position du boss au moment de sortir le harpon : il part de là, sans saut.
  Offset? aimFrom;

  /// Après la visée, il revient en douceur à sa place.
  Offset? backFrom;
  double backT = 9;
  double lastMissTap = -9;


  /// Charge de la phase 3 : avertissement en cours (> 0), direction à glisser, prochaine charge.
  double chargeWarn = 0, nextCharge = 2.5;
  int chargeDir = 1;
  double? swipeFrom;

  /// Tuto : 0 aucun, 1 toucher le point, 2 descente et cœurs, 3 harpon chargé.
  int tuto = 0;
  double tutoTime = 0;

  /// La barre se vide de cette part par seconde (plus vite chez les boss profonds et en fin de combat).
  double get _drain => (0.045 + 0.012 * tier) * const [1.0, 1.15, 1.3][phase - 1];

  /// Ce qu'un « Parfait » rajoute (multiplié par le combo).
  double get _perfectGain => 0.075 / (1 + 0.2 * tier) * g.stats.cards.bossPower;

  /// Profondeur maximale où il peut nous entraîner (en mètres sous le point de départ).
  static const maxDragM = 50.0;

  int get phase => hp > 0.66 ? 1 : (hp > 0.33 ? 2 : 3);
  int get comboMult => min(3, 1 + streak ~/ 2);
  /// Déplacements dus aux coups (en mètres), appliqués en douceur : le boss glisse, il ne saute jamais.
  double _shift = 0;

  double get draggedM => (g.hookY - startY) / ppm;

  // --- Réglages (tout ce qui rend le combat plus ou moins dur) ---

  /// Durée d'un cercle : court dès le début, encore plus court ensuite.
  double get _life => (1.2 - 0.1 * tier) * const [1.0, 0.85, 0.72][phase - 1];
  double get _gap => (0.5 - 0.05 * tier) * const [1.0, 0.85, 0.7][phase - 1];

  /// Nombre de cercles à la fois.
  int get _maxPoints => min(5, const [3, 3, 4][phase - 1] + (tier >= 1 && phase >= 2 ? 1 : 0) + (tier >= 2 ? 1 : 0));

  /// Le cercle devient doré à partir de cette part de sa vie : c'est le moment « Parfait ».
  static const perfectFrom = 0.55;

  // --- Géométrie (coordonnées écran) ---

  double get _len => min(g.size.x * 0.8, 300);

  /// Il se balance en continu, de plus en plus fort avec la profondeur et la phase. Il est
  /// placé sous l'hameçon : quand il plonge, la caméra suit avec retard et on le voit descendre.
  Offset get center {
    final w = g.size.x, h = g.size.y;
    final s = Offset(sin(t * 31) * 4, cos(t * 27) * 3) * (shake > 0 ? shake * 2.5 : 0);
    // Au combat, il reste au milieu et ne bouge que de haut en bas, au bout de la corde.
    final rest = Offset(w / 2, g.hookY - g.camY + h * 0.25);
    if (aiming) {
      // Visée du harpon : il file partout, vite et de façon imprévisible. Il part de sa place, sans saut.
      final sp = 1.5 + 0.35 * tier;
      final a = aimT * sp;
      final path = Offset(w / 2 + (sin(a * 1.3) * 0.26 + sin(a * 3.1 + 2) * 0.1) * w,
          h * 0.42 + (sin(a * 0.9 + 1) * 0.18 + sin(a * 2.3) * 0.08) * h);
      final k = (aimT / 0.5).clamp(0.0, 1.0);
      return Offset.lerp(aimFrom ?? rest, path, k)! + s;
    }
    if (backFrom != null && backT < 0.5) return Offset.lerp(backFrom, rest, backT / 0.5)! + s;
    return rest + s;
  }

  double get dir => 1;

  /// Hauteur de la zone où naissent les points : au moins la moitié de la longueur, pour qu'ils restent espacés.
  double get _spanH => max(_len * fishHeightRatio(fish.s), _len * 0.75);

  Offset pointPos(_WeakPoint p) => center + Offset(p.u * _len, p.v * _spanH);

  Offset get mouth {
    final m = fishMouthOffset(fish.s, _len);
    return center + Offset(m.dx * dir, m.dy);
  }

  /// D'où part le harpon : en bas au centre.
  Offset get harpoonOrigin => Offset(g.size.x / 2, g.size.y - 150);

  /// Direction du tir, façon lance-pierre : on tire le doigt vers l'arrière, le harpon part à l'opposé.
  Offset? get aimDir {
    final a = aimStart, b = aimNow;
    if (a == null || b == null) return null;
    final d = a - b;
    if (d.distance < 25) return null;
    return d / d.distance;
  }

  // --- Boucle ---

  void update(double dt) {
    t += dt;
    if (shake > 0) shake -= dt;
    if (hitFlash > 0) hitFlash -= dt;
    backT += dt;
    // La caméra suit l'hameçon avec un peu de retard : les plongées se voient.
    final camTarget = g.hookY - g.size.y * 0.35;
    g.camY += (camTarget - g.camY) * min(1.0, dt * 2.2);
    g.hookX = mouth.dx;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
    if (tuto > 0) {
      tutoTime += dt;
      return;
    }
    // Barre pleine : il est pris, avant que la barre ne se vide de nouveau.
    if (capture >= 1) {
      _win();
      return;
    }
    if (aiming) {
      _updateAim(dt);
      return;
    }

    // Il ne bouge qu'à la corde : il tire quand on rate, on le ramène quand on réussit.
    if (_shift != 0) {
      final step = _shift.sign * min(_shift.abs(), 6 * dt);
      _shift -= step;
      g.hookY = max(startY, g.hookY + step * ppm);
    }
    g.maxDepthPx = max(g.maxDepthPx, g.hookY);
    // Pendant le combat, l'air est figé : seule la barre de capture compte. Elle se vide toute seule.
    capture -= _drain * dt;

    // Points faibles.
    spawnTimer -= dt;
    if (spawnTimer <= 0 && points.length < _maxPoints && chargeWarn <= 0 && !(phase == 3 && nextCharge <= 0)) {
      spawnTimer = _gap * (0.8 + g.rng.nextDouble() * 0.4);
      final h = _spanH;
      // Jamais deux ronds proches : un seul doigt ne doit pas pouvoir toucher les deux. Sans place, on attend.
      for (var tries = 0; tries < 20; tries++) {
        final u = -0.42 + g.rng.nextDouble() * 0.84, v = -0.4 + g.rng.nextDouble() * 0.8;
        final far = points.every((o) => (Offset(o.u * _len, o.v * h) - Offset(u * _len, v * h)).distance > 120);
        if (far) {
          points.add(_WeakPoint(u, v, _life));
          break;
        }
      }
    }
    for (var i = points.length - 1; i >= 0; i--) {
      final p = points[i];
      p.age += dt;
      if (p.age >= p.life + _WeakPoint.grace) {
        // Trop tard : il t'entraîne un peu plus bas, le combo retombe, mais pas de cœur perdu.
        points.removeAt(i);
        _late(pointPos(p));
      }
    }

    // Harpon chargé pour la première fois : on l'explique.
    if (hasHarpoon && harpoon >= 1 && harpoonTutorial && !g.harpoonTutoSeen) {
      points.clear();
      tuto = 3;
      tutoTime = 0;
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
        // Il ne charge que quand aucun rond n'est affiché : on sait toujours quoi faire.
        if (nextCharge <= 0 && points.isEmpty) {
          chargeWarn = 1.1 - 0.12 * tier;
          chargeDir = g.rng.nextBool() ? 1 : -1;
          swipeFrom = null;
          Feel.medium();
          g._showBanner('Il charge !', 1.0, const Color(0xFFFF8A65));
        }
      }
    }

    // Il ne peut pas nous entraîner plus bas que maxDragM.
    g.hookY = min(g.hookY, startY + maxDragM * ppm);
    if (capture >= 1) {
      _win();
    } else if (capture <= 0) {
      _lose('Il s\'est échappé…');
    }
  }

  // --- Entrées ---

  void _startAim() {
    aimFrom = center;
    aiming = true;
    aimT = 0;
    aimStart = aimNow = null;
    shotPos = shotVel = null;
    points.clear();
    chargeWarn = 0;
    Feel.medium();
    g._showBanner('Vise-le !', 1.0, const Color(0xFFFFD166));
  }

  void _updateAim(double dt) {
    aimT += dt;
    final sp = shotPos, sv = shotVel;
    if (sp != null && sv != null) {
      final np = sp + sv * dt;
      shotPos = np;
      final c = center;
      final hh = _len * fishHeightRatio(fish.s);
      // Il faut toucher le cœur du corps, pas le bout d'un tentacule.
      final dx = (np.dx - c.dx) / (_len * 0.3), dy = (np.dy - c.dy) / (max(hh, 40) * 0.42);
      if (dx * dx + dy * dy <= 1) {
        _leaveAim();
        shotPos = null;
        _harpoon();
        return;
      }
      if (np.dx < -40 || np.dx > g.size.x + 40 || np.dy < -40 || np.dy > g.size.y + 40) _aimMiss('Raté !');
      return;
    }
    if (aimT > aimTime) _aimMiss('Trop tard !');
  }

  void _leaveAim() {
    backFrom = center;
    backT = 0;
    aiming = false;
  }

  void _aimMiss(String text) {
    _leaveAim();
    shotPos = null;
    harpoon = 0;
    Feel.light();
    g._showBanner(text, 1.0, const Color(0xFFFF8A80));
  }

  void up() {
    if (!aiming || shotPos != null) return;
    final d = aimDir;
    if (d != null) {
      shotPos = harpoonOrigin;
      shotVel = d * 1150;
      Feel.medium();
      Feel.play(Sfx.ferre, volume: 0.5);
    }
    aimStart = aimNow = null;
  }

  void down(Offset p) {
    swipeFrom = p.dx;
    final doubleTap = t - lastTapT < 0.3;
    lastTapT = t;
    if (aiming) {
      if (shotPos == null) aimStart = aimNow = p;
      return;
    }

    if (tuto == 1) {
      // Il faut toucher le point montré.
      if ((pointPos(points.first) - p).distance < 60) {
        points.clear();
        capture = min(1.0, capture + _perfectGain);
        hitFlash = 0.3;
        Feel.medium();
        g._floaters.add(_Floater('Touché !', p.dx, p.dy + g.camY - 30, const Color(0xFFFFD166), big: true));
        tuto = 2;
        tutoTime = 0;
      }
      return;
    }
    if (tuto == 2) {
      if (tutoTime < 0.6) return;
      tuto = 0;
      g.bossTutoSeen = true;
      return;
    }
    if (tuto == 3) {
      // Il faut un double tap.
      if (doubleTap && tutoTime > 0.4) {
        tuto = 0;
        g.harpoonTutoSeen = true;
        aimTutorial = true;
        _startAim();
      }
      return;
    }

    if (hasHarpoon && harpoon >= 1 && doubleTap) {
      _startAim();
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
    if (best != null && bestD < 58) {
      points.remove(best);
      // Seul le moment doré compte : trop tôt, ça ne remplit rien et ça casse le combo.
      final perfect = best.age / best.life >= perfectFrom;
      capture = perfect ? min(1.0, capture + _perfectGain * (1 + 0.35 * (comboMult - 1))) : max(0.0, capture - 0.04);
      hitFlash = perfect ? 0.25 : 0;
      // Chaque coup le fait remonter un peu.
      _shift -= (perfect ? 1.4 : 0.6);
      if (perfect) {
        streak++;
        if (hasHarpoon) harpoon = min(1.0, harpoon + 0.2);
        Feel.medium();
        Feel.play(Sfx.ferre, volume: 0.6);
      } else {
        streak = 0;
        Feel.light();
      }
      g._floaters.add(_Floater(perfect ? (comboMult > 1 ? 'Parfait ! ×$comboMult' : 'Parfait !') : 'Trop tôt', p.dx, p.dy + g.camY - 30,
          perfect ? const Color(0xFFFFD166) : const Color(0xFFFFFFFF),
          big: perfect));
    } else if (best != null && bestD > 110 && harpoon < 1 && t - lastMissTap > 0.8) {
      // Taper loin des points faibles le fait tirer plus fort (une fois par rafale, pas à chaque doigt).
      lastMissTap = t;
      _miss('À côté !');
    }
  }

  void move(Offset p) {
    if (aiming) {
      if (aimStart != null) aimNow = p;
      return;
    }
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
    capture = min(1.0, capture + 0.25);
    hitFlash = 0.5;
    g.flash = 0.5;
    _shift -= 6;
    Feel.heavy();
    Feel.play(Sfx.ferre);
    g._showBanner('Coup de harpon !', 1.2, const Color(0xFFFFD166));
  }

  void _late(Offset at) {
    streak = 0;
    capture = max(0.0, capture - 0.04);
    _shift += 2;
    Feel.light();
    g._floaters.add(_Floater('Trop tard', at.dx, at.dy + g.camY - 30, const Color(0xFFFFCCBC)));
  }

  void _miss(String text) {
    capture = max(0.0, capture - 0.1);
    streak = 0;
    harpoon *= 0.5;
    _shift += 3;
    shake = 0.4;
    Feel.heavy();
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.45, const Color(0xFFFF8A80), big: true));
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
    // Particules fixes dans l'eau : elles filent vers le haut quand il nous entraîne.
    final snow = Paint()..color = const Color(0x55E0F7FA);
    for (var i = 0; i < 28; i++) {
      final x = (i * 97.3 + sin(i * 1.7) * 40) % w;
      final y = ((i * 211.7) % h - g.camY + 4000 * h) % h;
      canvas.drawCircle(Offset((x + sin(t + i) * 6) % w, y), 1.2 + (i % 3) * 0.8, snow);
    }
    // Voile qui rougit pendant une charge.
    if (chargeWarn > 0) {
      canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = Color.fromRGBO(255, 60, 40, 0.12 + 0.1 * sin(t * 20)));
    }
    // Le fil, de l'hameçon à sa gueule.
    final hook = Offset(g.hookX, g.hookY - g.camY);
    canvas.drawLine(hook, mouth, Paint()..color = const Color(0xCCFFFFFF)..strokeWidth = 1.5);

    // Le boss, grand.
    if (hitFlash > 0 || chargeWarn > 0) {
      drawFishGlow(canvas, fish.s, c,
          length: _len, dir: dir, color: chargeWarn > 0 ? const Color(0xFFFF5252) : const Color(0xFFFFFFFF), alpha: 0.9);
    }
    drawFish(canvas, fish.s, c, length: _len, dir: dir, wobble: t * 8, variant: fish.variant, showMouth: false);

    // Points faibles : un cœur lumineux, un anneau doré fixe (la cible) et un cercle qui se resserre.
    for (final p in points) {
      final at = pointPos(p);
      final k = tuto == 1 ? 0.5 + 0.3 * sin(tutoTime * 4) : (p.age / p.life).clamp(0.0, 1.0);
      const r = 18.0;
      final appear = Curves.easeOutBack.transform((p.age / 0.15).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(max(0.01, tuto == 1 ? 1 : appear));
      final pulse = 0.7 + 0.3 * sin(t * 12);
      canvas.drawCircle(Offset.zero, r * 1.6, Paint()
        ..color = const Color(0xFFFF7A59).withValues(alpha: 0.35 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFFF7A59));
      canvas.drawCircle(Offset.zero, r * 0.45, Paint()..color = const Color(0xFFFFF1C1));
      final perfect = k >= perfectFrom;
      canvas.drawCircle(Offset.zero, r + 6, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x88FFD166));
      canvas.drawCircle(
          Offset.zero,
          r + 6 + (1 - k) * r * 2.4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = perfect ? 5 : 3
            ..color = perfect ? const Color(0xFFFFD166) : const Color(0xEEFFFFFF));
      canvas.restore();
    }

    _drawHud(canvas, w, h);
    if (hasHarpoon) _drawHarpoon(canvas, w, h);
    if (aiming) _drawAim(canvas, w, h);
    if (chargeWarn > 0) _drawCharge(canvas, w, h);
    if (tuto > 0) _drawTuto(canvas, w, h);
  }

  void _drawHud(Canvas canvas, double w, double h) {
    // Nom et barre de capture : pleine, il est pris ; vide, il s'échappe.
    final top = 96.0;
    g._text(canvas, fish.s.name, Offset(w / 2, top), size: 16, outline: true, center: true, color: const Color(0xFFFF8A65));
    final bar = Rect.fromLTWH(24, top + 26, w - 48, 18);
    final k = capture.clamp(0.0, 1.0);
    final low = k < 0.2 ? (sin(t * 12) + 1) / 2 : 0.0;
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(12)),
        Paint()..color = Color.lerp(const Color(0xFF0B2B36), const Color(0xFFFF5252), low * 0.8)!);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(9)), Paint()..color = const Color(0xFF16323D));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * k, bar.height), const Radius.circular(9)),
        Paint()
          ..shader = Gradient.linear(bar.topLeft, bar.bottomLeft,
              k > 0.75 ? [const Color(0xFFFFE08A), const Color(0xFFFFB300)] : [const Color(0xFF9CF0B0), const Color(0xFF3BC46B)]));
    g._text(canvas, 'Capture', Offset(bar.center.dx, bar.top + 1), size: 13, outline: true, center: true);
    if (comboMult > 1) {
      g._text(canvas, '×$comboMult', Offset(w - 24, bar.bottom + 6), size: 20, outline: true, alignRight: true, color: const Color(0xFFFFD166));
    }
  }

  /// Jauge verticale du harpon, sur le bord gauche : elle se remplit avec les « Parfait ».
  void _drawHarpoon(Canvas canvas, double w, double h) {
    final bar = Rect.fromLTWH(14, h * 0.3, 12, h * 0.4);
    final ready = harpoon >= 1;
    final pulse = (sin(t * 8) + 1) / 2;
    if (ready && !aiming) {
      canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(6 + 3 * pulse), const Radius.circular(12)), Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.35 + 0.3 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(9)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(6)), Paint()..color = const Color(0x55FFFFFF));
    final fill = bar.height * harpoon.clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.bottom - fill, bar.width, fill), const Radius.circular(6)),
        Paint()..color = ready ? Color.lerp(const Color(0xFFFFD166), const Color(0xFFFFFFFF), pulse * 0.4)! : const Color(0xFFFFB74D));
    // Le harpon, debout au-dessus de la jauge.
    canvas.save();
    canvas.translate(bar.center.dx, bar.top - 56);
    canvas.rotate(-pi / 2);
    drawHarpoonShape(canvas, 0.4);
    canvas.restore();
    if (ready && !aiming && tuto == 0) {
      g._text(canvas, 'Double tap !', Offset(bar.right + 10, bar.center.dy - 10), size: 15, outline: true,
          color: Color.fromRGBO(255, 209, 102, 0.7 + 0.3 * pulse));
    }
  }

  /// Visée du harpon : trajectoire en pointillés depuis le bas de l'écran, puis le tir.
  void _drawAim(Canvas canvas, double w, double h) {
    final o = harpoonOrigin;
    // Temps restant.
    final left = (1 - aimT / aimTime).clamp(0.0, 1.0);
    canvas.drawArc(Rect.fromCircle(center: o, radius: 30), -pi / 2, 2 * pi * left, false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..color = const Color(0xFFFFD166));
    final sp = shotPos;
    final d = sp == null ? aimDir : shotVel! / shotVel!.distance;
    final ang = d == null ? -pi / 2 : atan2(d.dy, d.dx);
    // Le harpon (au départ ou en vol).
    final at = sp ?? o;
    if (sp != null) {
      // La corde suit le harpon.
      canvas.drawLine(o, sp, Paint()..color = const Color(0xFFE8D9B5)..strokeWidth = 2.5);
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(ang);
    drawHarpoonShape(canvas, 1.0);
    canvas.restore();
    if (sp == null && d != null) {
      // Trajectoire en pointillés, comme au billard.
      final dot = Paint()..color = const Color(0xCCFFFFFF);
      for (var k = 1; k < 30; k++) {
        final q = o + d * (k * 26.0);
        if (q.dx < 0 || q.dx > w || q.dy < 0 || q.dy > h) break;
        canvas.drawCircle(q, 3.2, dot);
      }
    }
    final hint = aimTutorial
        ? 'Appuie et tire le doigt vers l\'arrière pour viser.\nLâche pour tirer. Un seul essai !'
        : (aimStart == null && sp == null ? 'Appuie, tire en arrière, lâche !' : '');
    if (hint.isNotEmpty) {
      g._text(canvas, hint, Offset(w / 2, h * 0.2), size: 15, outline: true, center: true, maxWidth: w - 40);
    }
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
      1 => ('Ses points faibles', 'Le cercle se resserre puis devient doré :\ntouche le point à ce moment-là. Parfait !\nTrop tôt, ça ne compte pas.'),
      2 => ('La barre de capture', 'La barre de capture se vide toute seule.\nChaque Parfait la remplit : pleine, il est pris.\nVide, il s\'échappe. Trop tôt ne compte pas !'),
      _ => ('Le harpon est chargé !', 'Tes Parfait ont rempli la jauge à gauche.\nDouble tap pour sortir le harpon,\npuis vise le boss : un seul essai !'),
    };
    final box = Rect.fromLTWH(20, h * 0.25, w - 40, 128);
    final rr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(rr.deflate(1.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF7A59));
    g._text(canvas, title, Offset(box.center.dx, box.top + 12), size: 17, bold: true, center: true, color: const Color(0xFFE0573A), shadow: false);
    g._text(canvas, text, Offset(box.center.dx, box.top + 38), size: 13, center: true, color: const Color(0xFF123C4C), shadow: false);
    if (tuto == 1 || tuto == 3) {
      // Le doigt qui montre où toucher.
      final at = tuto == 1 ? pointPos(points.first) : Offset(w / 2, h * 0.6);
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

/// Un vrai harpon : long manche de bois cerclé de laiton, pointe d'acier à deux barbillons, anneau de corde.
/// Dessiné le long de +x, la pointe vers la droite.
void drawHarpoonShape(Canvas canvas, double k) {
  canvas.save();
  canvas.scale(k);
  final ink = Paint()
    ..color = const Color(0xFF0B2B36)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..strokeJoin = StrokeJoin.round;
  // Manche.
  final shaft = RRect.fromRectAndRadius(const Rect.fromLTRB(-120, -8, 26, 8), const Radius.circular(6));
  canvas.drawRRect(shaft, Paint()..color = const Color(0xFF8D5A35));
  canvas.drawRect(const Rect.fromLTRB(-118, -8, 24, -3), Paint()..color = const Color(0xFFB07A4C));
  canvas.drawRRect(shaft, ink);
  // Anneau de corde à l'arrière.
  canvas.drawCircle(const Offset(-128, 0), 9, Paint()..color = const Color(0xFFE8D9B5)..style = PaintingStyle.stroke..strokeWidth = 5);
  canvas.drawCircle(const Offset(-128, 0), 9, Paint()..color = const Color(0xFF0B2B36)..style = PaintingStyle.stroke..strokeWidth = 1.5);
  // Bagues de laiton.
  for (final x in [-96.0, -20.0, 18.0]) {
    final r = Rect.fromLTRB(x - 5, -11, x + 5, 11);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), Paint()..color = const Color(0xFFFFC94D));
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(3)), ink..strokeWidth = 3);
  }
  // Pointe d'acier à barbillons.
  final head = Path()
    ..moveTo(104, 0)
    ..lineTo(60, -20)
    ..lineTo(66, -8)
    ..lineTo(40, -8)
    ..lineTo(18, -30)
    ..lineTo(28, -8)
    ..lineTo(22, 0)
    ..lineTo(28, 8)
    ..lineTo(18, 30)
    ..lineTo(40, 8)
    ..lineTo(66, 8)
    ..lineTo(60, 20)
    ..close();
  canvas.drawPath(head, Paint()..color = const Color(0xFFCFD8DC));
  canvas.drawPath(
      Path()
        ..moveTo(104, 0)
        ..lineTo(60, -20)
        ..lineTo(66, -8)
        ..lineTo(40, -8)
        ..lineTo(40, 0)
        ..close(),
      Paint()..color = const Color(0xFFFFFFFF));
  canvas.drawPath(head, ink..strokeWidth = 4);
  canvas.restore();
}
