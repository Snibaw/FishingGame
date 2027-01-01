
part of 'dive_game.dart';

/// Point faible d'un boss : position sur son corps (en parts de sa longueur et de sa hauteur),
/// durée de vie et âge. Il suit le boss quand il bouge (sans jamais sauter de côté : le boss ne
/// se retourne pas). Le cercle se resserre jusqu'à la fin de sa vie.
class _WeakPoint {
  _WeakPoint(this.u, this.v, this.life, {this.second = false, this.fake = false, this.crack = 0}) : u0 = u;
  double u;
  final double v, u0;
  final double life;
  double age = 0;

  /// Orques : posé sur la deuxième, et leurre (son cercle est fêlé, à ne pas toucher).
  final bool second, fake;

  /// Où est la fêlure de l'anneau du leurre, en radians.
  final double crack;

  /// Petit délai de grâce après la fin du cercle : on peut encore le toucher.
  static const grace = 0.25;
}

/// Surprises des boss à points faibles.
enum _Twist { none, claws, slide, dash, temper, sword, twins, ink, headToTail, tentacles }

/// Rond numéroté de la rafale : à toucher dans l'ordre (1, 2, 3…) avant qu'il ne disparaisse.
/// Les ronds apparaissent dans le désordre ([born]) : le 1 peut arriver après le 3.
/// [life] : moment où il disparaît (depuis le début de la rafale).
class _Numbered {
  _Numbered(this.u, this.v, this.n, this.life, [this.born = 0]);
  final double u, v;
  final int n;
  final double life, born;
}

/// Monde 1, trois premiers paliers : les points faibles. On les touche quand leur cercle devient doré (« Parfait »).
/// Premier sang : un seul point à la fois, lent. Traque : plusieurs, de plus en plus vite, et il charge à la fin.
/// Rafale : les Parfait chargent une jauge ; pleine, des ronds numérotés se touchent dans l'ordre, très vite.
/// Chaque boss y ajoute sa surprise ([_twist]).
class _BossFight implements _Fight {
  @override
  bool get steered => false;
  @override
  bool get exclusive => false;
  @override
  bool get anywhere => false;

  /// La consigne sous la jauge, à la même place dans tous les combats.
  static const hintTop = 146.0, hintSize = 17.0;

  @override
  void arm() {}

  @override
  String get brief => switch (_twist) {
        _Twist.claws => tr('Touche quand le cercle est doré et les pinces ouvertes', 'Tap when the circle is gold and the claws open'),
        _Twist.slide => tr('Touche le point qui glisse quand il est doré', 'Tap the sliding dot when golden'),
        _Twist.dash => tr('Touche quand c\'est doré. Ensuite il change de côté', 'Tap on gold. Then it switches sides'),
        _Twist.temper => tr('Touche quand c\'est doré : chaque raté l\'accélère', 'Tap on gold: each miss speeds it up'),
        _Twist.sword => tr('Touche quand c\'est doré, même à travers son épée', 'Tap on gold, even through its sword'),
        _Twist.twins => tr('Touche le cercle entier quand il est doré, jamais le fêlé', 'Tap the full circle on gold, never the cracked one'),
        _Twist.ink => tr('Touche quand c\'est doré, même sous l\'encre', 'Tap on gold, even through the ink'),
        // Le Léviathan n'a pas de surprise, mais des numéros comme la baleine et le kraken.
        _Twist.headToTail || _Twist.tentacles || _Twist.none => hasHarpoon ? tr('Touche quand c\'est doré. Puis 1, 2, 3, très vite !', 'Tap on gold. Then 1, 2, 3, very fast!') : tr('Touche le point quand son cercle est doré', 'Tap the dot when its circle turns gold'),
      };
  _BossFight(this.g, this.fish, this.tier, {required this.tutorial, this.harpoonTutorial = false}) : startY = g.hookY {
    if (tutorial) {
      tuto = 1;
      // Premier point faible, figé tant que le tuto l'explique.
      points.add(_WeakPoint(0.1, 0, 99));
    }
  }

  final DiveGame g;
  final SwimmingFish fish;

  /// À plusieurs, le toucher d'un invité arrive en retard : les cercles l'attendent un peu plus.
  double get _linger => g.sharedFight ? 0.5 : _WeakPoint.grace;

  /// -1 premier sang, 0 traque, 1 rafale : plus profond = plus dur.
  final int tier;

  /// La surprise de ce boss.
  late final _Twist _twist = switch (fish.s.id) {
    'boss_crabe' => _Twist.claws,
    'boss_dorade' => _Twist.slide,
    'boss_barracuda' => _Twist.dash,
    'boss_requin' => _Twist.temper,
    'boss_espadon' => _Twist.sword,
    'boss_orque' => _Twist.twins,
    'boss_calmar' => _Twist.ink,
    'boss_baleine' => _Twist.headToTail,
    'boss_kraken' => _Twist.tentacles,
    _ => _Twist.none,
  };

  /// Colère du requin-bouledogue, de 1 à 4 : toujours énervé, un cran de plus par erreur, un de moins après [_calmAfter]
  /// Parfait de suite.
  int _anger = 1;
  static const _maxAnger = 4, _calmAfter = 6;

  /// Encre du calmar (endroit, temps restant), coins cachés par les tentacules.
  double _nextInk = 1.2;
  final List<(Offset, double)> _inks = [];
  final Map<int, double> _corners = {};
  bool get _easy => tier < 0;
  final bool tutorial;
  final bool harpoonTutorial;
  final double startY;

  /// La rafale n'arrive qu'à partir du calmar (350 m).
  bool get hasHarpoon => tier >= 1;

  /// Rafale en cours : les ronds numérotés, le prochain à toucher et le temps écoulé.
  final List<_Numbered> salvo = [];
  int salvoNext = 1;
  double salvoT = 0;
  bool get inSalvo => salvo.isNotEmpty;

  /// Barre de capture, façon Stardew Valley : elle se vide toute seule, les « Parfait » la remplissent.
  /// Pleine : il est pris. Vide : il s'échappe. Plus de cœurs ni d'air pendant le combat.
  @override
  double capture = 0.35;

  /// Erreurs du combat : sans aucune, il rapporte une étoile.
  int errors = 0;
  double get hp => 1 - capture;
  double t = 0;
  final List<_WeakPoint> points = [];

  static const _cheers = [Tr('Bravo !', 'Bravo!'), Tr('Bien joué !', 'Nice one!'), Tr('Super !', 'Great!'), Tr('Excellent !', 'Excellent!'), Tr('Quel talent !', 'What talent!')];
  int _cheer = 0;

  /// Prologue : secondes écoulées depuis que la ligne a lâché (-1 tant qu'elle tient).
  double _snapT = -1;

  /// La ligne se tend, casse, puis le monstre fait demi-tour et file au fond.
  static const _breakAt = 0.45, _turnAt = 0.75, _fleeAt = 1.1;
  static const snapTime = 2.7;
  Offset _snapFrom = Offset.zero, _snapMouth = Offset.zero;

  void snap() {
    _snapFrom = center;
    _snapMouth = mouth;
    _snapT = 0;
    points.clear();
    salvo.clear();
    chargeWarn = 0;
    shake = 0;
  }
  double spawnTimer = 0.5;
  int streak = 0;
  double harpoon = 0;

  double shake = 0, hitFlash = 0;
  double lastMissTap = -9, lastTapT = -9;

  /// Charge de la phase 3 : avertissement en cours (> 0), direction à glisser, prochaine charge.
  double chargeWarn = 0, nextCharge = 2.5;
  int chargeDir = 1;
  /// Où chaque doigt s'est posé, pour juger son glissé.
  final Map<String, double> _swipes = {};

  /// Tuto : 0 aucun, 1 toucher le point, 2 descente et cœurs, 3 rafale chargée.
  int tuto = 0;
  double tutoTime = 0;

  /// La difficulté suit la barre de capture, jamais le temps : 0 à son niveau de départ ou plus bas, 1 pleine.
  double get _pressure => ((capture - 0.35) / 0.65).clamp(0.0, 1.0);

  /// La barre se vide de cette part par seconde (plus vite chez les boss profonds et quand elle est haute).
  double get _drain => (_easy ? 0.026 : (0.045 + 0.012 * tier) * const [1.0, 1.15, 1.3][phase - 1] * (0.85 + 0.15 * _rush)) / _stamina;

  /// Endurance du boss (lib/data/boss_stars.dart) : plus elle est grande, plus le combat dure.
  late final double _stamina = g.prologueEnd != null ? 1.3 : bossStaminaOf(fish.s) * g.stats.cards.bossEase;

  /// Ce qu'une erreur retire de la barre.
  void _hurt(double x) => capture = max(0.0, capture - x * g.hurtMult / sqrt(bossStaminaOf(fish.s)));

  /// Plus la barre est remplie, plus les cercles sont brefs et arrivent vite.
  double get _rush => (1 + (_easy ? 0.15 : 0.35) * _pressure) * (_twist == _Twist.temper ? 1 + 0.13 * _anger : 1);

  /// Ce qu'un « Parfait » rajoute (multiplié par le combo).
  double get _perfectGain => (_easy ? 0.085 : 0.042 / (1 + 0.2 * tier)) * (g.stats.apexMode ? 0.8 : 1.0) * _worth * _bonus / _stamina;

  /// Espadon et orques : chaque point touché rapporte davantage (rafale comprise).
  double get _bonus => switch (_twist) { _Twist.sword => 1.5, _Twist.twins => 1.2, _ => 1 };

  /// Ces boss montrent moins de cercles à la fois : chacun rapporte plus.
  double get _worth => switch (_twist) { _Twist.dash => 1.8, _Twist.twins => 1.8, _Twist.sword => 1.6, _Twist.temper => 1.6, _ => 1 };

  /// Profondeur maximale où il peut nous entraîner (en mètres sous le point de départ).
  static const maxDragM = 50.0;

  int get phase => hp > 0.66 ? 1 : (hp > 0.33 ? 2 : 3);
  int get comboMult => min(3, 1 + streak ~/ 2);
  /// Déplacements dus aux coups (en mètres), appliqués en douceur : le boss glisse, il ne saute jamais.
  double _shift = 0;

  double get draggedM => (g.hookY - startY) / ppm;

  // --- Réglages (tout ce qui rend le combat plus ou moins dur) ---

  /// Durée d'un cercle : court dès le début, encore plus court ensuite.
  double get _life => _easy ? max(1.0, 1.9 / _rush) : max(0.42, (1.2 - 0.1 * tier) * const [1.0, 0.85, 0.72][phase - 1] / _rush) * (_twist == _Twist.dash ? 1.35 : 1);
  double get _gap => _easy ? 0.45 : max(0.16, (0.5 - 0.05 * tier) * const [1.0, 0.85, 0.7][phase - 1] / _rush);

  /// Nombre de cercles à la fois.
  int get _maxPoints => _easy ? 1 : _twist == _Twist.twins || _twist == _Twist.dash ? 2 : _twist == _Twist.temper || _twist == _Twist.sword ? 3 : min(6, const [3, 3, 4][phase - 1] + (tier >= 1 && phase >= 2 ? 1 : 0) + (tier >= 2 ? 1 : 0) + (_pressure > 0.75 ? 1 : 0));

  /// Le cercle devient doré à partir de cette part de sa vie : c'est le moment « Parfait ».
  static const perfectFrom = 0.55;

  // --- Géométrie (coordonnées écran) ---

  double get _len => switch (_twist) {
        _Twist.dash => min(g.size.x * 0.6, 230),
        _Twist.twins => min(g.size.x * 0.66, 250),
        _ => min(g.size.x * 0.8, 300),
      };

  /// Il se balance en continu, de plus en plus fort avec la profondeur et la phase. Il est
  /// placé sous l'hameçon : quand il plonge, la caméra suit avec retard et on le voit descendre.
  Offset get center {
    final w = g.size.x, h = g.size.y;
    final s = Offset(sin(t * 31) * 4, cos(t * 27) * 3) * (shake > 0 ? shake * (Feel.calmEffects ? 0.6 : 2.5) : 0);
    // Au combat, il reste au milieu et ne bouge que de haut en bas, au bout de la corde.
    // Seul le barracuda file d'un bord à l'autre, d'un trait, puis attend.
    final rest = Offset(w / 2 + _dash * w * 0.17, g.hookY - g.camY + h * (_twist == _Twist.twins ? 0.19 : 0.25));
    return rest + s;
  }

  double get dir => 1;

  /// Barracuda : -1 à gauche, 1 à droite. Il traverse d'un trait quand il n'a plus aucun cercle à montrer :
  /// un cercle affiché ne bouge jamais.
  double get _dash => _twist != _Twist.dash ? 0 : _side * (2 * Curves.easeInOutCubic.transform((_dashT / _dashTime).clamp(0.0, 1.0)) - 1);

  static const _dashTime = 0.35, _dashEvery = 2.6;
  double _side = 1, _dashT = _dashTime;

  /// Il va filer : plus aucun cercle ne naît, on finit ceux qui restent.
  bool get _leaving => _twist == _Twist.dash && (_dashT > _dashEvery || _dashT < _dashTime);

  /// Où est la deuxième orque.
  Offset get _twinCenter => center + Offset(sin(t * 0.9) * 14, max(_len * fishHeightRatio(fish.s), 110) + 34);

  /// Le rostre de l'espadon balaie son corps de haut en bas, de plus en plus vite : les points passent derrière.
  /// Il fige leur cercle sans empêcher de les toucher (Romain, 24/12 : bloquer les touchers était trop stressant).
  double _swordT = 0;
  double get _swordY => center.dy + sin(_swordT) * _spanH * 0.42;

  /// Ce point est caché : son cercle attend. Sous les pinces, on ne peut pas non plus le toucher.
  bool _covered(_WeakPoint p) => switch (_twist) {
        // Les pinces se ferment une seconde sur trois.
        _Twist.claws => tuto == 0 && t % 3 > 2,
        _Twist.sword => (pointPos(p).dy - _swordY).abs() < 30,
        _ => false,
      };

  /// Hauteur de la zone où naissent les points : au moins la moitié de la longueur, pour qu'ils restent espacés.
  double get _spanH => max(_len * fishHeightRatio(fish.s), _len * 0.75);

  Offset pointPos(_WeakPoint p) => (p.second ? _twinCenter : center) + Offset(p.u * _len, p.v * _spanH);

  Offset get mouth {
    final m = fishMouthOffset(fish.s, _len);
    return center + Offset(m.dx * dir, m.dy);
  }

  // --- Boucle ---

  @override
  void update(double dt) {
    if (_snapT >= 0) {
      _updateSnap(dt);
      return;
    }
    if (g.stats.apexMode) {
      dt *= switch (tier) {
        0 => 1.20,
        1 => 1.22,
        _ => 1.20,
      };
    }
    t += dt;
    _swordT += dt * (1.9 + 0.25 * phase);
    if (tuto == 0) {
      _dashT += dt;
      if (_dashT > _dashEvery && points.isEmpty) {
        _side = -_side;
        _dashT = 0;
      }
    }
    _updateCover(dt);
    if (shake > 0) shake -= dt;
    if (hitFlash > 0) hitFlash -= dt;
    // La caméra suit l'hameçon avec un peu de retard : les plongées se voient.
    final camTarget = g.hookY - g.size.y * 0.35;
    g.camY += (camTarget - g.camY) * min(1.0, dt * 2.2);
    g.hookX = mouth.dx;
    for (final f in g.caughtFish) {
      f.wobble += dt * 12;
    }
    if (tuto > 0) {
      tutoTime += dt;
      return;
    }
    // Barre pleine : on finit d'abord les ronds affichés, la rafale et la charge. Si elle est encore pleine, il est pris.
    final full = capture >= 1;
    if (full && !inSalvo && points.isEmpty && chargeWarn <= 0) {
      _win();
      return;
    }
    if (inSalvo) {
      _updateSalvo(dt);
      return;
    }

    // Il ne bouge qu'à la corde : il tire quand on rate, on le ramène quand on réussit.
    if (_shift != 0) {
      final step = _shift.sign * min(_shift.abs(), 6 * dt);
      _shift -= step;
      g.hookY = max(startY, g.hookY + step * ppm);
    }
    g.maxDepthPx = max(g.maxDepthPx, g.hookY);
    // Pendant le combat, l'air est figé : seule la barre de capture compte. Elle se vide toute seule.
    if (!full) capture -= _drain * g.drainMult * dt;

    // Points faibles.
    spawnTimer -= dt;
    if (spawnTimer <= 0 && !full && !_leaving && !(hasHarpoon && harpoon >= 1) && points.length < _maxPoints && chargeWarn <= 0 && !(phase == 3 && !_easy && nextCharge <= 0)) {
      spawnTimer = _gap * (0.8 + g.fightRng.nextDouble() * 0.4);
      final h = _spanH;
      // Jamais deux ronds proches : un seul doigt ne doit pas pouvoir toucher les deux. Sans place, on attend.
      for (var tries = 0; tries < 20; tries++) {
        final u = -0.42 + g.fightRng.nextDouble() * 0.84, v = -0.4 + g.fightRng.nextDouble() * 0.8;
        final far = points.every((o) => (Offset(o.u * _len, o.v * h) - Offset(u * _len, v * h)).distance > 120);
        if (far) {
          if (_twist == _Twist.twins) {
            // Un point sur chaque orque, un seul est le bon.
            if (points.isNotEmpty) break;
            final real = g.fightRng.nextBool();
            points
              ..add(_WeakPoint(u, v * 0.4, _life, second: real))
              ..add(_WeakPoint(-u, -v * 0.4, points.last.life, second: !real, fake: true, crack: g.fightRng.nextDouble() * 2 * pi));
            break;
          }
          points.add(_WeakPoint(u, v, _life));
          break;
        }
      }
    }
    for (var i = points.length - 1; i >= 0; i--) {
      final p = points[i];
      if (!_covered(p)) p.age += dt;
      // Dorade : le point glisse le long de son corps.
      if (_twist == _Twist.slide) p.u = p.u0 + (p.u0 > 0 ? -1 : 1) * 0.55 * (p.age / p.life).clamp(0.0, 1.2);
      if (p.fake && p.age >= p.life) {
        points.removeAt(i);
        continue;
      }
      if (p.age >= p.life + _linger) {
        // Trop tard : il t'entraîne un peu plus bas, le combo retombe, mais pas de cœur perdu.
        points.removeAt(i);
        _late(pointPos(p));
      }
    }

    // Rafale chargée : la première fois on l'explique, ensuite elle part toute seule.
    if (hasHarpoon && harpoon >= 1 && !full && points.isEmpty && chargeWarn <= 0) {
      if (harpoonTutorial && !g.harpoonTutoSeen) {
        tuto = 3;
        tutoTime = 0;
      } else {
        _startSalvo();
      }
      return;
    }

    // Phase 3 : il charge. Il faut glisser dans le sens de la flèche.
    if (phase == 3 && !_easy && (!full || chargeWarn > 0)) {
      if (chargeWarn > 0) {
        chargeWarn -= dt;
        if (chargeWarn <= 0) {
          _miss(tr('Il te percute !', 'It rams you!'));
          nextCharge = 3.2 - 0.3 * tier;
        }
      } else {
        nextCharge -= dt;
        // Il ne charge que quand aucun rond n'est affiché : on sait toujours quoi faire.
        if (nextCharge <= 0 && points.isEmpty) {
          chargeWarn = 1.1 - 0.12 * tier + g.netSlack;
          chargeDir = g.fightRng.nextBool() ? 1 : -1;
          _swipes.clear();
          Feel.medium();
          g._showBanner(tr('Il charge !', 'It charges!'), 1.0, const Color(0xFFFF8A65));
        }
      }
    }

    // Il ne peut pas nous entraîner plus bas que maxDragM.
    g.hookY = min(g.hookY, startY + maxDragM * ppm);
    if (capture <= 0) {
      _lose(tr('Il s\'est échappé…', 'It got away…'));
    }
  }

  // --- Entrées ---

  /// Nombre de ronds d'une rafale : plus le boss est profond et le combat avancé, plus il y en a.
  int get _salvoCount => 6 + tier + (phase >= 2 ? 1 : 0) + (phase >= 3 ? 1 : 0);

  /// Temps pour toucher un rond une fois qu'il est le prochain (et visible) : il faut aller très vite.
  double get _salvoWindow => max(0.38, 0.62 - 0.06 * tier - 0.04 * (phase - 1));

  /// Délai entre deux apparitions : les ronds arrivent l'un après l'autre, dans le désordre.
  double get _salvoAppear => 0.16 - 0.02 * tier;

  void _startSalvo() {
    points.clear();
    chargeWarn = 0;
    salvo.clear();
    salvoNext = 1;
    salvoT = 0;
    final w = g.size.x, h = g.size.y;
    // Les ronds se placent sur et autour du boss, sans jamais se toucher (un doigt = un rond).
    final area = Rect.fromCenter(center: center, width: min(w - 70, max(_len, w * 0.8)), height: min(h * 0.42, max(_spanH, h * 0.32)));
    var minDist = 100.0;
    // Ordre d'apparition mélangé : le premier rond qui arrive n'est pas forcément le 1.
    final count = _salvoCount;
    final order = List.generate(count, (i) => i)..shuffle(g.fightRng);
    final maxBorn = 0.25 + (count - 1) * _salvoAppear;
    var deadline = maxBorn;
    for (var i = 1; i <= count; i++) {
      final placed = _salvoSpot(i - 1, count);
      final born = 0.25 + (_twist == _Twist.headToTail ? i - 1 : order[i - 1]) * _salvoAppear;
      // Tous les ronds doivent être apparus avant que le chronomètre d'échec n'expire.
      deadline = max(deadline, born) + _salvoWindow + (i == 1 ? 0.35 : 0);
      // Jamais de numéro manquant : sans place libre, on garde l'endroit le plus éloigné des autres.
      Offset? best = placed;
      var bestD = -1.0;
      for (var tries = 0; placed == null && tries < 80; tries++) {
        if (tries == 60) minDist *= 0.85;
        final p = Offset(area.left + g.fightRng.nextDouble() * area.width, area.top + g.fightRng.nextDouble() * area.height);
        final d = salvo.isEmpty ? double.infinity : salvo.map((o) => (_salvoPos(o) - p).distance).reduce(min);
        if (d > bestD) {
          bestD = d;
          best = p;
        }
        if (d > minDist) break;
      }
      final p = best!;
      salvo.add(_Numbered((p.dx - center.dx) / _len, (p.dy - center.dy) / _spanH, i, deadline, born));
    }
    Feel.medium();
    g._showBanner(tr('Rafale ! Dans l\'ordre !', 'Burst! In order!'), 1.0, const Color(0xFFFFD166));
  }

  /// Place imposée des ronds : de la tête à la queue de la baleine, ou un par tentacule du kraken.
  Offset? _salvoSpot(int i, int count) => switch (_twist) {
        _Twist.headToTail => center + Offset(_len * (0.46 - 0.92 * i / (count - 1)), _len * 0.22 * (i.isEven ? -1 : 1) + sin(i * 1.7) * 14),
        _Twist.tentacles => center + Offset(cos(_arm(i, count)) * min(_len * 0.52, g.size.x / 2 - 44), sin(_arm(i, count)) * _len * 0.62),
        _ => null,
      };

  /// Les tentacules sont numérotés dans le désordre, d'un côté puis de l'autre.
  double _arm(int i, int count) => ((i * 3) % count + (count % 3 == 0 ? i ~/ (count / 3) : 0)) * 2 * pi / count + 0.3;

  /// Encre et tentacules qui cachent une partie de l'écran, le temps de quelques points.
  void _updateCover(double dt) {
    for (var i = _inks.length - 1; i >= 0; i--) {
      final (p, left) = _inks[i];
      left <= dt ? _inks.removeAt(i) : _inks[i] = (p + Offset(0, -6 * dt), left - dt);
    }
    _corners.updateAll((_, left) => left - dt);
    _corners.removeWhere((_, left) => left <= 0);
    if (_twist != _Twist.ink || tuto > 0) return;
    _nextInk -= dt;
    if (_nextInk > 0) return;
    _nextInk = 3.1 - 0.35 * phase;
    // Deux jets à la fois, n'importe où sur lui, jamais l'un sur l'autre ni là où il en reste.
    for (var n = 0; n < 2; n++) {
      var best = center;
      var bestD = -1.0;
      for (var i = 0; i < 12; i++) {
        final p = center + Offset((g.fightRng.nextDouble() - 0.5) * _len, (g.fightRng.nextDouble() - 0.5) * _spanH);
        final d = _inks.isEmpty ? 999.0 : _inks.map((o) => (o.$1 - p).distance).reduce(min);
        if (d > bestD) {
          bestD = d;
          best = p;
        }
      }
      _inks.add((best, _inkTime));
    }
    Feel.medium();
  }

  static const _inkTime = 3.8;

  Offset _salvoPos(_Numbered n) => center + Offset(n.u * _len, n.v * _spanH);

  void _updateSalvo(double dt) {
    salvoT += dt;
    // Ne jamais faire perdre le round tant que tous les cercles numérotés ne sont pas apparus.
    if (salvo.any((n) => salvoT < n.born)) return;
    // Un rond s'éteint avant d'être touché : la rafale est ratée.
    if (salvo.any((n) => salvoT > n.life + _linger)) _salvoFail(tr('Trop lent !', 'Too slow!'));
  }

  void _salvoFail(String text) {
    salvo.clear();
    harpoon = 0;
    // À plusieurs, la rafale ratée ne coûte rien.
    if (g.sharedFight) return;
    if (_twist == _Twist.tentacles) {
      // Raté : un tentacule vient cacher un coin.
      final free = [for (var i = 0; i < 4; i++) if (!_corners.containsKey(i)) i];
      if (free.isNotEmpty) _corners[free[g.fightRng.nextInt(free.length)]] = 9;
    }
    _miss(text);
  }

  void _salvoTap(Offset p) {
    _Numbered? best;
    var bestD = double.infinity;
    for (final n in salvo) {
      if (salvoT < n.born) continue; // Pas encore apparu.
      final d = (_salvoPos(n) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = n;
      }
    }
    if (best == null || bestD > 56) return;
    if (best.n != salvoNext) {
      // Déjà pris par un autre, ou trop en avance : rien.
      if (g.sharedFight || g.hitched) return;
      _salvoFail(tr('Pas dans l\'ordre !', 'Not in order!'));
      return;
    }
    salvo.remove(best);
    salvoNext++;
    capture = min(1.0, capture + (g.stats.apexMode ? 0.016 : 0.02) * _bonus * g.coopGain / _stamina);
    Feel.light();
    Feel.play(Sfx.ferre, volume: 0.4);
    g._floaters.add(_Floater('${best.n}', p.dx, p.dy + g.camY - 30, const Color(0xFFFFD166), big: true));
    if (salvo.isEmpty) _harpoon();
  }

  @override
  void up() {}

  @override
  Offset? ideal() {
    if (inSalvo) return salvo.where((n) => n.n == salvoNext && salvoT >= n.born).map(_salvoPos).firstOrNull;
    if (tuto > 0) return tuto == 1 ? pointPos(points.first) : Offset(g.size.x / 2, 300);
    return points.where((p) => !p.fake && !(_twist == _Twist.claws && _covered(p)) && p.age / p.life > perfectFrom + 0.08).map(pointPos).firstOrNull;
  }

  @override
  void down(Offset p) {
    if (_snapT >= 0) return;
    _swipes[g.fightWho] = p.dx;
    lastTapT = t;
    if (inSalvo) {
      _salvoTap(p);
      return;
    }

    if (tuto == 1) {
      // Il faut toucher le point montré.
      if ((pointPos(points.first) - p).distance < 60) {
        points.clear();
        capture = min(1.0, capture + _perfectGain * g.coopGain);
        hitFlash = 0.3;
        Feel.medium();
        g._floaters.add(_Floater(tr('Touché !', 'Hit!'), p.dx, p.dy + g.camY - 30, const Color(0xFFFFD166), big: true));
        tuto = 2;
        tutoTime = 0;
      }
      return;
    }
    if (tuto == 2) {
      if (tutoTime < 0.6) return;
      tuto = 0;
      g.bossTutoSeen = true;
      return;
    }
    if (tuto == 3) {
      if (tutoTime > 0.6) {
        tuto = 0;
        g.harpoonTutoSeen = true;
        _startSalvo();
      }
      return;
    }

    // Le point faible le plus proche du doigt.
    _WeakPoint? best;
    var bestD = double.infinity;
    for (final w in points) {
      final d = (pointPos(w) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = w;
      }
    }
    if (best != null && bestD < (g.sharedFight ? 70 : 58)) {
      if (_twist == _Twist.claws && _covered(best)) {
        g._floaters.add(_Floater(tr('Protégé !', 'Guarded!'), p.dx, p.dy + g.camY - 30, const Color(0xFFCFD8DC)));
        return;
      }
      // À plusieurs, un leurre ou un toucher trop tôt ne fait rien : le cercle reste là.
      // Pendant un à-coup aussi.
      if ((g.sharedFight || g.hitched) && (best.fake || best.age / best.life < perfectFrom - 0.12)) return;
      points.remove(best);
      if (best.fake) {
        points.clear();
        _miss(tr('Pas celle-là !', 'Not that one!'));
        return;
      }
      if (_twist == _Twist.twins) points.clear();
      // Seul le moment doré compte : trop tôt, ça ne remplit rien et ça casse le combo.
      // À plusieurs, le doré compte un peu en avance : le toucher d'un invité voyage.
      final perfect = best.age / best.life >= perfectFrom - (g.sharedFight ? 0.12 : 0);
      if (perfect) {
        capture = min(1.0, capture + _perfectGain * g.coopGain * (1 + 0.35 * (comboMult - 1)));
      } else {
        _hurt(0.04);
      }
      hitFlash = perfect ? 0.25 : 0;
      // Chaque coup le fait remonter un peu.
      _shift -= (perfect ? 1.4 : 0.6);
      if (perfect) {
        streak++;
        if (_anger > 1 && streak % _calmAfter == 0) _anger--;
        if (hasHarpoon) harpoon = min(1.0, harpoon + 0.2);
        Feel.medium();
        Feel.play(Sfx.ferre, volume: 0.6);
      } else {
        streak = 0;
        errors++;
        Feel.light();
        _enrage();
      }
      final String word;
      if (g.prologueEnd != null) {
        // Prologue : on encourage à chaque toucher.
        word = perfect ? _cheers[_cheer++ % _cheers.length].text : tr('Presque ! Attends l\'or', 'Almost! Wait for gold');
      } else {
        word = perfect ? (comboMult > 1 ? tr('Parfait ! ×$comboMult', 'Perfect! ×$comboMult') : tr('Parfait !', 'Perfect!')) : tr('Trop tôt', 'Too early');
      }
      g._floaters.add(_Floater(word, p.dx, p.dy + g.camY - 30,
          perfect ? const Color(0xFFFFD166) : const Color(0xFFFFFFFF),
          big: perfect));
    } else if (best != null && bestD > 110 && harpoon < 1 && t - lastMissTap > 0.8 && !g.sharedFight && !g.hitched) {
      // Taper loin des points faibles le fait tirer plus fort (une fois par rafale, pas à chaque doigt).
      lastMissTap = t;
      _miss(tr('À côté !', 'Missed!'));
    }
  }

  @override
  void move(Offset p) {
    if (inSalvo) return;
    final from = _swipes[g.fightWho];
    if (chargeWarn > 0 && from != null && (p.dx - from) * chargeDir > 60) {
      chargeWarn = 0;
      nextCharge = 3.2 - 0.3 * tier;
      Feel.light();
      g._floaters.add(_Floater(tr('Esquivé !', 'Dodged!'), p.dx, p.dy + g.camY - 30, const Color(0xFF80DEEA), big: true));
    }
  }

  void _harpoon() {
    harpoon = 0;
    capture = min(1.0, capture + (g.stats.apexMode ? 0.2 : 0.25) * _bonus * g.coopGain / _stamina);
    hitFlash = 0.5;
    g.flash = 0.5;
    _shift -= 6;
    Feel.heavy();
    Feel.play(Sfx.ferre);
    g._showBanner(tr('Rafale parfaite !', 'Perfect burst!'), 1.2, const Color(0xFFFFD166));
  }

  /// Requin-bouledogue : chaque erreur le met un cran plus en colère, donc plus rapide.
  void _enrage() {
    if (_twist != _Twist.temper || _anger >= _maxAnger) return;
    _anger++;
    shake = 0.4;
    Feel.heavy();
    g._showBanner(_anger == _maxAnger ? tr('Fou de rage !', 'Furious!') : tr('Il s\'énerve encore plus !', 'It gets even angrier!'), 1.2, const Color(0xFFFF5252));
  }

  void _late(Offset at) {
    if (g.sharedFight) return;
    errors++;
    streak = 0;
    _hurt(0.04);
    _enrage();
    _shift += 2;
    Feel.light();
    g._floaters.add(_Floater(tr('Trop tard', 'Too late'), at.dx, at.dy + g.camY - 30, const Color(0xFFFFCCBC)));
  }

  void _miss(String text) {
    errors++;
    _hurt(0.1);
    _enrage();
    streak = 0;
    harpoon *= 0.5;
    _shift += 3;
    shake = 0.4;
    Feel.heavy();
    g._floaters.add(_Floater(text, g.size.x / 2, g.camY + g.size.y * 0.45, const Color(0xFFFF8A80), big: true));
  }

  void _win() {
    g._bossOver(fish, won: true, errors: errors);
    g._boss = _LandFight(g, fish, this);
  }

  void _lose(String text) {
    // Mode Apex : ni Seconde chance, ni aucune carte qui pèse sur le combat.
    if (g.secondChancesLeft > 0 && !g.stats.apexMode) {
      g.secondChancesLeft--;
      g.secondChanceUsed = true;
      capture = 0.45;
      points.clear();
      chargeWarn = 0;
      nextCharge = 2.5;
      spawnTimer = 0.6;
      Feel.heavy();
      Feel.play(Sfx.ferre);
      g._showBanner(tr('Seconde chance !', 'Second chance!'), 1.8, const Color(0xFFFFD166));
      return;
    }
    g._bossOver(fish, won: false, errors: errors);
    g._boss = null;
    for (final f in g.caughtFish) {
      g._release(f);
    }
    g.caughtFish.clear();
    g.hooked = null;
    Feel.heavy();
    Feel.play(Sfx.echappe);
    g._showBanner(text, 2.2, const Color(0xFFFF8A80));
    g.phase = DivePhase.ascending;
  }

  // --- Dessin (écran) ---

  void _updateSnap(double dt) {
    final before = _snapT;
    t += dt;
    _snapT += dt;
    if (before < _breakAt && _snapT >= _breakAt) {
      g.flash = 0.5;
      Feel.heavy();
      Feel.play(Sfx.echappe);
    }
    if (before < _fleeAt && _snapT >= _fleeAt) Feel.cry(bossCry(fish.s));
  }

  /// Le haut de la canne, à l'écran (bien au-dessus : la surface est loin).
  Offset get _rod => g.rodTip - Offset(0, g.camY);

  Paint get _linePaint => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.2
    ..color = const Color(0xCCFFFFFF);

  /// La ligne casse au-dessus de l'hameçon, et le monstre s'enfuit avec.
  void _drawSnap(Canvas canvas, double w, double h) {
    final eye = _snapMouth + hookEye;
    final top = _rod;
    // Point de cassure, un peu au-dessus de l'hameçon.
    final cut = Offset.lerp(eye, top, min(1.0, 45 / max(1.0, (top - eye).distance)))!;

    final turn = Curves.easeInOut.transform(((_snapT - _turnAt) / 0.5).clamp(0.0, 1.0));
    final flee = Curves.easeInCubic.transform(((_snapT - _fleeAt) / (snapTime - _fleeAt - 0.2)).clamp(0.0, 1.0));
    final c = _snapFrom + Offset(-w * 0.75 * flee, h * 0.55 * flee);
    final len = _len * (1 - 0.6 * flee);
    // Il se retourne sur place : écrasé à plat au milieu du demi-tour.
    var flip = cos(pi * turn);
    if (flip.abs() < 0.08) flip = flip < 0 ? -0.08 : 0.08;
    final m = _snapMouth - _snapFrom;

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(-0.45 * sin(pi * min(1.0, flee * 1.4) / 2));
    canvas.scale(flip, 1);
    canvas.translate(-c.dx, -c.dy);
    // Il disparaît dans le noir en s'éloignant.
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - flee * flee));
    final wobble = t * (8 + 8 * turn);
    g._drawBossFish(canvas, fish.s, c, length: len, wobble: wobble, variant: fish.variant, showMouth: false);
    drawFish(canvas, fish.s, c, length: len, wobble: wobble, silhouette: true, silhouetteColor: Color.fromRGBO(2, 10, 20, 0.85 * flee));
    // L'hameçon reste planté dans sa gueule.
    final bite = c + m * (len / _len);
    g._drawHook(canvas, bite);
    if (_snapT >= _breakAt) canvas.drawLine(bite + hookEye, Offset.lerp(bite + hookEye, cut - _snapMouth + bite, 0.6)!, _linePaint);
    canvas.restore();
    canvas.restore();

    if (_snapT < _breakAt) {
      // Tendue à l'extrême : elle vibre et rougit.
      final k = _snapT / _breakAt;
      final mid = Offset.lerp(cut, top, min(1.0, 180 / max(1.0, (top - cut).distance)))! + Offset(sin(_snapT * 90) * 5 * k, 0);
      canvas.drawPath(
        Path()
          ..moveTo(eye.dx, eye.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, top.dx, top.dy),
        _linePaint..color = Color.lerp(const Color(0xFFFFFFFF), const Color(0xFFFF5252), k)!,
      );
      return;
    }

    // Le fil, libéré, remonte d'un coup et se balance.
    final k = Curves.easeOut.transform(((_snapT - _breakAt) / 0.5).clamp(0.0, 1.0));
    final dir = (top - cut) / max(1.0, (top - cut).distance);
    final end = cut + dir * (90 * k) + Offset(sin(t * 7) * 22 * k, 0);
    final bend = end + dir * 120 + Offset(-sin(t * 7) * 18 * k, 0);
    canvas.drawPath(
      Path()
        ..moveTo(end.dx, end.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, top.dx, top.dy),
      _linePaint,
    );

    // Éclats à l'endroit de la cassure.
    final burst = ((_snapT - _breakAt) / 0.35).clamp(0.0, 1.0);
    if (burst < 1) {
      final spark = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3 * (1 - burst)
        ..color = Color.fromRGBO(255, 224, 138, 1 - burst);
      for (var i = 0; i < 9; i++) {
        final d = Offset(cos(i * 2 * pi / 9), sin(i * 2 * pi / 9));
        canvas.drawLine(cut + d * (8 + 34 * burst), cut + d * (16 + 52 * burst), spark);
      }
    }
  }

  @override
  void render(Canvas canvas, double w, double h) {
    final c = center;
    // Particules fixes dans l'eau : elles filent vers le haut quand il nous entraîne.
    final snow = Paint()..color = const Color(0x55E0F7FA);
    for (var i = 0; i < 28; i++) {
      final x = (i * 97.3 + sin(i * 1.7) * 40) % w;
      final y = ((i * 211.7) % h - g.camY + 4000 * h) % h;
      canvas.drawCircle(Offset((x + sin(t + i) * 6) % w, y), 1.2 + (i % 3) * 0.8, snow);
    }
    if (_snapT >= 0) {
      _drawSnap(canvas, w, h);
      return;
    }
    // Voile qui rougit pendant une charge.
    if (chargeWarn > 0) {
      canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = Color.fromRGBO(255, 60, 40, 0.12 + 0.1 * sin(t * 20)));
    }

    // Le boss, grand.
    if (_twist == _Twist.twins) {
      g._drawBossFish(canvas, fish.s, _twinCenter, length: _len, dir: dir, wobble: t * 8 + 2, variant: fish.variant, showMouth: false);
    }
    final angry = _twist == _Twist.temper;
    if (!g._hideBoss && (hitFlash > 0 || chargeWarn > 0 || angry)) {
      drawFishGlow(canvas, fish.s, c,
          length: _len, dir: dir, color: hitFlash <= 0 || chargeWarn > 0 ? const Color(0xFFFF5252) : const Color(0xFFFFFFFF),
          alpha: angry && hitFlash <= 0 && chargeWarn <= 0 ? (0.16 + 0.17 * _anger + 0.1 * sin(t * (4 + 3 * _anger))).clamp(0.0, 0.95) : 0.9);
    }
    g._drawBossFish(canvas, fish.s, c, length: _len, dir: dir, wobble: t * 8, variant: fish.variant, showMouth: false);

    // Prologue seulement : la ligne et l'hameçon planté dans sa gueule, que la ligne va perdre en cassant.
    if (g.prologueEnd != null) {
      final bite = mouth;
      canvas.drawLine(_rod, bite + hookEye, _linePaint);
      g._drawHook(canvas, bite);
    }

    // Points faibles : un cœur lumineux, un anneau doré fixe (la cible) et un cercle qui se resserre.
    for (final p in points) {
      final at = pointPos(p);
      final k = tuto == 1 ? 0.5 + 0.3 * sin(tutoTime * 4) : (p.age / p.life).clamp(0.0, 1.0);
      final appear = Curves.easeOutBack.transform((p.age / 0.15).clamp(0.0, 1.0));
      if (_covered(p) && _twist == _Twist.claws) {
        _drawClaws(canvas, at);
        continue;
      }
      // Le leurre a la même couleur et le même mouvement : seuls ses cercles sont fêlés, de moins en moins au fil du combat.
      drawPoint(canvas, at, k, fake: p.fake, crack: p.crack, gap: const [1.15, 0.95, 0.75][phase - 1], pulse: t, scale: tuto == 1 ? 1 : appear);
    }

    if (_twist == _Twist.sword && tuto == 0) _drawSword(canvas, w);
    for (final (p, left) in _inks) {
      _drawInk(canvas, p, min(1.0, min(left / 0.6, (_inkTime - left) / 0.25)));
    }
    if (_inks.isNotEmpty) {
      // À travers l'encre on devine à peine les cercles : cachés, jamais introuvables.
      for (final p in points) {
        final k = (p.age / p.life).clamp(0.0, 1.0);
        canvas.drawCircle(
            pointPos(p),
            24 + (1 - k) * 43,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = (k >= perfectFrom ? const Color(0xFFFFD166) : const Color(0xFFFFFFFF)).withValues(alpha: 0.13));
      }
    }
    _corners.forEach((i, left) => _drawTentacle(canvas, w, h, i, min(1.0, min(left / 0.5, (9 - left) / 0.4))));
    _drawHud(canvas, w, h);
    if (hasHarpoon) _drawHarpoon(canvas, w, h);
    if (inSalvo) _drawSalvo(canvas);
    if (chargeWarn > 0) _drawCharge(canvas, w, h);
    if (tuto > 0) _drawTuto(canvas, w, h);
  }

  /// Un point faible : un cœur lumineux, un anneau doré fixe (la cible) et un cercle qui se resserre ([k], de 0 à 1).
  /// Chez un leurre ([fake]), les deux sont fêlés au même endroit : l'anneau fixe entier cachait la fêlure au moment
  /// doré, là où il faut toucher.
  static void drawPoint(Canvas canvas, Offset at, double k, {required bool fake, required double crack, required double gap, required double pulse, double scale = 1}) {
    const r = 18.0;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(max(0.01, scale));
    canvas.drawCircle(Offset.zero, r * 1.6, Paint()
      ..color = const Color(0xFFFF7A59).withValues(alpha: 0.35 * (0.7 + 0.3 * sin(pulse * 12)))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    canvas.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFFFF7A59));
    canvas.drawCircle(Offset.zero, r * 0.45, Paint()..color = const Color(0xFFFFF1C1));
    final perfect = k >= perfectFrom;
    void ring(double radius, Paint paint) {
      final box = Rect.fromCircle(center: Offset.zero, radius: radius);
      if (fake) {
        canvas.drawArc(box, crack + gap / 2, 2 * pi - gap, false, paint);
      } else {
        canvas.drawOval(box, paint);
      }
    }

    ring(r + 6, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x88FFD166));
    ring(
        r + 6 + (1 - k) * r * 2.4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = perfect ? 5 : 3
          ..color = perfect ? const Color(0xFFFFD166) : const Color(0xEEFFFFFF));
    canvas.restore();
  }

  /// Deux pinces fermées sur le point : il faut attendre qu'elles s'ouvrent.
  void _drawClaws(Canvas canvas, Offset at) {
    final k = min(1.0, min((t % 3 - 2) / 0.12, (3 - t % 3) / 0.12));
    final claw = g._part(k > 0.85 ? 'pince_fermee' : 'pince_ouverte');
    if (claw == null) return;
    final size = Size(60, 60 * claw.height / claw.width);
    for (final d in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(at.dx + d * (38 - 16 * k), at.dy);
      canvas.scale(-d, 1); // le dessin pince vers la droite
      canvas.rotate(0.3 * k - 0.3);
      canvas.drawImageRect(claw, Offset.zero & Size(claw.width.toDouble(), claw.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height), Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    }
  }

  /// Le rostre de l'espadon barre l'écran.
  void _drawSword(Canvas canvas, double w) {
    final y = _swordY;
    // Un peu transparent : on doit voir où en est le cercle qu'on touche au travers.
    canvas.saveLayer(Rect.fromLTRB(-12, y - 60, w + 8, y + 60), Paint()..color = const Color(0xB3FFFFFF));
    final sword = g._part('rostre');
    if (sword != null) {
      final width = w + 46, height = width * sword.height / sword.width;
      canvas.translate(0, y);
      canvas.rotate(0.058); // le dessin monte un peu vers la pointe
      canvas.drawImageRect(sword, Offset.zero & Size(sword.width.toDouble(), sword.height.toDouble()),
          Rect.fromLTWH(-40, -height * 0.39, width, height), Paint()..filterQuality = FilterQuality.medium);
    }
    canvas.restore();
  }

  void _drawInk(Canvas canvas, Offset p, double a) {
    // Le nuage remue un peu.
    drawFxAt(canvas, 'encre', p, 280 * (1 + 0.03 * sin(t * 2.3)), angle: sin(t * 0.9) * 0.12, alpha: a * 0.95);
  }

  /// Un tentacule replié sur un coin de l'écran de combat.
  void _drawTentacle(Canvas canvas, double w, double h, int corner, double k) {
    final arm = g._part('tentacule');
    if (arm == null) return;
    canvas.save();
    canvas.translate(corner.isEven ? 0 : w, corner < 2 ? 150 : h);
    canvas.scale(corner.isEven ? 1 : -1, corner < 2 ? 1 : -1);
    canvas.translate(-360 * (1 - k), 20);
    canvas.rotate(0.6 + sin(t * 1.6) * 0.06);
    canvas.scale(250 / arm.width);
    // Sa base, coupée net, reste hors de l'écran.
    canvas.drawImage(arm, Offset(-60, -arm.height * 0.42), Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  void _drawHud(Canvas canvas, double w, double h) {
    // Nom et barre de capture : pleine, il est pris ; vide, il s'échappe.
    const top = 96.0;
    g._text(canvas, fish.s.name, Offset(w / 2, top), size: 16, outline: true, center: true, color: const Color(0xFFFF8A65));
    final bar = Rect.fromLTWH(24, top + 26, w - 48, 18);
    final k = capture.clamp(0.0, 1.0);
    final low = k < 0.2 ? (sin(t * 12) + 1) / 2 : 0.0;
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(12)),
        Paint()..color = Color.lerp(const Color(0xFF0B2B36), const Color(0xFFFF5252), low * 0.8)!);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(9)), Paint()..color = const Color(0xFF16323D));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * k, bar.height), const Radius.circular(9)),
        Paint()
          ..shader = Gradient.linear(bar.topLeft, bar.bottomLeft,
              k > 0.75 ? [const Color(0xFFFFE08A), const Color(0xFFFFB300)] : [const Color(0xFF9CF0B0), const Color(0xFF3BC46B)]));
    g._text(canvas, 'Capture', Offset(bar.center.dx, bar.top + 1), size: 13, outline: true, center: true);
    // La colère du requin, en crans, et la règle des orques.
    if (_twist == _Twist.temper) {
      for (var i = 0; i < _maxAnger; i++) {
        final at = Offset(w / 2 + (i - (_maxAnger - 1) / 2) * 26, bar.bottom + 62);
        final on = i < _anger;
        canvas.drawCircle(at, 9, Paint()..color = on ? const Color(0xFFFF5252) : const Color(0xFF16323D));
        canvas.drawCircle(at, 9, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = on ? const Color(0xFFFFD166) : const Color(0x99FFFFFF));
      }
      g._text(canvas, tr('Colère', 'Anger'), Offset(w / 2, bar.bottom + 74), size: 12.5, outline: true, center: true);
    }
    if ((g._brief?.live ?? true) && g.prologueEnd == null && tuto == 0) {
      g._text(canvas, brief, Offset(w / 2, hintTop), size: hintSize, bold: true, outline: true, center: true, maxWidth: w - 40);
    }
    if (comboMult > 1) {
      g._text(canvas, '×$comboMult', Offset(w - 24, bar.bottom + 52), size: 20, outline: true, alignRight: true, color: const Color(0xFFFFD166));
    }
  }

  /// Jauge verticale de la rafale, sur le bord gauche : elle se remplit avec les « Parfait ».
  void _drawHarpoon(Canvas canvas, double w, double h) {
    final bar = Rect.fromLTWH(14, h * 0.3, 12, h * 0.4);
    final ready = harpoon >= 1;
    final pulse = (sin(t * 8) + 1) / 2;
    if (ready) {
      canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(6 + 3 * pulse), const Radius.circular(12)), Paint()
        ..color = const Color(0xFFFFD166).withValues(alpha: 0.35 + 0.3 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    canvas.drawRRect(RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(9)), Paint()..color = const Color(0xFF0B2B36));
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(6)), Paint()..color = const Color(0x55FFFFFF));
    final fill = bar.height * harpoon.clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.bottom - fill, bar.width, fill), const Radius.circular(6)),
        Paint()..color = ready ? Color.lerp(const Color(0xFFFFD166), const Color(0xFFFFFFFF), pulse * 0.4)! : const Color(0xFFFFB74D));
    // Un rond numéroté au-dessus de la jauge : c'est la rafale.
    final icon = Offset(bar.center.dx, bar.top - 22);
    canvas.drawCircle(icon, 13, Paint()..color = const Color(0xFFFF7A59));
    canvas.drawCircle(icon, 13, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFFFD166));
    g._text(canvas, '1', icon - const Offset(0, 9), size: 14, bold: true, outline: true, center: true);
  }

  /// Les ronds de la rafale : chacun rétrécit tout de suite, son numéro au centre. Le prochain brille.
  void _drawSalvo(Canvas canvas) {
    for (final n in salvo.reversed) {
      if (salvoT < n.born) continue; // Pas encore apparu.
      final at = _salvoPos(n);
      final k = ((salvoT - n.born) / max(0.01, n.life - n.born)).clamp(0.0, 1.0);
      final next = n.n == salvoNext;
      final appear = Curves.easeOutBack.transform(((salvoT - n.born) / 0.15).clamp(0.0, 1.0));
      final r = (16 + 22 * (1 - k)) * max(0.01, appear);
      if (next) {
        canvas.drawCircle(at, r + 10, Paint()
          ..color = const Color(0x88FFD166)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      }
      canvas.drawCircle(at, r, Paint()..color = next ? const Color(0xFFFF7A59) : const Color(0xFFB2533F));
      canvas.drawCircle(at, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = next ? const Color(0xFFFFD166) : const Color(0xCCFFFFFF));
      g._text(canvas, '${n.n}', at - const Offset(0, 12), size: 20, bold: true, outline: true, center: true);
    }
  }

  void _drawCharge(Canvas canvas, double w, double h) {
    final y = h * 0.42;
    final x = w / 2;
    final d = chargeDir.toDouble();
    final path = Path()
      ..moveTo(x - 60 * d, y - 22)
      ..lineTo(x + 30 * d, y - 22)
      ..lineTo(x + 30 * d, y - 40)
      ..lineTo(x + 75 * d, y)
      ..lineTo(x + 30 * d, y + 40)
      ..lineTo(x + 30 * d, y + 22)
      ..lineTo(x - 60 * d, y + 22)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF0B2B36)..style = PaintingStyle.stroke..strokeWidth = 8..strokeJoin = StrokeJoin.round);
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFD166));
    g._text(canvas, tr('Glisse !', 'Swipe!'), Offset(x, y + 50), size: 24, outline: true, center: true);
  }

  void _drawTuto(Canvas canvas, double w, double h) {
    final text = switch (tuto) {
      1 => tr('Touche le point quand\nson cercle devient doré', 'Tap the dot when\nits circle turns gold'),
      2 => tr('Remplis la barre :\npleine, il est pris !', 'Fill the bar:\nfull means caught!'),
      _ => tr('Touche les numéros\ndans l\'ordre : 1, 2, 3 !', 'Tap the numbers\nin order: 1, 2, 3!'),
    };
    final box = Rect.fromLTWH(20, h * 0.25, w - 40, 76);
    final rr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(rr.deflate(1.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF7A59));
    g._text(canvas, text, Offset(box.center.dx, box.top + 14), size: 19, bold: true, center: true, color: const Color(0xFF123C4C), shadow: false);
    if (tuto == 1) {
      // Le doigt qui montre où toucher.
      final at = pointPos(points.first);
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
          style: const TextStyle(fontFamily: 'MaterialIcons', fontSize: 54, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at + Offset(-tp.width * 0.42, 6 + 8 * sin(tutoTime * 5).abs()));
    } else if (tutoTime > 0.6) {
      final blink = (sin(tutoTime * 5) + 1) / 2;
      g._text(canvas, tr('Touche l\'écran pour continuer', 'Tap the screen to continue'), Offset(box.center.dx, box.bottom + 10), size: 14, outline: true, center: true,
          color: Color.fromRGBO(255, 209, 102, 0.5 + 0.5 * blink));
    }
  }
}
