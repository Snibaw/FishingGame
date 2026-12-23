part of 'dive_game.dart';

/// Le direct : la plongée d'un ami, regardée depuis un autre téléphone.
/// Le plongeur envoie quelques fois par seconde une photo de sa scène ([DiveLive.liveFrame]) ; le spectateur la
/// redessine avec le même code que le jeu, à la taille de l'écran du plongeur, et fait glisser d'une photo à l'autre.
/// Rien n'est rejoué ni calculé chez le spectateur : ni sa partie ni celle de son ami ne peuvent en être changées.

/// Numéro de chaque poisson et danger, pour le suivre d'une photo à la suivante.
int _liveIds = 0;

/// Entre deux photos envoyées.
const liveFramePace = Duration(milliseconds: 125);

double _n(Object? v) => (v as num).toDouble();
T _pick<T>(List<T> all, Object? i) => all[(i as num).toInt().clamp(0, all.length - 1)];
double _r2(double v) => (v * 100).round() / 100;

extension DiveLive on DiveGame {
  /// La scène en ce moment, ou null si elle n'est pas encore là.
  Map<String, dynamic>? liveFrame() {
    if (!_ready || size.x == 0 || phase == DivePhase.done) return null;
    final h = size.y;
    final boss = _boss;
    bool seen(SwimmingFish f) => (f.y > camY - 120 && f.y < camY + h + 220) || identical(f, hooked) || caughtFish.contains(f);
    final f = hooked;
    return {
      'a': 'f',
      'i': _liveId,
      // Ce jeu sait recevoir les encouragements (1) et des invités (3, sauf la plongée de la semaine, classée) ;
      // « x » : la bulle d'air de cette plongée est déjà donnée.
      'v': stats.weekly ? 1 : 3,
      // Le groupe, et les doigts posés : le mien aussi, pour que les invités voient où je suis.
      if (helpers.isNotEmpty) 'tm': [myName, ...helpers.keys],
      if (helpers.isNotEmpty)
        'u': [
          if (finger) [myName, _r2((targetX / size.x).clamp(0.0, 1.0)), _r2(((_touch?.dy ?? 0) / h).clamp(0.0, 1.0))],
          for (final e in helpers.entries)
            if (e.value.down) [e.key, _r2(e.value.x), _r2(e.value.y)],
        ],
      if (helpers.isNotEmpty && phase == DivePhase.descending)
        'pw': [for (final s in slots) [s.id, s.uses, _r2(s.timer), _r2(s.timerMax), _r2(s.cooldown), s.delay]],
      // Un combat est en cours : ses invités le rejouent ([takeFightLog]).
      if (_sharing) 'bf': _share.serial,
      if (friendBubbleUsed) 'x': 1,
      's': [size.x.round(), h.round()],
      'r': realm,
      'z': zone.index,
      'p': phase.index,
      'h': [hookX.round(), hookY.round()],
      'c': camY.round(),
      't': _r2((timeLeft / stats.diveTime).clamp(0.0, 1.0)),
      'l': [stats.lightRadius.round(), stats.curses.contains('nuitNoire') ? 1 : 0, stats.apexMode ? 1 : 0, _r2(stats.astralWindow)],
      'k': [boatSkinName, charSkinName, hookSkinName, trailSkinName, rodSkinName],
      'f': [
        for (final f in fishes.where(seen).take(60))
          [
            f.uid,
            f.s.id,
            f.x.round(),
            f.y.round(),
            f.len.round(),
            f.dir < 0 ? -1 : 1,
            f.variant.index,
            f.mutation.index,
            (f.mount ? 1 : 0) | (f.wanderer ? 2 : 0) | (f.closedT > 0 ? 4 : 0),
          ],
      ],
      'q': [for (final f in caughtFish) f.uid],
      'o': f?.uid,
      'd': [
        for (final z in hazards.where((z) => z.y > camY - 160 && z.y < camY + h + 220).take(30)) [z.uid, z.kind.index, z.x.round(), z.y.round(), z.dir < 0 ? -1 : 1],
      ],
      'e': [
        for (final c in chests.where((c) => c.taken || (c.y > camY - 80 && c.y < camY + h + 80)).take(20))
          [c.x.round(), c.y.round(), c.tier.index, c.dropped ? 2 : (c.taken ? 1 : 0)],
      ],
      'm': [comboCount, _r2(comboShow), _r2(lootMult)],
      if (bannerTime > 0 && banner != null) 'w': [banner, bannerColor.toARGB32(), _r2(bannerTime), _r2(bannerTotal)],
      if (phase == DivePhase.reeling && boss == null && f != null)
        'y': [_r2(reelFish), _r2(reelZone), _r2(stats.reelZone), _r2(reelProgress), _r2(tension), reelStyle.index, (pulling ? 1 : 0) | (_inverted ? 2 : 0) | (reelPhase2 ? 4 : 0)],
      if (boss != null && f != null) 'b': [_r2(boss.capture.clamp(0.0, 1.0)), _touch?.dx.round(), _touch?.dy.round()],

    };
  }
}

/// Ce que le spectateur a reçu, et d'où chaque chose glisse vers sa nouvelle place.
class _LiveFeed {
  Map<String, dynamic>? next;
  double since = 0, span = 0.125;
  Offset hookTo = Offset.zero;
  double camTo = 0;
  final fish = <int, (SwimmingFish, Offset, Offset)>{};
  final hazards = <int, (HazardObj, Offset, Offset)>{};
}

/// Une plongée regardée : créée à la première photo reçue, puis nourrie par [watch].
DiveGame watchedDive(Map<String, dynamic> first) {
  final l = first['l'] as List;
  final game = DiveGame(
    stats: DiveStats(
      diveTime: 1,
      descentSpeed: 4,
      follow: 1,
      lightRadius: _n(l[0]),
      reelZone: first['y'] == null ? 0.3 : _n((first['y'] as List)[2]),
      mouthRadius: 10,
      sellMultiplier: 1,
      cards: CardEffects(const {}),
      world: (first['r'] as num).toInt().clamp(0, 3),
      curses: {if (l[1] == 1) 'nuitNoire'},
      apexMode: l[2] == 1,
      astralWindow: _n(l[3]),
    ),
    onEnd: (_) {},
  );
  game._feed = _LiveFeed();
  game.watch(first);
  return game;
}

extension DiveWatch on DiveGame {
  /// Une nouvelle photo ; elle est mise en place à l'image suivante.
  void watch(Map<String, dynamic> frame) => _feed?.next = frame;

  void _watch(double dt) {
    final feed = _feed!;
    clock += dt;
    if (feed.next case final m?) {
      feed.next = null;
      // Une photo abîmée est ignorée.
      try {
        _place(feed, m);
      } catch (_) {}
    }
    if (!_ready) return;
    feed.since += dt;
    // Un peu de marge : une photo en retard ne fige pas la scène.
    final k = (feed.since / (feed.span * 1.15)).clamp(0.0, 1.0);
    Offset at((Offset, Offset) way) => Offset.lerp(way.$1, way.$2, k)!;
    // L'hameçon et la caméra glissent vers leur place sans jamais s'arrêter net entre deux photos.
    final glide = 1 - exp(-dt * 14);
    hookX += (feed.hookTo.dx - hookX) * glide;
    hookY += (feed.hookTo.dy - hookY) * glide;
    camY += (feed.camTo - camY) * glide;
    for (final (f, from, to) in feed.fish.values) {
      final p = at((from, to));
      f.x = p.dx;
      f.y = p.dy;
      f.wobble += dt * 8;
    }
    for (final (z, from, to) in feed.hazards.values) {
      final p = at((from, to));
      z.x = p.dx;
      z.y = p.dy;
      z.phase += dt * 3;
    }
    for (final c in chests) {
      c.bob += dt * 3;
    }
    if (bannerTime > 0) bannerTime -= dt;
    _boss?.update(dt);
    // Les petites bulles et la traînée se refont sur place : elles ne valent pas la peine d'être envoyées.
    _bubbleTimer -= dt;
    _trail.update(dt, Offset(hookX, hookY), emit: hookY > ppm && _boss == null);
    if (_bubbleTimer <= 0 && hookY > ppm && (trailSkinName == 'classique' || _boss != null)) {
      _bubbleTimer = 0.18;
      bubbles.add((hookX + (rng.nextDouble() - 0.5) * 8, hookY - 6, 0));
    }
    bubbles.removeWhere((b) => b.$3 > 1.6);
    for (var i = 0; i < bubbles.length; i++) {
      final (x, y, age) = bubbles[i];
      bubbles[i] = (x, y - 55 * dt, age + dt);
    }
  }

  void _place(_LiveFeed feed, Map<String, dynamic> m) {
    final skins = (m['k'] as List).cast<String>();
    boatSkinName = skins[0];
    charSkinName = skins[1];
    hookSkinName = skins[2];
    trailSkinName = skins[3];
    // Un ami pas encore à jour n'envoie pas sa canne.
    rodSkinName = skins.length > 4 ? skins[4] : 'classique';
    // Mes équipiers ne sont pas sur son bateau.
    boatMates = const [];
    final first = !_ready;
    // Les photos n'arrivent pas tout à fait régulièrement : on suit leur rythme.
    if (!first) feed.span = (feed.span * 0.7 + feed.since * 0.3).clamp(0.08, 0.35);
    feed.since = 0;
    final h = m['h'] as List;
    feed.hookTo = Offset(_n(h[0]), _n(h[1]));
    feed.camTo = _n(m['c']);
    // Au premier coup, ou après un grand saut (passage, grotte), tout est posé sans glisser.
    final jump = first || (feed.camTo - camY).abs() > size.y * 0.6;
    if (jump) {
      hookX = feed.hookTo.dx;
      hookY = feed.hookTo.dy;
      camY = feed.camTo;
    }
    phase = _pick(DivePhase.values, m['p']);
    zone = _pick(Zone.values, m['z']);
    timeLeft = _n(m['t']);

    final fish = <int, (SwimmingFish, Offset, Offset)>{};
    fishes.clear();
    for (final a in (m['f'] as List).cast<List<dynamic>>()) {
      final id = (a[0] as num).toInt(), to = Offset(_n(a[2]), _n(a[3]));
      var f = feed.fish[id]?.$1;
      if (f == null || f.s.id != a[1]) f = SwimmingFish(speciesById(a[1] as String), to.dx, to.dy, 1, 0, 20)..wobble = id % 6.0;
      f
        ..len = _n(a[4])
        ..dir = _n(a[5])
        ..variant = _pick(Variant.values, a[6])
        ..mutation = _pick(Mutation.values, a[7]);
      final flags = (a[8] as num).toInt();
      f
        ..mount = flags & 1 != 0
        ..wanderer = flags & 2 != 0
        ..closedT = flags & 4 != 0 ? 1 : 0;
      fish[id] = (f, jump ? to : Offset(f.x, f.y), to);
      fishes.add(f);
    }
    feed.fish
      ..clear()
      ..addAll(fish);
    caughtFish
      ..clear()
      ..addAll([for (final id in m['q'] as List) if (fish[id] case (final f, _, _)) f]);
    hooked = fish[m['o']]?.$1;

    final dangers = <int, (HazardObj, Offset, Offset)>{};
    hazards.clear();
    for (final a in (m['d'] as List).cast<List<dynamic>>()) {
      final id = (a[0] as num).toInt(), to = Offset(_n(a[2]), _n(a[3]));
      final z = feed.hazards[id]?.$1 ?? HazardObj(_pick(Hazard.values, a[1]), to.dx, to.dy);
      z.dir = _n(a[4]);
      dangers[id] = (z, jump ? to : Offset(z.x, z.y), to);
      hazards.add(z);
    }
    feed.hazards
      ..clear()
      ..addAll(dangers);

    final bobs = [for (final c in chests) c.bob];
    chests.clear();
    for (final (i, a) in (m['e'] as List).cast<List<dynamic>>().indexed) {
      final state = (a[3] as num).toInt();
      chests.add(Chest(_pick(ChestTier.values, a[2]), _n(a[0]), _n(a[1]))
        ..taken = state == 1
        ..bob = i < bobs.length ? bobs[i] : 0);
    }

    final combo = m['m'] as List;
    comboCount = (combo[0] as num).toInt();
    comboShow = _n(combo[1]);
    lootMult = _n(combo[2]);
    if (m['w'] case final List<dynamic> w) {
      banner = w[0] as String;
      bannerColor = Color((w[1] as num).toInt());
      bannerTime = _n(w[2]);
      bannerTotal = _n(w[3]);
    } else {
      bannerTime = 0;
    }
    if (m['y'] case final List<dynamic> y) {
      final old = reelFish;
      reelFish = _n(y[0]);
      reelTarget = reelFish + (reelFish - old);
      reelZone = _n(y[1]);
      reelProgress = _n(y[3]);
      tension = _n(y[4]);
      reelStyle = _pick(ReelStyle.values, y[5]);
      final flags = (y[6] as num).toInt();
      pullTime = flags & 1 != 0 ? 1 : 0;
      _inverted = flags & 2 != 0;
      reelPhase2 = flags & 4 != 0;
    }
    if (m['b'] case final List<dynamic> b when hooked != null) {
      var fight = _boss;
      if (fight is! _WatchFight) _boss = fight = _WatchFight(this, hooked!);
      fight.capture = _n(b[0]);
      fight.touch = b[1] == null ? null : Offset(_n(b[1]), _n(b[2]));
    } else {
      _boss = null;
    }
    _ready = true;
  }
}

/// Un combat de boss vu de loin : le boss, le fil, le doigt de l'ami et la barre de capture.
/// Les attaques propres à chaque boss ne sont pas envoyées.
class _WatchFight implements _Fight {
  _WatchFight(this.g, this.fish);
  final DiveGame g;
  final SwimmingFish fish;

  @override
  double capture = 0.35;
  @override
  bool get steered => false;
  @override
  bool get exclusive => false;
  @override
  bool get anywhere => false;
  Offset? touch;
  double t = 0;

  @override
  void update(double dt) => t += dt;

  @override
  void render(Canvas canvas, double w, double h) {
    final at = Offset(w / 2 + sin(t * 0.9) * w * 0.08, h * 0.46 + sin(t * 1.7) * 14);
    final dir = cos(t * 0.9) >= 0 ? 1.0 : -1.0, len = min(w * 0.8, 300.0);
    final m = fishMouthOffset(fish.s, len);
    canvas.drawLine(Offset(g.hookX, g.hookY - g.camY), at + Offset(m.dx * dir, m.dy), Paint()..color = const Color(0xCCFFFFFF)..strokeWidth = 1.5);
    g._drawBossFish(canvas, fish.s, at, length: len, dir: dir, wobble: t * 7, variant: fish.variant, showMouth: false);
    if (touch case final p?) {
      canvas.drawCircle(p, 22, Paint()..color = const Color(0x55FFD166));
      canvas.drawCircle(p, 22, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFFFD166));
    }
    g._text(canvas, fish.s.name, Offset(w / 2, 108), size: 19, center: true, outline: true, maxWidth: w - 40, color: fish.s.rarity.color);
    final bar = RRect.fromRectAndRadius(Rect.fromLTWH(34, 140, w - 68, 16), const Radius.circular(8));
    canvas.drawRRect(bar, Paint()..color = const Color(0xFF16324F));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(34, 140, (w - 68) * capture, 16), const Radius.circular(8)), Paint()..color = const Color(0xFFFFD54F));
  }

  @override
  void down(Offset p) {}
  @override
  void move(Offset p) {}
  @override
  void up() {}
  @override
  Offset? ideal() => null;
}
