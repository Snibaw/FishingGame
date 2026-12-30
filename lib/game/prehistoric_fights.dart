
part of 'dive_game.dart';

/// Un combat de boss en cours (monde 1 : points faibles et rafale ; mer préhistorique : poursuite, zones rouges).
abstract class _Fight {
  double get capture;
  set capture(double v);

  /// À plusieurs (lib/game/team_dive.dart) : le doigt guide en continu (la moyenne des doigts posés), ou un seul
  /// joueur à la fois tient le geste, ou le toucher compte où qu'il soit (deux touches au même instant n'en font
  /// qu'une). Sinon, chaque toucher compte.
  bool get steered;
  bool get exclusive;
  bool get anywhere;
  void update(double dt);
  void render(Canvas canvas, double w, double h);
  void down(Offset p);
  void move(Offset p);
  void up();

  /// Où un bon joueur aurait le doigt en ce moment (null : levé). Ne sert qu'aux essais automatiques.
  Offset? ideal();

  /// Ce qu'il faut faire, en une courte phrase : lue avant le combat, puis gardée sous la jauge.
  String get brief;

  /// La consigne a été touchée : les combats qui attendaient un premier appui démarrent.
  void arm();
}

/// Base des combats de la mer préhistorique : « on est chassé ». Une barre de capture comme
/// dans le monde 1 (pleine : il est pris, vide : il s'échappe), et aucune carte ne les rend plus faciles.
abstract class _HuntFight implements _Fight {
  _HuntFight(this.g, this.fish) : startY = g.hookY;

  final DiveGame g;
  final SwimmingFish fish;
  final double startY;
  @override
  double capture = 0.35;
  double t = 0, shake = 0;

  /// La consigne sous la jauge (elle peut changer en cours de combat), et celle d'avant le combat.
  String get _hint;
  @override
  String get brief => _hint;
  @override
  void arm() {}

  @override
  bool get steered => false;
  @override
  bool get exclusive => false;
  @override
  bool get anywhere => false;

  double get _len => min(g.size.x * 0.8, 320);

  /// Endurance du boss : les gains et les fuites de la barre sont divisés par elle, le combat dure d'autant plus.
  /// Les erreurs le sont moins, sinon un long combat les pardonnerait toutes.
  late final double _stamina = bossStaminaOf(fish.s) * g.stats.cards.bossEase;

  bool get _isApex => fish.s.boss && g.stats.apexMode;

  /// La difficulté suit la barre de capture, jamais le temps : 0 tant qu'elle est presque vide (facile),
  /// 1 quand elle est pleine (dur).
  double get _pressure => ((capture - 0.3) / 0.7).clamp(0.0, 1.0);

  /// Cran de difficulté, de 0 à [n], selon la barre.
  int _ramp(int n) => (_pressure * n).round();

  /// Un mini-jeu est en cours : on le laisse finir avant de capturer le boss.
  bool get _midRound => false;

  /// Ajoute à la barre, sans dépasser le plein : une erreur ensuite la fait redescendre.
  void _fill(double x) => capture = min(1.0, capture + x * g.coopGain);

  void _common(double dt) {
    t += _isApex ? dt * 1.32 : dt;
    if (shake > 0) shake -= dt;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
  }

  void _gain(double x, String text, Offset at) {
    _fill((_isApex ? x * 0.78 : x) / _stamina);
    g._floaters.add(_Floater(text, at.dx, at.dy + g.camY, const Color(0xFFFFD166), big: true));
    Feel.medium();
  }

  /// Erreurs du combat : sans aucune, il rapporte une étoile.
  int errors = 0;

  void _hurt(double x) => capture -= x * g.hurtMult / sqrt(bossStaminaOf(fish.s));

  /// Aucune faute : un poisson ordinaire est alors une prise parfaite.
  bool get spotless => errors == 0;

  /// La barre fuit toute seule de cette part. Une fois pleine, elle tient jusqu'à la fin du mini-jeu.
  void _leak(double x) {
    if (capture < 1) capture -= x * g.drainMult / _stamina;
  }

  /// Mer préhistorique : une seule touche d'un boss et c'est perdu (une carte Seconde chance sauve encore).
  bool get _fatal => fish.s.boss && fish.s.world == 1;
  bool _dead = false;

  /// Le dernier coup reçu (son heure, et le joueur en cause quand le combat le sait).
  double _struckT = -1;
  String? _struckBy;

  void _struck([String? by]) {
    _struckT = t;
    _struckBy = by;
  }

  void _bitten(String text) {
    _struck();
    if (_fatal) _dead = true;
    errors++;
    _hurt(_isApex ? 0.25 : 0.20);
    shake = 0.5;
    g.flash = max(g.flash, 0.3);
    g._floaters.add(_Floater(text, g.hookX, g.hookY - 30, const Color(0xFFFF5252), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond);
  }

  /// Ce doigt compte-t-il ? [kind] : « d » posé, « m » glissé, « u » levé ; [id] null : tous levés d'un coup
  /// (pause). Les combats où l'on tire un fil n'écoutent qu'un doigt.
  bool takes(String kind, Offset p, int? id) => true;

  /// Réinitialise les dangers en cours lorsqu'une Seconde chance sauve le joueur.
  void onSecondChance() {}

  /// Barre rendue par une Seconde chance. Les combats qui comptent des coups (X sur Y) gardent leur compte.
  double get _secondBar => 0.45;

  /// Perdu : les prises déjà au bout de la ligne restent (sinon tout est relâché).
  bool get _keepsCatches => false;

  /// Fin du combat : renvoie true si c'est terminé.
  bool _checkEnd() {
    if (_dead) {
      _dead = false;
      capture = 0;
    }
    if (capture >= 1 && !_midRound) {
      g._bossOver(fish, won: true, errors: errors);
      if (fish.s.boss) {
        g._boss = _LandFight(g, fish, this);
        return true;
      }
      g._boss = null;
      g.flash = 0.8;
      Feel.heavy();
      Feel.play(Sfx.ferre);
      if (spotless) g._perfectCatch();
      g._showMastery(fish.s);
      g.hooked = null;
      g._showBanner(tr('Ferré !', 'Caught!'), 1.4, const Color(0xFFFFD166));
      g.phase = DivePhase.ascending;
      return true;
    }
    if (capture <= 0) {
      if (g.secondChancesLeft > 0 && !_isApex) {
        g.secondChancesLeft--;
        g.secondChanceUsed = true;
        capture = _secondBar;
        onSecondChance();
        Feel.heavy();
        Feel.play(Sfx.ferre);
        g._showBanner(tr('Seconde chance !', 'Second chance!'), 1.8, const Color(0xFFFFD166));
        return false;
      }
      g._bossOver(fish, won: false, errors: errors);
      g._boss = null;
      for (final f in g.caughtFish) {
        if (!_keepsCatches || f == fish) g._release(f);
      }
      g.caughtFish.removeWhere((f) => !_keepsCatches || f == fish);
      g.hooked = null;
      Feel.heavy();
      Feel.play(Sfx.echappe);
      // La faute n'est donnée que si c'est un coup qui a tout fait perdre, pas le temps ni la barre qui fuit.
      final who = t - _struckT < 0.15 ? g.culprit(_struckBy) : null;
      if (who == null) {
        g._showBanner(tr('Il s\'est échappé…', 'It got away…'), 2.2, const Color(0xFFFF8A80));
      } else {
        g._showBanner(tr('C\'est la faute de $who !', 'It\'s $who\'s fault!'), 3.5, const Color(0xFFFF8A80));
      }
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

  void _drawBar(Canvas canvas, double w) {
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
      final badge = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 76, height: 22), const Radius.circular(11));
      canvas.drawRRect(badge, Paint()..color = accent.withValues(alpha: 0.28 + _phaseFlash * 0.45));
      canvas.drawRRect(badge, Paint()..color = accent..style = PaintingStyle.stroke..strokeWidth = 1.5);
      g._text(canvas, 'Phase $p/$_totalPhases', const Offset(0, -7.5), size: 11, outline: true, center: true, color: const Color(0xFFFFFFFF));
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
    // Pendant l'écran noir de la consigne, c'est elle qui monte jusqu'ici.
    if (g._brief?.live ?? true) g._text(canvas, _hint, Offset(w / 2, _BossFight.hintTop), size: _BossFight.hintSize, bold: true, outline: true, center: true, maxWidth: w - 40);
  }

  @override
  void up() {}

  @override
  Offset? ideal() => null;
}

/// Combats où l'hameçon suit le doigt dans tout l'écran, pour esquiver.
abstract class _ArenaFight extends _HuntFight {
  @override
  bool get steered => true;
  _ArenaFight(super.g, super.fish) {
    hook = target = Offset(g.size.x / 2, g.size.y * 0.55);
    camY0 = g.hookY - g.size.y * 0.55;
  }

  late Offset hook, target;
  late double camY0;
  static const _dragGain = 1.25;

  /// Ancrage du doigt de chaque joueur ('' pour l'hôte) : un simple appui ne téléporte jamais l'hameçon.
  final Map<String, Offset> _last = {};
  int? _owner;

  Rect get _area => Rect.fromLTRB(20, 170, g.size.x - 20, g.size.y - 40);
  Offset _inside(Offset p) => Offset(p.dx.clamp(_area.left, _area.right), p.dy.clamp(_area.top, _area.bottom));

  void _follow(double dt) {
    g.camY = camY0;
    hook = _inside(hook + (target - hook) * min(1.0, dt * 20));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;
  }

  @override
  bool takes(String kind, Offset p, int? id) {
    if (id == null) {
      _owner = null;
      return true;
    }
    if (kind == 'd') {
      if (_owner != null && _owner != id) return false;
      _owner = id;
      return true;
    }
    if (_owner != null && _owner != id) return false;
    if (kind == 'u') _owner = null;
    return true;
  }

  @override
  void down(Offset p) => _last[g.fightWho] = p;

  @override
  void move(Offset p) {
    final prev = _last[g.fightWho];
    _last[g.fightWho] = p;
    if (prev == null) return;
    target = _inside(target + (p - prev) * _dragGain);
  }

  @override
  void up() => _last.remove(g.fightWho);

  /// Danger d'un endroit dans l'instant qui vient, de 0 (sûr) à 1 (mordu).
  double risk(Offset p);

  /// Convertit une position d'hameçon souhaitée en position du doigt pour le déplacement relatif.
  Offset _aimFinger(Offset desired) {
    final from = _last[g.fightWho];
    return from == null ? desired : from + (desired - target) / _dragGain;
  }

  @override
  Offset? ideal() {
    final a = _area;
    var best = hook, bestScore = risk(hook);
    for (var i = 0; i <= 10; i++) {
      for (var j = 0; j <= 16; j++) {
        final p = Offset(a.left + a.width * i / 10, a.top + a.height * j / 16);
        final score = risk(p) + 0.4 * risk(Offset.lerp(hook, p, 0.5)!) + (p - hook).distance / 4000;
        if (score < bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    return _aimFinger(best);
  }
}

/// Une zone rouge : là où il va mordre. Un cercle blanc se referme dessus ; quand il touche le bord rouge, il mord.
class _RedZone {
  _RedZone(this.c, this.r, this.born, this.bite, {this.aimed = false, this.pair});
  Offset c;
  final double r, born, bite;

  /// Vise le joueur au moment où elle apparaît ; [pair] : deuxième pince, posée du côté où il voudrait fuir.
  final bool aimed;
  final _RedZone? pair;
  bool spawned = false;
  bool done = false;
}

/// Monde 2, premier palier : des zones rouges, par salves de deux à quatre, avec leur cercle qui se referme.
/// L'anomalocaris accélère de salve en salve, le scorpion frappe toujours des deux pinces,
/// le dunkleosteus mord une zone énorme. Une morsure et il s'échappe.
class _RedZoneFight extends _ArenaFight {
  _RedZoneFight(super.g, super.fish) {
    capture = 0.36;
  }

  /// 0 il tourne, 1 vague de zones.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_RedZone> zones = [];
  final List<(Offset, double, double)> _bites = [];
  Offset bossAt = Offset.zero;

  int get _kind => bossRank(fish.s).clamp(0, 2);

  /// Temps entre l'apparition d'une zone et sa morsure.
  double get _fuse => max(0.7, const [1.2, 1.12, 1.05][_kind] - 0.05 * _ramp(7));

  @override
  bool get _midRound => state == 1;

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
  double risk(Offset p) {
    var r = 0.0;
    for (final z in zones) {
      if (z.done || stateT < z.born) continue;
      if ((p - z.c).distance < z.r + 12) r = max(r, 1 - (z.bite - stateT) * 0.3);
    }
    return r;
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_isApex) dt *= 1.2;
    _follow(dt);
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
        if (stateT > max(0.2, 0.6 - 0.05 * _ramp(7))) _startWave();
      case 1:
        for (final z in zones) {
          if (!z.spawned && stateT >= z.born) {
            z.spawned = true;
            if (z.aimed) z.c = _inside(hook);
            final other = z.pair;
            if (other != null) {
              // De l'autre côté du joueur, vers le milieu de l'écran : là où il a de la place pour fuir.
              final away = Offset(g.size.x / 2, g.size.y * 0.55) - other.c;
              final dir = away.distance < 30 ? Offset.fromDirection(g.fightRng.nextDouble() * 2 * pi) : away / away.distance;
              z.c = _inside(other.c + dir * (z.r + other.r + 34));
            }
          }
          if (z.done || stateT < z.bite) continue;
          z.done = true;
          _bites.add((z.c, z.r, 0));
          Feel.medium();
          if ((hook - z.c).distance < z.r) {
            _bitten(tr('Croqué !', 'Bitten!'));
            _hurt(0.05);
          }
        }
        if (zones.every((z) => z.done)) {
          zones.clear();
          waves++;
          _gain(0.115, tr('Vague esquivée !', 'Wave dodged!'), hook - const Offset(0, 50));
          state = 0;
          stateT = 0;
        }
    }
    _checkEnd();
  }

  void _startWave() {
    state = 1;
    stateT = 0;
    zones.clear();
    final level = _ramp(7);
    final a = _area;
    Offset anywhere(double r) => Offset(a.left + r * 0.5 + g.fightRng.nextDouble() * (a.width - r), a.top + r * 0.5 + g.fightRng.nextDouble() * (a.height - r));
    final volleys = _kind == 2 ? 3 : 3 + min(2, level ~/ 2);
    final gap = _fuse * (_kind == 0 ? max(0.5, 0.86 - 0.05 * level) : (_kind == 1 ? 0.8 : 0.78));
    for (var v = 0; v < volleys; v++) {
      final born = v * gap, bite = born + _fuse;
      switch (_kind) {
        case 0:
          final n = level < 2 ? 2 : (level < 5 ? 3 : 4);
          for (var i = 0; i < n; i++) {
            final r = 54.0 + g.fightRng.nextDouble() * 24;
            zones.add(_RedZone(anywhere(r), r, born + i * 0.05, bite + i * 0.05, aimed: i == 0));
          }
        case 1:
          final r = 66.0 + g.fightRng.nextDouble() * 12;
          final first = _RedZone(anywhere(r), r, born, bite, aimed: true);
          zones
            ..add(first)
            ..add(_RedZone(anywhere(r), r, born, bite, pair: first));
          if (level >= 3) zones.add(_RedZone(anywhere(50), 50, born + 0.2, bite + 0.2));
        default:
          // Une seule gueule, énorme : il faut partir tout de suite.
          zones.add(_RedZone(anywhere(100), min(a.width * 0.42, 150) + min(16, level * 4), born, bite, aimed: true));
          if (level >= 2) zones.add(_RedZone(anywhere(48), 48, born + 0.15, bite + 0.15));
      }
    }
    Feel.light();
  }

  @override
  String get _hint => _kind == 2
      ? tr('Sa gueule est énorme : sors vite du cercle rouge', 'Huge jaws: get out of the red circle fast')
      : tr('Sors des cercles rouges avant la morsure', 'Leave the red circles before the bite');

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
    _drawBar(canvas, w);
  }
}


/// Une ligne de charge : bande horizontale ou verticale que le boss traverse d'un bord à l'autre.
class _Lane {
  _Lane(this.vertical, this.pos, this.dir);
  final bool vertical;

  /// Centre de la bande (x si verticale, y si horizontale) et sens de la charge (+1 ou -1).
  final double pos, dir;
  double head = 0;

  /// Moment où elle est apparue pendant le préavis.
  double born = 0;
  bool hit = false;
}

/// Monde 2, deuxième palier : il charge en ligne droite, d'en haut, d'en bas, de gauche ou de droite.
/// La ligne rouge s'affiche avant (0,5 s minimum à la fin), le boss attend au bord, puis traverse.
/// D'abord une ligne, puis 2, 3, 4 à la fois, toujours séparées et avec une place libre.
/// L'orthocône prend des lignes très larges, le sillage de l'archelon reste dangereux, la dernière ligne
/// du liopleurodon vise le joueur, le kronosaure enchaîne deux vagues sans pause.
class _LaneFight extends _ArenaFight {
  _LaneFight(super.g, super.fish) {
    capture = 0.3;
  }

  /// 0 repos, 1 lignes affichées, 2 charge.
  int state = 0;
  double stateT = 0;
  int waves = 0;
  final List<_Lane> lanes = [];

  /// 0 orthocône, 1 archelon, 2 liopleurodon, 3 kronosaure.
  int get _kind => (bossRank(fish.s) - 3).clamp(0, 3);
  int get _depthRank => _kind ~/ 2;
  bool get _frenzy => capture >= 0.72;

  /// Sillages encore dangereux (archelon), et dernière ligne qui vise le joueur (liopleurodon).
  final List<(Rect, double)> _wakes = [];
  static const _wakeTime = 3.0, _lateWarn = 0.62;
  bool _aimedLast = false;

  /// Deuxième vague du kronosaure : elle part sans souffler.
  bool get _chained => _kind == 3 && waves.isOdd;

  @override
  Rect get _area => Rect.fromLTRB(16, 160, g.size.x - 16, g.size.y - 30);
  double get _bodyLen => min(g.size.x * 0.55, 220);
  double get _band => max(56.0, _bodyLen * fishHeightRatio(fish.s)) * (_kind == 0 ? 1.35 : 1) + 20;

  /// Préavis lisible et réactif : au moins 0,72 s en normal, un peu plus court (0,55 s min) en Apex.
  double get _warn {
    final base = 1.22 - 0.08 * _depthRank - 0.045 * _ramp(12) - (_frenzy ? 0.04 : 0);
    return (_isApex ? max(0.55, base - 0.14) : max(0.72, base)) * (_chained ? 0.85 : 1) + (_kind == 2 ? 0.3 : 0);
  }
  double get _speed => g.size.y * min(7.2, 2.0 + 0.30 * _depthRank + 0.38 * _ramp(12) + (_frenzy ? 0.6 : 0)) * (_kind == 1 ? 0.5 : 1);
  double get _rest => _chained ? 0 :  max(0.08, 0.42 - 0.045 * _ramp(12) - (_frenzy ? 0.08 : 0));

  @override
  bool get _midRound => state != 0;
  int get _count => _kind == 1 ? min(2, 1 + _ramp(12) ~/ 3) : min(_kind == 0 ? 3 : 4, 2 + (_ramp(12) + _depthRank) ~/ 2 + (_frenzy ? 1 : 0));

  @override
  void onSecondChance() {
    lanes.clear();
    _wakes.clear();
    state = 0;
    stateT = 0;
  }

  Rect _bandOf(_Lane l) => l.vertical
      ? Rect.fromCenter(center: Offset(l.pos, g.size.y / 2), width: _band, height: g.size.y)
      : Rect.fromCenter(center: Offset(g.size.x / 2, l.pos), width: g.size.x, height: _band);

  @override
  double risk(Offset p) {
    if (_wakes.any((w) => w.$1.inflate(8).contains(p))) return 1;
    return lanes.any((l) => _bandOf(l).inflate(8).contains(p)) ? 0.8 : 0;
  }

  @override
  void update(double dt) {
    _common(dt);
    _follow(dt);
    stateT += dt;
    for (var i = _wakes.length - 1; i >= 0; i--) {
      final (r, left) = _wakes[i];
      if (left - dt <= 0) {
        _wakes.removeAt(i);
        continue;
      }
      _wakes[i] = (r, left - dt);
      // Un temps pour en ressortir, si on est revenu juste derrière lui.
      if (left < _wakeTime - 0.45 && left > 0.25 && r.contains(hook)) {
        _wakes.clear();
        _bitten(tr('Pris dans son sillage !', 'Caught in its wake!'));
        break;
      }
    }
    switch (state) {
      case 0:
        if (stateT > _rest) _startWave();
      case 1:
        if (_kind == 2 && !_aimedLast && stateT >= _warn - _lateWarn) {
          // La dernière ligne vise toujours l'endroit où se trouve le joueur.
          _aimedLast = true;
          final vertical = g.fightRng.nextBool();
          lanes.add(_Lane(vertical, vertical ? hook.dx : hook.dy, g.fightRng.nextBool() ? 1 : -1)..born = stateT);
          Feel.medium();
        }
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
            _bitten(tr('Croqué !', 'Bitten!'));
            _hurt(0.1);
          }
        }
        if (capture > 0 && allOut) {
          waves++;
          if (_kind == 1) {
            // L'ancien sillage s'efface quand le nouveau arrive : il reste toujours un passage.
            for (final (i, (r, left)) in _wakes.indexed) {
              _wakes[i] = (r, min(left, 0.25));
            }
            _wakes.addAll([for (final l in lanes) (_bandOf(l), _wakeTime)]);
          }
          _gain(0.056 + 0.006 * lanes.length, tr('Esquivé !', 'Dodged!'), hook - const Offset(0, 50));
          lanes.clear();
          state = 0;
          stateT = 0;
        }
    }
    _checkEnd();
  }

  int _lastPattern = -1;

  /// Une vague : les 3-4 premières sont progressives (parallèles), puis tirage aléatoire parmi 4 patterns équivalents.
  void _startWave() {
    state = 1;
    stateT = 0;
    lanes.clear();
    _aimedLast = false;
    final a = _area;
    void addAxis(bool vertical, int maxCount, bool aimHook) {
      final lo = vertical ? a.left : a.top, hi = vertical ? a.right : a.bottom;
      final slots = max(2, ((hi - lo) / _band).floor());
      final slotW = (hi - lo) / slots;
      final free = List.generate(slots, (i) => i)..shuffle(g.fightRng);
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
        lanes.add(_Lane(vertical, lo + (i + 0.5) * slotW, g.fightRng.nextBool() ? 1 : -1));
      }
    }

    if (_kind == 1) {
      // Archelon : un axe puis l'autre, pour toujours laisser une place entre les sillages.
      addAxis(waves.isOdd, _count, true);
      Feel.light();
      return;
    }
    final introWaves = _depthRank >= 1 ? 3 : 4;
    if (_ramp(12) < introWaves && !_frenzy) {
      // Début progressif : lignes parallèles sur un seul axe.
      addAxis(waves.isOdd, _count, true);
    } else {
      // Ensuite : tirage aléatoire parmi 4 patterns de difficulté équivalente (sans répétition immédiate).
      var pattern = g.fightRng.nextInt(4);
      if (pattern == _lastPattern) pattern = (pattern + 1 + g.fightRng.nextInt(3)) % 4;
      _lastPattern = pattern;
      switch (pattern) {
        case 0:
          // Grille croisée équilibrée.
          final hCount = max(1, _count ~/ 2);
          final vCount = max(1, _count - hCount);
          addAxis(false, hCount, true);
          addAxis(true, vCount, g.fightRng.nextBool());
        case 1:
          // Assaut parallèle dense sur un seul axe.
          addAxis(g.fightRng.nextBool(), min(5, _count + 1), true);
        case 2:
          // Croisement asymétrique (1 ligne d'un axe + rafale de l'autre).
          final mainVert = g.fightRng.nextBool();
          addAxis(mainVert, max(2, _count - 1), true);
          addAxis(!mainVert, 1, g.fightRng.nextBool());
        default:
          // Étau sur les deux bords + ligne ciblant l'hameçon.
          final vert = g.fightRng.nextBool();
          final lo = vert ? a.left : a.top, hi = vert ? a.right : a.bottom;
          final slots = max(3, ((hi - lo) / _band).floor());
          final slotW = (hi - lo) / slots;
          lanes.add(_Lane(vert, lo + 0.5 * slotW, g.fightRng.nextBool() ? 1 : -1));
          lanes.add(_Lane(vert, lo + (slots - 0.5) * slotW, g.fightRng.nextBool() ? 1 : -1));
          addAxis(!vert, max(1, _count - 2), true);
      }
    }
    Feel.light();
  }

  /// Point sur l'écran à une distance [d] du bord de départ de la ligne.
  Offset _at(_Lane l, double d) {
    final span = l.vertical ? g.size.y : g.size.x;
    final along = l.dir > 0 ? d : span - d;
    return l.vertical ? Offset(l.pos, along) : Offset(along, l.pos);
  }

  @override
  String get _hint => switch (_kind) {
        1 => tr('Évite le rouge : il reste après son passage', 'Avoid red: it stays after it passes'),
        2 => tr('Évite le rouge. Le dernier couloir te vise !', 'Avoid red. The last lane aims at you!'),
        3 => tr('Évite le rouge. Deux vagues à la suite !', 'Avoid red. Two waves in a row!'),
        _ => tr('Couloir rouge ? Glisse ailleurs !', 'Red lane? Slide away!'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    for (final (r, left) in _wakes) {
      final a = min(1.0, left / 0.5);
      canvas.drawRect(r, Paint()..color = const Color(0xFFFF3228).withValues(alpha: 0.26 * a));
      for (var i = 0; i < 14; i++) {
        final p = r.width > r.height ? Offset(r.left + r.width * ((i * 0.37 + t * 0.07) % 1), r.top + r.height * ((i * 0.61) % 1)) : Offset(r.left + r.width * ((i * 0.61) % 1), r.top + r.height * ((i * 0.37 - t * 0.07) % 1));
        canvas.drawCircle(p, 4 + i % 3 * 3, Paint()..color = const Color(0xFFFFB4A8).withValues(alpha: 0.45 * a));
      }
    }
    for (final l in lanes) {
      final k = state == 1 ? ((stateT - l.born) / max(0.01, _warn - l.born)).clamp(0.0, 1.0) : 1.0;
      final band = _bandOf(l);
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
    _drawBar(canvas, w);
  }
}
