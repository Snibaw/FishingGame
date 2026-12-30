part of 'dive_game.dart';

/// Base des combats de la mer astrale où l'on trace du doigt entre des étoiles.
abstract class _StarFight extends _HuntFight {
  @override
  bool get exclusive => true;
  _StarFight(super.g, super.fish) {
    capture = 0.28;
  }

  /// Position du doigt de chacun, null quand il est levé (seul, celui du joueur).
  final Map<String, Offset> _fingers = {};
  Offset? get _finger => _fingers[g.fightWho];
  set _finger(Offset? p) => p == null ? _fingers.remove(g.fightWho) : _fingers[g.fightWho] = p;

  Offset get _c => Offset(g.size.x / 2, g.size.y * 0.55);

  /// Le fil de constellation laisse plus de temps.
  double get _ease => (g.stats.constellationTime / 4.5).clamp(1.0, 1.6) * (_isApex ? 0.78 : 1);

  void _tick(double dt) {
    _common(dt);
    // Ces combats ont leurs propres repères : l'hameçon de la plongée reste hors de l'écran.
    g.camY = startY + 200;
  }

  void _slip(String text, double cost) {
    errors++;
    _struck();
    _hurt(_isApex ? cost * 1.3 : cost);
    shake = 0.35;
    Feel.heavy();
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.3, const Color(0xFFFF8A80), big: true));
  }

  @override
  void up() => _finger = null;

  void _star(Canvas canvas, Offset p, double r, Color color, String label, {bool halo = false, double alpha = 1}) {
    if (halo) canvas.drawCircle(p, r * 2.1, Paint()..shader = Gradient.radial(p, r * 2.1, [color.withValues(alpha: 0.7 * alpha), color.withValues(alpha: 0)]));
    drawFxStar(canvas, p, r, color, alpha: alpha);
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

/// Les combats où l'on relie des points avec un fil : un seul doigt compte à la fois (la paume ou l'autre pouce ne
/// font rien), et la faute reste montrée là où elle est arrivée.
mixin _LineFight on _HuntFight {
  /// Le doigt qui mène le fil.
  int? _owner;

  Offset _markAt = Offset.zero;
  String _markText = '';
  double _markT = 0;

  /// Le combat est figé sur la faute, le temps de la voir.
  bool _frozen = false;

  void _mark(Offset at, String why, {bool freeze = false}) {
    _markAt = at;
    _markText = why;
    _markT = freeze ? 1.3 : 1.6;
    _frozen = freeze;
  }

  /// Fait vieillir la marque. Vrai tant que le combat est figé ; [after] est joué quand il repart.
  bool _holdFault(double dt, void Function() after) {
    _markT -= dt;
    if (!_frozen) return false;
    if (_markT <= 0) {
      _frozen = false;
      after();
    }
    return true;
  }

  void _drawMark(Canvas canvas) {
    if (_markT <= 0 && !_frozen) return;
    final p = _markAt, red = Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = const Color(0xFFFF5252);
    canvas.drawCircle(p, 30 + 4 * sin(t * 12), red);
    canvas.drawLine(p + const Offset(-10, -10), p + const Offset(10, 10), red);
    canvas.drawLine(p + const Offset(10, -10), p + const Offset(-10, 10), red);
    final x = p.dx.clamp(130.0, max(130.0, g.size.x - 130)).toDouble();
    g._text(canvas, _markText, Offset(x, p.dy < 230 ? p.dy + 44 : p.dy - 92), size: 17, bold: true, outline: true, center: true, color: const Color(0xFFFFCDD2));
  }
}

/// Monde 4, premier palier : la constellation qui dérive. On relie les étoiles dans l'ordre pendant qu'elles
/// tournent autour du boss. Chez le crabe du Zodiaque une étoile s'éteint et une autre s'allume ailleurs,
/// la dernière étoile du narval est une comète à rattraper.
class _DriftFight extends _StarFight with _LineFight {
  _DriftFight(super.g, super.fish);

  /// La paume posée pendant qu'on relie ne doit pas tirer le fil jusqu'à elle.
  @override
  bool takes(String kind, Offset p, int? id) {
    if (id == null) {
      _owner = null;
      return true;
    }
    if (kind == 'd') {
      if (_owner != null && (_nodes.isEmpty || (_node(_next) - p).distance > 60)) return false;
      _owner = id;
      return true;
    }
    if (id != _owner) return false;
    if (kind == 'u') _owner = null;
    return true;
  }

  /// Chacun son doigt : tout le monde peut relier les étoiles.
  @override
  bool get exclusive => false;

  int get _kind => bossRank(fish.s).clamp(0, 2);

  final List<Offset> _nodes = [], _traps = [];
  int _next = 0;
  double _turn = 0, _way = 1, _left = 0, _full = 1, _wait = 0.7, _swap = 0, _comet = 0;

  /// Étoile qui change de place : d'où elle part, et l'avancée de son voyage.
  int _moving = -1;
  double _fade = 1;

  static const _cometSpeed = 1.0;

  int get _count => min(6, 4 + _ramp(10) ~/ 4);

  @override
  bool get _midRound => _nodes.isNotEmpty;
  double get _spin => (0.18 + 0.028 * _ramp(10)) * _way * (_isApex && capture >= 0.5 ? -1.35 : 1.0);

  Offset _at(Offset p, [double ahead = 0]) {
    final a = _turn + _spin * ahead, c = cos(a), s = sin(a);
    return _c + Offset(p.dx * c - p.dy * s, (p.dx * s + p.dy * c) * 1.25);
  }

  Offset _node(int i, [double ahead = 0]) {
    if (_kind == 2 && i == _nodes.length - 1) {
      // La comète file sur sa propre orbite.
      final a = _comet + _cometSpeed * ahead;
      return _c + Offset(cos(a) * g.size.x * 0.39, sin(a) * g.size.x * 0.52);
    }
    return _at(_nodes[i], ahead);
  }

  Offset _free() {
    final rMax = g.size.x * 0.4;
    var best = Offset(0, rMax * 0.6), bestD = -1.0;
    for (var i = 0; i < 40; i++) {
      final a = g.fightRng.nextDouble() * 2 * pi, r = 58 + (rMax - 58) * sqrt(g.fightRng.nextDouble());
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
    for (var i = 0; i < min(2, 1 + _ramp(10) ~/ 5) + (_isApex ? 1 : 0); i++) {
      _traps.add(_free());
    }
    _full = _left = (2.4 + 0.7 * _count + (_kind == 2 ? 0.8 : 0)) * _ease * max(0.82, 1 - 0.022 * _ramp(10));
  }

  @override
  void onSecondChance() {
    _nodes.clear();
    _wait = 0.8;
  }

  @override
  void update(double dt) {
    _tick(dt);
    if (_holdFault(dt, () {
      _again();
      _checkEnd();
    })) {
      return;
    }
    if (_nodes.isEmpty) {
      _wait -= dt;
      if (_wait <= 0) _deal();
      _checkEnd();
      return;
    }
    _turn += _spin * dt;
    _comet += _cometSpeed * dt;
    _fade = min(1, _fade + dt * 2.6);
    if (_kind == 1) {
      _swap -= dt;
      if (_swap <= 0) {
        // Jamais l'étoile qu'on est en train de viser.
        _swap = max(1.2, 2.1 - 0.09 * _ramp(10));
        final later = [for (var i = _next + 1; i < _nodes.length; i++) i];
        if (later.isNotEmpty) {
          _moving = later[g.fightRng.nextInt(later.length)];
          _nodes[_moving] = _free();
          _fade = 0;
        }
      }
    }
    _left -= dt;
    if (_left <= 0) {
      if (g.sharedFight) {
        _again();
      } else {
        _fault(_node(_next), tr('Temps écoulé !', 'Time\'s up!'), 0.11);
        return;
      }
    } else {
      for (final f in _fingers.values.toList()) {
        _touch(f);
      }
    }
    _checkEnd();
  }

  void _again() {
    _nodes.clear();
    _wait = 0.35;
  }

  void _fault(Offset at, String why, double cost) {
    errors++;
    _struck();
    _hurt(_isApex ? cost * 1.3 : cost);
    shake = 0.35;
    Feel.heavy();
    _mark(at, why, freeze: true);
  }

  void _touch(Offset p) {
    if (_nodes.isEmpty || _frozen) return;
    for (final o in _traps) {
      // La pastille rouge fait 15 de rayon : il faut vraiment être dessus.
      if ((_at(o) - p).distance >= 17) continue;
      if (g.sharedFight) return;
      return _fault(_at(o), tr('Étoile piège !', 'Trap star!'), 0.1);
    }
    if ((_node(_next) - p).distance > 40) return;
    _next++;
    Feel.light();
    Feel.play(Sfx.clic);
    if (_next < _nodes.length) return;
    _gain(0.19, tr('Constellation !', 'Constellation!'), _node(_next - 1));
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
    if (_nodes.isEmpty || _frozen) return null;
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
  String get _hint => switch (_kind) {
        1 => tr('Relie les étoiles 1, 2, 3. Elles changent de place !', 'Link stars 1, 2, 3. They swap places!'),
        2 => tr('Relie 1, 2, 3, pas les rouges. La dernière file !', 'Link 1, 2, 3, not red. The last one flies!'),
        _ => tr('Relie les étoiles dans l\'ordre, pas les rouges', 'Link stars in order, skip the red ones'),
      };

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
    _drawMark(canvas);
    _drawBar(canvas, w);
  }
}

/// Monde 4, troisième palier : la fronde. On fait tourner le doigt autour du trou noir pour prendre de la vitesse,
/// puis on lâche quand la ligne de tir passe sur le boss, qui nage au hasard en haut de l'écran et file dès qu'il est
/// touché. Le trou noir du calmar quasar crache un jet à éviter, la baleine demande de changer de sens à chaque tour.
/// À mi-barre, le tourbillon : annoncé, puis deux secondes à tourner le plus vite possible, chaque tour remplit la
/// barre. La fronde reprend ensuite, annoncée elle aussi, contre un boss plus nerveux.
// Plus aucun boss ne l'utilise (Romain, 27/12) : gardée pour resservir.
// ignore: unused_element
class _SlingFight extends _StarFight {
  _SlingFight(super.g, super.fish) {
    _pos = _hole + Offset(0, _radius);
    _swimAhead();
  }

  int get _kind => (bossRank(fish.s) - 7).clamp(0, 2);

  late Offset _pos;
  double _power = 0, _angle = pi / 2, _dir = 1, _bossT = 0, _turned = 0, _rest = 0.4, _back = 0, _sinceAimed = 9;

  /// Sens voulu par la baleine.
  double _want = 1;

  /// Ce qu'il lui reste à parcourir à toute vitesse après avoir été touché.
  double _flee = 0;

  /// Tir en cours : direction, et s'il a touché.
  Offset? _shot;
  double _shotT = 0;

  /// Jet du quasar : angle, et temps depuis son annonce.
  double _jet = 0, _jetT = -1.6;

  double get _radius => 80;
  Offset get _hole => Offset(g.size.x / 2, g.size.y * 0.69);
  double get _need => _kind == 2 ? 3 : 2.2;

  /// Le contrôle de la gravité aide un peu à prendre de la vitesse.
  /// En Apex, seule l'ancre compte : la carte Stabilisateur n'aide pas.
  double get _grip => (1 + 0.4 * (_isApex ? 1 - (1 - g.stats.gravityControl) / (1 - g.stats.cards.gravityGuard) : g.stats.gravityControl)) * (_isApex ? 0.85 : 1);

  /// Gain d'un boulet qui touche (avant l'endurance du boss).
  static const _hitGain = 0.19;

  /// Barre à laquelle le tourbillon se déclenche, sa durée, et ce que rapporte chaque tour (10 tours : un quart).
  static const _spinAt = 0.5, _spinTime = 2.0, _turnGain = 0.025;
  static const _warnSpin = 2.4, _warnBack = 1.8;

  /// Où en est le combat : la fronde, l'annonce, le tourbillon, l'annonce du retour, puis la fronde finale.
  int _stage = 0;
  double _clock = 0, _turns = 0, _spinWon = 0;

  /// Pendant le tourbillon, pour chaque doigt : sa direction, ce qu'il a tourné dans son sens et le plus loin atteint.
  final Map<String, double> _aim = {}, _wound = {}, _peak = {};

  bool get _sling => _stage == 0 || _stage == 4;
  bool get _warning => _stage == 1 || _stage == 3;

  @override
  bool get _midRound => _stage == 2;

  @override
  int get _currentPhase => _stage == 0 ? 1 : (_stage < 3 ? 2 : 3);

  @override
  int get _totalPhases => 3;

  /// Sa nage : des courbes tirées au hasard (départ, point qui les tord, arrivée, en parts de sa zone), préparées à
  /// l'avance pour que la ligne de tir sache où il va. Il glisse, fonce, fait de grandes boucles ou feinte.
  final List<({Offset a, Offset via, Offset b, double start, double span})> _swim = [];

  double get _rate => (1 + 0.06 * _ramp(6)) * (_isApex ? 1.12 : 1) * (_stage >= 3 ? 1.12 : 1) * (_kind == 0 ? 0.9 : 1);

  /// Sa zone : de -1 à 1 dans les deux sens.
  Offset _place(Offset p) => Offset(g.size.x / 2 + p.dx * g.size.x * 0.37, g.size.y * 0.31 + p.dy * g.size.y * 0.085);

  void _swimAhead() {
    final r = g.fightRng;
    Offset any() => Offset(r.nextDouble() * 2 - 1, r.nextDouble() * 2 - 1);
    while (_swim.isEmpty || _swim.last.start + _swim.last.span < _bossT + 5) {
      final from = _swim.isEmpty ? Offset.zero : _swim.last.b;
      var to = any();
      for (var i = 0; i < 8 && (to.dx - from.dx).abs() < 0.6; i++) {
        to = any();
      }
      var via = Offset.lerp(from, to, 0.5)!;
      var pace = 0.8;
      switch (r.nextInt(4)) {
        case 0: // Il fonce tout droit.
          pace = 1.7;
        case 1: // Il feinte : il part d'un côté et revient presque d'où il vient.
          to = Offset((from.dx + (r.nextDouble() - 0.5) * 0.5).clamp(-1.0, 1.0), to.dy);
          via = Offset(from.dx > 0 ? -1.6 : 1.6, any().dy);
          pace = 1.25;
        case 2: // Une grande boucle.
          via = any() * 1.3;
          pace = 1.05;
      }
      final length = (_place(via) - _place(from)).distance + (_place(to) - _place(via)).distance;
      _swim.add((a: from, via: via, b: to, start: _swim.isEmpty ? 0 : _swim.last.start + _swim.last.span, span: max(0.35, length / (g.size.x * 0.34 * pace))));
    }
    while (_swim.first.start + _swim.first.span < _bossT - 1) {
      _swim.removeAt(0);
    }
  }

  Offset _bossAt([double ahead = 0]) {
    final at = _bossT + ahead * _rate;
    final s = _swim.firstWhere((s) => at < s.start + s.span, orElse: () => _swim.last);
    final k = ((at - s.start) / s.span).clamp(0.0, 1.0);
    return _place(Offset.lerp(Offset.lerp(s.a, s.via, k), Offset.lerp(s.via, s.b, k), k)!);
  }

  double get _bossLen => min(g.size.x * 0.27, 108);
  Offset get _tangent => Offset(-sin(_angle), cos(_angle)) * _dir;
  bool get _ready => _power >= 1;

  /// La ligne de tir passe-t-elle sur le boss ?
  bool _aimed([double ahead = 0]) {
    final d = _bossAt(0.12 + ahead) - _pos, dir = _tangent;
    final along = d.dx * dir.dx + d.dy * dir.dy;
    return along > 0 && (d.dx * dir.dy - d.dy * dir.dx).abs() < 38;
  }

  @override
  void onSecondChance() => _reset();

  /// Change d'étape en le faisant bien voir : rien ne compte tant que l'annonce dure.
  void _warn(int stage, double seconds) {
    _stage = stage;
    _clock = seconds;
    _reset();
    _jetT = -1.8;
    Feel.heavy();
    Feel.play(Sfx.ferre);
  }

  /// L'hameçon revient à son orbite en glissant, sans sauter.
  void _orbit(double dt) {
    final away = _hole + Offset(cos(_angle), sin(_angle)) * _radius - _pos;
    _pos += away.distance < 40 ? away : away / away.distance * min(away.distance, 1500 * dt);
  }

  void _reset() {
    _power = 0;
    _turned = 0;
    _shot = null;
    _rest = 0.35;
  }

  @override
  void update(double dt) {
    _tick(dt);
    final dash = min(_flee, dt * 4.5);
    _flee -= dash;
    _bossT += dt * _rate + dash;
    _swimAhead();
    if (_rest > 0) _rest -= dt;
    if (_stage == 0 && _shot == null && capture >= _spinAt && capture < 1) _warn(1, _warnSpin);
    if (!_sling) {
      _clock -= dt;
      if (_clock <= 0) {
        if (_stage == 1) {
          _stage = 2;
          _clock = _spinTime;
          _aim.clear();
          _wound.clear();
          _peak.clear();
          Feel.heavy();
          Feel.play(Sfx.esquive);
        } else if (_stage == 2) {
          _warn(3, _warnBack);
        } else {
          _stage = 4;
          _turned = 0;
          _want = 1;
        }
      }
      _orbit(dt);
      _checkEnd();
      return;
    }
    // Le jet vit sa vie : toucher le boss ne l'éteint pas.
    if (_kind == 0) _updateJet(dt);
    final shot = _shot;
    if (shot != null) {
      _shotT += dt;
      _pos += shot * 1500 * dt;
      if (_flee <= 0 && (_pos - _bossAt()).distance < _bossLen * 0.45) {
        g.flash = 0.4;
        _gain(_hitGain, tr('Percuté !', 'Direct hit!'), _bossAt());
        Feel.heavy();
        Feel.play(Sfx.ferre);
        _flee = 1.1 + g.fightRng.nextDouble() * 0.9;
        _reset();
      } else if (_shotT > 0.6) {
        if (g.sharedFight) {
          // Tir manqué à plusieurs : l'élan reste, on retire.
          _shot = null;
          _rest = 0.35;
        } else {
          _slip(tr('À côté !', 'Missed!'), 0.1);
          _reset();
        }
      }
      _checkEnd();
      return;
    }
    _leak(dt * 0.012);
    _sinceAimed = _ready && _aimed() ? 0 : _sinceAimed + dt;
    final f = _finger;
    final centre = _hole;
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
      if (good) {
        if (_power < 1 && _power + gain >= 1) Feel.medium();
        _power = max(_power, min(1.0, _power + gain));
        _turned += step.abs();
      } else if (!_ready && !g.sharedFight && step.abs() > 1.2 * dt) {
        _power = max(0, _power - gain * 1.5);
      }
      if (_kind == 2 && _turned >= 2 * pi && !_ready) {
        _turned = 0;
        _want = -_want;
        Feel.medium();
      }
    }
    _orbit(dt);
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
    if (_shot == null && _rest <= 0 && _jetT >= _jetWarn && _jetT < _jetWarn + _jetFire) {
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
  void down(Offset p) {
    _finger = p;
    _aim.remove(g.fightWho);
    _wind(p);
  }

  @override
  void move(Offset p) {
    _finger = p;
    _wind(p);
  }

  /// Pendant le tourbillon, chaque tour du doigt autour du trou noir remplit la barre, sans limite de vitesse.
  void _wind(Offset p) {
    final v = p - _hole;
    if (_stage != 2 || v.distance < 24) return;
    final who = g.fightWho, last = _aim[who];
    _aim[who] = _angle = v.direction;
    if (last == null) return;
    final d = (v.direction - last + pi) % (2 * pi) - pi;
    if (d != 0) _dir = d.sign;
    final wound = (_wound[who] ?? 0) + d, peak = _peak[who] ?? 0;
    _wound[who] = wound;
    if (wound.abs() > peak) {
      final turn = (wound.abs() - peak) / (2 * pi), won = turn * _turnGain * (_isApex ? 0.78 : 1);
      _peak[who] = wound.abs();
      if ((_turns + turn).floor() > _turns.floor()) {
        Feel.light();
        Feel.play(Sfx.clic);
      }
      _turns += turn;
      _spinWon += won;
      _fill(won);
    } else if (peak - wound.abs() > 1.2) {
      // Reparti dans l'autre sens : ce sens-là compte à son tour. Trembler sur place ne rapporte rien.
      _wound[who] = 0;
      _peak[who] = 0;
    }
  }

  @override
  void up() {
    _finger = null;
    _aim.remove(g.fightWho);
    if (!_sling || _shot != null || _rest > 0 || _power < 0.35) return;
    if (!_ready) {
      if (g.sharedFight) return;
      _slip(tr('Pas assez vite !', 'Not fast enough!'), 0.05);
      return _reset();
    }
    // Un doigt se lève toujours un peu tard : si la ligne était dorée à l'instant, le tir part sur lui.
    final to = _bossAt((_bossAt() - _pos).distance / 1500) - _pos;
    _shot = _sinceAimed < 0.17 + g.netSlack ? to / to.distance : _tangent;
    _shotT = 0;
    Feel.heavy();
    Feel.play(Sfx.esquive);
  }

  @override
  Offset? ideal() {
    if (_stage == 2) return _hole + Offset.fromDirection(t * 10, _radius);
    if (_warning || _shot != null || _rest > 0) return null;
    if (_ready && _aimed(0.12)) return null;
    // Le jet est annoncé : on va se garer à l'opposé.
    if (_kind == 0 && _jetT >= 0 && _jetT < _jetWarn + _jetFire) return _hole + Offset.fromDirection(_jet + pi, _radius);
    final way = _kind == 2 ? _want : 1.0;
    if (_ready) {
      // Se placer là où la ligne passera sur le boss, puis l'attendre.
      final to = _bossAt(0.3);
      var best = _angle, bestD = double.infinity;
      for (var i = 0; i < 72; i++) {
        final a = i * pi / 36, at = _hole + Offset(cos(a), sin(a)) * _radius, dir = Offset(-sin(a), cos(a)) * _dir, d = to - at;
        final miss = (d.dx * dir.dy - d.dy * dir.dx).abs();
        if (d.dx * dir.dx + d.dy * dir.dy > 0 && miss < bestD) {
          bestD = miss;
          best = a;
        }
      }
      return _hole + Offset(cos(best), sin(best)) * _radius;
    }
    final a = _angle + way;
    return _hole + Offset(cos(a), sin(a)) * _radius;
  }

  @override
  String get _hint => switch (_stage) {
        1 => tr('Prépare ton doigt…', 'Get your finger ready…'),
        2 => tr('Tourne le plus vite possible !', 'Circle as fast as you can!'),
        3 => tr('Prépare-toi à viser…', 'Get ready to aim…'),
        _ => _ready ? tr('Lâche quand la ligne passe sur lui !', 'Let go when the line crosses it!') : tr('Tourne autour du trou noir !', 'Circle around the black hole!'),
      };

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
    // Le sillage quand il file.
    if (_flee > 0) {
      for (var k = 3; k > 0; k--) {
        canvas.drawCircle(_bossAt(-k * 0.09), _bossLen * 0.22, Paint()..color = const Color(0xFF80D8FF).withValues(alpha: 0.26 - k * 0.06));
      }
    }
    // Pendant une annonce tout s'assombrit derrière, pour que personne ne la rate.
    if (_warning) canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0x99000000));
    {
      final c = _hole;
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
      canvas.drawCircle(c, _radius * 1.5, Paint()..shader = Gradient.radial(c, _radius * 1.5, const [Color(0x997C4DFF), Color(0x007C4DFF)]));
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
              ..color = Color.lerp(const Color(0xFFFFD54F), const Color(0xFFEA80FC), k / 3)!.withValues(alpha: 0.9));
      }
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFF05020C));
      // La vitesse prise, tout autour.
      canvas.drawCircle(c, _radius, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0x44FFFFFF));
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: _radius + 20),
          -pi / 2,
          2 * pi * (_stage == 2 ? _turns % 1 : _power),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..strokeCap = StrokeCap.round
            ..color = _ready ? const Color(0xFFFFD54F) : const Color(0xFF80D8FF));
      if (_kind == 2 && !_ready && _sling) _arrow(canvas, c, _radius + 40, _want);
      if (_stage == 2) {
        _arrow(canvas, c, _radius + 40, _dir);
        _arrow(canvas, c, _radius + 40, -_dir);
      }
    }
    // L'hameçon et sa traînée.
    for (var k = 1; k < 9; k++) {
      final q = _shot != null ? _pos - _shot! * (k * 15.0) : _hole + Offset(cos(_angle - _dir * k * 0.12), sin(_angle - _dir * k * 0.12)) * _radius;
      canvas.drawCircle(q, 11.0 - k, Paint()..color = const Color(0xFFFFD54F).withValues(alpha: (0.2 + 0.4 * _power) * (1 - k / 9)));
    }
    canvas.drawCircle(_pos, 13, Paint()..color = _ready ? const Color(0xFFFFD54F) : const Color(0xFF4FC3F7));
    canvas.drawCircle(_pos, 13, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFFFFFF));
    final mid = Offset(w / 2, h * 0.4);
    const gold = Color(0xFFFFD54F);
    if (_stage == 1) {
      g._text(canvas, tr('ATTENTION !', 'WATCH OUT!'), mid, size: 34, color: const Color(0xFFFF8A65), outline: true, center: true);
      g._text(canvas, tr('Tourne le plus vite possible\nautour du trou noir !', 'Circle the black hole\nas fast as you can!'), mid + const Offset(0, 48), size: 19, outline: true, center: true, maxWidth: w - 40);
      g._text(canvas, '${(_clock / (_warnSpin / 3)).ceil().clamp(1, 3)}', mid + const Offset(0, 108), size: 54, color: gold, outline: true, center: true);
    } else if (_stage == 2) {
      g._text(canvas, tr('TOURNE !', 'SPIN!'), mid - const Offset(0, 30), size: 30, color: gold, outline: true, center: true);
      g._text(canvas, '${_turns.floor()}', mid + const Offset(0, 14), size: 64, outline: true, center: true);
      g._text(canvas, '+${(_spinWon * 100).round()}$pct', mid + const Offset(0, 90), size: 22, color: gold, outline: true, center: true);
      _timeLeft(canvas, w, h, _clock / _spinTime);
    } else if (_stage == 3) {
      final turns = _turns.floor(), won = (_spinWon * 100).round();
      g._text(canvas, tr('$turns tours : +$won$pct', '$turns turns: +$won$pct'), mid, size: 26, color: gold, outline: true, center: true);
      g._text(canvas, tr('Retour à la fronde :\nil est plus nerveux !', 'Back to the slingshot:\nit is twitchier now!'), mid + const Offset(0, 48), size: 19, outline: true, center: true, maxWidth: w - 40);
    }
    _drawBar(canvas, w);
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
/// Le dorado la montre simplement, le delphinus en mélange deux de couleurs différentes (la dorée d'abord, puis la
/// bleue), le capricorne la montre tournée puis elle pivote d'un quart, d'un demi ou de trois quarts de tour.
/// Elle ne reste visible que de 1 à 0,2 seconde (barre vide → pleine), de 1,5 à 0,8 chez le delphinus qui a plus
/// d'étoiles, en normal comme en Apex.
class _MemoryFight extends _StarFight with _LineFight {
  _MemoryFight(super.g, super.fish);

  @override
  bool takes(String kind, Offset p, int? id) {
    if (id == null) {
      _owner = null;
      return true;
    }
    if (kind == 'd') {
      // Un autre doigt ne prend la main que sur l'étoile à toucher.
      if (_owner != null && (_next >= _stars.length || (_at(_next) - p).distance > 40)) return false;
      _owner = id;
      return true;
    }
    if (id != _owner) return false;
    if (kind == 'u') _owner = null;
    return true;
  }

  @override
  bool get exclusive => false;

  int get _kind => (bossRank(fish.s) - 10).clamp(0, 2);
  bool get _two => _kind == 1;
  bool get _turning => _kind == 2;

  /// De combien elle doit encore pivoter, et la durée pendant laquelle on la montre.
  double _spin = 0, _showFull = 1;

  final List<Offset> _stars = [];
  int _next = 0, _wrong = -1;
  double _show = 0, _turn = 0, _left = 0, _full = 1, _wait = 0.7, _oops = 0;

  /// Le doigt s'est posé après le départ du chrono : un doigt gardé appuyé depuis avant ne compte pas.
  final Set<String> _armed = {};

  int get _count => switch (_kind) { 1 => min(8, 6 + 2 * (_ramp(5) ~/ 3)), 2 => min(6, 4 + _ramp(5) ~/ 2), _ => min(6, 4 + _ramp(5) ~/ 3) };

  @override
  bool get _midRound => _stars.isNotEmpty;

  /// Delphinus : la première moitié est dorée, l'autre bleue.
  bool _blue(int i) => _two && i >= _stars.length ~/ 2;
  String _label(int i) => '${_blue(i) ? i - _stars.length ~/ 2 + 1 : i + 1}';

  /// Le capricorne la montre tournée : elle pivote en s'éteignant.
  Offset _at(int i) {
    final p = _stars[i];
    if (!_turning) return _c + p;
    final a = _spin * (1 - Curves.easeInOut.transform(_turn));
    return _c + Offset(p.dx * cos(a) - p.dy * sin(a), p.dx * sin(a) + p.dy * cos(a));
  }

  bool get _playing => _stars.isNotEmpty && _show <= 0 && (!_turning || _turn >= 1);

  void _deal() {
    _stars.clear();
    _next = 0;
    _armed.clear();
    _turn = 0;
    _spin = (1 + g.fightRng.nextInt(3)) * pi / 2;
    // Qui pivote tient dans un rond : il reste à l'écran dans tous les sens.
    final rx = g.size.x * 0.4, ry = _turning ? rx : min(g.size.y * 0.27, 230.0);
    var minD = _turning ? 90.0 : 105.0;
    for (var i = 0; i < _count; i++) {
      for (var tries = 0;; tries++) {
        final a = g.fightRng.nextDouble() * 2 * pi, r = sqrt(g.fightRng.nextDouble());
        final p = Offset(cos(a) * r * rx, sin(a) * r * ry);
        if (_stars.every((o) => (o - p).distance > minD)) {
          _stars.add(p);
          break;
        }
        if (tries % 15 == 14) minD *= 0.92;
      }
    }
    _showFull = _show = _two ? 1.6 - 0.7 * _pressure : 1.1 - 0.8 * _pressure;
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
    } else if (_turning && _turn < 1) {
      _turn = min(1, _turn + dt / 0.85);
    } else {
      _left -= dt;
      _leak(dt * 0.0033);
      if (_left <= 0) {
        if (!g.sharedFight) _slip(tr('Oubliée !', 'Forgotten!'), 0.1);
        _stars.clear();
        _wait = 0.5;
      }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    _finger = p;
    _playing ? _armed.add(g.fightWho) : _armed.remove(g.fightWho);
    _touch(p, true);
  }

  @override
  void move(Offset p) {
    _finger = p;
    if (_armed.contains(g.fightWho)) _touch(p, false);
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
    if (wrong == null || g.sharedFight || _wrong == wrong && _oops > 0) return;
    _wrong = wrong;
    _oops = 1;
    _slip(tr('Pas celle-là !', 'Not that one!'), 0.07);
  }

  @override
  Offset? ideal() => _playing && t % 0.36 < 0.2 ? _at(_next) : null;

  @override
  String get _hint => _playing
      ? (_two ? (_blue(_next) ? tr('La bleue, maintenant !', 'Now the blue one!') : tr('La dorée d\'abord !', 'The golden one first!')) : tr('Retrace-la !', 'Trace it again!'))
      : (_turning ? tr('Retiens-la : elle va pivoter !', 'Remember it: it will rotate!') : tr('Retiens-la !', 'Remember it!'));

  @override
  String get brief => switch (_kind) {
        1 => tr('Retiens : les dorées d\'abord, les bleues ensuite', 'Remember: golden ones first, then blue'),
        2 => tr('Retiens l\'ordre : les étoiles vont tourner !', 'Remember the order: the stars will turn!'),
        _ => tr('Retiens l\'ordre des étoiles, puis relie-les', 'Remember the star order, then link them'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    g._drawBossFish(canvas, fish.s, Offset(w / 2, h * 0.55), length: _len * 0.6, wobble: t * 5, variant: fish.variant, showMouth: false);
    if (_stars.isNotEmpty) {
      final seen = _show > 0;
      final half = _two ? _stars.length ~/ 2 : _stars.length;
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
        _timeLeft(canvas, w, h, _show / _showFull);
      } else if (_playing) {
        _timeLeft(canvas, w, h, _left / _full);
      }
    }
    _drawBar(canvas, w);
  }
}

/// Monde 4, troisième palier : le fil d'étoiles. On relie les étoiles numérotées d'un seul trait, sans jamais le
/// recouper. La première manche est sans météores, ils arrivent ensuite : ils ne craignent que le doigt, pas le fil
/// déjà tracé. Les étoiles du Dragon du Cosmos tournent, et chez la baleine galactique, arrivé au bout, on fait
/// demi-tour sans lever le doigt : les numéros ne changent pas, on les redescend.
class _TraceFight extends _StarFight with _LineFight {
  _TraceFight(super.g, super.fish);

  int get _kind => (bossRank(fish.s) - 7).clamp(0, 2);

  /// Manches déjà distribuées.
  int _rounds = 0;

  final List<Offset> _stars = [], _trail = [];
  final List<(Offset, Offset)> _meteors = [];
  int _next = 0;
  bool _held = false, _back = false;
  double _wait = 0.6, _left = 0, _full = 1, _turn = 0;

  /// Doigt perdu en plein trait : le temps qu'il reste pour le reposer au bout du fil.
  double _lifted = 0;
  static const _grace = 0.45;

  /// Au demi-tour, chrono et météores attendent : le temps de comprendre.
  double _pause = 0;

  /// La baleine : tant qu'aucun aller-retour n'a été réussi, on explique le demi-tour (Romain, 28/12).
  static const _backKey = 'vu_demi_tour';
  bool get _backKnown => g.stats.cards.bossTutosSeen.contains(_backKey) || g._bossTutosTaught.contains(_backKey);

  /// Cran de la manche, fixé quand ses étoiles apparaissent.
  int _level = 0;

  int get _count => min(7, 4 + _level ~/ 2);

  @override
  bool get _midRound => _stars.isNotEmpty;

  double get _spin => _kind == 1 && _rounds > 1 ? 0.14 + 0.025 * _level : 0;

  Rect get _area => Rect.fromLTRB(34, 200, g.size.x - 34, g.size.y - 100);

  Offset _at(int i) {
    final d = _stars[i] - _c, c = cos(_turn), s = sin(_turn);
    return _c + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
  }

  /// L'étoile à toucher : dans l'ordre, ou à rebours au retour.
  int get _target => (_back ? _stars.length - 1 - _next : _next).clamp(0, _stars.length - 1);

  void _deal() {
    _level = _ramp(5);
    _stars.clear();
    _trail.clear();
    _next = 0;
    _held = false;
    _back = false;
    _turn = 0;
    var minD = 100.0;
    // Qui tourne reste dans un rond.
    final round = g.size.x * 0.42;
    for (var i = 0; i < _count; i++) {
      for (var tries = 0;; tries++) {
        final p = _kind == 1
            ? _c + Offset.fromDirection(g.fightRng.nextDouble() * 2 * pi, round * (0.25 + 0.75 * sqrt(g.fightRng.nextDouble())))
            : Offset(_area.left + 12 + g.fightRng.nextDouble() * (_area.width - 24), _area.top + 20 + g.fightRng.nextDouble() * (_area.height - 40));
        if (_stars.every((o) => (o - p).distance > minD)) {
          _stars.add(p);
          break;
        }
        if (tries % 20 == 19) minD *= 0.92;
      }
    }
    _meteors.clear();
    // La première manche montre le trait seul.
    final n = _rounds++ == 0 ? 0 : (_kind == 2 ? 3 : 2) + (_level >= 3 ? 1 : 0) + (_isApex ? 1 : 0);
    for (var i = 0; i < n; i++) {
      var p = _c;
      for (var tries = 0; tries < 40; tries++) {
        p = Offset(_area.left + g.fightRng.nextDouble() * _area.width, _area.top + g.fightRng.nextDouble() * _area.height);
        if ((p - _stars.first).distance > 130) break;
      }
      // Toujours en biais : un météore à l'horizontale tournerait en rond dans le même couloir.
      final a = pi / 4 + g.fightRng.nextInt(4) * pi / 2 + (g.fightRng.nextDouble() - 0.5) * 0.6;
      _meteors.add((p, Offset.fromDirection(a, 40 + 7.0 * _level)));
    }
    _full = _left = (2.6 + 0.9 * _count) * _ease * max(0.75, 1 - 0.04 * _level);
    Feel.medium();
  }

  void _again(double wait) {
    _stars.clear();
    _trail.clear();
    _meteors.clear();
    _held = false;
    _back = false;
    _lifted = 0;
    _pause = 0;
    _wait = wait;
  }

  void _drop() {
    _trail.clear();
    _held = false;
    _back = false;
    _next = 0;
    _lifted = 0;
    _pause = 0;
  }

  /// Une faute, montrée en [at]. À plusieurs, seul un météore coûte : sinon on reprend les mêmes étoiles.
  void _lose(Offset at, String why, {bool meteor = false}) {
    if (g.sharedFight && !meteor) {
      _mark(at, why);
      _drop();
      _left = _full;
      return;
    }
    errors++;
    _struck();
    _hurt(_isApex ? 0.13 * 1.3 : 0.13);
    shake = 0.35;
    Feel.heavy();
    _mark(at, why, freeze: true);
  }

  @override
  void onSecondChance() => _again(0.9);

  @override
  void update(double dt) {
    _tick(dt);
    if (_holdFault(dt, () {
      _again(0.2);
      _checkEnd();
    })) {
      return;
    }
    if (_stars.isEmpty) {
      _wait -= dt;
      if (_wait <= 0) _deal();
      _checkEnd();
      return;
    }
    if (_isApex) dt *= 1.1;
    _turn += _spin * dt;
    _leak(dt * 0.006);
    if (_pause > 0) {
      _pause -= dt;
    } else {
      final area = _area;
      for (var i = 0; i < _meteors.length; i++) {
        var (p, v) = _meteors[i];
        p += v * dt;
        if (p.dx < area.left && v.dx < 0 || p.dx > area.right && v.dx > 0) v = Offset(-v.dx, v.dy);
        if (p.dy < area.top && v.dy < 0 || p.dy > area.bottom && v.dy > 0) v = Offset(v.dx, -v.dy);
        _meteors[i] = (p, v);
      }
      _left -= dt;
    }
    final f = _finger;
    if (_lifted > 0 && (_lifted -= dt) <= 0) {
      _letGo();
    } else if (_left <= 0) {
      _lose(_at(_target), tr('Temps écoulé !', 'Time\'s up!'));
    } else if (_held && f != null && _hit(f)) {
      _lose(f, _meteorText, meteor: true);
    }
    _checkEnd();
  }

  String get _meteorText => tr('Météore sur ton doigt !', 'A meteor hit your finger!');

  /// Le doigt n'est pas revenu à temps.
  void _letGo() {
    if (_next > 1) return _lose(_trail.last, tr('Doigt levé ici !', 'Finger lifted here!'));
    // Rien de tracé encore : on recommence sans rien perdre, au début de l'aller ou du retour.
    _held = false;
    _trail.clear();
    if (_back) _mark(_at(_stars.length - 1), tr('Ne lève pas le doigt !\nRepose-le ici', 'Don\'t lift your finger!\nPut it back here'));
  }

  /// Le météore fait 18 de rayon : il faut que le doigt soit dedans.
  bool _hit(Offset p) => _meteors.any((m) => (m.$1 - p).distance < 18);

  /// Le trait se recoupe-t-il en allant jusqu'à [p] ? Il faut vraiment le traverser : trembler sur place, faire
  /// demi-tour sous le doigt, se frôler presque à plat ou se croiser sur une étoile déjà prise ne compte pas.
  bool _crosses(Offset p) {
    if (_trail.length < 2) return false;
    final from = _trail.last;
    for (var i = 0; i < _next; i++) {
      if ((_at(_back ? _stars.length - 1 - i : i) - p).distance < 30) return false;
    }
    final d = p - from;
    var near = 0.0;
    for (var i = _trail.length - 1; i > 0; i--) {
      final a = _trail[i - 1], b = _trail[i], e = b - a;
      near += e.distance;
      if (near <= 70 || !_cut(from, p, a, b)) continue;
      // Sinus de l'angle entre les deux bouts de trait.
      if ((d.dx * e.dy - d.dy * e.dx).abs() > 0.35 * d.distance * e.distance) return true;
    }
    return false;
  }

  static bool _cut(Offset p, Offset q, Offset a, Offset b) {
    double side(Offset o, Offset to, Offset x) => (to.dx - o.dx) * (x.dy - o.dy) - (to.dy - o.dy) * (x.dx - o.dx);
    return side(p, q, a) * side(p, q, b) < 0 && side(a, b, p) * side(a, b, q) < 0;
  }

  void _touch(Offset p) {
    if (!_held || _frozen) return;
    if (_hit(p)) return _lose(p, _meteorText, meteor: true);
    if ((_at(_target) - p).distance > 36) return;
    _next++;
    _fill(0.008);
    Feel.light();
    Feel.play(Sfx.clic);
    if (_next < _stars.length) return;
    if (_kind == 2 && !_back) {
      // La baleine : on repart de la dernière étoile, le trait effacé.
      _back = true;
      _next = 1;
      _trail
        ..clear()
        ..add(p);
      _full = _left = (2.6 + 0.9 * _stars.length) * _ease * max(0.75, 1 - 0.04 * _level);
      _pause = _backKnown ? 0.0 : 1.2;
      Feel.heavy();
      if (!_backKnown) g._showBanner(tr('Demi-tour ! Sans lever le doigt', 'Turn back! Don\'t lift your finger'), 1.6, const Color(0xFFEA80FC));
      return;
    }
    if (_kind == 2) g._bossTutosTaught.add(_backKey);
    g.flash = 0.25;
    _gain(0.14, tr('Constellation !', 'Constellation!'), p);
    Feel.play(Sfx.pieces);
    _again(0.45);
  }

  @override
  bool takes(String kind, Offset p, int? id) {
    // Pause ou appli quittée : le trait s'efface, sans faute.
    if (id == null) {
      if (!_frozen) _drop();
      return false;
    }
    if (_held) {
      if (_lifted <= 0) return id == _owner;
      // Le doigt perdu revient, au bout du fil.
      if (kind != 'd' || (p - _trail.last).distance > 70) return false;
    }
    _owner = id;
    return true;
  }

  @override
  void down(Offset p) {
    if (_held && !_frozen && _stars.isNotEmpty) {
      if (_lifted <= 0 || (p - _trail.last).distance > 70) return;
      _lifted = 0;
      _finger = _trail.last;
      return move(p);
    }
    _finger = p;
    if (_frozen || _stars.isEmpty) return;
    final start = _back ? _stars.length - 1 : 0;
    if ((_at(start) - p).distance > 60) return;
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
    if (_frozen) return;
    if (!_held) return down(p);
    if (_lifted > 0) return;
    final steps = max(1, ((p - from).distance / 8).ceil());
    for (var i = 1; i <= steps && _held && !_frozen; i++) {
      final q = Offset.lerp(from, p, i / steps)!;
      _touch(q);
      if (_held && !_frozen && _trail.isNotEmpty && (_trail.last - q).distance > 9) {
        if (_crosses(q)) return _lose(q, tr('Tu as coupé ton trait ici !', 'You crossed your line here!'));
        _trail.add(q);
      }
    }
  }

  @override
  void up() {
    _finger = null;
    if (_held && !_frozen && _lifted <= 0) _lifted = _grace;
  }

  Offset? _way;

  /// Pour les essais : le plus court chemin vers l'étoile, sur un quadrillage, sans recouper le trait.
  @override
  Offset? ideal() {
    if (_stars.isEmpty || _frozen) return null;
    if (!_held) {
      _way = null;
      return _at(_back ? _stars.length - 1 : 0);
    }
    // Une étape à la fois : on ne revient jamais sur ses pas pour une consigne en retard.
    final way = _way;
    if (way != null && ((_finger ?? way) - way).distance > 6 && _meteors.every((m) => (m.$1 - way).distance > 34)) return way;
    const cell = 18.0;
    final from = _finger ?? _at(0), to = _at(_target);
    final cols = g.size.x ~/ cell + 1, rows = g.size.y ~/ cell + 1;
    int key(Offset p) => (p.dx / cell).round().clamp(0, cols - 1) + (p.dy / cell).round().clamp(0, rows - 1) * cols;
    Offset pos(int k) => Offset((k % cols) * cell, (k ~/ cols) * cell);
    for (final (margin, rock) in const [(30.0, 52.0), (18.0, 36.0), (11.0, 28.0)]) {
      bool free(Offset p) => ((p - from).distance < 26 || _trail.every((o) => (o - p).distance > margin)) && _meteors.every((m) => (m.$1 + m.$2 * 0.25 - p).distance > rock);
      final start = key(from), goal = key(to);
      final parent = {start: start};
      var front = [start];
      while (front.isNotEmpty && !parent.containsKey(goal)) {
        final after = <int>[];
        for (final k in front) {
          for (final d in [1, -1, cols, -cols]) {
            final n = k + d;
            if (n < 0 || n >= cols * rows || parent.containsKey(n) || (pos(n) - pos(k)).distance > cell + 1 || (n != goal && !free(pos(n)))) continue;
            parent[n] = k;
            after.add(n);
          }
        }
        front = after;
      }
      if (!parent.containsKey(goal)) continue;
      final path = [goal];
      while (path.last != start) {
        path.add(parent[path.last]!);
      }
      // Droit jusqu'au point le plus loin du chemin qu'on voit sans rien traverser.
      for (var i = 0; i < path.length - 1; i++) {
        final p = i == 0 ? to : pos(path[i]);
        final steps = max(1, ((p - from).distance / 8).ceil());
        if ([for (var k = 1; k <= steps; k++) Offset.lerp(from, p, k / steps)!].every(free)) return _way = p;
      }
      return _way = path.length < 2 ? to : pos(path[path.length - 2]);
    }
    return from;
  }

  @override
  String get _hint => _kind == 2
      ? (_back ? tr('Reviens jusqu\'au 1, doigt posé !', 'Back down to 1, finger down!') : tr('Va au bout, puis reviens sans lever', 'Go to the end, come back, don\'t lift'))
      : _kind == 1
          ? tr('Un seul trait sans croiser. Les étoiles tournent !', 'One stroke, no crossing. The stars turn!')
          : tr('Relie 1, 2, 3 sans lever ni croiser. Évite les météores', 'Link 1, 2, 3: no lifting or crossing. Avoid meteors');

  @override
  void render(Canvas canvas, double w, double h) {
    g._drawBossFish(canvas, fish.s, _c, length: _len * 0.6, wobble: t * 5, variant: fish.variant, showMouth: false);
    if (_stars.isNotEmpty) {
      final n = _stars.length;
      if (_trail.isNotEmpty) {
        _thread(canvas, [..._trail, if (_lifted <= 0 && !_frozen) ?_finger], _back ? const Color(0xFFEA80FC) : const Color(0xFFFFD54F));
      }
      // Au retour, des flèches montrent vers quelle étoile repartir.
      if (_back && !_frozen && !_backKnown) {
        final from = _at((_target + 1).clamp(0, n - 1)), d = _at(_target) - from;
        final unit = d / max(1.0, d.distance), side = Offset(-unit.dy, unit.dx);
        final arrow = Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..color = const Color(0xFFEA80FC);
        for (var k = 28 + (t * 50) % 26; k < d.distance - 26; k += 26) {
          final p = from + unit * k;
          canvas.drawLine(p - unit * 7 + side * 7, p, arrow);
          canvas.drawLine(p - unit * 7 - side * 7, p, arrow);
        }
      }
      // Les numéros ne changent jamais : au retour, on les redescend.
      for (var i = n - 1; i >= 0; i--) {
        final done = _back ? i > n - 1 - _next : _held && i < _next;
        final active = i == (_held ? _target : (_back ? n - 1 : 0));
        _star(canvas, _at(i), active ? 20 : 17, active ? const Color(0xFF29B6F6) : (done ? const Color(0xFFFFB300) : const Color(0xFF5C6BC0)), '${i + 1}', halo: active);
      }
      for (final (p, v) in _meteors) {
        final back = -v / v.distance;
        for (var k = 5; k > 0; k--) {
          canvas.drawCircle(p + back * (k * 9.0), 17.0 - k * 2, Paint()..color = const Color(0xFFFF7043).withValues(alpha: 0.5 - k * 0.08));
        }
        canvas.drawCircle(p, 18, Paint()..color = const Color(0xFF4E342E));
        canvas.drawCircle(p, 18, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF8A65));
        canvas.drawCircle(p + const Offset(-5, -4), 5, Paint()..color = const Color(0xFF2E1B16));
        canvas.drawCircle(p + const Offset(6, 6), 3.5, Paint()..color = const Color(0xFF2E1B16));
      }
      if (_pause > 0 && !_frozen && _markT <= 0 && !_backKnown) {
        final p = _at(n - 1);
        g._text(canvas, tr('Demi-tour !\nGarde le doigt posé', 'Turn back!\nKeep your finger down'), Offset(p.dx.clamp(120.0, max(120.0, w - 120)), p.dy < 260 ? p.dy + 44 : p.dy - 90),
            size: 18, bold: true, outline: true, center: true, color: const Color(0xFFF3C4FF));
      }
      _timeLeft(canvas, w, h, _left / _full);
    }
    _drawMark(canvas);
    _drawBar(canvas, w);
  }
}

/// Le Dragon du Cosmos : le bras de fer. Il fuit dans un trou noir, et on mouline comme un forcené pour l'en
/// arracher : des cercles avec le doigt, le plus vite possible. Par moments il enrage et tire deux fois plus fort.
// Plus aucun boss ne l'utilise (Romain, 27/12) : gardée pour resservir.
// ignore: unused_element
class _WinchFight extends _StarFight {
  _WinchFight(super.g, super.fish);

  /// Angle de la manivelle, et vitesse de moulinage en tours par seconde (lissée).
  double _angle = 0, _rate = 0, _turned = 0;
  double? _last;

  /// Accès de rage : attente avant le prochain, temps restant, et moulinage pendant qu'il tire.
  double _calm = 4.5, _fury = 0, _held = 0;

  Offset get _reel => Offset(g.size.x / 2, g.size.y * 0.76);
  static const _reelR = 76.0;
  static const _furyLen = 2.6, _warn = 0.7;

  bool get _raging => _fury > 0 && _fury <= _furyLen;

  @override
  void onSecondChance() {
    _calm = 4.0;
    _fury = 0;
  }

  @override
  void update(double dt) {
    _tick(dt);
    _rate *= exp(-dt * 4);
    _rate += _turned / (2 * pi) * 4;
    final turns = _turned / (2 * pi);
    _turned = 0;
    // Chaque tour le remonte ; au-delà de trois tours par seconde, c'est la surchauffe et il vient plus vite.
    _fill(turns * (_rate > 3 ? 0.066 : 0.052) * (_isApex ? 0.85 : 1) / _stamina);
    _leak(dt * (0.05 + 0.035 * _pressure) * (_raging ? 1.9 : 1) * (_isApex ? 1.25 : 1));
    if (_fury > 0) {
      _fury -= dt;
      if (_raging) {
        shake = 0.1;
        _held += turns;
      }
      if (_fury <= 0) {
        // Tenir : au moins deux tours par seconde en moyenne.
        if (_held >= _furyLen * 2.0) {
          _gain(0.06, tr('Tenu !', 'Held!'), _reel - const Offset(0, 150));
        } else {
          _slip(tr('Il t\'arrache du fil !', 'It rips the line away!'), 0.12);
        }
        _calm = 4.0 + g.fightRng.nextDouble() * 2;
      }
    } else {
      _calm -= dt;
      if (_calm <= 0 && capture < 1) {
        _fury = _furyLen + _warn;
        _held = 0;
        Feel.heavy();
        g._showBanner(tr('Il enrage ! Plus vite !', 'It rages! Faster!'), 1.2, const Color(0xFFFF5252));
      }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    _finger = p;
    _last = (p - _reel).direction;
  }

  @override
  void move(Offset p) {
    _finger = p;
    final a = (p - _reel).direction;
    final before = _last;
    _last = a;
    if (before == null || (p - _reel).distance < 14) return;
    var d = a - before;
    d = (d + pi) % (2 * pi) - pi;
    // Peu importe le sens : seul compte le moulinage. Un saut à travers le centre ne compte pas.
    if (d.abs() > 2) return;
    _angle += d;
    _turned += d.abs();
  }

  @override
  void up() {
    _finger = null;
    _last = null;
  }

  @override
  Offset? ideal() => _reel + Offset.fromDirection(t * 15, _reelR);

  @override
  String get _hint => tr('Mouline à fond : des cercles avec le doigt !', 'Reel like mad: circle your finger!');

  @override
  void render(Canvas canvas, double w, double h) {
    final hole = Offset(w / 2, h * 0.27);
    final k = capture.clamp(0.0, 1.0);
    final fast = _rate > 3;
    // Le trou noir qui l'aspire.
    canvas.drawCircle(hole, 190, Paint()..shader = Gradient.radial(hole, 190, const [Color(0xCC7C4DFF), Color(0x007C4DFF)]));
    for (var i = 0; i < 6; i++) {
      canvas.drawArc(
          Rect.fromCircle(center: hole, radius: 46.0 + i * 15),
          -t * (2.6 - i * 0.3) + i * 1.7,
          pi * 1.1,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 6 - i * 0.7
            ..color = Color.lerp(const Color(0xFFFFD54F), const Color(0xFFEA80FC), i / 5)!.withValues(alpha: 0.85));
    }
    canvas.drawCircle(hole, 40, Paint()..color = const Color(0xFF05020C));
    // Les étoiles filent vers le trou.
    for (var i = 0; i < 30; i++) {
      final p = (t * 0.55 + i * 0.137) % 1, a = i * 2.39;
      final r = 40 + 280 * (1 - p);
      final dir = Offset(cos(a), sin(a));
      canvas.drawLine(hole + dir * r, hole + dir * (r + 6 + 18 * p), Paint()..strokeWidth = 2..color = const Color(0xFFE1BEE7).withValues(alpha: 0.2 + 0.6 * p));
    }
    // Le dragon : plus la barre est pleine, plus il est près et grand.
    final len = w * (0.34 + 0.42 * k);
    final jolt = _raging ? Offset(sin(t * 47) * 9, cos(t * 41) * 6) : Offset(sin(t * 2.2) * 14, sin(t * 3.1) * 7);
    final at = Offset.lerp(hole, Offset(w / 2, h * 0.5), k)! + jolt;
    if (_raging) drawFishGlow(canvas, fish.s, at, length: len * 1.06, color: const Color(0xFFFF3D00), alpha: 0.9);
    g._drawBossFish(canvas, fish.s, at, length: len, wobble: t * (_raging ? 18 : 7), variant: fish.variant, showMouth: false);
    // Le fil tendu, de la manivelle à sa gueule.
    final mouth = at + fishMouthOffset(fish.s, len);
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5 + (_raging ? 1.5 : 0)
      ..color = _raging ? const Color(0xFFFF8A80) : const Color(0xEEFFFFFF);
    final mid = Offset.lerp(_reel, mouth, 0.5)! + Offset(sin(t * 38) * (_raging ? 14 : 3), 0);
    canvas.drawPath(Path()..moveTo(_reel.dx, _reel.dy - 40)..quadraticBezierTo(mid.dx, mid.dy, mouth.dx, mouth.dy), wire);
    // Le moulinet et sa manivelle.
    final c = _reel;
    if (fast) canvas.drawCircle(c, _reelR + 44, Paint()..shader = Gradient.radial(c, _reelR + 44, const [Color(0xAAFFB300), Color(0x00FFB300)], const [0.55, 1]));
    canvas.drawCircle(c, _reelR, Paint()..style = PaintingStyle.stroke..strokeWidth = 18..color = const Color(0x33FFFFFF));
    drawFxAt(canvas, 'moulinet', c, 112, angle: _angle);
    // La manivelle : son pivot au centre du moulinet, sa boule sur le cercle.
    final knob = c + Offset.fromDirection(_angle, _reelR);
    if (fast) canvas.drawCircle(knob, 34, Paint()..shader = Gradient.radial(knob, 34, const [Color(0xFFFFD54F), Color(0x00FFD54F)], const [0.5, 1]));
    final crank = Sprites.fx['manivelle'];
    if (crank != null) {
      // Pivot et boule dans le dessin, en parts de sa taille.
      final scale = _reelR / (crank.width * 0.715);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(_angle + 0.033);
      drawFx(canvas, 'manivelle', Rect.fromLTWH(-crank.width * 0.11 * scale, -crank.height * 0.55 * scale, crank.width * scale, crank.height * scale));
      canvas.restore();
    }
    if (fast) {
      for (var i = 0; i < 10; i++) {
        final a = _angle - i * 0.55 + sin(t * 30 + i), r = _reelR + 20 + (i * 17 + t * 200) % 34;
        canvas.drawCircle(c + Offset.fromDirection(a, r), 3.5, Paint()..color = const Color(0xFFFFF3C4));
      }
      g._text(canvas, tr('SURCHAUFFE !', 'OVERDRIVE!'), Offset(w / 2, c.dy - _reelR - 52), size: 24, bold: true, outline: true, center: true, color: const Color(0xFFFFD54F));
    }
    if (_fury > 0) {
      canvas.drawRect(Offset.zero & Size(w, h), Paint()..style = PaintingStyle.stroke..strokeWidth = 22..color = const Color(0xFFFF1744).withValues(alpha: 0.25 + 0.3 * sin(t * 14).abs()));
      if (_raging) _timeLeft(canvas, w, h, _fury / _furyLen);
    }
    _drawBar(canvas, w);
  }
}
