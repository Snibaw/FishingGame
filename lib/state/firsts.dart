import '../data/achievements.dart';
import '../data/endgame.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../lang.dart';
import 'player.dart';

/// Les « premiers du jeu » : le nom du premier joueur à réussir un exploit. Le jeu dit ce que ce joueur a réussi, le
/// serveur note le premier arrivé (server/src/firsts.js).
///
/// Un exploit de plus : une ligne ici suffit. [done] dit si ce joueur l'a réussi ; absent, seul le serveur l'attribue
/// (les clés « war… », d'équipage).
class FirstFeat {
  const FirstFeat(this.key, this.icon, this._title, [this.done]);
  final String key, icon;
  final Tr _title;
  String get title => _title.text;
  final bool Function(Player p)? done;
}

final int _bosses = allSpecies.where((s) => s.boss).length;

bool _bestiary(Player p) => allSpecies.every((s) => p.bestiary.containsKey(s.id));

bool _collection(Player p) =>
    _bestiary(p) &&
    completionSpecies().every((s) {
      final e = p.bestiary[s.id]!;
      return Variant.values.skip(1).every((v) => e.variants.contains(v.name)) && Mutation.values.skip(1).every((m) => e.mutations.contains(m.name));
    });

final List<FirstFeat> firstFeats = [
  FirstFeat('bubble', 'abyss', const Tr('Première bulle abyssale', 'First abyssal bubble'), (p) => p.abyssBubbles > 0),
  FirstFeat('apex', 'apex', const Tr('Tous les boss en Apex, une ascension', 'Every boss in Apex, one ascension'), (p) => p.achValue(AchMetric.apexAscension) >= _bosses),
  const FirstFeat('war1', 'boarding', Tr('L\'Abordage : 1re victoire', 'Boarding: 1st win')),
  const FirstFeat('war10', 'boarding', Tr('L\'Abordage : 10 victoires', 'Boarding: 10 wins')),
  FirstFeat('asc30', 'ascension', const Tr('30 ascensions', '30 ascensions'), (p) => p.ascensions >= 30),
  FirstFeat('asc50', 'ascension', const Tr('50 ascensions', '50 ascensions'), (p) => p.ascensions >= 50),
  FirstFeat('asc100', 'ascension', const Tr('100 ascensions', '100 ascensions'), (p) => p.ascensions >= 100),
  FirstFeat('oaths', 'flamme', const Tr('Les 4 défis au niveau 100 000', 'All 4 challenges at level 100,000'), (p) => p.allOathsLevel >= Oath.rankLevels.last),
  FirstFeat('bestiary', 'book', const Tr('Bestiaire à 100 %', 'Bestiary 100%'), _bestiary),
  FirstFeat('collection', 'mutation', const Tr('Bestiaire, toutes les mutations et variantes (hors boss)', 'Bestiary, every mutation and variant (bosses excluded)'), _collection),
  FirstFeat('success', 'trophy', const Tr('Tous les succès', 'Every achievement'), (p) => p.achDone(lastAchievement)),
];

/// La variante et la mutation les plus rares : la couleur alternative d'un poisson, la zébrure d'un boss.
const rarestVariant = Variant.shiny, rarestMutation = Mutation.zebre;

/// La clé du premier d'une espèce : un poisson ou un boss.
String firstKeyOf(Species s) => '${s.boss ? 'boss' : 'fish'}:${s.id}';

/// Tout ce que ce joueur a réussi. Les prises rares ne comptent qu'à partir du moment où elles sont notées.
List<String> firstClaims(Player p) => [
      for (final f in firstFeats)
        if (f.done?.call(p) ?? false) f.key,
      ...p.rareCatches,
    ];
