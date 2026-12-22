
part of 'dive_game.dart';

/// Un combat de boss en cours (monde 1 : points faibles et rafale ; mer préhistorique : poursuite, zones rouges).
abstract class _Fight {
  void update(double dt);
  void render(Canvas canvas, double w, double h);
  void down(Offset p);
  void move(Offset p);
  void up();
}

/// Base des combats de la mer préhistorique : « on est chassé ». Une barre de capture comme
/// dans le monde 1 (pleine : il est pris, vide : il s'échappe), et aucune carte ne les rend plus faciles.
abstract class _HuntFight implements _Fight {
  _HuntFight(this.g, this.fish) : startY = g.hookY;

  final DiveGame g;
  final SwimmingFish fish;
  final double startY;
  double capture = 0.35;
  double t = 0, shake = 0;

  double get _len => min(g.size.x * 0.8, 320);

  bool get _isApex => fish.s.boss && g.stats.apexMode;

  void _common(double dt) {
    t += _isApex ? dt * 1.32 : dt;
    if (shake > 0) shake -= dt;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
  }

  void _gain(double x, String text, Offset at) {
    capture += _isApex ? x * 0.78 : x;
    g._floaters.add(_Floater(text, at.dx, at.dy + g.camY, const Color(0xFFFFD166), big: true));
    Feel.medium();
  }

  void _bitten(String text) {
    capture -= _isApex ? 0.30 : 0.20;
    shake = 0.5;
    g.flash = max(g.flash, 0.3);
    g._floaters.add(_Floater(text, g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond);
  }

  /// Réinitialise les dangers en cours lorsqu'une Seconde chance sauve le joueur.
  void onSecondChance() {}

  /// Au bout de deux minutes le boss s'enrage : la barre fuit de plus en plus, le combat finit toujours.
  static const _rageAfter = 120.0;
  double _rageT = 0;

  /// Fin du combat : renvoie true si c'est terminé.
  bool _checkEnd() {
    if (t > _rageAfter && capture < 1) capture -= max(0, t - _rageT) * 0.0008 * (t - _rageAfter);
    _rageT = t;
    if (capture >= 1) {
      g._boss = null;
      g.hooked = null;
      g.flash = 0.8;
      Feel.heavy();
      Feel.play(fish.s.boss ? Sfx.legendaire : Sfx.ferre);
      g._showBanner(fish.s.boss ? tr('Boss vaincu !', 'Boss beaten!') : tr('Ferré !', 'Caught!'), fish.s.boss ? 2.4 : 1.4, const Color(0xFFFFD166));
      g.phase = DivePhase.ascending;
      return true;
    }
    if (capture <= 0) {
      if (g.secondChancesLeft > 0) {
        g.secondChancesLeft--;
        g.secondChanceUsed = true;
        capture = 0.45;
        onSecondChance();
        Feel.heavy();
        Feel.play(Sfx.ferre);
        g._showBanner(tr('Seconde chance !', 'Second chance!'), 1.8, const Color(0xFFFFD166));
        return false;
      }
      g._boss = null;
      for (final f in g.caughtFish) {
        g._release(f);
      }
      g.caughtFish.clear();
      g.hooked = null;
      Feel.heavy();
      Feel.play(Sfx.echappe);
      g._showBanner(tr('Il s\'est échappé…', 'It got away…'), 2.2, const Color(0xFFFF8A80));
      g.phase = DivePhase.ascending;
      return true;
    }
    return false;
  }

  double _lastShownPhase = 1;
  double _phaseFlash = 0;

  /// Phase courante (1.._totalPhases) et nombre total de phases du boss.
  int get _currentPhase => 1;
  int get _totalPhases => 1;

  /// Remplissage affiché sur la barre (0..1). Par défaut identique à [capture].
  double get _barFill => capture;

  static List<Color> phaseGradient(int phase) => switch (phase) {
        1 => const [Color(0xFF86EFAC), Color(0xFF22C55E)], // Phase 1 : Vert
        2 => const [Color(0xFFFCD34D), Color(0xFFF97316)], // Phase 2 : Orange
        _ => const [Color(0xFFFCA5A5), Color(0xFFEF4444)], // Phase 3 : Rouge
      };

  static Color phaseAccent(int phase) => switch (phase) {
        1 => const Color(0xFF4ADE80),
        2 => const Color(0xFFFFA726),
        _ => const Color(0xFFFF5252),
      };

  void _triggerPhaseAnim(int newPhase) {
    _lastShownPhase = newPhase.toDouble();
    _phaseFlash = 1.0;
    g._showBanner('Phase $newPhase / $_totalPhases', 1.25, phaseAccent(newPhase));
    Feel.medium();
  }

  void _drawBar(Canvas canvas, double w, String hint) {
    const top = 96.0;
    final p = _currentPhase.clamp(1, max(1, _totalPhases)).toInt();
    if (p.toDouble() != _lastShownPhase && _totalPhases > 1) {
      if (p > _lastShownPhase) {
        _phaseFlash = 1.0;
      }
      _lastShownPhase = p.toDouble();
    }
    if (_phaseFlash > 0) _phaseFlash = max(0, _phaseFlash - 0.032);

    final accent = phaseAccent(p);
    g._text(canvas, fish.s.name, Offset(w / 2, top), size: 16, outline: true, center: true, color: accent);

    // Badge de phase unifié, toujours au même endroit au-dessus de la barre.
    if (_totalPhases > 1) {
      final scale = 1.0 + _phaseFlash * 0.25;
      canvas.save();
      canvas.translate(w - 60, top + 9);
      canvas.scale(scale);
      final badge = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 72, height: 20), const Radius.circular(10));
      canvas.drawRRect(badge, Paint()..color = accent.withValues(alpha: 0.28 + _phaseFlash * 0.45));
      canvas.drawRRect(badge, Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 1.5);
      g._text(canvas, 'Phase $p/$_totalPhases', const Offset(0, -1), size: 11, outline: true, center: true, color: const Color(0xFFFFFFFF));
      canvas.restore();
    }

    final bar = Rect.fromLTWH(24, top + 26, w - 48, 18);
    final k = _barFill.clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(12)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(9)), Paint()..color = const Color(0xFF16323D));
    if (k > 0.002) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * k, bar.height), const Radius.circular(9)),
          Paint()..shader = Gradient.linear(bar.topLeft, bar.bottomLeft, phaseGradient(p)));
    }
    if (_phaseFlash > 0.05) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar.inflate(3 + _phaseFlash * 4), const Radius.circular(12)),
        Paint()
          ..color = accent.withValues(alpha: _phaseFlash * 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
    g._text(canvas, _totalPhases > 1 ? 'Phase $p' : 'Capture', Offset(bar.center.dx, bar.top + 1), size: 12.5, outline: true, center: true);
    g._text(canvas, hint, Offset(w / 2, bar.bottom + 10), size: 13, outline: true, center: true, maxWidth: w - 40);
  }

  @override
  void up() {}
}

/// Une zone rouge : là où il va mordre. Un cercle blanc se referme dessus ; quand il touche le bord rouge, il mord.
class _RedZone {
  _RedZone(this.c, this.r, this.born, this.bite, {this.aimPlayer = false});
  Offset c;
  final double r, born, bite;
  final bool aimPlayer;
  bool spawned = false;
  bool done = false;
}

/// Boss moyens (200 à 350 m) : des zones rouges rondes, d'abord plusieurs d'un coup
/// puis l'une après l'autre, chacune avec son cercle qui se referme. Mordu une seule fois : il s'échappe.
/// Chaque vague esquivée fait monter la barre de capture (plus besoin de toucher le boss sonné).
class _RedZoneFight extends _HuntFight {
  _RedZoneFight(super.g, super.fish) {
    capture = (0.26 - 0.03 * _depthRank).clamp(0.17, 0.26);
    hook = Offset(g.size.x / 2, g.size.y * 0.55);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;

  /// 0 il tourne, 1 vague de zones.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_RedZone> zones = [];
  final List<(Offset, double, double)> _bites = [];
  Offset bossAt = Offset.zero;

  /// Rang de profondeur : 0 à 200 m, 1 à 250 m, 2 à 300 m, 3 à 350 m.
  int get _depthRank => ((fish.s.minDepth - 200) / 50).round().clamp(0, 3);

  Rect get _area => Rect.fromLTRB(20, 170, g.size.x - 20, g.size.y - 40);

  /// Temps entre l'apparition d'une zone et sa morsure (dynamique mais jouable).
  double get _fuse => max(0.68, 1.18 - 0.07 * _depthRank - 0.04 * waves);

  /// Où il nage, à sa place (il ne se téléporte jamais).
  Offset get _bossPos => Offset(g.size.x / 2 + sin(t * 0.65) * g.size.x * 0.25, g.size.y * 0.62 + sin(t * 1.15) * g.size.y * 0.1);

  @override
  void onSecondChance() {
    zones.clear();
    _bites.clear();
    state = 0;
    stateT = 0;
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(_area.left, _area.right), hook.dy.clamp(_area.top, _area.bottom));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
    stateT += dt;
    for (var i = _bites.length - 1; i >= 0; i--) {
      final (c, r, a) = _bites[i];
      if (a + dt > 0.35) {
        _bites.removeAt(i);
      } else {
        _bites[i] = (c, r, a + dt);
      }
    }
    bossAt = _bossPos;
    switch (state) {
      case 0:
        if (stateT > max(0.14, 0.34 - 0.03 * _depthRank - 0.02 * waves)) _startWave();
      case 1:
        for (final z in zones) {
          if (!z.spawned && stateT >= z.born) {
            z.spawned = true;
            if (z.aimPlayer) {
              // Met à jour la position du joueur au moment exact où le cercle apparaît.
              z.c = Offset(hook.dx.clamp(_area.left, _area.right), hook.dy.clamp(_area.top, _area.bottom));
            }
          }
          if (z.done || stateT < z.bite) continue;
          z.done = true;
          _bites.add((z.c, z.r, 0));
          Feel.medium();
          if ((hook - z.c).distance < z.r) {
            // Mordu une seule fois : il s'échappe.
            capture = 0;
            _bitten(tr('Croqué !', 'Bitten!'));
            break;
          }
        }
        if (capture > 0 && zones.every((z) => z.done)) {
          zones.clear();
          waves++;
          _gain(max(0.24, 0.30 - 0.015 * _depthRank), tr('Vague esquivée !', 'Wave dodged!'), hook - const Offset(0, 50));
          state = 0;
          stateT = 0;
        }
    }
    if (state == 0 || capture <= 0) _checkEnd();
  }

  /// Une vague : 10 à 15 ronds de tailles variées, 1 sur 2 visant la position réelle du joueur à son apparition.
  void _startWave() {
    state = 1;
    stateT = 0;
    zones.clear();
    final a = _area;
    final total = (10 + _depthRank + min(4, waves)).clamp(10, 15);
    final maxSimul = min(9, 6 + _depthRank);
    final first = min(maxSimul, 3 + _depthRank ~/ 2);
    final gap = max(0.11, 0.19 - 0.015 * _depthRank - 0.008 * waves);
    var bite = _fuse;
    for (var i = 0; i < total; i++) {
      final born = i < first ? 0.0 : (i - first + 1) * gap;
      bite = i < first ? _fuse + i * gap * 0.55 : max(bite + gap * 0.85, born + _fuse);
      // Tailles variées : petit, moyen ou grand cercle selon le rang dans la vague.
      final sizeTier = (i + waves) % 3;
      final rawR = switch (sizeTier) {
        0 => 36 + g.rng.nextDouble() * 10,
        1 => 54 + g.rng.nextDouble() * 12,
        _ => 72 + g.rng.nextDouble() * 14,
      };
      final r = min(a.width * 0.23, rawR);
      bool fits(Offset c, {double pad = 8}) =>
          zones.where((z) => z.born < bite && born < z.bite).every((z) => (z.c - c).distance > z.r + r + pad);
      final aimPlayer = i % 2 == 0;
      Offset? c;
      if (aimPlayer) {
        c = Offset(hook.dx.clamp(a.left, a.right), hook.dy.clamp(a.top, a.bottom));
      }
      for (var tries = 0; c == null && tries < 60; tries++) {
        final p = Offset(a.left + r * 0.6 + g.rng.nextDouble() * (a.width - r * 1.2), a.top + r * 0.6 + g.rng.nextDouble() * (a.height - r * 1.2));
        if (fits(p)) c = p;
      }
      // Si l'arène est très dense, on relâche la contrainte d'espacement pour garantir 10–15 ronds.
      c ??= Offset(a.left + r * 0.6 + g.rng.nextDouble() * (a.width - r * 1.2), a.top + r * 0.6 + g.rng.nextDouble() * (a.height - r * 1.2));
      zones.add(_RedZone(c, r, born, bite, aimPlayer: aimPlayer));
    }
    Feel.light();
  }

  @override
  void down(Offset p) => target = p;

  @override
  void move(Offset p) => target = p;

  @override
  void render(Canvas canvas, double w, double h) {
    // Il tourne dans l'ombre, toujours à sa place (saveLayer borné autour du boss).
    final bossLen = _len * 0.8;
    final bossRect = Rect.fromCenter(center: bossAt, width: bossLen * 1.2, height: bossLen * 1.1);
    canvas.saveLayer(bossRect, Paint()..color = const Color(0x66FFFFFF));
    g._drawBossFish(canvas, fish.s, bossAt, length: bossLen, dir: cos(t * 0.65) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
    canvas.restore();
    for (final z in zones) {
      if (z.done || stateT < z.born) continue;
      final k = ((stateT - z.born) / max(0.01, z.bite - z.born)).clamp(0.0, 1.0);
      final appear = Curves.easeOutBack.transform(((stateT - z.born) / 0.15).clamp(0.0, 1.0));
      canvas.drawCircle(z.c, z.r * appear, Paint()..color = Color.fromRGBO(255, 50, 40, 0.16 + 0.2 * k));
      canvas.drawCircle(
          z.c,
          z.r * appear,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Color.fromRGBO(255, 82, 82, k > 0.8 ? 0.6 + 0.4 * sin(t * 30) : 0.9));
      // Cercle extérieur qui se referme : quand il touche le rouge, ça mord.
      canvas.drawCircle(
          z.c,
          z.r + (1 - k) * z.r * 1.1,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xDDFFFFFF));
    }
    // Morsure : un éclair rouge qui s'efface.
    for (final (c, r, a) in _bites) {
      final k = a / 0.35;
      canvas.drawCircle(c, r * (1 + 0.15 * k), Paint()..color = Color.fromRGBO(255, 40, 30, 0.55 * (1 - k)));
    }
    _drawBar(canvas, w, tr('Sors des zones rouges avant que le cercle blanc les touche !', 'Leave the red zones before the white circle reaches them!'));
  }
}


/// Une ligne de charge : bande horizontale ou verticale que le boss traverse d'un bord à l'autre.
class _Lane {
  _Lane(this.vertical, this.pos, this.dir);
  final bool vertical;

  /// Centre de la bande (x si verticale, y si horizontale) et sens de la charge (+1 ou -1).
  final double pos, dir;
  double head = 0;
  bool hit = false;
}

/// Boss profonds (450 m et plus), les plus durs (choix de Romain) : il charge en ligne droite, d'en haut,
/// d'en bas, de gauche ou de droite. La ligne rouge s'affiche avant (0,5 s minimum à la fin), le boss
/// attend au bord, puis traverse. D'abord une ligne, puis 2, 3, 4 à la fois, toujours séparées et avec
/// une place libre. Mordu une fois : il s'échappe. Chaque vague esquivée le fatigue.
class _LaneFight extends _HuntFight {
  _LaneFight(super.g, super.fish) {
    capture = (0.15 - 0.03 * _depthRank).clamp(0.08, 0.15);
    hook = Offset(g.size.x / 2, g.size.y * 0.55);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;

  /// 0 repos, 1 lignes affichées, 2 charge.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_Lane> lanes = [];

  /// Rang de profondeur : 0 Hélicoprion (450 m), 1 Mosasaure (700 m), 2 Mégalodon (950 m).
  int get _depthRank => fish.s.minDepth >= 900 ? 2 : (fish.s.minDepth >= 650 ? 1 : 0);
  bool get _frenzy => capture >= 0.72;

  Rect get _area => Rect.fromLTRB(16, 160, g.size.x - 16, g.size.y - 30);
  double get _bodyLen => min(g.size.x * 0.55, 220);
  double get _band => max(56.0, _bodyLen * fishHeightRatio(fish.s)) + 20;

  /// Préavis lisible et réactif : au moins 0,72 s en normal, un peu plus court (0,55 s min) en Apex.
  double get _warn {
    final base = 1.22 - 0.08 * _depthRank - 0.045 * waves - (_frenzy ? 0.04 : 0);
    return _isApex ? max(0.55, base - 0.14) : max(0.72, base);
  }
  double get _speed => g.size.y * min(7.2, 2.0 + 0.30 * _depthRank + 0.38 * waves + (_frenzy ? 0.6 : 0));
  double get _rest => max(0.08, 0.42 - 0.045 * waves - (_frenzy ? 0.08 : 0));
  int get _count => min(5, 2 + (waves + _depthRank) ~/ 2 + (_frenzy ? 1 : 0));

  @override
  void onSecondChance() {
    lanes.clear();
    state = 0;
    stateT = 0;
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(_area.left, _area.right), hook.dy.clamp(_area.top, _area.bottom));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
    stateT += dt;
    switch (state) {
      case 0:
        if (stateT > _rest) _startWave();
      case 1:
        if (stateT >= _warn) {
          state = 2;
          stateT = 0;
          Feel.medium();
        }
      case 2:
        var allOut = true;
        for (final l in lanes) {
          l.head += _speed * dt;
          final span = l.vertical ? g.size.y : g.size.x;
          if (l.head - _bodyLen < span + 40) allOut = false;
          if (l.hit) continue;
          // Position de la gueule et de la queue le long de la bande.
          final along = l.vertical ? hook.dy : hook.dx;
          final across = l.vertical ? hook.dx : hook.dy;
          final a = l.dir > 0 ? along : span - along;
          if ((across - l.pos).abs() < _band / 2 && a < l.head && a > l.head - _bodyLen) {
            l.hit = true;
            capture = 0;
            _bitten(tr('Croqué !', 'Bitten!'));
          }
        }
        if (capture > 0 && allOut) {
          waves++;
          _gain((0.026 + 0.006 * lanes.length) - 0.003 * _depthRank, tr('Esquivé !', 'Dodged!'), hook - const Offset(0, 50));
          lanes.clear();
          state = 0;
          stateT = 0;
        }
    }
    if (state == 0 || capture <= 0) _checkEnd();
  }

  int _lastPattern = -1;

  /// Une vague : les 3-4 premières sont progressives (parallèles), puis tirage aléatoire parmi 4 patterns équivalents.
  void _startWave() {
    state = 1;
    stateT = 0;
    lanes.clear();
    final a = _area;
    void addAxis(bool vertical, int maxCount, bool aimHook) {
      final lo = vertical ? a.left : a.top, hi = vertical ? a.right : a.bottom;
      final slots = max(2, ((hi - lo) / _band).floor());
      final slotW = (hi - lo) / slots;
      final free = List.generate(slots, (i) => i)..shuffle(g.rng);
      final taken = <int>[];
      for (final pass in [true, false]) {
        for (final i in free) {
          if (taken.length >= min(maxCount, slots - 1) || taken.contains(i)) continue;
          if (pass && (taken.contains(i - 1) || taken.contains(i + 1))) continue;
          taken.add(i);
        }
      }
      if (aimHook && taken.isNotEmpty) {
        final hookSlot = (((vertical ? hook.dx : hook.dy) - lo) / slotW).floor().clamp(0, slots - 1);
        if (!taken.contains(hookSlot)) taken[0] = hookSlot;
      }
      for (final i in taken) {
        lanes.add(_Lane(vertical, lo + (i + 0.5) * slotW, g.rng.nextBool() ? 1 : -1));
      }
    }

    final introWaves = _depthRank >= 1 ? 3 : 4;
    if (waves < introWaves && !_frenzy) {
      // Début progressif : lignes parallèles sur un seul axe.
      addAxis(waves.isOdd, _count, true);
    } else {
      // Ensuite : tirage aléatoire parmi 4 patterns de difficulté équivalente (sans répétition immédiate).
      var pattern = g.rng.nextInt(4);
      if (pattern == _lastPattern) pattern = (pattern + 1 + g.rng.nextInt(3)) % 4;
      _lastPattern = pattern;
      switch (pattern) {
        case 0:
          // Grille croisée équilibrée.
          final hCount = max(1, _count ~/ 2);
          final vCount = max(1, _count - hCount);
          addAxis(false, hCount, true);
          addAxis(true, vCount, g.rng.nextBool());
        case 1:
          // Assaut parallèle dense sur un seul axe.
          addAxis(g.rng.nextBool(), min(5, _count + 1), true);
        case 2:
          // Croisement asymétrique (1 ligne d'un axe + rafale de l'autre).
          final mainVert = g.rng.nextBool();
          addAxis(mainVert, max(2, _count - 1), true);
          addAxis(!mainVert, 1, g.rng.nextBool());
        default:
          // Étau sur les deux bords + ligne ciblant l'hameçon.
          final vert = g.rng.nextBool();
          final lo = vert ? a.left : a.top, hi = vert ? a.right : a.bottom;
          final slots = max(3, ((hi - lo) / _band).floor());
          final slotW = (hi - lo) / slots;
          lanes.add(_Lane(vert, lo + 0.5 * slotW, g.rng.nextBool() ? 1 : -1));
          lanes.add(_Lane(vert, lo + (slots - 0.5) * slotW, g.rng.nextBool() ? 1 : -1));
          addAxis(!vert, max(1, _count - 2), true);
      }
    }
    Feel.light();
  }

  @override
  void down(Offset p) => target = p;

  @override
  void move(Offset p) => target = p;

  /// Point sur l'écran à une distance [d] du bord de départ de la ligne.
  Offset _at(_Lane l, double d) {
    final span = l.vertical ? g.size.y : g.size.x;
    final along = l.dir > 0 ? d : span - d;
    return l.vertical ? Offset(l.pos, along) : Offset(along, l.pos);
  }

  @override
  void render(Canvas canvas, double w, double h) {
    for (final l in lanes) {
      final k = state == 1 ? (stateT / _warn).clamp(0.0, 1.0) : 1.0;
      final band = l.vertical
          ? Rect.fromCenter(center: Offset(l.pos, h / 2), width: _band, height: h)
          : Rect.fromCenter(center: Offset(w / 2, l.pos), width: w, height: _band);
      canvas.drawRect(band, Paint()..color = Color.fromRGBO(255, 50, 40, state == 2 ? 0.18 : 0.14 + 0.22 * k));
      final edge = Paint()
        ..color = Color.fromRGBO(255, 82, 82, state == 1 && k > 0.7 ? 0.6 + 0.4 * sin(t * 30) : 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawRect(band, edge);
      // Flèches dans le sens de la charge.
      if (state == 1) {
        final arrow = Paint()
          ..color = Color.fromRGBO(255, 120, 100, 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        final span = l.vertical ? h : w;
        for (var i = 1; i < 4; i++) {
          final c = _at(l, span * i / 4 + ((t * 120) % 40));
          final f = Offset(l.vertical ? 0 : l.dir * 12.0, l.vertical ? l.dir * 12.0 : 0);
          final side = Offset(l.vertical ? 14 : 0, l.vertical ? 0 : 14);
          canvas.drawPath(Path()..moveTo((c - f + side).dx, (c - f + side).dy)..lineTo(c.dx, c.dy)..lineTo((c - f - side).dx, (c - f - side).dy), arrow);
        }
      }
      // Le boss : au bord pendant le préavis (on le voit arriver), puis il traverse.
      final head = state == 1 ? _bodyLen * 0.45 * Curves.easeOut.transform(k) : l.head;
      final centre = _at(l, head - _bodyLen / 2);
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      if (l.vertical) canvas.rotate(l.dir > 0 ? pi / 2 : -pi / 2);
      g._drawBossFish(canvas, fish.s, Offset.zero,
          length: _bodyLen, dir: l.vertical ? 1 : (l.dir > 0 ? 1 : -1), wobble: t * 10, variant: fish.variant, showMouth: false);
      canvas.restore();
    }
    _drawBar(canvas, w, tr('Il charge en ligne droite : sors des lignes rouges !', 'It charges in a straight line: leave the red lines!'));
  }
}
