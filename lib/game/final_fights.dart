part of 'dive_game.dart';

// Monde 4 englouti, les trois derniers boss : des rochers à renvoyer (Cetus), un casse-briques contre son corps
// (Hydrus) et un duel de tir en quatre actes (Ouroboros). Tout se joue à un pouce, sur des repères d'écran.

/// Base des trois : l'hameçon de la plongée reste hors de l'écran, chacun dessine le sien.
abstract class _FinalFight extends _HuntFight {
  _FinalFight(super.g, super.fish);

  void _tick(double dt) {
    _common(dt);
    g.camY = startY + 200;
  }

  /// Une faute : comptée pour l'étoile, avec son mot à l'écran.
  void _oops(String text) {
    errors++;
    _struck(g.fightWho);
    shake = 0.35;
    Feel.heavy();
    Feel.play(Sfx.rebond);
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.42, const Color(0xFFFF8A80), big: true));
  }

  void _disc(Canvas canvas, Offset p, double r, Color color) => canvas.drawCircle(p, r, Paint()..color = color);

  void _ring(Canvas canvas, Offset p, double r, Color color, double width) => canvas.drawCircle(
      p,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color);
}

/// Un rocher craché par Cetus, ou une mine à ne pas toucher.
class _Rock {
  _Rock(this.p, this.v, this.r, this.mine);
  Offset p, v;
  final double r;
  final bool mine;
  bool thrown = false, done = false;
  double spin = 0;
}

/// Cetus : il crache des rochers, on les attrape et on les renvoie d'un coup de pouce dans sa gueule ouverte.
/// Au deuxième tiers de la barre, des mines se mêlent aux rochers ; au dernier, tout s'accélère.
class _RockFight extends _FinalFight {
  _RockFight(super.g, super.fish) {
    capture = 0.2;
  }

  final List<_Rock> _rocks = [];

  /// Par joueur : le rocher tenu et les derniers points de son doigt, pour mesurer le coup de pouce.
  final Map<String, _Rock> _held = {};
  final Map<String, List<(Offset, double)>> _trail = {};
  double _clock = 0, _spawn = 0.6;
  int _stage = 1;

  static const _cycle = 3.2, _openFor = 1.9;

  @override
  int get _currentPhase => _stage;
  @override
  int get _totalPhases => 3;

  bool get _open => _clock % _cycle < _openFor;
  double get _openLeft => _open ? _openFor - _clock % _cycle : 0;
  double get _bossLen => min(g.size.x * 0.62, 260);

  Offset _bossAt([double ahead = 0]) {
    final c = _clock + ahead;
    return Offset(g.size.x * 0.4 + sin(c * (0.55 + 0.18 * _stage)) * g.size.x * 0.17, g.size.y * 0.27 + sin(c * 1.7) * 12);
  }

  Offset _mouthAt([double ahead = 0]) => _bossAt(ahead) + fishMouthOffset(fish.s, _bossLen);

  @override
  void onSecondChance() {
    _rocks.clear();
    _held.clear();
    _spawn = 0.8;
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = _isApex ? dt * 1.2 : dt;
    _clock += step;
    _spawn -= step;
    final loose = _rocks.where((o) => !o.thrown).length;
    if (_spawn <= 0 && loose < 2 + (_stage > 2 ? 1 : 0) && capture < 1) {
      final r = g.fightRng;
      // Jamais deux mines seules à l'écran : il reste toujours un rocher à prendre.
      final mine = _stage > 1 && loose > 0 && r.nextDouble() < 0.3;
      _rocks.add(_Rock(_mouthAt(), Offset((r.nextDouble() - 0.5) * 140, g.size.y * (0.07 + 0.015 * _stage)), mine ? 20 : 23 + r.nextDouble() * 6, mine));
      _spawn = 1.35 - 0.15 * _stage;
    }
    final mouth = _mouthAt();
    for (final o in _rocks) {
      if (_held.containsValue(o)) continue;
      o.p += o.v * step;
      o.spin += step * 2;
      if (!o.thrown) {
        if (o.p.dx < 30 && o.v.dx < 0 || o.p.dx > g.size.x - 30 && o.v.dx > 0) o.v = Offset(-o.v.dx, o.v.dy);
        if (o.p.dy > g.size.y - 30) {
          o.done = true;
          if (!o.mine && !g.sharedFight) {
            _oops(tr('Sur toi !', 'On you!'));
            _hurt(_isApex ? 0.12 : 0.09);
          }
        }
      } else if (_open && (o.p - mouth).distance < 42) {
        o.done = true;
        g.flash = max(g.flash, 0.25);
        _gain(0.12, tr('En pleine gueule !', 'Right in the mouth!'), mouth);
        Feel.play(Sfx.ferre);
        shake = 0.25;
      } else if ((o.p - _bossAt()).distance < _bossLen * 0.16) {
        // Sur la carapace : presque rien.
        o.done = true;
        _gain(0.012, tr('Trop dure…', 'Too hard…'), o.p);
      } else if (o.p.dy < -40 || o.p.dx < -40 || o.p.dx > g.size.x + 40) {
        o.done = true;
      }
    }
    _rocks.removeWhere((o) => o.done);
    if (_stage == 1 && capture >= 0.45 || _stage == 2 && capture >= 0.72) {
      _stage++;
      g._showBanner(_stage == 2 ? tr('Des mines ! N\'y touche pas', 'Mines! Don\'t touch them') : tr('Il est furieux !', 'It is furious!'), 1.8, _HuntFight.phaseAccent(_stage));
      Feel.heavy();
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    final rock = _rocks.where((o) => !o.thrown && !_held.containsValue(o) && (o.p - p).distance < o.r + 20).firstOrNull;
    if (rock == null) return;
    if (rock.mine) {
      rock.done = true;
      if (g.sharedFight) return;
      _oops(tr('La mine !', 'The mine!'));
      _hurt(0.12);
      return;
    }
    _held[g.fightWho] = rock;
    _trail[g.fightWho] = [(p, t)];
    Feel.light();
  }

  @override
  void move(Offset p) {
    final rock = _held[g.fightWho], trail = _trail[g.fightWho];
    if (rock == null || trail == null) return;
    // On ne le porte pas jusqu'à la gueule : il faut le lancer.
    rock.p = Offset(p.dx, max(p.dy, g.size.y * 0.45));
    trail.add((p, t));
    while (trail.length > 2 && t - trail.first.$2 > 0.1) {
      trail.removeAt(0);
    }
  }

  @override
  void up() {
    final rock = _held.remove(g.fightWho), trail = _trail.remove(g.fightWho);
    if (rock == null || trail == null) return;
    final d = trail.last.$1 - trail.first.$1, v = d / max(0.02, t - trail.first.$2);
    // Posé ou glissé mollement : il reprend sa chute.
    if (v.distance < 260 || v.dy > -110) return;
    final speed = v.distance.clamp(750.0, 1400.0);
    var dir = v / v.distance;
    // Un coup de pouce presque juste part dans la gueule.
    final to = _mouthAt((_mouthAt() - rock.p).distance / speed) - rock.p;
    final aim = to / to.distance;
    if (dir.dx * aim.dx + dir.dy * aim.dy > cos(_isApex ? 0.12 : 0.2)) dir = aim;
    rock.v = dir * speed;
    rock.thrown = true;
    Feel.heavy();
    Feel.play(Sfx.esquive);
  }

  @override
  Offset? ideal() {
    final held = _held[g.fightWho], trail = _trail[g.fightWho];
    if (held != null && trail != null) {
      // Un grand coup vers la gueule, puis on lâche.
      final from = held.p, to = _mouthAt(0.45) - from;
      if ((trail.last.$1 - trail.first.$1).distance > 110) return null;
      return trail.last.$1 + to / to.distance * 320;
    }
    if (_openLeft < 0.9) return null;
    final ready = _rocks.where((o) => !o.thrown && !o.mine && o.p.dy > g.size.y * 0.42).toList()..sort((a, b) => b.p.dy.compareTo(a.p.dy));
    return ready.firstOrNull?.p;
  }

  @override
  String get _hint => tr('Lance les rochers dans sa gueule ouverte', 'Flick rocks into its open mouth');

  @override
  void render(Canvas canvas, double w, double h) {
    final boss = _bossAt(), mouth = _mouthAt();
    g._drawBossFish(canvas, fish.s, boss, length: _bossLen, wobble: t * 5, variant: fish.variant, showMouth: false);
    // Sa gueule : un grand trou plein de dents quand elle est ouverte, serrée sinon.
    if (_open) {
      _disc(canvas, mouth, 30, const Color(0xF012000A));
      _ring(canvas, mouth, 30, const Color(0xFFFFFFFF), 2);
      for (var i = -2; i <= 2; i++) {
        for (final s in const [-1.0, 1.0]) {
          canvas.drawPath(
              Path()
                ..moveTo(mouth.dx + i * 10 - 5, mouth.dy + s * 27)
                ..lineTo(mouth.dx + i * 10 + 5, mouth.dy + s * 27)
                ..lineTo(mouth.dx + i * 10, mouth.dy + s * 14)
                ..close(),
              Paint()..color = const Color(0xFFFFFFFF));
        }
      }
    } else {
      final zig = Path()..moveTo(mouth.dx - 26, mouth.dy);
      for (var i = 0; i < 8; i++) {
        zig.lineTo(mouth.dx - 19 + i * 6.5, mouth.dy + (i.isOdd ? -5 : 5));
      }
      canvas.drawPath(
          zig,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = const Color(0xCCFFFFFF));
    }
    for (final o in _rocks) {
      canvas.save();
      canvas.translate(o.p.dx, o.p.dy);
      canvas.rotate(o.spin);
      if (o.mine) {
        final spike = Paint()
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFCFD8DC);
        for (var i = 0; i < 8; i++) {
          final d = Offset.fromDirection(i * pi / 4);
          canvas.drawLine(d * (o.r - 4), d * (o.r + 9), spike);
        }
        _disc(canvas, Offset.zero, o.r - 2, const Color(0xFF37474F));
        g._text(canvas, '×', const Offset(0, -12), size: 20, bold: true, outline: true, center: true);
      } else {
        final shape = Path()..addPolygon([for (var i = 0; i < 7; i++) Offset.fromDirection(i * 2 * pi / 7, o.r * (i.isOdd ? 0.82 : 1.06))], true);
        canvas.drawPath(shape, Paint()..color = const Color(0xFF8D6E63));
        canvas.drawPath(
            shape,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = const Color(0xFFFFCCBC));
      }
      canvas.restore();
    }
    _drawBar(canvas, w);
  }
}

/// Base des combats à plusieurs perles : la barre montre les dégâts faits au boss, et chaque coup reçu coûte une
/// perle. Sans perle, c'est perdu (la Seconde chance en rend une).
abstract class _LivesFight extends _FinalFight {
  _LivesFight(super.g, super.fish, int lives) {
    _lives = _isApex ? lives - 1 : lives;
    capture = 0.02;
  }

  late int _lives;
  double _kept = 0.02;

  @override
  double get _secondBar => _kept;

  void _loseLife() {
    if (--_lives > 0) return;
    _kept = capture;
    capture = 0;
  }

  @override
  void onSecondChance() => _lives = 1;

  void _drawLives(Canvas canvas) {
    for (var i = 0; i < _lives; i++) {
      final p = Offset(34 + i * 24.0, 200);
      _disc(canvas, p, 9, const Color(0xFFFF6B81));
      _disc(canvas, p - const Offset(3, 3), 3, const Color(0xFFFFFFFF));
    }
  }
}

class _Pearl {
  _Pearl(this.p, this.v);
  Offset p, v;
  double cool = 0;
  bool lost = false;
}

/// Hydrus : un casse-briques. Le pouce tient la raquette, la perle brise le serpent morceau par morceau et la tête en
/// dernier. Il ondule, descend peu à peu et va plus vite à mesure qu'il raccourcit. À mi-corps, une deuxième perle.
class _BreakerFight extends _LivesFight {
  @override
  bool get steered => true;
  _BreakerFight(DiveGame g, SwimmingFish fish) : super(g, fish, 3) {
    // La tête, puis le corps.
    final body = max(8, (13 * _stamina).round());
    _seg = [4, for (var i = 0; i < body; i++) i % 4 == 0 ? 2 : 1];
    _total = _seg.fold(0, (a, b) => a + b);
  }

  late final List<int> _seg;
  late final int _total;
  final List<_Pearl> _pearls = [];
  double _sway = 0, _drop = 0, _wait = 1.2;
  double? _px;
  bool _doubled = false;
  Offset? _headSeen;

  static const _half = 56.0;

  double get _padX => (_px ?? g.size.x / 2).clamp(_half, g.size.x - _half);
  double get _padY => g.size.y - 92;
  double get _speed => g.size.y * 0.6 * (_isApex ? 1.18 : 1);

  Offset _at(int i) {
    final u = _sway - i * 0.36;
    return Offset(g.size.x / 2 + sin(u) * g.size.x * 0.37, g.size.y * 0.29 + sin(u * 2.1) * 34 + _drop + i * 6);
  }

  @override
  void onSecondChance() {
    super.onSecondChance();
    _pearls.clear();
    _wait = 1;
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = min(dt, 1 / 30);
    final broken = 1 - _seg.fold(0, (a, b) => a + b) / _total;
    _sway += step * (0.5 + broken * 0.8);
    _drop = min(g.size.y * 0.15, _drop + step * 2.5);
    if (_pearls.isEmpty) {
      _wait -= step;
      if (_wait <= 0 && _seg.isNotEmpty) {
        _pearls.add(_Pearl(Offset(_padX, _padY - 14), Offset((g.fightRng.nextDouble() - 0.5) * 0.7, -1) * _speed));
      }
    }
    for (final b in _pearls) {
      for (var k = 0; k < 3; k++) {
        _fly(b, step / 3);
      }
    }
    final before = _pearls.length;
    _pearls.removeWhere((b) => b.lost);
    if (before > 0 && _pearls.isEmpty && _seg.isNotEmpty) {
      _wait = 1;
      if (!g.sharedFight) {
        _oops(tr('Perle perdue !', 'Pearl lost!'));
        _loseLife();
      }
    }
    if (!_doubled && _pearls.isNotEmpty && _seg.length <= 7) {
      _doubled = true;
      final b = _pearls.first;
      _pearls.add(_Pearl(b.p, Offset(b.v.dx.abs() < 80 ? 180 : -b.v.dx, -b.v.dy.abs())));
      g._showBanner(tr('Deux perles !', 'Two pearls!'), 1.4, const Color(0xFFFFD166));
    }
    _checkEnd();
  }

  void _fly(_Pearl b, double dt) {
    if (b.lost || _seg.isEmpty) return;
    b.cool -= dt;
    b.p += b.v * dt;
    final w = g.size.x, top = 180.0;
    if (b.p.dx < 10 && b.v.dx < 0 || b.p.dx > w - 10 && b.v.dx > 0) b.v = Offset(-b.v.dx, b.v.dy);
    if (b.p.dy < top && b.v.dy < 0) b.v = Offset(b.v.dx, -b.v.dy);
    // La raquette : l'endroit touché donne la direction du renvoi.
    if (b.v.dy > 0 && b.p.dy >= _padY - 10 && b.p.dy <= _padY + 14 && (b.p.dx - _padX).abs() < _half + 9) {
      final a = ((b.p.dx - _padX) / _half).clamp(-1.0, 1.0) * 1.05;
      final speed = min(_speed * 1.4, b.v.distance * 1.025);
      b.v = Offset(sin(a), -cos(a)) * speed;
      Feel.light();
    }
    if (b.p.dy > g.size.y + 20) {
      b.lost = true;
      return;
    }
    if (b.cool > 0) return;
    for (var i = 0; i < _seg.length; i++) {
      final n = b.p - _at(i), r = i == 0 ? 28.0 : 20.0;
      if (n.distance > r + 9 || n.distance < 0.1) continue;
      final u = n / n.distance, dot = b.v.dx * u.dx + b.v.dy * u.dy;
      if (dot >= 0) continue;
      b.v -= u * (2 * dot);
      // Jamais à plat : elle mettrait une éternité à redescendre.
      final flat = b.v.distance * 0.35;
      if (b.v.dy.abs() < flat) b.v = Offset(b.v.dx, b.v.dy < 0 ? -flat : flat);
      b.cool = 0.08;
      if (i == 0 && _seg.length > 5) {
        g._floaters.add(_Floater(tr('Casse d\'abord le corps', 'Break the body first'), w / 2, g.camY + g.size.y * 0.5, const Color(0xFFB3E5FC)));
        return;
      }
      Feel.medium();
      Feel.play(Sfx.clic);
      shake = 0.12;
      if (--_seg[i] <= 0) {
        if (i == 0) _headSeen = _at(0);
        _seg.removeAt(i);
      }
      capture = _seg.isEmpty ? 1 : max(0.02, 1 - _seg.fold(0, (a, b) => a + b) / _total);
      return;
    }
  }

  @override
  void down(Offset p) => _px = p.dx;

  @override
  void move(Offset p) => _px = p.dx;

  @override
  Offset? ideal() {
    final y = g.size.y - 40;
    if (_pearls.isEmpty || _seg.isEmpty) return Offset(g.size.x / 2, y);
    // La perle qui arrivera la première, rebonds sur les côtés compris.
    _Pearl? next;
    var soonest = double.infinity;
    for (final b in _pearls) {
      final time = b.v.dy > 0 ? (_padY - b.p.dy) / b.v.dy : 3 + (b.p.dy / max(1.0, -b.v.dy));
      if (time < soonest) {
        soonest = time;
        next = b;
      }
    }
    final b = next!;
    if (b.v.dy <= 0) return Offset(b.p.dx, y);
    final span = g.size.x - 20;
    var x = (b.p.dx - 10 + b.v.dx * soonest) % (2 * span);
    if (x > span) x = 2 * span - x;
    x += 10;
    // Renvoyer vers un morceau.
    final aim = _at(_seg.length > 5 ? 1 + (_seg.length - 2) ~/ 2 : 0);
    return Offset(x - ((aim.dx - x) / 250).clamp(-0.6, 0.6) * _half, y);
  }

  @override
  String get _hint => tr('Renvoie la perle avec la raquette : le corps d\'abord', 'Bounce the pearl with the paddle: body first');

  @override
  void render(Canvas canvas, double w, double h) {
    for (var i = _seg.length - 1; i > 0; i--) {
      final q = _at(i);
      _disc(canvas, q, 20, const Color(0xFF4527A0));
      _ring(canvas, q, 20, const Color(0xFFFF80AB), 3);
      // Un deuxième anneau : ce morceau demande deux coups.
      if (_seg[i] > 1) _ring(canvas, q, 11, const Color(0xFFFF80AB), 3);
    }
    final head = _headSeen ?? _at(0);
    g._drawBossFish(canvas, fish.s, head, length: 112, dir: cos(_sway) < 0 ? -1 : 1, wobble: t * 6, variant: fish.variant, showMouth: false);
    if (_seg.isNotEmpty) g._text(canvas, '${_seg.first}', head - const Offset(0, 42), size: 15, bold: true, outline: true, center: true);
    for (final b in _pearls) {
      _disc(canvas, b.p, 10, const Color(0xFFFFFFFF));
      _disc(canvas, b.p - const Offset(3, 3), 3, const Color(0xFF80D8FF));
    }
    if (_pearls.isEmpty) _disc(canvas, Offset(_padX, _padY - 14), 10, const Color(0xFFFFFFFF));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(_padX, _padY + 7), width: _half * 2, height: 14), const Radius.circular(7)), Paint()..color = const Color(0xFFFFD54F));
    _drawLives(canvas);
    _drawBar(canvas, w);
  }
}

/// Une boule d'Ouroboros. [back] : elle remonte le temps et s'éteint en arrivant sur lui.
class _Orb {
  _Orb(this.p, this.v, {this.back = false});
  Offset p;
  final Offset v;
  final bool back;
  bool done = false;
}

/// Ouroboros : le duel final, en quatre actes d'un quart de barre chacun. L'hameçon suit le pouce (d'où qu'il parte)
/// et tire tout seul. 1 : ses salves. 2 : il se mord la queue, on sort de l'anneau par l'ouverture. 3 : le temps
/// recule, un double rejoue nos gestes d'il y a six secondes et tire avec nous. 4 : il nous aspire, on tourne à fond.
class _DuelFight extends _LivesFight {
  _DuelFight(DiveGame g, SwimmingFish fish) : super(g, fish, 4);

  /// Le déplacement est relatif : à plusieurs, un seul doigt guide à la fois.
  @override
  bool get exclusive => true;

  Offset? _hookAt, _last;
  double _clock = 0, _fire = 0, _pat = 2.0, _safe = 0;
  int _act = 1;
  final List<_Orb> _orbs = [];
  final List<Offset> _shots = [], _ghostShots = [];

  /// Les positions des six dernières secondes (heure, place).
  final List<(double, Offset)> _past = [];

  /// L'anneau : centre, rayon (nul quand il n'y en a pas) et angle de son ouverture.
  Offset _center = Offset.zero;
  double _radius = 0, _gap = 0;
  static const _gapHalf = 0.6;

  double? _turnAt;

  @override
  int get _currentPhase => _act;
  @override
  int get _totalPhases => 4;

  Offset get _hook => _hookAt ?? Offset(g.size.x / 2, g.size.y - 120);
  Offset get _boss => Offset(g.size.x / 2 + sin(_clock * 0.8) * g.size.x * 0.25, g.size.y * 0.26);
  Offset get _wheel => Offset(g.size.x / 2, g.size.y * 0.68);
  Rect get _field => Rect.fromLTRB(14, g.size.y * 0.34, g.size.x - 14, g.size.y - 22);
  Offset? get _ghost => _act == 3 && _past.isNotEmpty ? _past.first.$2 : null;
  double get _scale => g.size.y / 860 * (_isApex ? 1.15 : 1);

  @override
  void onSecondChance() {
    super.onSecondChance();
    _clear(1.2);
  }

  void _clear(double pause) {
    _orbs.clear();
    _shots.clear();
    _ghostShots.clear();
    _radius = 0;
    _pat = pause;
    _safe = pause;
  }

  /// Des dégâts : la barre ne saute jamais un acte.
  void _damage(double x) {
    capture = min(_act * 0.25, capture + x * g.coopGain / _stamina);
  }

  void _hit(String text) {
    _oops(text);
    g.flash = max(g.flash, 0.3);
    _safe = 1.2;
    _loseLife();
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = min(dt, 1 / 30);
    _clock += step;
    _safe -= step;
    _pat -= step;
    if (_act < 4) {
      _past.add((_clock, _hook));
      while (_clock - _past.first.$1 > 6) {
        _past.removeAt(0);
      }
      _shoot(step);
      _attack(step);
    } else if (capture < 1) {
      // Il reprend un peu de terrain, sans jamais revenir à l'acte d'avant. Barre pleine : plus rien à reprendre.
      capture = max(0.75, capture - step * 0.012);
    }
    if (_act < 4 && capture >= _act * 0.25 - 0.0001) _nextAct();
    _checkEnd();
  }

  void _nextAct() {
    _act++;
    _clear(1.8);
    _turnAt = null;
    Feel.heavy();
    Feel.play(Sfx.ferre);
    g._showBanner(
        switch (_act) {
          2 => tr('Il se mord la queue :\nsors par l\'ouverture !', 'It bites its tail:\nleave through the gap!'),
          3 => tr('Le temps recule !\nTon double tire avec toi', 'Time runs backwards!\nYour double shoots with you'),
          _ => tr('Il t\'aspire :\nTOURNE à fond !', 'It pulls you in:\nSPIN flat out!'),
        },
        2.4,
        _HuntFight.phaseAccent(_act));
  }

  void _shoot(double dt) {
    final ghost = _ghost;
    _fire -= dt;
    if (_fire <= 0 && _safe < 1) {
      _fire = 0.14;
      _shots.add(_hook - const Offset(0, 14));
      if (ghost != null) _ghostShots.add(ghost - const Offset(0, 14));
    }
    final boss = _boss;
    for (final list in [_shots, _ghostShots]) {
      for (var i = list.length - 1; i >= 0; i--) {
        list[i] -= Offset(0, g.size.y * 1.05 * dt);
        if ((list[i] - boss).distance < 58) {
          _damage(0.0052);
          list.removeAt(i);
        } else if (list[i].dy < 0) {
          list.removeAt(i);
        }
      }
    }
  }

  void _attack(double dt) {
    final boss = _boss, r = g.fightRng, fast = _scale;
    if (_act == 1 && _pat <= 0) {
      _pat = _isApex ? 1.05 : 1.3;
      final from = r.nextDouble() * 2 * pi;
      for (var i = 0; i < 14; i++) {
        _orbs.add(_Orb(boss, Offset.fromDirection(from + i * pi / 7, 160 * fast)));
      }
    } else if (_act == 2) {
      if (_radius <= 0 && _pat <= 0) {
        _center = Offset(_hook.dx * 0.4 + g.size.x * 0.3, _hook.dy.clamp(g.size.y * 0.52, g.size.y - 200));
        _radius = g.size.x * 0.55;
        _gap = r.nextDouble() * 2 * pi;
      }
      if (_radius > 0) {
        _radius -= 68 * fast * dt;
        _gap += 0.9 * dt;
        final d = _hook - _center;
        final off = (d.direction - _gap + pi) % (2 * pi) - pi;
        if ((d.distance - _radius).abs() < 17 && off.abs() > _gapHalf && _safe <= 0) _hit(tr('L\'anneau !', 'The ring!'));
        if (_radius < 14) {
          _radius = 0;
          _pat = 0.6;
        }
      }
    } else if (_act == 3 && _pat <= 0) {
      // Le temps recule : ses boules reviennent des bords vers lui.
      _pat = _isApex ? 0.3 : 0.38;
      final w = g.size.x, h = g.size.y;
      final from = switch (r.nextInt(3)) {
        0 => Offset(0, h * (0.35 + 0.65 * r.nextDouble())),
        1 => Offset(w, h * (0.35 + 0.65 * r.nextDouble())),
        _ => Offset(w * r.nextDouble(), h),
      };
      final to = boss - from;
      _orbs.add(_Orb(from, to / to.distance * (190 * fast), back: true));
    }
    for (final o in _orbs) {
      o.p += o.v * dt;
      if (_safe <= 0 && (o.p - _hook).distance < 16) {
        o.done = true;
        _hit(tr('Touché !', 'Hit!'));
      }
      if (o.back && (o.p - boss).distance < 40 || !Rect.fromLTRB(-30, -30, g.size.x + 30, g.size.y + 30).contains(o.p)) o.done = true;
    }
    _orbs.removeWhere((o) => o.done);
  }

  @override
  void down(Offset p) {
    _last = p;
    _turnAt = (p - _wheel).direction;
  }

  @override
  void move(Offset p) {
    final last = _last;
    _last = p;
    if (_act < 4) {
      if (last == null) return;
      final to = _hook + (p - last) * 1.25, f = _field;
      _hookAt = Offset(to.dx.clamp(f.left, f.right), to.dy.clamp(f.top, f.bottom));
      return;
    }
    if ((p - _wheel).distance < 20) return;
    final a = (p - _wheel).direction, before = _turnAt;
    _turnAt = a;
    if (before == null || _safe > 1) return;
    final d = (a - before + pi) % (2 * pi) - pi;
    // Un saut à travers le centre ne compte pas.
    if (d.abs() > 2) return;
    _damage(d.abs() / (2 * pi) * 0.017 * (_isApex ? 0.82 : 1));
  }

  @override
  void up() {
    _last = null;
    _turnAt = null;
  }

  /// Danger d'un endroit pour les prochains instants.
  double _risk(Offset p) {
    var risk = 0.0;
    for (final o in _orbs) {
      for (var k = 0; k <= 6; k++) {
        final d = (o.p + o.v * (k * 0.1) - p).distance;
        if (d < 46) risk += (46 - d) / 46 / (1 + k * 0.35);
      }
    }
    return risk;
  }

  @override
  Offset? ideal() {
    if (_act == 4) return _wheel + Offset.fromDirection(t * 14, 80);
    final from = _last;
    if (from == null) return _hook;
    final f = _field;
    Offset target;
    if (_act == 2 && _radius > 0) {
      final d = _hook - _center, off = ((d.direction - _gap - 0.15 + pi) % (2 * pi) - pi).abs();
      if (d.distance > _radius + 20) {
        target = _hook;
      } else if (off < 0.3 && _radius < 150) {
        target = _center + Offset.fromDirection(_gap + 0.15, _radius + 70);
      } else {
        target = _center + Offset.fromDirection(_gap + 0.15, max(0, min(_radius - 55, 90)));
      }
    } else {
      var best = _hook, bestScore = double.infinity;
      for (var i = 0; i <= 8; i++) {
        for (var j = 0; j <= 8; j++) {
          final p = Offset(f.left + f.width * i / 8, f.top + f.height * j / 8);
          final score = _risk(p) + 0.5 * _risk(Offset.lerp(_hook, p, 0.5)!) + (p.dx - _boss.dx).abs() / g.size.x + (p - _hook).distance / 3000 + (f.bottom - p.dy) / 4000;
          if (score < bestScore) {
            bestScore = score;
            best = p;
          }
        }
      }
      target = best;
    }
    target = Offset(target.dx.clamp(f.left, f.right), target.dy.clamp(f.top, f.bottom));
    return from + (target - _hook) / 1.25;
  }

  @override
  String get _hint => switch (_act) {
        1 => tr('Tu tires tout seul : évite les boules', 'You shoot on your own: dodge the orbs'),
        2 => tr('Sors de l\'anneau par l\'ouverture', 'Leave the ring through the gap'),
        3 => tr('Évite les boules, ton double t\'aide', 'Dodge the orbs, your past self helps'),
        _ => tr('Fais des cercles, le plus vite possible !', 'Circle as fast as you can!'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    final boss = _boss, last = _act == 4;
    if (_act == 3) g._text(canvas, '⟲', Offset(w / 2, h * 0.42), size: 170, color: const Color(0x22FFFFFF), center: true, shadow: false);
    final jolt = last ? Offset(sin(t * 33) * 6, cos(t * 29) * 4) : Offset.zero;
    g._drawBossFish(canvas, fish.s, boss + jolt, length: min(w * (last ? 0.68 : 0.52), 280), wobble: t * (last ? 14 : 5), variant: fish.variant, showMouth: false);
    if (_radius > 0) {
      final ring = Rect.fromCircle(center: _center, radius: _radius);
      for (final (width, color) in const [(24.0, Color(0xFF6A1B9A)), (3.0, Color(0xFFFFD600))]) {
        canvas.drawArc(
            ring,
            _gap + _gapHalf,
            2 * pi - 2 * _gapHalf,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round
              ..color = color);
      }
      // Sa tête, au bout du corps.
      final head = _center + Offset.fromDirection(_gap - _gapHalf, _radius);
      _disc(canvas, head, 17, const Color(0xFFFFD600));
      _disc(canvas, head, 6, const Color(0xFF1A0030));
    }
    for (final o in _orbs) {
      _disc(canvas, o.p, 9, const Color(0xFFEA80FC));
      _disc(canvas, o.p, 4, const Color(0xFFFFFFFF));
    }
    for (final s in _shots) {
      _disc(canvas, s, 3.5, const Color(0xFFFFD54F));
    }
    for (final s in _ghostShots) {
      _disc(canvas, s, 3.5, const Color(0xFF80D8FF));
    }
    if (_ghost case final ghost?) {
      _disc(canvas, ghost, 13, const Color(0x8880D8FF));
      g._text(canvas, tr('passé', 'past'), ghost + const Offset(0, 16), size: 11, color: const Color(0xFF80D8FF), outline: true, center: true);
    }
    if (last) {
      _ring(canvas, _wheel, 80, const Color(0x33FFFFFF), 16);
      g._text(canvas, '↻', _wheel - const Offset(0, 44), size: 70, color: const Color(0xFFFFD54F), center: true);
    } else if (_safe <= 0 || (t * 12).floor().isEven) {
      _disc(canvas, _hook, 13, const Color(0xFF4FC3F7));
      _disc(canvas, _hook, 6, const Color(0xFFFFFFFF));
    }
    _drawLives(canvas);
    _drawBar(canvas, w);
  }
}
