import '../data/endgame.dart';
import '../game/boat_painter.dart' show wornRod;
import '../data/species.dart';
import '../data/titles.dart';
import '../data/town.dart';
import 'player.dart';

/// Le profil public d'un joueur : ce qu'il montre de lui, et rien d'autre.
class Profile {
  Profile._(this.level, this.ascensions, this.character, this.boat, this.sailor, this.rod, this.hook, this.trail, this.title, this.fish, this.fishCm, this.bestiary, this.stats);

  final int level, ascensions;
  final String character;
  final BoatSkin boat;
  final CharSkin sailor;
  final String rod;
  final HookSkin hook;
  final TrailSkin trail;
  final TownTitle title;
  final Species? fish;
  final double fishCm;

  /// Espèces pêchées : combien, la plus grande en centimètres, et le nombre de variantes.
  final Map<Species, (int, int, int)> bestiary;

  /// Statistiques, par nom ([statNames]).
  final Map<String, num> stats;

  static const statNames = ['plongees', 'prises', 'especes', 'variantes', 'boss', 'etoiles', 'or', 'plongee', 'combo', 'coffres', 'm0', 'm1', 'm2', 'm3', 'taille'];

  /// Ce que les équipiers voient sur leur bateau.
  static Map<String, dynamic> look(Player p) => {'c': p.crew.character, 'n': p.level, 'a': p.ascensions, 'k': p.boatSkin.name, 'p': p.charSkin.name, 'd': p.rodSkin.name, 'b': [for (var w = 0; w < 4; w++) p.bestDepthOf(w).round()]};

  static Map<String, dynamic> data(Player p) {
    final fish = p.town.favourite;
    final reals = [for (final e in p.bestiary.entries) if (e.value.count > 0) e];
    return {
      ...look(p),
      'h': p.hookSkin.name,
      'r': p.trailSkin.name,
      't': p.town.shownTitle.name,
      'f': fish == null ? null : [fish.id, p.bestiary[fish.id]!.bestSize.round()],
      'b': {for (final e in reals) e.key: [e.value.count, e.value.bestSize.round(), e.value.variants.length]},
      's': {
        'plongees': p.dives,
        'prises': p.totalCatches,
        'especes': reals.length,
        'variantes': reals.fold<int>(0, (n, e) => n + e.value.variants.length),
        'boss': p.bossWins,
        'etoiles': p.bossStars.values.fold<int>(0, (n, v) => n + starCount(v)),
        'or': p.totalGoldEarned,
        'plongee': p.bestDiveGold,
        'combo': p.bestCombo,
        'coffres': p.totalChests,
        for (var w = 0; w < 4; w++) 'm$w': p.bestDepthOf(w).round(),
        'taille': p.biggestFishCm.round(),
      },
    };
  }

  static Profile preview(Player p) => read(data(p));

  /// Lit un profil reçu du serveur. Tout ce qui est inconnu (jeu plus récent) ou abîmé est ignoré.
  static Profile read(Map<String, dynamic> j) {
    final known = {for (final s in allSpecies) s.id: s, skeletonId: skeletonBoss};
    int whole(Object? v) => v is num && v.isFinite ? v.toInt().clamp(0, 9000000000000000000) : 0;
    num big(Object? v) => v is num && v.isFinite ? v.toDouble().clamp(0, 1e300) : 0;
    T? named<T extends Enum>(List<T> all, Object? n) => all.where((e) => e.name == n).firstOrNull;
    Map<String, dynamic> map(Object? v) => v is Map<String, dynamic> ? v : const {};
    final f = j['f'] is List ? j['f'] as List : const [];
    return Profile._(
      whole(j['n']),
      whole(j['a']),
      sailorPlace.containsKey(j['c']) ? j['c'] as String : 'marin_mousse',
      named(BoatSkin.values, j['k']) ?? BoatSkin.classique,
      named(CharSkin.values, j['p']) ?? CharSkin.marin,
      wornRod(j['d'], j['k'], j['p']),
      named(HookSkin.values, j['h']) ?? HookSkin.classique,
      named(TrailSkin.values, j['r']) ?? TrailSkin.classique,
      named(TownTitle.values, j['t']) ?? TownTitle.mousse,
      f.isEmpty ? null : known[f[0]],
      f.length < 2 ? 0 : whole(f[1]).toDouble(),
      {
        for (final e in map(j['b']).entries)
          if (e.value case [final n, final cm, final v] when known[e.key] != null) known[e.key]!: (whole(n), whole(cm), whole(v)),
      },
      {for (final n in statNames) n: (n == 'or' || n == 'plongee') ? big(map(j['s'])[n]) : whole(map(j['s'])[n])},
    );
  }
}

/// Un profil et ce que le serveur sait du joueur.
class PlayerPage {
  const PlayerPage(this.name, this.profile, {this.port = false, this.lastSeen, this.crew, this.crewLevel = 0, this.crewFlag});
  final String name;
  final Profile profile;

  /// Son port est ouvert aux visites.
  final bool port;
  final int? lastSeen;
  final String? crew;
  final int crewLevel;
  final Object? crewFlag;
}
