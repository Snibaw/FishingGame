part of 'dive_game.dart';

/// Base des combats de la mer astrale où l'on trace du doigt entre des étoiles.
abstract class _StarFight extends _HuntFight {
  _StarFight(super.g, super.fish) {
    capture = 0.28;
  }

  /// Position du doigt, null quand il est levé.
  Offset? _finger;

  Offset get _c => Offset(g.size.x / 2, g.size.y * 0.55);

  /// Le fil de constellation laisse plus de temps.
  double get _ease => (g.stats.constellationTime / 4.5).clamp(1.0, 1.6) * (_isApex ? 0.78 : 1);

  void _tick(double dt) {
    _common(dt);
    g.camY = startY - g.size.y * 0.5;
  }

  void _slip(String text, double cost) {
    errors++;
    _hurt(_isApex ? cost * 1.3 : cost);
    shake = 0.35;
    Feel.heavy();
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.3, const Color(0xFFFF8A80), big: true));
  }

  @override
  void up() => _finger = null;

  void _star(Canvas canvas, Offset p, double r, Color color, String label, {bool halo = false, double alpha = 1}) {
    if (halo) canvas.drawCircle(p, r * 2.1, Paint()..shader = Gradient.radial(p, r * 2.1, [color.withValues(alpha: 0.7 * alpha), color.withValues(alpha: 0)]));
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, d = i.isEven ? r * 1.25 : r * 0.74;
      final q = p + Offset(cos(a) * d, sin(a) * d);
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..color = const Color(0xFFFFFFFF).withValues(alpha: 0.9 * alpha));
    if (label.isNotEmpty) g._text(canvas, label, p - const Offset(0, 11), size: 17, bold: true, outline: true, center: true);
  }

  void _thread(Canvas canvas, List<Offset> line, [Color color = const Color(0xFFFFD54F)]) {
    if (line.length < 2) return;
    final path = Path()..addPolygon(line, false);
    for (final (w, a) in const [(12.0, 0.3), (4.0, 1.0)]) {
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = color.withValues(alpha: a));
    }
  }

  void _timeLeft(Canvas canvas, double w, double h, double k) {
    k = k.clamp(0.0, 1.0);
    final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h - 60), width: (w - 120) * k, height: 8), const Radius.circular(4));
    canvas.drawRRect(r, Paint()..color = k < 0.3 ? const Color(0xFFFF5252) : const Color(0xFF80D8FF));
  }
}

/// Monde 4, premier palier : la constellation qui dérive. On relie les étoiles dans l'ordre pendant qu'elles
/// tournent autour du boss. Chez le crabe du Zodiaque une étoile s'éteint et une autre s'allume ailleurs,
/// la dernière étoile du narval est une comète à rattraper.
class _DriftFight extends _StarFight {
  _DriftFight(super.g, super.fish);

  int get _kind => bossRank(fish.s).clamp(0, 2);

  final List<Offset> _nodes = [], _traps = [];
  int _next = 0;
  double _turn = 0, _way = 1, _left = 0, _full = 1, _wait = 0.7, _swap = 0, _comet = 0;

  /// Étoile qui change de place : d'où elle part, et l'avancée de son voyage.
  int _moving = -1;
  double _fade = 1;

  int get _count => min(7, 4 + _ramp(10) ~/ 2);

  @override
  bool get _midRound => _nodes.isNotEmpty;
  double get _spin => (0.24 + 0.045 * _ramp(10)) * _way;

  Offset _at(Offset p, [double ahead = 0]) {
    final a = _turn + _spin * ahead, c = cos(a), s = sin(a);
    return _c + Offset(p.dx * c - p.dy * s, (p.dx * s + p.dy * c) * 1.25);
  }

  Offset _node(int i, [double ahead = 0]) {
    if (_kind == 2 && i == _nodes.length - 1) {
      // La comète file sur sa propre orbite.
      final a = _comet + 1.35 * ahead;
      return _c + Offset(cos(a) * g.size.x * 0.39, sin(a) * g.size.x * 0.52);
    }
    return _at(_nodes[i], ahead);
  }

  Offset _free() {
    final rMax = g.size.x * 0.4;
    var best = Offset(0, rMax * 0.6), bestD = -1.0;
    for (var i = 0; i < 40; i++) {
      final a = g.rng.nextDouble() * 2 * pi, r = 58 + (rMax - 58) * sqrt(g.rng.nextDouble());
      final p = Offset(cos(a) * r, sin(a) * r);
      final others = [..._nodes, ..._traps];
      final d = others.isEmpty ? 999.0 : others.map((o) => (o - p).distance).reduce(min);
      if (d > bestD) {
        bestD = d;
        best = p;
      }
      if (d > 84) break;
    }
    return best;
  }

  void _deal() {
    _nodes.clear();
    _traps.clear();
    _next = 0;
    _way = -_way;
    _moving = -1;
    _swap = 1.0;
    for (var i = 0; i < _count; i++) {
      _nodes.add(_free());
    }
    for (var i = 0; i < min(3, 1 + _ramp(10) ~/ 3) + (_isApex ? 1 : 0); i++) {
      _traps.add(_free());
    }
    _full = _left = (1.6 + 0.62 * _count + (_kind == 2 ? 0.8 : 0)) * _ease * max(0.72, 1 - 0.035 * _ramp(10));
  }

  @override
  void onSecondChance() {
    _nodes.clear();
    _wait = 0.8;
  }

  @override
  void update(double dt) {
    _tick(dt);
    if (_nodes.isEmpty) {
      _wait -= dt;
      if (_wait <= 0) _deal();
      _checkEnd();
      return;
    }
    _turn += _spin * dt;
    _comet += 1.35 * dt;
    _fade = min(1, _fade + dt * 2.6);
    if (_kind == 1) {
      _swap -= dt;
      if (_swap <= 0) {
        // Jamais l'étoile qu'on est en train de viser.
        _swap = max(0.8, 1.5 - 0.08 * _ramp(10));
        final later = [for (var i = _next + 1; i < _nodes.length; i++) i];
        if (later.isNotEmpty) {
          _moving = later[g.rng.nextInt(later.length)];
          _nodes[_moving] = _free();
          _fade = 0;
        }
      }
    }
    _left -= dt;
    final f = _finger;
    if (_left <= 0) {
      _slip(tr('Éteinte !', 'Gone out!'), 0.16);
      _again();
    } else if (f != null) {
      _touch(f);
    }
    _checkEnd();
  }

  void _again() {
    _nodes.clear();
    _wait = 0.35;
  }

  void _touch(Offset p) {
    if (_nodes.isEmpty) return;
    if (_traps.any((o) => (_at(o) - p).distance < 24)) {
      _slip(tr('Étoile piège !', 'Trap star!'), 0.14);
      return _again();
    }
    if ((_node(_next) - p).distance > 36) return;
    _next++;
    Feel.light();
    Feel.play(Sfx.clic);
    if (_next < _nodes.length) return;
    _gain(0.095, tr('Constellation !', 'Constellation!'), _node(_next - 1));
    Feel.play(Sfx.pieces);
    _again();
  }

  @override
  void down(Offset p) {
    _finger = p;
    _touch(p);
  }

  @override
  void move(Offset p) {
    // Le doigt peut traverser plusieurs images d'un coup.
    final from = _finger ?? p;
    final steps = max(1, ((p - from).distance / 18).ceil());
    for (var i = 1; i <= steps && _nodes.isNotEmpty; i++) {
      _touch(Offset.lerp(from, p, i / steps)!);
    }
    _finger = p;
  }

  @override
  Offset? ideal() {
    if (_nodes.isEmpty) return null;
    final to = _node(_next, 0.14), from = _finger ?? to;
    // Contourner les étoiles pièges.
    for (final o in _traps) {
      final q = _at(o, 0.1);
      if ((q - from).distance > 1 && _StrokeFight._distTo(q, from, to) < 40 && (q - to).distance > 30) {
        final d = to - from, n = Offset(-d.dy, d.dx) / max(1.0, d.distance);
        final side = ((q - from).dx * n.dx + (q - from).dy * n.dy) > 0 ? -1.0 : 1.0;
        return q + n * side * 62;
      }
    }
    return to;
  }

  @override
  void render(Canvas canvas, double w, double h) {
    g._drawBossFish(canvas, fish.s, _c, length: _len * 0.62, wobble: t * 5, variant: fish.variant, showMouth: false);
    if (_nodes.isNotEmpty) {
      _thread(canvas, [for (var i = 0; i < _next; i++) _node(i), if (_next > 0 && _finger != null) _finger!]);
      for (final o in _traps) {
        final p = _at(o);
        canvas.drawCircle(p, 30, Paint()..shader = Gradient.radial(p, 30, const [Color(0xAAFF1744), Color(0x00FF1744)]));
        canvas.drawCircle(p, 15, Paint()..color = const Color(0xFF3B0A18));
        canvas.drawCircle(p, 15, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF5252));
        g._text(canvas, '×', p - const Offset(0, 11), size: 18, outline: true, center: true);
      }
      for (var i = _nodes.length - 1; i >= 0; i--) {
        final done = i < _next, active = i == _next, comet = _kind == 2 && i == _nodes.length - 1;
        if (comet) {
          for (var k = 1; k < 12; k++) {
            final q = _node(i, -k * 0.045);
            canvas.drawCircle(q, 15.0 - k, Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.42 * (1 - k / 12)));
          }
        }
        _star(canvas, _node(i), active ? 20 : 17, done ? const Color(0xFFFFB300) : (active ? const Color(0xFF29B6F6) : const Color(0xFF5C6BC0)), '${i + 1}',
            halo: active || comet, alpha: i == _moving ? _fade : 1);
      }
      _timeLeft(canvas, w, h, _left / _full);
    }
    _drawBar(canvas, w, tr('Relie les étoiles dans l\'ordre !', 'Link the stars in order!'));
  }
}

/// Monde 4, troisième palier : la fronde. On fait tourner le doigt autour du trou noir pour prendre de la vitesse,
/// puis on lâche quand la ligne de tir passe sur le boss. Le trou noir du calmar quasar crache un jet à éviter,
/// le dragon demande de passer d'un trou à l'autre, la baleine de changer de sens à chaque tour.
class _SlingFight extends _StarFight {
  _SlingFight(super.g, super.fish) {
    _pos = _holes.first + Offset(0, _radius);
  }

  int get _kind => (bossRank(fish.s) - 7).clamp(0, 2);

  late Offset _pos;
  double _power = 0, _angle = pi / 2, _dir = 1, _bossT = 0, _turned = 0, _rest = 0.4, _back = 0, _sinceAimed = 9;

  /// Sens voulu par la baleine, et trou en cours chez le dragon.
  double _want = 1;
  int _hole = 0;

  /// Tir en cours : direction, et s'il a touché.
  Offset? _shot;
  double _shotT = 0;

  /// Jet du quasar : angle, et temps depuis son annonce.
  double _jet = 0, _jetT = -1.6;

  double get _radius => _kind == 1 ? 58 : 82;
  double get _arena => g.size.y * 0.57;
  List<Offset> get _holes => _kind == 1
      ? [Offset(g.size.x * 0.27, _arena + 74), Offset(g.size.x * 0.73, _arena - 60)]
      : [Offset(g.size.x / 2, _arena)];
  double get _need => _kind == 2 ? 3 : (_kind == 1 ? 2.6 : 2.2);

  /// Le contrôle de la gravité aide un peu à prendre de la vitesse.
  /// En Apex, seule l'ancre compte : la carte Stabilisateur n'aide pas.
  double get _grip => (1 + 0.4 * (_isApex ? 1 - (1 - g.stats.gravityControl) / (1 - g.stats.cards.gravityGuard) : g.stats.gravityControl)) * (_isApex ? 0.85 : 1);

  double get _bossSpeed => (0.42 + 0.03 * _ramp(6)) * (_isApex ? 1.25 : 1);

  Offset _bossAt([double ahead = 0]) {
    final a = _bossT + ahead * _bossSpeed;
    return Offset(g.size.x / 2 + cos(a) * g.size.x * 0.33, _arena + sin(a) * min(g.size.y * 0.27, 235));
  }

  double get _bossLen => min(g.size.x * 0.38, 150);
  Offset get _tangent => Offset(-sin(_angle), cos(_angle)) * _dir;
  bool get _ready => _power >= 1;

  /// La ligne de tir passe-t-elle sur le boss ?
  bool _aimed([double ahead = 0]) {
    final d = _bossAt(0.12 + ahead) - _pos, dir = _tangent;
    final along = d.dx * dir.dx + d.dy * dir.dy;
    return along > 0 && (d.dx * dir.dy - d.dy * dir.dx).abs() < 46;
  }

  @override
  void onSecondChance() => _reset();

  void _reset() {
    _power = 0;
    _turned = 0;
    _hole = 0;
    _shot = null;
    _rest = 0.35;
    _jetT = -1.4;
  }

  @override
  void update(double dt) {
    _tick(dt);
    _bossT += dt * _bossSpeed;
    if (_rest > 0) _rest -= dt;
    final shot = _shot;
    if (shot != null) {
      _shotT += dt;
      _pos += shot * 1500 * dt;
      if ((_pos - _bossAt()).distance < _bossLen * 0.42) {
        g.flash = 0.4;
        _gain(0.145, tr('Percuté !', 'Direct hit!'), _bossAt());
        Feel.heavy();
        Feel.play(Sfx.ferre);
        _reset();
      } else if (_shotT > 0.6) {
        _slip(tr('À côté !', 'Missed!'), 0.1);
        _reset();
      }
      _checkEnd();
      return;
    }
    _leak(dt * 0.012);
    _sinceAimed = _ready && _aimed() ? 0 : _sinceAimed + dt;
    final f = _finger;
    final centre = _holes[_hole];
    if (f == null) {
      _power = max(0, _power - dt * 0.25);
    } else if (_rest <= 0) {
      final want = (f - centre).direction;
      var d = want - _angle;
      d = (d + pi) % (2 * pi) - pi;
      // L'hameçon suit le doigt autour du trou, sans jamais le traverser.
      final step = d.clamp(-11.0 * dt, 11.0 * dt);
      _angle += step;
      // La ligne de tir ne se retourne que si on repart franchement dans l'autre sens.
      _back = step.sign == _dir ? 0 : _back + step.abs();
      if (_back > (_ready ? 2.2 : 0.7)) {
        _dir = -_dir;
        _back = 0;
      }
      final good = _kind != 2 || step.sign == _want;
      final gain = step.abs() / (2 * pi) / _need * _grip;
      final cap = _kind == 1 && _hole == 0 ? 0.5 : 1.0;
      if (good) {
        if (_power < cap && _power + gain >= cap) Feel.medium();
        _power = max(_power, min(cap, _power + gain));
        _turned += step.abs();
      } else if (!_ready && step.abs() > 1.2 * dt) {
        _power = max(0, _power - gain * 1.5);
      }
      if (_kind == 2 && _turned >= 2 * pi && !_ready) {
        _turned = 0;
        _want = -_want;
        Feel.medium();
      }
      if (_kind == 1 && _hole == 0 && _power >= 0.5 && (f - _holes[1]).distance < (f - _holes[0]).distance) {
        _hole = 1;
        _angle = (f - _holes[1]).direction;
        Feel.light();
      }
    }
    // Il glisse d'un trou à l'autre, il ne saute pas.
    final spot = _holes[_hole] + Offset(cos(_angle), sin(_angle)) * _radius;
    final away = spot - _pos;
    _pos += away.distance < 40 ? away : away / away.distance * min(away.distance, 1500 * dt);
    if (_kind == 0) _updateJet(dt);
    _checkEnd();
  }

  static const _jetWarn = 0.95, _jetFire = 0.55;

  void _updateJet(double dt) {
    final before = _jetT;
    _jetT += dt;
    if (before < 0 && _jetT >= 0) {
      // Il vise un peu devant l'hameçon : il faut s'arrêter ou repartir dans l'autre sens.
      _jet = _angle + _dir * 1.1;
      Feel.light();
    }
    if (_jetT >= _jetWarn && _jetT < _jetWarn + _jetFire) {
      final d = ((_angle - _jet + pi) % (2 * pi) - pi).abs();
      if (d < 0.3) {
        _slip(tr('Le jet !', 'The jet!'), 0.12);
        _power = max(0, _power - 0.5);
        _jetT = -1.8;
      }
    }
    if (_jetT > _jetWarn + _jetFire) _jetT = -max(0.9, 1.8 - 0.12 * _ramp(6));
  }

  @override
  void down(Offset p) => _finger = p;

  @override
  void move(Offset p) => _finger = p;

  @override
  void up() {
    _finger = null;
    if (_shot != null || _rest > 0 || _power < 0.35) return;
    if (!_ready) {
      _slip(tr('Pas assez vite !', 'Not fast enough!'), 0.05);
      return _reset();
    }
    // Un doigt se lève toujours un peu tard : si la ligne était dorée à l'instant, le tir part sur lui.
    final to = _bossAt((_bossAt() - _pos).distance / 1500) - _pos;
    _shot = _sinceAimed < 0.17 ? to / to.distance : _tangent;
    _shotT = 0;
    Feel.heavy();
    Feel.play(Sfx.esquive);
  }

  @override
  Offset? ideal() {
    if (_shot != null || _rest > 0) return null;
    if (_ready && _aimed(0.12)) return null;
    final jet = _kind == 0 && _jetT >= 0 && _jetT < _jetWarn + _jetFire;
    final near = ((_angle - _jet + pi) % (2 * pi) - pi).abs();
    final way = jet && near < 1.0 ? ((_angle - _jet + pi) % (2 * pi) - pi).sign : (_kind == 2 ? _want : 1.0);
    if (_kind == 1 && _hole == 0 && _power >= 0.5) return _holes[1] + const Offset(0, 60);
    if (_ready && !(jet && near < 1.0)) {
      // Se placer là où la ligne passera sur le boss, puis l'attendre.
      final to = _bossAt(0.3);
      var best = _angle, bestD = double.infinity;
      for (var i = 0; i < 72; i++) {
        final a = i * pi / 36, at = _holes[_hole] + Offset(cos(a), sin(a)) * _radius, dir = Offset(-sin(a), cos(a)) * _dir, d = to - at;
        final miss = (d.dx * dir.dy - d.dy * dir.dx).abs();
        if (d.dx * dir.dx + d.dy * dir.dy > 0 && miss < bestD) {
          bestD = miss;
          best = a;
        }
      }
      return _holes[_hole] + Offset(cos(best), sin(best)) * _radius;
    }
    final a = _angle + way;
    return _holes[_hole] + Offset(cos(a), sin(a)) * _radius;
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final boss = _bossAt();
    final aimed = _shot == null && _ready && _aimed();
    if (_ready && _shot == null) {
      // La ligne de tir : dorée quand elle passe sur lui.
      final dir = _tangent;
      for (var d = 26.0; d < 620; d += 17) {
        canvas.drawCircle(_pos + dir * d, aimed ? 4.5 : 3, Paint()..color = (aimed ? const Color(0xFFFFD54F) : const Color(0xFFB3E5FC)).withValues(alpha: 0.95 - d / 760));
      }
    }
    if (aimed) drawFishGlow(canvas, fish.s, boss, length: _bossLen, color: const Color(0xFFFFD54F), alpha: 0.9);
    g._drawBossFish(canvas, fish.s, boss, length: _bossLen, wobble: t * 6, variant: fish.variant, showMouth: false);
    for (final (i, c) in _holes.indexed) {
      final on = i == _hole || (_kind == 1 && _power >= 0.5);
      if (_kind == 0 && _jetT >= 0) {
        final fire = _jetT >= _jetWarn;
        final dir = Offset(cos(_jet), sin(_jet));
        canvas.drawLine(
            c,
            c + dir * 420,
            Paint()
              ..strokeWidth = fire ? 48 : 6 + 18 * _jetT / _jetWarn
              ..strokeCap = StrokeCap.round
              ..color = fire ? const Color(0xCCEA80FC) : const Color(0x55FF5252));
        if (fire) canvas.drawLine(c, c + dir * 420, Paint()..strokeWidth = 18..strokeCap = StrokeCap.round..color = const Color(0xFFFFFFFF));
      }
      final r = _radius * 0.5;
      canvas.drawCircle(c, _radius * 1.5, Paint()..shader = Gradient.radial(c, _radius * 1.5, [const Color(0xFF7C4DFF).withValues(alpha: on ? 0.6 : 0.25), const Color(0x007C4DFF)]));
      for (var k = 0; k < 4; k++) {
        canvas.drawArc(
            Rect.fromCircle(center: c, radius: r + 7 + k * 7),
            t * (3.4 - k * 0.5) + k * 1.4,
            pi * 1.2,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 4 - k * 0.6
              ..color = Color.lerp(const Color(0xFFFFD54F), const Color(0xFFEA80FC), k / 3)!.withValues(alpha: on ? 0.9 : 0.4));
      }
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFF05020C));
      if (i != _hole) continue;
      // La vitesse prise, tout autour.
      canvas.drawCircle(c, _radius, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0x44FFFFFF));
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: _radius + 20),
          -pi / 2,
          2 * pi * _power,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..strokeCap = StrokeCap.round
            ..color = _ready ? const Color(0xFFFFD54F) : const Color(0xFF80D8FF));
      if (_kind == 2 && !_ready) _arrow(canvas, c, _radius + 40, _want);
    }
    if (_kind == 1 && _hole == 0 && _power >= 0.5) {
      final a = _holes[0], b = _holes[1], d = b - a;
      for (var k = 0.3; k < 0.75; k += 0.09) {
        canvas.drawCircle(a + d * (k + (t * 0.3) % 0.09), 5, Paint()..color = const Color(0xFFFFD54F));
      }
    }
    // L'hameçon et sa traînée.
    for (var k = 1; k < 9; k++) {
      final q = _shot != null ? _pos - _shot! * (k * 15.0) : _holes[_hole] + Offset(cos(_angle - _dir * k * 0.12), sin(_angle - _dir * k * 0.12)) * _radius;
      canvas.drawCircle(q, 11.0 - k, Paint()..color = const Color(0xFFFFD54F).withValues(alpha: (0.2 + 0.4 * _power) * (1 - k / 9)));
    }
    canvas.drawCircle(_pos, 13, Paint()..color = _ready ? const Color(0xFFFFD54F) : const Color(0xFF4FC3F7));
    canvas.drawCircle(_pos, 13, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFFFFFF));
    _drawBar(canvas, w, _ready ? tr('Lâche quand la ligne passe sur lui !', 'Let go when the line crosses it!') : tr('Tourne autour du trou noir !', 'Circle around the black hole!'));
  }

  /// Flèche courbe qui montre dans quel sens tourner.
  void _arrow(Canvas canvas, Offset c, double r, double way) {
    final a0 = t * 1.6 * way;
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round..color = const Color(0xFFFFD54F);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), a0, 1.5 * way, false, p);
    final a = a0 + 1.5 * way, tip = c + Offset(cos(a), sin(a)) * r;
    for (final k in const [0.6, -0.6]) {
      final b = a - way * pi / 2 + k;
      canvas.drawLine(tip, tip + Offset(cos(b), sin(b)) * 20, p);
    }
  }
}

/// Monde 4, quatrième palier : la constellation de mémoire. On la voit, elle s'éteint, on la retrace.
/// Le dorado la montre simplement, le delphinus la montre à l'envers puis elle se retourne,
/// le capricorne en mélange deux de couleurs différentes : la dorée d'abord, puis la bleue.
class _MemoryFight extends _StarFight {
  _MemoryFight(super.g, super.fish);

  int get _kind => (bossRank(fish.s) - 10).clamp(0, 2);

  final List<Offset> _stars = [];
  int _next = 0, _wrong = -1;
  double _show = 0, _turn = 0, _left = 0, _full = 1, _wait = 0.7, _oops = 0;

  int get _count => switch (_kind) { 2 => min(8, 6 + 2 * (_ramp(5) ~/ 3)), 1 => min(6, 4 + _ramp(5) ~/ 2), _ => min(6, 4 + _ramp(5) ~/ 3) };

  @override
  bool get _midRound => _stars.isNotEmpty;

  /// Capricorne : la première moitié est dorée, l'autre bleue.
  bool _blue(int i) => _kind == 2 && i >= _stars.length ~/ 2;
  String _label(int i) => '${_blue(i) ? i - _stars.length ~/ 2 + 1 : i + 1}';

  /// Le delphinus la montre à l'envers : elle fait un demi-tour en s'éteignant.
  Offset _at(int i) {
    final p = _stars[i];
    if (_kind != 1) return _c + p;
    final a = pi * (1 - Curves.easeInOut.transform(_turn));
    return _c + Offset(p.dx * cos(a) - p.dy * sin(a), p.dx * sin(a) + p.dy * cos(a));
  }

  bool get _playing => _stars.isNotEmpty && _show <= 0 && (_kind != 1 || _turn >= 1);

  void _deal() {
    _stars.clear();
    _next = 0;
    _turn = 0;
    final rx = g.size.x * 0.4, ry = min(g.size.y * 0.27, 230.0);
    var minD = 105.0;
    for (var i = 0; i < _count; i++) {
      for (var tries = 0;; tries++) {
        final a = g.rng.nextDouble() * 2 * pi, r = sqrt(g.rng.nextDouble());
        final p = Offset(cos(a) * r * rx, sin(a) * r * ry);
        if (_stars.every((o) => (o - p).distance > minD)) {
          _stars.add(p);
          break;
        }
        if (tries % 15 == 14) minD *= 0.92;
      }
    }
    _show = (0.7 + 0.32 * _count) * _ease * max(0.62, 1 - 0.05 * _ramp(5));
    _full = _left = 1.6 + 0.75 * _count;
    Feel.medium();
  }

  @override
  void onSecondChance() {
    _stars.clear();
    _wait = 0.8;
  }

  @override
  void update(double dt) {
    _tick(dt);
    _oops = max(0, _oops - dt * 2.5);
    if (_stars.isEmpty) {
      _wait -= dt;
      if (_wait <= 0) _deal();
    } else if (_show > 0) {
      _show -= dt;
    } else if (_kind == 1 && _turn < 1) {
      _turn = min(1, _turn + dt / 0.85);
    } else {
      _left -= dt;
      _leak(dt * 0.01);
      if (_left <= 0) {
        _slip(tr('Oubliée !', 'Forgotten!'), 0.1);
        _stars.clear();
        _wait = 0.5;
      }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    _finger = p;
    _touch(p, true);
  }

  @override
  void move(Offset p) {
    _finger = p;
    _touch(p, false);
  }

  /// En glissant, on ne valide que la bonne étoile ; en touchant, une mauvaise est une erreur.
  void _touch(Offset p, bool tap) {
    if (!_playing) return;
    if ((_at(_next) - p).distance < 40) {
      _next++;
      Feel.light();
      Feel.play(Sfx.clic);
      if (_next == _stars.length) {
        _gain(0.07, tr('Constellation !', 'Constellation!'), _c - const Offset(0, 90));
        Feel.play(Sfx.pieces);
        _stars.clear();
        _wait = 0.55;
      } else {
        _fill(0.022);
      }
      return;
    }
    final wrong = [for (var i = _next + 1; i < _stars.length; i++) if ((_at(i) - p).distance < (tap ? 40 : 24)) i].firstOrNull;
    if (wrong == null || _wrong == wrong && _oops > 0) return;
    _wrong = wrong;
    _oops = 1;
    _slip(tr('Pas celle-là !', 'Not that one!'), 0.07);
  }

  @override
  Offset? ideal() => _playing && t % 0.36 < 0.2 ? _at(_next) : null;

  @override
  void render(Canvas canvas, double w, double h) {
    g._drawBossFish(canvas, fish.s, Offset(w / 2, h * 0.55), length: _len * 0.6, wobble: t * 5, variant: fish.variant, showMouth: false);
    if (_stars.isNotEmpty) {
      final seen = _show > 0;
      final half = _kind == 2 ? _stars.length ~/ 2 : _stars.length;
      // Le trait à retenir, puis celui qu'on refait.
      for (final (from, to, color) in [(0, half, const Color(0xFFFFD54F)), (half, _stars.length, const Color(0xFF40C4FF))]) {
        final last = seen ? to : min(to, _next);
        if (last - from > 1) _thread(canvas, [for (var i = from; i < last; i++) _at(i)], color.withValues(alpha: 1));
      }
      for (var i = 0; i < _stars.length; i++) {
        final known = seen || i < _next;
        final color = _blue(i) ? const Color(0xFF0288D1) : const Color(0xFFFFA000);
        final bad = i == _wrong && _oops > 0;
        _star(canvas, _at(i), 19, bad ? const Color(0xFFFF5252) : (known ? color : const Color(0xFF455A8C)), known ? _label(i) : '', halo: known, alpha: known ? 1 : 0.85);
      }
      if (seen) {
        _timeLeft(canvas, w, h, _show / ((0.7 + 0.32 * _count) * _ease));
      } else if (_playing) {
        _timeLeft(canvas, w, h, _left / _full);
      }
    }
    _drawBar(
        canvas,
        w,
        _playing
            ? (_kind == 2 ? (_blue(_next) ? tr('La bleue, maintenant !', 'Now the blue one!') : tr('La dorée d\'abord !', 'The golden one first!')) : tr('Retrace-la !', 'Trace it again!'))
            : (_kind == 1 ? tr('Retiens-la : elle va se retourner !', 'Remember it: it will flip over!') : tr('Retiens-la !', 'Remember it!')));
  }
}

/// Monde 4, dernier palier : le Big Crunch. Pendant l'expansion on relie les étoiles d'un seul trait ; quand tout
/// s'effondre, on s'éloigne du cœur sans lâcher le trait. Cetus a une expansion longue et un effondrement brutal,
/// le trait d'Hydrus devient un obstacle, et chez Ouroboros le temps revient en arrière : on refait le trait à l'envers.
class _CrunchFight extends _StarFight {
  _CrunchFight(super.g, super.fish);

  int get _kind => (bossRank(fish.s) - 13).clamp(0, 2);

  /// Étoiles : angle et distance finale, dans l'ordre du trait.
  final List<(double, double)> _stars = [];
  final List<Offset> _trail = [];

  /// 0 attente, 1 expansion, 2 retour en arrière (Ouroboros), 3 effondrement.
  int _state = 0;
  double _stateT = 0;
  int _next = 0, _cycles = 0;
  bool _held = false;

  int get _count => min(8, 5 + _level ~/ 2);

  /// Cran de la manche, fixé quand ses étoiles apparaissent.
  int _level = 0;

  @override
  bool get _midRound => _state != 0;
  double get _expand => (switch (_kind) { 0 => 2.6, _ => 1.9 } + 0.42 * _count) * _ease * max(0.72, 1 - 0.045 * _level);
  double get _rewind => (0.7 + 0.36 * _count) * _ease * max(0.75, 1 - 0.04 * _level);
  double get _collapse => _kind == 0 ? 1.7 : 2.4;

  /// Rayon de la zone qui avale tout pendant l'effondrement.
  double get _horizon {
    if (_state != 3) return 34;
    final k = (_stateT / _collapse).clamp(0.0, 1.0);
    final grow = _kind == 0 ? Curves.easeInCubic.transform(min(1, k * 1.5)) : Curves.easeInOut.transform(min(1, k * 1.3));
    return 34 + (g.size.x * 0.43 - 34) * grow;
  }

  Offset _at(int i) {
    final (a, d) = _stars[i];
    final k = switch (_state) {
      1 => 0.42 + 0.58 * Curves.easeOut.transform((_stateT / (_expand * 0.8)).clamp(0.0, 1.0)),
      2 => 1 - 0.2 * (_stateT / _rewind),
      3 => max(0.0, 0.85 - _stateT * 1.1),
      _ => 0.0,
    };
    final turn = a + 0.12 * t;
    return _c + Offset(cos(turn) * d, sin(turn) * d * 1.3) * k;
  }

  void _deal() {
    _level = _ramp(5);
    _stars.clear();
    _trail.clear();
    _next = 0;
    _held = false;
    final n = _count, a0 = g.rng.nextDouble() * 2 * pi;
    final way = g.rng.nextBool() ? 1 : -1;
    for (var i = 0; i < n; i++) {
      // Hydrus : on tourne autour du cœur, il y a toujours un trait qui ne se coupe pas.
      final skip = _kind == 1 ? i : n.isOdd ? (i * 2) % n : (i.isEven ? i ~/ 2 : n ~/ 2 + i ~/ 2);
      final a = a0 + way * (_kind == 1 ? skip * 5.4 / n : skip * 2 * pi / n) + (g.rng.nextDouble() - 0.5) * 0.25;
      _stars.add((a, g.size.x * (0.27 + 0.14 * g.rng.nextDouble())));
    }
    if (_kind == 0) {
      // Cetus a le temps : ses étoiles sont dans n'importe quel ordre.
      _stars.shuffle(g.rng);
    }
    _state = 1;
    _stateT = 0;
  }

  @override
  void onSecondChance() => _again(0.9);

  void _again(double wait) {
    _state = 0;
    _stateT = -wait;
    _stars.clear();
    _trail.clear();
    _held = false;
  }

  void _break(String text) {
    _slip(text, 0.13);
    _again(0.6);
  }

  @override
  void update(double dt) {
    _tick(dt);
    if (_isApex) dt *= 1.1;
    _stateT += dt;
    if (_state > 0) _leak(dt * 0.006);
    switch (_state) {
      case 0:
        if (_stateT >= (_cycles == 0 && _stars.isEmpty ? 0.6 : 0)) _deal();
      case 1:
        if (_stateT >= _expand) _break(tr('Trop lent !', 'Too slow!'));
      case 2:
        if (_stateT >= _rewind) _break(tr('Trop lent !', 'Too slow!'));
      case 3:
        final f = _finger;
        if (f == null || !_held) {
          _break(tr('Trait lâché !', 'You let go!'));
        } else if ((f - _c).distance < _horizon - 6) {
          _break(tr('Avalé !', 'Swallowed!'));
        } else if (_stateT >= _collapse) {
          _cycles++;
          g.flash = 0.35;
          _gain(0.11, tr('Tu as tenu !', 'You held on!'), _c - const Offset(0, 100));
          Feel.heavy();
          _again(0.35);
        }
    }
    _checkEnd();
  }

  void _touch(Offset p) {
    if (_state != 1 && _state != 2 || !_held) return;
    if (_kind == 1 && _crosses(p)) return _break(tr('Tu as coupé ton trait !', 'You crossed your line!'));
    final i = _state == 1 ? _next : _stars.length - 2 - _next;
    if (i < 0 || i >= _stars.length || (_at(i) - p).distance > 36) return;
    _next++;
    _fill(0.008);
    Feel.light();
    Feel.play(Sfx.clic);
    if (_state == 1 && _next == _stars.length) {
      _next = 0;
      _stateT = 0;
      if (_kind == 2) {
        _state = 2;
        Feel.medium();
        g._showBanner(tr('Le temps revient en arrière !', 'Time runs backwards!'), 1.0, const Color(0xFFEA80FC));
      } else {
        _crunch();
      }
    } else if (_state == 2 && _next == _stars.length - 1) {
      _crunch();
    }
  }

  void _crunch() {
    _state = 3;
    _stateT = 0;
    Feel.heavy();
    g._showBanner(tr('Big Crunch ! Éloigne-toi !', 'Big Crunch! Get away!'), 1.2, const Color(0xFFFF7043));
  }

  /// Hydrus : le trait déjà tracé brûle, sauf les derniers centimètres sous le doigt.
  bool _crosses(Offset p) {
    var near = 0.0;
    for (var i = _trail.length - 1; i > 0; i--) {
      near += (_trail[i] - _trail[i - 1]).distance;
      if (near > 90 && (_trail[i - 1] - p).distance < 13) return true;
    }
    return false;
  }

  @override
  void down(Offset p) {
    _finger = p;
    if (_state != 1 || _held || _stars.isEmpty || (_at(0) - p).distance > 60) return;
    _held = true;
    _next = 1;
    _trail
      ..clear()
      ..add(p);
    Feel.light();
  }

  @override
  void move(Offset p) {
    final from = _finger ?? p;
    _finger = p;
    if (!_held) return down(p);
    final steps = max(1, ((p - from).distance / 14).ceil());
    for (var i = 1; i <= steps && _held; i++) {
      final q = Offset.lerp(from, p, i / steps)!;
      _touch(q);
      if (_held && _state != 3 && (_trail.isEmpty || (_trail.last - q).distance > 6)) _trail.add(q);
    }
  }

  @override
  void up() {
    _finger = null;
    if (_held && _state > 0) _break(tr('Trait lâché !', 'You let go!'));
  }

  @override
  Offset? ideal() {
    if (_state == 0 || _stars.isEmpty) return null;
    if (_state == 3) {
      final d = (_finger ?? _c + const Offset(0, 100)) - _c;
      return _c + Offset.fromDirection(d.direction, g.size.x * 0.43 + 40 * sin(d.direction).abs());
    }
    if (!_held) return _at(0);
    final to = _at((_state == 1 ? _next : _stars.length - 2 - _next).clamp(0, _stars.length - 1));
    if (_kind != 1) return to;
    // Contourner le cœur, du même côté que les étoiles.
    final from = _finger ?? to;
    if (_StrokeFight._distTo(_c, from, to) > 60) return to;
    final mid = Offset.lerp(from, to, 0.5)! - _c;
    return _c + (mid.distance < 5 ? const Offset(120, 0) : mid / mid.distance * 130);
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final hz = _horizon;
    // Le cœur : un petit soleil sombre qui gonfle et avale tout.
    if (_state == 3) {
      canvas.drawOval(Rect.fromCircle(center: _c, radius: hz), Paint()..shader = Gradient.radial(_c, hz, const [Color(0xFF05020C), Color(0xFF3B0A2E), Color(0xFFD5003C)], const [0, 0.72, 1]));
      canvas.drawCircle(_c, hz, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xFFFF8A65));
      for (var i = 0; i < 26; i++) {
        final k = (t * 0.9 + i * 0.137) % 1, a = i * 2.4 + t * 0.6;
        final r = hz + (h * 0.5 - hz) * (1 - k);
        canvas.drawLine(_c + Offset(cos(a), sin(a)) * r, _c + Offset(cos(a), sin(a)) * (r + 26), Paint()..strokeWidth = 2.5..color = const Color(0xFFFFCCBC).withValues(alpha: 0.7 * k));
      }
    } else {
      canvas.drawCircle(_c, hz * 2.4, Paint()..shader = Gradient.radial(_c, hz * 2.4, const [Color(0xAAB388FF), Color(0x00B388FF)]));
    }
    g._drawBossFish(canvas, fish.s, _c, length: _len * (_state == 3 ? 0.42 : 0.5), wobble: t * 5, variant: fish.variant, showMouth: false);
    if (_trail.isNotEmpty) {
      _thread(canvas, [..._trail, ?_finger], _kind == 1 ? const Color(0xFFFF7043) : const Color(0xFFFFD54F));
    }
    for (var i = _stars.length - 1; i >= 0; i--) {
      if (_state == 3) {
        _star(canvas, _at(i), 10, const Color(0xFFFFB300), '', alpha: max(0, 0.85 - _stateT));
        continue;
      }
      final rank = _state == 2 ? _stars.length - 1 - i : i;
      final done = _held && (_state == 2 ? rank <= _next : i < _next);
      final active = _state == 2 ? rank == _next + 1 : i == (_held ? _next : 0);
      _star(canvas, _at(i), active ? 20 : 17, done ? const Color(0xFFFFB300) : (active ? const Color(0xFF29B6F6) : const Color(0xFF5C6BC0)), '${rank + 1}', halo: active);
    }
    final f = _finger;
    if (f != null && _held) {
      canvas.drawCircle(f, 26, Paint()..shader = Gradient.radial(f, 26, const [Color(0xCCFFF3C4), Color(0x00FFD54F)]));
    }
    if (_state == 1) _timeLeft(canvas, w, h, 1 - _stateT / _expand);
    if (_state == 2) _timeLeft(canvas, w, h, 1 - _stateT / _rewind);
    if (_state == 3) _timeLeft(canvas, w, h, 1 - _stateT / _collapse);
    _drawBar(
        canvas,
        w,
        switch (_state) {
          3 => tr('Éloigne-toi du cœur sans lâcher !', 'Get away from the core, don\'t let go!'),
          2 => tr('Refais le trait à l\'envers !', 'Trace it back the other way!'),
          _ => tr('Relie les étoiles d\'un seul trait !', 'Link the stars in one stroke!'),
        });
  }
}
