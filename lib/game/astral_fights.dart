
part of 'dive_game.dart';

/// Mécanique de capture des poissons du monde 4 :
/// Constellation — relie les étoiles numérotées 1, 2, 3… dans l'ordre avant qu'elles s'éteignent !
class _ConstellationFight extends _HuntFight {
  _ConstellationFight(super.g, super.fish) {
    capture = 0.35;
    _spawnSet();
  }

  final List<Offset> _nodes = [];
  int _next = 0;
  double _timer = 4.5;
  double _maxTimer = 4.5;

  int get _nodeCount => (3 + fish.s.rarity.index ~/ 2).clamp(3, 5);

  void _spawnSet() {
    _nodes.clear();
    _next = 0;
    _maxTimer = g.stats.constellationTime.clamp(2.4, 8.0) * (1 + (g.stats.apexMode && fish.s.boss ? 0 : g.stats.cards.starTime));
    _timer = _maxTimer;
    final left = 44.0, right = g.size.x - 44.0;
    final top = 210.0, bottom = g.size.y - 110.0;
    for (var i = 0; i < _nodeCount; i++) {
      Offset chosen = Offset((left + right) / 2, top + i * 50);
      for (var tries = 0; tries < 50; tries++) {
        final p = Offset(left + g.fightRng.nextDouble() * (right - left), top + g.fightRng.nextDouble() * (bottom - top));
        if (_nodes.every((o) => (o - p).distance >= 74)) {
          chosen = p;
          break;
        }
      }
      _nodes.add(chosen);
    }
  }

  void _checkTouch(Offset p) {
    if (_next < _nodes.length && (p - _nodes[_next]).distance < 36) {
      Feel.play(Sfx.clic);
      Feel.light();
      _next++;
      if (_next >= _nodes.length) {
        _gain(0.34, tr('Constellation !', 'Constellation!'), _nodes.last);
        _spawnSet();
      }
    }
  }

  @override
  void update(double dt) {
    _common(dt);
    _timer -= dt;
    if (_timer <= 0 && g.sharedFight) {
      _spawnSet();
    } else if (_timer <= 0) {
      capture -= 0.16;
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

/// Monde 4, deuxième palier : l'éclipse. On ramasse des étoiles entre des faisceaux qui tournent, s'écartent et se
/// rapprochent ; elles valent plus quand les faisceaux sont serrés. La manta cache un faisceau, ceux de l'astrolabe
/// changent de sens, le requin plonge tout dans le noir, le corps du serpent ferme peu à peu l'écran.
class _AstralEclipseFight extends _HuntFight {
  @override
  bool get exclusive => true;
  _AstralEclipseFight(super.g, super.fish) {
    capture = 0.36;
    hook = target = Offset(g.size.x / 2, g.size.y * 0.52 + 130);
    camY0 = g.hookY - g.size.y * 0.5;
    _spawnObstacles();
    _spawnStar();
  }

  late Offset hook, target;
  late double camY0;
  double _angle = 0;
  Offset? _star;
  bool _armed = false;
  double _beamWarmup = 1.0;
  double _invuln = 0;
  final List<Offset> _obstacles = [];

  int get _rank => (bossRank(fish.s) - 3).clamp(0, 3);
  bool get _hidden => fish.s.id == 'boss_raie_nebuleuse';
  bool get _turns => fish.s.id == 'boss_pieuvre_astrolabe';
  bool get _dark => fish.s.id == 'boss_requin_eclipse';
  bool get _coils => fish.s.id == 'boss_hydre_constellation';
  double _way = 1, _turnIn = 5.5, _since = 9, _night = 0;

  /// Écart des faisceaux : 0 bien répartis, 1 serrés deux par deux.
  double get _tight => 0.5 - 0.5 * cos(t * 0.75);
  double _beam(int i) => _angle + (i + (i.isEven ? 1 : -1) * 0.31 * _tight) * (2 * pi / _beams);

  /// Rayon que laisse le corps du serpent.
  double get _room => min(g.size.x * 0.5, 210) - (_coils ? 52 * ((capture - 0.36) / 0.64).clamp(0.0, 1.0) : 0) - 14;

  /// Longueur du boss au centre (la manta, plus grande, est dessinée à part).
  double get _body => min(g.size.x * 0.28, 108.0);

  /// Rayon autour du centre où les rayons ne touchent pas. À partir du deuxième boss, ils n'y sont pas non plus
  /// dessinés : on voit qu'on peut passer sous lui. La manta, la première, ne le montre pas.
  double get _safe => _hidden ? 36 : _body / 2;

  /// L'étoile à attraper : le serpent qui se resserre la pousse devant lui, elle reste à portée.
  Offset get _starAt {
    final v = _star! - _center, reach = _room - 16;
    return !_coils || v.distance <= reach ? _star! : _center + v / v.distance * reach;
  }

  /// Noir total : une seconde toutes les six.
  double get _shade => !_dark || _night < 5 ? 0 : min(1.0, min((_night - 5) / 0.12, (6 - _night) / 0.12));

  @override
  Offset? ideal() {
    if (!_armed) return hook;
    var best = hook, bestScore = double.infinity;
    double danger(Offset p, double ahead) {
      final v = p - _center;
      var d = 0.0;
      for (var i = 0; i < _beams; i++) {
        final diff = ((v.direction - _beam(i) - _spin * ahead + pi) % (2 * pi) - pi).abs() * v.distance;
        if (diff < 48 && v.distance > _safe) d += (48 - diff) / 14;
      }
      for (final o in _obstacles) {
        if ((p - o).distance < 38) d += 3;
      }
      if (_coils && v.distance > _room - 22) d += 4;
      if (v.distance < 40) d += 1;
      return d;
    }

    for (var i = 0; i < 32; i++) {
      for (final r in const [0.0, 26.0, 60.0, 110.0, 170.0]) {
        final p = hook + Offset.fromDirection(i * pi / 16, r);
        if (p.dx < 20 || p.dx > g.size.x - 20 || p.dy < 190 || p.dy > g.size.y - 40) continue;
        final score = danger(p, 0.12) + danger(Offset.lerp(hook, p, 0.5)!, 0.05) + danger(p, 0.3) * 0.5 + (p - (_star == null ? p : _starAt)).distance / 170;
        if (score < bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    return best;
  }

  double get _spin => (0.6 + 0.05 * _rank + 0.026 * _ramp(12) / _stamina) * (g.stats.apexMode ? 1.1 : 1.0) * (_turns ? 0.85 : 1) * _way;
  Offset get _center => Offset(g.size.x / 2, g.size.y * 0.52);
  int get _beams => _rank == 0 && !g.stats.apexMode ? 2 : 3;
  int get _obstacleCount => (_coils ? 2 : (_rank == 0 ? 3 : 4)) + (g.stats.apexMode ? 1 : 0);

  void _spawnObstacles() {
    _obstacles.clear();
    final c = _center;
    final minR = 78.0;
    final maxR = min(g.size.x * 0.39, 148.0);
    for (var i = 0; i < _obstacleCount; i++) {
      for (var tries = 0; tries < 40; tries++) {
        final ang = (i * (2 * pi / _obstacleCount)) + (g.fightRng.nextDouble() - 0.5) * 0.55;
        final r = minR + g.fightRng.nextDouble() * max(10.0, maxR - minR);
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
      final ang = g.fightRng.nextDouble() * 2 * pi;
      final r = min(g.size.x * 0.34, 108.0) + g.fightRng.nextDouble() * 38;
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

    _night = (_night + dt) % 6;
    if (_turns) {
      _since += dt;
      _turnIn -= dt;
      if (_turnIn <= 0) {
        // Assez long pour que les rayons balaient tout l'écran avant de repartir.
        _turnIn = 5.0 + g.fightRng.nextDouble() * 1.5;
        _way = -_way;
        _since = 0;
        Feel.medium();
      }
    }
    // Ils ralentissent un instant avant de repartir dans l'autre sens : on le voit venir.
    _angle += dt * _spin * (_turns ? min(1, min(_turnIn, _since) / 0.7) : 1);
    if (_coils && _invuln <= 0 && (hook - _center).distance > _room) {
      _invuln = 1.0;
      _bitten(tr('Écrasé !', 'Crushed!'));
      target = hook = _center + (hook - _center) / (hook - _center).distance * (_room - 34);
    }
    if (_invuln <= 0 && _beamWarmup <= 0) {
      final dist = (hook - _center).distance;
      final ang = atan2(hook.dy - _center.dy, hook.dx - _center.dx);
      if (dist > _safe) {
        for (var i = 0; i < _beams; i++) {
          final ba = _beam(i);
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
    if (_star != null && (hook - _starAt).distance < 32) {
      final worth = 1 + _tight;
      _gain((0.066 - 0.004 * _rank) * worth, worth > 1.6 ? tr('Étoile serrée ! ×2', 'Tight star! ×2') : tr('Étoile !', 'Star!'), _starAt);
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
      final ba = _beam(i);
      final veiled = _hidden && i == 0;
      final from = c + Offset(cos(ba), sin(ba)) * (_hidden ? 0 : _safe);
      final end = c + Offset(cos(ba) * maxR, sin(ba) * maxR);
      if (veiled) {
        // Le rayon caché de la manta : en pointillés qui scintillent, pâle mais bien actif.
        final dash = Paint()
          ..strokeWidth = beamsActive ? 5 : 2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFB388FF).withValues(alpha: 0.3 + 0.25 * sin(t * 6).abs());
        final dir = Offset(cos(ba), sin(ba));
        for (var d = (t * 40) % 34; d < maxR; d += 34) {
          canvas.drawLine(c + dir * d, c + dir * (d + 14), dash);
        }
        continue;
      }
      canvas.drawLine(
        from,
        end,
        Paint()
          ..strokeWidth = beamsActive ? 18 : 8
          ..color = beamsActive ? const Color(0x547C4DFF) : const Color(0x287C4DFF),
      );
      canvas.drawLine(
        from,
        end,
        Paint()
          ..strokeWidth = beamsActive ? 5 : 2
          ..color = beamsActive ? Color.lerp(const Color(0xFF80D8FF), const Color(0xFFFFD54F), _tight)!.withValues(alpha: 0.93) : const Color(0x6680D8FF),
      );
    }
    // Le corps du serpent passe sous les mines et l'étoile : rien ne se cache dessous.
    if (_coils) _drawCoil(canvas, c);
    // Obstacles fixes (mines astrales rouges/violettes).
    final pulse = 0.92 + 0.08 * sin(t * 7);
    for (final o in _obstacles) {
      canvas.drawCircle(o, 22 * pulse, Paint()..color = const Color(0x44FF1744));
      drawFxAt(canvas, 'mine', o, 46 * pulse);
    }
    if (_star != null) {
      final sPulse = 1 + 0.15 * sin(t * 9);
      // Plus les faisceaux sont serrés, plus elle brille et plus elle vaut.
      canvas.drawCircle(_starAt, (24 + 14 * _tight) * sPulse, Paint()..color = const Color(0x55FFD54F));
      drawFxStar(canvas, _starAt, 14 * sPulse, const Color(0xFFFFD54F));
    }
    if (_invuln > 0) {
      canvas.drawCircle(hook, 20, Paint()..color = const Color(0x55FFFFFF));
    }
    g._drawBossFish(canvas, fish.s, c, length: _hidden ? min(w * 0.5, 200.0) : _body, dir: 1, wobble: t * 7, showMouth: false);
    if (_hidden) g._text(canvas, tr('Le rayon en pointillés touche aussi !', 'The dotted ray hits too!'), Offset(w / 2, 150), size: 13, outline: true, center: true, color: const Color(0xFFE1BEE7));
    if (_shade > 0) {
      canvas.drawRect(Rect.fromLTWH(-20, -20, w + 40, h + 40), Paint()..color = const Color(0xFF010108).withValues(alpha: 0.98 * _shade));
      canvas.drawCircle(hook, 46, Paint()..shader = Gradient.radial(hook, 46, const [Color(0x66FFF3C4), Color(0x00FFF3C4)]));
    }
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, h * 0.84), size: 15, outline: true, center: true, color: const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w, tr('Évite les rayons & failles, attrape les étoiles !', 'Avoid rays & rifts, catch the stars!'));
  }

  /// Le corps étoilé du serpent, qui se resserre autour de l'arène.
  void _drawCoil(Canvas canvas, Offset c) {
    final r = _room + 34;
    final rect = Rect.fromCircle(center: c, radius: r);
    for (final (w, color) in const [(56.0, Color(0xFF0B0722)), (48.0, Color(0xFF312A7A)), (26.0, Color(0xFF4B45B0))]) {
      canvas.drawOval(rect, Paint()..style = PaintingStyle.stroke..strokeWidth = w..color = g._furious(color));
    }
    for (var i = 0; i < 28; i++) {
      final a = i * 2 * pi / 28 + t * 0.22;
      final p = c + Offset(cos(a), sin(a)) * (r + (i.isEven ? 8 : -8));
      canvas.drawCircle(p, 2.2 + i % 3, Paint()..color = const Color(0xFFFFF3C4).withValues(alpha: 0.55 + 0.4 * sin(t * 4 + i)));
    }
  }
}
