part of 'dive_game.dart';

/// Avant chaque combat de boss, seul à bord : rien ne tourne (ni air, ni barre, ni chrono de l'étoile) tant qu'on
/// n'a pas touché. La première fois, l'écran est noir, on ne voit que la consigne ; au toucher elle monte à sa
/// place, sous la jauge de capture, et le combat commence. Ensuite, plus d'écran noir : on voit le jeu figé et prêt,
/// la consigne déjà sous la jauge, et « Touche pour lancer » au milieu (Romain, 27/12 : le noir cassait
/// l'immersion). Contre les orques, la première fois, on apprend d'abord à reconnaître le leurre, sans danger.
class _Brief {
  _Brief(this.key, {required this.seen, required this.lesson}) : step = lesson ? 1 : 0;

  /// Sous quelle clé retenir qu'on l'a lue.
  final String key;

  final bool seen;
  final bool lesson;

  /// Déjà lue : le jeu reste visible, et le toucher lance le combat aussitôt.
  bool get live => seen && !lesson;

  /// Leçon des orques : 1, 2, 3, puis 0 (la consigne seule).
  int step;

  /// Depuis l'ouverture de l'écran ou de l'étape.
  double time = 0;

  /// Montée de la consigne (-1 : on attend encore le toucher).
  double rise = -1;

  /// Leçon : le vrai cercle est-il à gauche ; ce qu'on vient de rater, et depuis quand.
  bool realLeft = true;
  String? error;
  double errorTime = 0;

  /// Un toucher du pouce qui pêchait ne doit pas passer l'écran.
  double get wait => live ? 0.3 : 0.7;
  static const riseTime = 0.6;
}

extension BossBriefing on DiveGame {
  static const orcaLesson = 'lecon_orque';

  void _openBrief(Species s) {
    final key = 'b_${s.id}';
    _brief = _Brief(
      key,
      seen: stats.cards.known.contains(s.id) || stats.cards.bossTutosSeen.contains(key) || _bossTutosTaught.contains(key),
      lesson: s.id == 'boss_orque' && !stats.apexMode && !stats.cards.bossTutosSeen.contains(orcaLesson) && !_bossTutosTaught.contains(orcaLesson),
    );
    bannerTime = 0;
    _tapAt = -1;
  }

  /// Le combat vient d'être créé. Jeu visible : il se met en place, sans que rien n'avance ni ne se dévoile.
  void _readyBrief() {
    final b = _brief;
    if (b == null) return;
    bannerTime = 0;
    if (!b.live) return;
    _share.head['armed'] = 1;
    _boss!
      ..arm()
      ..update(0);
  }

  void _updateBrief(double dt) {
    final b = _brief!;
    // Un équipier arrive : on ne fait attendre personne.
    if (helpers.isNotEmpty) return _closeBrief();
    b.time += dt;
    if (b.errorTime > 0) b.errorTime -= dt;
    if (b.rise >= 0) {
      b.rise += dt;
      if (b.rise >= _Brief.riseTime) _closeBrief();
    }
  }

  /// La consigne commence à monter : les combats qui attendaient un premier appui l'ont eu.
  void _startRise(_Brief b) {
    b.rise = 0;
    _share.head['armed'] = 1;
    _boss?.arm();
  }

  void _closeBrief() {
    final b = _brief!;
    if (b.rise < 0 && !b.live) _startRise(b);
    _bossTutosTaught.add(b.key);
    _brief = null;
    // L'écran a déjà annoncé le combat : pas de bandeau par-dessus.
    bannerTime = 0;
  }

  void _tapBrief(Offset p) {
    final b = _brief!;
    if (b.rise >= 0) return;
    if (b.step > 0) return _tapLesson(b, p);
    if (b.time < b.wait) return;
    Feel.light();
    if (b.live) return _closeBrief();
    _startRise(b);
  }

  // --- La leçon des orques ---

  Offset _lessonSpot(bool left) => Offset(size.x * (left ? 0.27 : 0.73), size.y * 0.54);

  /// Étape 1 : cercles immobiles. Ensuite ils se resserrent comme au combat, en boucle.
  double _lessonRing(_Brief b) => b.step == 1 ? 0.6 : (b.time % 2.4) / 2.4;

  void _tapLesson(_Brief b, Offset p) {
    if (b.time < 0.5) return;
    final onReal = (p - _lessonSpot(b.realLeft)).distance < 70;
    final onFake = (p - _lessonSpot(!b.realLeft)).distance < 70;
    if (!onReal && !onFake) return;
    void fail(String why) {
      b.error = why;
      b.errorTime = 1.6;
      Feel.heavy();
    }

    if (onFake) return fail(tr('Non : son cercle est fêlé !', 'No: its circle is cracked!'));
    if (b.step > 1 && _lessonRing(b) < _BossFight.perfectFrom) return fail(tr('Trop tôt : attends l\'or', 'Too early: wait for gold'));
    Feel.medium();
    Feel.play(Sfx.ferre, volume: 0.6);
    b.error = null;
    b.errorTime = 0;
    b.time = 0;
    if (b.step == 3) {
      b.step = 0;
      _startRise(b);
      _bossTutosTaught.add(orcaLesson);
      return;
    }
    b.step++;
    // Le vrai change de côté.
    b.realLeft = b.step == 2 ? false : rng.nextBool();
  }

  // --- Dessin ---

  void _drawBrief(Canvas canvas, double w, double h) {
    final b = _brief!;
    if (b.live) return _drawReady(canvas, b, w, h);
    final q = b.rise < 0 ? 0.0 : Curves.easeInOutCubic.transform(min(1.0, b.rise / _Brief.riseTime));
    canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = Color.fromRGBO(0, 4, 10, 1 - q));
    if (b.step > 0) return _drawLesson(canvas, b, w, h);
    if (q < 1) _drawBriefBoss(canvas, b, w, h, 1 - q);

    // La consigne, grosse au milieu, puis à sa place sous la jauge.
    final name = _foe?.name ?? '';
    if (q < 1) {
      _text(canvas, name, Offset(w / 2, h * 0.3), size: 20, center: true, color: Color.fromRGBO(255, 138, 101, 1 - q));
    }
    final text = _boss!.brief;
    final size = 34.0 - (34.0 - _BossFight.hintSize) * q;
    final width = w - 40;
    final middle = h * 0.4, under = _BossFight.hintTop;
    _text(canvas, text, Offset(w / 2, middle + (under - middle) * q), size: size, bold: true, outline: true, center: true, maxWidth: width);
    if (b.rise < 0 && b.time >= b.wait) {
      final blink = (sin(b.time * 5) + 1) / 2;
      _text(canvas, tr('Touche pour commencer', 'Tap to start'), Offset(w / 2, h * 0.72), size: 17, center: true,
          color: Color.fromRGBO(255, 209, 102, 0.5 + 0.5 * blink));
    }
  }

  /// Le boss nage dans le noir, au-dessus de son nom (Romain, 28/12).
  void _drawBriefBoss(Canvas canvas, _Brief b, double w, double h, double alpha) {
    final s = _foe;
    if (s == null) return;
    final length = min(w * 0.6, h * 0.17 / max(.25, fishHeightRatio(s)));
    if (alpha < 1) canvas.saveLayer(Rect.fromLTWH(0, 0, w, h * 0.4), Paint()..color = Color.fromRGBO(255, 255, 255, alpha));
    canvas.save();
    canvas.translate(w / 2 + sin(b.time * 1.1) * w * 0.06, h * 0.18 + sin(b.time * 2.2) * h * 0.012);
    canvas.rotate(sin(b.time * 1.7) * 0.05);
    drawFish(canvas, s, Offset.zero, length: length, wobble: b.time * 7);
    canvas.restore();
    if (alpha < 1) canvas.restore();
  }

  /// Déjà vu : le jeu tel quel, et juste de quoi savoir qu'il attend un toucher.
  void _drawReady(Canvas canvas, _Brief b, double w, double h) {
    if (b.time < b.wait) return;
    final at = Offset(w / 2, h * 0.43);
    final pill = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: min(w - 48, 290), height: 52), const Radius.circular(26));
    canvas.drawRRect(pill, Paint()..color = const Color(0xB3000812));
    final blink = (sin(b.time * 5) + 1) / 2;
    _text(canvas, tr('Touche pour lancer', 'Tap to start'), at - const Offset(0, 13), size: 22, bold: true, center: true,
        color: Color.fromRGBO(255, 209, 102, 0.65 + 0.35 * blink));
  }

  void _drawLesson(Canvas canvas, _Brief b, double w, double h) {
    final title = switch (b.step) {
      1 => tr('Touche le cercle entier', 'Tap the unbroken circle'),
      2 => tr('Attends l\'or, puis touche', 'Wait for gold, then tap'),
      _ => tr('À toi : évite le fêlé', 'Your turn: avoid the cracked one'),
    };
    _text(canvas, '${b.step}/3', Offset(w / 2, h * 0.17), size: 15, center: true, color: const Color(0xFFB2EBF2));
    _text(canvas, title, Offset(w / 2, h * 0.22), size: 24, outline: true, center: true, maxWidth: w - 32);

    final k = _lessonRing(b);
    final s = _foe!;
    for (final left in const [true, false]) {
      final at = _lessonSpot(left), real = left == b.realLeft;
      drawFish(canvas, s, at, length: w * 0.44, wobble: b.time * 6, showMouth: false);
      _BossFight.drawPoint(canvas, at, k, fake: !real, crack: left ? -pi / 4 : -3 * pi / 4, gap: b.step == 3 ? 0.95 : 1.15, pulse: b.time);
      if (b.step == 1) {
        _text(canvas, real ? tr('VRAI', 'REAL') : tr('FÊLÉ = PIÈGE', 'CRACKED = TRAP'), at + const Offset(0, 74), size: 17, bold: true, outline: true, center: true,
            color: real ? const Color(0xFF7CFC9A) : const Color(0xFFFF8A80));
      }
    }
    if (b.errorTime > 0) {
      _text(canvas, b.error!, Offset(w / 2, h * 0.73), size: 19, outline: true, center: true, maxWidth: w - 32, color: const Color(0xFFFF8A80));
    }
    _text(canvas, tr('Entraînement : aucun danger', 'Practice: no danger'), Offset(w / 2, h * 0.84), size: 13, center: true, color: const Color(0x99FFFFFF));
  }
}
