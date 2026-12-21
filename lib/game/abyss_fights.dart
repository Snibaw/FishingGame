part of 'dive_game.dart';

/// Mécaniques propres aux boss des Abysses (1000–2000 m), conformément à
/// `abysses_2000m_et_economie.md` Section 5.

// ---------------------------------------------------------------------------
// MONDE 1 A (1000–1500 m) : Sonar aveugle
// Le poisson est invisible ; un ping sonar révèle sa position 0,25 s toutes
// les 1,2 s. Maintenir déplace le curseur vers le haut ; vibration légère
// dans la zone verte. Phase 2 : faux échos. Phase 3 : sauts après chaque ping.
// ---------------------------------------------------------------------------
class _AbyssSonarFight extends _HuntFight {
  _AbyssSonarFight(super.g, super.fish) {
    capture = 0.25;
  }

  final _rng = Random();
  double _target = 0.5;
  double _targetVel = 0.42;
  double _cursor = 0.5;
  bool _holding = false;
  double _pingTimer = 0.15;
  double _pingAge = 9.0;
  double _vibTimer = 0.0;
  double _evadeCd = 0.0;
  final List<double> _falseEchoes = [];

  int get _phase => capture < 0.45 ? 1 : (capture < 0.75 ? 2 : 3);
  double get _zoneHalf => _isApex ? 0.062 : 0.075;
  double get _revealDur => _phase == 1 ? 0.24 : 0.20;

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    _pingAge += dt;
    _pingTimer -= dt;
    _vibTimer -= dt;
    _evadeCd -= dt;

    if (_pingTimer <= 0) {
      _pingTimer = _phase == 3 ? 0.85 : (_phase == 2 ? 0.95 : 1.05);
      _pingAge = 0;
      Feel.light();
      _falseEchoes.clear();
      if (_phase >= 2) {
        final count = _phase == 2 ? 1 : 2;
        for (var i = 0; i < count; i++) {
          _falseEchoes.add(0.10 + _rng.nextDouble() * 0.80);
        }
      }
      if (_phase == 3) {
        // Phase 3 : après chaque ping, la cible saute loin du curseur.
        var next = 0.10 + _rng.nextDouble() * 0.80;
        if ((next - _cursor).abs() < 0.22) {
          next = _cursor > 0.5 ? 0.12 + _rng.nextDouble() * 0.28 : 0.60 + _rng.nextDouble() * 0.28;
        }
        _target = next;
      }
    }

    // La zone verte esquive activement le curseur au lieu de faire simplement haut/bas.
    final baseSpeed = (_isApex ? 0.56 : 0.44) * (_phase == 3 ? 1.25 : (_phase == 2 ? 1.12 : 1.0));
    final diff = _target - _cursor;
    if (diff.abs() < 0.24 && _evadeCd <= 0) {
      _evadeCd = 0.35 + _rng.nextDouble() * 0.25;
      final dir = diff >= 0 ? 1.0 : -1.0;
      _targetVel = dir * baseSpeed * (1.15 + _rng.nextDouble() * 0.35);
      // S'il est coincé au bord, il repart d'un coup à l'opposé.
      if ((_target <= 0.11 && dir < 0) || (_target >= 0.89 && dir > 0)) {
        _targetVel = -dir * baseSpeed * 1.45;
      }
    } else if (_rng.nextDouble() < dt * 1.2) {
      _targetVel = (_rng.nextBool() ? 1.0 : -1.0) * baseSpeed;
    }

    _target += _targetVel * dt;
    if (_target < 0.08) {
      _target = 0.08;
      _targetVel = baseSpeed * 1.2;
    } else if (_target > 0.92) {
      _target = 0.92;
      _targetVel = -baseSpeed * 1.2;
    }

    // Curseur du joueur (maintenir = monter, relâcher = descendre).
    final speed = _isApex ? 0.78 : 0.72;
    _cursor = (_cursor + (_holding ? -speed : speed * 0.85) * dt).clamp(0.05, 0.95);

    final inZone = (_cursor - _target).abs() <= _zoneHalf;
    if (inZone) {
      capture += dt * (_isApex ? 0.085 : 0.105);
      if (_vibTimer <= 0) {
        _vibTimer = 0.16;
        Feel.light();
      }
    } else {
      capture -= dt * (_isApex ? 0.105 : 0.075);
    }

    // Le poisson reste tapissé dans le noir.
    fish.y = startY - 30;
    fish.x = g.size.x / 2 + sin(t * 0.9) * g.size.x * 0.14;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    // Obscurité abyssale et onde sonar.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0x88020A14));
    const barW = 40.0;
    final barH = min(520.0, h * 0.65);
    final barX = w / 2 - barW / 2;
    final barY = h * 0.22;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(barX, barY, barW, barH), const Radius.circular(20));
    canvas.drawRRect(rect, Paint()..color = const Color(0xCC061C2B));
    canvas.drawRRect(rect, Paint()..color = const Color(0xFF4DD0E1)..style = PaintingStyle.stroke..strokeWidth = 2.5);

    // Onde circulaire du ping sonar.
    if (_pingAge < 0.75) {
      final p = _pingAge / 0.75;
      final cy = barY + _target * barH;
      canvas.drawCircle(
        Offset(w / 2, cy),
        16 + p * 185,
        Paint()
          ..color = const Color(0xFF4DD0E1).withValues(alpha: (1 - p) * 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - p * 0.5),
      );
    }

    // Faux échos (phase 2+).
    if (_pingAge < _revealDur * 1.4) {
      final a = (1 - _pingAge / (_revealDur * 1.4)).clamp(0.0, 1.0) * 0.45;
      for (final fe in _falseEchoes) {
        final y = barY + fe * barH;
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(barX + 5, y - _zoneHalf * barH, barW - 10, _zoneHalf * 2 * barH), const Radius.circular(10)),
          Paint()..color = const Color(0xFF90A4AE).withValues(alpha: a),
        );
      }
    }

    // Vraie cible visible uniquement pendant un court instant au ping.
    if (_pingAge < _revealDur) {
      final a = (1 - _pingAge / _revealDur).clamp(0.0, 1.0);
      final y = barY + _target * barH;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(barX + 4, y - _zoneHalf * barH, barW - 8, _zoneHalf * 2 * barH), const Radius.circular(10)),
        Paint()..color = const Color(0xFF4CAF50).withValues(alpha: 0.35 + a * 0.55),
      );
    }

    // Curseur du joueur.
    final cy = barY + _cursor * barH;
    final inZone = (_cursor - _target).abs() <= _zoneHalf;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(barX - 9, cy - 8, barW + 18, 16), const Radius.circular(8)),
      Paint()..color = inZone ? const Color(0xFF69F0AE) : const Color(0xFFFFD54F),
    );

    _drawBar(canvas, w, '');
    g._text(canvas, 'Sonar - Phase $_phase/3', Offset(w / 2, barY - 22),
        size: 16, outline: true, center: true, color: const Color(0xFF80DEEA));
  }

  @override
  void down(Offset p) => _holding = true;

  @override
  void move(Offset p) {}

  @override
  void up() => _holding = false;
}

// ---------------------------------------------------------------------------
// MONDE 1 B (1500–2000 m) : Pression écrasante (barre horizontale)
// Glisse le curseur sur la barre horizontale pour suivre la zone verte très
// étroite qui t'esquive. Des bulles se forment en bas, montent vite à travers
// la barre et explosent au-dessus si tu ne les attrapes pas (perte de capture).
// Combat long (~15 s minimum même en restant parfait dans la zone verte).
// ---------------------------------------------------------------------------
class _PressureBubble {
  _PressureBubble(this.x);
  final double x; // 0.08..0.92 sur la barre
  double formAge = 0.0; // se forme pendant formDur
  double prog = 0.0; // 0 = bas -> 1 = sur la barre -> 1.55 = explosion au-dessus
  static const double formDur = 0.75;
  bool get formed => formAge >= formDur;
}

class _BubblePop {
  _BubblePop(this.x, this.good);
  final double x;
  final bool good;
  double age = 0.0;
}

class _AbyssPressureFight extends _HuntFight {
  _AbyssPressureFight(super.g, super.fish) {
    capture = 0.25;
  }

  final _rng = Random();
  double _target = 0.5;
  double _targetVel = 0.36;
  double _cursor = 0.5;
  double _zoneHalf = 0.095;
  double _invertTimer = 0.0;
  double _nextInvert = 8.0;
  double _evadeCd = 0.0;
  final List<_PressureBubble> _bubbles = [];
  final List<_BubblePop> _pops = [];
  double _bubbleSpawn = 0.9;

  bool get _inverted => _invertTimer > 0;
  int get _phase => capture < 0.48 ? 1 : (capture < 0.78 ? 2 : 3);

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    _evadeCd -= dt;

    // La zone verte est étroite et rétrécit continuellement sous la pression.
    final shrinkRate = _phase == 3 ? 0.011 : (_isApex ? 0.013 : 0.0085);
    _zoneHalf = max(_isApex ? 0.036 : 0.042, _zoneHalf - shrinkRate * dt);

    // Phase 2+ : brèves inversions gauche/droite (2 s).
    if (_phase >= 2) {
      if (_invertTimer > 0) {
        _invertTimer -= dt;
      } else {
        _nextInvert -= dt;
        if (_nextInvert <= 0) {
          _invertTimer = 2.0;
          _nextInvert = 7.0 + _rng.nextDouble() * 3.0;
          g._showBanner('Contrôles inversés !', 1.4, const Color(0xFFFF8A65));
        }
      }
    }

    // Bulles : se forment en bas, montent rapidement à travers la barre, explosent au-dessus si manquées.
    _bubbleSpawn -= dt;
    if (_bubbleSpawn <= 0 && _bubbles.length < 3) {
      _bubbleSpawn = _isApex ? 1.85 : 2.3;
      _bubbles.add(_PressureBubble(0.10 + _rng.nextDouble() * 0.80));
    }
    for (var i = _bubbles.length - 1; i >= 0; i--) {
      final b = _bubbles[i];
      if (!b.formed) {
        b.formAge += dt;
        continue;
      }
      b.prog += dt * (_isApex ? 1.15 : 0.95);
      // Attraper la bulle quand elle traverse la barre.
      if (b.prog >= 0.85 && b.prog <= 1.15 && (b.x - _cursor).abs() <= 0.095) {
        _zoneHalf = min(0.105, _zoneHalf + 0.025);
        capture = min(1.0, capture + 0.035);
        _pops.add(_BubblePop(b.x, true));
        _bubbles.removeAt(i);
        Feel.light();
        continue;
      }
      // Manquée : elle explose au-dessus de la barre et fait perdre de la capture.
      if (b.prog >= 1.55) {
        capture = max(0.0, capture - (_isApex ? 0.13 : 0.10));
        _zoneHalf = max(_isApex ? 0.036 : 0.042, _zoneHalf - 0.012);
        shake = 0.65;
        _pops.add(_BubblePop(b.x, false));
        _bubbles.removeAt(i);
        Feel.heavy();
      }
    }

    for (var i = _pops.length - 1; i >= 0; i--) {
      _pops[i].age += dt;
      if (_pops[i].age > 0.45) _pops.removeAt(i);
    }

    // La zone verte esquive activement le curseur.
    final baseSpeed = (_isApex ? 0.52 : 0.40) * (_phase == 3 ? 1.32 : (_phase == 2 ? 1.15 : 1.0));
    final diff = _target - _cursor;
    if (diff.abs() < 0.22 && _evadeCd <= 0) {
      _evadeCd = 0.38 + _rng.nextDouble() * 0.25;
      final dir = diff >= 0 ? 1.0 : -1.0;
      _targetVel = dir * baseSpeed * (1.2 + _rng.nextDouble() * 0.35);
      if ((_target <= 0.12 && dir < 0) || (_target >= 0.88 && dir > 0)) {
        _targetVel = -dir * baseSpeed * 1.4;
      }
    } else if (_rng.nextDouble() < dt * 1.1) {
      _targetVel = (_rng.nextBool() ? 1.0 : -1.0) * baseSpeed;
    }

    _target += _targetVel * dt;
    if (_target < 0.09) {
      _target = 0.09;
      _targetVel = baseSpeed * 1.15;
    } else if (_target > 0.91) {
      _target = 0.91;
      _targetVel = -baseSpeed * 1.15;
    }

    // Combat long (~15 s min) : progression mesurée dans la zone verte, perte nette dehors.
    final inZone = (_cursor - _target).abs() <= _zoneHalf;
    if (inZone) {
      capture += dt * (_isApex ? 0.045 : 0.052);
    } else {
      capture -= dt * (_isApex ? 0.105 : 0.080);
    }

    fish.y = startY - 30;
    fish.x = g.size.x / 2 + sin(t * 1.1) * g.size.x * 0.15;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final barW = min(340.0, w - 36);
    const barH = 44.0;
    final barX = w / 2 - barW / 2;
    final barY = h * 0.56;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(barX, barY, barW, barH), const Radius.circular(22));
    final spawnY = barY + 155;
    final explodeY = barY - 82;

    // Bulles : formation en bas, montée rapide à travers la barre.
    for (final b in _bubbles) {
      final px = barX + b.x * barW;
      if (!b.formed) {
        final k = (b.formAge / _PressureBubble.formDur).clamp(0.0, 1.0);
        // Anneau cible sur la barre pendant la formation.
        canvas.drawCircle(
          Offset(px, barY + barH / 2),
          8 + (1 - k) * 9,
          Paint()
            ..color = const Color(0xFF80DEEA).withValues(alpha: 0.25 + k * 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        final r = 4 + 10 * k;
        canvas.drawCircle(Offset(px, spawnY), r, Paint()..color = const Color(0xFF4DD0E1).withValues(alpha: 0.45 + k * 0.45));
        canvas.drawCircle(Offset(px, spawnY), r + 4,
            Paint()..color = const Color(0xFF80DEEA).withValues(alpha: (1 - k) * 0.6)..style = PaintingStyle.stroke..strokeWidth = 2);
      } else {
        final py = b.prog <= 1.0
            ? spawnY + (barY + barH / 2 - spawnY) * b.prog
            : (barY + barH / 2) + (explodeY - (barY + barH / 2)) * ((b.prog - 1.0) / 0.55);
        final danger = b.prog > 1.0;
        canvas.drawCircle(Offset(px, py), 13, Paint()..color = danger ? const Color(0xFFFF7043) : const Color(0xFF80DEEA));
        canvas.drawCircle(Offset(px - 3, py - 3), 3.5, Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.9));
      }
    }

    // Effets d'explosion (rouge = ratée au-dessus, vert = attrapée).
    for (final p in _pops) {
      final k = (p.age / 0.45).clamp(0.0, 1.0);
      final px = barX + p.x * barW;
      final py = p.good ? barY + barH / 2 : explodeY;
      canvas.drawCircle(
        Offset(px, py),
        14 + k * 34,
        Paint()
          ..color = (p.good ? const Color(0xFF69F0AE) : const Color(0xFFFF5252)).withValues(alpha: (1 - k) * 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * (1 - k * 0.6),
      );
    }

    // Barre horizontale de pression.
    canvas.drawRRect(rect, Paint()..color = const Color(0xCC0A1828));
    canvas.drawRRect(
        rect,
        Paint()
          ..color = _inverted ? const Color(0xFFFF7043) : const Color(0xFF4DD0E1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);

    // Zone verte étroite et fuyante.
    final tx = barX + _target * barW;
    final zw = _zoneHalf * 2 * barW;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(tx - zw / 2, barY + 4, zw, barH - 8), const Radius.circular(14)),
      Paint()..color = const Color(0xFF4CAF50).withValues(alpha: 0.82),
    );

    // Curseur du joueur.
    final cx = barX + _cursor * barW;
    final inZone = (_cursor - _target).abs() <= _zoneHalf;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(cx - 9, barY - 8, 18, barH + 16), const Radius.circular(9)),
      Paint()..color = _inverted ? const Color(0xFFFFAB91) : (inZone ? const Color(0xFF69F0AE) : const Color(0xFFFFD54F)),
    );

    _drawBar(canvas, w, '');
    g._text(
      canvas,
      _inverted ? 'CONTRÔLES INVERSÉS - Phase $_phase/3' : 'Suis la zone verte - Intercepte les bulles',
      Offset(w / 2, barY + barH + 26),
      size: 14,
      outline: true,
      center: true,
      color: _inverted ? const Color(0xFFFFAB91) : const Color(0xFF80DEEA),
    );
  }

  void _setCursorFrom(Offset p) {
    final w = g.size.x;
    final barW = min(340.0, w - 36);
    final barX = w / 2 - barW / 2;
    var norm = ((p.dx - barX) / barW).clamp(0.04, 0.96);
    if (_inverted) norm = 1.0 - norm;
    _cursor = norm;
  }

  @override
  void down(Offset p) => _setCursorFrom(p);

  @override
  void move(Offset p) => _setCursorFrom(p);

  @override
  void up() {}
}

// ---------------------------------------------------------------------------
// MONDE 2 A (1000–1500 m) : Briser la carapace
// Le boss fuit (3 éclats à toucher pour armer le harpon qui brise la carapace),
// puis phase vulnérable de 8 s en moulinet direct.
// ---------------------------------------------------------------------------
class _AbyssShellFight extends _HuntFight {
  _AbyssShellFight(super.g, super.fish) {
    capture = 0.25;
    _spawnShards();
  }

  final _rng = Random();
  bool _vulnerable = false;
  double _vulnTimer = 0;
  int _shardsHit = 0;
  bool _holding = false;
  final List<Offset> _shards = [];
  final List<Offset> _shardVel = [];

  void _spawnShards() {
    _shards.clear();
    _shardVel.clear();
    _shardsHit = 0;
    final w = g.size.x, h = g.size.y;
    for (var i = 0; i < 3; i++) {
      final a = i * (2 * pi / 3) + _rng.nextDouble() * 0.5;
      _shards.add(Offset(w / 2 + cos(a) * 95, h * 0.48 + sin(a) * 75));
      _shardVel.add(Offset((_rng.nextDouble() - 0.5) * 90, (_rng.nextDouble() - 0.5) * 90));
    }
  }

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    final w = g.size.x, h = g.size.y;
    if (_vulnerable) {
      _vulnTimer -= dt;
      capture += dt * (_holding ? 0.26 : -0.05);
      if (_vulnTimer <= 0) {
        _vulnerable = false;
        _spawnShards();
        g._showBanner('La carapace se reforme !', 1.5, const Color(0xFFFFB74D));
      }
    } else {
      capture -= dt * (_isApex ? 0.045 : 0.032);
      for (var i = 0; i < _shards.length; i++) {
        var p = _shards[i] + _shardVel[i] * dt;
        var v = _shardVel[i];
        if (p.dx < 45 || p.dx > w - 45) v = Offset(-v.dx, v.dy);
        if (p.dy < h * 0.22 || p.dy > h * 0.78) v = Offset(v.dx, -v.dy);
        _shards[i] = Offset(p.dx.clamp(45, w - 45), p.dy.clamp(h * 0.22, h * 0.78));
        _shardVel[i] = v;
      }
    }

    fish.y = startY - 30;
    fish.x = w / 2 + sin(t * (_vulnerable ? 2.5 : 1.1)) * w * 0.14;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    _drawBar(canvas, w, '');
    if (_vulnerable) {
      g._text(canvas, 'CARAPACE BRISÉE ! Maintiens (${_vulnTimer.ceil()} s)', Offset(w / 2, h * 0.25),
          size: 16, outline: true, center: true, color: const Color(0xFFFFD54F));
      final barW = min(240.0, w * 0.68);
      final r = Rect.fromLTWH(w / 2 - barW / 2, h * 0.52, barW, 24);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(12)), Paint()..color = const Color(0xAA000000));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.top, r.width * (_vulnTimer / 8.0).clamp(0.0, 1.0), r.height),
            const Radius.circular(12)),
        Paint()..color = const Color(0xFF4CAF50),
      );
    } else {
      g._text(canvas, 'Brise les 3 éclats de carapace ($_shardsHit/3)', Offset(w / 2, h * 0.24),
          size: 15.5, outline: true, center: true, color: const Color(0xFFFFCC80));
      for (final s in _shards) {
        canvas.drawCircle(s, 26, Paint()..color = const Color(0xFFFF9800).withValues(alpha: 0.9));
        canvas.drawCircle(s, 26, Paint()..color = const Color(0xFFFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 3);
      }
    }
  }

  @override
  void down(Offset p) {
    _holding = true;
    if (_vulnerable) return;
    for (var i = _shards.length - 1; i >= 0; i--) {
      if ((p - _shards[i]).distance <= 40) {
        _shards.removeAt(i);
        _shardVel.removeAt(i);
        _shardsHit++;
        capture = min(0.95, capture + 0.08);
        Feel.medium();
        if (_shards.isEmpty) {
          _vulnerable = true;
          _vulnTimer = 8.0;
          g._showBanner('Harpon ! Maintiens pour mouliner !', 1.8, const Color(0xFF69F0AE));
        }
        break;
      }
    }
  }

  @override
  void move(Offset p) {}

  @override
  void up() => _holding = false;
}

// ---------------------------------------------------------------------------
// MONDE 2 B (1500–2000 m) : Évolution en direct
// Le boss évolue 2 fois : Jeune (barre inversée) → Adulte (barre rapide) →
// Ultime (icônes bleues à attraper / rouges à esquiver).
// ---------------------------------------------------------------------------
class _AbyssEvolutionFight extends _HuntFight {
  _AbyssEvolutionFight(super.g, super.fish) {
    capture = 0.28;
  }

  final _rng = Random();
  bool _holding = false;
  double _cursor = 0.5;
  double _target = 0.5;
  double _targetVel = 0.30;
  int _lastStage = 0;
  final List<(Offset pos, Offset vel, bool good)> _orbs = [];
  double _orbTimer = 0.6;

  int get _stage => capture < 0.36 ? 0 : (capture < 0.68 ? 1 : 2);

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    final w = g.size.x, h = g.size.y;

    final st = _stage;
    if (st != _lastStage) {
      _lastStage = st;
      Feel.heavy();
      g._showBanner(
        st == 1 ? 'Évolution : Forme Adulte !' : 'Évolution : Forme Ultime !',
        1.7,
        const Color(0xFFFFD54F),
      );
      if (st == 2) {
        _orbs.clear();
        _orbTimer = 0.4;
      }
    }

    if (st < 2) {
      final inv = st == 0;
      final dir = inv ? (_holding ? 1.0 : -1.0) : (_holding ? -1.0 : 1.0);
      _cursor = (_cursor + dir * (st == 1 ? 0.78 : 0.62) * dt).clamp(0.06, 0.94);
      _target += _targetVel * dt * (st == 1 ? 1.35 : 1.0);
      if (_target < 0.14 || _target > 0.86) _targetVel = -_targetVel;
      _target = _target.clamp(0.14, 0.86);
      if ((_cursor - _target).abs() <= 0.13) {
        capture += dt * 0.18;
      } else {
        capture -= dt * (_isApex ? 0.08 : 0.055);
      }
    } else {
      capture -= dt * (_isApex ? 0.05 : 0.032);
      _orbTimer -= dt;
      if (_orbTimer <= 0 && _orbs.length < 7) {
        _orbTimer = 0.85;
        final good = _rng.nextDouble() < 0.55;
        final side = _rng.nextBool();
        _orbs.add((
          Offset(side ? 24 : w - 24, h * (0.28 + _rng.nextDouble() * 0.45)),
          Offset((side ? 1 : -1) * (105 + _rng.nextDouble() * 65), (_rng.nextDouble() - 0.5) * 40),
          good,
        ));
      }
      for (var i = _orbs.length - 1; i >= 0; i--) {
        final (pos, vel, good) = _orbs[i];
        final np = pos + vel * dt;
        if (np.dx < -40 || np.dx > w + 40) {
          _orbs.removeAt(i);
        } else {
          _orbs[i] = (np, vel, good);
        }
      }
    }

    fish.y = startY - 30;
    fish.x = w / 2 + sin(t * (1 + st * 0.6)) * w * 0.14;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    _drawBar(canvas, w, '');
    final st = _stage;
    if (st < 2) {
      final barW = 38.0;
      final barH = min(360.0, h * 0.48);
      final barX = w / 2 - barW / 2;
      final barY = h * 0.28;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(barX, barY, barW, barH), const Radius.circular(18)),
          Paint()..color = const Color(0xCC0D1B2A));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(barX + 4, barY + (_target - 0.13) * barH, barW - 8, 0.26 * barH), const Radius.circular(12)),
        Paint()..color = const Color(0xFF4CAF50).withValues(alpha: 0.78),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(barX - 8, barY + _cursor * barH - 8, barW + 16, 16), const Radius.circular(8)),
        Paint()..color = st == 0 ? const Color(0xFFFFAB91) : const Color(0xFFFFD54F),
      );
      g._text(
        canvas,
        st == 0 ? 'Forme 1/3 : Jeune (inversé)' : 'Forme 2/3 : Adulte (rapide)',
        Offset(w / 2, barY - 24),
        size: 15.5,
        outline: true,
        center: true,
        color: const Color(0xFFFFFFFF),
      );
    } else {
      g._text(canvas, 'Forme 3/3 : Touche le BLEU, évite le ROUGE', Offset(w / 2, h * 0.22),
          size: 15, outline: true, center: true, color: const Color(0xFF80D8FF));
      for (final (pos, _, good) in _orbs) {
        canvas.drawCircle(pos, 24, Paint()..color = good ? const Color(0xFF29B6F6) : const Color(0xFFEF5350));
        canvas.drawCircle(pos, 24, Paint()..color = const Color(0xFFFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 2.5);
      }
    }
  }

  @override
  void down(Offset p) {
    _holding = true;
    if (_stage < 2) return;
    for (var i = _orbs.length - 1; i >= 0; i--) {
      final (pos, _, good) = _orbs[i];
      if ((p - pos).distance <= 38) {
        _orbs.removeAt(i);
        if (good) {
          capture = min(1.0, capture + 0.11);
          Feel.light();
        } else {
          capture = max(0.0, capture - 0.12);
          shake = 0.7;
          Feel.heavy();
        }
        break;
      }
    }
  }

  @override
  void move(Offset p) {}

  @override
  void up() => _holding = false;
}

// ---------------------------------------------------------------------------
// MONDE 4 A (1000–1500 m) : Constellation de mémoire
// Les étoiles numérotées s'affichent 2 s puis disparaissent ; relier dans
// l'ordre de mémoire. Phase 2 : clignotement. Phase 3 : ordre miroir.
// ---------------------------------------------------------------------------
class _AbyssMemoryConstellationFight extends _HuntFight {
  _AbyssMemoryConstellationFight(super.g, super.fish) {
    capture = 0.2;
    _newWave();
  }

  final _rng = Random();
  final List<Offset> _stars = [];
  int _nextIdx = 0;
  double _revealTimer = 2.0;
  int _wave = 0;

  int get _phase => _wave < 1 ? 1 : (_wave < 2 ? 2 : 3);
  int get _count => min(6, 4 + _wave);

  void _newWave() {
    _stars.clear();
    _nextIdx = 0;
    _revealTimer = _phase == 1 ? 2.0 : 1.7;
    final w = g.size.x, h = g.size.y;
    for (var i = 0; i < _count; i++) {
      final a = (i / _count) * 2 * pi + _rng.nextDouble() * 0.4;
      final r = min(w * 0.30, 125.0) * (0.65 + _rng.nextDouble() * 0.4);
      _stars.add(Offset(w / 2 + cos(a) * r, h * 0.50 + sin(a) * r));
    }
  }

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    if (_revealTimer > 0) _revealTimer -= dt;
    capture -= dt * (_revealTimer > 0 ? 0.01 : (_isApex ? 0.036 : 0.022));
    fish.y = startY - 30;
    fish.x = g.size.x / 2 + sin(t * 0.8) * g.size.x * 0.12;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    _drawBar(canvas, w, '');
    final showNumbers = _revealTimer > 0;
    g._text(
      canvas,
      showNumbers
          ? 'Mémorise la constellation (${_revealTimer.toStringAsFixed(1)} s)'
          : 'Relie de mémoire : étoile ${_nextIdx + 1}/${_stars.length}',
      Offset(w / 2, h * 0.24),
      size: 15.5,
      outline: true,
      center: true,
      color: const Color(0xFF80D8FF),
    );
    for (var i = 0; i < _stars.length; i++) {
      final s = _stars[i];
      final done = i < _nextIdx;
      final blinkHide = _phase == 2 && showNumbers && (sin(t * 14 + i) < -0.2);
      canvas.drawCircle(
        s,
        done ? 14 : 22,
        Paint()..color = done ? const Color(0xFF4CAF50) : const Color(0xFF1A237E).withValues(alpha: 0.9),
      );
      canvas.drawCircle(
        s,
        done ? 14 : 22,
        Paint()
          ..color = done ? const Color(0xFF69F0AE) : const Color(0xFFFFD54F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      if ((showNumbers && !blinkHide) || done) {
        final label = _phase == 3 ? '${_stars.length - i}' : '${i + 1}';
        g._text(canvas, label, s, size: 16, outline: true, center: true, color: const Color(0xFFFFFFFF));
      }
    }
  }

  @override
  void down(Offset p) {
    if (_revealTimer > 0) return;
    final targetIdx = _phase == 3 ? (_stars.length - 1 - _nextIdx) : _nextIdx;
    if (targetIdx < 0 || targetIdx >= _stars.length) return;
    if ((p - _stars[targetIdx]).distance <= 40) {
      _nextIdx++;
      capture = min(1.0, capture + 0.12);
      Feel.light();
      if (_nextIdx >= _stars.length) {
        _wave++;
        capture = min(1.0, capture + 0.12);
        if (capture < 1.0) _newWave();
      }
    } else {
      capture = max(0.0, capture - 0.10);
      shake = 0.6;
      Feel.heavy();
    }
  }

  @override
  void move(Offset p) {}

  @override
  void up() {}
}

// ---------------------------------------------------------------------------
// MONDE 4 B (1500–2000 m) : Expansion et Big Crunch
// Alterne Expansion (étoiles s'écartent vers l'extérieur) et Big Crunch
// (gravité attire tout vers le centre : esquive et collecte).
// ---------------------------------------------------------------------------
class _AbyssBigCrunchFight extends _HuntFight {
  _AbyssBigCrunchFight(super.g, super.fish) {
    capture = 0.25;
  }

  final _rng = Random();
  bool _crunch = false;
  double _phaseTimer = 4.2;
  double _playerAngle = 0;
  double _playerDist = 110;
  Offset? _dragPos;
  final List<(double angle, double dist, bool hazard)> _bodies = [];
  double _spawnT = 0.3;

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    final w = g.size.x, h = g.size.y;
    final center = Offset(w / 2, h * 0.50);

    _phaseTimer -= dt;
    if (_phaseTimer <= 0) {
      _crunch = !_crunch;
      _phaseTimer = _crunch ? 3.8 : 4.2;
      g._showBanner(
        _crunch ? 'BIG CRUNCH ! Éloigne-toi du cœur' : 'EXPANSION ! Attrape les étoiles',
        1.5,
        _crunch ? const Color(0xFFFF7043) : const Color(0xFF80D8FF),
      );
    }

    if (_dragPos != null) {
      final d = _dragPos! - center;
      _playerAngle = atan2(d.dy, d.dx);
      _playerDist = d.distance.clamp(28.0, min(w * 0.43, 175.0));
    } else if (_crunch) {
      // Gravité du Big Crunch qui attire doucement vers le cœur.
      _playerDist = max(24.0, _playerDist - 36 * dt);
    }

    final playerPos = center + Offset(cos(_playerAngle), sin(_playerAngle)) * _playerDist;
    if (_playerDist < 36) {
      capture -= dt * 0.22;
      shake = 0.4;
    }

    _spawnT -= dt;
    if (_spawnT <= 0 && _bodies.length < 10) {
      _spawnT = _isApex ? 0.55 : 0.72;
      final hazard = _rng.nextDouble() < (_crunch ? 0.55 : 0.35);
      _bodies.add((_rng.nextDouble() * 2 * pi, _crunch ? 165.0 : 40.0, hazard));
    }

    for (var i = _bodies.length - 1; i >= 0; i--) {
      final (a, d, haz) = _bodies[i];
      final nd = _crunch ? d - 78 * dt : d + 72 * dt;
      final na = a + (haz ? 0.9 : 0.4) * dt;
      final bp = center + Offset(cos(na), sin(na)) * nd;
      if ((bp - playerPos).distance < 28) {
        _bodies.removeAt(i);
        if (haz) {
          capture = max(0.0, capture - 0.14);
          shake = 0.8;
          Feel.heavy();
        } else {
          capture = min(1.0, capture + 0.13);
          Feel.light();
        }
        continue;
      }
      if (nd < 20 || nd > 205) {
        _bodies.removeAt(i);
      } else {
        _bodies[i] = (na, nd, haz);
      }
    }

    fish.y = startY - 30;
    fish.x = w / 2 + sin(t) * w * 0.12;
    _checkEnd();
  }

  @override
  void render(Canvas canvas, double w, double h) {
    _drawBar(canvas, w, '');
    final center = Offset(w / 2, h * 0.50);
    // Singularité centrale.
    canvas.drawCircle(
      center,
      _crunch ? 34 + sin(t * 10) * 4 : 26,
      Paint()..color = _crunch ? const Color(0xFFD50000) : const Color(0xFF4A148C),
    );
    canvas.drawCircle(
      center,
      _crunch ? 34 : 26,
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.7)..style = PaintingStyle.stroke..strokeWidth = 2.5,
    );

    for (final (a, d, haz) in _bodies) {
      final bp = center + Offset(cos(a), sin(a)) * d;
      canvas.drawCircle(bp, haz ? 13 : 12, Paint()..color = haz ? const Color(0xFFFF5252) : const Color(0xFFFFD54F));
    }

    final playerPos = center + Offset(cos(_playerAngle), sin(_playerAngle)) * _playerDist;
    canvas.drawCircle(playerPos, 15, Paint()..color = const Color(0xFF4FC3F7));
    canvas.drawCircle(playerPos, 15, Paint()..color = const Color(0xFFFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 2.5);

    g._text(
      canvas,
      _crunch ? 'BIG CRUNCH (${_phaseTimer.ceil()} s)' : 'EXPANSION (${_phaseTimer.ceil()} s)',
      Offset(w / 2, h * 0.23),
      size: 16,
      outline: true,
      center: true,
      color: _crunch ? const Color(0xFFFFAB91) : const Color(0xFF80D8FF),
    );
  }

  @override
  void down(Offset p) => _dragPos = p;

  @override
  void move(Offset p) => _dragPos = p;

  @override
  void up() => _dragPos = null;
}
