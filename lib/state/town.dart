part of 'player.dart';

/// Une commande de la criée : tant de poissons d'une région contre de l'or.
class FishOrder {
  FishOrder(this.zone, this.count, this.share);
  final Zone zone;
  final int count;

  /// Prix, en plongées moyennes.
  double share;
}

/// Un lieu construit.
class TownPlace {
  TownPlace(this.place, int now) : since = List.filled(place == Place.casiers ? 4 : 1, now);
  final Place place;

  /// Début de la production en cours (millisecondes), un par casier.
  final List<int> since;
  final Map<TownUpgrade, int> levels = {};
  final List<String?> posts = [null, null];

  int level(TownUpgrade u) => levels[u] ?? 0;
  int get total => TownUpgrade.values.fold(0, (n, u) => n + level(u));

  TownFlag? get flag => TownFlag.of(total);
  int get openPosts => total >= secondPostLevel ? 2 : 1;
}

/// Le marchand : parti, il revient au bout de ce temps.
const merchantAway = Duration(hours: 6);

/// Poissons qu'il demande selon leur rareté (une plongée en rapporte environ cinq).
const merchantAsks = {Rarity.commun: 10, Rarity.peuCommun: 6, Rarity.rare: 3, Rarity.epique: 1};

/// La ville du port : production, marins, commandes, repas, objectifs.
class Town {
  Town(this.p);
  final Player p;

  final Map<Place, TownPlace> places = {};

  /// Récoltes faites dans chaque lieu (objectifs).
  final Map<Place, int> visits = {};
  final Set<Place> chestsTaken = {};

  /// Heures de travail de chaque marin.
  final Map<String, double> work = {};

  final List<FishOrder> orders = [];
  int _orderSince = 0;

  /// Poissons en caisse, par région : ceux des bateaux et ceux des plongées.
  final Map<Zone, int> crates = {};

  /// Espèce que le marchand attend (null : il est parti), ce qu'il en a déjà, et l'heure de son retour.
  String? _merchantFish;
  int merchantGot = 0, _merchantNext = 0;

  Dish? dish;
  int dishDives = 0;
  double dishForce = 1;
  int shards = 0;

  // --- La vitrine : ce que voient les visiteurs ---

  /// Fermé aux visites.
  bool closed = false;
  String? _favourite;
  TownTitle? _title;

  /// Poisson préféré : celui choisi, sinon le plus grand jamais pêché.
  Species? get favourite {
    if (p.bestiary.containsKey(_favourite)) return speciesById(_favourite!);
    final l = p.bestiary.entries.where((e) => e.value.count > 0).toList();
    return l.isEmpty ? null : speciesById(l.reduce((a, b) => a.value.bestSize >= b.value.bestSize ? a : b).key);
  }

  TownTitle get shownTitle => _title ?? TownTitle.mousse;

  void show({Species? fish, TownTitle? title, bool? closed}) {
    if (fish != null && p.bestiary.containsKey(fish.id)) _favourite = fish.id;
    if (title != null && title.earned(p)) _title = title;
    this.closed = closed ?? this.closed;
    p._changed();
  }

  /// Or et écailles des 20 dernières plongées du cycle, par monde.
  final Map<int, List<(double, int)>> recent = {};
  static const recentSize = 20;

  static int _ms([DateTime? now]) => (now ?? DateTime.now()).millisecondsSinceEpoch;

  // --- Ce que vaut une plongée ---

  void noteDive(int world, num gold, int scales) {
    final l = recent[world] ??= [];
    l.add((Upgrade.clampGold(gold.toDouble().roundToDouble()), scales));
    if (l.length > recentSize) l.removeAt(0);
  }

  double get diveGold {
    final l = recent[p.world] ?? const [];
    final low = 45 * (1 + p.level * 0.5);
    return l.isEmpty ? low * 2 : max(low, l.fold(0.0, (a, e) => a + e.$1) / l.length);
  }

  double get diveScales {
    final l = recent[p.world] ?? const [];
    final low = 30 * p.ascensionScaleMult;
    return l.isEmpty ? low * 2 : max(low, l.fold(0.0, (a, e) => a + e.$2) / l.length);
  }

  // --- Lieux ---

  bool open(Place x) => x.ascensions > 0 ? p.ascensions >= x.ascensions : p.level >= x.level || p.ascensions > 0;
  bool has(Place x) => x.works ? places.containsKey(x) : open(x);

  double priceOf(Place x) => _cap(x.price.toDouble() * p.worldCostMult);
  static double _cap(double v) => Upgrade.clampGold(v.roundToDouble());
  bool canBuild(Place x) => x.works && open(x) && !has(x) && p.gold >= priceOf(x);

  void build(Place x, [DateTime? now]) {
    if (!canBuild(x)) return;
    p.gold -= priceOf(x);
    places[x] = TownPlace(x, _ms(now));
    p._changed();
  }

  int get cap => TownUpgrade.capAt(p.ascensions);
  double costOf(TownPlace t, TownUpgrade u) => _cap(u.costAt(t.place, t.level(u)) * p.worldCostMult);
  bool canUpgrade(TownPlace t, TownUpgrade u) {
    final lv = t.level(u);
    final nacre = u.nacreAt(lv);
    return lv < cap && p.gold >= costOf(t, u) && p.pearls >= u.pearlsAt(lv) && (nacre <= 0 || p.blackNacre >= nacre);
  }

  void upgrade(TownPlace t, TownUpgrade u, [DateTime? now]) {
    if (!canUpgrade(t, u)) return;
    final lv = t.level(u);
    p.gold -= costOf(t, u);
    p.pearls -= u.pearlsAt(lv);
    p.blackNacre = max(0, p.blackNacre - u.nacreAt(lv));
    _keepStored(() => t.levels[u] = lv + 1, now);
    p._changed();
  }

  /// Ce que contient un lieu plein, à une constante près : sert à comparer avant et après un changement.
  double _room(TownPlace t) => switch (t.place) {
        Place.fumoir => maxMeals(t.level(TownUpgrade.stock)).toDouble(),
        Place.casiers => mult(t) * hours(t),
        _ => sqrt(mult(t)) * hours(t),
      };

  /// Une amélioration ou un marin ne changent que la suite : ce qui est déjà produit (or, repas, prix des
  /// commandes en attente) garde sa valeur, au lieu d'être recompté avec les nouveaux chiffres.
  void _keepStored(void Function() change, [DateTime? now]) {
    final before = [
      for (final t in places.values) (t, _room(t), mult(t), [for (var i = 0; i < t.since.length; i++) fill(t, i, now)]),
    ];
    change();
    for (final (t, room, m, fills) in before) {
      for (var i = 0; i < fills.length; i++) {
        final f = min(1.0, fills[i] * room / _room(t));
        t.since[i] = _ms(now) - (f * hours(t) * 3600000).round();
      }
      if (t.place == Place.criee) {
        for (final o in orders) {
          o.share *= m / mult(t);
        }
      }
    }
  }

  // --- Marins ---

  /// Où travaille un marin : un lieu, ou null s'il est sur un bateau ou libre.
  Place? postOf(String id) => places.values.where((t) => t.posts.contains(id)).firstOrNull?.place;
  int jobLevel(String id) => jobLevelAt(work[id] ?? 0);
  double sailorBonusOf(String id, Place x) => (sailorBonus + jobBonus * (jobLevel(id) - 1)) * (sailorPlace[id] == x ? 2 : 1);

  Iterable<String> _crew(TownPlace t) => t.posts.take(t.openPosts).whereType<String>().where(p.cards.contains);

  Duo? duoOf(TownPlace t) => Duo.of(_crew(t));

  bool hire(TownPlace t, int post, String? id, [DateTime? now]) {
    if (post >= t.openPosts) return false;
    if (id != null && !p.ownedSailors.contains(id)) return false;
    _keepStored(() {
      if (id != null) {
        for (final o in places.values) {
          for (var i = 0; i < 2; i++) {
            if (o.posts[i] == id) o.posts[i] = null;
          }
        }
        for (final b in p.fleet.values) {
          if (b.sailor == id) p.setSailor(b, null);
        }
      }
      t.posts[post] = id;
    }, now);
    p._changed();
    return true;
  }

  void _work(Iterable<String?> crew, double hours) {
    for (final id in crew.whereType<String>()) {
      work[id] = (work[id] ?? 0) + hours;
    }
  }

  /// Production du lieu par rapport à un lieu neuf et vide.
  double mult(TownPlace t) =>
      TownUpgrade.productionMult(t.level(TownUpgrade.production)) *
      _crew(t).fold(1.0, (n, id) => n + sailorBonusOf(id, t.place)) *
      (duoOf(t) != null ? 2 : 1);

  // --- Temps ---

  double hours(TownPlace t) {
    final x = t.place;
    if (x == Place.fumoir) return mealHours(t.level(TownUpgrade.stock)) / sqrt(mult(t)) * maxMeals(t.level(TownUpgrade.stock));
    return x.hours + (x.maxHours - x.hours) * TownUpgrade.curve(t.level(TownUpgrade.stock));
  }

  double fill(TownPlace t, [int i = 0, DateTime? now]) {
    final ms = _ms(now);
    if (t.since[i] > ms) t.since[i] = ms;
    return min(1, (ms - t.since[i]) / 3600000 / hours(t));
  }

  /// Quelque chose vaut le détour dans ce lieu.
  bool ready(Place x, [DateTime? now]) {
    switch (x) {
      case Place.quai:
        return p.anyHoldFull;
      case Place.phare:
        return p.anyExcursionBack;
      case Place.auberge:
        return false;
      case Place.criee:
        if (!has(x)) return false;
        refreshOrders(now: now);
        return orders.any(canDeliver);
      case Place.fumoir:
        return has(x) && mealsReady(now) > 0 && dishDives == 0;
      default:
        final t = places[x];
        return t != null && [for (var i = 0; i < t.since.length; i++) i].any((i) => fill(t, i, now) >= 1);
    }
  }

  bool get anyReady => Place.values.any(ready) || goalReady != null || merchantReady;

  // --- Marchand ---

  Species? get merchantFish => _merchantFish == null ? null : speciesById(_merchantFish!);
  int get merchantNeed => merchantAsks[merchantFish?.rarity] ?? 0;
  bool get merchantReady => _merchantFish != null && merchantGot >= merchantNeed;

  bool _catchable(Species s) =>
      !s.boss && merchantAsks.containsKey(s.rarity) && s.world == p.world && s.minDepth <= max(60.0, p.worldCycleBest);

  /// Le fait accoster quand son heure est venue. Une commande devenue impossible (ascension, autre monde) change.
  void refreshMerchant({DateTime? now, Random? rng}) {
    if (!open(Place.quai)) return;
    final s = merchantFish;
    if (s != null && (merchantReady || _catchable(s))) return;
    if (s == null && _ms(now) < _merchantNext) return;
    final pool = [
      for (final id in p.bestiary.keys)
        if (_catchable(speciesById(id))) id,
    ];
    _merchantFish = pool.isEmpty ? null : pool[(rng ?? Random()).nextInt(pool.length)];
    merchantGot = 0;
  }

  /// Un poisson pêché en plongée.
  void noteCatch(String id) {
    if (id == _merchantFish && !merchantReady) merchantGot++;
  }

  Map<String, num> get merchantPay => {
        'coin': _cap(diveGold * 2),
        'scale': (diveScales * 1.5).round(),
        'pearl': p.roadPearls(30),
      };

  /// Le marchand paie et reprend la mer.
  Map<String, num> claimMerchant([DateTime? now]) {
    if (!merchantReady) return const {};
    final gains = merchantPay;
    _give(gains);
    p.countSkin(SkinGoal.livraisons);
    dismissMerchant(now);
    return gains;
  }

  void dismissMerchant([DateTime? now]) {
    _merchantFish = null;
    merchantGot = 0;
    _merchantNext = _ms(now) + merchantAway.inMilliseconds;
    p._changed();
  }

  // --- Récolte ---

  /// Ce que donne un lieu (ou un seul casier) rempli à [f], avant le tirage de qualité.
  Map<String, num> yieldOf(TownPlace t, double f) {
    final m = mult(t), long = hours(t) / t.place.hours;
    // La nacre de la cale a ses propres compagnons (voir [Player.nacreRecord]).
    if (t.place != Place.cale) f *= p.companionPortMult;
    return switch (t.place) {
      Place.casiers => {'scale': (diveScales * potDive * m * long * f).round()},
      Place.huitres => {'pearl': (oysterPearls * p.ascensionScaleMult * p.pearlGainMult * sqrt(m) * long * f).floor()},
      Place.atelier => {'shard': (workshopShards * sqrt(m) * long * f).floor()},
      Place.cale => {'black_nacre': (max(3, p.nacreRecord(nacreTownPart) * abyssNacre) * sqrt(m) * long * f).floor()},
      _ => const {},
    };
  }

  /// Vide un lieu (ou le casier [i]). [doubled] : la qualité a doublé la récolte.
  ({Map<String, num> gains, bool doubled}) collect(TownPlace t, {int i = 0, DateTime? now, Random? rng}) {
    final f = fill(t, i, now);
    final gains = yieldOf(t, f)..removeWhere((_, n) => n <= 0);
    if (gains.isEmpty) return (gains: gains, doubled: false);
    final doubled = (rng ?? Random()).nextDouble() < TownUpgrade.doubleChance(t.level(TownUpgrade.qualite));
    if (doubled) gains.updateAll((_, n) => n * 2);
    _work(_crew(t), f * hours(t) / t.since.length);
    t.since[i] = _ms(now);
    _give(gains);
    visits[t.place] = (visits[t.place] ?? 0) + 1;
    p.countSkin(SkinGoal.recoltes);
    p._changed();
    return (gains: gains, doubled: doubled);
  }

  void _give(Map<String, num> gains) {
    p._addGold(gains['coin'] ?? 0);
    p.scales += (gains['scale'] ?? 0).toInt();
    p.pearls += (gains['pearl'] ?? 0).toInt();
    p.blackNacre += (gains['black_nacre'] ?? 0).toInt();
    shards += (gains['shard'] ?? 0).toInt();
  }

  // --- Coups de pouce ---

  Map<String, num> _divePart(double share) {
    final gains = {'coin': _cap(diveGold * share), 'scale': (diveScales * share).round()};
    _give(gains);
    p._changed();
    return gains;
  }

  /// Ce qu'un visiteur m'a laissé : une caisse (les gains rendus), ou un lieu qui avance ([Place] rendu).
  /// Un lieu que je n'ai pas devient une caisse.
  ({Place? place, Map<String, num> gains}) receiveBoost(String what, [DateTime? now]) {
    final t = places.values.where((t) => t.place.name == what).firstOrNull;
    if (t == null) return (place: null, gains: _divePart(boostCrate));
    for (var i = 0; i < t.since.length; i++) {
      final filled = min(1.0, fill(t, i, now) + boostSpeed);
      t.since[i] = _ms(now) - (filled * hours(t) * 3600000).round();
    }
    p._changed();
    return (place: t.place, gains: const {});
  }

  /// Le merci pour le coup de pouce donné chez un ami.
  Map<String, num> thankBoost() => _divePart(boostThanks);

  // --- Criée ---

  /// Délai entre deux commandes : un quart d'heure, moitié moins avec le stock au maximum.
  int get _orderMs => (orderMinutes(places[Place.criee]?.level(TownUpgrade.stock) ?? 0) * 60000).round();

  void addCrates(Zone z, int n) {
    if (n > 0) crates[z] = min(9999, (crates[z] ?? 0) + n);
  }

  /// Poissons par heure que les bateaux ramènent d'une région.
  double _catchRate(Zone z) => p.fleet.values
      .where((b) => p.boatZone(b) == z)
      .fold(0.0, (a, b) => a + p.boatFishPerHour(b) * p.boatLoad(b) / p.boatHoldHours(b));

  /// Les commandes arrivent une par une, tant qu'il reste de la place.
  void refreshOrders({DateTime? now, Random? rng}) {
    final t = places[Place.criee];
    if (t == null) return;
    final ms = _ms(now), room = maxOrders(t.level(TownUpgrade.stock)), wait = _orderMs;
    if (_orderSince == 0) _orderSince = ms - wait;
    if (_orderSince > ms) _orderSince = ms;
    while (orders.length < room && ms - _orderSince >= wait) {
      _orderSince += wait;
      orders.add(_newOrder(rng ?? Random()));
    }
    // Plein : le délai suivant ne commence qu'après une livraison.
    if (orders.length >= room) _orderSince = ms;
  }

  FishOrder _newOrder(Random rng) {
    final boats = {for (final b in p.fleet.values) p.boatZone(b)}.toList();
    final own = [for (final z in Zone.of(p.world)) if (z == Zone.of(p.world).first || p.reachOf(p.world) >= z.top + 60) z];
    final pool = boats.isNotEmpty ? boats : own.take(3).toList();
    final z = pool[rng.nextInt(pool.length)];
    final n = max(10.0, _catchRate(z) * 0.2) * (0.7 + 0.8 * rng.nextDouble());
    return FishOrder(z, max(5, (n / 5).round() * 5), orderDive * (0.7 + 0.6 * rng.nextDouble()));
  }

  Duration nextOrderIn([DateTime? now]) => Duration(milliseconds: max(0, _orderSince + _orderMs - _ms(now)));

  double orderGold(FishOrder o) => _cap(diveGold * o.share * mult(places[Place.criee]!));
  bool canDeliver(FishOrder o) => (crates[o.zone] ?? 0) >= o.count;

  ({Map<String, num> gains, bool doubled})? deliver(FishOrder o, {Random? rng, DateTime? now}) {
    final t = places[Place.criee];
    if (t == null || !orders.contains(o) || !canDeliver(o)) return null;
    refreshOrders(now: now);
    final doubled = (rng ?? Random()).nextDouble() < TownUpgrade.doubleChance(t.level(TownUpgrade.qualite));
    final gains = {'coin': orderGold(o) * (doubled ? 2 : 1)};
    crates[o.zone] = crates[o.zone]! - o.count;
    orders.remove(o);
    _work(_crew(t), 0.25);
    _give(gains);
    visits[Place.criee] = (visits[Place.criee] ?? 0) + 1;
    p._changed();
    return (gains: gains, doubled: doubled);
  }

  void refuse(FishOrder o) {
    orders.remove(o);
    p._changed();
  }

  // --- Fumoir ---

  int mealsReady([DateTime? now]) {
    final t = places[Place.fumoir];
    if (t == null) return 0;
    return (fill(t, 0, now) * maxMeals(t.level(TownUpgrade.stock)) + 1e-6).floor();
  }

  /// Force des plats du fumoir : la production la fait monter.
  double get kitchenForce => TownUpgrade.productionMult(places[Place.fumoir]?.level(TownUpgrade.production) ?? 0);

  bool serve(Dish d, {DateTime? now, Random? rng}) {
    final t = places[Place.fumoir];
    if (t == null || mealsReady(now) == 0) return false;
    final all = maxMeals(t.level(TownUpgrade.stock));
    final left = fill(t, 0, now) - 1 / all;
    final double_ = (rng ?? Random()).nextDouble() < TownUpgrade.doubleChance(t.level(TownUpgrade.qualite));
    t.since[0] = _ms(now) - (max(0, left) * hours(t) * 3600000).round();
    _work(_crew(t), hours(t) / all);
    final n = Dish.dives * (double_ ? 2 : 1);
    dishDives = dish == d ? min(30, dishDives + n) : n;
    dish = d;
    dishForce = kitchenForce;
    visits[Place.fumoir] = (visits[Place.fumoir] ?? 0) + 1;
    p._changed();
    return true;
  }

  Dish? get activeDish => dishDives > 0 ? dish : null;
  void eatOne() {
    if (dishDives > 0 && --dishDives == 0) dish = null;
  }

  // --- Atelier ---

  bool get canCraft => shards >= shardsPerCopy && p.doublonTargets.isNotEmpty;
  void craft(String id) {
    if (!canCraft || !p.doublonTargets.any((c) => c.id == id)) return;
    shards -= shardsPerCopy;
    p.giveDuplicate(id);
  }

  /// Quand toutes les cartes sont pleines (Ascension 20+), les fragments deviennent des Jetons de Forge.
  bool get canCraftToken => shards >= shardsPerCopy && p.doublonTargets.isEmpty && p.forgeUnlocked;
  void craftToken() {
    if (!canCraftToken) return;
    shards -= shardsPerCopy;
    p.forgeTokens++;
    p._changed();
  }

  // --- Le carnet du port : cinq objectifs par lieu, puis un coffre ---

  static const _u = BoatUpgrade.values;

  List<(String, bool)> goalsOf(Place x) {
    final t = places[x], v = visits[x] ?? 0;
    int lv(TownUpgrade u) => t?.level(u) ?? 0;
    final boats = p.fleet.values;
    switch (x) {
      case Place.quai:
        final best = boats.fold(0, (n, b) => max(n, _u.fold(0, (a, u) => a + b.level(u))));
        return [
          (tr('Achète un bateau', 'Buy a boat'), boats.isNotEmpty),
          (tr('Récolte une cale', 'Empty a hold'), v >= 1),
          (tr('Embarque un marin', 'Take a sailor aboard'), boats.any((b) => b.sailor != null)),
          (tr('Achète 5 améliorations pour un bateau', 'Buy 5 upgrades for one boat'), best >= 5),
          (tr('Achète un deuxième bateau', 'Buy a second boat'), boats.length >= 2),
        ];
      case Place.auberge:
        final sailors = p.ownedSailors.length;
        final posted = p.ownedSailors.where(p.sailorBusy).length;
        final job = p.ownedSailors.fold(0, (n, id) => max(n, jobLevel(id)));
        return [
          (tr('Recrute un marin', 'Recruit a sailor'), sailors >= 1),
          (tr('Donne un travail à 2 marins', 'Give 2 sailors a job'), posted >= 2),
          (tr('Mène un marin au métier 3', 'Raise a sailor to job level 3'), job >= 3),
          (tr('Recrute 6 marins', 'Recruit 6 sailors'), sailors >= 6),
          (tr('Forme un duo dans un lieu', 'Form a duo in one place'), places.values.any((t) => duoOf(t) != null)),
        ];
      case Place.aquarium:
        final tanks = p.aquariumLevels.where((l) => l > 0).length;
        final shown = p.aquariumFish.whereType<String>().length;
        return [
          (tr('Ouvre un bassin', 'Open a tank'), tanks >= 1),
          (tr('Mets un poisson dans un bassin', 'Put a fish in a tank'), shown >= 1),
          (tr('Ouvre 3 bassins', 'Open 3 tanks'), tanks >= 3),
          (tr('Monte un bassin au niveau 5', 'Raise a tank to level 5'), p.aquariumLevels.any((l) => l >= 5)),
          (tr('Expose 5 poissons', 'Show 5 fish'), shown >= 5),
        ];
      case Place.phare:
        return [
          for (final n in const [1, 3, 8, 20, 50])
            (n == 1 ? tr('Envoie un bateau en excursion', 'Send a boat on an expedition') : tr('Ramène $n excursions', 'Bring back $n expeditions'), v >= n),
        ];
      default:
        final (once, many) = switch (x) {
          Place.casiers => (tr('Relève un casier', 'Lift a crab pot'), tr('Relève 20 casiers', 'Lift 20 crab pots')),
          Place.criee => (tr('Livre une commande', 'Deliver an order'), tr('Livre 20 commandes', 'Deliver 20 orders')),
          Place.fumoir => (tr('Mange un repas du fumoir', 'Eat a smokehouse meal'), tr('Mange 20 repas', 'Eat 20 meals')),
          _ => (tr('Récolte ce lieu', 'Collect from this place'), tr('Récolte-le 20 fois', 'Collect from it 20 times')),
        };
        return [
          (tr('Construis ce lieu', 'Build this place'), t != null),
          (once, v >= 1),
          (tr('Donne-lui un marin', 'Give it a sailor'), t != null && t.posts.any((s) => s != null)),
          (tr('Monte sa production au niveau 5', 'Raise its production to level 5'), lv(TownUpgrade.production) >= 5),
          (many, v >= 20),
        ];
    }
  }

  /// Le lieu ouvert le moins avancé dans le carnet, avec son prochain objectif (null : coffre prêt).
  ({Place place, String? next, int done})? get goal {
    ({Place place, String? next, int done})? best;
    for (final x in Place.values) {
      if (!open(x) || chestsTaken.contains(x)) continue;
      final g = goalsOf(x), done = g.where((e) => e.$2).length;
      if (best == null || done < best.done) best = (place: x, next: g.where((e) => !e.$2).firstOrNull?.$1, done: done);
    }
    return best;
  }

  Place? get goalReady => Place.values.where((x) => open(x) && !chestsTaken.contains(x) && goalsOf(x).every((e) => e.$2)).firstOrNull;

  Map<String, num> takeChest(Place x) {
    if (!open(x) || chestsTaken.contains(x) || !goalsOf(x).every((e) => e.$2)) return const {};
    chestsTaken.add(x);
    final gains = <String, num>{'coin': p.roadGold(3), 'scale': p.roadScales(2), 'pearl': p.roadPearls(75)};
    p._gain(gains);
    p._changed();
    return gains;
  }

  /// Ascension : la ville reste, ce qui n'est pas ramassé est perdu, les plongées repartent de zéro.
  void ascend() {
    final now = _ms();
    recent.clear();
    for (final t in places.values) {
      t.since.fillRange(0, t.since.length, now);
    }
  }

  /// Heure où tout sera plein (null : rien ne produit).
  DateTime? fullAt([DateTime? now]) {
    now ??= DateTime.now();
    DateTime? end;
    for (final t in places.values) {
      if (t.place == Place.criee) continue;
      for (var i = 0; i < t.since.length; i++) {
        final at = now.add(Duration(seconds: ((1 - fill(t, i, now)) * hours(t) * 3600).round()));
        if (end == null || at.isAfter(end)) end = at;
      }
    }
    return end;
  }

  // --- Sauvegarde ---

  Map<String, dynamic> toJson() => {
        'l': {
          for (final t in places.values)
            t.place.name: {
              's': t.since,
              'n': [for (final u in TownUpgrade.values) t.level(u)],
              'm': t.posts,
            },
        },
        'v': {for (final e in visits.entries) e.key.name: e.value},
        'c': [for (final x in chestsTaken) x.name],
        'w': {for (final e in work.entries) e.key: (e.value * 100).round() / 100},
        'o': [for (final o in orders) [o.zone.name, o.count, (o.share * 1000000).round() / 1000000]],
        'os': _orderSince,
        'k': {for (final e in crates.entries) e.key.name: e.value},
        'd': [dish?.name, dishDives, dishForce],
        'f': shards,
        'm': [_merchantFish, merchantGot, _merchantNext],
        'e': [closed, _favourite, _title?.name],
        'r': {
          for (final e in recent.entries) '${e.key}': [for (final d in e.value) [d.$1, d.$2]],
        },
      };

  /// L'aquarium n'est plus un bâtiment : sa construction et ses améliorations sont rendues, au tarif du monde en
  /// cours. Il n'est plus réécrit dans la partie, qui n'est donc remboursée qu'une fois ; ses marins sont libres.
  void _refundAquarium(List<dynamic> levels) {
    var gold = _cap(oldAquariumPrice.toDouble() * p.worldCostMult).toDouble();
    var total = 0;
    for (final (i, n) in levels.indexed.take(TownUpgrade.values.length)) {
      final u = TownUpgrade.values[i], top = (n as num).toInt().clamp(0, TownUpgrade.maxLevel);
      total += top;
      for (var lv = 0; lv < top; lv++) {
        gold += _cap(u.costFor(oldAquariumPrice, lv) * p.worldCostMult);
        p.pearls += u.pearlsAt(lv);
        p.blackNacre += u.nacreAt(lv);
      }
    }
    p._addGold(_cap(gold), countTotal: false);
    // Son fanion d'or compte toujours pour le bateau qui en demande.
    if (total >= TownFlag.or.from) p.skinCounts['aquariumOr'] = 1;
  }

  void fromJson(Map<String, dynamic>? j) {
    places.clear();
    visits.clear();
    chestsTaken.clear();
    work.clear();
    orders.clear();
    crates.clear();
    recent.clear();
    dish = null;
    dishDives = shards = _orderSince = 0;
    dishForce = 1;
    _merchantFish = null;
    merchantGot = _merchantNext = 0;
    closed = false;
    _favourite = null;
    _title = null;
    if (j == null) return;
    T? named<T extends Enum>(List<T> all, Object? n) => all.where((e) => e.name == n).firstOrNull;
    Map<String, dynamic> map(String k) => j[k] as Map<String, dynamic>? ?? const {};
    List<dynamic> list(Object? v) => v as List<dynamic>? ?? const [];
    final now = _ms();
    map('l').forEach((k, v) {
      final x = named(Place.values, k);
      if (x == Place.aquarium && v is Map<String, dynamic>) _refundAquarium(list(v['n']));
      if (x == null || !x.works || v is! Map<String, dynamic>) return;
      final t = places[x] = TownPlace(x, now);
      for (final (i, s) in list(v['s']).indexed.take(t.since.length)) {
        t.since[i] = (s as num).toInt();
      }
      for (final (i, n) in list(v['n']).indexed.take(TownUpgrade.values.length)) {
        t.levels[TownUpgrade.values[i]] = (n as num).toInt().clamp(0, TownUpgrade.maxLevel);
      }
      for (final (i, m) in list(v['m']).indexed.take(2)) {
        t.posts[i] = m as String?;
      }
    });
    if (list(j['e']) case [final bool c, final String? f, final String? t]) {
      closed = c;
      _favourite = f;
      _title = named(TownTitle.values, t);
    }
    map('v').forEach((k, v) {
      if (named(Place.values, k) case final x?) visits[x] = (v as num).toInt();
    });
    chestsTaken.addAll(list(j['c']).map((n) => named(Place.values, n)).whereType<Place>());
    map('w').forEach((k, v) => work[k] = (v as num).toDouble());
    for (final o in list(j['o']).whereType<List<dynamic>>()) {
      if (named(Zone.values, o[0]) case final z?) orders.add(FishOrder(z, (o[1] as num).toInt(), (o[2] as num).toDouble()));
    }
    _orderSince = (j['os'] as num? ?? 0).toInt();
    map('k').forEach((k, v) {
      if (named(Zone.values, k) case final z?) crates[z] = (v as num).toInt();
    });
    final d = list(j['d']);
    if (d.length == 3) {
      dish = named(Dish.values, d[0]);
      dishDives = dish == null ? 0 : (d[1] as num).toInt();
      dishForce = (d[2] as num).toDouble();
    }
    shards = (j['f'] as num? ?? 0).toInt();
    if (list(j['m']) case [final String? f, final num got, final num next]) {
      _merchantFish = f != null && merchantAsks.containsKey(speciesById(f).rarity) ? f : null;
      merchantGot = got.toInt();
      _merchantNext = next.toInt();
    }
    map('r').forEach((k, v) {
      recent[int.parse(k)] = [for (final e in list(v).whereType<List<dynamic>>()) (Upgrade.clampGold((e[0] as num).toDouble()), (e[1] as num).toInt())];
    });
  }
}
