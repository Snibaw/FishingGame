part of 'dive_game.dart';

/// Monde 2, troisième palier : la traque. Il nage derrière, en grand, et refait exactement le chemin du joueur
/// avec une seconde de retard, puis de moins en moins. S'arrêter ou repasser au même endroit, c'est se faire mordre.
/// Ses écailles dorées flottent un peu partout : les attraper l'épuise, et force à bouger.
/// L'hélicoprion laisse des scies derrière lui, le mégalodon te fonce parfois dessus, le mosasaure accélère trois fois.
class _TrackerFight extends _ArenaFight {
  _TrackerFight(super.g, super.fish) {
    capture = 0.3;
    _head = Offset(g.size.x / 2, g.size.y + 160);
  }

  /// Chemin du joueur : (moment, endroit).
  final List<(double, Offset)> _path = [];
  double _clock = 0;
  late Offset _head;
  Offset _dirV = const Offset(0, -1);
  double _lagNow = 1.5, _safe = 1.4;

  final List<(Offset, double)> _scales = [];
  double _nextScale = 1.0;

  /// Scies de l'hélicoprion : (endroit, temps restant).
  final List<(Offset, double)> _saws = [];
  double _nextSaw = 2.5;

  /// Ruée du mégalodon ou accélération du mosasaure : prévenu, puis en cours.
  double _warnT = 0, _rush = 0, _nextCut = 4;
  int _rushes = 0;

  bool get _drops => fish.s.id == 'boss_helicoprion';
  bool get _cuts => fish.s.id == 'boss_megalodon';
  bool get _speeds => fish.s.id == 'boss_mosasaure';

  /// Il traque en ce moment (la gueule du dernier palier met la traque en pause).
  bool get _chasing => true;

  /// Durée du combat : à 2, la barre se remplit deux fois moins vite (Romain, 30/12 : bien trop court).
  double get _long => 2;

  /// Ce qu'une écaille rend à la barre.
  double get _scaleGain => (_drops ? 0.17 : (_speeds ? 0.13 : 0.115)) / _long;

  double get _lag => max(0.52, 1.02 - 0.42 * capture - (_isApex ? 0.08 : 0));
  double get _drawLen => min(g.size.x * 0.6, 240);

  Offset _pathAt(double time) {
    if (_path.isEmpty) return hook;
    for (var i = _path.length - 1; i > 0; i--) {
      final (t0, a) = _path[i - 1];
      final (t1, b) = _path[i];
      if (time >= t0) return Offset.lerp(a, b, t1 == t0 ? 1 : ((time - t0) / (t1 - t0)).clamp(0.0, 1.0))!;
    }
    return _path.first.$2;
  }

  @override
  void onSecondChance() {
    _saws.clear();
    _lagNow = 1.6;
    _safe = 1.5;
    _rush = _warnT = 0;
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_isApex) dt *= 1.12;
    _follow(dt);
    _clock += dt;
    _path.add((_clock, hook));
    while (_path.length > 2 && _path[1].$1 < _clock - 3) {
      _path.removeAt(0);
    }
    if (_safe > 0) _safe -= dt;
    if (_chasing) _chase(dt);
    for (var i = _saws.length - 1; i >= 0; i--) {
      final (p, left) = _saws[i];
      if (left <= dt) {
        _saws.removeAt(i);
      } else {
        _saws[i] = (p, left - dt);
        if (_safe <= 0 && left < 3.7 && (p - hook).distance < 27) _caught(tr('Une scie !', 'A saw!'));
      }
    }
    _checkEnd();
  }

  void _chase(double dt) {
    _fill(dt * 0.006 / _long);
    // Il revient peu à peu sur nos talons.
    final wanted = _rush > 0 && _speeds ? 0.42 : _lag;
    _lagNow += (wanted - _lagNow).clamp(-0.45 * dt, 0.9 * dt);
    if (_warnT > 0) {
      _warnT -= dt;
      if (_warnT <= 0) _rush = _cuts ? 0.9 : 1.9;
    } else if (_rush > 0) {
      _rush -= dt;
    } else if (_cuts) {
      _nextCut -= dt;
      if (_nextCut <= 0 && _safe <= 0) {
        _nextCut = 3.6 + g.fightRng.nextDouble() * 1.6;
        _warnT = 0.55;
        Feel.medium();
        g._showBanner(tr('Il te fonce dessus !', 'It charges at you!'), 0.9, const Color(0xFFFF8A65));
      }
    } else if (_speeds && _rushes < 3 && capture > 0.42 + 0.18 * _rushes) {
      _rushes++;
      _warnT = 0.6;
      Feel.heavy();
      g._showBanner(tr('Il accélère !', 'It speeds up!'), 1.1, const Color(0xFFFF5252));
    }
    // Il glisse vers sa place, il ne saute jamais.
    final cutting = _cuts && _rush > 0;
    final to = cutting ? hook : _pathAt(_clock - _lagNow);
    final d = to - _head;
    final step = min(d.distance, (cutting ? 430.0 : 1500.0) * dt);
    if (d.distance > 0.5) {
      _head += d / d.distance * step;
      if (step > 0.4) _dirV = Offset.lerp(_dirV, d / d.distance, min(1, dt * 9))!;
    }
    if (_drops) {
      _nextSaw -= dt;
      if (_nextSaw <= 0) {
        _nextSaw = max(0.9, 1.5 - 0.6 * capture);
        _saws.add((_head, 4.2));
      }
    }
    if (_safe <= 0 && (_head - hook).distance < 36) _caught(tr('Croqué !', 'Bitten!'));
    _nextScale -= dt;
    if (_scales.length < 2 && _nextScale <= 0) {
      _nextScale = 0.75;
      var best = hook;
      for (var i = 0; i < 20; i++) {
        final p = Offset(_area.left + 20 + g.fightRng.nextDouble() * (_area.width - 40), _area.top + 20 + g.fightRng.nextDouble() * (_area.height - 40));
        final free = _saws.every((s) => (s.$1 - p).distance > 60) && _scales.every((s) => (s.$1 - p).distance > 120);
        if (free && (p - hook).distance > (best - hook).distance) best = p;
        if (free && (p - hook).distance > 190) break;
      }
      if (best != hook) _scales.add((best, 6));
    }
    for (var i = _scales.length - 1; i >= 0; i--) {
      final (p, left) = _scales[i];
      if ((p - hook).distance < 38) {
        _scales.removeAt(i);
        _gain(_scaleGain, tr('Écaille !', 'Scale!'), p - const Offset(0, 26));
        Feel.play(Sfx.ferre, volume: 0.4);
      } else if (left <= dt) {
        _scales.removeAt(i);
      } else {
        _scales[i] = (p, left - dt);
      }
    }
  }

  /// Mordu : il lâche du terrain un instant, le temps de repartir.
  void _caught(String text) {
    _bitten(text);
    _hurt(0.06);
    _safe = 1.5;
    _rush = _warnT = 0;
    _lagNow = min(1.7, _lagNow + 0.5);
  }

  @override
  double risk(Offset p) => 0;

  @override
  Offset? ideal() {
    // En rond, en changeant de rayon (ou de sens) pour éviter les scies, sa tête et sa ruée.
    final c = Offset(g.size.x / 2, g.size.y * 0.55);
    final from = atan2((hook.dy - c.dy) / 1.5, hook.dx - c.dx);
    final soon = [_head, for (var k = 0.1; k <= 0.4; k += 0.1) _pathAt(_clock - _lagNow + k), if (_cuts && _rush > 0) _head + (hook - _head) * 0.6];
    var best = hook, bestScore = double.infinity;
    for (final turn in _drops ? const [0.15, 0.25, 0.4, -0.25] : const [0.6, 0.9, 1.3, -0.9]) {
      for (final radius in const [0.36, 0.28, 0.43, 0.2, 0.12]) {
        final p = _inside(c + Offset(cos(from + turn), sin(from + turn) * 1.5) * (g.size.x * radius));
        var score = (turn < 0 ? 1.5 : 0.0) + (radius - 0.34).abs() * 2;
        for (final d in soon) {
          final near = _StrokeFight._distTo(d, hook, p);
          if (near < 75) score += (75 - near) / 20;
        }
        for (final (s, _) in _saws) {
          if (_StrokeFight._distTo(s, hook, p) < 46) score += 4;
        }
        if (score < bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    return _aimFinger(best);
  }

  @override
  void render(Canvas canvas, double w, double h) {
    for (final (p, left) in _scales) {
      final a = min(1.0, left);
      final pulse = 1 + 0.12 * sin(t * 7 + p.dx);
      canvas.drawCircle(p, 34 * pulse, Paint()..shader = Gradient.radial(p, 34 * pulse, [const Color(0xFFFFD166).withValues(alpha: 0.75 * a), const Color(0x00FFD166)]));
      if (g._drawArt(canvas, 'ecaille_or', p, 32 * pulse, alpha: a)) continue;
      final s = Path()
        ..moveTo(p.dx, p.dy - 13)
        ..quadraticBezierTo(p.dx + 15, p.dy - 8, p.dx + 10, p.dy + 5)
        ..quadraticBezierTo(p.dx + 5, p.dy + 13, p.dx, p.dy + 15)
        ..quadraticBezierTo(p.dx - 5, p.dy + 13, p.dx - 10, p.dy + 5)
        ..quadraticBezierTo(p.dx - 15, p.dy - 8, p.dx, p.dy - 13);
      canvas.drawPath(s, Paint()..color = const Color(0xFFFFE082).withValues(alpha: a));
      canvas.drawPath(s, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFC98A1B).withValues(alpha: a));
    }
    // Le chemin qu'il va refaire.
    for (var k = 0.12; k < _lagNow; k += 0.12) {
      final p = _pathAt(_clock - k);
      canvas.drawCircle(p, 3, Paint()..color = const Color(0xFFFF8A65).withValues(alpha: 0.15 + 0.5 * k / _lagNow));
    }
    for (final (p, left) in _saws) {
      _drawSaw(canvas, p, min(1.0, left / 0.4), left > 3.7);
    }
    _drawHunter(canvas, _drawLen);
    _drawFront(canvas, w, h);
    _drawBar(canvas, w);
  }

  /// Ce qui passe devant lui (la gueule du dernier palier).
  void _drawFront(Canvas canvas, double w, double h) {}
  @override
  String get _hint => _drops
      ? tr('Bouge sans cesse, prends l\'or, évite les scies', 'Keep moving, grab the gold, avoid saws')
      : _speeds
          ? tr('Bouge sans cesse, prends l\'or. Il accélère !', 'Keep moving, grab the gold. It speeds up!')
          : tr('Bouge sans cesse, prends l\'or. Il te fonce dessus !', 'Keep moving, grab the gold. It charges!');

  void _drawHunter(Canvas canvas, double len) {
    final hot = _rush > 0 || _warnT > 0;
    // La gueule est sur la tête du chemin : le corps traîne derrière.
    final m = fishMouthOffset(fish.s, len);
    canvas.save();
    canvas.translate(_head.dx, _head.dy);
    canvas.rotate(_dirV.direction);
    if (_dirV.dx < 0) canvas.scale(1, -1);
    if (hot) drawFishGlow(canvas, fish.s, Offset(-m.dx, -m.dy), length: len, color: const Color(0xFFFF5252), alpha: 0.9);
    g._drawBossFish(canvas, fish.s, Offset(-m.dx, -m.dy), length: len, wobble: t * (hot ? 16 : 10), variant: fish.variant, showMouth: false);
    canvas.restore();
  }

  void _drawSaw(Canvas canvas, Offset p, double a, bool harmless) {
    final k = harmless ? 0.45 : 1.0;
    if (!harmless) canvas.drawCircle(p, 36, Paint()..shader = Gradient.radial(p, 36, [const Color(0xFFFF5252).withValues(alpha: 0.7 * a), const Color(0x00FF5252)]));
    drawFxAt(canvas, 'scie', p, 56, angle: t * 9, alpha: a * k);
  }
}

/// Une paire d'yeux au bord de l'écran, dans le noir. Seule la vraie finit par rougir, puis charge.
class _Eyes {
  _Eyes(this.around, this.real);

  /// Place sur le tour de l'écran, de 0 à 4 (haut, droite, bas, gauche).
  double around;
  final bool real;
}

/// Monde 2, quatrième palier : les yeux dans le noir. On ne voit que ses yeux, et c'est de là que part la charge.
/// Les yeux du jaekelopterus font le tour avant de frapper, le tylosaurus frappe ensuite une deuxième fois à l'opposé,
/// la reine montre plusieurs paires d'yeux dont une seule est la bonne.
class _EyesFight extends _ArenaFight {
  _EyesFight(super.g, super.fish) {
    capture = 0.28;
  }

  /// 0 il frappe deux fois, 1 les yeux font le tour, 2 plusieurs paires. Les yeux qui bougent sont les plus faciles :
  /// ils viennent en premier (Romain, 30/12).
  int get _kind => const [1, 0, 2][(bossRank(fish.s) - 10).clamp(0, 2)];

  /// 0 noir complet, 1 les yeux, 2 la charge.
  int state = 0;
  double stateT = 0;
  final List<_Eyes> _eyes = [];

  /// Charge en cours : départ, direction, et si elle a déjà mordu.
  Offset _from = Offset.zero, _aim = const Offset(0, 1);
  bool _bit = false;

  /// Coup de pinces du jaekelopterus, à l'opposé, juste après.
  bool _claws = false;

  @override
  bool get _midRound => state != 0;

  double get _wait => max(0.52, 1.15 - 0.055 * _ramp(11) - (_isApex ? 0.15 : 0)) + (_kind == 1 ? 0.35 : 0);

  /// Moment où ses yeux rougissent : la direction est choisie, il faut bouger.
  double get _lockAt => _wait - max(0.29, 0.46 - 0.018 * _ramp(11));
  double get _bodyLen => min(g.size.x * 0.75, 300);
  static const _half = 46.0;
  double get _reach => g.size.y * 1.3;
  double get _speed => g.size.y * 2.1;

  Offset _edge(double around) {
    final w = g.size.x, h = g.size.y;
    final k = around % 4, f = k - k.floor();
    const top = 205.0, m = 46.0;
    return switch (k.floor()) {
      0 => Offset(m + (w - 2 * m) * f, top),
      1 => Offset(w - m, top + (h - top - m) * f),
      2 => Offset(w - m - (w - 2 * m) * f, h - m),
      _ => Offset(m, h - m - (h - top - m) * f),
    };
  }

  @override
  void onSecondChance() {
    state = 0;
    stateT = 0;
    _eyes.clear();
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_isApex) dt *= 1.1;
    _follow(dt);
    stateT += dt;
    switch (state) {
      case 0:
        if (stateT > max(0.25, 0.7 - 0.04 * _ramp(11))) _open();
      case 1:
        final real = _eyes.firstWhere((e) => e.real);
        if (_kind == 1 && stateT < _lockAt) {
          // Les yeux font le tour de l'écran, de plus en plus lentement.
          real.around += dt * 3.4 * (1 - stateT / _lockAt);
        }
        if (stateT - dt < _lockAt && stateT >= _lockAt) {
          Feel.medium();
          _from = _edge(real.around);
          final d = hook - _from;
          _aim = d.distance < 1 ? const Offset(0, 1) : d / d.distance;
        }
        if (stateT >= _wait) {
          state = 2;
          stateT = 0;
          _bit = false;
          Feel.heavy();
        }
      case 2:
        final head = stateT * _speed;
        if (!_bit && _inBody(hook, head)) {
          _bit = true;
          _bitten(tr('Croqué !', 'Bitten!'));
          _hurt(0.08);
        }
        if (head - _bodyLen > _reach) {
          if (_kind == 0 && !_claws) {
            // Ses pinces arrivent de l'autre côté, sur la nouvelle position.
            _claws = true;
            final a = _from;
            _from = Offset(g.size.x - a.dx, g.size.y + 124 - a.dy);
            final d = hook - _from;
            _aim = d.distance < 1 ? const Offset(0, -1) : d / d.distance;
            _eyes
              ..clear()
              ..add(_Eyes(_aroundOf(_from), true));
            state = 1;
            stateT = _lockAt - 0.02;
            return;
          }
          if (!_bit) {
            _gain(0.075, tr('Esquivé !', 'Dodged!'), hook - const Offset(0, 50));
          }
          state = 0;
          stateT = 0;
          _eyes.clear();
        }
    }
    _checkEnd();
  }

  double _aroundOf(Offset p) {
    var best = 0.0, bestD = double.infinity;
    for (var a = 0.0; a < 4; a += 0.02) {
      final d = (_edge(a) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = a;
      }
    }
    return best;
  }

  void _open() {
    state = 1;
    stateT = 0;
    _claws = false;
    _eyes.clear();
    double place() {
      // Jamais collé au joueur : il faut le temps de voir venir.
      for (var i = 0; i < 30; i++) {
        final a = g.fightRng.nextDouble() * 4;
        if ((_edge(a) - hook).distance > 210 && _eyes.every((e) => (_edge(e.around) - _edge(a)).distance > 130)) return a;
      }
      return hook.dy > g.size.y / 2 ? 0.5 : 2.5;
    }

    _eyes.add(_Eyes(place(), true));
    if (_kind == 2) {
      for (var i = 0; i < min(4, 2 + _ramp(11) ~/ 4); i++) {
        _eyes.add(_Eyes(place(), false));
      }
    }
    Feel.light();
  }

  bool _inBody(Offset p, double head) {
    final d = p - _from;
    final along = d.dx * _aim.dx + d.dy * _aim.dy, across = (d.dx * _aim.dy - d.dy * _aim.dx).abs();
    return across < _half && along < head && along > head - _bodyLen;
  }

  @override
  double risk(Offset p) {
    final centre = (p - Offset(g.size.x / 2, g.size.y * 0.55)).distance / 3000;
    if (state == 0 || (state == 1 && stateT < _lockAt)) return centre;
    final d = p - _from;
    final across = (d.dx * _aim.dy - d.dy * _aim.dx).abs();
    return (across < _half + 22 ? 1 - across / 200 : 0) + centre;
  }

  @override
  String get _hint => switch (_kind) {
        0 => tr('Yeux rouges ? Écarte-toi ! Il frappe deux fois', 'Red eyes? Move! It strikes twice'),
        2 => tr('Seuls les yeux rouges comptent : écarte-toi !', 'Only red eyes matter: move away!'),
        _ => tr('Yeux rouges ? Écarte-toi vite !', 'Red eyes? Move away fast!'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    final locked = state == 1 && stateT >= _lockAt;
    // Le noir, sauf un halo autour de l'hameçon.
    canvas.drawRect(Rect.fromLTWH(-20, -20, w + 40, h + 40),
        Paint()..shader = Gradient.radial(hook, 190, const [Color(0x33010911), Color(0xEE010911), Color(0xF7010911)], const [0, 0.65, 1]));
    if (state == 2) {
      final head = stateT * _speed;
      final m = fishMouthOffset(fish.s, _bodyLen);
      final at = _from + _aim * head;
      canvas.drawLine(_from, at, Paint()..strokeWidth = _half * 2..color = const Color(0x33FF3228));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(_aim.direction);
      if (_aim.dx < 0) canvas.scale(1, -1);
      drawFishGlow(canvas, fish.s, Offset(-m.dx, -m.dy), length: _bodyLen, color: const Color(0xFFFF5252), alpha: 0.7);
      g._drawBossFish(canvas, fish.s, Offset(-m.dx, -m.dy), length: _bodyLen, wobble: t * 14, variant: fish.variant, showMouth: false);
      canvas.restore();
    }
    if (state == 1) {
      if (locked) {
        final k = ((stateT - _lockAt) / (_wait - _lockAt)).clamp(0.0, 1.0);
        canvas.drawLine(_from, _from + _aim * _reach, Paint()..strokeWidth = _half * 2 * k..color = const Color(0xFFFF3228).withValues(alpha: 0.12 + 0.2 * k));
      }
      for (final e in _eyes) {
        // Les fausses paires se ferment quand la vraie rougit.
        final close = locked && !e.real ? 1 - ((stateT - _lockAt) / 0.15).clamp(0.0, 1.0) : 1.0;
        _drawEyes(canvas, _edge(e.around), close * min(1.0, stateT / 0.12 + (_claws ? 1 : 0)), locked && e.real);
      }
    }
    _drawBar(canvas, w);
  }

  void _drawEyes(Canvas canvas, Offset p, double open, bool red) {
    if (open <= 0.02) return;
    final look = hook - p;
    final side = look.distance < 1 ? const Offset(1, 0) : Offset(-look.dy, look.dx) / look.distance;
    final color = red ? const Color(0xFFFF3B30) : const Color(0xFFFFE57F);
    for (final d in const [-1.0, 1.0]) {
      final c = p + side * 21 * d;
      canvas.drawCircle(c, 34, Paint()..shader = Gradient.radial(c, 34, [color.withValues(alpha: 0.65), color.withValues(alpha: 0)]));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      // Toujours à l'endroit, et le second en miroir : les paupières se froncent vers le milieu.
      var angle = side.direction;
      if (cos(angle) < 0) angle += pi;
      canvas.rotate(angle);
      canvas.scale(cos(side.direction) < 0 ? -d : d, open);
      drawFxAt(canvas, red ? 'oeil_rouge' : 'oeil_jaune', Offset.zero, 42);
      canvas.restore();
    }
  }
}

/// Monde 2, dernier palier : la gueule. Elle prend tout l'écran et se referme par le haut et par le bas :
/// il faut être dans le trou entre deux dents. Entre deux morsures, il traque comme au troisième palier.
/// Le trou du shastasaurus est toujours loin, celui du prédateur X change de place au dernier moment,
/// Thalassa a deux gueules à la suite, dont le trou change aussi, et ne laisse pas souffler.
class _JawsFight extends _TrackerFight {
  _JawsFight(super.g, super.fish);

  /// Les boss à dents durent une fois et demie plus qu'avant (Romain, 30/12), Thalassa compris.
  @override
  double get _long => 1.5;

  /// La gueule a ses morsures en plus : ses écailles rendent moins.
  @override
  double get _scaleGain => 0.045 / _long;

  int get _kind => (bossRank(fish.s) - 13).clamp(0, 2);

  /// 0 traque, 1 la gueule s'ouvre, 2 elle claque.
  int _state = 0;
  double _stateT = 0;
  int _left = 1;
  double _gap = 0, _gapTo = 0;
  bool _moved = false;

  double get _gapW => (_kind == 0 ? 112.0 : 92.0) - min(24.0, 3.0 * _level) - _fury;

  /// Thalassa serre le trou et mord plus vite à mesure que la barre se remplit.
  double get _fury => _kind == 2 ? 1.0 * _level : 0;

  /// Cran de la morsure, fixé quand la gueule s'ouvre.
  int _level = 0;

  /// La gueule qui s'ouvre se referme avant la fin.
  @override
  bool get _midRound => _state != 0;
  double get _chaseTime => _kind == 2 ? 0.7 : max(2.2, 3.6 - 0.15 * _ramp(7));
  double get _warn => max(0.95, 1.55 - 0.06 * _level - (_isApex ? 0.12 : 0)) + (_kind >= 1 ? 0.25 : 0) - 0.03 * _fury;
  static const _shut = 0.16, _hold = 0.5;

  @override
  bool get _chasing => _state == 0 && _kind != 2;

  @override
  void onSecondChance() {
    super.onSecondChance();
    _state = 0;
    _stateT = 0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (g._boss != this) return;
    if (_isApex) dt *= 1.12;
    _stateT += dt;
    // Pendant la gueule, il a plongé hors de l'écran : c'est elle qu'on voit.
    if (!_chasing) {
      _head += (Offset(g.size.x / 2, g.size.y + 220) - _head) * min(1.0, dt * 5);
      _dirV = Offset.lerp(_dirV, const Offset(0, 1), min(1, dt * 8))!;
    }
    _gap += (_gapTo - _gap) * min(1.0, dt * 13);
    switch (_state) {
      case 0:
        if (_stateT < _chaseTime) return;
        _left = _kind == 2 ? 2 : 1;
        _scales.clear();
        _openJaws();
      case 1:
        if (_kind >= 1 && !_moved && _stateT > _warn - 0.72) {
          _moved = true;
          _gapTo = _pickGap(120, 210);
          Feel.medium();
        }
        if (_stateT < _warn) return;
        _state = 2;
        _stateT = 0;
        Feel.heavy();
        Feel.play(Sfx.rebond);
      default:
        if (_stateT - dt < _shut && _stateT >= _shut) {
          if ((hook.dx - _gap).abs() > _gapW / 2 - 8) {
            _bitten(tr('Croqué !', 'Bitten!'));
            _hurt(0.12);
          } else {
            _gain((_kind == 2 ? 0.075 : 0.11) / _long, tr('Passé !', 'Through!'), hook - const Offset(0, 50));
          }
        }
        if (_stateT < _shut + _hold) return;
        _left--;
        if (_left > 0) return _openJaws();
        _state = 0;
        _stateT = 0;
        // La traque repart d'ici, avec un peu d'avance.
        _path.clear();
        _lagNow = 1.3;
        _safe = 1.0;
        _nextScale = 0.2;
    }
  }

  /// Place du trou, à une distance du joueur comprise entre [from] et [to] quand c'est possible.
  double _pickGap(double from, double to) {
    final lo = _gapW / 2 + 14, hi = g.size.x - lo;
    var best = lo, bestScore = double.infinity;
    for (var i = 0; i < 24; i++) {
      final x = lo + g.fightRng.nextDouble() * (hi - lo);
      final d = (x - hook.dx).abs();
      final score = d < from ? from - d : max(0.0, d - to);
      if (score < bestScore) {
        bestScore = score;
        best = x;
      }
      if (score == 0) break;
    }
    return best;
  }

  void _openJaws() {
    _level = _ramp(7);
    _state = 1;
    _stateT = 0;
    _moved = false;
    if (_kind == 0) {
      // Toujours à l'autre bout de l'écran.
      final m = _gapW / 2 + 16;
      _gapTo = hook.dx > g.size.x / 2 ? m : g.size.x - m;
    } else {
      _gapTo = _pickGap(70, 230);
    }
    _gap = _gapTo;
    Feel.medium();
  }

  @override
  Offset? ideal() => _state == 0 ? (_chasing ? super.ideal() : _aimFinger(hook)) : _aimFinger(Offset(_gapTo, g.size.y * 0.55));

  @override
  String get _hint => switch (_kind) {
        0 => tr('Prends l\'or, puis va au trou entre les dents', 'Grab the gold, then reach the gap in the teeth'),
        1 => tr('Prends l\'or, suis le trou dans les dents !', 'Grab the gold, follow the gap in the teeth!'),
        _ => tr('Va dans le trou entre les dents !', 'Get into the gap in the teeth!'),
      };

  @override
  void _drawFront(Canvas canvas, double w, double h) {
    if (_state == 0) return;
    final shut = _state == 2 ? (_stateT < _shut ? Curves.easeIn.transform(_stateT / _shut) : 1 - Curves.easeInOut.transform(((_stateT - _shut - 0.18) / (_hold - 0.18)).clamp(0.0, 1.0))) : 0.0;
    final appear = _state == 1 ? Curves.easeOutCubic.transform((_stateT / 0.3).clamp(0.0, 1.0)) : 1.0;
    final tremble = _state == 1 && _stateT > _warn - 0.35 ? sin(t * 60) * 4 : 0.0;
    // Tout le fond rougit : rien d'autre que les dents ne montre le passage.
    if (_state == 1) {
      canvas.drawRect(Rect.fromLTRB(0, 140, w, h), Paint()..color = const Color(0xFFFF3228).withValues(alpha: 0.10 + 0.16 * (_stateT / _warn).clamp(0.0, 1.0)));
    }
    final mid = h * 0.56;
    // Le bout des dents : elles se croisent un peu quand la gueule est fermée.
    final top = -60 + appear * 250 + (mid + 14 - 190) * shut + tremble;
    final bottom = h + 60 - appear * 190 - (h - 130 - mid + 14) * shut - tremble;
    _jaw(canvas, w, top, -1);
    _jaw(canvas, w, bottom, 1);
    if (_kind == 2 && _state == 1) {
      g._text(canvas, _left == 2 ? '1/2' : '2/2', Offset(w / 2, 200), size: 20, outline: true, center: true, color: const Color(0xFFFFD166));
    }
  }

  /// Une mâchoire : la gencive et une rangée de dents, sauf dans le trou. [side] : -1 en haut, 1 en bas.
  void _jaw(Canvas canvas, double w, double tip, double side) {
    const tooth = 92.0;
    final gum = tip + side * tooth;
    final l = _gap - _gapW / 2, r = _gap + _gapW / 2;
    // La gencive est continue : le passage ne se lit qu'aux dents qui manquent.
    drawGum(canvas, -20, w + 40, gum - side * 7, side, beyond: 900);
    void row(double from, double to) {
      final n = max(1, ((to - from) / 46).round());
      final tw = (to - from) / n;
      for (var i = 0; i < n; i++) {
        final x = from + i * tw;
        final long = i.isEven ? 0.0 : 16.0;
        final p = Path()
          ..moveTo(x + 1, gum + side * 6)
          ..quadraticBezierTo(x + tw * 0.22, tip + side * 34, x + tw / 2, tip + side * long)
          ..quadraticBezierTo(x + tw * 0.78, tip + side * 34, x + tw - 1, gum + side * 6)
          ..close();
        canvas.drawPath(p, Paint()..shader = Gradient.linear(Offset(0, tip), Offset(0, gum), const [Color(0xFFFFFDF2), Color(0xFFD9C79A)]));
        canvas.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF4A1420));
      }
    }

    if (l > 4) row(-6, l);
    if (r < w - 4) row(r, w + 6);
  }
}
