part of 'dive_game.dart';

/// Un point que le ping éclaire : il faut le toucher de mémoire. Un leurre se reconnaît à sa couleur.
class _Spot {
  _Spot(this.at, {this.decoy = false, this.from = 0, this.to = 0});
  Offset at;
  final bool decoy;

  /// Quand il s'éclaire, en secondes depuis le ping.
  final double from, to;
  bool hit = false;

  /// Éclat qui reste un instant là où on l'a touché, ou là où on l'a oublié.
  double flash = 0;
}

/// Monde 1, quatrième palier : la chasse à l'aveugle. Il fait noir, un ping éclaire ses points
/// une demi-seconde, puis il faut les toucher de mémoire.
/// Le cachalot revient de plus en plus vite, la lanterne du grande-gueule montre ses points un par un, leurres rouges
/// compris, le calmar colossal montre trois points sur lui puis trois dans le noir : il faut toucher les six.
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

  /// La chasse en cours se finit : tous ses points.
  @override
  bool get _midRound => _hunting;

  /// Points éteints dont l'éclat finit de s'effacer.
  final List<_Spot> _gone = [];

  int get _kind => (bossRank(fish.s) - 10).clamp(0, 2);
  /// Durée d'un éclat : tous les points à la fois, un par un (grande-gueule) ou en deux groupes (calmar colossal).
  double get _flash => switch (_kind) { 1 => max(0.26, 0.4 - 0.015 * _ramp(5)), 2 => max(0.5, 0.75 - 0.03 * _ramp(5)), _ => max(0.38, 0.6 - 0.02 * _ramp(8)) } * (_isApex ? 0.85 : 1);
  int get _count => _kind == 2 ? 6 : 3 + (capture > 0.5 ? 1 : 0) + (capture > 0.75 ? 1 : 0);

  /// Fin des éclats, puis fin de la manche.
  double _show = 0.6, _time = 3;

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
      _leak(dt * (0.016 + 0.002 * _ramp(8)) * const [1.0, 0.0, 1 / 3][_kind]);
      // Le deuxième éclat du calmar colossal, loin de lui.
      if (_kind == 2 && _age >= spots.last.from && _age - dt < spots.last.from) Feel.light();
      // À plusieurs : un peu plus de temps, et la manche manquée ne coûte rien.
      if (_age > _time + g.netSlack) {
        if (g.sharedFight) {
          _endRound();
          _checkEnd();
          return;
        }
        errors++;
        final missed = spots.where((s) => !s.hit && !s.decoy).length;
        _hurt((_kind == 2 ? 0.03 : 0.05) * missed);
        g._floaters.add(_Floater(tr('Trop lent !', 'Too slow!'), g.size.x / 2, g.camY + g.size.y * 0.4, const Color(0xFFFF8A80), big: true));
        Feel.heavy();
        _endRound();
      }
    }
    _checkEnd();
  }

  void _ping() {
    spots.clear();
    final f = _flash, n = _count;
    if (_kind == 1) {
      // Sa lanterne passe d'un point à l'autre, bons et leurres mêlés.
      final decoys = [for (var i = 0; i < n + 1 + min(_ramp(5), 2); i++) i >= n]..shuffle(g.fightRng);
      spots.addAll([for (final (i, d) in decoys.indexed) _Spot(_c, decoy: d, from: i * f, to: (i + 1) * f)]);
    } else {
      spots.addAll([for (var i = 0; i < n; i++) if (_kind == 2 && i >= 3) _Spot(_c, from: f + 0.25, to: 2 * f + 0.25) else _Spot(_c, to: f)]);
    }
    for (final (i, s) in spots.indexed) {
      s.at = _spotFor(spots.take(i), outside: _kind == 2 && i >= 3);
    }
    _show = spots.map((s) => s.to).reduce(max);
    // Romain (24/12) : trop de temps pour toucher les points, surtout en Apex. La coop garde le sien.
    final tight = g.sharedFight ? 1.0 : (_isApex ? 0.82 : 0.92);
    _time = _show + ((_kind == 2 ? 0.9 : 0.6) + (_kind == 0 ? 0.52 : 0.62) * n) * tight;
    _hunting = true;
    _age = 0;
    _wave = 0;
    Feel.medium();
    Feel.play(Sfx.accroche, volume: 0.5);
  }

  /// Une place sur son corps ou, [outside], dans le noir autour de lui : toujours assez loin des autres pour un doigt.
  Offset _spotFor(Iterable<_Spot> placed, {bool outside = false}) {
    final hh = _kind == 2 ? _len * 0.62 : max(_len * fishHeightRatio(fish.s), _len * 0.72);
    final body = Rect.fromCenter(center: _c, width: _len * 0.9, height: hh);
    final area = outside ? Rect.fromLTRB(36, 200, g.size.x - 36, g.size.y - 110) : body;
    var best = _c;
    var bestD = -1.0;
    for (var i = 0; i < 80; i++) {
      final p = Offset(area.left + g.fightRng.nextDouble() * area.width, area.top + g.fightRng.nextDouble() * area.height);
      if (outside && body.inflate(24).contains(p)) continue;
      final d = placed.isEmpty ? 999.0 : placed.map((o) => (o.at - p).distance).reduce(min);
      if (d > bestD) {
        bestD = d;
        best = p;
      }
      if (d > 100) break;
    }
    return best;
  }

  void _endRound() {
    for (final s in spots) {
      if (!s.hit && !s.decoy) s.flash = 0.7;
      _gone.add(s);
    }
    spots.clear();
    _hunting = false;
    _toC = Offset(g.size.x * (0.44 + 0.12 * g.fightRng.nextDouble()), g.size.y * (0.44 + 0.16 * g.fightRng.nextDouble()));
    // Le cachalot laisse de moins en moins souffler : à la fin il revient presque aussitôt.
    _wait = _kind == 0 ? max(0.18, 1.7 - 0.17 * _ramp(8)) * (0.85 + 0.3 * g.fightRng.nextDouble()) : max(0.4, 0.75 - 0.03 * _ramp(5));
  }

  @override
  void down(Offset p) {
    // Tant que les points s'allument, toucher ne compte pas : sinon on les prend sans avoir à les retenir.
    if (!_hunting || _age < _show) return;
    _Spot? best;
    for (final s in spots) {
      if (!s.hit && (best == null || (s.at - p).distance < (best.at - p).distance)) best = s;
    }
    if (best == null) return;
    if ((best.at - p).distance > 58) {
      // À plusieurs, toucher à côté ne compte pas.
      if (g.sharedFight) return;
      errors++;
      _hurt(0.045);
      Feel.light();
      g._floaters.add(_Floater(tr('À côté !', 'Missed!'), p.dx, p.dy + g.camY - 24, const Color(0xFFFF8A80)));
      return;
    }
    // Toucher un leurre ne coûte rien à plusieurs.
    if (best.decoy && g.sharedFight) return;
    best
      ..hit = true
      ..flash = 1;
    if (best.decoy) {
      spots.remove(best);
      _gone.add(best);
      _bitten(tr('Un leurre !', 'A decoy!'));
      return;
    }
    _gain(_kind == 2 ? 0.026 : 0.034, tr('Touché !', 'Hit!'), best.at - const Offset(0, 30));
    Feel.play(Sfx.ferre, volume: 0.5);
    if (spots.every((s) => s.hit || s.decoy)) {
      _gain(0.03, tr('Tous !', 'All of them!'), _c - Offset(0, _len * 0.3));
      _endRound();
    }
  }

  @override
  void move(Offset p) {}

  /// Éclat d'un point : plein quand il s'allume, plus faible juste avant de s'éteindre.
  double _light(double from, double to) => !_hunting || _age < from || _age >= to ? 0 : 1 - Curves.easeIn.transform((_age - from) / (to - from)) * 0.5;

  @override
  Offset? ideal() => !_hunting || _age < _show
      ? null
      : spots.where((s) => !s.hit && !s.decoy).map((s) => s.at).firstOrNull;

  @override
  String get _hint => switch (_kind) {
        1 => tr('Retiens les points jaunes. Jamais les rouges !', 'Remember the yellow dots. Never the red!'),
        2 => tr('Retiens les six points, puis touche-les', 'Remember all six dots, then tap them'),
        _ => tr('Retiens les points, puis touche-les dans le noir', 'Remember the dots, then tap in the dark'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    canvas.drawRect(Rect.fromLTWH(-20, -20, w + 40, h + 40), Paint()..color = const Color(0xF0010911));
    final lit = _light(0, _kind == 0 ? _show : _flash);
    // On le devine à peine dans le noir ; le ping le dévoile.
    final body = Rect.fromCenter(center: _c, width: _len * 1.4, height: _len * 1.3);
    canvas.saveLayer(body, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.07 + 0.75 * lit));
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
      final a = _light(s.from, s.to);
      if (!s.hit && a > 0) _drawSpot(canvas, s.at, s.decoy ? const Color(0xFFFF3D3D) : const Color(0xFFFFD166), a);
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
    // Combien il en reste à trouver.
    if (_hunting) {
      final all = [for (final s in spots) if (!s.decoy) s]..sort((a, b) => a.hit == b.hit ? 0 : (a.hit ? -1 : 1));
      for (final (i, s) in all.indexed) {
        final at = Offset(w / 2 + (i - (all.length - 1) / 2) * 24, h - 94);
        if (s.hit) canvas.drawCircle(at, 7, Paint()..color = const Color(0xFFFFD166));
        canvas.drawCircle(at, 7, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xCCFFFFFF));
      }
    }
    _drawBar(canvas, w);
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
class _StrokeFight extends _HuntFight with _LineFight {
  @override
  bool get exclusive => true;
  _StrokeFight(super.g, super.fish) {
    capture = 0.3;
  }

  /// Points numérotés, en coordonnées du boss (tournées par [_turn]).
  final List<Offset> pts = [];

  /// Trait en cours : 0 pas commencé, sinon le numéro du dernier point traversé.
  int _next = 0;
  bool _drawing = false;
  final List<Offset> _trail = [];
  @override
  bool get _midRound => _open;

  double _left = 0, _full = 1, _wait = 0.8, _turn = 0, _move = 0, _slash = 0, _curl = 0;
  List<Offset> _slashPath = const [];

  /// Doigt perdu en plein trait : le temps qu'il reste pour le reposer au bout.
  double _lifted = 0;

  @override
  bool takes(String kind, Offset p, int? id) {
    // Pause ou appli quittée : le trait s'efface, sans faute.
    if (id == null) {
      if (!_frozen) _erase();
      return false;
    }
    if (_drawing) {
      if (_lifted <= 0) return id == _owner;
      if (kind != 'd' || (p - _trail.last).distance > 70) return false;
    }
    _owner = id;
    return true;
  }

  void _erase() {
    _trail.clear();
    _drawing = false;
    _next = 0;
    _lifted = 0;
  }

  /// 0 l'isopode, 1 le serpent, 2 le tourbillon : chaque boss garde son combat, quelle que soit sa profondeur.
  int get _kind => switch (fish.s.id) { 'boss_jormungandr' => 1, 'boss_charybde' => 2, _ => 0 };
  bool get _open => _wait <= 0;
  /// Cran de la manche, fixé quand ses numéros apparaissent.
  int _level = 0;

  int get _count => (4 + _level ~/ 2 + (_kind == 0 ? 0 : 1)).clamp(4, _kind == 0 ? 6 : 7);
  double get _spin => switch (_kind) { 1 => 0.28 + 0.03 * _level, 2 => 0.36 + 0.04 * _level, _ => 0 };

  @override
  double get _len => min(g.size.x * 0.82, 330);

  Offset get _center {
    final amp = min(1.0, 0.35 + 0.1 * _level) * (_kind == 0 ? 1 : 0.35);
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
    _erase();
    _wait = wait;
  }

  @override
  void update(double dt) {
    _common(dt);
    if (_isApex) dt *= 1.2;
    g.camY = startY - g.size.y * 0.5;
    if (_holdFault(dt, () {
      _reset(_kind == 0 ? 0.6 : 0.2);
      _checkEnd();
    })) {
      return;
    }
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
      _leak(dt * 0.014 / 3);
      if (_left <= 0 && g.sharedFight) {
        _reset(_kind == 0 ? 1.1 : 0.6);
      } else if (_left <= 0) {
        _fail(_at(min(_next, pts.length - 1)), _kind == 0 ? tr('Il se referme !', 'It closes up!') : tr('Temps écoulé !', 'Time\'s up!'), 0.1);
      } else if (_lifted > 0 && (_lifted -= dt) <= 0) {
        // Un seul numéro pris : rien n'est tracé, rien n'est perdu.
        if (_next > 1) {
          _fail(_trail.last, tr('Doigt levé ici !', 'Finger lifted here!'), 0.06);
        } else {
          _erase();
        }
      }
    }
    _checkEnd();
  }

  void _newPoints() {
    _level = _ramp(8);
    final n = _count;
    _next = 0;
    pts.clear();
    if (_kind == 1) {
      // Tout le tour du serpent, dans le désordre : jamais une simple ronde.
      final a0 = g.fightRng.nextDouble() * 2 * pi;
      final slots = List.generate(n, (i) => i);
      bool round() => [for (var i = 1; i < n; i++) (slots[i] - slots[i - 1]) % n].where((d) => d == 1 || d == n - 1).length > 2;
      do {
        slots.shuffle(g.fightRng);
      } while (round());
      pts.addAll([for (final k in slots) Offset(a0 + k * 2 * pi / n, 0)]);
    } else {
      final rx = _kind == 2 ? g.size.x * 0.39 : _len * 0.46, ry = _kind == 2 ? rx * 1.15 : max(_len * 0.42, _len * fishHeightRatio(fish.s) * 0.5);
      var minD = 112.0;
      for (var i = 0; i < n; i++) {
        for (var tries = 0;; tries++) {
          final a = g.fightRng.nextDouble() * 2 * pi, r = sqrt(g.fightRng.nextDouble());
          final p = Offset(cos(a) * r * rx, sin(a) * r * ry);
          if (pts.every((o) => (o - p).distance > minD)) {
            pts.add(p);
            break;
          }
          if (tries % 20 == 19) minD *= 0.9;
        }
      }
    }
    // De quoi chercher les numéros, puis de quoi tracer. Le temps se resserre un peu à chaque coup réussi.
    // Romain (24/12) : trop de temps, surtout en Apex (qui va déjà 1,2 fois plus vite). La coop garde le sien.
    final tight = g.sharedFight ? 1.0 : (_isApex ? 0.85 : 0.92);
    _full = _left = tight *
        switch (_kind) {
          0 => max(2.0 + 0.32 * n, 2.3 + 0.46 * n - 0.1 * _level),
          1 => max(2.4 + 0.5 * n, 3.0 + 0.6 * n - 0.1 * _level),
          _ => max(3.4 + 0.65 * n, 4.0 + 0.75 * n - 0.1 * _level),
        };
    Feel.light();
  }

  void _fail(Offset at, String why, double cost) {
    // À plusieurs, un trait raté s'efface : mêmes numéros, même temps, on recommence.
    if (g.sharedFight) {
      _mark(at, why);
      _erase();
      return;
    }
    errors++;
    _hurt(_isApex ? cost * 1.4 : cost);
    shake = 0.3;
    Feel.heavy();
    _mark(at, why, freeze: true);
  }

  @override
  void down(Offset p) {
    if (!_open || _frozen || pts.isEmpty) return;
    if (_drawing) {
      if (_lifted <= 0 || (p - _trail.last).distance > 70) return;
      _lifted = 0;
      return move(p);
    }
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
    if (!_drawing || !_open || _frozen || _lifted > 0) return;
    final from = _trail.last;
    if ((p - from).distance < 2) return;
    _trail.add(p);
    // Un doigt rapide saute des images : on regarde tout le segment. Toucher un numéro trop tôt fait tout rater.
    while (_next < pts.length && _distTo(_at(_next), from, p) < 40) {
      _next++;
      Feel.medium();
      Feel.play(Sfx.ferre, volume: 0.35);
    }
    for (var i = _next + 1; i < pts.length; i++) {
      if (_distTo(_at(i), from, p) < _wrongAt) return _fail(_at(i), tr('Mauvais numéro !', 'Wrong number!'), 0.08);
    }
    if (_next < pts.length) return;
    _slash = 1;
    _slashPath = [for (var i = 0; i < pts.length; i++) _at(i)];
    g.flash = 0.3;
    _gain(0.1, tr('Coup de harpon !', 'Harpoon strike!'), _center - Offset(0, _len * 0.3));
    Feel.heavy();
    Feel.play(Sfx.ferre);
    _reset(_kind == 0 ? 1.1 : 0.65);
  }

  /// À cette distance, le trait touche un numéro : un peu moins que son dessin, pour pouvoir le frôler.
  static const _wrongAt = 19.0;

  static double _distTo(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final l2 = ab.distanceSquared;
    final k = l2 == 0 ? 0.0 : (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(0.0, 1.0);
    return (p - (a + ab * k)).distance;
  }

  @override
  void up() {
    if (_drawing && _open && !_frozen && _lifted <= 0) _lifted = 0.45;
  }

  @override
  Offset? ideal() {
    if (!_open || _frozen || pts.isEmpty) return null;
    final goal = _at(min(_drawing ? _next : 0, pts.length - 1));
    if (!_drawing || _trail.isEmpty) return goal;
    // Un mauvais numéro sur le chemin : il le contourne.
    final from = _trail.last;
    for (var i = _next + 1; i < pts.length; i++) {
      final p = _at(i);
      if ((goal - from).distance < (p - from).distance || _distTo(p, from, goal) > 40) continue;
      final side = Offset(-(goal - from).dy, (goal - from).dx) / (goal - from).distance;
      final left = (p - from).dx * side.dx + (p - from).dy * side.dy > 0;
      return p + side * (left ? -58.0 : 58.0);
    }
    return goal;
  }

  @override
  String get _hint => _kind == 0
      ? tr('Quand il s\'ouvre, relie 1, 2, 3 sans lever le doigt', 'When it opens, link 1, 2, 3 without lifting')
      : tr('Relie 1, 2, 3 sans lever le doigt', 'Link 1, 2, 3 without lifting your finger');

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
      if (_drawing && _trail.isNotEmpty) _drawStroke(canvas, _trail, 1);
      for (var i = at.length - 1; i >= 0; i--) {
        final done = _drawing && i < _next;
        // Seul l'isopode montre le prochain numéro : ensuite, à toi de le chercher.
        final next = _kind == 0 && i == (_drawing ? _next : 0);
        final r = next ? 24.0 + 3 * sin(t * 9) : 20.0;
        if (next) {
          canvas.drawCircle(at[i], 44, Paint()..shader = Gradient.radial(at[i], 44, const [Color(0xAAFFD166), Color(0x00FFD166)]));
        }
        canvas.drawCircle(at[i], r, Paint()..color = done ? const Color(0xFFFFD166) : (next || _kind > 0 ? const Color(0xFFFF7A59) : const Color(0xFFB2533F)));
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
    _drawMark(canvas);
    _drawBar(canvas, w);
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
    drawFxAt(canvas, 'tourbillon', c, w * 1.12, angle: _turn * 2, alpha: 0.45);
  }

  /// Jörmungandr : son corps fait le tour de l'écran, sa tête rejoint presque sa queue. La tête, un morceau de
  /// corps répété, la queue et les nageoires sont des images ; le corps et la queue sont pliés le long de l'anneau.
  void _drawSerpent(Canvas canvas, Offset c) {
    g._bossPose = _BossPose.of(canvas.getTransform(), c, _len * 0.76, 1, 0);
    if (g._hideBoss) return;
    final body = g._part('serpent_corps'), tail = g._part('serpent_queue'), fin = g._part('serpent_nageoire');
    final open = _slash > 0 || shake > 0 || (g._apexBoss && sin(t * 2.2) > 0.55);
    final headName = open ? 'serpent_tete_ouverte' : 'serpent_tete';
    final head = g._part(headName);
    if (body == null || tail == null || fin == null || head == null) return;

    Offset at(double a) => c + Offset(cos(a) * (_ring.width + 2 * sin(a * 6 + t * 4)), sin(a) * (_ring.height + 2 * cos(a * 5 + t * 4)));
    Offset heading(double a) {
      final d = at(a + 0.004) - at(a - 0.004);
      return d / d.distance;
    }

    // Le tour de l'anneau, de la tête vers la queue : les angles et la distance parcourue.
    final a0 = _turn - 0.35;
    const n = 220;
    final angles = [for (var i = 0; i <= n; i++) a0 - i * 2 * pi / n];
    final along = [0.0];
    for (var i = 1; i <= n; i++) {
      along.add(along.last + (at(angles[i]) - at(angles[i - 1])).distance);
    }
    double angleAt(double s) {
      var i = 1;
      while (i < n && along[i] < s) {
        i++;
      }
      return angles[i - 1] + (angles[i] - angles[i - 1]) * (s - along[i - 1]) / (along[i] - along[i - 1]);
    }

    final hs = _ring.width / 555; // échelle de la tête : elle s'accorde à la taille de l'anneau
    final thick = _ring.width * 29 / 144, thin = _ring.width * 22 / 144;
    double radius(double s) {
      final x = (s / 130).clamp(0.0, 1.0);
      return thick + (thin - thick) * x * x * (3 - 2 * x);
    }

    final length = along.last - 850 * hs; // la tête occupe le reste du tour
    final kx = thin / 58; // 58 : demi-épaisseur du corps dans son image
    final tailStart = length - tail.width * kx;

    // Le point, et sa normale vers l'extérieur, à la distance [s] du cou. Avant le cou, tout droit sous la tête.
    (Offset, Offset) spot(double s) {
      final a = s < 0 ? a0 : angleAt(s);
      final d = heading(a);
      return (s < 0 ? at(a0) - d * s : at(a), Offset(d.dy, -d.dx));
    }

    final under = -170 * hs; // le corps passe sous la tête, jusqu'à ses premiers piquants
    final samples = [for (var s = under; s < length; s += 6) s, length];
    if (g._apexBoss) {
      // Le même halo de braise que la tête, tout le long du corps.
      final left = <Offset>[], right = <Offset>[];
      for (final s in samples) {
        if (s > length - 30) break;
        final (p, out) = spot(s);
        left.add(p + out * (radius(s) + 12));
        right.add(p - out * (radius(s) + 12));
      }
      canvas.drawPath(
          Path()..addPolygon([...left, ...right.reversed], true),
          Paint()
            ..color = const Color(0xFFFF2A1A).withValues(alpha: 0.75 + 0.25 * sin(g.clock * 9))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    }
    final headBox = Rect.fromLTWH(-70, -313, head.width.toDouble(), head.height.toDouble());
    final neck = at(a0), turn = heading(a0).direction + 0.47; // 0,47 : la pente du cou dans le dessin
    void onNeck(void Function() draw) {
      canvas.save();
      canvas.translate(neck.dx, neck.dy);
      canvas.rotate(turn);
      canvas.scale(hs);
      draw();
      canvas.restore();
    }

    // Le halo de la tête passe sous le corps, pour ne pas marquer la coupe du cou.
    if (g._apexBoss) onNeck(() => drawImageGlow(canvas, headName, head, headBox, color: const Color(0xFFFF2A1A)));

    // Les nageoires, sous le corps, qui battent.
    for (final s in [110.0, length * 0.55]) {
      final (p, out) = spot(s);
      final root = p - out * radius(s) * 0.55;
      canvas.save();
      canvas.translate(root.dx, root.dy);
      canvas.rotate(heading(angleAt(s)).direction + sin(t * 5 + s) * 0.25);
      canvas.scale(hs * 0.75);
      canvas.drawImage(fin, const Offset(-150, -25), Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    }

    // Un ruban le long de l'anneau, texturé par [img] : [u] donne la colonne de l'image à la distance s, [mid] et
    // [half] la ligne de l'échine et sa demi-épaisseur.
    void ribbon(Image img, TileMode tile, double from, double to, double Function(double s) u, double mid, double half) {
      final points = <Offset>[], uvs = <Offset>[];
      for (final s in [from, for (final s in samples) if (s > from && s < to) s, to]) {
        final (p, out) = spot(s);
        final k = radius(s) / half;
        points.addAll([p + out * (mid * k), p - out * ((img.height - mid) * k)]);
        uvs.addAll([Offset(u(s), 0), Offset(u(s), img.height.toDouble())]);
      }
      final mesh = Vertices(VertexMode.triangleStrip, points, textureCoordinates: uvs);
      final paint = Paint()
        ..shader = ImageShader(img, tile, TileMode.clamp, Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
            filterQuality: FilterQuality.medium);
      canvas.drawVertices(mesh, BlendMode.srcOver, paint);
      mesh.dispose();
    }

    ribbon(body, TileMode.repeated, under, tailStart, (s) => (tailStart - s) / kx, 98, 58);
    ribbon(tail, TileMode.clamp, tailStart, length, (s) => tail.width - (s - tailStart) / kx, 90, 66);
    onNeck(() => canvas.drawImage(head, headBox.topLeft, Paint()..filterQuality = FilterQuality.medium));
  }
}
