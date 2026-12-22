part of 'dive_game.dart';

// Le sonar et la porte servent aux boss errants ; les deux autres aux boss engloutis de la mer astrale.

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

  late final _rng = g.rng;
  double _target = 0.5;
  double _targetVel = 0.42;
  double _cursor = 0.5;
  bool _holding = false;
  double _pingTimer = 0.15;
  double _pingAge = 9.0;
  double _vibTimer = 0.0;

  int _phase = 1;
  @override
  int get _currentPhase => _phase;
  @override
  int get _totalPhases => 2;
  @override
  double get _barFill => capture;

  double get _zoneHalf => _phase == 1 ? (_isApex ? 0.130 : 0.155) : (_isApex ? 0.062 : 0.075);
  double get _revealDur => _phase == 1 ? 0.30 : 0.23;

  double _speedFactor = 1.0;

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.5);
    _pingAge += dt;
    _pingTimer -= dt;
    _vibTimer -= dt;

    if (_pingTimer <= 0) {
      _pingTimer = _phase == 2 ? 0.92 : 1.08;
      _pingAge = 0;
      Feel.light();
    }

    // Ne fait jamais demi-tour tant qu'il ne touche pas un bord ; au rebond, il change de direction et de vitesse.
    final baseSpeed = (_isApex ? 0.432 : 0.32) * (_phase == 2 ? 1.24 : 1.0);
    final dir = _targetVel >= 0 ? 1.0 : -1.0;
    _targetVel = dir * baseSpeed * _speedFactor;

    _target += _targetVel * dt;
    if (_target <= 0.09) {
      _target = 0.09;
      _speedFactor = 0.72 + _rng.nextDouble() * 0.65;
      _targetVel = baseSpeed * _speedFactor;
    } else if (_target >= 0.91) {
      _target = 0.91;
      _speedFactor = 0.72 + _rng.nextDouble() * 0.65;
      _targetVel = -baseSpeed * _speedFactor;
    }

    // Curseur du joueur (maintenir = monter, relâcher = descendre).
    final speed = _isApex ? 0.78 : 0.72;
    _cursor = (_cursor + (_holding ? -speed : speed * 0.85) * dt).clamp(0.05, 0.95);

    final inZone = (_cursor - _target).abs() <= _zoneHalf;
    if (inZone) {
      capture += dt * (_isApex ? 0.21 : 0.25);
      if (_vibTimer <= 0) {
        _vibTimer = 0.16;
        Feel.light();
      }
    } else {
      capture -= dt * (_isApex ? 0.085 : 0.062);
    }

    // Fin de la phase 1 : la barre revient à 25 % en changeant de couleur (orange).
    if (_phase == 1 && capture >= 1.0) {
      _phase = 2;
      capture = 0.25;
      _triggerPhaseAnim(2);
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
    const barW = 42.0;
    final barH = min(560.0, h * 0.68);
    final barX = w / 2 - barW / 2;
    final barY = h * 0.21;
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

    _drawBar(canvas, w, tr('Suis les échos du sonar', 'Follow the sonar echoes'));
  }

  @override
  void down(Offset p) => _holding = true;

  @override
  void move(Offset p) {}

  @override
  void up() => _holding = false;
}

// ---------------------------------------------------------------------------
// MONDE 2 A (1000–1500 m) : La Porte (2 phases)
// Le boss (taille ×3) charge fluidement vers la porte blindée.
// Phase 1 (3 assauts) : chrono visible qui accélère (3,0 → 2,6 → 2,2 s).
// Phase 2 (4 assauts) : chrono caché, il faut garder le rythme !
// Si la porte est fermée à temps : il cogne puis recule fluidement.
// Si on loupe : gros flash rouge, il traverse la porte et on perd.
// ---------------------------------------------------------------------------
class _AbyssShellFight extends _HuntFight {
  _AbyssShellFight(super.g, super.fish) {
    capture = 0.0;
    _period = _isApex ? 2.6 : 3.0;
    _timer = _period;
  }

  int _phase = 1;
  int _hits = 0;
  int get _phaseGoal => _phase == 1 ? 3 : 4;
  double _period = 3.0;
  double _timer = 3.0;
  double _doorCloseAnim = 0.0;
  double _bossProg = 0.0; // 0 = au fond, 1 = sur la porte, 1.45 = traversé
  double _hitPause = 0.0;
  bool _returning = false;
  bool _failed = false;
  double _failAnim = 0.0;
  double _failFlash = 0.0;
  String _failMsg = '';
  double _openDelay = 0.45;

  bool get _showTimer => _phase == 1;
  double get _earlyWin => _isApex ? 0.34 : 0.42;
  double get _lateWin => _isApex ? 0.22 : 0.30;

  @override
  int get _currentPhase => _phase;
  @override
  int get _totalPhases => 2;
  @override
  double get _barFill => (_hits / _phaseGoal).clamp(0.0, 1.0);

  @override
  void onSecondChance() {
    _failed = false;
    _failAnim = 0;
    _failFlash = 0;
    _failMsg = '';
    _returning = true;
    _hitPause = 0;
    _timer = _period;
    _openDelay = 0.4;
  }

  void _triggerFail(String msg) {
    if (_failed) return;
    _failed = true;
    _failAnim = 0.75;
    _failFlash = 1.0;
    _failMsg = msg;
    _returning = false;
    shake = 1.0;
    Feel.heavy();
    Feel.play(Sfx.echappe);
  }

  @override
  void update(double dt) {
    t += dt;
    shake = max(0, shake - dt * 2.4);
    if (_doorCloseAnim > 0) _doorCloseAnim = max(0, _doorCloseAnim - dt * 2.5);
    if (_failFlash > 0) _failFlash = max(0, _failFlash - dt * 1.45);
    if (_openDelay > 0) {
      _openDelay -= dt;
      return;
    }

    if (_failed) {
      // Le boss fonce à travers la porte vers le joueur.
      _bossProg = min(1.50, _bossProg + dt * 3.8);
      _failAnim -= dt;
      if (_failAnim <= 0) {
        capture = 0;
        _checkEnd();
      }
      return;
    }

    if (_hitPause > 0) {
      _hitPause -= dt;
      return;
    }

    _timer -= dt;

    // Mouvement fluide du boss : il ne se téléporte plus !
    if (_returning) {
      // Après avoir cogné la porte fermée, il recule rapidement mais fluidement vers le fond.
      _bossProg = max(0.0, _bossProg - dt * 2.1);
      if (_bossProg <= 0.01) _returning = false;
    } else if (_timer <= 0.85) {
      // Dernières 0,85 s : charge rapide et fluide vers la porte (courbe easeIn).
      final u = ((0.85 - _timer) / 0.85).clamp(0.0, 1.0);
      final targetProg = u * u;
      if (targetProg > _bossProg) {
        _bossProg = min(1.0, _bossProg + (targetProg - _bossProg) * min(1.0, dt * 18));
      }
    } else {
      // En attente au fond.
      _bossProg = max(0.0, _bossProg - dt * 1.4);
    }

    // Fenêtre d'échec si la porte n'est pas fermée à temps.
    if (_timer < -_lateWin) {
      _triggerFail(tr('TROP TARD ! Il a forcé la porte !', 'TOO LATE! It broke through the door!'));
    }
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final doorY = h * 0.58;
    final startBossY = h * 0.27;
    final bossY = startBossY + _bossProg * (doorY - startBossY - 12);
    final bossScale = 1.0 + _bossProg * 0.32;

    // Arrière-plan sombre.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = const Color(0x66060D12));

    // Boss ÉNORME (×3) qui charge fluidement vers la porte !
    canvas.save();
    canvas.translate(w / 2 + sin(t * 2.2) * (1.0 - _bossProg.clamp(0.0, 1.0)) * 8, bossY);
    canvas.scale(bossScale);
    g._drawBossFish(canvas, fish.s, Offset.zero, length: min(w * 1.12, 430), dir: 1, wobble: t * 5.5, showMouth: true);
    canvas.restore();

    // Porte blindée horizontale : ouverte ou claquée.
    final closed = _doorCloseAnim > 0.1;
    final gap = closed ? 0.0 : (w * 0.36);
    final doorPaint = Paint()..color = closed ? const Color(0xFFFFD54F) : const Color(0xFF455A64);
    final strokePaint = Paint()
      ..color = closed ? const Color(0xFFFFFFFF) : const Color(0xFF90A4AE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final leftDoor = Rect.fromLTWH(-6, doorY - 18, w / 2 - gap + 6, 36);
    final rightDoor = Rect.fromLTWH(w / 2 + gap, doorY - 18, w / 2 - gap + 6, 36);
    canvas.drawRRect(RRect.fromRectAndRadius(leftDoor, const Radius.circular(8)), doorPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(leftDoor, const Radius.circular(8)), strokePaint);
    canvas.drawRRect(RRect.fromRectAndRadius(rightDoor, const Radius.circular(8)), doorPaint);
    canvas.drawRRect(RRect.fromRectAndRadius(rightDoor, const Radius.circular(8)), strokePaint);

    // Indication centrale.
    final inWindow = _timer <= _earlyWin && _timer >= -_lateWin;
    final pulse = 0.5 + 0.5 * sin(t * 14);
    if (_showTimer) {
      final shown = max(0.0, _timer);
      g._text(
        canvas,
        shown <= 0.38 ? tr('FERME !', 'CLOSE!') : '${shown.toStringAsFixed(1).dec} s',
        Offset(w / 2, doorY - 4),
        size: shown <= 0.38 ? 36 : 32,
        outline: true,
        center: true,
        color: inWindow ? const Color(0xFFFFEB3B) : const Color(0xFFFFFFFF),
      );
    } else {
      g._text(
        canvas,
        tr('COMPTE DANS TA TÊTE !', 'COUNT IN YOUR HEAD!'),
        Offset(w / 2, doorY - 2),
        size: 16,
        outline: true,
        center: true,
        color: const Color(0xFFFFCC80).withValues(alpha: 0.72 + pulse * 0.28),
      );
    }

    // Bouton visuel côté joueur (bas).
    final btn = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h * 0.78), width: 215, height: 58), const Radius.circular(18));
    canvas.drawRRect(btn, Paint()..color = closed ? const Color(0xFF2E7D32) : const Color(0xFFD84315));
    canvas.drawRRect(btn, Paint()..color = const Color(0xFFFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 2.5);
    g._text(canvas, tr('FERMER LA PORTE', 'CLOSE THE DOOR'), Offset(w / 2, h * 0.78 - 2), size: 17, outline: true, center: true, color: const Color(0xFFFFFFFF));

    // Gros flash rouge bien visible quand on se loupe !
    if (_failFlash > 0.02 || _failed) {
      final a = _failed ? max(0.45, _failFlash * 0.72) : _failFlash * 0.72;
      canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = Color.fromRGBO(210, 20, 20, a));
      if (_failMsg.isNotEmpty) {
        g._text(canvas, _failMsg, Offset(w / 2, h * 0.44),
            size: 26, outline: true, center: true, color: const Color(0xFFFFFFFF));
      }
    }

    _drawBar(
      canvas,
      w,
      _showTimer
          ? tr('Phase 1 : ferme quand le chrono atteint 0 !', 'Phase 1: close when the timer hits 0!')
          : tr('Phase 2 : sans chrono, garde le rythme !', 'Phase 2: no timer, keep the rhythm!'),
    );
  }

  @override
  void down(Offset p) {
    if (_openDelay > 0 || _failed) return;
    _doorCloseAnim = 1.0;
    if (_timer <= _earlyWin && _timer >= -_lateWin) {
      _hits++;
      _bossProg = 0.96; // il cogne contre la porte fermée
      _hitPause = 0.14; // bref impact sur la porte
      _returning = true; // puis il recule fluidement vers le fond
      shake = 0.55;
      Feel.heavy();
      Feel.play(Sfx.rebond);
      g._floaters.add(_Floater(tr('Bloquée !', 'Blocked!'), g.size.x / 2, g.size.y * 0.52, const Color(0xFF69F0AE), big: true));
      if (_hits >= _phaseGoal) {
        if (_phase == 1) {
          _phase = 2;
          _hits = 0;
          _period = _isApex ? 1.90 : 2.20;
          _triggerPhaseAnim(2);
        } else {
          capture = 1.0;
          _checkEnd();
          return;
        }
      } else {
        // Accélération progressive à chaque coup réussi.
        final step = _phase == 1 ? (_isApex ? 0.35 : 0.40) : (_isApex ? 0.20 : 0.24);
        _period = max(_isApex ? 1.30 : 1.50, _period - step);
      }
      _timer = _period;
    } else {
      _triggerFail(_timer > _earlyWin ? tr('TROP TÔT !', 'TOO EARLY!') : tr('TROP TARD !', 'TOO LATE!'));
    }
  }

  @override
  void move(Offset p) {}

  @override
  void up() {}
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

  late final _rng = g.rng;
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
          ? tr('Mémorise la constellation (${_revealTimer.toStringAsFixed(1)} s)', 'Memorize the constellation (${_revealTimer.toStringAsFixed(1)} s)')
          : tr('Relie de mémoire : étoile ${_nextIdx + 1}/${_stars.length}', 'Link from memory: star ${_nextIdx + 1}/${_stars.length}'),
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

  late final _rng = g.rng;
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
        _crunch ? tr('BIG CRUNCH ! Éloigne-toi du cœur', 'BIG CRUNCH! Get away from the core') : tr('EXPANSION ! Attrape les étoiles', 'EXPANSION! Catch the stars'),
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

