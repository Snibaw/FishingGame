import '../data/endgame.dart';
import '../data/fleet.dart';
import '../data/species.dart';
import '../data/titles.dart';
import '../data/town.dart';
import '../data/variants.dart';
import '../game/boat_painter.dart' show wornRod;
import 'player.dart';

/// Un port vu par un visiteur : tout ce qui est public, et rien d'autre.
class TownView {
  TownView._(this.level, this.ascensions, this.levels, this.boats, this.skin, this.sailor, this.rod, this.title, this.fish, this.fishCm, this.aquarium, this.stars);

  final int level, ascensions;

  /// Lieux construits et niveaux de leurs trois améliorations.
  final Map<Place, List<int>> levels;
  final List<BoatType> boats;
  final BoatSkin skin;
  final CharSkin sailor;
  final String rod;
  final TownTitle title;
  final Species? fish;
  final double fishCm;
  final List<(Species, Variant, Mutation)> aquarium;
  final Map<String, int> stars;

  int total(Place x) => levels[x]?.fold<int>(0, (a, b) => a + b) ?? 0;
  int get starTotal => stars.values.fold(0, (n, v) => n + starCount(v));

  /// Boss vaincus, les plus beaux d'abord : le plus d'étoiles, puis le monde et la profondeur.
  List<String> get trophies {
    final l = stars.entries.where((e) => e.value & 1 != 0).toList()
      ..sort((a, b) {
        final x = speciesById(a.key), y = speciesById(b.key), d = starCount(b.value) - starCount(a.value);
        return d != 0 ? d : (y.world != x.world ? y.world - x.world : y.minDepth.compareTo(x.minDepth));
      });
    return [for (final e in l) e.key];
  }

  /// Ce que le joueur envoie avec sa partie (null : port fermé aux visites).
  static Map<String, dynamic>? of(Player p) => p.town.closed ? null : _write(p);

  /// Ton propre port, comme les autres le voient.
  static TownView preview(Player p) => read(_write(p));

  static Map<String, dynamic> _write(Player p) {
    final fish = p.town.favourite;
    return {
      'n': p.level,
      'a': p.ascensions,
      'l': {for (final t in p.town.places.values) t.place.name: [for (final u in TownUpgrade.values) t.level(u)]},
      'b': [for (final b in p.fleet.keys) b.name],
      'k': p.boatSkin.name,
      'p': p.charSkin.name,
      't': p.town.shownTitle.name,
      'f': fish == null ? null : [fish.id, p.bestiary[fish.id]!.bestSize.round()],
      'q': [
        for (final (i, id) in p.aquariumFish.indexed)
          if (id != null) [id, p.aquariumVariants[i] ?? '', p.aquariumMutations[i] ?? ''],
      ],
      'o': p.bossStars,
    };
  }

  /// Lit un port reçu du serveur. Tout ce qui est inconnu (jeu plus récent) ou abîmé est ignoré.
  static TownView read(Map<String, dynamic> j) {
    final known = {for (final s in allSpecies) s.id: s, skeletonId: skeletonBoss};
    int whole(Object? v, [int most = 1000000]) => v is num && v.isFinite ? v.toInt().clamp(0, most) : 0;
    T? named<T extends Enum>(List<T> all, Object? n) => all.where((e) => e.name == n).firstOrNull;
    List<dynamic> list(Object? v) => v is List ? v : const [];
    Map<String, dynamic> map(Object? v) => v is Map<String, dynamic> ? v : const {};
    final f = list(j['f']);
    return TownView._(
      whole(j['n']),
      whole(j['a']),
      {
        for (final e in map(j['l']).entries)
          ?named(Place.values, e.key): [for (final n in list(e.value).take(TownUpgrade.values.length)) whole(n, TownUpgrade.maxLevel)],
      },
      [for (final n in list(j['b'])) ?named(BoatType.values, n)],
      named(BoatSkin.values, j['k']) ?? BoatSkin.classique,
      named(CharSkin.values, j['p']) ?? CharSkin.marin,
      wornRod(j['d'], j['k'], j['p']),
      named(TownTitle.values, j['t']) ?? TownTitle.mousse,
      f.isEmpty ? null : known[f[0]],
      f.length < 2 ? 0 : whole(f[1]).toDouble(),
      [
        for (final q in list(j['q']).take(aquariumMaxTanks))
          if (q is List && q.length == 3 && known[q[0]] != null)
            (known[q[0]]!, named(Variant.values, q[1]) ?? Variant.normal, named(Mutation.values, q[2]) ?? Mutation.aucune),
      ],
      {
        for (final e in map(j['o']).entries)
          if (known[e.key] != null) e.key: whole(e.value, 7),
      },
    );
  }
}
