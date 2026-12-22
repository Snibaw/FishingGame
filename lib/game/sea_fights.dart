part of 'dive_game.dart';

/// Un point que le ping éclaire : il faut le toucher de mémoire. Un leurre se reconnaît à sa couleur.
class _Spot {
  _Spot(this.at, {this.decoy = false});
  Offset at;
  final bool decoy;
  bool hit = false;

  /// Éclat qui reste un instant là où on l'a touché, ou là où on l'a oublié.
  double flash = 0;
}

/// Monde 1, quatrième palier : la chasse à l'aveugle. Il fait noir, un ping éclaire ses points
/// une demi-seconde, puis il faut les toucher de mémoire.
/// Le cachalot envoie le ping à son rythme, le grande-gueule ajoute des leurres rouges,
/// les points du calmar colossal changent de place et clignotent une fois au bon endroit.
class _BlindFight extends _HuntFight {
  _BlindFight(super.g, super.fish) {
    capture = 0.3;
    _c = Offset(g.size.x / 2, g.size.y * 0.52);
    _toC = _c;
  }

  late Offset _c, _toC;
  final List<_Spot> spots = [];
  bool _hunting = false;
  double _wait = 0.9, _age = 9, _wave = 9;
  int _rounds = 0;

  /// Points éteints dont l'éclat finit de s'effacer.
  final List<_Spot> _gone = [];

  int get _kind => (bossRank(fish.s) - 10).clamp(0, 2);
  double get _show => max(0.38, 0.6 - 0.02 * _rounds) * (_isApex ? 0.85 : 1);
  int get _count => (3 + (capture > 0.5 ? 1 : 0) + (capture > 0.75 ? 1 : 0) + _kind ~/ 2).clamp(3, 5);
  double get _time => _show + (_kind == 2 ? 1.0 : 0.5) + 0.52 * spots.where((s) => !s.decoy).length;

  /// Le calmar colossal déplace ses points juste après le ping, puis les montre un éclair.
  double get _moveAt => _show + 0.3;
  static const _blink = 0.32;
  bool _moved = false;

  @override
  double get _len => min(g.size.x * 0.84, 340);

  @override
  void onSecondChance() {
    spots.clear();
    _hunting = false;
    _wait = 0.8;
  }

  @override
  void update(double dt) {
    _common(dt);
    g.camY = startY - g.size.y * 0.5;
    _wave += dt;
    for (final s in [...spots, ..._gone]) {
      s.flash = max(0, s.flash - dt * 2);
    }
    _gone.removeWhere((s) => s.flash <= 0);
    // Il ne nage que dans le noir complet, entre deux chasses : les points restent là où on les a vus.
    if (!_hunting) {
      _c += (_toC - _c) * min(1.0, dt * 3);
      _wait -= dt;
      if (_wait <= 0) _ping();
    } else {
      _age += dt;
      capture -= dt * (0.016 + 0.002 * _rounds);
      if (_kind == 2 && !_moved && _age > _moveAt) {
        _moved = true;
        _place([for (final s in spots) if (!s.hit) s]);
        Feel.light();
      }
      if (_age > _time) {
        errors++;
        final missed = spots.where((s) => !s.hit && !s.decoy).length;
        capture -= 0.05 * missed;
        g._floaters.add(_Floater(tr('Trop lent !', 'Too slow!'), g.size.x / 2, g.camY + g.size.y * 0.4, const Color(0xFFFF8A80), big: true));
        Feel.heavy();
        _endRound();
      }
    }
    _checkEnd();
  }

  void _ping() {
    spots
      ..clear()
      ..addAll([for (var i = 0; i < _count; i++) _Spot(_c), if (_kind == 1) for (var i = 0; i < 1 + _rounds.clamp(0, 2); i++) _Spot(_c, decoy: true)]);
    _place(spots);
    _hunting = true;
    _moved = false;
    _age = 0;
    _wave = 0;
    _rounds++;
    Feel.medium();
    Feel.play(Sfx.accroche, volume: 0.5);
  }

  /// Répartit des points sur son corps, assez loin les uns des autres pour un doigt.
  void _place(List<_Spot> which) {
    final hh = max(_len * fishHeightRatio(fish.s), _len * 0.72);
    final done = [for (final s in spots) if (!which.contains(s)) s.at];
    for (final s in which) {
      var best = _c;
      var bestD = -1.0;
      for (var i = 0; i < 40; i++) {
        final p = _c + Offset((g.rng.nextDouble() - 0.5) * 0.9 * _len, (g.rng.nextDouble() - 0.5) * hh);
        final d = done.isEmpty ? 999.0 : done.map((o) => (o - p).distance).reduce(min);
        if (d > bestD) {
          bestD = d;
          best = p;
        }
        if (d > 96) break;
      }
      s.at = best;
      done.add(best);
    }
  }

  void _endRound() {
    for (final s in spots) {
      if (!s.hit && !s.decoy) s.flash = 0.7;
      _gone.add(s);
    }
    spots.clear();
    _hunting = false;
    _toC = Offset(g.size.x * (0.44 + 0.12 * g.rng.nextDouble()), g.size.y * (0.44 + 0.16 * g.rng.nextDouble()));
    // Le cachalot choisit son moment : parfois tout de suite, parfois après un long silence.
    _wait = _kind == 0 ? 0.35 + 1.5 * g.rng.nextDouble() : max(0.4, 0.75 - 0.03 * _rounds);
  }

  @override
  void down(Offset p) {
    if (!_hunting) return;
    _Spot? best;
    for (final s in spots) {
      if (!s.hit && (best == null || (s.at - p).distance < (best.at - p).distance)) best = s;
    }
    if (best == null) return;
    if ((best.at - p).distance > 58) {
      errors++;
      capture -= 0.045;
      Feel.light();
      g._floaters.add(_Floater(tr('À côté !', 'Missed!'), p.dx, p.dy + g.camY - 24, const Color(0xFFFF8A80)));
      return;
    }
    best
      ..hit = true
      ..flash = 1;
    if (best.decoy) {
      spots.remove(best);
      _gone.add(best);
      _bitten(tr('Un leurre !', 'A decoy!'));
      return;
    }
    _gain(0.034, tr('Touché !', 'Hit!'), best.at - const Offset(0, 30));
    Feel.play(Sfx.ferre, volume: 0.5);
    if (spots.every((s) => s.hit || s.decoy)) {
      _gain(0.03, tr('Tous !', 'All of them!'), _c - Offset(0, _len * 0.3));
      _endRound();
    }
  }

  @override
  void move(Offset p) {}

  /// Les points se voient pendant le ping, puis (calmar colossal) un éclair au nouvel endroit.
  double get _light {
    if (!_hunting) return 0;
    if (_age < _show) return 1 - Curves.easeIn.transform(_age / _show) * 0.5;
    if (_kind == 2 && _moved && _age < _moveAt + _blink) return 1;
    return 0;
  }

  @override
  Offset? ideal() => !_hunting || _age < _show * 0.6 || (_kind == 2 && !_moved)
      ? null
      : spots.where((s) => !s.hit && !s.decoy).map((s) => s.at).firstOrNull;

  @override
  void render(Canvas canvas, double w, double h) {
    canvas.drawRect(Rect.fromLTWH(-20, -20, w + 40, h + 40), Paint()..color = const Color(0xF0010911));
    final lit = _light;
    // On le devine à peine dans le noir ; le ping le dévoile.
    final body = Rect.fromCenter(center: _c, width: _len * 1.4, height: _len * 1.3);
    canvas.saveLayer(body, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.07 + 0.75 * (_age < _show && _hunting ? lit : 0)));
    g._drawBossFish(canvas, fish.s, _c, length: _len, wobble: t * 4, variant: fish.variant, showMouth: false);
    canvas.restore();
    if (_wave < 0.9) {
      final k = _wave / 0.9;
      for (final d in const [0.0, 0.16]) {
        if (k < d) continue;
        canvas.drawCircle(
            _c,
            30 + (k - d) * h * 0.7,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5 * (1 - k) + 1
              ..color = const Color(0xFF4DD0E1).withValues(alpha: 0.7 * (1 - k)));
      }
    }
    for (final s in spots) {
      if (!s.hit && lit > 0) _drawSpot(canvas, s.at, s.decoy ? const Color(0xFFFF3D3D) : const Color(0xFFFFD166), lit);
    }
    for (final s in [..._gone, ...spots.where((s) => s.hit)]) {
      if (s.flash <= 0) continue;
      canvas.drawCircle(
          s.at,
          22 + 26 * (1 - s.flash),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 * s.flash
            ..color = (s.hit && !s.decoy ? const Color(0xFFFFD166) : const Color(0xFFFF5252)).withValues(alpha: s.flash.clamp(0.0, 1.0)));
    }
    if (_hunting && _age > _show) {
      // Le temps qui reste, autour de rien : un simple trait qui se vide.
      final k = (1 - (_age - _show) / (_time - _show)).clamp(0.0, 1.0);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h - 70), width: (w - 120) * k, height: 8), const Radius.circular(4));
      canvas.drawRRect(r, Paint()..color = k < 0.3 ? const Color(0xFFFF5252) : const Color(0xFF4DD0E1));
    }
    _drawBar(canvas, w, tr('Retiens ses points, puis touche-les dans le noir !', 'Remember its points, then tap them in the dark!'));
  }

  void _drawSpot(Canvas canvas, Offset at, Color color, double a) {
    canvas.drawCircle(at, 40, Paint()..shader = Gradient.radial(at, 40, [color.withValues(alpha: 0.7 * a), color.withValues(alpha: 0)]));
    canvas.drawCircle(at, 17, Paint()..color = color.withValues(alpha: a));
    canvas.drawCircle(at, 7, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: a));
  }
}

/// Monde 1, dernier palier : la mise à mort. Un seul trait du doigt à travers les points numérotés,
/// comme un coup de harpon, pendant que le boss bouge.
/// L'isopode se roule en boule entre deux ouvertures, le corps de Jörmungandr fait le tour de l'écran,
/// le tourbillon de Charybde entraîne les points.
class _StrokeFight extends _HuntFight {
  _StrokeFight(super.g, super.fish) {
    capture = 0.3;
  }

  /// Points numérotés, en coordonnées du boss (tournées par [_turn]).
  final List<Offset> pts = [];

  /// Trait en cours : 0 pas commencé, sinon le numéro du dernier point traversé.
  int _next = 0;
  bool _drawing = false;
  final List<Offset> _trail = [];
  double _left = 0, _full = 1, _wait = 0.8, _turn = 0, _move = 0, _slash = 0, _curl = 0;
  List<Offset> _slashPath = const [];
  int _strokes = 0;

  int get _kind => (bossRank(fish.s) - 13).clamp(0, 2);
  bool get _open => _wait <= 0;
  int get _count => (4 + _strokes ~/ 2 + (_kind == 0 ? 0 : 1)).clamp(4, _kind == 0 ? 6 : 7);
  double get _spin => switch (_kind) { 1 => 0.28 + 0.03 * _strokes, 2 => 0.5 + 0.06 * _strokes, _ => 0 };

  @override
  double get _len => min(g.size.x * 0.82, 330);

  Offset get _center {
    final amp = min(1.0, 0.35 + 0.1 * _strokes) * (_kind == 0 ? 1 : 0.35);
    return Offset(g.size.x / 2 + sin(_move * 1.1) * g.size.x * 0.13 * amp, g.size.y * 0.53 + sin(_move * 1.7) * 60 * amp);
  }

  Size get _ring => Size(g.size.x * 0.37, min(g.size.y * 0.27, g.size.x * 0.62));

  Offset _at(int i) {
    final p = pts[i];
    if (_kind == 1) {
      // Posés sur le corps du serpent : ils glissent le long de son anneau.
      final a = p.dx + _turn;
      return _center + Offset(cos(a) * _ring.width, sin(a) * _ring.height);
    }
    final c = cos(_turn), s = sin(_turn);
    return _center + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  @override
  void onSecondChance() => _reset(0.8);

  void _reset(double wait) {
    pts.clear();
    _trail.clear();
    _drawing = false;
    _next = 0;
    _wait = wait;
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_isApex) dt *= 1.2;
    g.camY = startY - g.size.y * 0.5;
    _slash = max(0, _slash - dt * 2.2);
    _move += dt;
    _turn += _spin * dt;
    // L'isopode s'enroule et se déroule en douceur.
    final curled = _kind == 0 && !_open;
    _curl += ((curled ? 1.0 : 0.0) - _curl) * min(1.0, dt * 9);
    if (!_open) {
      _wait -= dt;
      if (_open) _newPoints();
    } else {
      _left -= dt;
      capture -= dt * 0.014;
      if (_left <= 0) _fail(_kind == 0 ? tr('Il se referme !', 'It closes up!') : tr('Trop lent !', 'Too slow!'), 0.1);
    }
    _checkEnd();
  }

  void _newPoints() {
    final n = _count;
    _next = 0;
    pts.clear();
    if (_kind == 1) {
      // Tout le tour du serpent, dans un sens ou dans l'autre.
      final a0 = g.rng.nextDouble() * 2 * pi, way = g.rng.nextBool() ? 1 : -1;
      for (var i = 0; i < n; i++) {
        pts.add(Offset(a0 + way * i * 2 * pi / n, 0));
      }
    } else {
      final rx = _kind == 2 ? g.size.x * 0.36 : _len * 0.46, ry = _kind == 2 ? rx : max(_len * 0.3, _len * fishHeightRatio(fish.s) * 0.5);
      var minD = 100.0;
      for (var i = 0; i < n; i++) {
        for (var tries = 0;; tries++) {
          final a = g.rng.nextDouble() * 2 * pi, r = sqrt(g.rng.nextDouble());
          final p = Offset(cos(a) * r * rx, sin(a) * r * ry);
          if (pts.every((o) => (o - p).distance > minD)) {
            pts.add(p);
            break;
          }
          if (tries % 20 == 19) minD *= 0.9;
        }
      }
    }
    _full = _left = max(1.3 + 0.26 * n, 1.5 + 0.44 * n - 0.11 * _strokes) + (_kind == 1 ? 0.5 : 0);
    Feel.light();
  }

  void _fail(String why, double cost) {
    errors++;
    capture -= _isApex ? cost * 1.4 : cost;
    shake = 0.3;
    Feel.heavy();
    g._floaters.add(_Floater(why, g.size.x / 2, g.camY + g.size.y * 0.36, const Color(0xFFFF8A80), big: true));
    _reset(_kind == 0 ? 1.1 : 0.6);
  }

  @override
  void down(Offset p) {
    if (!_open || pts.isEmpty) return;
    if ((_at(0) - p).distance > 64) return;
    _drawing = true;
    _next = 1;
    _trail
      ..clear()
      ..add(p);
    Feel.light();
  }

  @override
  void move(Offset p) {
    if (!_drawing || !_open) return;
    final from = _trail.last;
    if ((p - from).distance < 2) return;
    _trail.add(p);
    // Un doigt rapide saute des images : on regarde tout le segment.
    while (_next < pts.length && _distTo(_at(_next), from, p) < 40) {
      _next++;
      Feel.medium();
      Feel.play(Sfx.ferre, volume: 0.35);
    }
    if (_next < pts.length) return;
    _strokes++;
    _slash = 1;
    _slashPath = [for (var i = 0; i < pts.length; i++) _at(i)];
    g.flash = 0.3;
    _gain(0.1, tr('Coup de harpon !', 'Harpoon strike!'), _center - Offset(0, _len * 0.3));
    Feel.heavy();
    Feel.play(Sfx.ferre);
    _reset(_kind == 0 ? 1.1 : 0.65);
  }

  static double _distTo(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final l2 = ab.distanceSquared;
    final k = l2 == 0 ? 0.0 : (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(0.0, 1.0);
    return (p - (a + ab * k)).distance;
  }

  @override
  void up() {
    if (_drawing && _open) _fail(tr('Trait coupé !', 'Stroke broken!'), 0.06);
  }

  @override
  Offset? ideal() => _open && pts.isNotEmpty ? _at(min(_drawing ? _next : 0, pts.length - 1)) : null;

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _center + (shake > 0 ? Offset(sin(t * 71), cos(t * 63)) * shake * 10 : Offset.zero);
    if (_kind == 2) _drawWhirl(canvas, c, w);
    if (_kind == 1) {
      _drawSerpent(canvas, c);
    } else {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      if (_kind == 0 && _curl > 0.02) canvas.rotate(_curl * sin(t * 2.4) * 0.5);
      if (_kind == 2) canvas.rotate(sin(t * 0.8) * 0.12);
      final k = 1 - 0.42 * _curl;
      canvas.scale(k, k + 0.16 * _curl);
      g._drawBossFish(canvas, fish.s, Offset.zero, length: _len * (_kind == 2 ? 0.8 : 1), wobble: t * 5 * (1 - _curl), variant: fish.variant, showMouth: false);
      canvas.restore();
      if (_curl > 0.3) {
        // Roulé en boule : sa carapace brille, rien ne passe.
        canvas.drawCircle(
            c,
            _len * 0.36,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5
              ..color = const Color(0xFFCFD8DC).withValues(alpha: 0.8 * _curl));
      }
    }
    if (_open && pts.isNotEmpty) {
      final at = [for (var i = 0; i < pts.length; i++) _at(i)];
      // Le chemin à suivre, en pointillés légers.
      final dots = Paint()..color = const Color(0x88FFFFFF);
      for (var i = max(0, _next - 1); i < at.length - 1; i++) {
        final d = at[i + 1] - at[i];
        for (var s = 34.0; s < d.distance - 28; s += 13) {
          canvas.drawCircle(at[i] + d / d.distance * s, 2, dots);
        }
      }
      if (_drawing && _trail.isNotEmpty) _drawStroke(canvas, _trail, 1);
      for (var i = at.length - 1; i >= 0; i--) {
        final done = _drawing && i < _next;
        final next = i == (_drawing ? _next : 0);
        final r = next ? 24.0 + 3 * sin(t * 9) : 20.0;
        if (next) {
          canvas.drawCircle(at[i], 44, Paint()..shader = Gradient.radial(at[i], 44, const [Color(0xAAFFD166), Color(0x00FFD166)]));
        }
        canvas.drawCircle(at[i], r, Paint()..color = done ? const Color(0xFFFFD166) : (next ? const Color(0xFFFF7A59) : const Color(0xFFB2533F)));
        canvas.drawCircle(
            at[i],
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = next || done ? const Color(0xFFFFF1C1) : const Color(0xCCFFFFFF));
        g._text(canvas, '${i + 1}', at[i] - const Offset(0, 12), size: 20, bold: true, outline: true, center: true);
      }
      final k = (_left / _full).clamp(0.0, 1.0);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h - 70), width: (w - 120) * k, height: 8), const Radius.circular(4));
      canvas.drawRRect(r, Paint()..color = k < 0.3 ? const Color(0xFFFF5252) : const Color(0xFFFFD166));
    }
    if (_slash > 0) _drawStroke(canvas, _slashPath, _slash);
    _drawBar(canvas, w, tr('Un seul trait, dans l\'ordre, sans lever le doigt !', 'One stroke, in order, without lifting your finger!'));
  }

  void _drawStroke(Canvas canvas, List<Offset> line, double a) {
    if (line.length < 2) return;
    final path = Path()..addPolygon(line, false);
    Paint p(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color.withValues(alpha: color.a * a);
    canvas.drawPath(path, p(16, const Color(0x66FFD166)));
    canvas.drawPath(path, p(6, const Color(0xFFFFF1C1)));
  }

  void _drawWhirl(Canvas canvas, Offset c, double w) {
    for (var i = 0; i < 9; i++) {
      final r = w * (0.12 + 0.055 * i);
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: r),
          _turn * (2.6 - i * 0.18) + i * 0.9,
          pi * 1.15,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 7 - i * 0.5
            ..color = const Color(0xFF80DEEA).withValues(alpha: 0.34 - i * 0.025));
    }
  }

  /// Jörmungandr : son corps fait le tour de l'écran, sa tête rejoint presque sa queue.
  void _drawSerpent(Canvas canvas, Offset c) {
    const steps = 96;
    final head = _turn * 1.0 - 0.35;
    Offset at(double a) => c + Offset(cos(a) * (_ring.width + 3 * sin(a * 6 + t * 4)), sin(a) * (_ring.height + 3 * cos(a * 5 + t * 4)));
    double angle(int i) => head - i / steps * 5.55;
    double radius(int i) => 29 * (1 - 0.8 * pow(i / steps, 2.4));
    // Contour et nageoire, corps, ventre clair, puis ses taches lumineuses.
    final fin = Paint()..color = const Color(0xFF58B7C9);
    for (var i = steps; i >= 0; i -= 2) {
      final p = at(angle(i)), out = p - c, r = radius(i);
      final n = out / out.distance, side = Offset(-n.dy, n.dx);
      canvas.drawPath(
          Path()
            ..moveTo((p + n * (r - 4) + side * 9).dx, (p + n * (r - 4) + side * 9).dy)
            ..lineTo((p + n * (r + 13) - side * 6).dx, (p + n * (r + 13) - side * 6).dy)
            ..lineTo((p + n * (r - 4) - side * 9).dx, (p + n * (r - 4) - side * 9).dy)
            ..close(),
          fin);
    }
    for (final (grow, shift, color) in const [(3.0, 0.0, Color(0xFF07182A)), (0.0, 0.0, Color(0xFF2C5873)), (-8.0, -0.24, Color(0xFF4A8CA3))]) {
      final paint = Paint()..color = color;
      for (var i = steps; i >= 0; i--) {
        final p = at(angle(i)), out = p - c, r = radius(i);
        canvas.drawCircle(p + out / out.distance * r * shift, max(2, r + grow), paint);
      }
    }
    for (var i = 5; i < steps; i += 5) {
      final p = at(angle(i)), r = radius(i);
      canvas.drawCircle(p, r * 0.62, Paint()..shader = Gradient.radial(p, r * 0.62, const [Color(0xFFD9FFEE), Color(0xCC5CF2AE), Color(0x005CF2AE)], const [0, 0.35, 1]));
    }
    // La tête du dessin, coupée au cou, prolonge le corps.
    final len = _len * 0.76;
    final box = Size(len, len * fishHeightRatio(fish.s));
    final neck = Offset(box.width * 0.05, -box.height * 0.27);
    final p = at(head);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate((at(head + 0.06) - p).direction - 0.2);
    canvas.translate(-neck.dx, -neck.dy);
    canvas.clipRect(Rect.fromLTRB(neck.dx, -box.height, box.width, box.height * 0.04));
    g._drawBossFish(canvas, fish.s, Offset.zero, length: len, variant: fish.variant, showMouth: false);
    canvas.restore();
  }
}
