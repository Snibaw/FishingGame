part of 'stages.dart';

/// Les boss qui n'existent qu'en coop : le Nautile-Forteresse, le Ver de forge et le Dévoreur d'étoiles.

double _turn(double from, double to) {
  final d = (to - from) % (2 * pi);
  return d > pi ? d - 2 * pi : d;
}

// --- Le Nautile-Forteresse ---

const _lair = Offset(coopW / 2, 390);
const _shellR = 58.0, _weakAt = 94.0, _weakR = 26.0;

/// Son jet traverse tout le terrain : s'éloigner ne protège pas, il faut sortir de l'axe.
const _jetReach = 850.0, _jetHalf = 0.42, _jetSnap = 0.25;

/// Il avance vers sa cible et tire dès qu'elle est à [_fireAt], ou après [_chaseMax] s si elle lui échappe.
const _fireAt = 230.0, _stopAt = 170.0, _chaseMin = 0.6, _chaseMax = 2.8;

/// Un tir : annoncé par le téléphone de la cible, donc le même chez tous (heure, place du boss, direction).
class _Shot {
  _Shot(this.n, this.at, this.from, this.dir);
  final int n;
  final double at, dir;
  final Offset from;
}

class NautilusStage extends CoopStage {
  NautilusStage(super.run) {
    run.score = () => hits;
  }

  late final Species beast = _s('boss_orthocone');
  late final Species shell = _s('ammonite_geante');

  /// Les coups portés au point faible ; les autres prises ne sont que les annonces des tirs.
  Iterable<double> get _strikes => run.takes.entries.where((e) => e.key.startsWith('h')).map((e) => e.value.$2);
  int get hits => run.kept + _strikes.length;
  int get need => 8 + 2 * run.players;

  /// Le préavis du tir raccourcit avec la barre, relevée au début du tir : il ne change pas en route.
  double _warn(_Shot shot) => 1.15 - 0.35 * min(1.0, (run.kept + _strikes.where((at) => at < shot.at).length) / need);

  /// Celui qu'il poursuit : il change tous les deux coups.
  int get lure => (hits ~/ 2) % run.players;

  Offset _pos = _lair;
  double _face = pi / 2;
  double _last = 0;
  _Shot? _shot;

  /// Depuis quand il poursuit, et l'annonce envoyée qui n'est pas encore revenue.
  double _chase = 0;
  double? _sent;

  /// Le tir le plus récent ; à rang égal, le premier annoncé.
  _Shot? _latest() {
    _Shot? best;
    for (final e in run.takes.entries) {
      if (!e.key.startsWith('b')) continue;
      final v = [for (final part in e.key.substring(1).split('.')) int.tryParse(part)];
      if (v.length != 4 || v.contains(null)) continue;
      final n = v[0]!;
      if (best != null && (n < best.n || (n == best.n && e.value.$2 >= best.at))) continue;
      best = _Shot(n, e.value.$2, Offset(v[1]!.toDouble(), v[2]!.toDouble()), v[3]! * pi / 180);
    }
    return best;
  }

  double _angle(Offset from, Offset to) => atan2(to.dy - from.dy, to.dx - from.dx);
  Offset get weak => _pos - Offset(cos(_face), sin(_face)) * _weakAt;
  double get _openAt => _strikes.fold(0.0, max) + 2.2;

  /// Secondes depuis le début du tir en cours ; négatif : pas de tir.
  double _firing(double t) {
    final shot = _shot;
    if (shot == null) return -1;
    final s = t - shot.at;
    return s >= 0 && s < _warn(shot) + _jetSnap ? s : -1;
  }

  bool _inJet(Offset p, _Shot shot) => (p - shot.from).distance < _jetReach && _turn(shot.dir, _angle(shot.from, p)).abs() < _jetHalf;

  @override
  int? tally(int i) => took(i, 'h');

  @override
  void tick(double t) {
    final dt = (t - _last).clamp(0.0, 0.1);
    _last = t;
    final latest = _latest();
    if (latest != null && latest.n != _shot?.n) {
      _shot = latest;
      _sent = null;
      _pos = latest.from;
      _face = latest.dir;
      _chase = latest.at + _warn(latest) + _jetSnap;
    }
    final s = _firing(t);
    if (s >= 0) {
      if (s >= _warn(_shot!) && _inJet(run.hook, _shot!)) return run.hit('machoire');
    } else {
      final target = run.hooks[lure];
      // Une annonce perdue : on recommence.
      if (_sent != null && t - _sent! > 1.5) _sent = null;
      if (_sent == null) {
        // Il se tourne vers sa cible et lui fonce dessus, sans sortir du terrain ni se coller à elle.
        final speed = 2.0 + 0.8 * min(1.0, hits / need);
        _face += _turn(_face, _angle(_pos, target)).clamp(-speed * dt, speed * dt);
        final far = (target - _pos).distance;
        if (far > _stopAt) {
          final step = min((80 + 50 * min(1.0, hits / need)) * dt, far - _stopAt);
          final to = _pos + (target - _pos) / far * step;
          _pos = Offset(to.dx.clamp(110, coopW - 110), to.dy.clamp(170, coopH - 110));
        }
        final chased = t - _chase;
        if (run.me == lure && t > 1.5 && chased >= _chaseMin && (far <= _fireAt || chased >= _chaseMax)) {
          _sent = t;
          final deg = (_angle(_pos, target) * 180 / pi).round();
          run.take('b${(_shot?.n ?? 0) + 1}.${_pos.dx.round()}.${_pos.dy.round()}.$deg');
        }
      }
    }
    if (t > 1 && (run.hook - _pos).distance < _shellR + _touch) return run.hit('boss');
    if (run.me != lure && t >= _openAt && (run.hook - weak).distance < _weakR + _touch) run.take('h$hits');
    if (hits >= need) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  bool audible(String id) => !id.startsWith('b');

  @override
  double cost(Offset p, double t, double away) {
    var c = 0.0;
    for (var k = 1; k <= 8; k++) {
      final at = Offset.lerp(run.hook, p, k / 8)!;
      if ((at - _pos).distance < _shellR + 22) c += 4;
    }
    if (_firing(t) >= 0 && _inJet(p, _shot!)) c += 6;
    if (run.me == lure) return c + ((p - _pos).distance - 200).abs() / 200;
    return c + _pull(p, weak + Offset((run.me - 1.5) * 8, 0));
  }

  @override
  void draw(Canvas canvas, double t) {
    final s = _firing(t);
    var snap = false;
    if (s >= 0) {
      final shot = _shot!, warn = _warn(shot), k = (s / warn).clamp(0.0, 1.0);
      snap = s >= warn;
      canvas.drawArc(Rect.fromCircle(center: shot.from, radius: _jetReach), shot.dir - _jetHalf, 2 * _jetHalf, true,
          Paint()..color = const Color(0xFFFF2E2E).withValues(alpha: snap ? 0.55 : 0.14 + 0.3 * k));
      // Le jet qui part : des vagues qui filent jusqu'au bout.
      if (snap) {
        final front = _shellR + (s - warn) / _jetSnap * 700;
        for (var i = 0; i < 3; i++) {
          final r = front - i * 70;
          if (r < _shellR) continue;
          canvas.drawArc(
              Rect.fromCircle(center: shot.from, radius: r),
              shot.dir - _jetHalf,
              2 * _jetHalf,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 14 - 3.0 * i
                ..color = const Color(0xFFBDF4FF).withValues(alpha: 0.95 - 0.25 * i));
        }
      }
    }
    // La tête d'abord, sous la coquille.
    canvas.save();
    canvas.translate(_pos.dx, _pos.dy);
    canvas.rotate(_face);
    if (cos(_face) < 0) canvas.scale(1, -1);
    drawFish(canvas, beast, Offset(36 + (snap ? 40 : 0), 4), length: 140, wobble: t * 6, showMouth: false);
    canvas.restore();
    _ring(canvas, _pos, _shellR + 8, const Color(0xFFFFE0B0), width: 4, fill: 0.14);
    drawFish(canvas, shell, _pos, length: 134, dir: cos(_face) >= 0 ? 1 : -1, wobble: t, showMouth: false);
    // Le point faible, dans son dos.
    final open = t >= _openAt;
    canvas.drawCircle(weak, _weakR, Paint()..color = const Color(0xFFFF4FA0).withValues(alpha: open ? 0.75 + 0.2 * sin(t * 6) : 0.18));
    _ring(canvas, weak, _weakR, open ? Colors0.white : const Color(0x88FFFFFF), width: 3);
    final i = lure;
    _ring(canvas, run.hooks[i], 34 + sin(t * 7) * 3, const Color(0xFFFF3B3B), width: 3);
  }

  @override
  String? hint(double t) => lure == run.me ? tr('Il te poursuit : esquive son jet', 'It\'s after you: dodge its jet') : tr('Frappe dans son dos', 'Strike its back');
  @override
  double progress(double t) => hits / need;
  @override
  String label(double t) => '${min(hits, need)} / $need';
}

/// Sans dépendre de Flutter.
abstract final class Colors0 {
  static const white = Color(0xFFFFFFFF);
}

// --- Le Ver de forge ---

const _wormRounds = 3, _wormGap = 0.56, _ringR = 18.0, _headR = 32.0, _wormGrace = 1.6;

class WormStage extends CoopStage {
  WormStage(super.run) {
    final d = CoopDice(run.seed);
    for (var round = 0; round < _wormRounds; round++) {
      // Un anneau : sa couleur (le joueur) et son numéro. Mélangés tout le long du corps.
      final body = [for (var p = 0; p < run.players; p++) for (var n = 1; n <= each; n++) (p, n)];
      for (var i = body.length - 1; i > 0; i--) {
        final j = d.upTo(i + 1);
        final x = body[i];
        body[i] = body[j];
        body[j] = x;
      }
      _bodies.add(body);
    }
    _phase = d.between(0, 30);
    run.score = () => _filled;
  }

  /// Anneaux brisés, ceux gardés de l'essai précédent compris.
  int get _filled => run.kept + run.takes.length;
  final List<List<(int, int)>> _bodies = [];
  late final double _phase;

  int get each => const [0, 0, 5, 4, 3][run.players];

  @override
  int? tally(int i) => took(i, 'r');

  @override
  bool earned(CoopStar s, double t) {
    if (!super.earned(s, t)) return false;
    if (s.rule != StarRule.turns) return true;
    final order = run.takes.values.toList()..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (var i = 1; i < order.length; i++) order[i].$1 != order[i - 1].$1].every((v) => v);
  }
  int get _size => each * run.players;
  int get round => min(_wormRounds - 1, _filled ~/ _size);

  /// Début de la manche : la dernière prise de la précédente.
  double get _from => round == 0 ? 0 : run.takes.entries.where((e) => e.key.startsWith('r${round - 1}.')).fold(0.0, (a, e) => max(a, e.value.$2));

  /// Place sur son chemin, [back] unités derrière la tête.
  Offset _at(double t, double back) {
    final speed = run.level.speed * (1.15 + 0.24 * round);
    final s = _phase + (t - _from) * speed - back;
    return Offset(coopW / 2 + 145 * sin(0.62 * s) + 18 * sin(1.7 * s), 400 + 215 * sin(0.41 * s + 1.2));
  }

  Offset _segment(double t, int i) => _at(t, (i + 1) * _wormGap);
  bool _done(int i) {
    if (run.takes.containsKey('r$round.$i')) return true;
    // Ceux gardés : les plus petits numéros d'abord, pour que chacun reprenne dans l'ordre.
    final (who, n) = _bodies[round][i];
    return round * _size + (n - 1) * run.players + who < run.kept;
  }

  /// Mon prochain anneau : le plus petit numéro de ma couleur.
  int _next(int player) => [for (var n = 0; n < _size; n++) if (_bodies[round][n].$1 == player && _done(n)) n].length + 1;

  @override
  void tick(double t) {
    if (_filled >= _size * _wormRounds) return run.won();
    if (t > run.level.seconds) return run.blame(null, '');
    if (t - _from < _wormGrace) return;
    if ((run.hook - _at(t, 0)).distance < _headR + _touch) return run.hit('boss');
    for (var i = 0; i < _size; i++) {
      final (who, n) = _bodies[round][i];
      if (_done(i) || (run.hook - _segment(t, i)).distance >= _ringR + _touch) continue;
      // Toucher l'anneau d'un autre fait perdre, comme un mauvais numéro.
      if (who != run.me) {
        if (run.gone('r$round.$i')) continue;
        return run.hit('anneau');
      }
      if (n == _next(run.me)) {
        run.take('r$round.$i');
      } else if (!run.gone('r$round.${_bodies[round].indexWhere((b) => b.$1 == run.me && b.$2 == n - 1)}')) {
        // Celui que je viens de demander compte déjà.
        return run.hit('anneau');
      }
    }
  }

  @override
  double cost(Offset p, double t, double away) {
    var c = 0.0;
    final next = _next(run.me);
    int? target;
    for (var i = 0; i < _size; i++) {
      final (who, n) = _bodies[round][i];
      if (who == run.me && n == next && !_done(i)) target = i;
    }
    for (var s = 0.0; s <= 0.45; s += 0.09) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      if ((at - _at(t + s, 0)).distance < _headR + 22) c += 6;
      for (var i = 0; i < _size; i++) {
        final (who, n) = _bodies[round][i];
        if ((who != run.me || n > next) && !_done(i) && (at - _segment(t + s, i)).distance < _ringR + 14) c += 2;
      }
    }
    return c + (target == null || t - _from < _wormGrace ? _pull(p, Offset(coopW * (run.me + 0.5) / run.players, 120)) : _pull(p, _segment(t + away, target)));
  }

  @override
  void draw(Canvas canvas, double t) {
    final here = max(t, 0.0);
    final grace = here - _from < _wormGrace;
    for (var i = _size - 1; i >= 0; i--) {
      final at = _segment(here, i), done = _done(i);
      final (who, n) = _bodies[round][i];
      canvas.drawCircle(at, _ringR + 3, Paint()..color = const Color(0xFF3A201C));
      canvas.drawCircle(at, _ringR, Paint()..color = done ? const Color(0xFF6B6260) : coopColors[who].withValues(alpha: grace ? 0.55 : 1));
      if (done) continue;
      final text = _digit(n);
      text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
    }
    final head = _at(here, 0), ahead = _at(here + 0.05, 0) - head;
    canvas.drawCircle(head, _headR + 4, Paint()..color = const Color(0xFF3A201C));
    canvas.drawCircle(head, _headR, Paint()..color = const Color(0xFFE2571E));
    final dir = atan2(ahead.dy, ahead.dx);
    for (final side in const [-1.0, 1.0]) {
      final eye = head + Offset(cos(dir + side * 0.6), sin(dir + side * 0.6)) * 16;
      canvas.drawCircle(eye, 7, Paint()..color = const Color(0xFFFFE9A8));
      canvas.drawCircle(eye, 3, Paint()..color = const Color(0xFF200A06));
    }
    canvas.drawCircle(head + Offset(cos(dir), sin(dir)) * 24, 8, Paint()..color = const Color(0xFF200A06));
  }

  static final Map<int, TextPainter> _digits = {};
  static TextPainter _digit(int n) => _digits[n] ??= TextPainter(
        text: TextSpan(text: '$n', style: const TextStyle(color: Color(0xFF2A1208), fontSize: 20, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  String? hint(double t) => _next(run.me) > each ? tr('Aide les autres en restant à l\'abri', 'Stay safe while the others finish') : tr('Ton anneau : le ${_next(run.me)}', 'Your ring: number ${_next(run.me)}');
  @override
  double progress(double t) => _filled / (_size * _wormRounds);
  @override
  String label(double t) => tr('Manche ${round + 1} / $_wormRounds', 'Round ${round + 1} / $_wormRounds');
}

// --- Le Dévoreur d'étoiles ---

/// Il avale un joueur : les autres tiennent les mâchoires, l'avalé frappe le cœur.
class _Meal {
  _Meal(this.n, this.from, this.to);
  final int n;
  final double from, to;
}

const _jawR = 28.0, _heartR = 27.0, _swallow = 9.0, _ready = 1.7, _beat = 1.2;

class EaterStage extends CoopStage with _Charges {
  EaterStage(super.run) {
    run.score = () => hits;
    final d = CoopDice(run.seed);
    for (var i = 0; i < 40; i++) {
      _acid.add((d.between(30, coopW - 30), d.next()));
    }
    _cycle(1);
  }

  /// Trois charges puis un repas. Les charges suivent la barre : plus il est blessé, plus elles sont nombreuses et
  /// soudaines. La série suivante se construit quand le repas est fini, avec les mêmes prises chez tous.
  void _cycle(double at) {
    final c = _meals.length, d = CoopDice(run.seed + 101 * c), hard = min(1.0, hits / need);
    for (var i = 0; i < 3; i++) {
      final n = waves.length, vertical = (n + c).isEven;
      final lines = 5 + (3 * min(1.0, hard * 2)).round();
      final w = _Wave(n, at, _Charges.warning(1.05, min(1, hard * 1.3)), vertical, _Charges.crossing(d, vertical, lines, run.players));
      waves.add(w);
      at = w.end + 0.45;
    }
    _meals.add(_Meal(c, at + _ready, at + _ready + _swallow));
  }

  @override
  int? tally(int i) => took(i, 'k');

  @override
  // ignore: library_private_types_in_public_api
  final List<_Wave> waves = [];
  final List<_Meal> _meals = [];

  /// Bulles d'acide : place et décalage.
  final List<(double, double)> _acid = [];
  @override
  final Species beast = _s('boss_requin_eclipse');
  late final Species maw = _s('boss_baleine_galactique');

  int get hits => run.kept + run.takes.keys.where((k) => k.startsWith('k')).length;
  int get need => 14 + run.players;

  @override
  bool earned(CoopStar s, double t) =>
      super.earned(s, t) &&
      (s.rule != StarRule.meal ||
          _meals.where((m) => m.to <= t).every((m) => run.takes.entries.where((e) => e.key.startsWith('k') && e.value.$2 >= m.from && e.value.$2 <= m.to).length >= s.n));
  double get _lastHit => run.takes.entries.where((e) => e.key.startsWith('k')).fold(-9.0, (a, e) => max(a, e.value.$2));

  _Meal? _meal(double t) => _meals.where((m) => t >= m.from - _ready && t < m.to).firstOrNull;
  int _victim(_Meal m) => m.n % run.players;

  /// Une prise de gueule par joueur resté dehors.
  List<Offset> _jaws(_Meal m, double t) {
    final n = run.players - 1;
    return [for (var i = 0; i < n; i++) Offset(coopW * (i + 0.5) / n + sin(t * 0.9 + i * 2) * 34, 215 + cos(t * 0.7 + i) * 26)];
  }

  bool _held(_Meal m, double t) => _jaws(m, t).every((j) => [for (var i = 0; i < run.players; i++) if (i != _victim(m)) run.hooks[i]].any((h) => (h - j).distance < _jawR));

  Offset _heart(double t) => Offset(coopW / 2 + sin(t * 0.8) * 125, 565 + sin(t * 1.9) * 45);

  Iterable<Offset> _bubbles(double t) sync* {
    for (var i = 0; i < 5; i++) {
      final (x, shift) = _acid[(i + t ~/ 6) % _acid.length];
      final k = (t / 3.8 + shift + i * 0.2) % 1;
      yield Offset(x + sin(t * 2 + i) * 14, coopH + 30 - k * 340);
    }
  }

  @override
  void tick(double t) {
    while (_meals.last.to + 0.8 <= t && _meals.last.to < run.level.seconds) {
      _cycle(_meals.last.to + 1.4);
    }
    if (charge(t)) return run.hit('ligne');
    final m = _meal(t);
    if (m != null && t >= m.from && run.me == _victim(m)) {
      // Une seconde pour se dégager en arrivant dans le ventre.
      if (t >= m.from + 1 && _bubbles(t).any((b) => (b - run.hook).distance < 15 + _touch)) return run.hit('acide');
      if (_held(m, t) && t - _lastHit >= _beat && (run.hook - _heart(t)).distance < _heartR + _touch) run.take('k$hits');
    }
    if (hits >= need) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  double cost(Offset p, double t, double away) {
    final m = _meal(t);
    if (m == null) return chargeCost(p, t, away) + (p - Offset(coopW * (run.me + 0.5) / run.players, 400)).distance / 2000;
    final victim = _victim(m);
    if (run.me != victim) {
      final i = [for (var k = 0; k < run.players; k++) if (k != victim) k].indexOf(run.me);
      return chargeCost(p, t, away) + _pull(p, _jaws(m, t + away)[i]);
    }
    var c = chargeCost(p, t, away);
    for (var s = 0.04; s <= 0.6; s += 0.05) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      if (_bubbles(t + s).any((b) => (b - at).distance < 30)) c += 6 - 5 * s;
    }
    return c + _pull(p, _heart(t + away));
  }

  @override
  void draw(Canvas canvas, double t) {
    drawCharges(canvas, t);
    final m = _meal(t);
    if (m == null) return;
    final inside = t >= m.from, open = _held(m, t), victim = _victim(m);
    final k = ((t - m.from + _ready) / _ready).clamp(0.0, 1.0);
    // Le ventre, et la gueule au-dessus.
    canvas.drawRect(const Rect.fromLTWH(-200, 330, coopW + 400, coopH), Paint()..color = const Color(0xFF5A1340).withValues(alpha: 0.6 * k));
    canvas.save();
    canvas.translate(coopW / 2, 300 - 210 * k);
    drawFish(canvas, maw, Offset.zero, length: 250, wobble: t * 3, showMouth: false);
    canvas.restore();
    final gap = open ? 62.0 : 20.0;
    for (final (y, sign) in [(330.0 - gap, 1.0), (330.0 + gap, -1.0)]) {
      final teeth = Path()..moveTo(-20, y - sign * 16);
      for (var x = -20.0; x < coopW + 20; x += 36) {
        teeth
          ..lineTo(x + 18, y + sign * 18)
          ..lineTo(x + 36, y - sign * 16);
      }
      canvas.drawPath(teeth, Paint()..color = const Color(0xFFEDE3FF).withValues(alpha: 0.85 * k));
    }
    for (final j in _jaws(m, t)) {
      final held = [for (var i = 0; i < run.players; i++) if (i != victim) run.hooks[i]].any((h) => (h - j).distance < _jawR);
      _ring(canvas, j, _jawR, held ? const Color(0xFF7CE38B) : Colors0.white, width: held ? 5 : 3, fill: held ? 0.3 : 0.1);
    }
    if (!inside) return;
    final heart = _heart(t), ready = open && t - _lastHit >= _beat;
    final r = _heartR * (1 + 0.08 * sin(t * 9));
    canvas.drawPath(
        Path()
          ..moveTo(heart.dx, heart.dy + r)
          ..cubicTo(heart.dx - r * 1.7, heart.dy - r * 0.2, heart.dx - r * 0.6, heart.dy - r * 1.4, heart.dx, heart.dy - r * 0.35)
          ..cubicTo(heart.dx + r * 0.6, heart.dy - r * 1.4, heart.dx + r * 1.7, heart.dy - r * 0.2, heart.dx, heart.dy + r),
        Paint()..color = const Color(0xFFFF3D6E).withValues(alpha: ready ? 1 : 0.35));
    for (final b in _bubbles(t)) {
      _ring(canvas, b, 15, const Color(0xFFB6FF5A), width: 2.5, fill: 0.45);
    }
  }

  @override
  String? hint(double t) {
    final m = _meal(t);
    if (m == null) return tr('Évitez les charges', 'Dodge the charges');
    return _victim(m) == run.me ? tr('Tu es avalé : frappe le cœur !', 'You\'re swallowed: strike the heart!') : tr('Tiens sa gueule ouverte !', 'Hold its jaws open!');
  }

  @override
  double progress(double t) => hits / need;
  @override
  String label(double t) => '${min(hits, need)} / $need';
}
