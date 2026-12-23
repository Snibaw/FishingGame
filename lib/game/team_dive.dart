part of 'dive_game.dart';

/// La plongée à plusieurs.
///
/// Chez l'hôte, rien ne change dans le jeu : l'hameçon vise la moyenne de son doigt et de ceux des invités posés.
/// Contre un boss, chaque invité joue le même combat sur son téléphone (une copie, qui ne peut ni gagner ni perdre
/// seule) ; ses réussites remplissent la barre de l'hôte, ses erreurs ne comptent pas.

/// Un invité, vu par l'hôte : son doigt, en parts de l'écran.
class Helper {
  double x = 0.5, y = 0.5, at = 0;
  bool down = false;
}

/// Ce qu'il faut à un invité pour jouer le même combat que l'hôte.
const _fightStats = 13;

extension DiveTeam on DiveGame {
  /// À plusieurs : toucher à côté ne compte pas.
  bool get together => helper || helpers.isNotEmpty;

  /// Là où l'hameçon veut aller : la moyenne des doigts posés.
  double get aim {
    if (helpers.isEmpty) return targetX;
    var sum = targetX, n = 1;
    for (final h in helpers.values) {
      // Sans nouvelles depuis un instant, le doigt ne compte plus.
      if (!h.down || clock - h.at > 1.2) continue;
      sum += (h.x * size.x).clamp(14.0, size.x - 14.0);
      n++;
    }
    return sum / n;
  }

  void helperMoved(String name, double x, double y, bool down) {
    final h = helpers[name];
    if (h == null) return;
    h
      ..x = x.clamp(0.0, 1.0)
      ..y = y.clamp(0.0, 1.0)
      ..down = down
      ..at = clock;
  }

  /// Un invité a réussi un coup contre le boss numéro [serial] : [v] de barre chez lui.
  void helperScored(String name, int serial, double v) {
    final fight = _boss;
    if (fight == null || serial != _fightSerial || !helpers.containsKey(name) || !v.isFinite || v <= 0) return;
    final gain = min(v, 0.5) * helperGain[helpers.length.clamp(1, helperGain.length) - 1];
    fight.helped(gain);
    final h = helpers[name]!;
    final pct = (gain * 100).round();
    _floaters.add(_Floater('$name +$pct %', h.x * size.x, camY + (h.y * size.y).clamp(190.0, size.y - 60), const Color(0xFF80DEEA), big: true));
  }

  /// Le combat en cours, pour les invités : numéro, poisson, errant, barre.
  List<Object>? get _fightShot {
    final f = hooked, fight = _boss;
    if (f == null || fight == null || fight is _LandFight) return null;
    return [_fightSerial, f.s.id, f.wanderer ? 1 : 0, _r2(fight.capture.clamp(0.0, 1.0))];
  }

  List<num> get _fightConfig => [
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
      ];

  /// Met en place, sur un jeu d'invité, le combat de la photo [m].
  void _startHelperFight(Map<String, dynamic> m) {
    if (!_ready) _init();
    final c = m['bf'] as List;
    final s = speciesById(c[1] as String);
    hookY = _n((m['h'] as List)[1]);
    camY = _n(m['c']);
    hookX = targetX = size.x / 2;
    final f = SwimmingFish(s, hookX, hookY + 30, 1, s.speed * 0.5, min(s.length * 0.75, size.x * 0.62))..wanderer = c[2] == 1;
    fishes.add(f);
    caughtFish.add(f);
    _startFinalReel();
    syncBar(_n(c[3]));
  }

  /// La barre de l'hôte, reprise chez l'invité. Les combats qui comptent leurs coups gardent leur compte.
  void syncBar(double bar) {
    final fight = _boss;
    if (fight != null && !fight.counted) fight.capture = bar.clamp(0.05, 0.97);
  }

  /// Un geste dans un combat : ce qu'il ajoute à la barre part chez l'hôte.
  void _scored(void Function() act) {
    final fight = _boss;
    final before = fight?.capture ?? 0;
    act();
    if (helper && fight != null && fight.capture > before) onScore?.call(fight.capture - before);
  }

  /// Les doigts des autres, posés par-dessus la scène.
  void _drawMarks(Canvas canvas) {
    for (final (name, at) in marks) {
      canvas.drawCircle(at, 19, Paint()..color = const Color(0x3380DEEA));
      canvas.drawCircle(at, 19, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xCC80DEEA));
      _text(canvas, name, at + const Offset(0, 22), size: 11, center: true, outline: true, color: const Color(0xFFB2EBF2));
    }
  }

  /// Chez l'hôte : les invités. Pendant la descente, leur marque est à hauteur de l'hameçon.
  List<(String, Offset)> get _helperMarks => [
        for (final e in helpers.entries)
          if (e.value.down && clock - e.value.at < 1.2)
            (e.key, Offset(e.value.x * size.x, phase == DivePhase.reeling ? e.value.y * size.y : (hookY - camY + 46).clamp(60.0, size.y - 60))),
      ];
}

/// Le combat d'un boss, joué par un invité à la taille de l'écran de l'hôte. Créé à la photo [first] où le combat
/// apparaît ; [seen] : les explications de boss qu'il connaît déjà.
DiveGame helperFight(Map<String, dynamic> first, {required Set<String> seen, required void Function(double) onScore}) {
  final g = (first['g'] as List).map((v) => (v as num).toDouble()).toList();
  if (g.length < _fightStats) throw const FormatException('combat');
  final cards = CardEffects(const {})
    ..bossEase = g[2]
    ..bossHurt = g[3]
    ..forgeZone = g[4]
    ..gravityGuard = g[5]
    ..starTime = g[6]
    ..miniGameSpeed = g[7]
    ..bossTutosSeen = seen;
  return DiveGame(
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
    ..onScore = onScore
    .._helperStart = first;
}
