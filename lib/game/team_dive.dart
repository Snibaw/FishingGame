part of 'dive_game.dart';

/// La plongée à plusieurs.
///
/// Chez l'hôte, l'hameçon vise la moyenne de son doigt et de ceux des invités posés.
///
/// Contre un boss, il n'y a qu'un combat, celui de l'hôte. Chaque téléphone d'invité le rejoue à l'identique : même
/// départ, même hasard ([_FightRandom]), puis dans le même ordre chaque image et chaque toucher que l'hôte note dans
/// son journal ([_FightShare.log]). Les touchers d'un invité partent chez l'hôte, qui les joue et les note comme les
/// siens. Mêmes cercles aux mêmes endroits au même moment, et une réussite vaut pour tous.

/// Un invité, vu par l'hôte : son doigt, en parts de l'écran.
class Helper {
  double x = 0.5, y = 0.5, at = 0;
  bool down = false;
}

/// Un hasard qui donne la même suite sur Android et dans un navigateur.
class _FightRandom implements Random {
  _FightRandom(int seed) : _s = seed % 2147483646 + 1;
  int _s;

  @override
  double nextDouble() {
    _s = _s * 48271 % 2147483647;
    return (_s - 1) / 2147483646;
  }

  @override
  int nextInt(int max) => (nextDouble() * max).floor();
  @override
  bool nextBool() => nextDouble() < 0.5;
}

/// Ce qu'il faut pour rejouer un combat.
class _FightShare {
  /// Chez l'hôte : le départ du combat en cours, son journal, et ce qui en a déjà été envoyé.
  Map<String, dynamic> head = const {};
  final log = <List<Object>>[];
  int sent = 0;
  int serial = 0;
  double time = 0;

  /// Qui tient le geste, les doigts qui guident, et les touchers qui viennent de compter.
  String? holder;
  final held = <String, Offset>{};

  /// L'heure du dernier toucher de chacun dans le combat.
  final seen = <String, double>{};

  /// Les touchers des autres, à montrer un instant : (qui, où, quand).
  final taps = <(String, Offset, double)>[];

  /// Chez l'invité : son nom, celui de l'hôte, le départ reçu, et le journal qui reste à jouer.
  String me = '', host = '';
  Map<String, dynamic>? start;
  final queue = <List<dynamic>>[];
  int received = 0;
  double? bar;

  /// Chez l'invité : le temps de combat qu'il reste à jouer à cette image.
  double budget = 0;

  /// Les doigts posés pendant le combat (leur pseudo, « '' » pour l'hôte dans le journal de l'hôte).
  final fingers = <String, Offset>{};
}

/// Une couleur par joueur, dans l'ordre du groupe : l'hôte d'abord.
const _teamColors = [Color(0xFFFFD23F), Color(0xFF80DEEA), Color(0xFFFF8A80), Color(0xFFB9F6CA), Color(0xFFCE93D8)];

extension DiveTeam on DiveGame {
  /// Là où l'hameçon veut aller : à plusieurs, la moyenne des doigts posés, hôte compris, à parts égales.
  /// Qui ne touche pas ne compte pas ; personne : l'hameçon reste où il allait.
  double get aim {
    if (helpers.isEmpty) return targetX;
    var sum = finger ? targetX : 0.0, n = finger ? 1 : 0;
    for (final h in helpers.values) {
      if (!_pressing(h)) continue;
      sum += (h.x * size.x).clamp(14.0, size.x - 14.0);
      n++;
    }
    if (n == 0) return targetX;
    // Sans le doigt de l'hôte, on retient où le groupe allait, pour y rester quand tout le monde lève le doigt.
    if (!finger) targetX = sum / n;
    return sum / n;
  }

  /// Sans nouvelles depuis un instant, le doigt d'un invité ne compte plus.
  bool _pressing(Helper h) => h.down && clock - h.at <= 1.2;

  /// Quelqu'un guide l'hameçon, hôte ou invité : il descend à pleine vitesse.
  bool get steering => finger || helpers.values.any(_pressing);

  /// À plusieurs, un geste arrive en retard chez l'hôte : ce qui se joue à l'instant près lui laisse ce temps.
  double get netSlack => sharedFight ? 0.3 : 0;

  /// Les doigts posés qui dirigent l'hameçon (qui, où en largeur) ; vide quand on pêche seul.
  List<(String, double)> get _pullers {
    if (phase != DivePhase.descending) return const [];
    double px(double share) => (share * size.x).clamp(14.0, size.x - 14.0);
    final feed = _feed;
    if (feed != null) {
      if (!feed.together) return const [];
      return [
        if (localFinger case final x?) (myName, px(x)),
        for (final (name, x) in feed.others) (name, px(x)),
      ];
    }
    if (helpers.isEmpty) return const [];
    return [
      if (finger) (myName, targetX),
      for (final e in helpers.entries)
        if (e.value.down && clock - e.value.at <= 1.2) (e.key, px(e.value.x)),
    ];
  }

  void _updatePull(double dt) {
    final all = _pullers;
    final to = all.isEmpty ? 0.0 : all.fold(0.0, (sum, p) => sum + p.$2) / all.length - hookX;
    _pull += (to - _pull) * min(1.0, dt * 8);
  }

  /// La flèche commune (longue quand tout le monde tire du même côté, presque rien quand on s'oppose), et un petit
  /// triangle à la couleur de chaque joueur du côté où il tire.
  void _drawPull(Canvas canvas) {
    final all = _pullers;
    if (all.isEmpty) return;
    final hook = Offset(hookX, hookY - camY);
    final len = min(1.0, _pull.abs() / (size.x * 0.3)) * 46;
    if (len > 4) {
      final way = _pull.sign;
      final from = hook + Offset(way * 16, 0), tip = from + Offset(way * (len + 8), 0);
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(tip.dx, tip.dy)
        ..moveTo(tip.dx - way * 8, tip.dy - 7)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - way * 8, tip.dy + 7);
      for (final (color, width) in const [(Color(0xAA0B2B36), 6.0), (Color(0xE6FFFFFF), 3.0)]) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = width
              ..color = color);
      }
    }
    for (final (name, x) in all) {
      final d = x - hookX;
      if (d.abs() < 14) continue;
      final i = max(0, team.indexOf(name));
      final way = d.sign, at = hook + Offset(way * 14, -12 - 8.0 * i);
      final mark = Path()
        ..moveTo(at.dx + way * 8, at.dy)
        ..lineTo(at.dx, at.dy - 4)
        ..lineTo(at.dx, at.dy + 4)
        ..close();
      canvas.drawPath(
          mark,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xAA0B2B36));
      canvas.drawPath(mark, Paint()..color = _teamColors[i % _teamColors.length]);
    }
  }

  /// À plusieurs, chaque réussite remplit la barre un quart de plus qu'en solo, pour tout le monde.
  double get coopGain => (sharedFight ? 1.25 : 1) * (_combatAid ? 1 + stats.cards.combatGain : 1);

  /// La branche Combat des constellations ne joue que hors Apex.
  bool get _combatAid => !stats.apexMode;

  /// Part de la jauge qu'une erreur retire, et part de la fuite qui reste.
  double get hurtMult => stats.cards.bossHurt * (_combatAid ? 1 - stats.cards.combatGuard : 1);
  double get drainMult => _combatAid ? 1 - stats.cards.combatDrain : 1;

  /// Chez l'hôte, à qui la faute : celui nommé par le combat ([by]), celui qui tient le geste, ou celui dont le doigt
  /// posé est le plus près de l'hameçon (il l'a emmené là). Null si personne.
  String? culprit(String? by) {
    if (helpers.isEmpty) return null;
    final s = _share, hook = Offset(hookX, hookY - camY);
    var who = by ?? s.holder;
    if (who == null && s.held.isNotEmpty) {
      who = s.held.entries.reduce((a, b) => (a.value - hook).distanceSquared <= (b.value - hook).distanceSquared ? a : b).key;
    }
    return who == null ? null : (who.isEmpty ? myName : who);
  }

  void helperMoved(String name, double x, double y, bool down) {
    final h = helpers[name];
    if (h == null) return;
    h
      ..x = x.clamp(0.0, 1.0)
      ..y = y.clamp(0.0, 1.0)
      ..down = down
      ..at = clock;
    // Ses tours dans l'orbite d'un trou noir comptent comme ceux de l'hôte.
    if (down && !paused) {
      boosts.finger(Offset(h.x * size.x, h.y * size.y), name);
    } else {
      boosts.lift(name);
    }
  }

  /// Chez l'hôte : le toucher d'un invité dans le combat numéro [serial] (« d » posé, « m » glissé, « u » levé).
  void helperTouch(String name, int serial, String kind, double x, double y) {
    if (serial != _share.serial || !helpers.containsKey(name) || phase != DivePhase.reeling || paused) return;
    if (_rageIn > 0 || _brief != null || !x.isFinite || !y.isFinite) return;
    _fightInput(name, kind, Offset(x.clamp(0.0, size.x), y.clamp(0.0, size.y)));
  }

  /// Un combat commence : on en note le départ.
  void _newFight() {
    final s = _share;
    s
      ..serial = s.serial + 1
      ..log.clear()
      ..sent = 0
      ..time = 0
      ..holder = null
      ..held.clear()
      ..seen.clear()
      ..taps.clear()
      ..fingers.clear();
    sharedFight = false;
    if (helper) return;
    // Tiré du hasard de la plongée : une plongée rejouée avec la même graine donne les mêmes combats.
    final seed = rng.nextInt(2147483000);
    fightRng = _FightRandom(seed);
    final f = hooked!;
    s.head = {
      'seed': seed,
      'id': f.s.id,
      'w': f.wanderer ? 1 : 0,
      'size': [size.x, size.y],
      'at': [hookX, hookY, camY, targetX],
      'second': secondChancesLeft,
      'tuto': [bossTutoSeen ? 0 : (stats.cards.bossTutorial ? 1 : 0), harpoonTutoSeen ? 0 : (stats.cards.harpoonTutorial ? 1 : 0)],
      'g': [
        realm,
        stats.apexMode ? 1 : 0,
        stats.cards.bossEase,
        stats.cards.bossHurt,
        stats.cards.forgeZone,
        stats.cards.gravityGuard,
        stats.cards.starTime,
        stats.cards.miniGameSpeed,
        stats.constellationTime,
        stats.gravityControl,
        stats.temperBonus,
        stats.thermalZone,
        stats.gameSpeed,
        stats.cards.combatGain,
        stats.cards.combatGuard,
        stats.cards.combatDrain,
        stats.cards.combatSlow,
      ],
    };
  }

  /// Vrai tant qu'un combat à rejouer est en cours.
  bool get _sharing => _boss != null && _boss is! _LandFight && phase == DivePhase.reeling;

  void _fightUpdate(double dt) {
    final s = _share;
    if (sharedFight != helpers.isNotEmpty) {
      sharedFight = helpers.isNotEmpty;
      s.log.add(['t', sharedFight ? 1 : 0]);
    }
    // Où sont l'hameçon et la caméra à la première image (ils ont pu bouger depuis le départ du combat).
    if (s.time == 0) s.head['now'] = [hookX, hookY, camY];
    // Un invité parti, ou dont le « doigt levé » s'est perdu, rend le geste : sinon il bloquerait les autres.
    for (final who in {?s.holder, ...s.held.keys}) {
      if (who.isEmpty) continue;
      final h = helpers[who];
      if (h == null || (!h.down || clock - h.at > 1.2) && clock - (s.seen[who] ?? 0) > 1) {
        _fightInput(who, 'u', s.fingers[who] ?? Offset.zero);
      }
    }
    s.time += dt;
    // « f » : une image. (« u » est le doigt levé : les confondre faisait diverger les combats.)
    s.log.add(['f', dt]);
    _boss!.update(dt);
  }

  /// Un toucher dans le combat, de l'hôte ([who] vide) ou d'un invité : on décide s'il compte, on le note, on le joue.
  void _fightInput(String who, String kind, Offset at) {
    final fight = _boss;
    if (fight == null || fight is _LandFight) return;
    final s = _share;
    var p = Offset((at.dx * 10).round() / 10, (at.dy * 10).round() / 10);
    var k = kind;
    s.seen[who] = clock;
    // Son doigt, pour le montrer aux autres, que le toucher compte ou non.
    final up = kind == 'u';
    if (up) {
      s.fingers.remove(who);
    } else {
      s.fingers[who] = p;
    }
    if (helpers.isNotEmpty) s.log.add(['p', up ? -1.0 : p.dx, up ? -1.0 : p.dy, who]);
    if (fight.steered && fight is! _ArenaFight) {
      // La moyenne des doigts posés (combats à position directe, ex. raquette d'Hydrus).
      if (k == 'u') {
        s.held.remove(who);
        if (s.held.isNotEmpty) k = 'm';
      } else {
        s.held[who] = p;
      }
      if (s.held.isNotEmpty) p = s.held.values.reduce((a, b) => a + b) / s.held.length.toDouble();
    } else if (fight.exclusive) {
      if (s.holder != null && s.holder != who) return;
      s.holder = k == 'u' ? null : who;
    }
    if (k == 'd' && who.isNotEmpty) s.taps.add((who, p, clock));
    s.log.add([k, p.dx, p.dy, who]);
    _play(k, p, who);
  }

  /// [who] : le joueur dont c'est le doigt (« '' » pour l'hôte), le même chez tous.
  void _play(String kind, Offset p, String who) {
    fightWho = who;
    switch (kind) {
      case 'd':
        _boss?.down(p);
      case 'm':
        _boss?.move(p);
      case 'u':
        _boss?.up();
    }
  }

  /// La suite du journal à envoyer aux invités, par petits paquets ; null s'il n'y a rien de neuf.
  Map<String, dynamic>? takeFightLog() {
    final s = _share;
    if (helpers.isEmpty || s.sent >= s.log.length || !s.head.containsKey('now')) return null;
    // Combat déjà fini : inutile de l'apprendre à un nouveau venu.
    if (s.sent == 0 && !_sharing) return null;
    final from = s.sent;
    s.sent = min(s.log.length, from + 100);
    return {
      'a': 'k',
      'n': s.serial,
      'i': from,
      if (from == 0) 'head': s.head,
      'e': s.log.sublist(from, s.sent),
      // La barre à la fin du paquet, pour rattraper le moindre écart.
      if (s.sent == s.log.length && _sharing) 'b': _boss!.capture,
    };
  }

  /// Un invité arrive : le combat en cours lui est renvoyé depuis le début.
  void resendFight() => _share.sent = 0;

  // --- Chez l'invité ---

  /// Un paquet du journal de l'hôte.
  void feedFight(Map<String, dynamic> m) {
    final s = _share;
    if (m['n'] != s.start?['n']) return;
    final i = (m['i'] as num).toInt(), e = (m['e'] as List).cast<List<dynamic>>();
    // Un renvoi (nouvel arrivant) recoupe ce que j'ai déjà : j'en garde la suite. Un trou ne se joue pas.
    if (i > s.received || i + e.length <= s.received) return;
    s.queue.addAll(e.skip(s.received - i));
    s.received = i + e.length;
    s.bar = (m['b'] as num?)?.toDouble();
  }

  int get fightSerial => (_share.start?['n'] as num?)?.toInt() ?? -1;

  /// Mon toucher, montré tout de suite : le combat, lui, attend la réponse de l'hôte.
  void myTap(String name, Offset at) => _share.taps.add((name, at, clock));

  /// Mon doigt posé dans le combat (null : levé).
  void myFinger(Offset? at) => at == null ? _share.fingers.remove(myName) : _share.fingers[myName] = at;

  void _startHelperFight(Map<String, dynamic> m) {
    if (!_ready) _init();
    final head = m['head'] as Map<String, dynamic>;
    final at = (head['at'] as List).map(_n).toList();
    final s = speciesById(head['id'] as String);
    hookX = at[0];
    hookY = at[1];
    camY = at[2];
    targetX = at[3];
    secondChancesLeft = (head['second'] as num).toInt();
    final tuto = head['tuto'] as List;
    stats.cards
      ..bossTutorial = tuto[0] == 1
      ..harpoonTutorial = tuto[1] == 1;
    final f = SwimmingFish(s, hookX, hookY + 30, 1, s.speed * 0.5, min(s.length * 0.75, size.x * 0.62))..wanderer = head['w'] == 1;
    fishes.add(f);
    caughtFish.add(f);
    fightRng = _FightRandom((head['seed'] as num).toInt());
    _startFinalReel();
    // Ce qui met le jeu en attente chez l'hôte ne se voit pas dans son journal.
    _rageIn = 0;
    _slowMo = 0;
    _brief = null;
    if (head['armed'] == 1) _boss?.arm();
    final now = (head['now'] as List).map(_n).toList();
    hookX = now[0];
    hookY = now[1];
    camY = now[2];
  }

  /// Joue la suite du journal, au rythme de l'hôte ; avec du retard, on rattrape d'un coup.
  void _replay(double dt) {
    final s = _share;
    if (_boss case final _LandFight land) {
      land.update(dt);
      return;
    }
    // On suit l'hôte avec quelques centièmes de seconde d'avance en réserve, pour que les paquets ne fassent pas d'à-coups.
    final queued = s.queue.fold(0.0, (a, e) => e[0] == 'f' ? a + _n(e[1]) : a);
    s.budget += dt * (queued > 0.09 ? 1.3 : (queued < 0.03 ? 0.85 : 1.0));
    // Trop de retard (arrivée en cours de combat, coupure) : on rattrape d'un coup.
    if (queued > 0.6) s.budget = queued - 0.06;
    var done = 0;
    for (final e in s.queue) {
      if (_boss == null || _boss is _LandFight) break;
      final kind = e[0] as String;
      if (kind == 'f') {
        final step = _n(e[1]);
        // Le reste se garde pour l'image suivante : un écran plus rapide que celui de l'hôte avance aussi.
        if (step > s.budget + 0.002) break;
        s.budget -= step;
        _boss!.update(step);
      } else if (kind == 't') {
        sharedFight = e[1] == 1;
      } else {
        final p = Offset(_n(e[1]), _n(e[2]));
        final who = (e[3] as String).isEmpty ? s.host : e[3] as String;
        if (kind == 'p') {
          if (who != s.me) p.dx < 0 ? s.fingers.remove(who) : s.fingers[who] = p;
        } else {
          if (kind == 'd' && who != s.me) s.taps.add((who, p, clock));
          _play(kind, p, e[3] as String);
        }
      }
      done++;
    }
    // Rien à jouer : la réserve de temps ne s'accumule pas.
    s.budget = s.budget.clamp(-0.05, 0.1);
    s.queue.removeRange(0, done);
    if (s.queue.isEmpty && _sharing && s.bar != null) _boss!.capture = s.bar!;
  }

  // --- Les autres à l'écran ---

  /// Les doigts posés des autres pendant la descente, et les endroits qu'ils viennent de toucher.
  void _drawMarks(Canvas canvas) {
    for (final (name, at) in marks) {
      _drawMark(canvas, name, at, 1, 19);
    }
    if (_sharing) {
      for (final e in _share.fingers.entries) {
        // Chez l'hôte, son propre doigt est déjà sous son pouce.
        if (e.key.isNotEmpty) _drawMark(canvas, e.key, e.value, 0.9, 19);
      }
    }
    final taps = _share.taps;
    taps.removeWhere((t) => clock - t.$3 > 0.7);
    for (final (name, at, since) in taps) {
      final k = ((clock - since) / 0.7).clamp(0.0, 1.0);
      _drawMark(canvas, name, at, 1 - k, 16 + 20 * k);
    }
  }

  void _drawMark(Canvas canvas, String name, Offset at, double alpha, double r) {
    final color = _teamColors[max(0, team.indexOf(name)) % _teamColors.length];
    canvas.drawCircle(at, r, Paint()..color = color.withValues(alpha: 0.22 * alpha));
    canvas.drawCircle(at, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = color.withValues(alpha: 0.9 * alpha));
    if (alpha > 0.4) _text(canvas, name == myName ? tr('Toi', 'You') : name, at + Offset(0, r + 3), size: 12, center: true, outline: true, color: color);
  }

  // --- Les pouvoirs ---

  /// Chez l'hôte : un invité déclenche un de mes pouvoirs, avec la même réserve et la même attente.
  void helperPower(String name, String id) {
    if (!helpers.containsKey(name) || paused || _alertT >= 0 || _rageIn > 0) return;
    // Le coupe-fil sert aussi pendant le ferrage d'un poisson ordinaire.
    if (id == '@cut') {
      if (!_cutVisible) return;
      _cutLine();
      _showBanner(tr('$name : Coupe-fil', '$name: Line cutter'), 1.6);
      return;
    }
    if (phase != DivePhase.descending) return;
    if (id == '@lock') {
      if (_lockVisible) _toggleLock();
    } else if (id == '@elan') {
      if (boosts.elanReady) boosts.askPlunge(0);
    } else {
      final slot = slots.where((p) => p.id == id).firstOrNull;
      if (slot == null || !slot.ready) return;
      final before = slot.uses;
      _usePower(slot);
      if (slot.uses < before) _showBanner(tr('$name : ${slot.card.name}', '$name: ${slot.card.name}'), 1.6);
    }
  }

  /// Chez l'invité : le bouton de l'hôte sous [p] (un pouvoir, l'élan, le coupe-fil ou le verrou).
  String? remotePowerAt(Offset p) {
    bool on(Offset button) => (p - button).distance < DiveGame.powerRadius + 10;
    if (_cutVisible && on(cutButton)) return '@cut';
    if (phase != DivePhase.descending) return null;
    for (var i = 0; i < remotePowers.length; i++) {
      if (on(powerButtonOf(i))) return remotePowers[i].id;
    }
    if (boosts.elanOpen && boosts.onElan(p)) return '@elan';
    if (_lockVisible && on(lockButton)) return '@lock';
    return null;
  }

  /// Chez l'hôte : les doigts des invités pendant la descente (contre un boss, on voit leurs touchers).
  List<(String, Offset)> get _helperMarks => [
        if (!_sharing)
          for (final e in helpers.entries)
            if (e.value.down && clock - e.value.at < 1.2)
              (e.key, Offset(e.value.x * size.x, phase == DivePhase.reeling ? e.value.y * size.y : (hookY - camY + 46).clamp(60.0, size.y - 60))),
      ];
}

/// Le combat d'un boss, rejoué chez un invité à la taille de l'écran de l'hôte. Créé au premier paquet [first] du
/// journal ; les suivants vont dans [DiveTeam.feedFight].
DiveGame helperFight(Map<String, dynamic> first, {required String me, required String host}) {
  final head = first['head'] as Map<String, dynamic>;
  final g = (head['g'] as List).map(_n).toList();
  final cards = CardEffects(const {})
    ..bossEase = g[2]
    ..bossHurt = g[3]
    ..forgeZone = g[4]
    ..gravityGuard = g[5]
    ..starTime = g[6]
    ..miniGameSpeed = g[7]
    ..combatGain = g.length > 13 ? g[13] : 0
    ..combatGuard = g.length > 14 ? g[14] : 0
    ..combatDrain = g.length > 15 ? g[15] : 0
    ..combatSlow = g.length > 16 ? g[16] : 0;
  final game = DiveGame(
    stats: DiveStats(
      diveTime: 60,
      descentSpeed: 4,
      follow: 1,
      lightRadius: 200,
      reelZone: 0.3,
      mouthRadius: 10,
      sellMultiplier: 1,
      cards: cards,
      world: g[0].toInt().clamp(0, 3),
      apexMode: g[1] == 1,
      constellationTime: g[8],
      gravityControl: g[9],
      temperBonus: g[10],
      thermalZone: g[11],
      gameSpeed: g[12],
    ),
    onEnd: (_) {},
  )
    ..helper = true
    ..myName = me;
  game._share
    ..me = me
    ..host = host
    ..start = first;
  game.feedFight(first);
  return game;
}
