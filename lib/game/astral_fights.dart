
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
      capture -= 0.16 * g.hurtMult;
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
  String get _hint => tr('Relie les étoiles : 1, 2, 3…', 'Link the stars: 1, 2, 3…');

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
    _drawBar(canvas, w);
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

  /// L'anneau du serpent serre et relâche : ouvert, il se ferme, reste serré, puis se rouvre.
  static const _coilOpen = 2.4, _coilClose = 1.1, _coilHold = 2.0, _coilLoosen = 0.9;
  static const _coilPeriod = _coilOpen + _coilClose + _coilHold + _coilLoosen;
  double _coilTime = 0;
  bool _edgeStar = false;

  /// Rayon laissé par le corps grand ouvert, et ce qu'il reprend en serrant (un peu plus quand la barre monte).
  double get _wide => min(g.size.x * 0.5, 210) - 30;
  double get _deep => 62 + 16 * ((capture - 0.36) / 0.64).clamp(0.0, 1.0);

  /// Serrage : 0 ouvert, 1 serré à fond.
  double _squeeze(double ahead) {
    double ease(double k) => k * k * (3 - 2 * k);
    var p = (_coilTime + ahead) % _coilPeriod;
    if (p < _coilOpen) return 0;
    p -= _coilOpen;
    if (p < _coilClose) return ease(p / _coilClose);
    p -= _coilClose;
    if (p < _coilHold) return 1;
    return 1 - ease((p - _coilHold) / _coilLoosen);
  }

  /// Rayon que laisse le corps du serpent.
  double _roomAt(double ahead) => _wide - _deep * _squeeze(ahead);
  double get _room => _roomAt(0);

  /// Longueur du boss au centre (la manta, plus grande, est dessinée à part).
  double get _body => min(g.size.x * 0.28, 108.0);

  /// Rayon autour du centre où les rayons ne touchent pas. À partir du deuxième boss, ils n'y sont pas non plus
  /// dessinés : on voit qu'on peut passer sous lui. La manta, la première, ne le montre pas.
  double get _safe => _hidden ? 36 : 47;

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
      if (_coils && v.distance > _roomAt(ahead + 0.15) - 22) d += 4;
      if (v.distance < 40) d += 1;
      return d;
    }

    for (var i = 0; i < 32; i++) {
      for (final r in const [0.0, 26.0, 60.0, 110.0, 170.0]) {
        final p = hook + Offset.fromDirection(i * pi / 16, r);
        if (p.dx < 20 || p.dx > g.size.x - 20 || p.dy < 190 || p.dy > g.size.y - 40) continue;
        final score = danger(p, 0.12) + danger(Offset.lerp(hook, p, 0.5)!, 0.05) + danger(p, 0.3) * 0.5 + (p - (_star ?? p)).distance / 170;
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

  /// Chez le serpent, une étoile sur deux est au bord : prenable seulement quand l'anneau s'écarte.
  void _spawnStar() {
    var near = min(g.size.x * 0.34, 108.0), far = near + 38;
    if (_coils) {
      // Au bord : hors de portée anneau serré, toujours à portée anneau ouvert. Sinon : toujours à portée.
      (near, far) = _edgeStar ? (_wide - 26, _wide - 4) : (_safe + 25, _wide - 62);
      _edgeStar = !_edgeStar;
    }
    for (var tries = 0; tries < 40; tries++) {
      final ang = g.fightRng.nextDouble() * 2 * pi;
      final r = near + g.fightRng.nextDouble() * max(0.0, far - near);
      final p = Offset(
        (_center.dx + cos(ang) * r).clamp(36, g.size.x - 36),
        (_center.dy + sin(ang) * r).clamp(185, g.size.y - 50),
      );
      if (_obstacles.every((o) => (o - p).distance > 46)) {
        _star = p;
        return;
      }
    }
    _star = _center + Offset(0, _coils ? -far : -110);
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
    if (_coils) {
      final before = _squeeze(0);
      _coilTime += dt;
      if (before == 0 && _squeeze(0) > 0) Feel.medium();
    }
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
    if (_coils && _invuln <= 0 && _beamWarmup <= 0 && (hook - _center).distance > _room) {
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
    if (_star != null && (hook - _star!).distance < 32) {
      final worth = 1 + _tight;
      _gain((0.066 - 0.004 * _rank) * worth, worth > 1.6 ? tr('Étoile serrée ! ×2', 'Tight star! ×2') : tr('Étoile !', 'Star!'), _star!);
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
  String get _hint => _turns
      ? tr('Prends les étoiles. Les rayons changent de sens !', 'Grab the stars. The rays switch direction!')
      : _dark
          ? tr('Prends les étoiles, évite les rayons, même dans le noir', 'Grab stars, avoid rays, even in the dark')
          : tr('Glisse : prends les étoiles, évite les rayons', 'Slide: grab stars, avoid rays');

  @override
  void arm() => _armed = true;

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
      canvas.drawCircle(_star!, (24 + 14 * _tight) * sPulse, Paint()..color = const Color(0x55FFD54F));
      drawFxStar(canvas, _star!, 14 * sPulse, const Color(0xFFFFD54F));
    }
    if (_invuln > 0) {
      canvas.drawCircle(hook, 20, Paint()..color = const Color(0x55FFFFFF));
    }
    g._drawBossFish(canvas, fish.s, c, length: _hidden ? min(w * 0.5, 200.0) : _body, dir: 1, wobble: t * 7, showMouth: false);
    if (_coils) g._text(canvas, tr('C\'est son corps : il serre, puis relâche', 'That\'s its body: it squeezes, then lets go'), Offset(w / 2, 198), size: 13, outline: true, center: true, color: const Color(0xFFFFE7A8));
    if (_hidden) g._text(canvas, tr('Le rayon en pointillés touche aussi !', 'The dotted ray hits too!'), Offset(w / 2, 198), size: 13, outline: true, center: true, color: const Color(0xFFE1BEE7));
    if (_shade > 0) {
      canvas.drawRect(Rect.fromLTWH(-20, -20, w + 40, h + 40), Paint()..color = const Color(0xFF010108).withValues(alpha: 0.98 * _shade));
      canvas.drawCircle(hook, 46, Paint()..shader = Gradient.radial(hook, 46, const [Color(0x66FFF3C4), Color(0x00FFF3C4)]));
    }
    if (!_armed) {
      g._text(canvas, tr('APPUIE POUR COMMENCER', 'TAP TO START'), Offset(w / 2, _coils ? h * 0.52 + 92 : h * 0.84), size: 15, outline: true, center: true, color: const Color(0xFFFFFFFF));
    }
    _drawBar(canvas, w);
  }

  /// Le corps étoilé du serpent, tête mordant sa queue, qui serre et relâche autour de l'arène. Son ventre clair
  /// marque la limite : au-delà, on est écrasé.
  void _drawCoil(Canvas canvas, Offset c) {
    final inner = _room + 6;
    const thick = 46.0, taper = 1.9;
    // La tête se balance en haut de l'anneau, là où elle reste à l'écran.
    final head = -pi / 2 + 0.4 * sin(t * 0.5);
    // Épaisseur du corps selon l'angle parcouru depuis le cou : la queue s'affine jusque dans la gueule.
    double width(double k) => k < 2 * pi - taper ? thick : 12 + (thick - 12) * (2 * pi - k) / taper;
    Offset polar(double a, double r) => c + Offset(cos(a), sin(a)) * r;
    Path band(double from, double Function(double k) to) {
      const n = 72;
      final path = Path();
      for (var i = 0; i <= n; i++) {
        final k = i * 2 * pi / n, p = polar(head + k, inner + to(k));
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      for (var i = n; i >= 0; i--) {
        final p = polar(head + i * 2 * pi / n, inner + from);
        path.lineTo(p.dx, p.dy);
      }
      return path..close();
    }

    Paint fill(Color color) => Paint()..color = g._furious(color);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF12102E);

    // La crête du dos.
    final slide = (t * 0.22) % (2 * pi / 26);
    for (var i = 0; i < 26; i++) {
      final k = i * 2 * pi / 26 + slide, a = head + k, r = inner + width(k) - 3;
      final fin = Path()
        ..addPolygon([polar(a - 0.07, r), polar(a + 0.09, r + width(k) * 0.42), polar(a + 0.08, r)], true);
      canvas.drawPath(fin, fill(const Color(0xFF8FB4F0)));
      canvas.drawPath(fin, edge);
    }
    final body = band(0, width);
    canvas.drawPath(body, fill(const Color(0xFF34488F)));
    canvas.drawPath(band(0, (k) => width(k) * 0.34), fill(const Color(0xFFE9D9A8)));
    canvas.drawPath(body, edge);
    // Les plaques du ventre et les constellations du dos, qui glissent avec lui.
    final scale = (t * 0.22) % (2 * pi / 48);
    final line = Paint()
      ..strokeWidth = 2
      ..color = g._furious(const Color(0xFFA8894F));
    for (var i = 0; i < 48; i++) {
      final k = i * 2 * pi / 48 + scale;
      canvas.drawLine(polar(head + k, inner + 1), polar(head + k + 0.02, inner + width(k) * 0.34), line);
    }
    Offset? last;
    for (var i = 0; i < 22; i++) {
      final k = i * 2 * pi / 22 + (t * 0.22) % (2 * pi / 22);
      final p = polar(head + k, inner + width(k) * (i % 3 == 0 ? 0.8 : 0.58));
      if (last != null && i % 4 != 0) canvas.drawLine(last, p, Paint()..strokeWidth = 1.2..color = const Color(0x99FFF3C4));
      canvas.drawCircle(p, 2 + (i % 3) * 0.8, Paint()..color = const Color(0xFFFFF3C4));
      last = p;
    }
    // Il va serrer : le ventre vire au rouge.
    if (_squeeze(0.7) > _squeeze(0)) {
      canvas.drawCircle(c, inner, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xFFFF5252).withValues(alpha: 0.45 + 0.5 * sin(t * 16).abs()));
    }

    // La tête, de profil le long de l'anneau : x vers l'avant (dans la queue), y vers l'extérieur.
    canvas.save();
    final neck = polar(head, inner + thick / 2);
    canvas.translate(neck.dx, neck.dy);
    canvas.rotate(head - pi / 2);
    canvas.scale(1, -1);
    Path shape(List<Offset> points) => Path()..addPolygon(points, true);
    void piece(Path path, Color color) {
      canvas.drawPath(path, fill(color));
      canvas.drawPath(path, edge);
    }

    // Vu dans le repère tourné, le dehors de l'anneau est du côté des y négatifs.
    for (final dx in const [-6.0, 12.0]) {
      piece(shape([Offset(dx, -22), Offset(dx - 40, -46), Offset(dx + 14, -26)]), const Color(0xFFF2CF6B));
    }
    piece(shape(const [Offset(-26, -22), Offset(10, -30), Offset(34, -18), Offset(62, -13), Offset(64, -4), Offset(30, -1), Offset(-24, 2)]), const Color(0xFF4A63B5));
    piece(shape(const [Offset(-24, 6), Offset(28, 8), Offset(56, 14), Offset(50, 22), Offset(12, 26), Offset(-22, 23)]), const Color(0xFFE9D9A8));
    for (final dx in const [36.0, 48.0]) {
      piece(shape([Offset(dx, -2), Offset(dx + 4, 8), Offset(dx + 8, -3)]), const Color(0xFFFFFFFF));
    }
    canvas.drawCircle(const Offset(14, -16), 9, Paint()..color = const Color(0x66FFD54F));
    canvas.drawCircle(const Offset(14, -16), 5.5, Paint()..color = const Color(0xFFFFE066));
    canvas.drawOval(Rect.fromCenter(center: const Offset(15, -16), width: 3, height: 9), Paint()..color = const Color(0xFF12102E));
    canvas.restore();
  }
}
