part of 'player.dart';

/// Ce que la partie retient de l'équipage : son niveau (pour le bonus hors ligne), les missions en cours,
/// et le personnage montré aux autres. Le reste vit sur le serveur (lib/state/crew.dart).
class CrewSave {
  CrewSave(this.p);
  final Player p;

  /// Niveau de l'équipage actuel (0 : aucun), et le plus haut jamais atteint avec un équipage : les skins restent acquis.
  int level = 0, best = 0;

  double get xpMult => 1 + crewXpPerLevel * level;

  /// Le serveur vient de donner le niveau.
  void sync(int now) {
    if (now == level && now <= best) return;
    level = now;
    best = max(best, now);
    p._changed();
  }

  // --- Personnage ---

  String? _character;
  static const _free = 'marin_mousse';

  /// Les marins communs sont à tout le monde ; les autres viennent avec leur carte.
  bool hasCharacter(String id) => cardById(id)?.rarity == CardRarity.commune || p.cards.contains(id);
  static List<String> get characters => sailorPlace.keys.toList()..sort((a, b) => cardById(a)!.rarity.index - cardById(b)!.rarity.index);

  String get character => _character != null && hasCharacter(_character!) ? _character! : _free;
  set character(String id) {
    if (!sailorPlace.containsKey(id) || !hasCharacter(id)) return;
    _character = id;
    p._changed();
  }

  // --- Missions ---

  int _day = 0;
  final Map<MissionKind, int> _today = {}, _week = {};

  /// Missions réussies que le serveur n'a pas encore comptées, sous la forme « d20444.0 ».
  final Set<String> toSend = {};

  void _roll([DateTime? now]) {
    final d = missionDay(now);
    if (d == _day) return;
    if (missionWeek(d) != missionWeek(_day)) {
      _week.clear();
      _giant = 0;
    }
    _today.clear();
    _day = d;
  }

  /// Les quatre missions : numéro pour le serveur, la mission, et l'avancée (plafonnée à son but).
  List<(String, CrewMission, int)> missions([DateTime? now]) {
    _roll(now);
    final w = missionWeek(_day), d = dailyMission(_day);
    return [
      ('d$_day.0', d, min(d.goal, _today[d.kind] ?? 0)),
      for (final (i, m) in weeklyMissions(w).indexed) ('w$w.$i', m, min(m.goal, _week[m.kind] ?? 0)),
    ];
  }

  /// Mes totaux de la semaine pour les quêtes partagées.
  Map<String, int> weekTotals([DateTime? now]) {
    _roll(now);
    return {'week': missionWeek(_day), for (final k in sharedKinds) k.name: _week[k] ?? 0, giantKind: _giant};
  }

  // --- La pêche au gros ---

  /// La force que j'ai arrachée au géant cette semaine, et la dernière semaine dont le butin est pris.
  int _giant = 0, giantPaid = 0;

  /// Pêches au gros réussies dont le butin est pris.
  int giantWins = 0;

  Map<String, int> openGiant(int week) {
    if (week <= giantPaid) return const {};
    giantPaid = week;
    giantWins++;
    final gains = {
      'coin': p.roadGold(giantLoot.dives),
      'scale': p.roadScales(giantLoot.scales),
      'pearl': p.roadPearls(giantLoot.pearls),
      if (p.maxBlackNacreHeld > 0) 'black_nacre': max(3, (p.maxBlackNacreHeld * giantLoot.nacre).round()),
    };
    p._gain(gains);
    p._changed();
    return gains;
  }

  /// Remet à envoyer toute mission réussie : le serveur ne la compte qu'une fois. Rattrape un but changé par une mise à jour.
  void queueDone([DateTime? now]) => toSend.addAll([for (final (id, m, n) in missions(now)) if (n >= m.goal) id]);

  /// Une plongée se termine : elle ne compte que pour qui a un équipage. [record] : la profondeur déjà atteinte avant.
  void noteDive({required List<Catch> catches, required int chests, required double depth, required double record, DateTime? now}) {
    if (level == 0) return;
    _roll(now);
    final found = {
      MissionKind.prises: catches.length,
      MissionKind.coffres: chests,
      MissionKind.plongees: 1,
      MissionKind.rares: catches.where((c) => c.species.rarity.index >= Rarity.rare.index).length,
      MissionKind.boss: catches.where((c) => c.species.boss).length,
      MissionKind.profondeur: depth >= max(30, record * missionDepthShare) ? 1 : 0,
      MissionKind.variantes: catches.where((c) => c.variant != Variant.normal).length,
    };
    final before = {for (final (id, m, n) in missions(now)) if (n >= m.goal) id};
    found.forEach((k, n) {
      if (n == 0) return;
      _today[k] = (_today[k] ?? 0) + n;
      _week[k] = (_week[k] ?? 0) + n;
    });
    toSend.addAll([for (final (id, m, n) in missions(now)) if (n >= m.goal && !before.contains(id)) id]);
    _giant += giantHit(fish: catches.length, bosses: found[MissionKind.boss]!, depth: depth, record: record);
  }

  // --- Coffre de la semaine ---

  int _chestWeek = 0;
  bool get chestReady => level >= crewChestLevel && _chestWeek != missionWeek(missionDay());

  Map<String, int> openChest() {
    if (!chestReady) return const {};
    _chestWeek = missionWeek(missionDay());
    final c = crewChest(level);
    final gains = {
      'coin': p.roadGold(c.dives),
      'scale': p.roadScales(c.scales),
      'pearl': p.roadPearls(c.pearls),
      if (p.maxBlackNacreHeld > 0) 'black_nacre': max(3, (p.maxBlackNacreHeld * c.nacre).round()),
    };
    p._gain(gains);
    p.countSkin(SkinGoal.coffresEquipage);
    return gains;
  }

  Map<String, dynamic> toJson() => {
        'n': level,
        'b': best,
        'c': _character,
        'd': _day,
        't': {for (final e in _today.entries) e.key.name: e.value},
        'w': {for (final e in _week.entries) e.key.name: e.value},
        's': toSend.toList(),
        'x': _chestWeek,
        'g': _giant,
        'gp': giantPaid,
        'gw': giantWins,
      };

  void fromJson(Object? raw) {
    final j = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    int whole(Object? v) => v is num && v.isFinite ? max(0, v.toInt()) : 0;
    void counts(Object? v, Map<MissionKind, int> into) {
      into.clear();
      if (v is! Map) return;
      for (final k in MissionKind.values) {
        if (whole(v[k.name]) case final n when n > 0) into[k] = n;
      }
    }

    level = whole(j['n']);
    best = max(level, whole(j['b']));
    _character = j['c'] is String ? j['c'] as String : null;
    _day = whole(j['d']);
    counts(j['t'], _today);
    counts(j['w'], _week);
    toSend
      ..clear()
      ..addAll([if (j['s'] case final List<dynamic> l) ...l.whereType<String>()]);
    _chestWeek = whole(j['x']);
    _giant = whole(j['g']);
    giantPaid = whole(j['gp']);
    giantWins = whole(j['gw']);
  }
}
