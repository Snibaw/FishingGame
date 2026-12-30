part of 'dive_game.dart';

/// Base des combats du volcan : un cercle, et une touche au bon moment. Pas de chrono, seulement la barre.
abstract class _ForgeFight extends _HuntFight {
  _ForgeFight(super.g, super.fish) {
    capture = 0.3;
  }

  /// Avance avec laquelle le joueur automatique vise (son temps de réaction).
  static const lead = 0.12;

  /// Éclats et secousse de la dernière touche.
  double _hot = 0, _cold = 0;

  Offset get _c => Offset(g.size.x / 2, g.size.y * 0.56);
  double get _r => min(g.size.x * 0.36, 134.0);

  /// La pince thermique élargit un peu les moments dorés.
  double get _wide => _isApex ? 0.8 : (g.stats.thermalZone / 0.24).clamp(1.0, 1.5);
  double get _pace => _isApex ? 1.22 : 1;

  void _tick(double dt) {
    _common(dt);
    g.camY = startY - g.size.y * 0.5;
    _hot = max(0, _hot - dt * 3);
    _cold = max(0, _cold - dt * 3);
  }

  void _good(double x, String text) {
    _hot = 1;
    _gain(x, text, Offset(g.size.x / 2, _c.dy - _r - 46));
    Feel.play(Sfx.pieces);
  }

  void _bad(double x, String text) {
    _cold = 1;
    errors++;
    _hurt(_isApex ? x * 1.3 : x);
    shake = 0.3;
    g._floaters.add(_Floater(text, g.size.x / 2, _c.dy + g.camY - _r - 46, const Color(0xFFFF8A80), big: true));
    Feel.heavy();
    Feel.play(Sfx.rebond, volume: 0.6);
  }

  @override
  void move(Offset p) {}

  void _glow(Canvas canvas, Offset at, double r, Color color, double a) {
    if (a <= 0.01) return;
    canvas.drawCircle(at, r, Paint()..shader = Gradient.radial(at, r, [color.withValues(alpha: a.clamp(0.0, 1.0)), color.withValues(alpha: 0)]));
  }

  void _drawForge(Canvas canvas, Image? img, Rect to) {
    if (img == null) return;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), to, Paint()..filterQuality = FilterQuality.medium);
  }

  Offset get _jolt => shake > 0 ? Offset(sin(t * 71), cos(t * 63)) * shake * 9 : Offset.zero;
}

/// Monde 3, premier palier : le marteau. Un anneau se resserre sur le métal : on frappe quand il entre dans l'or,
/// trois coups par pièce. Le crabe-volcan est régulier, le homard donne deux coups rapides et un lent,
/// la fumée de la murène cache le métal avant le dernier coup.
class _HammerFight extends _ForgeFight {
  @override
  bool get anywhere => true;
  _HammerFight(super.g, super.fish);

  int get _kind => bossRank(fish.s).clamp(0, 2);

  /// Coup de la pièce en cours (0 à 2), et avancée de l'anneau vers l'or.
  /// [_level] : cran de la pièce en cours, fixé à son premier coup.
  int _blow = 0, _level = 0;

  /// Pièces forgées depuis le début : chacune fend un peu plus l'enclume.
  int _pieces = 0;
  double _k = 0, _wait = 0.7, _swing = 0;

  static const _goldAt = 0.8;
  double get _speed => (1 + min(0.75, 0.055 * _level)) * _pace;

  /// La pièce en cours se finit : ses trois coups.
  @override
  bool get _midRound => _wait <= 0;

  /// Durée de l'anneau pour ce coup.
  double get _time => switch (_kind) { 1 => _blow < 2 ? 0.78 : 1.5, _ => 1.12 } / _speed;

  /// Demi-largeur du moment doré, en secondes.
  double get _half => 0.095 * _wide;
  double get _off => (_k - _goldAt) * _time;
  bool get _gold => _off.abs() <= _half;

  @override
  void onSecondChance() => _restart(0.8);

  void _restart(double wait) {
    _blow = 0;
    _k = 0;
    _wait = wait;
  }

  @override
  void update(double dt) {
    _tick(dt);
    _swing = max(0, _swing - dt * 5);
    if (_wait > 0) {
      _wait -= dt;
    } else {
      if (_blow == 0 && _k == 0) _level = _ramp(9);
      _leak(dt * 0.01);
      _k += dt / _time;
      if (_off > _half + g.netSlack) {
        if (g.sharedFight) {
          // La pièce garde ses coups déjà donnés.
          _k = 0;
          _wait = 0.55;
        } else {
          _bad(0.07, tr('Trop tard', 'Too late'));
          _restart(0.55);
        }
      }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    if (_wait > 0) return;
    _swing = 1;
    final gold = _off >= -_half - g.netSlack / 3 && _off <= _half + g.netSlack;
    if (!gold && g.sharedFight) {
      _bad(0.035, _off < 0 ? tr('Trop tôt', 'Too early') : tr('Trop tard', 'Too late'));
      return _restart(0.35);
    }
    if (!gold) {
      _bad(0.07, _off < 0 ? tr('Trop tôt', 'Too early') : tr('Trop tard', 'Too late'));
      return _restart(0.55);
    }
    _k = 0;
    if (++_blow < 3) return _good(0.022, tr('Bien frappé !', 'Good hit!'));
    g.flash = max(g.flash, 0.2);
    _pieces++;
    _good(0.05, tr('Pièce forgée !', 'Piece forged!'));
    _restart(0.4);
  }

  /// Fissures de l'enclume, en parts de son image, dans l'ordre où elles s'ouvrent.
  static const _cracks = [
    [(0.36, 1.0), (0.40, 0.86), (0.35, 0.74), (0.41, 0.62)],
    [(0.04, 0.16), (0.13, 0.25), (0.11, 0.36), (0.21, 0.44)],
    [(0.74, 0.90), (0.64, 0.83), (0.62, 0.70), (0.53, 0.64)],
    [(0.90, 0.10), (0.80, 0.22), (0.72, 0.18), (0.66, 0.33)],
    [(0.10, 0.88), (0.21, 0.84), (0.25, 0.72), (0.34, 0.74)],
    [(0.44, 0.02), (0.48, 0.20), (0.42, 0.33), (0.49, 0.50), (0.44, 0.62)],
    [(0.62, 0.04), (0.57, 0.19), (0.64, 0.30), (0.55, 0.46), (0.53, 0.64)],
  ];

  /// L'enclume et ses fissures : une de plus par pièce, rougeoyantes et de plus en plus larges.
  void _drawAnvil(Canvas canvas, Rect to) {
    canvas.saveLayer(to, Paint());
    _drawForge(canvas, Sprites.anvil, to);
    final f1 = Sprites.fx['fissure_lave_1'];
    final f2 = Sprites.fx['fissure_lave_2'];
    if (f1 != null && f2 != null && _pieces > 0) {
      for (var i = 0; i < min(_pieces, 3); i++) {
        final wide = i == 2 || _pieces >= 4;
        final img = wide ? f2 : f1;
        final fresh = i == _pieces - 1 ? _hot : 0.0;
        final cx = to.left + (i == 0 ? 0.44 : (i == 1 ? 0.62 : 0.50)) * to.width;
        final cy = to.top + 0.34 * to.height;
        final w = (wide ? 54.0 : 30.0) + 10.0 * fresh;
        final h = (wide ? 62.0 : 66.0) + 8.0 * fresh;
        canvas.drawImageRect(
          img,
          Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
          Paint()
            ..blendMode = BlendMode.srcATop
            ..filterQuality = FilterQuality.medium,
        );
      }
    } else {
      for (var i = 0; i < min(_pieces, _cracks.length); i++) {
        final line = Path()..addPolygon([for (final (x, y) in _cracks[i]) Offset(to.left + x * to.width, to.top + y * to.height)], false);
        final fresh = i == _pieces - 1 ? _hot : 0.0;
        final wide = 3.0 + 0.35 * _pieces;
        Paint stroke(double w, Color color) => Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round
          ..blendMode = BlendMode.srcATop
          ..color = color;
        canvas.drawPath(line, stroke(wide + 9 * fresh, const Color(0xFF1A0A06)));
        canvas.drawPath(line, stroke(wide * 0.45 + 6 * fresh, Color.lerp(const Color(0xFFFF7A1A), const Color(0xFFFFF3C4), fresh)!));
      }
    }
    canvas.restore();
  }

  @override
  Offset? ideal() => _wait <= 0 && (_off + _ForgeFight.lead).abs() < 0.03 ? _c : null;

  @override
  String get _hint => _kind == 2
      ? tr('Touche l\'anneau sur l\'or, même dans la fumée', 'Tap the ring on gold, even in the smoke')
      : tr('Touche quand l\'anneau est dans l\'or', 'Tap when the ring is in the gold');

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _c + _jolt;
    g._drawBossFish(canvas, fish.s, c - Offset(0, _r + 40), length: min(w * 0.58, 230), wobble: t * 5, variant: fish.variant, showMouth: false);
    // L'enclume.
    _drawAnvil(canvas, Rect.fromLTWH(c.dx - 92, c.dy + 27, 200, 103));
    // Le métal : rouge, puis doré au bon moment. Il s'affine à chaque coup.
    final gold = _wait <= 0 && _gold;
    final warm = _wait > 0 ? 0.2 : min(1.0, _k);
    final bar = Rect.fromCenter(center: c + Offset(0, 18 - 2.0 * _blow), width: 92 + 22.0 * _blow, height: 34 - 6.0 * _blow);
    _glow(canvas, bar.center, 100, gold ? const Color(0xFFFFD54F) : const Color(0xFFFF5722), gold ? 0.95 : 0.4);
    // Le métal : rouge sombre, de plus en plus vif, puis doré au bon moment.
    drawFx(canvas, gold ? 'barre_doree' : 'barre_rouge', bar, tint: gold ? null : Color.lerp(const Color(0xFF999999), const Color(0xFFFFFFFF), warm));
    if (_hot > 0) {
      for (var i = 0; i < 12; i++) {
        final a = -pi * (0.08 + 0.84 * i / 11), d = 40 + 110 * (1 - _hot);
        canvas.drawCircle(bar.center + Offset(cos(a) * d, sin(a) * d * 0.8), 4 * _hot, Paint()..color = const Color(0xFFFFE082));
      }
    }
    // L'anneau qui se resserre sur le cercle doré.
    const inner = 62.0;
    if (_wait <= 0) {
      canvas.drawCircle(bar.center, inner, Paint()..style = PaintingStyle.stroke..strokeWidth = 18..color = const Color(0xFFFFD54F).withValues(alpha: gold ? 0.9 : 0.32));
      final r = inner + (_goldAt - _k) * 105;
      canvas.drawCircle(bar.center, max(20, r), Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = gold ? const Color(0xFFFFFFFF) : const Color(0xFFFF7043));
    }
    // Le marteau.
    final lift = 1 - Curves.easeIn.transform(_swing);
    canvas.save();
    canvas.translate(c.dx + 104, c.dy - 2);
    canvas.rotate(0.95 * lift - 0.08);
    _drawForge(canvas, Sprites.hammer, const Rect.fromLTWH(-112, -35, 156, 70));
    canvas.restore();
    // La murène crache sa fumée avant le dernier coup.
    if (_kind == 2 && _blow == 2 && _wait <= 0) {
      final a = ((_k - 0.18) / 0.14).clamp(0.0, 1.0);
      for (var i = 0; i < 12; i++) {
        final p = bar.center + Offset(cos(i * 2.1 + t * 0.4) * 62, sin(i * 1.7 + t * 0.3) * 48);
        _glow(canvas, p, 74, const Color(0xFF4A4A50), 0.95 * a);
      }
    }
    // Les trois coups de la pièce.
    for (var i = 0; i < 3; i++) {
      final p = Offset(w / 2 + (i - 1) * 34, c.dy + 158);
      canvas.drawCircle(p, 11, Paint()..color = i < _blow ? const Color(0xFFFFD54F) : const Color(0x55140C10));
      canvas.drawCircle(p, 11, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xCCFFE0B2));
    }
    _drawBar(canvas, w);
  }
}

class _Chimney {
  double v = 0, speed = 0.3, rest = 0;

  /// Vapeur de la fermeture ou de l'explosion, et réouverture surprise de Talos.
  double puff = 0, burst = 0, reopen = 0;
}

/// Monde 3, quatrième palier : les cheminées. Elles montent en pression : on ferme chacune quand elle est dorée,
/// sans en oublier une. Celles du crabe yéti sont bien séparées, les trois têtes de Cerbère ont trois rythmes,
/// et une cheminée de Talos peut se rouvrir toute seule.
class _ChimneyFight extends _ForgeFight {
  _ChimneyFight(super.g, super.fish) {
    for (var i = 0; i < _count; i++) {
      vents.add(_Chimney()..rest = 0.7 + i * (_kind == 0 ? 1.15 : 0.55));
      _launch(vents[i], i);
    }
  }

  final List<_Chimney> vents = [];

  int get _kind => (bossRank(fish.s) - 10).clamp(0, 2);
  int get _count => _kind == 2 ? 4 : 3;
  static const _top = 0.95;
  double get _gold => _top - 0.23 * min(1.2, _wide);

  void _launch(_Chimney v, int i) {
    // Jamais deux fois la même vitesse, pour casser la routine.
    final rush = (1 + min(0.8, 0.028 * _ramp(28))) * _pace * (0.8 + 0.4 * g.fightRng.nextDouble());
    v.speed = rush *
        switch (_kind) {
          0 => 0.34,
          1 => const [0.23, 0.33, 0.46][i],
          _ => 0.26 + 0.1 * g.fightRng.nextDouble(),
        };
  }

  double get _height => min(g.size.y * 0.4, 330);
  double get _base => g.size.y * 0.87;
  Rect _rect(int i) {
    final slot = (g.size.x - 28) / _count;
    return Rect.fromLTWH(14 + slot * i + 7, _base - _height, slot - 14, _height);
  }

  @override
  void onSecondChance() {
    for (final (i, v) in vents.indexed) {
      v
        ..v = 0
        ..rest = 0.5 + 0.6 * i;
    }
  }

  @override
  void update(double dt) {
    _tick(dt);
    _leak(dt * 0.006);
    for (final (i, v) in vents.indexed) {
      v.puff = max(0, v.puff - dt * 1.6);
      v.burst = max(0, v.burst - dt * 1.8);
      if (v.rest > 0) {
        v.rest -= dt;
        // Talos : le couvercle saute, la pression repart de la moitié.
        if (v.reopen > 0 && (v.reopen -= dt) <= 0) {
          v
            ..rest = 0
            ..v = 0.42
            ..burst = 0.5;
          Feel.medium();
        }
        continue;
      }
      v.v += v.speed * dt;
      if (v.v < 1 + v.speed * g.netSlack) continue;
      v
        ..v = 0
        ..rest = 0.8
        ..burst = 1;
      _launch(v, i);
      _bad(0.12, tr('Elle explose !', 'It erupts!'));
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    if (p.dy < _base - _height - 60) return;
    for (final (i, v) in vents.indexed) {
      if (!_rect(i).inflate(7).contains(Offset(p.dx, _base - 10))) continue;
      if (v.rest > 0) return;
      if (v.v < _gold) {
        if (g.sharedFight) {
          _bad(0.025, tr('Trop tôt', 'Too early'));
          v.v = max(0, v.v - 0.08);
          return;
        }
        _bad(0.05, tr('Trop tôt', 'Too early'));
        v.v = max(0, v.v - 0.12);
        return;
      }
      v
        ..v = 0
        ..puff = 1
        ..rest = _kind == 0 ? 0.9 : 0.35 + 0.5 * g.fightRng.nextDouble();
      if (_kind == 2 && g.fightRng.nextDouble() < 0.4) {
        v
          ..rest = 1.4
          ..reopen = 0.7 + 0.4 * g.fightRng.nextDouble();
      }
      _launch(v, i);
      _good(_kind == 2 ? 0.029 : 0.037, tr('Fermée !', 'Closed!'));
      return;
    }
  }

  @override
  Offset? ideal() {
    var best = -1;
    for (final (i, v) in vents.indexed) {
      if (v.rest <= 0 && v.v + v.speed * _ForgeFight.lead > _gold + 0.03 && (best < 0 || (1 - v.v) / v.speed < (1 - vents[best].v) / vents[best].speed)) best = i;
    }
    return best < 0 ? null : _rect(best).center;
  }

  /// La roche autour de la fente : le dessin est découpé en neuf pour que sa fente tombe sur [tube].
  void _drawRock(Canvas canvas, Rect r, Rect tube, double bottom) {
    final img = Sprites.fx['cheminee'];
    if (img == null) return;
    // La fente dans le dessin, en pixels.
    final sx = [0.0, 101.0, 155.0, img.width.toDouble()], sy = [0.0, 67.0, 312.0, img.height.toDouble()];
    final dx = [r.left - 8, tube.left, tube.right, r.right + 8], dy = [tube.top - 40, tube.top, tube.bottom, bottom];
    for (var x = 0; x < 3; x++) {
      for (var y = 0; y < 3; y++) {
        drawFx(canvas, 'cheminee', Rect.fromLTRB(dx[x], dy[y], dx[x + 1] + 0.5, dy[y + 1] + 0.5),
            src: Rect.fromLTRB(sx[x], sy[y], sx[x + 1], sy[y + 1]));
      }
    }
  }

  @override
  String get _hint => _kind == 2
      ? tr('Touche les cheminées dorées. Elles peuvent se rouvrir !', 'Tap golden chimneys. They can reopen!')
      : tr('Touche chaque cheminée quand elle est dorée', 'Tap each chimney when it turns golden');

  @override
  void render(Canvas canvas, double w, double h) {
    final j = _jolt;
    g._drawBossFish(canvas, fish.s, Offset(w / 2, h * 0.32) + j, length: min(w * 0.6, 240), wobble: t * 5, variant: fish.variant, showMouth: false);
    for (final (i, v) in vents.indexed) {
      final r = _rect(i).shift(j);
      final gold = v.rest <= 0 && v.v >= _gold;
      // La cheminée de roche, et la lave dans sa fente.
      final tube = Rect.fromLTRB(r.center.dx - r.width * 0.19, r.top + 26, r.center.dx + r.width * 0.19, h - 34 + j.dy);
      _drawRock(canvas, r, tube, h + 10 + j.dy);
      canvas.drawRRect(RRect.fromRectAndRadius(tube.inflate(1), const Radius.circular(6)), Paint()..color = const Color(0xFF0E0608));
      double y(double k) => tube.bottom - tube.height * k;
      canvas.drawRect(Rect.fromLTRB(tube.left, y(_top), tube.right, y(_gold)), Paint()..color = const Color(0x44FFD54F));
      if (v.v > 0) {
        final lava = Rect.fromLTRB(tube.left + 3, y(min(1, v.v)), tube.right - 3, tube.bottom);
        if (gold) _glow(canvas, lava.topCenter, 90, const Color(0xFFFFD54F), 0.8);
        canvas.drawRRect(
            RRect.fromRectAndRadius(lava, const Radius.circular(8)),
            Paint()..shader = Gradient.linear(lava.topCenter, Offset(lava.center.dx, tube.bottom), gold ? const [Color(0xFFFFF3C4), Color(0xFFFFB300)] : const [Color(0xFFFF7043), Color(0xFF8E1B0E)]));
        for (var b = 0; b < 4; b++) {
          final k = (t * (0.4 + b * 0.13) + b * 0.27) % 1;
          canvas.drawCircle(Offset(lava.left + lava.width * (0.2 + 0.2 * b), lava.bottom - lava.height * k), 3 + b % 2 * 2, Paint()..color = const Color(0x88FFE082));
        }
      }
      for (final k in [_gold, _top]) {
        canvas.drawLine(Offset(tube.left - 4, y(k)), Offset(tube.right + 4, y(k)), Paint()..strokeWidth = 3..color = const Color(0xCCFFD54F));
      }
      // Le couvercle posé quand elle est fermée.
      if (v.rest > 0 && v.burst <= 0) {
        final shiver = v.reopen > 0 && v.reopen < 0.45 ? sin(t * 60) * 3 : 0.0;
        final width = r.width * 0.9;
        drawFx(canvas, 'couvercle', Rect.fromLTWH(r.center.dx - width / 2 + shiver, r.top + 4 - width * 0.4, width, width * 0.48));
      }
      if (v.puff > 0) {
        for (var s = 0; s < 6; s++) {
          _glow(canvas, r.topCenter + Offset((s - 2.5) * 16, -30 - 60 * (1 - v.puff)), 34, const Color(0xFFECEFF1), 0.7 * v.puff);
        }
      }
      if (v.burst > 0) {
        for (var s = 0; s < 8; s++) {
          final k = 1 - v.burst;
          _glow(canvas, r.topCenter + Offset(sin(s * 2.4) * 46 * k, -20 - (60 + 22 * s) * k), 30, const Color(0xFFFF5722), v.burst);
        }
      }
    }
    _drawBar(canvas, w);
  }
}

/// Un anneau de lave envoyé par le cœur. [ghost] : le battement piège, il s'éteint avant le cercle doré.
class _Pulse {
  _Pulse(this.time, {this.ghost = false});
  final double time;
  final bool ghost;
  double k = 0;
}

/// Monde 3, dernier palier : le cœur du volcan. Il bat et envoie des anneaux de lave : on touche quand l'anneau
/// croise le cercle doré, et le battement accélère. Les anneaux du wyrm partent par deux, le cœur de Typhon
/// saute un battement pour piéger, Surtr fait les deux puis dix battements à fond.
class _HeartFight extends _ForgeFight {
  @override
  bool get anywhere => true;
  _HeartFight(super.g, super.fish);

  int get _kind => (bossRank(fish.s) - 13).clamp(0, 2);

  final List<_Pulse> pulses = [];
  double _next = 0.8, _beat = 0;
  int _beats = 0;

  /// Battements restants du final de Surtr (-1 : pas encore commencé).
  int _finale = -1;

  static const _goldAt = 0.75;
  double get _rush => (1 + min(0.85, 0.022 * _ramp(28) / _stamina)) * _pace;

  /// Les anneaux déjà partis arrivent jusqu'au bout.
  @override
  bool get _midRound => pulses.any((p) => !p.ghost);
  double get _travel => (_finale > 0 ? 0.85 : 1.35) / _rush;
  double get _gap => (_finale > 0 ? 0.6 : (_pairs ? 1.55 : 1.15)) / _rush;
  bool get _pairs => _finale <= 0 && (_kind == 0 || (_kind == 2 && _beats % 3 == 0));
  /// Typhon et Surtr : un moment doré plus large.
  double get _half => (_kind == 0 ? 0.09 : 0.125) * _wide;
  /// Épaisseur de l'anneau doré : la marge réelle, pour les deux derniers.
  double get _goldWidth => _kind == 0 ? 20 : (2 * _half * (_r - 26) / (_goldAt * _travel)).clamp(30.0, 46.0);
  double _off(_Pulse p) => (p.k - _goldAt) * p.time;

  @override
  void onSecondChance() {
    pulses.clear();
    _next = 0.9;
  }

  @override
  void update(double dt) {
    _tick(dt);
    _beat = max(0, _beat - dt * 4);
    _leak(dt * 0.008);
    _next -= dt;
    if (_kind == 2 && _finale < 0 && capture > 0.72) {
      _finale = 10;
      _next = 1.1;
      pulses.clear();
      Feel.heavy();
      g._showBanner(tr('Dix battements à fond !', 'Ten beats, full blast!'), 1.4, const Color(0xFFFF5252));
    }
    if (_next <= 0 && capture < 1) {
      _beats++;
      _beat = 1;
      Feel.light();
      final trap = _kind != 0 && _finale <= 0 && _beats > 3 && g.fightRng.nextDouble() < 0.28;
      pulses.add(_Pulse(_travel, ghost: trap));
      if (!trap && _pairs) pulses.add(_Pulse(_travel)..k = -max(0.25, 0.3 / _rush) / _travel);
      _next = _gap;
      if (_finale > 0) _finale--;
    }
    for (var i = pulses.length - 1; i >= 0; i--) {
      final p = pulses[i];
      p.k += dt / p.time;
      if (p.ghost) {
        if (p.k > 0.62) pulses.removeAt(i);
      } else if (_off(p) > _half + g.netSlack) {
        pulses.removeAt(i);
        if (!g.sharedFight) _bad(0.07, tr('Trop tard', 'Too late'));
      }
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    final live = pulses.where((q) => !q.ghost && _off(q) >= -_half && _off(q) <= _half + g.netSlack).firstOrNull;
    if (live == null && g.sharedFight) return _bad(0.03, pulses.any((q) => q.ghost) ? tr('Piégé !', 'Tricked!') : tr('Raté !', 'Missed!'));
    if (live == null) return _bad(0.06, pulses.any((q) => q.ghost) ? tr('Piégé !', 'Tricked!') : tr('Raté !', 'Missed!'));
    pulses.remove(live);
    _good(0.034, tr('Parfait !', 'Perfect!'));
  }

  @override
  Offset? ideal() => pulses.any((p) => !p.ghost && (_off(p) + _ForgeFight.lead).abs() < 0.025) ? _c : null;

  @override
  String get _hint => _kind == 0
      ? tr('Touche chaque anneau sur l\'or. Ils vont par deux !', 'Tap each ring on gold. They come in pairs!')
      : tr('Touche l\'anneau doré, sauf s\'il s\'éteint avant', 'Tap the gold ring, unless it fades first');

  @override
  void render(Canvas canvas, double w, double h) {
    final c = _c + _jolt;
    final lit = pulses.any((p) => !p.ghost && _off(p).abs() <= _half);
    _glow(canvas, c, _r * 1.5, const Color(0xFFFF3D00), 0.35 + 0.3 * _beat);
    canvas.drawCircle(c, _r, Paint()..style = PaintingStyle.stroke..strokeWidth = _goldWidth..color = const Color(0xFFFFD54F).withValues(alpha: lit || _hot > 0.3 ? 0.95 : 0.34));
    // Surtr est tout en longueur : on le montre plus grand.
    g._drawBossFish(canvas, fish.s, c, length: _kind == 2 ? _r * 2.3 : min(_r * 1.55, 200), wobble: t * 5, variant: fish.variant, showMouth: false);
    for (final p in pulses) {
      if (p.k <= 0) continue;
      final r = 26 + (_r - 26) * p.k / _goldAt;
      final a = p.ghost ? (1 - p.k / 0.62).clamp(0.0, 1.0) : 1.0;
      canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 14..color = const Color(0xFFFF3D00).withValues(alpha: 0.35 * a));
      canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 6..color = const Color(0xFFFFAB40).withValues(alpha: a));
    }
    // Le cœur, qui bat sous la peau du boss.
    final s = 24 * (1 + 0.45 * _beat);
    _glow(canvas, c, s * 2.4, const Color(0xFFFF6D00), 0.9);
    drawFxAt(canvas, 'coeur', c, s * 2.1);
    if (_finale > 0) g._text(canvas, '$_finale', Offset(w / 2, c.dy + _r + 28), size: 30, outline: true, center: true, color: const Color(0xFFFFD54F));
    _drawBar(canvas, w);
  }
}
