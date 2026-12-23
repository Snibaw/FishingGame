part of 'dive_game.dart';

// Le boss errant : le requin squelette. Trois phases, toutes au trait :
// ses os à trancher, son squelette qu'il faut empêcher de se refermer, puis son crâne à fendre le long des fêlures.

/// Un os qui vole (ou un oursin, à ne pas toucher), de [from] vers [to] en [dur] secondes.
class _Bone {
  _Bone(this.from, this.to, this.dur, this.delay, {this.lift = 0, this.urchin = false, this.spin = 0});
  final Offset from, to;
  final double dur, delay, lift, spin;
  final bool urchin;
  double age = 0;
  bool done = false;

  bool get born => age >= delay;
  double get k => ((age - delay) / dur).clamp(0.0, 1.0);
  Offset get pos => Offset.lerp(from, to, k)! - Offset(0, lift * 4 * k * (1 - k));
}

/// Le trait d'un doigt : ses derniers points et leur heure.
class _Slash {
  final List<(Offset, double)> trail = [];
  bool down = false;

  /// Ce trait a déjà traversé une fêlure : il faut lever le doigt pour recommencer.
  bool spent = false;
}

class _SkeletonFight extends _HuntFight {
  _SkeletonFight(super.g, super.fish) {
    capture = 0.2;
  }

  int _stage = 1;
  bool _busy = false;

  /// Seconde moitié de la première phase : plus vite, et des oursins parmi les os.
  bool _hard = false;

  /// Avancée de son va-et-vient, plus rapide quand il s'énerve.
  double _sway = 0;
  double _wait = 0.8;
  final List<_Bone> _bones = [];

  /// Un trait par joueur : à plusieurs, les doigts ne se mélangent pas.
  final Map<String, _Slash> _slashes = {};
  _Slash get _mine => _slashes.putIfAbsent(g.fightWho, _Slash.new);

  // Le crâne : la fêlure en cours, son angle, le temps restant et ce qu'il reste à fendre.
  Offset _crackAt = Offset.zero;
  double _crack = 0, _crackT = 0, _crackDur = 1.6;
  int _cracks = 0;

  @override
  bool get _midRound => _busy;
  @override
  bool get _keepsCatches => true;
  @override
  int get _currentPhase => _stage;
  @override
  int get _totalPhases => 3;

  @override
  void onSecondChance() {
    _bones.clear();
    _cracks = 0;
    _busy = false;
    _wait = 0.8;
  }

  @override
  void update(double dt) {
    _common(dt);
    final real = dt;
    _sway += real * (_hard && _stage == 1 ? 2.2 : 0.7);
    for (final s in _slashes.values) {
      s.trail.removeWhere((p) => t - p.$2 > 0.22);
    }
    g.camY = startY - g.size.y * 0.36;
    g.hookY = startY;
    if (!_busy) {
      _wait -= real;
      if (_wait <= 0 && capture < 1) _startRound();
    } else if (_stage == 3) {
      _crackT += real;
      if (_crackT >= _crackDur + g.netSlack * 2) _crackMissed();
    } else {
      for (final b in _bones) {
        if (b.done) continue;
        b.age += real;
        if (b.born && b.k >= 1) {
          b.done = true;
          // Un os manqué ne coûte rien à plusieurs.
          if (!b.urchin && !g.sharedFight) {
            errors++;
            _hurt(_stage == 1 ? 0.0225 : 0.045);
            shake = 0.3;
            if (_stage == 2) {
              g._floaters.add(_Floater(tr('Il se répare !', 'It\'s mending!'), b.to.dx, b.to.dy + g.camY, const Color(0xFFFF5252)));
            }
            Feel.medium();
          }
        }
      }
      if (_bones.every((b) => b.done)) _endRound();
    }
    _checkEnd();
  }

  void _startRound() {
    if (_stage == 1 && capture >= 0.44) {
      _stage = 2;
      _triggerPhaseAnim(2);
    } else if (_stage == 2 && capture >= 0.7) {
      _stage = 3;
      _triggerPhaseAnim(3);
    }
    if (_stage == 1 && !_hard && capture >= 0.32) {
      _hard = true;
      g._showBanner(tr('Il s\'énerve : attention aux oursins !', 'It\'s angry: watch out for urchins!'), 2, const Color(0xFFFF8A65));
      Feel.heavy();
    }
    _busy = true;
    _bones.clear();
    final w = g.size.x, h = g.size.y, r = g.fightRng;
    if (_stage == 1) {
      // Les os jaillissent d'en bas et retombent. Quand il s'énerve : plus nombreux, plus vifs, avec des oursins.
      final urchins = _hard ? (capture >= 0.38 ? 2 : 1) : 0;
      final n = (_hard ? 4 : 3) + urchins;
      final order = List.generate(n, (i) => i < urchins)..shuffle(r);
      for (var i = 0; i < n; i++) {
        final x = w * (0.15 + 0.7 * r.nextDouble());
        final end = (x + (r.nextDouble() - 0.5) * w * 0.5).clamp(30.0, w - 30);
        _bones.add(_Bone(Offset(x, h + 30), Offset(end, h + 30), _hard ? 1.75 : 2.3, i * (_hard ? 0.22 : 0.3),
            lift: h * (0.45 + 0.2 * r.nextDouble()), urchin: order[i], spin: (r.nextDouble() - 0.5) * 8));
      }
    } else if (_stage == 2) {
      // Ses os reviennent des bords pour se rassembler.
      final n = 4 + _ramp(2);
      for (var i = 0; i < n; i++) {
        final side = r.nextInt(3);
        final from = switch (side) {
          0 => Offset(-30, h * (0.4 + 0.5 * r.nextDouble())),
          1 => Offset(w + 30, h * (0.4 + 0.5 * r.nextDouble())),
          _ => Offset(w * (0.1 + 0.8 * r.nextDouble()), h + 30),
        };
        _bones.add(_Bone(from, Offset(w / 2 + (r.nextDouble() - 0.5) * 80, h * 0.3), 2.5 - 0.7 * _pressure, i * 0.4, spin: (r.nextDouble() - 0.5) * 6));
      }
    } else {
      _cracks = 3;
      _nextCrack();
    }
    Feel.light();
  }

  void _endRound() {
    _busy = false;
    _bones.clear();
    _wait = 0.55;
  }

  void _nextCrack() {
    final w = g.size.x, h = g.size.y, r = g.fightRng;
    _crackAt = Offset(w * (0.32 + 0.36 * r.nextDouble()), h * (0.46 + 0.16 * r.nextDouble()));
    _crack = r.nextDouble() * pi;
    _crackT = 0;
    _crackDur = 1.8 - 0.6 * _pressure;
    for (final s in _slashes.values) {
      s.spent = s.down;
    }
  }

  void _crackDone() {
    _cracks--;
    if (_cracks <= 0) {
      _endRound();
    } else {
      _nextCrack();
    }
  }

  void _crackMissed() {
    errors++;
    _hurt(0.12);
    shake = 0.5;
    g.flash = max(g.flash, 0.3);
    g._floaters.add(_Floater(tr('Il mord !', 'It bites!'), _crackAt.dx, _crackAt.dy + g.camY, const Color(0xFFFF5252), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond);
    _crackDone();
  }

  /// Distance du point [p] au segment [a]–[b].
  static double _toSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len = ab.distanceSquared;
    final k = len == 0 ? 0.0 : (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len).clamp(0.0, 1.0);
    return (p - (a + ab * k)).distance;
  }

  void _cut(_Slash s, Offset a, Offset b) {
    if (!_busy) return;
    if (_stage < 3) {
      for (final bone in _bones) {
        if (bone.done || !bone.born) continue;
        // À plusieurs, l'os se tranche aussi là où l'invité le voyait il y a un instant ; l'oursin, lui, au plus juste.
        var near = _toSegment(bone.pos, a, b) <= 30;
        if (!near && g.sharedFight && !bone.urchin) {
          final k = ((bone.age - bone.delay - g.netSlack) / bone.dur).clamp(0.0, 1.0);
          near = _toSegment(Offset.lerp(bone.from, bone.to, k)! - Offset(0, bone.lift * 4 * k * (1 - k)), a, b) <= 40;
        }
        if (!near) continue;
        bone.done = true;
        if (bone.urchin) {
          errors++;
          _struck(g.fightWho);
          _hurt(0.06);
          shake = 0.5;
          g.flash = max(g.flash, 0.3);
          g._floaters.add(_Floater(tr('Un oursin !', 'An urchin!'), bone.pos.dx, bone.pos.dy + g.camY, const Color(0xFFFF5252), big: true));
          Feel.heavy();
          Feel.play(Sfx.rebond);
        } else {
          // La première phase dure deux fois plus : chaque os y pèse moitié moins, et encore un peu moins quand il s'énerve.
          _gain(_stage == 2 ? 0.018 : (_hard ? 0.007 : 0.009), tr('Crac !', 'Crack!'), bone.pos);
          Feel.play(Sfx.esquive);
        }
      }
      return;
    }
    if (s.spent || s.trail.isEmpty) return;
    final from = s.trail.first.$1;
    final d = b - from;
    if (d.distance < 90 || _toSegment(_crackAt, from, b) > 40) return;
    s.spent = true;
    // Écart entre le trait et la fêlure, quel que soit le sens du trait.
    var gap = (atan2(d.dy, d.dx) - _crack) % pi;
    if (gap > pi / 2) gap = pi - gap;
    if (gap < (g.sharedFight ? 0.6 : 0.45)) {
      _gain(0.034, tr('Fendu !', 'Split!'), _crackAt - const Offset(0, 40));
      shake = 0.3;
      Feel.heavy();
      Feel.play(Sfx.ferre);
      _crackDone();
    } else if (!g.sharedFight) {
      g._floaters.add(_Floater(tr('De travers !', 'Wrong way!'), _crackAt.dx, _crackAt.dy + g.camY - 40, const Color(0xFFFFAB91)));
      Feel.light();
    }
  }

  @override
  void down(Offset p) {
    _mine
      ..down = true
      ..spent = false
      ..trail.clear()
      ..trail.add((p, t));
  }

  @override
  void move(Offset p) {
    final s = _mine;
    if (!s.down) return down(p);
    final last = s.trail.isEmpty ? p : s.trail.last.$1;
    s.trail.add((p, t));
    _cut(s, last, p);
  }

  @override
  void up() => _slashes.remove(g.fightWho);

  @override
  Offset? ideal() {
    if (!_busy) return null;
    if (_stage == 3) {
      return _crackAt + Offset(cos(_crack), sin(_crack)) * (sin(t * 9) > 0 ? 90 : -90);
    }
    for (final b in _bones) {
      if (!b.done && !b.urchin && b.born && b.pos.dy < g.size.y - 10 && b.pos.dx > 10 && b.pos.dx < g.size.x - 10) return b.pos;
    }
    return null;
  }

  @override
  void render(Canvas canvas, double w, double h) {
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0x66020A14));
    final jitter = shake > 0 && !Feel.calmEffects ? sin(t * 60) * 6 * shake : 0.0;
    if (_stage < 3 || !_busy) {
      g._drawBossFish(canvas, fish.s, Offset(w / 2 + sin(_sway) * w * (_hard && _stage == 1 ? 0.16 : 0.08) + jitter, h * 0.3 + sin(t * 1.3) * 8),
          length: min(w * 0.95, 390), wobble: t * 3, showMouth: false);
    } else {
      _drawSkull(canvas, w, h, jitter);
    }
    for (final b in _bones) {
      if (b.done || !b.born) continue;
      if (b.urchin) {
        _drawUrchin(canvas, b.pos);
      } else {
        _drawBone(canvas, b.pos, b.spin * b.age);
      }
    }
    for (final slash in _slashes.values) {
      final trail = slash.trail;
      for (var i = 1; i < trail.length; i++) {
        canvas.drawLine(
            trail[i - 1].$1,
            trail[i].$1,
            Paint()
              ..color = const Color(0xDDFFFFFF)
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 2 + 6 * i / trail.length);
      }
    }
    _drawBar(
        canvas,
        w,
        switch (_stage) {
          1 => _hard ? tr('Tranche ses os. Pas les oursins !', 'Slash its bones. Not the urchins!') : tr('Tranche ses os d\'un trait !', 'Slash its bones!'),
          2 => tr('Il se recompose : brise les os avant qu\'ils le rejoignent !', 'It\'s rebuilding: break the bones before they reach it!'),
          _ => tr('Fends le crâne d\'un trait, le long de la fêlure !', 'Split the skull with one stroke, along the crack!'),
        });
  }

  /// La tête seule, qui fonce vers l'écran, et la fêlure à suivre.
  void _drawSkull(Canvas canvas, double w, double h, double jitter) {
    final k = (_crackT / _crackDur).clamp(0.0, 1.0);
    final img = Sprites.fish[skeletonId];
    if (img != null) {
      final src = Rect.fromLTRB(img.width * 0.67, 0, img.width.toDouble(), img.height.toDouble());
      final width = w * (0.62 + 0.55 * k);
      final dst = Rect.fromCenter(center: _crackAt + Offset(jitter, 0), width: width, height: width * src.height / src.width);
      canvas.drawImageRect(img, src, dst, Paint()..filterQuality = FilterQuality.medium);
    }
    final along = Offset(cos(_crack), sin(_crack));
    final side = Offset(-along.dy, along.dx);
    final path = Path();
    for (var i = 0; i <= 8; i++) {
      final p = _crackAt + along * (-80 + 20.0 * i) + side * (i.isEven ? 0 : (i % 4 == 1 ? 7.0 : -7.0));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    Paint line(Color c, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = c;
    canvas.drawPath(path, line(const Color(0xFF10202E), 11));
    canvas.drawPath(path, line(const Color(0xFF80F3FF), 4));
    // La mâchoire se referme : quand le cercle touche la fêlure, il mord.
    canvas.drawCircle(_crackAt, 92 + 110 * (1 - k), line(const Color(0xCCFFFFFF), 3));
  }

  void _drawBone(Canvas canvas, Offset at, double angle) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    for (final (color, grow) in const [(Color(0xFF3A2E24), 3.0), (Color(0xFFEDE3C8), 0.0)]) {
      final paint = Paint()..color = color;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 40 + grow * 2, height: 11 + grow * 2), const Radius.circular(8)), paint);
      for (final x in const [-20.0, 20.0]) {
        for (final y in const [-6.0, 6.0]) {
          canvas.drawCircle(Offset(x, y), 8 + grow, paint);
        }
      }
    }
    canvas.restore();
  }

  void _drawUrchin(Canvas canvas, Offset at) {
    final spike = Paint()
      ..color = const Color(0xFF241238)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    // Un liseré clair : sombre sur sombre, il ne se voyait pas.
    final edge = Paint()
      ..color = const Color(0xFFD1B3FF)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    for (final paint in [edge, spike]) {
      for (var i = 0; i < 12; i++) {
        final a = i * pi / 6 + t;
        canvas.drawLine(at, at + Offset(cos(a), sin(a)) * 27, paint);
      }
    }
    canvas.drawCircle(at, 16, Paint()..color = const Color(0xFFD1B3FF));
    canvas.drawCircle(at, 14, Paint()..color = const Color(0xFF3B1F5C));
  }
}
