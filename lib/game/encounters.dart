part of 'dive_game.dart';

/// Ce qu'on croise en descendant, en plus des poissons : des bancs à traverser et des rencontres à choix.
/// Aucune fenêtre ne s'ouvre : on choisit avec le doigt, en y allant ou en passant à côté.

/// Des poissons qui se déplacent ensemble : un banc, ou l'escorte d'un poisson rare.
class Swarm {
  Swarm(this.cx, this.cy, {this.leader});
  double cx, cy, t = 0;

  /// Le poisson escorté (null pour un banc).
  final SwimmingFish? leader;
  final List<(SwimmingFish, Offset)> members = [];

  // --- Banc ---
  double top = 0, bottom = 0, half = 0, baseX = 0;

  /// Touché ou manqué : il s'éparpille. [counted] : traversé sans rien toucher.
  bool scattered = false, counted = false, throughMiddle = false;

  bool get school => leader == null;
}

class DiveEncounters {
  DiveEncounters(this.g, int seed) : _rng = Random(seed);
  final DiveGame g;

  /// Son propre tirage : la mer garde les mêmes poissons qu'avant à graine égale.
  final Random _rng;

  double get _w => g.size.x;
  int get _level => g.stats.cards.mechLevel;

  /// Bancs à traverser pour attirer un poisson rare.
  static const schoolsNeeded = 2;
  int schools = 0;

  final List<Swarm> swarms = [];

  /// Oursins posés par une rencontre (ils luisent dans le noir), et les noms écrits au-dessus.
  final List<HazardObj> spikes = [];
  final List<(String, double, double, Color)> signs = [];

  /// Bandes de mer réservées : aucun poisson ni danger au hasard n'y apparaît.
  final List<(double, double)> _bands = [];
  bool covers(double y) => _bands.any((b) => y > b.$1 && y < b.$2);

  double _next = -1;
  int _count = 0;

  void update(double dt) {
    _checkSchools();
    _schedule();
  }

  void _schedule() {
    if (_level < 3) return;
    final horizon = g.hookY + g.size.y * 1.25;
    if (_next < 0) _next = 45 * ppm;
    if (horizon < _next) return;
    final y = max(_next, horizon);
    final v = g.stats.descentSpeed * ppm;
    // Une fois sur deux un banc ; l'autre, une rencontre à choix (dès le niveau 5).
    final school = _count.isEven || _level < 5;
    final rows = max(75.0, min(130.0, v * 0.45));
    final length = school ? rows * 3 + 60 : 420.0;
    final b = g.boosts;
    final blocked = b._bossNear ||
        b.giant != null ||
        y + length + g.size.y * 0.6 > b._limitFrom(g.hookY / ppm) ||
        b.paths.any((p) => y - 120 < p.bottom && y + length + 120 > p.top);
    if (blocked) {
      _next = y + 30 * ppm;
      return;
    }
    _bands.removeWhere((band) => band.$2 < g.camY - 200);
    _bands.add((y - 70, y + length + 70));
    g.fishes.removeWhere((f) => !f.s.boss && !f.mount && f.carrier == null && !g.caughtFish.contains(f) && f.y > y - 70 && f.y < y + length + 70 && f.y > g.camY + g.size.y);
    g.hazards.removeWhere((h) => h.y > y - 70 && h.y < y + length + 70 && h.y > g.camY + g.size.y);
    _count++;
    if (school) {
      _addSchool(y + 30, rows);
    } else {
      final kind = _rng.nextInt(3);
      if (kind == 0) {
        _addTreasure(y);
      } else if (kind == 1) {
        _addEscort(y);
      } else {
        _addPassage(y, length);
      }
    }
    // Les descentes accélérées attendent que la rencontre soit passée.
    b._nextY = max(b._nextY, y + length + v * 3);
    _next = y + length + max(v * 9, 90 * ppm) + _rng.nextDouble() * v * 5;
  }

  void _teach(String key, String text, Color color) {
    final k = 'mer_$key';
    if (g.stats.cards.bossTutosSeen.contains(k) || !g._bossTutosTaught.add(k)) return;
    g._showBanner(text, 3.5, color);
  }

  // --- Poissons ---

  List<Species> _pool(double depth, bool Function(Species s) wanted, [double slack = 0]) {
    final deep = depth >= abyssDepth && g.stats.abyssOpen;
    final d = deep ? min(depth, 4080.0) : min(depth, abyssDepth - 10);
    return allSpecies
        .where((s) =>
            !s.boss &&
            s.world == g.realm &&
            (deep ? s.minDepth >= abyssDepth : s.minDepth < abyssDepth) &&
            d >= s.minDepth - slack &&
            d <= s.maxDepth + slack &&
            s.id != platformSpecies &&
            !angrySpecies.contains(s.id) &&
            !armoredSpecies.contains(s.id) &&
            wanted(s))
        .toList();
  }

  /// Un petit poisson ordinaire de cette profondeur, sans variante ni mécanique.
  Species? _common(double depth) {
    for (final slack in const [0.0, 150.0, 600.0]) {
      var pool = _pool(depth, (s) => s.rarity.index <= Rarity.peuCommun.index && s.length < 120, slack);
      if (pool.isEmpty) pool = _pool(depth, (s) => s.rarity.index <= Rarity.peuCommun.index, slack);
      if (pool.isNotEmpty) return pool[_rng.nextInt(pool.length)];
    }
    return null;
  }

  /// Un poisson rare de cette profondeur, avec de meilleures chances de variante.
  SwimmingFish? _rare(double x, double y) {
    final depth = y / ppm;
    var pool = _pool(depth, (s) => s.rarity.index >= Rarity.rare.index);
    if (pool.isEmpty) pool = _pool(depth, (s) => s.rarity.index >= Rarity.rare.index, 400);
    if (pool.isEmpty) return null;
    final total = pool.fold<double>(0, (a, s) => a + s.rarity.weight);
    var r = _rng.nextDouble() * total;
    var pick = pool.last;
    for (final s in pool) {
      r -= s.rarity.weight;
      if (r <= 0) {
        pick = s;
        break;
      }
    }
    final f = _plain(pick, x, y);
    f.variant = Variant.roll(_rng, g.stats.cards.variantLuck * 4);
    return f;
  }

  SwimmingFish _plain(Species s, double x, double y) {
    final f = g._makeFish(s, x, y, _rng.nextBool() ? 1 : -1, 0);
    return f
      ..variant = Variant.normal
      ..mutation = Mutation.aucune
      ..angry = false
      ..shell = 0
      ..cocoon = null;
  }

  // --- Banc à traverser ---

  void _addSchool(double y, double rows) {
    final s = _common(y / ppm);
    if (s == null) return;
    final school = Swarm(_w / 2, y + rows * 1.5)
      ..baseX = _w / 2
      ..top = y
      ..bottom = y + rows * 3
      ..half = _w * 0.42;
    final dir = _rng.nextBool() ? 1.0 : -1.0;
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        final off = Offset((col - 1.5 + (row.isOdd ? 0.25 : -0.25)) * _w * 0.23 + (_rng.nextDouble() - 0.5) * 16,
            (row - 1.5) * rows + (_rng.nextDouble() - 0.5) * 18);
        final f = _plain(s, school.cx + off.dx, school.cy + off.dy)
          ..dir = dir
          ..len = 30 + _rng.nextDouble() * 6
          ..swarm = school;
        school.members.add((f, off));
      }
    }
    swarms.add(school);
    signs.add((tr('Banc : traverse sans toucher', 'School: cross without touching'), _w / 2, y - 46, const Color(0xFF80DEEA)));
  }

  void _checkSchools() {
    final hook = Offset(g.hookX, g.hookY);
    for (final s in swarms) {
      if (!s.school || s.scattered || s.counted) continue;
      if (g.hookY < s.top - 80) continue;
      _teach('banc', tr('Un banc ! Traverse-le sans rien toucher : il attire un poisson rare', 'A school! Cross it without touching: it lures a rare fish'),
          const Color(0xFF80DEEA));
      // Une descente accélérée ou le fantôme passent au travers : rien à gagner.
      if (g.boosts.busy || g._ghost) {
        if (g.hookY > s.top - 30) s.scattered = true;
        continue;
      }
      var bumped = false;
      for (final (f, _) in s.members) {
        if (!identical(f.swarm, s)) continue;
        if ((f.y - g.hookY).abs() < 60 && (f.bodyContains(hook.dx, hook.dy) || (f.mouth - hook).distance < 8)) bumped = true;
      }
      if (bumped) {
        s.scattered = true;
        g._spawnFloater(tr('Banc effrayé !', 'School scared off!'), g.hookX, g.hookY - 30, const Color(0xFFFFCC80));
        Feel.light();
        continue;
      }
      if (!s.throughMiddle && g.hookY >= (s.top + s.bottom) / 2) s.throughMiddle = (g.hookX - s.cx).abs() < s.half;
      if (g.hookY > s.bottom + 26) {
        s.counted = true;
        if (s.throughMiddle) _crossed();
      }
    }
  }

  void _crossed() {
    schools++;
    Feel.medium();
    Feel.play(Sfx.esquive);
    if (schools < schoolsNeeded) {
      g._spawnFloater(tr('Banc traversé ! $schools/$schoolsNeeded', 'School crossed! $schools/$schoolsNeeded'), g.hookX, g.hookY - 40,
          const Color(0xFF80DEEA), big: true);
      return;
    }
    schools = 0;
    final y = min(g.hookY + g.size.y * 0.85, g.boosts._limitFrom(g.hookY / ppm));
    final f = _rare(_w * (0.25 + 0.5 * _rng.nextDouble()), y);
    if (f == null) return;
    f.speed = f.s.speed * 0.8;
    g._showBanner(tr('Le banc attire un poisson rare !', 'The school lures a rare fish!'), 2.4, const Color(0xFFFFD166));
    Feel.play(Sfx.rarete);
  }

  // --- Rencontres ---

  void _spike(double x, double y) {
    final h = HazardObj(Hazard.oursins, x, y);
    g.hazards.add(h);
    spikes.add(h);
  }

  ChestTier _prize(double depth) {
    final r = _rng.nextDouble();
    if (depth >= ChestTier.grosCoffre.minDepth && r < 0.08) return ChestTier.grosCoffre;
    if (depth >= ChestTier.coffre.minDepth && r < 0.4) return ChestTier.coffre;
    return ChestTier.bouteille;
  }

  /// Un trésor au milieu d'une couronne d'oursins, ouverte en haut et en bas.
  void _addTreasure(double y) {
    final cx = _rng.nextBool() ? _w * 0.3 : _w * 0.7, cy = y + 180;
    for (var i = 0; i < 12; i++) {
      // Rien à moins de 50 degrés du haut ni du bas.
      final a = i * pi / 6;
      if (sin(a).abs() > 0.8) continue;
      _spike(cx + cos(a) * 84, cy + sin(a) * 84);
    }
    g.chests
      ..add(Chest(_prize(y / ppm), cx, cy))
      ..add(Chest(ChestTier.bouteille, cx, cy - 46))
      ..add(Chest(ChestTier.bouteille, cx, cy + 46));
    signs.add((tr('Trésor gardé', 'Guarded treasure'), cx, y + 36, const Color(0xFFFFD166)));
    _teach('tresor', tr('Trésor gardé : entre par le haut si tu oses', 'Guarded treasure: go in from the top if you dare'), const Color(0xFFFFD166));
  }

  /// Un poisson rare entouré de gardes qui tournent : un garde accroché prend sa place.
  void _addEscort(double y) {
    final cy = y + 200;
    final rare = _rare(_w / 2, cy);
    final guard = _common(cy / ppm);
    if (rare == null || guard == null) {
      _addTreasure(y);
      return;
    }
    final escort = Swarm(_w / 2, cy, leader: rare);
    rare.swarm = escort;
    for (var i = 0; i < 5; i++) {
      final f = _plain(guard, _w / 2, cy)
        ..len = 36
        ..swarm = escort;
      escort.members.add((f, Offset(i * 2 * pi / 5, 0)));
    }
    swarms.add(escort);
    signs.add((tr('Poisson escorté', 'Escorted fish'), _w / 2, y + 40, rare.sparkleColor));
    _teach('escorte', tr('Un poisson rare et ses gardes : faufile-toi jusqu\'à sa bouche', 'A rare fish and its guards: slip through to its mouth'),
        const Color(0xFFFFD166));
  }

  /// D'un côté, un passage hérissé d'oursins et plein de butin ; de l'autre, de l'eau calme.
  void _addPassage(double y, double length) {
    final left = _rng.nextBool();
    double at(double fromEdge) => left ? fromEdge : _w - fromEdge;
    final wall = _w * 0.36;
    for (var yy = y + 40; yy < y + length - 30; yy += 46) {
      _spike(at(wall), yy);
    }
    _spike(at(26), y + length * 0.33);
    _spike(at(wall * 0.55), y + length * 0.66);
    for (var i = 1; i <= 3; i++) {
      g.chests.add(Chest(ChestTier.bouteille, at(wall * (i.isOdd ? 0.62 : 0.3)), y + length * i / 4.6));
    }
    g.chests.add(Chest(_prize(y / ppm), at(wall * 0.45), y + length - 40));
    signs.add((tr('Passage risqué', 'Risky passage'), at(wall * 0.6), y - 6, const Color(0xFFFF8A65)));
    _teach('passage', tr('Passage risqué : des oursins, mais du butin', 'Risky passage: urchins, but loot'), const Color(0xFFFF8A65));
  }

  /// Fait avancer les bancs et les escortes.
  void animate(double dt) {
    for (var i = swarms.length - 1; i >= 0; i--) {
      final s = swarms[i];
      if (s.cy < g.camY - 500) {
        swarms.removeAt(i);
        continue;
      }
      s.t += dt;
      final lead = s.leader;
      if (lead != null) {
        final free = identical(lead.swarm, s) && !g.caughtFish.contains(lead);
        if (free) {
          final x = _w / 2 + sin(s.t * 0.7) * _w * 0.2;
          lead
            ..dir = cos(s.t * 0.7) >= 0 ? 1 : -1
            ..x = x
            ..y = s.cy + sin(s.t * 1.3) * 8
            ..wobble += dt * 6;
          s.cx = x;
        } else {
          s.scattered = true;
        }
      } else if (!s.scattered) {
        s.cx = s.baseX + sin(s.t * 0.8) * _w * 0.07;
      }
      for (final (f, off) in s.members) {
        // Un poisson recyclé ou accroché n'est plus des leurs.
        if (!identical(f.swarm, s) || g.caughtFish.contains(f)) continue;
        f.wobble += dt * (s.scattered ? 14 : 7);
        if (s.scattered) {
          final away = f.x >= s.cx ? 1.0 : -1.0;
          f
            ..dir = away
            ..x += away * 230 * dt;
        } else if (lead != null) {
          final a = off.dx + s.t * 1.1;
          f
            ..x = s.cx + cos(a) * 86
            ..y = s.cy + sin(a) * 74
            ..dir = -sin(a) >= 0 ? 1 : -1;
        } else {
          f
            ..x = s.cx + off.dx
            ..y = s.cy + off.dy + sin(s.t * 2 + off.dx) * 4;
        }
      }
    }
    spikes.removeWhere((h) => h.y < g.camY - 300);
    signs.removeWhere((s) => s.$3 < g.camY - 100);
  }

  /// Les noms des rencontres et les bancs déjà traversés (coordonnées du monde).
  void drawSigns(Canvas canvas, double h) {
    for (final (text, x, y, color) in signs) {
      if (y < g.camY - 30 || y > g.camY + h + 30) continue;
      g._text(canvas, text, Offset(x.clamp(100.0, max(100.0, _w - 100)), y), size: 15, center: true, outline: true, color: color);
    }
  }

  /// Jauge des bancs, sous la jauge d'air (coordonnées de l'écran).
  void drawGauge(Canvas canvas) {
    if (schools == 0) return;
    final y = g.stats.cards.hooks > 1 ? 100.0 : 80.0;
    g._text(canvas, tr('Bancs', 'Schools'), Offset(18, y - 8), size: 13, outline: true);
    for (var i = 0; i < schoolsNeeded; i++) {
      final c = Offset(84.0 + i * 18, y);
      canvas.drawCircle(c, 6.5, Paint()..color = i < schools ? const Color(0xFF80DEEA) : const Color(0x55000000));
      canvas.drawCircle(c, 6.5, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFFFFDF7));
    }
  }
}
