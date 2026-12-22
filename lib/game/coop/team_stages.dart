part of 'stages.dart';

/// Les défis d'équipe des niveaux 6 à 20 : la corde, le coffre lourd, la lanterne, les vannes et les signaux.
/// Tout ce qui doit être pareil chez tous passe par les prises (run.takes) ; le reste se calcule d'après l'heure.

const _gold = Color(0xFFFFD23F);

/// Un point qui attire un joueur d'essai : plus il en est loin, plus c'est mauvais.
double _pull(Offset p, Offset to) => (p - to).distance / 80;

void _ring(Canvas canvas, Offset at, double r, Color color, {double width = 3, double fill = 0}) {
  if (fill > 0) canvas.drawCircle(at, r, Paint()..color = color.withValues(alpha: fill));
  canvas.drawCircle(
      at,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color);
}

void _hazard(Canvas canvas, String id, Offset p, double width, double angle, Color fallback) {
  final img = Sprites.hazards[id];
  if (img == null) {
    canvas.drawCircle(p, width * 0.35, Paint()..color = fallback);
    return;
  }
  canvas.save();
  canvas.translate(p.dx, p.dy);
  canvas.rotate(angle);
  canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: width, height: width * img.height / img.width), Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
}

/// Un météore (ou une boule de lave) qui file vers [dir].
void drawMeteor(Canvas canvas, Offset p, double r, double dir, double t, {Color hot = const Color(0xFFFF8A3D)}) {
  final back = dir > 0 ? -1.0 : 1.0;
  for (var i = 3; i >= 1; i--) {
    canvas.drawCircle(p + Offset(back * i * r * 0.5, sin(t * 9 + i) * 2), r * (0.9 - i * 0.17), Paint()..color = hot.withValues(alpha: 0.42 - i * 0.1));
  }
  final rock = Path();
  for (var i = 0; i < 9; i++) {
    final a = i * 2 * pi / 9 + t * 0.8, k = r * (i.isEven ? 0.95 : 0.74);
    final v = p + Offset(cos(a) * k, sin(a) * k);
    i == 0 ? rock.moveTo(v.dx, v.dy) : rock.lineTo(v.dx, v.dy);
  }
  rock.close();
  canvas.drawPath(rock, Paint()..color = const Color(0xFF5A3A34));
  canvas.drawPath(
      rock,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = hot);
  canvas.drawCircle(p + Offset(-r * 0.2, -r * 0.15), r * 0.2, Paint()..color = hot.withValues(alpha: 0.85));
}

// --- La corde ---

const _ropeGoal = 26;

class RopeStage extends ShoalStage {
  RopeStage(super.run);

  bool get _lava => run.level.world == 2;
  double get length => _lava ? 140 : 160;
  @override
  double get urchinGap => _lava ? 0.95 : 1.15;

  /// À deux ou trois, à la file ; à quatre, deux paires.
  List<(int, int)> get links => run.players == 4 ? const [(0, 1), (2, 3)] : [for (var i = 0; i + 1 < run.players; i++) (i, i + 1)];

  @override
  int get goal => _ropeGoal * run.players;

  /// Depuis quand ma corde est trop tendue : un court instant de grâce, l'hameçon de l'ami arrive avec un peu de retard.
  double? _taut;

  @override
  void tick(double t) {
    final far = links.any((l) => (l.$1 == run.me || l.$2 == run.me) && (run.hooks[l.$1] - run.hooks[l.$2]).distance > length);
    _taut = far ? _taut ?? t : null;
    if (_taut != null && t - _taut! > 0.3) return run.hit('corde');
    super.tick(t);
  }

  @override
  double cost(Offset p, double t, double away) {
    var c = super.cost(p, t, away);
    for (var k = 1; k <= 4; k++) {
      final at = Offset.lerp(run.hook, p, k / 4)!;
      if (_danger(t + away * k / 4).any((u) => (u - at).distance < 34)) c += 3;
    }
    for (final (a, b) in links) {
      if (a != run.me && b != run.me) continue;
      final d = (p - run.hooks[a == run.me ? b : a]).distance;
      if (d > length * 0.7) c += (d - length * 0.7) / 20;
    }
    return c;
  }

  @override
  void drawDanger(Canvas canvas, Offset p, double t) =>
      _lava ? drawMeteor(canvas, p, 22, 0, t + p.dx, hot: const Color(0xFFFF6A1A)) : drawUrchin(canvas, p, t);

  @override
  void drawOver(Canvas canvas, double t) {
    for (final (a, b) in links) {
      final from = run.hooks[a], to = run.hooks[b];
      final k = ((from - to).distance / length).clamp(0.0, 1.0);
      // Plus elle se tend, moins elle pend, et elle vire au rouge.
      final mid = Offset.lerp(from, to, 0.5)! + Offset(0, 46 * (1 - k));
      canvas.drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..quadraticBezierTo(mid.dx, mid.dy, to.dx, to.dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = Color.lerp(const Color(0xFFE8D3A0), const Color(0xFFFF2E2E), max(0, (k - 0.65) / 0.35))!);
    }
  }
}

// --- Le coffre lourd ---

/// Un prédateur part d'un bord et fonce sur le coffre.
class _Hunter {
  _Hunter(this.at, this.from);
  final double at;
  final Offset from;
}

const _chestSteps = 24, _chestRise = 0.62, _chestFall = 0.45, _hunt = 2.9;

class ChestStage extends CoopStage {
  ChestStage(super.run) {
    final d = CoopDice(run.seed);
    final gap = (run.players == 2 ? 4.4 : 3.8 - 0.4 * run.players / 4) / run.level.speed;
    // De plus en plus rapprochés, de tous les bords.
    for (var at = 3.5; at < run.level.seconds; at += d.between(gap * 0.85, gap * 1.15) * (1 - 0.3 * min(1.0, at / 70))) {
      final from = d.next() < 0.3
          ? Offset(d.between(30, coopW - 30), d.next() < 0.5 ? -40 : coopH + 40)
          : Offset(d.next() < 0.5 ? -40 : coopW + 40, d.between(190, 660));
      _hunters.add(_Hunter(at, from));
    }
  }
  final List<_Hunter> _hunters = [];
  late final Species beast = _s(const ['boss_requin', 'cladoselache', 'raie_pyroclaste', 'avaleur_noir'][run.level.world]);

  int _count(String kind) => run.takes.keys.where((k) => k.startsWith(kind)).length;
  int get _height => (_count('u') - _count('d')).clamp(0, _chestSteps);

  /// La hauteur affichée glisse d'un cran à l'autre.
  double _shown = 0;
  Offset chest(double t) => Offset(coopW / 2 + sin(t * 0.45 * run.level.speed) * 95, 620 - _shown * 20);

  bool _carries(Offset hook, double t) => (hook - chest(t)).distance < 54;
  bool _live(int i, double t) => t >= _hunters[i].at && !run.takes.containsKey('x$i');
  Offset _hunter(int i, double t) => Offset.lerp(_hunters[i].from, chest(t), ((t - _hunters[i].at) / _hunt).clamp(0.0, 1.0))!;

  double _last = 0, _sum = 0;
  int _seq = 0;

  @override
  void tick(double t) {
    final dt = (t - _last).clamp(0.0, 0.1);
    _last = t;
    _shown += (_height - _shown) * min(1.0, dt * 4);
    for (var i = 0; i < _hunters.length; i++) {
      if (!_live(i, t)) continue;
      // Seul un hameçon qui ne porte pas le coffre peut le chasser.
      if (!_carries(run.hook, t) && (run.hook - _hunter(i, t)).distance < 36) run.take('x$i');
      if (run.me == 0 && t > _hunters[i].at + _hunt + 0.35) return run.blame(null, 'predateur');
    }
    // Un seul téléphone compte la montée, et l'annonce cran par cran : tous voient la même hauteur.
    if (run.me == 0) {
      final carriers = run.hooks.where((h) => _carries(h, t)).length;
      _sum += dt * (carriers >= 2 ? _chestRise * (1 + 0.15 * (carriers - 2)) : (_height > 0 ? -_chestFall : 0));
      if (_sum.abs() >= 1) {
        run.take('${_sum > 0 ? 'u' : 'd'}${_seq++}');
        _sum -= _sum.sign;
      }
      if (_height >= _chestSteps) return run.won();
      if (t > run.level.seconds) run.blame(null, '');
    }
  }

  @override
  bool audible(String id) => id.startsWith('x');

  @override
  double cost(Offset p, double t, double away) {
    for (var i = 0; i < _hunters.length; i++) {
      // Chacun son tour.
      if (i % run.players == run.me && _live(i, t) && t - _hunters[i].at > 0.4) return _pull(p, _hunter(i, t + away));
    }
    return _pull(p, chest(t + away) + Offset((run.me - (run.players - 1) / 2) * 20, 0));
  }

  @override
  void draw(Canvas canvas, double t) {
    final c = chest(t), carried = run.hooks.where((h) => _carries(h, t)).length;
    // La ligne d'arrivée.
    final goal = Paint()
      ..strokeWidth = 4
      ..color = _gold.withValues(alpha: 0.7);
    for (var x = 8.0; x < coopW; x += 28) {
      canvas.drawLine(Offset(x, 620 - _chestSteps * 20), Offset(x + 15, 620 - _chestSteps * 20), goal);
    }
    _ring(canvas, c, 54, carried >= 2 ? const Color(0xFF7CE38B) : const Color(0x88FFFFFF), width: carried >= 2 ? 4 : 2, fill: 0.1);
    final box = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 66, height: 46), const Radius.circular(9));
    canvas.drawRRect(box, Paint()..color = const Color(0xFF9B5A2C));
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = const Color(0xFF4A2410));
    final iron = Paint()..color = const Color(0xFFE9B949);
    canvas.drawRect(Rect.fromCenter(center: c + const Offset(0, -6), width: 66, height: 6), iron);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 3), width: 14, height: 17), const Radius.circular(4)), iron);
    for (var i = 0; i < _hunters.length; i++) {
      if (!_live(i, t)) continue;
      final at = _hunter(i, t), dir = c.dx - _hunters[i].from.dx;
      _ring(canvas, at, 34, const Color(0xCCFF6B5E), width: 2.5);
      drawFish(canvas, beast, at, length: 84, dir: dir, wobble: t * 9, showMouth: false);
    }
  }

  @override
  double progress(double t) => _height / _chestSteps;
  @override
  String label(double t) => tr('Le coffre : ${(progress(t) * 100).round()} %', 'The chest: ${(progress(t) * 100).round()}%');
}

// --- La lanterne ---

const _lampTurn = 8.0, _lampRadius = 112.0;

class LanternStage extends CoopStage {
  LanternStage(super.run) {
    final d = CoopDice(run.seed);
    for (var i = 0; i < 9 + run.players; i++) {
      _mines.add((d.between(0, coopW + 80), 235 + i * 440 / (9 + run.players), (i.isEven ? 1 : -1) * d.between(32, 68) * run.level.speed));
    }
    for (var i = 0; i < goal + 3; i++) {
      _pearls.add(Offset(d.between(40, coopW - 40), d.between(220, 670)));
    }
  }

  /// Oursins qui traversent : départ, hauteur, vitesse.
  final List<(double, double, double)> _mines = [];
  final List<Offset> _pearls = [];
  int get goal => 18 + 5 * run.players;

  Offset _mine((double, double, double) m, double t) => Offset((m.$1 + m.$3 * t) % (coopW + 80) - 40, m.$2 + sin(t + m.$1) * 8);

  /// Trois perles à la fois, les mêmes chez tous.
  Iterable<int> get _open => Iterable<int>.generate(_pearls.length).where((i) => !run.takes.containsKey('p$i')).take(3);
  int _holder(double t) => (t ~/ _lampTurn) % run.players;

  @override
  void tick(double t) {
    // Une seconde de répit au départ.
    if (t > 1 && _mines.any((m) => (_mine(m, t) - run.hook).distance < 19 + _touch)) return run.hit('oursin');
    for (final i in _open) {
      if ((run.hook - _pearls[i]).distance < 24) run.take('p$i');
    }
    if (run.takes.length >= goal) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  double cost(Offset p, double t, double away) {
    var c = 0.0;
    for (var s = 0.04; s <= 0.64; s += 0.06) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      if (_mines.any((m) => (_mine(m, t + s) - at).distance < 34)) c += 6 - 5 * s;
    }
    final open = [for (final i in _open) _pearls[i]];
    return c + (open.isEmpty ? 0 : _pull(p, open[run.me % open.length]));
  }

  @override
  void draw(Canvas canvas, double t) {
    for (final i in _open) {
      final p = _pearls[i];
      canvas.drawCircle(p, 15 + sin(t * 4 + i) * 2, Paint()..color = const Color(0x55BFF4FF));
      canvas.drawCircle(p, 9, Paint()..color = const Color(0xFFF2FDFF));
      canvas.drawCircle(p + const Offset(-3, -3), 3, Paint()..color = const Color(0xFF9FE6F5));
    }
    for (final m in _mines) {
      drawUrchin(canvas, _mine(m, t), t);
    }
  }

  @override
  void drawOver(Canvas canvas, double t) {
    // Le noir, percé par la lanterne ; chacun voit à peine autour de son hameçon.
    const all = Rect.fromLTWH(-200, -200, coopW + 400, coopH + 400);
    final dark = min(1.0, t / 2);
    canvas.saveLayer(all, Paint());
    canvas.drawRect(all, Paint()..color = const Color(0xFF03040C).withValues(alpha: 0.97 * dark));
    for (var i = 0; i < run.players; i++) {
      final r = i == _holder(t) ? _lampRadius : (i == run.me ? 34.0 : 20.0);
      canvas.drawCircle(
          run.hooks[i],
          r,
          Paint()
            ..blendMode = BlendMode.dstOut
            ..shader = Gradient.radial(run.hooks[i], r, const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], const [0, 0.62, 1]));
    }
    canvas.restore();
    // Les perles se devinent dans le noir : on sait où aller, pas ce qu'il y a sur le chemin.
    for (final i in _open) {
      canvas.drawCircle(_pearls[i], 3, Paint()..color = const Color(0xAAF2FDFF));
    }
    final lamp = run.hooks[_holder(t)];
    _ring(canvas, lamp, 30, _gold.withValues(alpha: 0.8), width: 2);
  }

  @override
  String? hint(double t) {
    final left = (_lampTurn - t % _lampTurn).ceil();
    return _holder(t) == run.me ? tr('Tu tiens la lanterne ($left s)', 'You hold the lantern ($left s)') : tr('${run.names[_holder(t)]} éclaire ($left s)', '${run.names[_holder(t)]} has the light ($left s)');
  }

  @override
  double progress(double t) => run.takes.length / goal;
  @override
  String label(double t) => tr('Perles ${min(goal, run.takes.length)} / $goal', 'Pearls ${min(goal, run.takes.length)} / $goal');
}

// --- Les vannes ---

/// Deux cloisons avec chacune une porte, et une vanne de chaque côté.
class _Gate {
  _Gate(this.y, this.door, this.above, this.below);
  final double y, door;
  final Offset above, below;
}

const _doorHalf = 42.0, _wallHalf = 11.0, _valve = 32.0, _passes = 5;

class GatesStage extends CoopStage {
  GatesStage(super.run) {
    final d = CoopDice(run.seed);
    for (final y in const [240.0, 500.0]) {
      final door = d.between(90, coopW - 90);
      _gates.add(_Gate(y, door, Offset(d.between(60, coopW - 60), y - 64), Offset(d.between(60, coopW - 60), y + 64)));
    }
  }
  final List<_Gate> _gates = [];

  int get passed => run.takes.length;
  bool get _down => passed.isEven;

  bool _isOpen(_Gate g) => run.hooks.any((h) => (h - g.above).distance < _valve || (h - g.below).distance < _valve);

  /// Depuis quand chaque vanne est lâchée : la porte met un instant à retomber, le temps que la nouvelle arrive chez tous.
  final Map<_Gate, double> _held = {};
  double _now = 0;
  bool _passable(_Gate g) => _isOpen(g) || _now - (_held[g] ?? -9) < 0.45;
  bool _solid(_Gate g, Offset p) => (p.dy - g.y).abs() < _wallHalf + _touch && (!_passable(g) || (p.dx - g.door).abs() > _doorHalf - _touch);

  /// Une méduse au milieu, puis une de plus en haut et en bas après le premier et le deuxième passage.
  List<Offset> _jellies(double t) => [
        Offset(coopW / 2 + sin(t * 0.75) * 165, 370 + sin(t * 1.3) * 34),
        if (passed >= 1) Offset(coopW / 2 + sin(t * 0.9 + 2) * 170, 120 + sin(t * 1.7) * 26),
        if (passed >= 2) Offset(coopW / 2 + sin(t * 1.05 + 4) * 170, 625 + sin(t * 1.5) * 34),
      ];

  @override
  void tick(double t) {
    _now = t;
    for (final g in _gates) {
      if (_isOpen(g)) _held[g] = t;
    }
    if (_gates.any((g) => _solid(g, run.hook))) return run.hit('mur');
    if (_jellies(t).any((j) => (run.hook - j).distance < 20 + _touch)) return run.hit('meduse');
    if (run.hooks.every((h) => _down ? h.dy > _gates[1].y + 25 : h.dy < _gates[0].y - 25)) run.take('g$passed');
    if (passed >= _passes) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  bool _past(_Gate g, Offset h) => _down ? h.dy > g.y + 25 : h.dy < g.y - 25;

  @override
  double cost(Offset p, double t, double away) {
    final order = _down ? _gates : _gates.reversed.toList();
    var goal = Offset(coopW * (run.me + 0.5) / run.players, _down ? 640 : 140);
    for (final g in order) {
      final behind = [for (var i = 0; i < run.players; i++) if (!_past(g, run.hooks[i])) i];
      if (behind.isEmpty) continue;
      final ahead = [for (var i = 0; i < run.players; i++) if (_past(g, run.hooks[i])) i];
      final near = _down ? g.above : g.below, far = _down ? g.below : g.above;
      final side = _down ? -1.0 : 1.0;
      if (ahead.isEmpty ? run.me == behind.first : run.me == ahead.first) {
        goal = ahead.isEmpty ? near : far;
      } else if (behind.contains(run.me)) {
        // Se placer devant la porte, puis traverser quand elle s'ouvre.
        final front = Offset(g.door, g.y + side * 34);
        final lined = (run.hook.dx - g.door).abs() < 24 && (run.hook.dy - g.y).abs() < 60;
        goal = lined && _isOpen(g) ? Offset(g.door, g.y - side * 48) : front;
      } else {
        goal = Offset(g.door + (run.me - 1.5) * 50, g.y - side * 110);
      }
      break;
    }
    var c = _pull(p, goal);
    for (var k = 1; k <= 8; k++) {
      final at = Offset.lerp(run.hook, p, k / 8)!;
      if (_gates.any((g) => _solid(g, at))) c += 8;
    }
    for (var s = 0.05; s <= 0.65; s += 0.1) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      if (_jellies(t + s).any((j) => (at - j).distance < 40)) c += 6 - 5 * s;
    }
    return c;
  }

  @override
  void draw(Canvas canvas, double t) {
    for (final g in _gates) {
      final open = _passable(g), color = open ? const Color(0xFF7CE38B) : const Color(0xFFFF6B5E);
      final stone = Paint()..color = const Color(0xFF6B4A45);
      canvas.drawRect(Rect.fromLTRB(-200, g.y - _wallHalf, g.door - _doorHalf, g.y + _wallHalf), stone);
      canvas.drawRect(Rect.fromLTRB(g.door + _doorHalf, g.y - _wallHalf, coopW + 200, g.y + _wallHalf), stone);
      if (!open) canvas.drawRect(Rect.fromLTRB(g.door - _doorHalf, g.y - 7, g.door + _doorHalf, g.y + 7), Paint()..color = const Color(0xFFB0443A));
      for (final x in [g.door - _doorHalf, g.door + _doorHalf]) {
        canvas.drawCircle(Offset(x, g.y), 9, Paint()..color = color);
      }
      for (final v in [g.above, g.below]) {
        _ring(canvas, v, _valve, color.withValues(alpha: 0.9), width: 3, fill: 0.14);
        for (var i = 0; i < 4; i++) {
          final a = i * pi / 4 + (open ? t * 2 : 0);
          canvas.drawLine(v - Offset(cos(a), sin(a)) * 18, v + Offset(cos(a), sin(a)) * 18, Paint()..strokeWidth = 4..color = color);
        }
      }
    }
    for (final j in _jellies(t)) {
      _hazard(canvas, 'meduse', j, 50, 0, const Color(0xFFD77BE0));
    }
  }

  @override
  String? hint(double t) => passed >= _passes
      ? null
      : (_down ? tr('Tous en bas !', 'Everyone to the bottom!') : tr('Tous en haut !', 'Everyone to the top!'));
  @override
  double progress(double t) => passed / _passes;
  @override
  String label(double t) => '${min(passed, _passes)} / $_passes';
}

// --- Les signaux ---

const _dwell = 0.7, _starR = 30.0;

class SignalStage extends CoopStage {
  SignalStage(super.run) {
    final d = CoopDice(run.seed);
    // Sept étoiles bien écartées, un peu déplacées à chaque essai.
    for (final at in const [Offset(80, 250), Offset(315, 235), Offset(200, 345), Offset(75, 450), Offset(325, 440), Offset(170, 555), Offset(300, 630)]) {
      stars.add(at + Offset(d.between(-16, 16), d.between(-18, 18)));
    }
    var before = -1;
    for (var k = 0; k < 10 + run.players; k++) {
      var next = d.upTo(stars.length - 1);
      if (next >= before && before >= 0) next++;
      order.add(before = next);
    }
    for (var i = 0; i < 4; i++) {
      _meteors.add((d.between(0, coopW), const [290.0, 395.0, 505.0, 595.0][i], (i.isEven ? 1 : -1) * d.between(48, 74)));
    }
  }
  final List<Offset> stars = [];
  final List<int> order = [];
  final List<(double, double, double)> _meteors = [];

  int get step => run.takes.length;
  int _toucher(int k) => k % run.players;
  int _shower(int k) => (k + run.players - 1) % run.players;
  Offset _meteor((double, double, double) m, double t) => Offset((m.$1 + m.$3 * t) % (coopW + 120) - 60, m.$2);

  int _step = -1;
  bool _armed = false;
  int? _on;
  double _since = 0;

  int? _starAt(Offset p) {
    for (final (i, s) in stars.indexed) {
      if ((p - s).distance < _starR) return i;
    }
    return null;
  }

  @override
  void tick(double t) {
    if (t > 1 && _meteors.any((m) => (_meteor(m, t) - run.hook).distance < 17 + _touch)) return run.hit('meteore');
    if (step >= order.length) return run.won();
    if (t > run.level.seconds) return run.blame(null, '');
    if (step != _step) {
      _step = step;
      _armed = false;
      _on = null;
    }
    final at = _starAt(run.hook);
    // Il faut d'abord être hors de toute étoile : on ne valide pas celle où l'on traînait déjà.
    if (at == null) _armed = true;
    if (_toucher(step) != run.me || !_armed || at != _on) {
      _on = _armed ? at : null;
      _since = t;
    } else if (at != null && t - _since >= _dwell) {
      if (at == order[step]) {
        run.take('s$step');
      } else {
        run.hit('etoile');
      }
    }
  }

  @override
  double cost(Offset p, double t, double away) {
    var c = 0.0;
    for (var s = 0.0; s <= 0.45; s += 0.15) {
      if (_meteors.any((m) => (_meteor(m, t + s) - Offset.lerp(run.hook, p, away <= s ? 1 : s / away)!).distance < 40)) c += 6;
    }
    final home = Offset(coopW * (run.me + 0.5) / run.players, 150);
    if (step >= order.length || _toucher(step) != run.me || !_armed) return c + _pull(p, home);
    // En route, ne pas s'arrêter sur une autre étoile.
    return c + _pull(p, stars[order[step]]);
  }

  @override
  void draw(Canvas canvas, double t) {
    final showing = step < order.length && _shower(step) == run.me;
    for (final (i, s) in stars.indexed) {
      final target = showing && i == order[step];
      final r = target ? 15 + sin(t * 8) * 4 : 11.0;
      _ring(canvas, s, _starR, const Color(0x55FFFFFF), width: 1.5);
      final star = Path();
      for (var k = 0; k < 10; k++) {
        final a = -pi / 2 + k * pi / 5, q = k.isEven ? r * 1.35 : r * 0.55;
        final v = s + Offset(cos(a) * q, sin(a) * q);
        k == 0 ? star.moveTo(v.dx, v.dy) : star.lineTo(v.dx, v.dy);
      }
      canvas.drawPath(star..close(), Paint()..color = target ? _gold : const Color(0xFFBFC8FF));
      if (target) _ring(canvas, s, _starR + 6, _gold, width: 3);
    }
    if (_toucher(min(step, order.length - 1)) == run.me && _on != null && _step == step) {
      final k = ((t - _since) / _dwell).clamp(0.0, 1.0);
      canvas.drawArc(
          Rect.fromCircle(center: stars[_on!], radius: _starR),
          -pi / 2,
          2 * pi * k,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = coopColors[run.me]);
    }
    for (final m in _meteors) {
      drawMeteor(canvas, _meteor(m, t), 18, m.$3, t);
    }
  }

  @override
  String? hint(double t) {
    if (step >= order.length) return null;
    final touch = _toucher(step), show = _shower(step);
    if (show == run.me) return tr('Montre l\'étoile dorée à ${run.names[touch]}', 'Point ${run.names[touch]} to the golden star');
    if (touch == run.me) return tr('Touche l\'étoile que ${run.names[show]} te montre', 'Touch the star ${run.names[show]} points at');
    return tr('${run.names[show]} montre, ${run.names[touch]} touche', '${run.names[show]} points, ${run.names[touch]} touches');
  }

  @override
  double progress(double t) => step / order.length;
  @override
  String label(double t) => '${min(step, order.length)} / ${order.length}';
}
