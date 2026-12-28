part of 'stages.dart';

/// Les défis qui se jouent du doigt : l'hameçon est là où l'on touche, donc chacun voit où les autres tapent et
/// tranchent. Les orques, la découpe, la rafale, le fil d'étoiles et le grand moulinet.

abstract class _FingerStage extends CoopStage {
  _FingerStage(super.run);

  @override
  bool get direct => true;

  /// Pas de joueur automatique pour ces défis (voir test/coop_table.dart).
  @override
  double cost(Offset p, double t, double away) => 0;
}

void _label(Canvas canvas, Map<int, TextPainter> cache, int n, Offset at, {double size = 22}) {
  final text = cache[n] ??= TextPainter(
    text: TextSpan(text: '$n', style: TextStyle(color: const Color(0xFF12283A), fontSize: size, fontWeight: FontWeight.w900)),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
}

/// Distance d'un point à un trait du doigt.
double _toStroke(Offset p, Offset a, Offset b) {
  final ab = b - a, len = ab.distanceSquared;
  if (len < 0.01) return (p - a).distance;
  final k = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len).clamp(0.0, 1.0);
  return (p - (a + ab * k)).distance;
}

// --- Les orques jumelles ---

const _tempo = 3.2, _lead = 1.3, _tapR = 36.0, _orcaGoal = 10;

/// Un temps : un cercle par joueur, et un cercle fêlé qui ne veut rien dire. Ils ne bougent pas pendant qu'on touche.
class _Beat {
  _Beat(this.k, this.spots, this.close, this.decoy);
  final int k, decoy;

  /// Places des cercles (un par joueur, puis le leurre) et moment où l'anneau les rejoint.
  final List<Offset> spots;
  final List<double> close;
  double get start => 1 + k * _tempo;
}

class OrcaStage extends _FingerStage {
  OrcaStage(super.run) {
    final d = CoopDice(run.seed);
    for (var k = 0; 1 + k * _tempo < run.level.seconds; k++) {
      final places = [for (var y = 0; y < 3; y++) for (var x = 0; x < 2; x++) Offset(105 + x * 190.0, 240 + y * 150.0)];
      final spots = <Offset>[], close = <double>[];
      for (var i = 0; i <= run.players; i++) {
        spots.add(places.removeAt(d.upTo(places.length)) + Offset(d.between(-28, 28), d.between(-30, 30)));
        close.add(1 + k * _tempo + _lead + d.between(0, 0.9));
      }
      _beats.add(_Beat(k, spots, close, d.upTo(run.players)));
    }
  }
  final List<_Beat> _beats = [];
  late final Species orca = _s('boss_orque');

  /// La fenêtre se resserre au fil des réussites.
  double get _window => 0.3 - 0.1 * progress(0).clamp(0.0, 1.0);

  int _tried = -1;

  _Beat? _live(double t) => _beats.where((b) => t >= b.start && t < b.start + _tempo).firstOrNull;
  bool _won(_Beat b) => [for (var i = 0; i < run.players; i++) run.takes.containsKey('q${b.k}.$i')].every((v) => v);
  int get _done => _beats.where(_won).length;
  @override
  int? tally(int i) => took(i, 'q');

  @override
  int get mistakes => _beats.where((b) => b.start + _tempo <= _now && !_won(b)).length;
  double _now = 0;

  @override
  void down(double t) {
    final b = _live(t);
    if (b == null) return;
    var best = -1;
    var far = _tapR;
    for (final (i, s) in b.spots.indexed) {
      final d = (run.hook - s).distance;
      if (d < far) {
        far = d;
        best = i;
      }
    }
    if (best < 0) return;
    if (best != run.me) return run.hit('rond');
    // Un seul essai par temps : tapoter sans arrêt ne sert à rien.
    if (_tried == b.k) return;
    _tried = b.k;
    final off = (t - b.close[run.me]).abs();
    if (off > 0.12) run.fault(StarRule.perfect);
    if (off <= _window) run.take('q${b.k}.${run.me}');
  }

  @override
  void tick(double t) {
    _now = t;
    // Déjà posé sur son rond quand l'anneau l'atteint : ça compte aussi, mais pas pour l'étoile de précision.
    final b = _live(t);
    if (b != null) {
      final id = 'q${b.k}.${run.me}', late = t - b.close[run.me];
      if (!run.gone(id) && late >= 0 && late <= _window && (run.hook - b.spots[run.me]).distance < _tapR) {
        run.fault(StarRule.perfect);
        run.take(id);
      }
    }
    if (_done >= _orcaGoal) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  void draw(Canvas canvas, double t) {
    final b = _live(t) ?? _beats.first;
    final turn = ((t - b.start) / _tempo).clamp(0.0, 1.0);
    for (final side in const [1.0, -1.0]) {
      final x = coopW / 2 - side * (150 - 40 * sin(turn * pi));
      drawFish(canvas, orca, Offset(x, 380 - side * 190 + sin(t * 1.4) * 14), length: 190, dir: side, wobble: t * 4, showMouth: false);
    }
    if (t < b.start) return;
    for (final (i, s) in b.spots.indexed) {
      final decoy = i == run.players, color = coopColors[decoy ? b.decoy : i];
      final taken = !decoy && run.takes.containsKey('q${b.k}.$i');
      final left = b.close[i] - t;
      if (left < -_window) continue;
      _ring(canvas, s, _tapR - 8, color, width: 4, fill: taken ? 0.85 : 0.3);
      if (!taken) _ring(canvas, s, _tapR - 8 + 55 * max(0, left) / _lead, const Color(0xE6FFFFFF), width: 3);
      if (decoy) {
        canvas.drawPath(
            Path()
              ..moveTo(s.dx - 6, s.dy - 26)
              ..lineTo(s.dx + 5, s.dy - 8)
              ..lineTo(s.dx - 7, s.dy + 4)
              ..lineTo(s.dx + 4, s.dy + 26),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = const Color(0xFF1A0C10));
      }
    }
  }

  @override
  String? hint(double t) => tr('Sois sur ton cercle quand l\'anneau le rejoint', 'Be on your circle when the ring meets it');
  @override
  double progress(double t) => _done / _orcaGoal;
  @override
  String label(double t) => '${min(_done, _orcaGoal)} / $_orcaGoal';
}

// --- La découpe ---

/// Un poisson (ou un oursin) lancé d'en bas, qui monte puis retombe.
class _Toss {
  _Toss(this.id, this.kind, this.from, this.x, this.vx, this.apex, this.size, this.gravity);
  final String id;

  /// Rang de l'espèce ; -1 pour un oursin.
  final int kind;
  final double from, x, vx, apex, size, gravity;
  double get _v0 => sqrt(2 * gravity * (coopH + 40 - apex));
  double get until => from + 2 * _v0 / gravity;
  bool seen(double t) => t >= from && t <= until;
  Offset at(double t) {
    final s = t - from;
    return Offset(x + vx * s, coopH + 40 - _v0 * s + gravity * s * s / 2);
  }
}

class SliceStage extends _FingerStage {
  SliceStage(super.run) {
    final d = CoopDice(run.seed);
    final fast = run.level.speed, flow = (0.5 + 0.55 * run.players) * fast;
    var from = 1.0;
    for (var k = 0; from < run.level.seconds - 1; k++) {
      final urchin = k > 2 && d.next() < (run.level.world == 3 ? 0.3 : 0.22);
      final x = d.between(50, coopW - 50);
      _tosses.add(_Toss(urchin ? 'o$k' : 'f$k', urchin ? -1 : d.upTo(4), from, x, (coopW / 2 - x) * d.between(0.05, 0.3), d.between(150, 430), d.between(58, 74), 420 * fast * fast));
      from += d.between(0.6, 1.4) / flow;
    }
  }
  final List<_Toss> _tosses = [];
  late final List<Species> _kinds = _shoal(run.level.world);

  int get goal => 30 * run.players;
  @override
  int fishTaken(int i) => _by(i);
  Iterable<MapEntry<String, (int, double)>> get _cuts => run.takes.entries.where((e) => e.key.startsWith('f'));
  int _by(int i) => _cuts.where((e) => e.value.$1 == i).length;

  /// Mon coup en cours : poissons tranchés d'un même trait.
  int _stroke = 0, _combos = 0;
  double _cutAt = -9;

  @override
  void slide(Offset from, Offset to, double t) {
    if ((to - from).distance < 2) return;
    if (t - _cutAt > 0.35) _stroke = 0;
    for (final f in _tosses) {
      if (!f.seen(t) || run.gone(f.id)) continue;
      final d = _toStroke(f.at(t), from, to);
      if (f.kind < 0) {
        if (d < 20) return run.hit('oursin');
      } else if (d < f.size * 0.4) {
        run.take(f.id);
        _cutAt = t;
        if (++_stroke == 3) run.take('m${run.me}.${_combos++}');
      }
    }
  }

  @override
  void up(double t) => _stroke = 0;

  int _escaped(double t) => _tosses.where((f) => f.kind >= 0 && f.until < t && !run.takes.containsKey(f.id)).length;

  @override
  bool earned(CoopStar s, double t) =>
      super.earned(s, t) &&
      switch (s.rule) {
        StarRule.escaped => _escaped(t) <= s.n,
        StarRule.combo => run.takes.keys.where((k) => k.startsWith('m')).length >= s.n,
        _ => true,
      };

  @override
  bool audible(String id) => id.startsWith('f');

  @override
  void tick(double t) {
    if (_cuts.length >= goal) return run.won();
    if (t > run.level.seconds) {
      final by = [for (var i = 0; i < run.players; i++) _by(i)];
      run.blame(by.indexOf(by.reduce(min)), 'temps');
    }
  }

  /// Les derniers passages de chaque hameçon, pour dessiner le coup de lame.
  late final List<List<Offset>> _blades = [for (var i = 0; i < run.players; i++) <Offset>[]];

  @override
  void draw(Canvas canvas, double t) {
    for (final f in _tosses) {
      final cut = run.takes[f.id];
      if (cut != null) {
        // Les deux moitiés s'écartent et tombent.
        final s = t - cut.$2;
        if (s > 0.8) continue;
        final at = f.at(cut.$2);
        for (final side in const [-1.0, 1.0]) {
          canvas.save();
          canvas.translate(at.dx + side * 60 * s, at.dy - 40 * s + 420 * s * s);
          canvas.rotate(side * s * 3);
          canvas.clipRect(Rect.fromLTRB(side < 0 ? -f.size : 0, -f.size, side < 0 ? 0 : f.size, f.size));
          drawFish(canvas, _kinds[f.kind], Offset.zero, length: f.size, showMouth: false);
          canvas.restore();
        }
        canvas.drawCircle(
            at,
            14 + 30 * s,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5 * (1 - s / 0.8)
              ..color = coopColors[cut.$1].withValues(alpha: 1 - s / 0.8));
        continue;
      }
      if (!f.seen(t) || run.gone(f.id)) continue;
      if (f.kind < 0) {
        drawUrchin(canvas, f.at(t), t);
      } else {
        drawFish(canvas, _kinds[f.kind], f.at(t), length: f.size, dir: f.vx >= 0 ? 1 : -1, wobble: t * 7 + f.x, showMouth: false);
      }
    }
    for (final (i, blade) in _blades.indexed) {
      blade.add(run.hooks[i]);
      if (blade.length > 7) blade.removeAt(0);
      for (var k = 1; k < blade.length; k++) {
        if ((blade[k] - blade[k - 1]).distance > 120) continue;
        canvas.drawLine(
            blade[k - 1],
            blade[k],
            Paint()
              ..strokeCap = StrokeCap.round
              ..strokeWidth = k * 1.4
              ..color = Color.lerp(coopColors[i], const Color(0xFFFFFFFF), 0.6)!.withValues(alpha: k / blade.length));
      }
    }
  }

  @override
  (int, int)? share(int i) => (_by(i), 0);
  @override
  double progress(double t) => _cuts.length / goal;
  @override
  String label(double t) => '${min(goal, _cuts.length)} / $goal';
}

// --- La rafale ---

const _salvoEvery = 9.0, _salvoLife = 5.6, _salvoGoal = 6, _dot = 27.0;

/// Un rond : à qui, quel numéro, où, et quand il surgit (depuis le début de sa salve).
class _Dot {
  _Dot(this.who, this.n, this.at, this.born);
  final int who, n;
  final Offset at;
  final double born;
}

class BurstStage extends _FingerStage {
  BurstStage(super.run) {
    final d = CoopDice(run.seed);
    final each = const [0, 0, 5, 4, 3][run.players];
    for (var s = 0; 1 + s * _salvoEvery < run.level.seconds; s++) {
      final places = [for (var y = 0; y < 6; y++) for (var x = 0; x < 4; x++) Offset(65 + x * 90.0, 215 + y * 82.0)];
      _salvos.add([
        for (var p = 0; p < run.players; p++)
          for (var n = 1; n <= each; n++) _Dot(p, n, places.removeAt(d.upTo(places.length)) + Offset(d.between(-12, 12), d.between(-10, 10)), d.between(0, 1.2)),
      ]);
    }
  }
  final List<List<_Dot>> _salvos = [];
  final Map<int, TextPainter> _digits = {};

  double _start(int s) => 1 + s * _salvoEvery;
  int? _live(double t) {
    final s = ((t - 1) / _salvoEvery).floor();
    return t >= 1 && s < _salvos.length && t - _start(s) < _salvoLife ? s : null;
  }

  bool _won(int s) => [for (var i = 0; i < _salvos[s].length; i++) run.takes.containsKey('o$s.$i')].every((v) => v);
  int get _done => [for (var s = 0; s < _salvos.length; s++) if (_won(s)) s].length;
  double _now = 0;
  @override
  int? tally(int i) => took(i, 'o');

  @override
  int get mistakes => [for (var s = 0; s < _salvos.length; s++) if (_start(s) + _salvoLife <= _now && !_won(s)) s].length;

  @override
  void down(double t) {
    final s = _live(t);
    if (s == null) return;
    int? best;
    var far = _dot + 9;
    for (final (i, dot) in _salvos[s].indexed) {
      if (t - _start(s) < dot.born || run.gone('o$s.$i')) continue;
      final d = (run.hook - dot.at).distance;
      if (d < far) {
        far = d;
        best = i;
      }
    }
    if (best == null) return;
    final dot = _salvos[s][best];
    var next = 1;
    for (final (i, o) in _salvos[s].indexed) {
      if (o.who == run.me && run.gone('o$s.$i')) next++;
    }
    if (dot.who != run.me || dot.n != next) return run.hit('rond');
    run.take('o$s.$best');
  }

  @override
  void tick(double t) {
    _now = t;
    if (_done >= _salvoGoal) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  void draw(Canvas canvas, double t) {
    final s = _live(t);
    if (s == null) return;
    final age = t - _start(s);
    for (final (i, dot) in _salvos[s].indexed) {
      if (age < dot.born || run.takes.containsKey('o$s.$i')) continue;
      // Il rétrécit jusqu'à la fin de la salve.
      final r = _dot * (1 - 0.35 * age / _salvoLife);
      canvas.drawCircle(dot.at, r, Paint()..color = coopColors[dot.who]);
      _ring(canvas, dot.at, r, const Color(0xFFFFFFFF), width: 2.5);
      _label(canvas, _digits, dot.n, dot.at);
    }
  }

  @override
  String? hint(double t) => _live(t) == null ? tr('Prêts…', 'Get ready…') : tr('Tes ronds, dans l\'ordre !', 'Your circles, in order!');
  @override
  double progress(double t) => _done / _salvoGoal;
  @override
  String label(double t) => '${min(_done, _salvoGoal)} / $_salvoGoal';
}

// --- Le fil d'étoiles ---

const _skies = 3, _starHit = 24.0;

class ThreadStage extends _FingerStage {
  ThreadStage(super.run) {
    final d = CoopDice(run.seed);
    final each = const [0, 0, 6, 5, 4][run.players];
    for (var r = 0; r < _skies; r++) {
      final places = [for (var y = 0; y < 6; y++) for (var x = 0; x < 4; x++) Offset(58 + x * 95.0, 200 + y * 88.0)];
      _rounds.add([
        for (var p = 0; p < run.players; p++)
          for (var n = 1; n <= each; n++) (p, n, places.removeAt(d.upTo(places.length)) + Offset(d.between(-18, 18), d.between(-16, 16))),
      ]);
    }
    for (var i = 0; i < 3; i++) {
      _meteors.add((d.between(0, coopW), 260.0 + i * 160, (i.isEven ? 1 : -1) * d.between(46, 70)));
    }
  }
  final List<List<(int, int, Offset)>> _rounds = [];
  final List<(double, double, double)> _meteors = [];
  final Map<int, TextPainter> _digits = {};

  bool _lit(int r, int i) => run.takes.containsKey('w$r.$i');
  int get round {
    var r = 0;
    while (r < _skies - 1 && [for (var i = 0; i < _rounds[r].length; i++) _lit(r, i)].every((v) => v)) {
      r++;
    }
    return r;
  }

  Offset _meteor((double, double, double) m, double t) => Offset((m.$1 + m.$3 * t) % (coopW + 120) - 60, m.$2);

  /// Vrai quand mon trait part de ma dernière étoile (ou avant la première).
  bool _armed = false;
  bool _down = false;

  /// Mes étoiles déjà allumées dans ce ciel, demandes en route comprises.
  int _mine(int r) => [for (final (i, s) in _rounds[r].indexed) if (s.$1 == run.me && run.gone('w$r.$i')) i].length;

  @override
  int? tally(int i) => took(i, 'w');

  @override
  void down(double t) {
    _down = true;
    final r = round, n = _mine(r);
    final last = _rounds[r].where((s) => s.$1 == run.me && s.$2 == n).firstOrNull;
    _armed = last == null || (run.hook - last.$3).distance < 48;
    // La première étoile s'allume dès qu'on pose le doigt dessus.
    for (final (i, s) in _rounds[r].indexed) {
      if (s.$1 == run.me && s.$2 == 1 && n == 0 && (run.hook - s.$3).distance < _starHit) run.take('w$r.$i');
    }
  }

  @override
  void slide(Offset from, Offset to, double t) {
    if (!_armed) return;
    final r = round;
    for (final (i, s) in _rounds[r].indexed) {
      if (_lit(r, i) || run.gone('w$r.$i') || _toStroke(s.$3, from, to) >= _starHit - (s.$1 == run.me ? 0 : 6)) continue;
      if (s.$1 != run.me || s.$2 != _mine(r) + 1) return run.hit('etoile');
      run.take('w$r.$i');
    }
  }

  @override
  void up(double t) {
    _down = false;
    final r = round, n = _mine(r), all = _rounds[r].where((s) => s.$1 == run.me).length;
    if (n > 0 && n < all) run.fault(StarRule.unbroken);
  }

  @override
  void tick(double t) {
    if (_down && t > 1 && _meteors.any((m) => (_meteor(m, t) - run.hook).distance < 17 + _touch)) return run.hit('meteore');
    if (run.takes.length >= _rounds.fold(0, (a, r) => a + r.length)) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  void draw(Canvas canvas, double t) {
    final r = round;
    for (var p = 0; p < run.players; p++) {
      final mine = [
        for (final (i, s) in _rounds[r].indexed)
          if (s.$1 == p && _lit(r, i)) s
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      for (var k = 1; k < mine.length; k++) {
        canvas.drawLine(mine[k - 1].$3, mine[k].$3, Paint()
          ..strokeWidth = 4
          ..color = coopColors[p]);
      }
    }
    for (final (i, s) in _rounds[r].indexed) {
      final lit = _lit(r, i), at = s.$3;
      final star = Path();
      for (var k = 0; k < 10; k++) {
        final a = -pi / 2 + k * pi / 5, q = k.isEven ? 25.0 : 12.0;
        final v = at + Offset(cos(a) * q, sin(a) * q);
        k == 0 ? star.moveTo(v.dx, v.dy) : star.lineTo(v.dx, v.dy);
      }
      canvas.drawPath(star..close(), Paint()..color = coopColors[s.$1].withValues(alpha: lit ? 0.45 : 1));
      if (!lit) _label(canvas, _digits, s.$2, at, size: 14);
    }
    for (final m in _meteors) {
      drawMeteor(canvas, _meteor(m, t), 18, 0, t + m.$2, art: 'magma_pics');
    }
  }

  @override
  String? hint(double t) => tr('Relie tes étoiles : 1, 2, 3…', 'Join your stars: 1, 2, 3…');
  @override
  double progress(double t) => run.takes.length / _rounds.fold(0, (a, r) => a + r.length);
  @override
  String label(double t) => tr('Ciel ${round + 1} / $_skies', 'Sky ${round + 1} / $_skies');
}

// --- Le grand moulinet ---

const _reel = Offset(coopW / 2, 450);
const _reelR = 125.0, _warning = 0.9, _rage = 1.4;

class ReelStage extends _FingerStage {
  ReelStage(super.run) {
    final d = CoopDice(run.seed);
    var at = 4.0;
    while (at < run.level.seconds) {
      at += d.between(2.6, 5.5);
      _rages.add(at);
      at += _warning + _rage;
    }
  }

  /// Début des avertissements : [_warning] secondes d'orange, puis [_rage] de rouge.
  final List<double> _rages = [];
  late final Species beast = _s('boss_calmar_quasar');

  int get goal => 65 * run.players;
  int _by(int i) => run.takes.entries.where((e) => e.value.$1 == i).length;

  bool _orange(double t) => _rages.any((r) => t >= r && t < r + _warning);
  bool _red(double t) => _rages.any((r) => t >= r + _warning && t < r + _warning + _rage);

  double _turned = 0, _moved = 0;
  int _seq = 0;

  @override
  void down(double t) => _moved = 0;

  @override
  void slide(Offset from, Offset to, double t) {
    if (_red(t)) {
      // Un frémissement ne compte pas.
      _moved += (to - from).distance;
      if (_moved > 14) run.hit('moulin');
      return;
    }
    _moved = 0;
    if ((from - _reel).distance < 28 || (to - _reel).distance < 28) return;
    _turned += _turn(atan2(from.dy - _reel.dy, from.dx - _reel.dx), atan2(to.dy - _reel.dy, to.dx - _reel.dx));
    if (_turned >= 2 * pi) {
      _turned -= 2 * pi;
      run.take('t${run.me}.${_seq++}');
    } else if (_turned <= -pi) {
      _turned = 0;
      run.fault(StarRule.forward);
    }
  }

  @override
  void tick(double t) {
    if (run.takes.length >= goal) return run.won();
    if (t > run.level.seconds) {
      final by = [for (var i = 0; i < run.players; i++) _by(i)];
      run.blame(by.indexOf(by.reduce(min)), 'temps');
    }
  }

  @override
  bool audible(String id) => false;

  @override
  void draw(Canvas canvas, double t) {
    final red = _red(t), orange = _orange(t);
    final shake = red ? sin(t * 55) * 7 : 0.0;
    final boss = Offset(coopW / 2 + shake, 160 + 60 * progress(t).clamp(0.0, 1.0));
    canvas.drawLine(_reel, boss, Paint()
      ..strokeWidth = 3
      ..color = const Color(0xCCFFFFFF));
    drawFish(canvas, beast, boss, length: 210, wobble: t * (red ? 18 : 5), showMouth: false);
    final color = red ? const Color(0xFFFF2E2E) : (orange ? const Color(0xFFFF9D2E) : const Color(0xFF7CE38B));
    _ring(canvas, _reel, _reelR, color, width: 9, fill: red ? 0.35 : 0.12);
    _ring(canvas, _reel, 24, color, width: 5, fill: 0.5);
    // Les flèches donnent le sens : celui des aiguilles d'une montre.
    for (var i = 0; i < 3; i++) {
      final a = i * 2 * pi / 3 + (red ? 0 : t * 2);
      final at = _reel + Offset(cos(a), sin(a)) * _reelR, along = a + pi / 2;
      canvas.drawPath(
          Path()
            ..moveTo(at.dx + cos(along) * 17, at.dy + sin(along) * 17)
            ..lineTo(at.dx + cos(along + 2.4) * 15, at.dy + sin(along + 2.4) * 15)
            ..lineTo(at.dx + cos(along - 2.4) * 15, at.dy + sin(along - 2.4) * 15)
            ..close(),
          Paint()..color = const Color(0xFFFFFFFF));
    }
  }

  @override
  String? hint(double t) => _red(t)
      ? tr('NE BOUGE PLUS !', 'FREEZE!')
      : (_orange(t) ? tr('Attention…', 'Careful…') : tr('Mouline en tournant le doigt !', 'Circle your finger to reel!'));
  @override
  (int, int)? share(int i) => (_by(i), 0);
  @override
  double progress(double t) => run.takes.length / goal;
  @override
  String label(double t) => '${(progress(t).clamp(0.0, 1.0) * 100).round()} %';
}
