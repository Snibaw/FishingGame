
part of 'dive_game.dart';

/// Mécanique de capture du Monde 4 (poissons de base + boss 50/100/150 m) :
/// Constellation — relie les étoiles numérotées 1, 2, 3… dans l'ordre avant qu'elles s'éteignent !
class _ConstellationFight extends _HuntFight {
  _ConstellationFight(super.g, super.fish) {
    capture = fish.s.boss ? 0.25 : 0.35;
    _spawnSet();
  }

  final List<Offset> _nodes = [];
  final List<Offset> _traps = [];
  int _next = 0;
  double _timer = 4.5;
  double _maxTimer = 4.5;

  int get _nodeCount => (fish.s.boss ? 5 : (3 + fish.s.rarity.index ~/ 2).clamp(3, 5)) + (fish.s.boss && g.stats.apexMode ? 1 : 0);

  void _spawnSet() {
    _nodes.clear();
    _traps.clear();
    _next = 0;
    final apex = fish.s.boss && g.stats.apexMode;
    _maxTimer = (g.stats.constellationTime * (fish.s.boss ? (apex ? 0.68 : 0.92) : 1.0)).clamp(2.4, 8.0) * (fish.s.boss ? 1 : 1 + g.stats.cards.starTime);
    _timer = _maxTimer;
    final left = 44.0, right = g.size.x - 44.0;
    final top = 210.0, bottom = g.size.y - 110.0;
    bool ok(Offset p, double minDist) =>
        _nodes.every((o) => (o - p).distance >= minDist) && _traps.every((o) => (o - p).distance >= minDist);
    for (var i = 0; i < _nodeCount; i++) {
      Offset chosen = Offset((left + right) / 2, top + i * 50);
      for (var tries = 0; tries < 50; tries++) {
        final p = Offset(left + g.rng.nextDouble() * (right - left), top + g.rng.nextDouble() * (bottom - top));
        if (ok(p, 74)) {
          chosen = p;
          break;
        }
      }
      _nodes.add(chosen);
    }
    if (fish.s.boss) {
      final trapCount = (fish.s.minDepth >= 100 ? 2 : 1) + (apex ? 2 : 0);
      for (var i = 0; i < trapCount; i++) {
        for (var tries = 0; tries < 40; tries++) {
          final p = Offset(left + g.rng.nextDouble() * (right - left), top + g.rng.nextDouble() * (bottom - top));
          if (ok(p, 68)) {
            _traps.add(p);
            break;
          }
        }
      }
    }
  }

  void _checkTouch(Offset p) {
    for (final trap in _traps) {
      if ((p - trap).distance < 26) {
        capture -= 0.22;
        _bitten(tr('Étoile piège !', 'Trap star!'));
        _spawnSet();
        return;
      }
    }
    if (_next < _nodes.length && (p - _nodes[_next]).distance < 36) {
      Feel.play(Sfx.clic);
      Feel.light();
      _next++;
      if (_next >= _nodes.length) {
        _gain(fish.s.boss ? 0.20 : 0.34, tr('Constellation !', 'Constellation!'), _nodes.last);
        _spawnSet();
      }
    }
  }

  @override
  void update(double dt) {
    _common(dt);
    _timer -= dt;
    if (_timer <= 0) {
      capture -= fish.s.boss ? 0.22 : 0.16;
      _bitten(tr('Éteinte !', 'Gone out!'));
      _spawnSet();
    }
    _checkEnd();
  }

  @override
  void down(Offset p) => _checkTouch(p);

  @override
  void move(Offset p) => _checkTouch(p);

  @override
  void render(Canvas canvas, double w, double h) {
    // Silhouette du poisson en fond.
    g._drawBossFish(canvas, fish.s, Offset(w / 2, h * 0.56), length: _len * 0.55, dir: sin(t * 1.4) >= 0 ? 1 : -1, wobble: t * 6, showMouth: false);
    // Fils dorés reliant les étoiles déjà touchées.
    final lineP = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFD54F);
    for (var i = 1; i < _next; i++) {
      canvas.drawLine(_nodes[i - 1], _nodes[i], lineP);
    }
    // Étoiles pièges rouges (boss).
    for (final trap in _traps) {
      canvas.drawCircle(trap, 22, Paint()..color = const Color(0x55FF1744));
      canvas.drawCircle(trap, 12, Paint()..color = const Color(0xFFFF5252));
      g._text(canvas, '×', trap - const Offset(0, 9), size: 15, outline: true, center: true);
    }
    // Étoiles numérotées.
    final ratio = (_timer / _maxTimer).clamp(0.0, 1.0);
    for (var i = 0; i < _nodes.length; i++) {
      final p = _nodes[i];
      final done = i < _next;
      final active = i == _next;
      if (active) {
        canvas.drawCircle(
          p,
          24 + 14 * ratio,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xCC80D8FF),
        );
      }
      canvas.drawCircle(
        p,
        done ? 16 : (active ? 22 : 18),
        Paint()..color = done ? const Color(0xFFFFD54F) : (active ? const Color(0xFF40C4FF) : const Color(0xFF3F51B5)),
      );
      canvas.drawCircle(
        p,
        done ? 16 : (active ? 22 : 18),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFFFFFFF),
      );
      g._text(canvas, '${i + 1}', p - const Offset(0, 9), size: 15, outline: true, center: true);
    }
    _drawBar(canvas, w, tr('Relie les étoiles dans l\'ordre (1 → 2 → 3…) !', 'Link the stars in order (1 → 2 → 3…)!'));
  }
}

/// Boss moyens de la mer astrale (200–350 m) : faisceaux d'éclipse rotatifs + obstacles fixes + étoiles dorées.
class _AstralEclipseFight extends _HuntFight {
  _AstralEclipseFight(super.g, super.fish) {
    capture = 0.20;
    hook = Offset(g.size.x / 2, g.size.y * 0.78);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.5;
    _spawnObstacles();
    _spawnStar();
  }

  late Offset hook, target;
  late double camY0;
  double _angle = 0;
  Offset? _star;
  int _hits = 0;
  bool _armed = false;
  double _beamWarmup = 1.0;
  double _invuln = 0;
  final List<Offset> _obstacles = [];

  int get _rank => ((fish.s.minDepth - 200) / 50).round().clamp(0, 3);
  Offset get _center => Offset(g.size.x / 2, g.size.y * 0.52);
  int get _beams => 2 + (_rank >= 2 ? 2 : _rank) + (g.stats.apexMode ? 1 : 0);
  int get _obstacleCount => 3 + (_rank >= 2 ? 2 : _rank) + (g.stats.apexMode ? 2 : 0);

  void _spawnObstacles() {
    _obstacles.clear();
    final c = _center;
    final minR = 78.0;
    final maxR = min(g.size.x * 0.39, 148.0);
    for (var i = 0; i < _obstacleCount; i++) {
      for (var tries = 0; tries < 40; tries++) {
        final ang = (i * (2 * pi / _obstacleCount)) + (g.rng.nextDouble() - 0.5) * 0.55;
        final r = minR + g.rng.nextDouble() * max(10.0, maxR - minR);
        final p = Offset(
          (c.dx + cos(ang) * r).clamp(40, g.size.x - 40),
          (c.dy + sin(ang) * r).clamp(185, g.size.y - 55),
        );
        final farFromHook = (p - hook).distance > 70;
        final farFromOthers = _obstacles.every((o) => (o - p).distance > 58);
        if (farFromHook && farFromOthers) {
          _obstacles.add(p);
          break;
        }
      }
    }
  }

  void _spawnStar() {
    for (var tries = 0; tries < 40; tries++) {
      final ang = g.rng.nextDouble() * 2 * pi;
      final r = min(g.size.x * 0.34, 108.0) + g.rng.nextDouble() * 38;
      final p = Offset(
        (_center.dx + cos(ang) * r).clamp(36, g.size.x - 36),
        (_center.dy + sin(ang) * r).clamp(185, g.size.y - 50),
      );
      if (_obstacles.every((o) => (o - p).distance > 46)) {
        _star = p;
        return;
      }
    }
    _star = _center + const Offset(0, -110);
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    if (!_armed) {
      g.hookX = hook.dx;
      g.hookY = camY0 + hook.dy;
      return;
    }
    if (_beamWarmup > 0) _beamWarmup = max(0, _beamWarmup - dt);
    if (_invuln > 0) _invuln = max(0, _invuln - dt);
    hook += (target - hook) * min(1.0, dt * 14);
    hook = Offset(hook.dx.clamp(18, g.size.x - 18), hook.dy.clamp(160, g.size.y - 30));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;

    final dir = _hits % 2 == 0 ? 1.0 : -1.0;
    _angle += dt * (0.78 + 0.16 * _rank + 0.05 * _hits) * (g.stats.apexMode ? 1.35 : 1.0) * dir;
    if (_invuln <= 0 && _beamWarmup <= 0) {
      final dist = (hook - _center).distance;
      final ang = atan2(hook.dy - _center.dy, hook.dx - _center.dx);
      if (dist > 36) {
        for (var i = 0; i < _beams; i++) {
          final ba = _angle + i * (2 * pi / _beams);
          var d = (ang - ba).abs() % (2 * pi);
          if (d > pi) d = 2 * pi - d;
          if (d * dist < 11) {
            _invuln = 1.0;
            _bitten(tr('Éclipsé !', 'Eclipsed!'));
            break;
          }
        }
      }
    }
    if (_invuln <= 0) {
      for (final o in _obstacles) {
        if ((hook - o).distance < 21) {
          _invuln = 1.0;
          _bitten(tr('Faille !', 'Rift!'));
          break;
        }
      }
    }
    if (_star != null && (hook - _star!).distance < 32) {
      _hits++;
      _gain(0.095 - 0.008 * _rank, tr('Étoile !', 'Star!'), _star!);
      _spawnStar();
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    if (!_armed) {
      _armed = true;
      target = p;
      Feel.light();
      return;
    }
    target = p;
  }

  @override
  void move(Offset p) {
    if (!_armed) return;
    target = p;
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _center;
    final maxR = max(w, h) * 0.65;
    final beamsActive = _armed && _beamWarmup <= 0;
    for (var i = 0; i < _beams; i++) {
      final ba = _angle + i * (2 * pi / _beams);
      final end = c + Offset(cos(ba) * maxR, sin(ba) * maxR);
      canvas.drawLine(
        c,
        end,
        Paint()
          ..strokeWidth = beamsActive ? 18 : 8
          ..color = beamsActive ? const Color(0x557C4DFF) : const Color(0x287C4DFF),
      );
      canvas.drawLine(
        c,
        end,
        Paint()
          ..strokeWidth = beamsActive ? 5 : 2
          ..color = beamsActive ? const Color(0xEE80D8FF) : const Color(0x6680D8FF),
      );
    }
    // Obstacles fixes (mines astrales rouges/violettes).
    final pulse = 0.92 + 0.08 * sin(t * 7);
    for (final o in _obstacles) {
      canvas.drawCircle(o, 22 * pulse, Paint()..color = const Color(0x44FF1744));
      canvas.drawCircle(o, 15, Paint()..color = const Color(0xFF280614));
      canvas.drawCircle(
        o,
        15,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFFF5252),
      );
      canvas.drawCircle(o, 6, Paint()..color = const Color(0xFFFF8A80));
    }
    if (_star != null) {
      final sPulse = 1 + 0.15 * sin(t * 9);
      canvas.drawCircle(_star!, 24 * sPulse, Paint()..color = const Color(0x55FFD54F));
      canvas.drawCircle(_star!, 12 * sPulse, Paint()..color = const Color(0xFFFFD54F));
    }
    if (_invuln > 0) {
      canvas.drawCircle(hook, 20, Paint()..color = const Color(0x55FFFFFF));
    }
    g._drawBossFish(canvas, fish.s, c, length: min(w * 0.28, 108.0), dir: 1, wobble: t * 7, showMouth: false);
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, h * 0.84), size: 15, outline: true, center: true, color: const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w, tr('Évite les rayons & failles, attrape les étoiles !', 'Avoid rays & rifts, catch the stars!'));
  }
}

/// Boss profonds de la mer astrale (450–950 m) : singularité gravitationnelle + astéroïdes orbitaux.
class _AstralSingularityFight extends _HuntFight {
  _AstralSingularityFight(super.g, super.fish) {
    capture = 0.12;
    hook = Offset(g.size.x / 2, g.size.y * 0.78);
    target = hook;
    camY0 = g.hookY - g.size.y * 0.5;
    _spawnShard();
  }

  late Offset hook, target;
  late double camY0;
  double _orbit = 0;
  Offset? _shard;
  bool _shardInside = true; // Alterne intérieur (centre) et extérieur du cercle.
  int _count = 0;
  bool _armed = false;
  double _invuln = 0;

  int get _rank => fish.s.minDepth >= 900 ? 2 : (fish.s.minDepth >= 650 ? 1 : 0);
  Offset get _center => Offset(g.size.x / 2, g.size.y * 0.55);
  bool get _pulling => ((t / 3.5).floor() % 2 == 0);
  // 1re rencontre : 4 boules, 2e : 6 boules, 3e : 8 boules (+2 en Apex).
  int get _rocks => 4 + _rank * 2 + (g.stats.apexMode ? 2 : 0);

  void _spawnShard() {
    if (_shardInside) {
      // Boule jaune au centre : le joueur doit traverser la couronne de boules pour y entrer.
      _shard = _center;
    } else {
      // Objectif à l'extérieur du cercle : le joueur doit ressortir entre les boules.
      final ang = g.rng.nextDouble() * 2 * pi;
      final r = min(g.size.x * 0.40, 148.0);
      _shard = Offset(
        (_center.dx + cos(ang) * r).clamp(32, g.size.x - 32),
        (_center.dy + sin(ang) * r).clamp(195, g.size.y - 46),
      );
    }
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = camY0;
    if (!_armed) {
      g.hookX = hook.dx;
      g.hookY = camY0 + hook.dy;
      return;
    }
    if (_invuln > 0) _invuln = max(0, _invuln - dt);
    final toC = _center - hook;
    final dC = max(1.0, toC.distance);
    final force = (_pulling ? 48.0 : -40.0) * (1 - g.stats.gravityControl * 0.65) * (g.stats.apexMode ? 1.35 : 1.0);
    hook += (target - hook) * min(1.0, dt * 13) + (toC / dC) * force * dt;
    hook = Offset(hook.dx.clamp(18, g.size.x - 18), hook.dy.clamp(160, g.size.y - 30));
    g.hookX = hook.dx;
    g.hookY = camY0 + hook.dy;

    _orbit += dt * (0.90 + 0.16 * _rank + 0.022 * _count) * (g.stats.apexMode ? 1.30 : 1.0);
    final ringR = min(g.size.x * 0.28, 108.0);
    if (_invuln <= 0) {
      for (var i = 0; i < _rocks; i++) {
        final a = _orbit + i * (2 * pi / _rocks);
        final rock = _center + Offset(cos(a) * ringR, sin(a) * ringR);
        if ((hook - rock).distance < 21) {
          _invuln = 1.0;
          _bitten(tr('Astéroïde !', 'Asteroid!'));
          break;
        }
      }
    }
    // La singularité ne blesse plus quand l'objectif jaune est au centre (on doit pouvoir l'atteindre).
    if (!_shardInside && _invuln <= 0 && dC < 26) {
      _invuln = 1.0;
      _bitten(tr('Singularité !', 'Singularity!'));
      final push = (hook - _center);
      final dir = push.distance > 1 ? push / push.distance : const Offset(0, 1);
      hook = _center + dir * 70;
      target = hook;
    }
    if (_shard != null && (hook - _shard!).distance < 32) {
      _count++;
      _gain(0.085 - 0.006 * _rank, _shardInside ? tr('Noyau pris !', 'Core taken!') : tr('Supernova !', 'Supernova!'), _shard!);
      _shardInside = !_shardInside;
      _spawnShard();
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    if (!_armed) {
      _armed = true;
      target = p;
      Feel.light();
      return;
    }
    target = p;
  }

  @override
  void move(Offset p) {
    if (!_armed) return;
    target = p;
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _center;
    final ringR = min(w * 0.28, 108.0);
    // Boss placé plus petit au-dessus de l'arène pour ne jamais masquer la singularité ni les astéroïdes.
    g._drawBossFish(
      canvas,
      fish.s,
      Offset(w / 2, max(130.0, c.dy - ringR - 44)),
      length: min(w * 0.24, 96.0),
      dir: cos(t * 0.9) >= 0 ? 1 : -1,
      wobble: t * 8,
      showMouth: false,
    );
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _pulling ? const Color(0x55B388FF) : const Color(0x5540C4FF),
    );
    canvas.drawCircle(c, 34, Paint()..color = const Color(0xAA0A061A));
    canvas.drawCircle(
      c,
      34,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _shardInside
            ? const Color(0xFFFFD54F)
            : (_pulling ? const Color(0xFFEA80FC) : const Color(0xFF80D8FF)),
    );
    for (var i = 0; i < _rocks; i++) {
      final a = _orbit + i * (2 * pi / _rocks);
      final rock = c + Offset(cos(a) * ringR, sin(a) * ringR);
      canvas.drawCircle(rock, 14, Paint()..color = const Color(0xFF7E57C2));
      canvas.drawCircle(rock, 10, Paint()..color = const Color(0xFFD1C4E9));
    }
    if (_shard != null) {
      final pulse = 1 + 0.14 * sin(t * 10);
      canvas.drawCircle(_shard!, 22 * pulse, Paint()..color = const Color(0x66FFD54F));
      canvas.drawCircle(_shard!, 11 * pulse, Paint()..color = const Color(0xFFFFF59D));
    }
    if (_invuln > 0) {
      canvas.drawCircle(hook, 20, Paint()..color = const Color(0x55FFFFFF));
    }
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, h * 0.84), size: 15, outline: true, center: true, color: const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w, _shardInside ? tr('Entre dans le cercle pour la boule jaune !', 'Enter the circle for the yellow orb!') : tr('Ressors du cercle vers l\'objectif doré !', 'Leave the circle toward the golden goal!'));
  }
}
