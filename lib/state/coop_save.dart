part of 'player.dart';

/// Ma progression en coop : elle est à moi, quel que soit l'ami avec qui je joue.
class CoopSave {
  CoopSave(this.p);
  final Player p;

  final Set<int> won = {};

  /// Les défis réussis, par niveau : 1 pour la 2ᵉ étoile, 2 pour la 3ᵉ.
  final Map<int, int> challenges = {};

  /// Les étoiles d'un niveau, une par bit : réussi, puis les deux défis.
  int starBits(int level) => won.contains(level) ? 1 | (challenges[level] ?? 0) << 1 : 0;

  /// Combien d'étoiles sur 3.
  int starsOf(int level) {
    final b = starBits(level);
    return (b & 1) + (b >> 1 & 1) + (b >> 2 & 1);
  }

  /// Victoires payées aujourd'hui, et dernier essai payé (une reconnexion ne paie pas deux fois).
  int _day = 0, _wins = 0, _lastSeed = 0;

  /// Meilleure plongée du cycle en XP, par monde.
  final List<int> bestXp = List<int>.filled(4, 0);
  void noteDive(int world, int xp) {
    final w = world.clamp(0, 3);
    bestXp[w] = max(bestXp[w], xp);
  }

  /// Le prochain niveau : juste après le plus haut réussi.
  int get next => min(coopLevels.length, won.fold(0, max) + 1);
  int get wonBits => won.fold(0, (a, l) => a | 1 << (l - 1));

  int get fullWinsLeft => max(0, coopFullWins - (_day == missionDay() ? _wins : 0));

  /// Ce que ce niveau me donnerait maintenant : le même niveau paie chacun selon sa meilleure plongée.
  /// Le tout multiplié par le nombre de joueurs [players] : jouer à plusieurs paie vraiment.
  Map<String, num> gains(CoopLevel l, [int players = 1]) {
    final first = !won.contains(l.number), share = first || fullWinsLeft > 0 ? 1.0 : coopLaterShare, d = l.dives * share;
    final team = players.clamp(1, coopMaxPlayers);
    return {
      'coin': p.roadGold(d) * team,
      'xp': max(20 * l.number, (bestXp[p.world.clamp(0, 3)] * d).round()) * team,
      'scale': p.roadScales(d) * team,
      'pearl': (first ? p.roadPearls(l.firstPearls) : max(1, p.roadPearls(l.firstPearls * 0.1 * share))) * team,
      if (p.maxBlackNacreHeld > 0) 'black_nacre': max(1, (p.nacreRecord() * l.nacre * share).round()) * team,
    };
  }

  /// Perles d'un défi d'étoile réussi pour la première fois.
  int starPearls(CoopLevel l) => max(1, p.roadPearls(l.firstPearls * 0.5));

  /// Les défis nouvellement réussis par la dernière victoire, un par bit.
  int lastStars = 0;

  /// La carte et le doublon donnés par la dernière victoire.
  String? lastCard, lastCopy;

  /// Le coffre d'équipage : un toutes les [chestEvery] étoiles réussies. Chaque niveau compte une fois par jour, anciens
  /// compris : les étoiles réussies dans la manche vont dans le coffre, même déjà gagnées avant.
  static const chestEvery = 10;
  int chestStars = 0;
  int _chestDay = 0;
  final Map<int, int> _counted = {};

  /// Le coffre ouvert par la dernière victoire, et son doublon.
  Map<String, num>? lastChest;
  String? lastChestCard;

  void _fillChest(int level, int stars, int seed) {
    lastChest = null;
    lastChestCard = null;
    if (_chestDay != missionDay()) {
      _chestDay = missionDay();
      _counted.clear();
    }
    final more = stars - (_counted[level] ?? 0);
    if (more <= 0) return;
    _counted[level] = stars;
    chestStars += more;
    if (chestStars < chestEvery) return;
    chestStars -= chestEvery;
    const dives = 8.0;
    final got = <String, num>{
      'coin': p.roadGold(dives),
      'xp': max(500, (bestXp[p.world.clamp(0, 3)] * dives).round()),
      'scale': p.roadScales(dives),
      'pearl': max(1, p.roadPearls(300)),
      if (p.maxBlackNacreHeld > 0) 'black_nacre': max(1, (p.nacreRecord() * 0.05).round()),
    };
    final pool = [for (final c in allCards) if (p.cards.contains(c.id) && !p.cardFull(c.id)) c.id];
    if (pool.isNotEmpty) {
      final id = lastChestCard = pool[seed % pool.length];
      p.cardCopies[id] = p.copiesOf(id) + 1;
    }
    p.xp += (got['xp'] ?? 0).toInt();
    p._gain(got);
    lastChest = got;
  }

  /// Niveaux qui finissent par un boss : une victoire payée en entier y donne un doublon.
  static const bossLevels = {5, 10, 15, 20};

  /// Les cartes des niveaux déjà réussis, y compris avant qu'elles existent.
  void grantCards() {
    for (final c in allCards) {
      if (c.coop != null && won.contains(c.coop)) p._grantCard(c.id);
    }
  }

  // --- Trésor partagé ---

  static const giftsReceivedPerDay = 5;
  int _giftDay = 0, _sent = 0, _received = 0;

  /// Un cadeau peut-il encore partir aujourd'hui ? Il est compté tout de suite.
  bool takeGift(int perDay) {
    _newGiftDay();
    if (_sent >= perDay) return false;
    _sent++;
    p._changed();
    return true;
  }

  /// Un équipier m'envoie un petit coffre : les gains, ou null au-delà de la limite du jour.
  Map<String, num>? openGift() {
    _newGiftDay();
    if (_received >= giftsReceivedPerDay) return null;
    _received++;
    final got = <String, num>{'coin': p.roadGold(0.25), 'scale': p.roadScales(0.25), 'pearl': max(1, p.roadPearls(8))};
    p._gain(got);
    return got;
  }

  void _newGiftDay() {
    if (_giftDay == missionDay()) return;
    _giftDay = missionDay();
    _sent = 0;
    _received = 0;
  }

  /// Victoire : les gains, ou null si cet essai est déjà payé.
  Map<String, num>? win(CoopLevel l, int seed, {int players = 1, int stars = 0}) {
    if (seed == _lastSeed) return null;
    _lastSeed = seed;
    final got = gains(l, players);
    lastStars = stars & 3 & ~(challenges[l.number] ?? 0);
    if (lastStars != 0) {
      challenges[l.number] = (challenges[l.number] ?? 0) | lastStars;
      got['pearl'] = got['pearl']! + starPearls(l) * ((lastStars & 1) + (lastStars >> 1)) * players.clamp(1, coopMaxPlayers);
    }
    final full = !won.contains(l.number) || fullWinsLeft > 0;
    if (_day != missionDay()) {
      _day = missionDay();
      _wins = 0;
    }
    _wins++;
    won.add(l.number);
    lastCard = lastCopy = null;
    for (final c in allCards) {
      if (c.coop == l.number && p._grantCard(c.id)) lastCard = c.id;
    }
    grantCards();
    if (lastCard == null && full && bossLevels.contains(l.number)) {
      final pool = [for (final c in allCards) if (c.coop != null && p.cards.contains(c.id) && !p.cardFull(c.id)) c.id];
      if (pool.isNotEmpty) {
        lastCopy = pool[seed % pool.length];
        p.cardCopies[lastCopy!] = p.copiesOf(lastCopy!) + 1;
      }
    }
    _fillChest(l.number, 1 + (stars & 1) + (stars >> 1 & 1), seed);
    p.xp += (got['xp'] ?? 0).toInt();
    p._gain(got);
    return got;
  }

  Map<String, dynamic> toJson() => {'w': won.toList()..sort(), 'd': _day, 'n': _wins, 's': _lastSeed, 'x': bestXp, 'g': [_giftDay, _sent, _received], 't': {for (final e in challenges.entries) '${e.key}': e.value}, 'c': [chestStars, _chestDay, {for (final e in _counted.entries) '${e.key}': e.value}]};

  void fromJson(Object? raw) {
    final j = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    int whole(Object? v) => v is num && v.isFinite ? max(0, v.toInt()) : 0;
    won
      ..clear()
      ..addAll([if (j['w'] case final List<dynamic> l) ...l.map(whole).where((n) => n >= 1 && n <= 40)]);
    challenges.clear();
    if (j['t'] case final Map<String, dynamic> m) {
      for (final e in m.entries) {
        if (int.tryParse(e.key) case final l? when l >= 1 && l <= 40) challenges[l] = whole(e.value) & 3;
      }
    }
    final c = j['c'] is List ? j['c'] as List : const [];
    chestStars = c.length > 2 ? whole(c[0]) % chestEvery : 0;
    _chestDay = c.length > 2 ? whole(c[1]) : 0;
    _counted.clear();
    if (c.length > 2 && c[2] is Map<String, dynamic>) {
      for (final e in (c[2] as Map<String, dynamic>).entries) {
        if (int.tryParse(e.key) case final l?) _counted[l] = whole(e.value);
      }
    }
    _day = whole(j['d']);
    _wins = whole(j['n']);
    _lastSeed = whole(j['s']);
    final g = j['g'] is List ? j['g'] as List : const [];
    _giftDay = g.length > 2 ? whole(g[0]) : 0;
    _sent = g.length > 2 ? whole(g[1]) : 0;
    _received = g.length > 2 ? whole(g[2]) : 0;
    bestXp.fillRange(0, 4, 0);
    if (j['x'] case final List<dynamic> l) {
      for (final (i, v) in l.take(4).indexed) {
        bestXp[i] = whole(v);
      }
    }
  }
}
