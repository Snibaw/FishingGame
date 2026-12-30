part of 'dive_game.dart';

// Monde 4 englouti, les trois derniers boss : des rochers à renvoyer (Cetus), un casse-briques contre son corps
// (Hydrus) et un duel de tir en quatre actes (Ouroboros). Tout se joue à un pouce, sur des repères d'écran.

/// Base des trois : l'hameçon de la plongée reste hors de l'écran, chacun dessine le sien.
abstract class _FinalFight extends _HuntFight {
  _FinalFight(super.g, super.fish);

  void _tick(double dt) {
    _common(dt);
    g.camY = startY + 200;
  }

  /// Une faute : comptée pour l'étoile, avec son mot à l'écran.
  void _oops(String text) {
    errors++;
    _struck(g.fightWho);
    shake = 0.35;
    Feel.heavy();
    Feel.play(Sfx.rebond);
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.42, const Color(0xFFFF8A80), big: true));
  }

  void _disc(Canvas canvas, Offset p, double r, Color color) => canvas.drawCircle(p, r, Paint()..color = color);

  void _ring(Canvas canvas, Offset p, double r, Color color, double width) => canvas.drawCircle(
      p,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color);
}

/// Un rocher craché par Cetus, ou une mine à ne pas toucher.
class _Rock {
  _Rock(this.p, this.v, this.r, this.mine);
  Offset p, v;
  final double r;
  final bool mine;
  bool thrown = false, done = false;
  double spin = 0;
}

/// Cetus : il crache des rochers, on les attrape et on les renvoie d'un coup de pouce dans sa gueule ouverte.
/// Au deuxième tiers de la barre, des mines se mêlent aux rochers ; au dernier, tout s'accélère.
class _RockFight extends _FinalFight {
  _RockFight(super.g, super.fish) {
    capture = 0.2;
  }

  final List<_Rock> _rocks = [];

  /// Par joueur : le rocher tenu et les derniers points de son doigt, pour mesurer le coup de pouce.
  final Map<String, _Rock> _held = {};
  final Map<String, List<(Offset, double)>> _trail = {};
  double _mouthPhase = 0, _spawn = 0.45;
  double _swimX = 0, _swimY = 0;
  int _stage = 1;

  @override
  int get _currentPhase => _stage;
  @override
  int get _totalPhases => 3;

  double get _prog => ((capture - 0.2) / 0.8).clamp(0.0, 1.0);
  double get _openShare => (_stage == 1 ? 0.62 : (_stage == 2 ? 0.56 : 0.50)) - (_isApex ? 0.04 : 0.0);
  bool get _open => _mouthPhase < _openShare;
  double get _mouthRate => (1.0 / 3.0) * (1.0 + 0.25 * _prog + (_isApex ? 0.22 : 0.0));
  double get _openLeft => _open ? (_openShare - _mouthPhase) / _mouthRate : 0;
  double get _bossLen => min(g.size.x * 0.62, 260);
  double get _freqX => 0.62 + 0.24 * _stage + 0.25 * _prog;
  double get _freqY => 1.7 + 0.35 * _prog;

  Offset _bossAt([double ahead = 0]) {
    return Offset(
      g.size.x * 0.4 + sin(_swimX + ahead * _freqX) * g.size.x * 0.19,
      g.size.y * 0.27 + sin(_swimY + ahead * _freqY) * 14,
    );
  }

  Offset _mouthAt([double ahead = 0]) => _bossAt(ahead) + fishMouthOffset(fish.s, _bossLen);

  @override
  void onSecondChance() {
    _rocks.clear();
    _held.clear();
    _spawn = 0.65;
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = _isApex ? dt * (1.25 + 0.22 * _prog) : dt * (1.0 + 0.16 * _prog);
    _swimX += step * _freqX;
    _swimY += step * _freqY;
    _mouthPhase = (_mouthPhase + step * _mouthRate) % 1.0;
    _spawn -= step;
    final looseRocks = _rocks.where((o) => !o.thrown && !o.mine).length;
    final loose = _rocks.where((o) => !o.thrown).length;
    final maxLoose = 2 + _stage + (_isApex ? 1 : 0);
    if (_spawn <= 0 && loose < maxLoose && capture < 1) {
      final r = g.fightRng;
      // Jamais uniquement des mines à l'écran : il reste toujours un rocher à prendre.
      final mineChance = _stage == 2 ? 0.32 : (_stage >= 3 ? 0.38 : 0.0);
      final mine = _stage > 1 && looseRocks > 0 && r.nextDouble() < mineChance;
      final vx = (r.nextDouble() - 0.5) * (165 + 32 * _stage);
      final vy = g.size.y * (0.09 + 0.018 * _stage + 0.03 * _prog) * (_isApex ? 1.12 : 1.0);
      _rocks.add(_Rock(_mouthAt(), Offset(vx, vy), mine ? 21 : 22 + r.nextDouble() * 6, mine));
      _spawn = (1.22 - 0.15 * _stage - 0.12 * _prog).clamp(0.55, 1.10);
    }
    final mouth = _mouthAt();
    final mouthHit = _isApex ? 38.0 : 42.0;
    for (final o in _rocks) {
      if (_held.containsValue(o)) continue;
      o.p += o.v * step;
      o.spin += step * (o.thrown ? 6.5 : 2.3);
      if (!o.thrown) {
        if (o.p.dx < 30 && o.v.dx < 0 || o.p.dx > g.size.x - 30 && o.v.dx > 0) o.v = Offset(-o.v.dx, o.v.dy);
        if (o.p.dy > g.size.y - 30) {
          o.done = true;
          if (!o.mine && !g.sharedFight) {
            _oops(tr('Sur toi !', 'On you!'));
            _hurt(_isApex ? 0.11 : 0.08);
          }
        }
      } else if (_open && (o.p - mouth).distance < mouthHit + o.r * 0.6) {
        o.done = true;
        g.flash = max(g.flash, 0.25);
        _gain(0.115, tr('En pleine gueule !', 'Right in the mouth!'), mouth);
        Feel.play(Sfx.ferre);
        shake = 0.25;
      } else if (!(_open && (o.p - mouth).distance < mouthHit + o.r + 18) && (o.p - _bossAt()).distance < _bossLen * 0.16) {
        // Sur la carapace : presque rien.
        o.done = true;
        _gain(0.012, tr('Trop dure…', 'Too hard…'), o.p);
      } else if (o.p.dy < -40 || o.p.dx < -40 || o.p.dx > g.size.x + 40) {
        o.done = true;
      }
    }
    _rocks.removeWhere((o) => o.done);
    if (_stage == 1 && capture >= 0.45 || _stage == 2 && capture >= 0.72) {
      _stage++;
      g._showBanner(_stage == 2 ? tr('Des mines ! N\'y touche pas', 'Mines! Don\'t touch them') : tr('Il est furieux !', 'It is furious!'), 1.8, _HuntFight.phaseAccent(_stage));
      Feel.heavy();
    }
    _checkEnd();
  }

  @override
  void down(Offset p) {
    final rock = _rocks.where((o) => !o.thrown && !_held.containsValue(o) && (o.p - p).distance < o.r + 22).firstOrNull;
    if (rock == null) return;
    if (rock.mine) {
      rock.done = true;
      if (g.sharedFight) return;
      _oops(tr('La mine !', 'The mine!'));
      _hurt(_isApex ? 0.15 : 0.12);
      return;
    }
    _held[g.fightWho] = rock;
    _trail[g.fightWho] = [(p, t)];
    Feel.light();
  }

  @override
  void move(Offset p) {
    final rock = _held[g.fightWho], trail = _trail[g.fightWho];
    if (rock == null || trail == null) return;
    // On ne le porte pas jusqu'à la gueule : il faut le lancer.
    rock.p = Offset(p.dx, max(p.dy, g.size.y * 0.45));
    trail.add((p, t));
    while (trail.length > 2 && t - trail.first.$2 > 0.1) {
      trail.removeAt(0);
    }
  }

  @override
  void up() {
    final rock = _held.remove(g.fightWho), trail = _trail.remove(g.fightWho);
    if (rock == null || trail == null) return;
    final d = trail.last.$1 - trail.first.$1, v = d / max(0.02, t - trail.first.$2);
    // Posé ou glissé mollement : il reprend sa chute.
    if (v.distance < 260 || v.dy > -110) return;
    final speed = v.distance.clamp(780.0, 1450.0);
    var dir = v / v.distance;
    // Un coup de pouce presque juste part dans la gueule.
    final to = _mouthAt((_mouthAt() - rock.p).distance / speed) - rock.p;
    final aim = to / to.distance;
    if (dir.dx * aim.dx + dir.dy * aim.dy > cos(_isApex ? 0.10 : 0.18)) dir = aim;
    rock.v = dir * speed;
    rock.thrown = true;
    Feel.heavy();
    Feel.play(Sfx.esquive);
  }

  @override
  Offset? ideal() {
    final held = _held[g.fightWho], trail = _trail[g.fightWho];
    if (held != null && trail != null) {
      // Un grand coup vers la gueule, puis on lâche.
      final from = held.p, to = _mouthAt(0.42) - from;
      if ((trail.last.$1 - trail.first.$1).distance > 110) return null;
      return trail.last.$1 + to / to.distance * 320;
    }
    final urgent = _rocks.where((o) => !o.thrown && !o.mine && o.p.dy > g.size.y * 0.62).toList()..sort((a, b) => b.p.dy.compareTo(a.p.dy));
    if (urgent.isNotEmpty) return urgent.first.p;
    if (_openLeft < 0.55) return null;
    final ready = _rocks.where((o) => !o.thrown && !o.mine && o.p.dy > g.size.y * 0.42).toList()..sort((a, b) => b.p.dy.compareTo(a.p.dy));
    return ready.firstOrNull?.p;
  }

  @override
  String get _hint => tr('Lance les rochers dans sa gueule ouverte', 'Flick rocks into its open mouth');

  void _drawMouth(Canvas canvas, Offset mouth) {
    final closing = _open && _openLeft < 0.45;
    final pulse = closing ? 0.5 + 0.5 * sin(t * 26) : 0.5 + 0.5 * sin(t * 7);
    canvas.save();
    canvas.translate(mouth.dx, mouth.dy);
    if (_open) {
      // Halo bioluminescent cyan qui avertit avant la fermeture.
      final glowColor = closing ? const Color(0xFFFFB74D) : const Color(0xFF00E5FF);
      canvas.drawCircle(
        Offset.zero,
        48 + 4 * pulse,
        Paint()..shader = Gradient.radial(Offset.zero, 48 + 4 * pulse, [glowColor.withValues(alpha: 0.45), glowColor.withValues(alpha: 0)]),
      );
      // Mâchoire charnue en ovale asymétrique (gueule de monstre marin).
      final outer = Path()
        ..moveTo(-36, -4)
        ..cubicTo(-30, -34, 30, -34, 36, -4)
        ..cubicTo(32, 34, -32, 34, -36, -4)
        ..close();
      canvas.drawPath(
        outer,
        Paint()
          ..shader = Gradient.radial(
            const Offset(-6, -10),
            44,
            const [Color(0xFF283593), Color(0xFF1A237E), Color(0xFF0A0E2A)],
            const [0.0, 0.65, 1.0],
          ),
      );
      canvas.drawPath(
        outer,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..color = glowColor.withValues(alpha: 0.72 + 0.25 * pulse),
      );
      // Intérieur sombre de la gorge avec reflet abyssal.
      final inner = Path()
        ..moveTo(-29, -3)
        ..cubicTo(-24, -27, 24, -27, 29, -3)
        ..cubicTo(26, 26, -26, 26, -29, -3)
        ..close();
      canvas.save();
      canvas.clipPath(inner);
      canvas.drawPath(
        inner,
        Paint()
          ..shader = Gradient.radial(
            const Offset(0, 6),
            32,
            const [Color(0xFF06000D), Color(0xFF240B36), Color(0xFF4A1846)],
            const [0.0, 0.62, 1.0],
          ),
      );
      // Lueur au fond de la gorge et langue sombre.
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(0, 17), width: 32, height: 15),
        Paint()..color = const Color(0xFF5C1D3E),
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(-4, 15), width: 16, height: 5),
        Paint()..color = const Color(0x55FF80AB),
      );
      // Crocs incurvés le long des arcs supérieur et inférieur.
      void fang(double x, double baseY, double tipY, double halfW) {
        final f = Path()
          ..moveTo(x - halfW, baseY)
          ..quadraticBezierTo(x - halfW * 0.2, (baseY + tipY) / 2, x, tipY)
          ..quadraticBezierTo(x + halfW * 0.35, (baseY + tipY) / 2, x + halfW, baseY)
          ..close();
        canvas.drawPath(
          f,
          Paint()
            ..shader = Gradient.linear(
              Offset(x, baseY),
              Offset(x, tipY),
              const [Color(0xFFCFD8DC), Color(0xFFFFFFFF)],
            ),
        );
      }
      for (var i = -2; i <= 2; i++) {
        final x = i * 10.5;
        final curve = (i.abs() * i.abs()) * 2.1;
        fang(x, -26 + curve, -10 + curve * 0.6, i.abs() == 1 ? 4.8 : 3.8);
        fang(x, 25 - curve, 11 - curve * 0.5, i.abs() == 1 ? 4.3 : 3.4);
      }
      canvas.restore();
      // Liseré interne net pour bien voir la zone où lancer le rocher.
      canvas.drawPath(
        inner,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0x6680DEEA),
      );
    } else {
      // Gueule fermée : mâchoire serrée courbe et dents imbriquées sobres.
      final lip = Path()
        ..moveTo(-32, 0)
        ..quadraticBezierTo(0, 12, 32, 0)
        ..quadraticBezierTo(0, -10, -32, 0)
        ..close();
      canvas.drawPath(lip, Paint()..color = const Color(0xFF101944));
      canvas.drawPath(
        lip,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = const Color(0x994FC3F7),
      );
      final seam = Path()
        ..moveTo(-29, 0)
        ..quadraticBezierTo(0, 5, 29, 0);
      canvas.drawPath(
        seam,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF060A1D),
      );
      for (var i = -2; i <= 2; i++) {
        final x = i * 10.0;
        final y = (1 - (i.abs() / 3.0)) * 3.0;
        final tooth = Path()
          ..moveTo(x - 3.4, y - 0.5)
          ..lineTo(x, y + 6.5)
          ..lineTo(x + 3.4, y - 0.5)
          ..close();
        canvas.drawPath(tooth, Paint()..color = const Color(0xFFE0F7FA));
      }
    }
    canvas.restore();
  }

  void _drawRock(Canvas canvas, _Rock o) {
    if (o.thrown && o.v.distance > 1) {
      // Traînée de vitesse cyan derrière un rocher lancé.
      final dir = o.v / o.v.distance;
      for (var k = 1; k <= 3; k++) {
        canvas.drawCircle(
          o.p - dir * (k * 14.0),
          o.r * (0.72 - k * 0.16),
          Paint()..color = const Color(0xFF80DEEA).withValues(alpha: 0.28 - k * 0.07),
        );
      }
    }
    final sprite = Sprites.fx[o.mine ? 'cetus_mine' : 'cetus_rocher'];
    if (sprite != null) {
      if (o.mine) {
        final glow = 0.5 + 0.5 * sin(t * 9 + o.p.dx * 0.05);
        canvas.drawCircle(
          o.p,
          o.r + 12,
          Paint()..shader = Gradient.radial(o.p, o.r + 12, [Color.fromRGBO(255, 82, 82, 0.35 + 0.25 * glow), const Color(0x00FF5252)]),
        );
      }
      final sz = o.r * (o.mine ? 2.85 : 2.55);
      canvas.save();
      canvas.translate(o.p.dx, o.p.dy);
      canvas.rotate(o.spin);
      final src = Offset.zero & Size(sprite.width.toDouble(), sprite.height.toDouble());
      final h = sz * (sprite.height / sprite.width);
      canvas.drawImageRect(sprite, src, Rect.fromCenter(center: Offset.zero, width: sz, height: h), Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
      return;
    }
    canvas.save();
    canvas.translate(o.p.dx, o.p.dy);
    canvas.rotate(o.spin);
    if (o.mine) {
      // Mine abyssale : halo rouge, pointes coniques métalliques, coque rivée et œil lumineux.
      final glow = 0.55 + 0.45 * sin(t * 9 + o.p.dx * 0.05);
      canvas.drawCircle(
        Offset.zero,
        o.r + 12,
        Paint()..shader = Gradient.radial(Offset.zero, o.r + 12, [const Color(0x88FF5252), const Color(0x00FF5252)]),
      );
      for (var i = 0; i < 8; i++) {
        final a = i * pi / 4;
        final d = Offset.fromDirection(a);
        final side = Offset(-d.dy, d.dx);
        final spike = Path()
          ..moveTo((d * (o.r - 5) + side * 4.5).dx, (d * (o.r - 5) + side * 4.5).dy)
          ..lineTo((d * (o.r + 10)).dx, (d * (o.r + 10)).dy)
          ..lineTo((d * (o.r - 5) - side * 4.5).dx, (d * (o.r - 5) - side * 4.5).dy)
          ..close();
        canvas.drawPath(spike, Paint()..color = i.isEven ? const Color(0xFF78909C) : const Color(0xFF455A64));
        canvas.drawPath(
          spike,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xFF10181C),
        );
      }
      canvas.drawCircle(
        Offset.zero,
        o.r - 1,
        Paint()
          ..shader = Gradient.radial(
            Offset(-o.r * 0.3, -o.r * 0.3),
            o.r * 1.35,
            const [Color(0xFF607D8B), Color(0xFF263238), Color(0xFF0D1418)],
            const [0.0, 0.58, 1.0],
          ),
      );
      _ring(canvas, Offset.zero, o.r - 1, const Color(0xFF10181C), 2.2);
      // Rivets autour de la coque.
      for (var i = 0; i < 6; i++) {
        _disc(canvas, Offset.fromDirection(i * pi / 3 + 0.3, o.r * 0.62), 1.8, const Color(0xFF90A4AE));
      }
      // Œil rouge pulsant.
      _disc(canvas, Offset.zero, 6.2, const Color(0xFF3E1014));
      _disc(canvas, Offset.zero, 4.4, Color.lerp(const Color(0xFFD50000), const Color(0xFFFF8A80), glow)!);
      _disc(canvas, const Offset(-1.5, -1.5), 1.6, const Color(0xFFFFCDD2));
    } else {
      // Rocher marin sculpté à facettes avec ombre, reflet et fissures.
      const radii = [1.05, 0.86, 1.08, 0.9, 1.02, 0.82, 1.06, 0.88, 0.96];
      final shape = Path()
        ..addPolygon([for (var i = 0; i < radii.length; i++) Offset.fromDirection(i * 2 * pi / radii.length, o.r * radii[i])], true);
      canvas.drawPath(
        shape,
        Paint()
          ..shader = Gradient.radial(
            Offset(-o.r * 0.32, -o.r * 0.32),
            o.r * 1.55,
            const [Color(0xFFB0BEC5), Color(0xFF6D5852), Color(0xFF342622)],
            const [0.0, 0.52, 1.0],
          ),
      );
      // Facettes internes / cratères pour donner du volume.
      canvas.drawOval(Rect.fromCenter(center: Offset(-o.r * 0.28, -o.r * 0.22), width: o.r * 0.56, height: o.r * 0.36), Paint()..color = const Color(0x44FFFFFF));
      canvas.drawOval(Rect.fromCenter(center: Offset(o.r * 0.24, o.r * 0.22), width: o.r * 0.48, height: o.r * 0.34), Paint()..color = const Color(0x441B100C));
      canvas.drawOval(Rect.fromCenter(center: Offset(-o.r * 0.16, o.r * 0.34), width: o.r * 0.3, height: o.r * 0.22), Paint()..color = const Color(0x381B100C));
      // Liseré subtil + reflet turquoise quand le rocher est prêt à être lancé.
      canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = const Color(0xFF211613),
      );
      if (o.thrown) {
        canvas.drawPath(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = const Color(0xCC80DEEA),
        );
      } else {
        canvas.drawPath(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = const Color(0x55D7CCC8),
        );
      }
    }
    canvas.restore();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final boss = _bossAt(), mouth = _mouthAt();
    final openImg = Sprites.fx['cetus_ouvert'];
    if (_open && openImg != null) {
      // Halo discret autour de la gueule ouverte pour indiquer où viser (orange juste avant fermeture).
      final closing = _openLeft < 0.45;
      final pulse = closing ? 0.5 + 0.5 * sin(t * 26) : 0.5 + 0.5 * sin(t * 7);
      final glowColor = closing ? const Color(0xFFFFB74D) : const Color(0xFF00E5FF);
      canvas.drawCircle(
        mouth,
        44 + 4 * pulse,
        Paint()..shader = Gradient.radial(mouth, 44 + 4 * pulse, [glowColor.withValues(alpha: 0.42), glowColor.withValues(alpha: 0)]),
      );
      final len = _bossLen;
      final bh = len * (openImg.height / openImg.width);
      canvas.save();
      canvas.translate(boss.dx, boss.dy);
      canvas.rotate(sin(t * 5) * 0.025);
      canvas.drawImageRect(
        openImg,
        Offset.zero & Size(openImg.width.toDouble(), openImg.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: len, height: bh),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    } else {
      g._drawBossFish(canvas, fish.s, boss, length: _bossLen, wobble: t * 5, variant: fish.variant, showMouth: false);
      if (openImg == null) _drawMouth(canvas, mouth);
    }
    for (final o in _rocks) {
      _drawRock(canvas, o);
    }
    _drawBar(canvas, w);
  }
}

/// Base des combats à plusieurs perles : la barre montre les dégâts faits au boss, et chaque coup reçu coûte une
/// perle. Sans perle, c'est perdu (la Seconde chance en rend une).
abstract class _LivesFight extends _FinalFight {
  _LivesFight(super.g, super.fish, int lives) {
    _lives = _isApex ? lives - 1 : lives;
    capture = 0.02;
  }

  late int _lives;
  double _kept = 0.02;

  @override
  double get _secondBar => _kept;

  void _loseLife() {
    if (--_lives > 0) return;
    _kept = capture;
    capture = 0;
  }

  @override
  void onSecondChance() => _lives = 1;

  void _drawLives(Canvas canvas) {
    for (var i = 0; i < _lives; i++) {
      final p = Offset(34 + i * 24.0, 200);
      _disc(canvas, p, 9, const Color(0xFFFF6B81));
      _disc(canvas, p - const Offset(3, 3), 3, const Color(0xFFFFFFFF));
    }
  }
}

class _Pearl {
  _Pearl(this.p, this.v);
  Offset p, v;
  double cool = 0;
  bool lost = false;
}

/// Hydrus : un casse-briques. Le pouce tient la raquette, la perle brise le serpent morceau par morceau et la tête en
/// dernier. Il ondule, descend peu à peu et accélère vite à mesure qu'il raccourcit. Deux perles dès 42 %, et une
/// troisième en Apex vers la fin.
class _BreakerFight extends _LivesFight {
  @override
  bool get steered => true;
  _BreakerFight(DiveGame g, SwimmingFish fish) : super(g, fish, 3) {
    // La tête, puis le corps.
    final body = max(8, (13 * _stamina).round());
    _seg = [4, for (var i = 0; i < body; i++) i % 3 == 0 ? 2 : 1];
    _total = _seg.fold(0, (a, b) => a + b);
  }

  late final List<int> _seg;
  late final int _total;
  final List<_Pearl> _pearls = [];
  double _sway = 0, _drop = 0, _wait = 1.0;
  double? _px;
  bool _doubled = false, _tripled = false;
  Offset? _headSeen;

  double get _half => _isApex ? 48.0 : 52.0;
  double get _broken => 1 - _seg.fold(0, (a, b) => a + b) / _total;

  double get _padX => (_px ?? g.size.x / 2).clamp(_half, g.size.x - _half);
  double get _padY => g.size.y - 92;
  double get _speed => g.size.y * (_isApex ? 0.84 : 0.72);

  Offset _at(int i) {
    final u = _sway - i * 0.36;
    return Offset(g.size.x / 2 + sin(u) * g.size.x * 0.38, g.size.y * 0.28 + sin(u * 2.1) * 36 + _drop + i * 6);
  }

  @override
  void onSecondChance() {
    super.onSecondChance();
    _pearls.clear();
    _wait = 0.9;
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = min(dt, 1 / 30);
    final broken = _broken;
    _sway += step * ((_isApex ? 0.9 : 0.68) + broken * (_isApex ? 1.45 : 1.15));
    _drop = min(g.size.y * 0.22, _drop + step * ((_isApex ? 8.5 : 5.5) + broken * 6.0));
    if (_pearls.isEmpty) {
      _wait -= step;
      if (_wait <= 0 && _seg.isNotEmpty) {
        _pearls.add(_Pearl(Offset(_padX, _padY - 14), Offset((g.fightRng.nextDouble() - 0.5) * 0.8, -1) * _speed));
      }
    }
    for (final b in _pearls) {
      for (var k = 0; k < 3; k++) {
        _fly(b, step / 3);
      }
    }
    final before = _pearls.length;
    _pearls.removeWhere((b) => b.lost);
    if (before > 0 && _pearls.isEmpty && _seg.isNotEmpty) {
      _wait = 0.9;
      if (!g.sharedFight) {
        _oops(tr('Perle perdue !', 'Pearl lost!'));
        _loseLife();
      }
    }
    if (!_doubled && _pearls.isNotEmpty && broken >= 0.42) {
      _doubled = true;
      final b = _pearls.first;
      _pearls.add(_Pearl(b.p, Offset(b.v.dx.abs() < 100 ? 220 : -b.v.dx, -b.v.dy.abs())));
      g._showBanner(tr('Deux perles !', 'Two pearls!'), 1.4, const Color(0xFFFFD166));
    } else if (_isApex && !_tripled && _pearls.isNotEmpty && broken >= 0.74) {
      _tripled = true;
      final b = _pearls.first;
      _pearls.add(_Pearl(b.p, Offset(b.v.dx * 0.7 + (b.v.dx >= 0 ? -180 : 180), -max(260.0, b.v.dy.abs()))));
      g._showBanner(tr('Trois perles !', 'Three pearls!'), 1.4, const Color(0xFFFF5252));
    }
    _checkEnd();
  }

  void _fly(_Pearl b, double dt) {
    if (b.lost || _seg.isEmpty) return;
    b.cool -= dt;
    b.p += b.v * dt;
    final w = g.size.x, top = 180.0;
    if (b.p.dx < 10 && b.v.dx < 0 || b.p.dx > w - 10 && b.v.dx > 0) b.v = Offset(-b.v.dx, b.v.dy);
    if (b.p.dy < top && b.v.dy < 0) b.v = Offset(b.v.dx, -b.v.dy);
    // La raquette : l'endroit touché donne la direction du renvoi, et la vitesse monte franchement.
    if (b.v.dy > 0 && b.p.dy >= _padY - 10 && b.p.dy <= _padY + 14 && (b.p.dx - _padX).abs() < _half + 9) {
      final a = ((b.p.dx - _padX) / _half).clamp(-1.0, 1.0) * 1.08;
      final speed = min(_speed * (1.75 + 0.2 * _broken), b.v.distance * (1.045 + 0.02 * _broken));
      b.v = Offset(sin(a), -cos(a)) * speed;
      Feel.light();
    }
    if (b.p.dy > g.size.y + 20) {
      b.lost = true;
      return;
    }
    if (b.cool > 0) return;
    for (var i = 0; i < _seg.length; i++) {
      final n = b.p - _at(i), r = i == 0 ? 28.0 : 20.0;
      if (n.distance > r + 9 || n.distance < 0.1) continue;
      final u = n / n.distance, dot = b.v.dx * u.dx + b.v.dy * u.dy;
      if (dot >= 0) continue;
      b.v -= u * (2 * dot);
      // Jamais à plat : elle mettrait une éternité à redescendre.
      final flat = b.v.distance * 0.36;
      if (b.v.dy.abs() < flat) b.v = Offset(b.v.dx, b.v.dy < 0 ? -flat : flat);
      final boosted = min(_speed * (1.75 + 0.2 * _broken), b.v.distance * 1.02);
      b.v = b.v / b.v.distance * boosted;
      b.cool = 0.08;
      if (i == 0 && _seg.length > 5) {
        g._floaters.add(_Floater(tr('Casse d\'abord le corps', 'Break the body first'), w / 2, g.camY + g.size.y * 0.5, const Color(0xFFB3E5FC)));
        return;
      }
      Feel.medium();
      Feel.play(Sfx.clic);
      shake = 0.12;
      if (--_seg[i] <= 0) {
        if (i == 0) _headSeen = _at(0);
        _seg.removeAt(i);
      }
      capture = _seg.isEmpty ? 1 : max(0.02, _broken);
      return;
    }
  }

  @override
  void down(Offset p) => _px = p.dx;

  @override
  void move(Offset p) => _px = p.dx;

  @override
  Offset? ideal() {
    final y = g.size.y - 40;
    if (_pearls.isEmpty || _seg.isEmpty) return Offset(g.size.x / 2, y);
    // La perle qui arrivera la première, rebonds sur les côtés compris.
    _Pearl? next;
    var soonest = double.infinity;
    for (final b in _pearls) {
      final time = b.v.dy > 0 ? (_padY - b.p.dy) / b.v.dy : 3 + (b.p.dy / max(1.0, -b.v.dy));
      if (time < soonest) {
        soonest = time;
        next = b;
      }
    }
    final b = next!;
    if (b.v.dy <= 0) return Offset(b.p.dx, y);
    final span = g.size.x - 20;
    var x = (b.p.dx - 10 + b.v.dx * soonest) % (2 * span);
    if (x > span) x = 2 * span - x;
    x += 10;
    // Renvoyer vers un morceau.
    final aim = _at(_seg.length > 5 ? 1 + (_seg.length - 2) ~/ 2 : 0);
    return Offset(x - ((aim.dx - x) / 250).clamp(-0.6, 0.6) * _half, y);
  }

  @override
  String get _hint => tr('Renvoie la perle avec la raquette : le corps d\'abord', 'Bounce the pearl with the paddle: body first');

  @override
  void render(Canvas canvas, double w, double h) {
    for (var i = _seg.length - 1; i > 0; i--) {
      final q = _at(i);
      _disc(canvas, q, 20, const Color(0xFF4527A0));
      _ring(canvas, q, 20, const Color(0xFFFF80AB), 3);
      // Un deuxième anneau : ce morceau demande deux coups.
      if (_seg[i] > 1) _ring(canvas, q, 11, const Color(0xFFFF80AB), 3);
    }
    final head = _headSeen ?? _at(0);
    g._drawBossFish(canvas, fish.s, head, length: 112, dir: cos(_sway) < 0 ? -1 : 1, wobble: t * 6, variant: fish.variant, showMouth: false);
    if (_seg.isNotEmpty) g._text(canvas, '${_seg.first}', head - const Offset(0, 42), size: 15, bold: true, outline: true, center: true);
    for (final b in _pearls) {
      if (b.v.distance > 1) {
        final dir = b.v / b.v.distance;
        for (var k = 1; k <= 2; k++) {
          _disc(canvas, b.p - dir * (k * 10.0), 8.0 - k * 2.2, const Color(0xFF80D8FF).withValues(alpha: 0.32 - k * 0.1));
        }
      }
      _disc(canvas, b.p, 10, const Color(0xFFFFFFFF));
      _disc(canvas, b.p - const Offset(3, 3), 3, const Color(0xFF80D8FF));
    }
    if (_pearls.isEmpty) _disc(canvas, Offset(_padX, _padY - 14), 10, const Color(0xFFFFFFFF));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(_padX, _padY + 7), width: _half * 2, height: 14), const Radius.circular(7)), Paint()..color = const Color(0xFFFFD54F));
    _drawLives(canvas);
    _drawBar(canvas, w);
  }
}

/// Une boule d'Ouroboros. [back] : elle remonte le temps et s'éteint en arrivant sur lui.
class _Orb {
  _Orb(this.p, this.v, {this.back = false});
  Offset p;
  final Offset v;
  final bool back;
  bool done = false;
}

/// Ouroboros : le duel final, en quatre actes d'un quart de barre chacun. L'hameçon suit le pouce (d'où qu'il parte)
/// et tire tout seul. 1 : ses salves. 2 : il se mord la queue, on sort de l'anneau par l'ouverture. 3 : le temps
/// recule, un double rejoue nos gestes d'il y a six secondes et tire avec nous. 4 : il nous aspire, on tourne à fond.
class _DuelFight extends _LivesFight {
  _DuelFight(DiveGame g, SwimmingFish fish) : super(g, fish, 4);

  /// Le déplacement est relatif : à plusieurs, un seul doigt guide à la fois.
  @override
  bool get exclusive => true;

  Offset? _hookAt, _last;
  double _clock = 0, _fire = 0, _pat = 1.6, _safe = 0;
  int _act = 1, _wave = 0;
  final List<_Orb> _orbs = [];
  final List<Offset> _shots = [], _ghostShots = [];

  /// Les positions des six dernières secondes (heure, place).
  final List<(double, Offset)> _past = [];

  /// L'anneau : centre, rayon (nul quand il n'y en a pas) et angle de son ouverture.
  Offset _center = Offset.zero;
  double _radius = 0, _gap = 0, _ringAge = 0;
  int _ringCount = 0;
  bool _ringPulsed = false;
  double get _gapHalf => _isApex ? 0.50 : 0.66;

  /// Retour visuel et tactile de la roue en phase finale.
  double? _turnAt;
  double _spinAngle = 0, _spinSpeed = 0, _spinPulse = 0, _spinTick = 0;
  double _bossPhase = 0, _bossY = 0.28;
  int _spinDir = 1;

  @override
  int get _currentPhase => _act;
  @override
  int get _totalPhases => 4;

  Offset get _hook => _hookAt ?? Offset(g.size.x / 2, g.size.y - 120);
  Offset get _boss => Offset(g.size.x / 2 + sin(_bossPhase) * g.size.x * 0.25, g.size.y * _bossY);
  Offset get _wheel => Offset(g.size.x / 2, g.size.y * 0.68);
  Rect get _field => Rect.fromLTRB(14, g.size.y * 0.36, g.size.x - 14, g.size.y - 22);
  Offset? get _ghost => _act == 3 && _past.isNotEmpty ? _past.first.$2 : null;
  double get _scale => g.size.y / 860 * (_isApex ? 1.18 : 1);

  @override
  void onSecondChance() {
    super.onSecondChance();
    _clear(1.2);
  }

  void _clear(double pause) {
    _orbs.clear();
    _shots.clear();
    _ghostShots.clear();
    _radius = 0;
    _pat = pause;
    _safe = pause;
    _wave = 0;
    _ringPulsed = false;
  }

  /// Des dégâts : la barre ne saute jamais un acte.
  void _damage(double x) {
    capture = min(_act * 0.25, capture + x * g.coopGain / _stamina);
  }

  void _hit(String text) {
    _oops(text);
    g.flash = max(g.flash, 0.3);
    _safe = 1.2;
    _loseLife();
  }

  @override
  void update(double dt) {
    _tick(dt);
    final step = min(dt, 1 / 30);
    _clock += step;
    _bossPhase += step * (_act == 1 ? 1.0 : 0.85);
    final wantY = _act == 4 ? 0.30 : 0.28;
    _bossY += (wantY - _bossY) * min(1.0, step * 4.0);
    _safe -= step;
    _pat -= step;
    if (_act < 4) {
      _past.add((_clock, _hook));
      while (_clock - _past.first.$1 > 6) {
        _past.removeAt(0);
      }
      _shoot(step);
      _attack(step);
    } else {
      // Décroissance douce du retour visuel dès qu'on ralentit.
      _spinSpeed = max(0, _spinSpeed - step * 16);
      if (_spinPulse > 0) _spinPulse = max(0, _spinPulse - step * 3.5);
      _spinAngle += _spinDir * max(0.35, _spinSpeed * 0.55) * step;
      if (capture < 1) {
        // Il reprend du terrain si on arrête de tourner, sans jamais revenir à l'acte d'avant.
        capture = max(0.75, capture - step * g.drainMult * (_isApex ? 0.020 : 0.016));
      }
    }
    if (_act < 4 && capture >= _act * 0.25 - 0.0001) _nextAct();
    _checkEnd();
  }

  void _nextAct() {
    _act++;
    _clear(1.8);
    _turnAt = null;
    _spinSpeed = 0;
    _spinPulse = 0;
    _spinTick = 0;
    Feel.heavy();
    Feel.play(Sfx.ferre);
    g._showBanner(
        switch (_act) {
          2 => tr('Il se mord la queue :\nsors par l\'ouverture !', 'It bites its tail:\nleave through the gap!'),
          3 => tr('Le temps recule !\nUn écho rejoue tes gestes\nd\'il y a 6 s et tire avec toi', 'Time rewinds!\nAn echo replays your moves\nfrom 6 s ago and fires with you'),
          _ => tr('Il t\'aspire :\nTOURNE à fond !', 'It pulls you in:\nSPIN flat out!'),
        },
        2.8,
        _HuntFight.phaseAccent(_act));
  }

  void _shoot(double dt) {
    final ghost = _ghost;
    _fire -= dt;
    if (_fire <= 0 && _safe < 1) {
      _fire = 0.14;
      _shots.add(_hook - const Offset(0, 14));
      if (ghost != null) _ghostShots.add(ghost - const Offset(0, 14));
    }
    final boss = _boss;
    // Combat de fin nettement plus long (~55-65 s) ; en acte 3 l'écho double le tir donc chaque balle vaut moins.
    final baseDmg = _isApex ? 0.0031 : 0.0038;
    final dmg = _act == 3 ? baseDmg * 0.65 : baseDmg;
    for (final list in [_shots, _ghostShots]) {
      for (var i = list.length - 1; i >= 0; i--) {
        list[i] -= Offset(0, g.size.y * 1.05 * dt);
        if ((list[i] - boss).distance < 58) {
          _damage(dmg);
          list.removeAt(i);
        } else if (list[i].dy < 0) {
          list.removeAt(i);
        }
      }
    }
  }

  void _attack(double dt) {
    final boss = _boss, r = g.fightRng, fast = _scale;
    if (_act == 1 && _pat <= 0) {
      final k1 = (capture / 0.25).clamp(0.0, 1.0);
      _wave++;
      _pat = (_isApex ? 0.82 : 1.08) - 0.16 * k1;
      // Couronne tournante plus rapide et plus serrée + salve visée de 3 boules.
      final count = _isApex ? (16 + (k1 > 0.5 ? 2 : 0)) : 14;
      final from = _wave * 0.29 + r.nextDouble() * 0.25;
      final orbSpeed = (_isApex ? 200 + 25 * k1 : 182 + 18 * k1) * fast;
      for (var i = 0; i < count; i++) {
        _orbs.add(_Orb(boss, Offset.fromDirection(from + i * 2 * pi / count, orbSpeed)));
      }
      if (_isApex ? _wave.isEven : _wave % 3 == 0) {
        final aim = (_hook - boss).direction;
        for (final spread in const [-0.30, 0.0, 0.30]) {
          _orbs.add(_Orb(boss, Offset.fromDirection(aim + spread, orbSpeed * 1.12)));
        }
      }
    } else if (_act == 2) {
      if (_radius <= 0 && _pat <= 0) {
        _ringCount++;
        _ringPulsed = false;
        _ringAge = 0;
        _center = Offset(_hook.dx * 0.4 + g.size.x * 0.3, _hook.dy.clamp(g.size.y * 0.52, g.size.y - 200));
        _radius = g.size.x * 0.58;
        _gap = r.nextDouble() * 2 * pi;
        if (_isApex) {
          final baseAngle = (_center - boss).direction;
          for (var i = 0; i < 4; i++) {
            _orbs.add(_Orb(boss, Offset.fromDirection(baseAngle + (i - 1.5) * 0.48, 155 * fast)));
          }
        }
      }
      if (_radius > 0) {
        _ringAge += dt;
        final solid = _ringAge >= 0.45;
        if (solid) {
          _radius -= (_isApex ? 82 : 72) * fast * dt;
          _gap += (_ringCount.isEven ? -1.0 : 1.0) * (_isApex ? 1.18 : 0.95) * dt;
        }
        if (_isApex && !_ringPulsed && _radius < g.size.x * 0.28) {
          _ringPulsed = true;
          final aim = (_hook - boss).direction;
          for (var i = 0; i < 3; i++) {
            _orbs.add(_Orb(boss, Offset.fromDirection(aim + (i - 1) * 0.44, 165 * fast)));
          }
        }
        final d = _hook - _center;
        final off = (d.direction - _gap + pi) % (2 * pi) - pi;
        if (solid && (d.distance - _radius).abs() < 17 && off.abs() > _gapHalf && _safe <= 0) _hit(tr('L\'anneau !', 'The ring!'));
        if (_radius < 14) {
          _radius = 0;
          _pat = _isApex ? 0.40 : 0.56;
        }
      }
    } else if (_act == 3 && _pat <= 0) {
      // Le temps recule : ses boules reviennent des bords vers lui, plus vite (avec doublés réguliers).
      _wave++;
      _pat = _isApex ? 0.21 : 0.31;
      final w = g.size.x, h = g.size.y;
      final shots = (_isApex ? _wave % 4 == 0 : _wave % 5 == 0) ? 2 : 1;
      for (var n = 0; n < shots; n++) {
        final from = switch (r.nextInt(3)) {
          0 => Offset(0, h * (0.35 + 0.65 * r.nextDouble())),
          1 => Offset(w, h * (0.35 + 0.65 * r.nextDouble())),
          _ => Offset(w * r.nextDouble(), h),
        };
        final to = boss - from;
        _orbs.add(_Orb(from, to / to.distance * ((_isApex ? 230 : 208) * fast), back: true));
      }
    }
    for (final o in _orbs) {
      o.p += o.v * dt;
      if (_safe <= 0 && (o.p - _hook).distance < 16) {
        o.done = true;
        _hit(tr('Touché !', 'Hit!'));
      }
      if (o.back && (o.p - boss).distance < 40 || !Rect.fromLTRB(-30, -30, g.size.x + 30, g.size.y + 30).contains(o.p)) o.done = true;
    }
    _orbs.removeWhere((o) => o.done);
  }

  @override
  void down(Offset p) {
    _last = p;
    _turnAt = (p - _wheel).direction;
  }

  @override
  void move(Offset p) {
    final last = _last;
    _last = p;
    if (_act < 4) {
      if (last == null) return;
      final to = _hook + (p - last) * 1.25, f = _field;
      _hookAt = Offset(to.dx.clamp(f.left, f.right), to.dy.clamp(f.top, f.bottom));
      return;
    }
    if ((p - _wheel).distance < 20) return;
    final a = (p - _wheel).direction, before = _turnAt;
    _turnAt = a;
    if (before == null || _safe > 1) return;
    final d = (a - before + pi) % (2 * pi) - pi;
    // Un saut à travers le centre ne compte pas.
    if (d.abs() > 2 || d.abs() < 0.005) return;
    _spinDir = d >= 0 ? 1 : -1;
    _spinAngle += d;
    _spinSpeed = min(22.0, _spinSpeed + d.abs() * 14);
    _spinPulse = 1.0;
    _spinTick += d.abs();
    if (_spinTick >= pi) {
      _spinTick -= pi;
      Feel.light();
    }
    _damage(d.abs() / (2 * pi) * (_isApex ? 0.0125 : 0.0155));
  }

  @override
  void up() {
    _last = null;
    _turnAt = null;
  }

  /// Danger d'un endroit pour les prochains instants.
  double _risk(Offset p) {
    var risk = 0.0;
    for (final o in _orbs) {
      for (var k = 0; k <= 6; k++) {
        final d = (o.p + o.v * (k * 0.1) - p).distance;
        if (d < 46) risk += (46 - d) / 46 / (1 + k * 0.35);
      }
    }
    return risk;
  }

  @override
  Offset? ideal() {
    if (_act == 4) return _wheel + Offset.fromDirection(t * 14, 80);
    final from = _last;
    if (from == null) return _hook;
    final f = _field;
    Offset target;
    if (_act == 2 && _radius > 0 && (_hook - _center).distance <= _radius + 20) {
      final lead = _ringCount.isEven ? -0.15 : 0.15;
      final d = _hook - _center, off = ((d.direction - _gap - lead + pi) % (2 * pi) - pi).abs();
      if (_ringAge >= 0.45 && off < _gapHalf * 0.78 && _radius < 170) {
        target = _center + Offset.fromDirection(_gap + lead, _radius + 70);
      } else {
        target = _center + Offset.fromDirection(_gap + lead, max(0, min(_radius - 52, 75)));
      }
    } else {
      var best = _hook, bestScore = double.infinity;
      for (var i = 0; i <= 8; i++) {
        for (var j = 0; j <= 8; j++) {
          final p = Offset(f.left + f.width * i / 8, f.top + f.height * j / 8);
          final score = _risk(p) + 0.5 * _risk(Offset.lerp(_hook, p, 0.5)!) + (p.dx - _boss.dx).abs() / g.size.x + (p - _hook).distance / 3000 + (f.bottom - p.dy) / 4000;
          if (score < bestScore) {
            bestScore = score;
            best = p;
          }
        }
      }
      target = best;
    }
    target = Offset(target.dx.clamp(f.left, f.right), target.dy.clamp(f.top, f.bottom));
    return from + (target - _hook) / 1.25;
  }

  @override
  String get _hint => switch (_act) {
        1 => tr('Tu tires tout seul : évite les salves', 'You shoot on your own: dodge the volleys'),
        2 => tr('Sors de l\'anneau par l\'ouverture', 'Leave the ring through the gap'),
        3 => tr('Ton écho (-6 s) rejoue tes gestes et tire avec toi !', 'Your echo (-6 s) replays your moves and fires with you!'),
        _ => tr('Fais des cercles sur la roue !', 'Spin circles on the wheel!'),
      };

  @override
  void render(Canvas canvas, double w, double h) {
    final boss = _boss, last = _act == 4;
    final spinRatio = (_spinSpeed / 12.0).clamp(0.0, 1.0);
    final jolt = last ? Offset(sin(t * (26 + 18 * spinRatio)) * (5 + 6 * spinRatio), cos(t * (22 + 16 * spinRatio)) * (3 + 5 * spinRatio)) : Offset.zero;
    if (last && spinRatio > 0.15) {
      // Faisceau d'énergie de la roue vers Ouroboros tant qu'on tourne vite.
      for (var k = -1; k <= 1; k++) {
        final from = _wheel + Offset(k * 20.0, -78);
        final mid = Offset((from.dx + boss.dx) / 2 + sin(t * 28 + k * 2) * 18, (from.dy + boss.dy) / 2);
        canvas.drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..quadraticBezierTo(mid.dx, mid.dy, boss.dx + jolt.dx, boss.dy + jolt.dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 + 2.5 * spinRatio
            ..color = Color.lerp(const Color(0xFFFFD54F), const Color(0xFFFF6B6B), spinRatio)!.withValues(alpha: 0.35 + 0.45 * spinRatio),
        );
      }
    }
    // Le boss est dessiné AVANT tous les textes et repères de phase pour ne jamais masquer les consignes.
    g._drawBossFish(canvas, fish.s, boss + jolt, length: min(w * (last ? 0.66 : 0.50), 270), wobble: t * (last ? 12 + 10 * spinRatio : 5), variant: fish.variant, showMouth: false);
    if (_act == 3) {
      g._text(canvas, '⟲ -6 s', Offset(w / 2, h * 0.41), size: 22, bold: true, outline: true, color: const Color(0x8880D8FF), center: true);
    }
    if (_radius > 0) {
      final ring = Rect.fromCircle(center: _center, radius: _radius);
      final alpha = _ringAge < 0.45 ? 0.3 + 0.5 * (_ringAge / 0.45) : 1.0;
      for (final (width, color) in const [(24.0, Color(0xFF6A1B9A)), (3.0, Color(0xFFFFD600))]) {
        canvas.drawArc(
            ring,
            _gap + _gapHalf,
            2 * pi - 2 * _gapHalf,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..strokeCap = StrokeCap.round
              ..color = color.withValues(alpha: alpha));
      }
      // Sa tête, au bout du corps.
      final head = _center + Offset.fromDirection(_gap - _gapHalf, _radius);
      _disc(canvas, head, 17, const Color(0xFFFFD600).withValues(alpha: alpha));
      _disc(canvas, head, 6, const Color(0xFF1A0030).withValues(alpha: alpha));
    }
    for (final o in _orbs) {
      _disc(canvas, o.p, 9, const Color(0xFFEA80FC));
      _disc(canvas, o.p, 4, const Color(0xFFFFFFFF));
    }
    for (final s in _shots) {
      _disc(canvas, s, 3.5, const Color(0xFFFFD54F));
    }
    for (final s in _ghostShots) {
      _disc(canvas, s, 3.5, const Color(0xFF80D8FF));
    }
    if (_ghost case final ghost?) {
      // Trace pointillée du passé récent pour montrer visuellement que l'écho rejoue le joueur.
      final trailStep = max(1, _past.length ~/ 8);
      for (var i = 0; i < _past.length; i += trailStep) {
        final a = 0.08 + 0.22 * (1 - i / max(1, _past.length));
        _disc(canvas, _past[i].$2, 3, const Color(0xFF80D8FF).withValues(alpha: a));
      }
      _ring(canvas, ghost, 19 + 2 * sin(t * 6), const Color(0x9980D8FF), 2);
      _disc(canvas, ghost, 12, const Color(0xAA80D8FF));
      _disc(canvas, ghost, 5, const Color(0xFFFFFFFF));
      g._text(canvas, tr('Toi (-6 s)', 'You (-6 s)'), ghost + const Offset(0, 20), size: 11.5, bold: true, color: const Color(0xFFB3E5FC), outline: true, center: true);
    }
    if (last) {
      final wheelPct = ((capture - 0.75) / 0.25).clamp(0.0, 1.0);
      final radius = 82.0;
      final activeColor = Color.lerp(const Color(0xFFFFD54F), const Color(0xFFFF5252), spinRatio)!;
      // Halo réactif à la vitesse de rotation.
      if (spinRatio > 0.05) {
        canvas.drawCircle(
          _wheel,
          radius + 26 + 10 * spinRatio,
          Paint()..shader = Gradient.radial(_wheel, radius + 26 + 10 * spinRatio, [activeColor.withValues(alpha: 0.35 * spinRatio), activeColor.withValues(alpha: 0)]),
        );
      }
      // Fond de la roue.
      _ring(canvas, _wheel, radius, const Color(0x3DFFFFFF), 18);
      // Arc de progression de la phase finale.
      if (wheelPct > 0.004) {
        canvas.drawArc(
          Rect.fromCircle(center: _wheel, radius: radius),
          -pi / 2,
          wheelPct * 2 * pi,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 18
            ..strokeCap = StrokeCap.round
            ..color = activeColor,
        );
      }
      // Chevrons tournants pour montrer que la roue répond immédiatement.
      for (var i = 0; i < 4; i++) {
        final a = _spinAngle + i * pi / 2;
        final c = _wheel + Offset.fromDirection(a, radius);
        final tangent = Offset(-sin(a), cos(a)) * _spinDir.toDouble();
        final normal = Offset.fromDirection(a);
        final arrow = Path()
          ..moveTo((c - tangent * 6 + normal * 5).dx, (c - tangent * 6 + normal * 5).dy)
          ..lineTo((c + tangent * 7).dx, (c + tangent * 7).dy)
          ..lineTo((c - tangent * 6 - normal * 5).dx, (c - tangent * 6 - normal * 5).dy);
        canvas.drawPath(
          arrow,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.8
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.45 + 0.55 * spinRatio),
        );
      }
      // Point lumineux qui suit directement l'angle du doigt sur la roue.
      if (_turnAt case final ang?) {
        final dot = _wheel + Offset.fromDirection(ang, radius);
        _disc(canvas, dot, 13 + 3 * _spinPulse, activeColor.withValues(alpha: 0.45));
        _disc(canvas, dot, 8, const Color(0xFFFFFFFF));
      }
      // Flèche centrale tournante + pourcentage et encouragement.
      canvas.save();
      canvas.translate(_wheel.dx, _wheel.dy);
      canvas.rotate(_spinAngle);
      canvas.scale(1.0 + 0.14 * spinRatio);
      g._text(canvas, _spinDir >= 0 ? '↻' : '↺', const Offset(0, -40), size: 64, color: activeColor, center: true);
      canvas.restore();
      g._text(canvas, '${(wheelPct * 100).round()} %', _wheel + const Offset(0, 26), size: 18, bold: true, outline: true, color: const Color(0xFFFFFFFF), center: true);
      g._text(
        canvas,
        spinRatio > 0.55 ? tr('À FOND !', 'FLAT OUT!') : (spinRatio > 0.18 ? tr('Continue !', 'Keep going!') : tr('Tourne ici !', 'Spin here!')),
        _wheel + Offset(0, radius + 24),
        size: 16,
        bold: true,
        outline: true,
        color: activeColor,
        center: true,
      );
    } else if (_safe <= 0 || (t * 12).floor().isEven) {
      _disc(canvas, _hook, 13, const Color(0xFF4FC3F7));
      _disc(canvas, _hook, 6, const Color(0xFFFFFFFF));
    }
    _drawLives(canvas);
    _drawBar(canvas, w);
  }
}
