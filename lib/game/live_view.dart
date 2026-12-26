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
  /// Ce qu'il faut envoyer en ce moment (seulement ce qui change), ou null.
  Map<String, dynamic>? liveDelta() {
    final frame = liveFrame();
    return frame == null ? null : _encoder.encode(frame, _liveClock.elapsedMicroseconds / 1e6);
  }

  /// Un nouveau spectateur, ou une coupure : tout est redit.
  void liveReset() {
    _encoder.reset();
    Feel.echo?.clear();
  }

  /// Le reste de l'écran : alerte, textes qui s'envolent, sons, effets, courants et sonar.
  Map<String, dynamic> _liveExtras() {
    final events = <List<Object>>[...?Feel.echo];
    Feel.echo?.clear();
    for (final t in _floaters) {
      if (t.told) continue;
      t.told = true;
      final (fr, en) = Lang.both(t.text);
      events.add(['t', fr, t.x.round(), t.y.round(), t.color.toARGB32(), t.big ? 1 : 0, en]);
    }
    final b = boosts;
    final paths = [for (final p in b.paths) if (p.bottom > camY - 80 && p.top < camY + size.y + 160) p];
    return {
      if (events.isNotEmpty) 'ev': events,
      'fw': _r2(stats.follow),
      // Les boutons et compteurs du plongeur.
      'cd': [
        stats.cards.mechLevel,
        stats.cards.hooks,
        cutsLeft,
        stats.cards.hookLock ? 1 : 0,
        _r2(stats.cards.hookLockDelay),
        hookLocked ? 1 : 0,
        max(0, _lockReadyAt - clock).ceil(),
        _r2(boosts.elan),
      ],
      'rc': [stats.cards.recordDepth.round(), [for (final (name, depth) in stats.cards.mateRecords) [name, depth]]],
      if (_rageIn > 0) 'rg': _r2(_rageIn),
      if (_netT >= 0) 'nt': _r2(_netT),
      if (_netBag) 'nb': 1,
      if (stats.cards.sonar) 'sn': stats.cards.sonarLevel,
      if (_alertT >= 0) 'al': _r2(_alertT),
      if (_shark >= 0) 'sk': _r2(_shark),
      if (_bubble >= 0) 'bu': [_bubble, _r2(_bubbleAge), _bubbleBoost],
      if (_trophy case final f?) 'tw': f.uid,
      if (stats.cards.twinBoost > 0) 'tl': 1,
      if (flash > 0 || bumpFlash > 0 || shield || turboTail > 0 || _hookEaten)
        'fx': [_r2(max(0, flash)), _r2(max(0, bumpFlash)), shield ? 1 : 0, _r2(max(0, turboTail)), _hookEaten ? 1 : 0],
      if (booms.isNotEmpty) 'bo': [for (final (x, y, age) in booms) [x.round(), y.round(), _r2(age)]],
      if (paths.isNotEmpty)
        'bp': [
          for (final p in paths)
            [p.kind.index, p.top.round(), p.bottom.round(), p.center.round(), _r2(p.swing), _r2(p.wave), _r2(p.phase), _r2(p.half), _r2(p.pace)],
        ],
      if (b.path != null && paths.contains(b.path)) 'bi': paths.indexOf(b.path!),
      if (b.calm > 0.01) 'bc': _r2(b.calm),
      if (b.inRoom) 'rm': [_r2(b._room), [for (final c in b._coins) [c.dx.round(), c.dy.round()]]],
      if (b.hole case final h?) 'or': [h.uid, _r2(b._orbitT), _r2(b._spin), b._spun ? 1 : 0],
      if (b.gliding) 'gl': [_r2(b._t), _r2(b._dur)],
      if (b.giant case final g?) 'gi': [g.uid, b.riding ? 1 : 0, b._off > 0 ? 1 : 0],
    };
  }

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
      // L'instant chez le plongeur, pour mesurer les vitesses sans dépendre du réseau.
      'ms': (clock * 1000).round(),
      // Ce jeu sait recevoir les encouragements (1) et des invités (3, sauf la plongée de la semaine, classée) ;
      // « x » : la bulle d'air de cette plongée est déjà donnée.
      'v': stats.weekly ? 1 : 3,
      ..._liveExtras(),
      // Le groupe, et les doigts posés : le mien aussi, pour que les invités voient où je suis.
      if (helpers.isNotEmpty) 'tm': [myName, ...helpers.keys],
      if (helpers.isNotEmpty)
        'u': [
          if (finger) [myName, _r2((targetX / size.x).clamp(0.0, 1.0)), _r2(((_touch?.dy ?? 0) / h).clamp(0.0, 1.0))],
          for (final e in helpers.entries)
            if (e.value.down) [e.key, _r2(e.value.x), _r2(e.value.y)],
        ],
      if (slots.isNotEmpty && phase == DivePhase.descending)
        'pw': [for (final s in slots) [s.id, s.uses, _r2(s.timer), _r2(s.timerMax), _r2(s.cooldown), s.delay, s.level]],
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
            (f.mount ? 1 : 0) |
                (f.wanderer ? 2 : 0) |
                (f.closedT > 0 ? 4 : 0) |
                (stats.cards.sonar && _isNewSpecies(f) ? 8 : 0) |
                (stats.cards.sonarLevel >= 2 && _isNewVariant(f) ? 16 : 0) |
                (f.s.id == stats.cards.wanted || f.s.id == stats.cards.orderSpecies ? 32 : 0),
            f.shell,
            f.cocoon == null ? -1 : _r2(f.cocoon!),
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
      if (bannerTime > 0 && banner != null)
        'w': [Lang.both(banner!).$1, bannerColor.toARGB32(), _r2(bannerTime), _r2(bannerTotal), Lang.both(banner!).$2],
      if (phase == DivePhase.reeling && boss == null && f != null)
        'y': [_r2(reelFish), _r2(reelZone), _r2(stats.reelZone), _r2(reelProgress), _r2(tension), reelStyle.index, (pulling ? 1 : 0) | (_inverted ? 2 : 0) | (reelPhase2 ? 4 : 0)],
      if (boss != null && f != null) 'b': [_r2(boss.capture.clamp(0.0, 1.0)), _touch?.dx.round(), _touch?.dy.round()],

    };
  }
}

/// Ce que le spectateur a reçu, et d'où chaque chose glisse vers sa nouvelle place.
class _LiveFeed {
  Map<String, dynamic>? next;
  double since = 0;
  int ms = 0;
  Offset hookTo = Offset.zero;
  double camTo = 0;
  /// Poissons et dangers : leur dessin, là où leur route les mène, leur vitesse, et la dernière nouvelle reçue.
  final fish = <int, (SwimmingFish, _Way)>{};
  final hazards = <int, (HazardObj, _Way)>{};

  /// L'hameçon et la caméra avancent entre deux photos, à leur vitesse mesurée.
  Offset hookV = Offset.zero;
  double camV = 0, follow = 8;

  /// Les doigts posés des autres pendant la descente, en parts de largeur.
  List<(String, double)> others = const [];

  /// On pêche à plusieurs.
  bool together = false;
}

class _Way {
  _Way(this.at, this.v, this.src);
  Offset at;
  final Offset v;
  final Object src;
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
  /// Un texte qui s'envole chez le plongeur.
  void liveText(List<dynamic> e) {
    if (e case ['t', String fr, num x, num y, num color, num big, String en]) {
      _floaters.add(_Floater(tr(fr, en), x.toDouble(), y.toDouble(), Color(color.toInt()), big: big == 1));
    }
  }

  /// La plongée regardée est dans les grands fonds (pour sa musique).
  bool get liveDeep => hookY / ppm >= abyssDepth;

  /// Le boss qu'on regarde est en Apex.
  bool get liveApex => _apexBoss;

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
    // Entre deux photos, on continue sur la route annoncée ; trop longtemps sans nouvelles, on s'arrête.
    final moving = feed.since < 1.0, ahead = min(feed.since, 0.2);
    // L'hameçon et la caméra glissent vers leur place sans jamais s'arrêter net entre deux photos.
    final glide = 1 - exp(-dt * 14), soft = 1 - exp(-dt * 15);
    final mine = phase == DivePhase.descending ? localFinger : null;
    if (mine != null) {
      // Mon doigt agit tout de suite, sans attendre l'aller-retour ; l'hôte recale en douceur.
      var sum = mine, n = 1;
      for (final (_, x) in feed.others) {
        sum += x;
        n++;
      }
      final aim = (sum / n * size.x).clamp(14.0, size.x - 14.0);
      hookX += (aim - hookX) * min(1.0, feed.follow * dt);
      hookX += (feed.hookTo.dx - hookX) * min(1.0, dt * 1.2);
    } else {
      hookX += (feed.hookTo.dx - hookX) * glide;
    }
    hookY += (feed.hookTo.dy + feed.hookV.dy * ahead - hookY) * glide;
    camY += (feed.camTo + feed.camV * ahead - camY) * glide;
    for (final (f, way) in feed.fish.values) {
      if (moving) way.at += way.v * dt;
      f.x += (way.at.dx - f.x) * soft;
      f.y += (way.at.dy - f.y) * soft;
      f.wobble += dt * 8;
    }
    for (final (z, way) in feed.hazards.values) {
      if (moving) way.at += way.v * dt;
      z.x += (way.at.dx - z.x) * soft;
      z.y += (way.at.dy - z.y) * soft;
      z.phase += dt * 3;
    }
    for (var i = _floaters.length - 1; i >= 0; i--) {
      final t = _floaters[i];
      t.age += dt;
      t.y -= 40 * dt;
      if (t.age > 1.1) _floaters.removeAt(i);
    }
    if (zoneFade >= 0) zoneFade = zoneFade > 4 ? -1 : zoneFade + dt;
    if (_alertT >= 0) _alertT += dt;
    if (_shark >= 0) _shark += dt;
    if (_bubble >= 0) _bubbleAge += dt;
    _updatePull(dt);
    if (_rageIn > 0) _rageIn = max(0, _rageIn - dt);
    for (final c in chests) {
      c.bob += dt * 3;
    }
    if (bannerTime > 0) bannerTime -= dt;
    _boss?.update(dt);
    // Les petites bulles et la traînée se refont sur place : elles ne valent pas la peine d'être envoyées.
    _bubbleTimer -= dt;
    _trail.update(dt, Offset(hookX, hookY), emit: hookY > ppm && _boss == null);
    if (_bubbleTimer <= 0 && hookY > ppm && (trailSkinName == 'classique' || _boss != null && trailSkinName != 'aucune')) {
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
    final ms = (m['ms'] as num?)?.toInt() ?? 0, gap = (ms - feed.ms) / 1000;
    feed.ms = ms;
    feed.since = 0;
    final h = m['h'] as List;
    final hookBefore = feed.hookTo, camBefore = feed.camTo;
    feed.hookTo = Offset(_n(h[0]), _n(h[1]));
    feed.camTo = _n(m['c']);
    final still = first || gap <= 0.01 || gap > 0.6 || (feed.camTo - camBefore).abs() > 300;
    feed.hookV = still ? Offset.zero : (feed.hookTo - hookBefore) / gap;
    feed.camV = still ? 0 : (feed.camTo - camBefore) / gap;
    // Au premier coup, ou après un grand saut (passage, grotte), tout est posé sans glisser.
    final jump = first || (feed.camTo - camY).abs() > size.y * 0.6;
    if (jump) {
      hookX = feed.hookTo.dx;
      hookY = feed.hookTo.dy;
      camY = feed.camTo;
    }
    phase = _pick(DivePhase.values, m['p']);
    final before = zone;
    zone = _pick(Zone.values, m['z']);
    if (zone != before && !first) zoneFade = 0;
    timeLeft = _n(m['t']);

    Offset way(List<dynamic> a, int i) => a.length > i + 1 ? Offset(_n(a[i]), _n(a[i + 1])) : Offset.zero;
    final fish = <int, (SwimmingFish, _Way)>{};
    fishes.clear();
    liveNew.clear();
    liveStar.clear();
    liveWanted.clear();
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
        ..closedT = flags & 4 != 0 ? 1 : 0
        ..shell = a.length > 10 ? (a[9] as num).toInt() : 0
        ..cocoon = a.length > 10 && _n(a[10]) >= 0 ? _n(a[10]) : null;
      final old = feed.fish[id];
      // La même nouvelle qu'avant : il poursuit sa route.
      final road = old != null && identical(old.$2.src, a) ? old.$2 : _Way(to, way(a, 11), a);
      if (jump) {
        f.x = road.at.dx;
        f.y = road.at.dy;
      }
      if (flags & 8 != 0) liveNew.add(f.uid);
      if (flags & 16 != 0) liveStar.add(f.uid);
      if (flags & 32 != 0) liveWanted.add(f.uid);
      fish[id] = (f, road);
      fishes.add(f);
    }
    feed.fish
      ..clear()
      ..addAll(fish);
    // Les numéros du plongeur ne sont pas ceux de mes dessins : on passe par ses numéros.
    caughtFish
      ..clear()
      ..addAll([for (final id in m['q'] as List) if (fish[id] case (final f, _)) f]);
    hooked = fish[m['o']]?.$1;

    final dangers = <int, (HazardObj, _Way)>{};
    hazards.clear();
    for (final a in (m['d'] as List).cast<List<dynamic>>()) {
      final id = (a[0] as num).toInt(), to = Offset(_n(a[2]), _n(a[3]));
      final old = feed.hazards[id];
      final z = old?.$1 ?? HazardObj(_pick(Hazard.values, a[1]), to.dx, to.dy);
      z.dir = _n(a[4]);
      final road = old != null && identical(old.$2.src, a) ? old.$2 : _Way(to, way(a, 5), a);
      if (jump) {
        z.x = road.at.dx;
        z.y = road.at.dy;
      }
      dangers[id] = (z, road);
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
      banner = tr(w[0] as String, (w.length > 4 ? w[4] : w[0]) as String);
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
    feed.follow = _n(m['fw'] ?? 8);
    feed.others = [for (final u in (m['u'] as List? ?? const []).cast<List<dynamic>>()) if (u[0] != myName) (u[0] as String, _n(u[1]))];
    liveSonar = (m['sn'] as num?)?.toInt() ?? 0;
    feed.together = m['tm'] != null;
    if (m['tm'] case final List<dynamic> names) team = names.cast<String>();
    final cd = m['cd'] as List?;
    stats.cards
      ..mechLevel = cd == null ? 0 : (cd[0] as num).toInt()
      ..hooks = cd == null ? 1 : (cd[1] as num).toInt()
      ..hookLock = cd != null && cd[3] == 1
      ..hookLockDelay = cd == null ? 0 : _n(cd[4]);
    cutsLeft = cd == null ? 0 : (cd[2] as num).toInt();
    hookLocked = cd != null && cd[5] == 1;
    _lockReadyAt = clock + (cd == null ? 0 : _n(cd[6]));
    boosts.elan = cd == null ? 0 : _n(cd[7]);
    if (m['rc'] case [num record, List<dynamic> mates]) {
      stats.cards
        ..recordDepth = record.toDouble()
        ..mateRecords = [for (final r in mates.cast<List<dynamic>>()) (r[0] as String, (r[1] as num).toInt())];
    }
    _rageIn = m['rg'] == null ? 0 : _n(m['rg']);
    _netT = m['nt'] == null ? -1 : _n(m['nt']);
    _netBag = m['nb'] == 1;
    remotePowers = [
      for (final p in (m['pw'] as List? ?? const []).cast<List<dynamic>>())
        PowerSlot(p[0] as String, p.length > 6 ? (p[6] as num).toInt() : 1, (p[1] as num).toInt(), _n(p[5]))
          ..timer = _n(p[2])
          ..timerMax = _n(p[3])
          ..cooldown = _n(p[4]),
    ];
    _alertT = m['al'] == null ? -1 : _n(m['al']);
    _shark = m['sk'] == null ? -1 : _n(m['sk']);
    final bu = m['bu'] as List?;
    _bubble = bu == null ? -1 : (bu[0] as num).toInt().clamp(0, bubbleTiers.length - 1);
    _bubbleBoost = bu != null && bu.length > 2 ? (bu[2] as num).toDouble() : 1;
    // L'âge avance tout seul entre deux envois : on ne le recale que s'il s'est vraiment écarté.
    if (bu != null && (_n(bu[1]) - _bubbleAge).abs() > 0.4) _bubbleAge = _n(bu[1]);
    stats.cards.twinBoost = m['tl'] == 1 ? 1 : 0;
    _trophy = fish[m['tw']]?.$1;
    final fx = m['fx'] as List?;
    flash = fx == null ? 0 : _n(fx[0]);
    bumpFlash = fx == null ? 0 : _n(fx[1]);
    shield = fx != null && fx[2] == 1;
    turboTail = fx == null ? 0 : _n(fx[3]);
    _hookEaten = fx != null && fx[4] == 1;
    booms
      ..clear()
      ..addAll([for (final a in (m['bo'] as List? ?? const []).cast<List<dynamic>>()) (_n(a[0]), _n(a[1]), _n(a[2]))]);
    final ride = boosts;
    ride.paths
      ..clear()
      ..addAll([
        for (final a in (m['bp'] as List? ?? const []).cast<List<dynamic>>())
          BoostPath(_pick(PathKind.values, a[0]), _n(a[1]), _n(a[2]), _n(a[3]), _n(a[4]), _n(a[5]), _n(a[6]), _n(a[7]))..pace = _n(a[8]),
      ]);
    ride.path = m['bi'] == null ? null : ride.paths[(m['bi'] as num).toInt()];
    ride.calm = _n(m['bc'] ?? 0);
    final room = m['rm'] as List?;
    ride._room = room == null ? 0 : _n(room[0]);
    ride._coins
      ..clear()
      ..addAll([for (final c in (room?[1] as List? ?? const []).cast<List<dynamic>>()) Offset(_n(c[0]), _n(c[1]))]);
    final orbit = m['or'] as List?;
    ride.hole = orbit == null ? null : dangers[(orbit[0] as num).toInt()]?.$1;
    if (orbit != null) {
      ride._orbitT = _n(orbit[1]);
      ride._spin = _n(orbit[2]);
      ride._spun = orbit[3] == 1;
    }
    final glided = m['gl'] as List?;
    ride._t = glided == null ? 0 : _n(glided[0]);
    ride._dur = glided == null ? 0 : _n(glided[1]);
    final giant = m['gi'] as List?;
    ride.giant = giant == null ? null : fish[(giant[0] as num).toInt()]?.$1;
    ride._rideT = giant != null && giant[1] == 1 ? 0 : -1;
    ride._off = giant != null && giant[2] == 1 ? 1 : 0;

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
