import '../lang.dart';
import '../state/player.dart';
import 'town.dart';

/// Titres montrés aux visiteurs du port. Gagnés en jouant, sans effet sur le jeu.
enum TownTitle {
  mousse(Tr('Jeune pêcheur', 'Young Fisher'), Tr('Dès le départ', 'From the start')),
  explorateur(Tr('Explorateur des fonds', 'Deep Explorer'), Tr('Descends à 1000 m', 'Dive to 1000 m')),
  collectionneur(Tr('Collectionneur', 'Collector'), Tr('200 espèces et variantes', '200 species and variants')),
  chasseur(Tr('Chasseur de boss', 'Boss Hunter'), Tr('Bats 15 boss', 'Beat 15 bosses')),
  ascension(Tr('Voyageur des mers', 'Sea Wanderer'), Tr('5 ascensions', '5 ascensions')),
  batisseur(Tr('Maître du port', 'Port Master'), Tr('Construis tous les lieux', 'Build every place')),
  abysses(Tr('Roi des abysses', 'King of the Abyss'), Tr('Descends à 4000 m', 'Dive to 4000 m')),
  geant(Tr('Pêcheur de géants', 'Giant Catcher'), Tr('Un poisson de 20 m', 'A 20 m fish')),
  perfection(Tr('Main parfaite', 'Perfect Hand'), Tr('60 étoiles de boss', '60 boss stars')),
  legende(Tr('Légende des mers', 'Legend of the Seas'), Tr('30 ascensions', '30 ascensions'));

  const TownTitle(this._label, this._how);
  final Tr _label, _how;
  String get label => _label.text;
  String get how => _how.text;

  bool earned(Player p) => switch (this) {
        mousse => true,
        explorateur => p.bestDepthAll >= 1000,
        collectionneur => p.speciesAndVariants >= 200,
        chasseur => p.uniqueBossesScore >= 15,
        ascension => p.ascensions >= 5,
        batisseur => Place.values.where((x) => x.works).every(p.town.has),
        abysses => p.bestDepthAll >= 4000,
        geant => p.biggestFishCm >= 2000,
        perfection => p.bossStars.values.fold(0, (n, v) => n + starCount(v)) >= 60,
        legende => p.ascensions >= 30,
      };
}

/// Nombre d'étoiles dans une valeur de [Player.bossStars].
int starCount(int bits) => (bits & 1) + (bits >> 1 & 1) + (bits >> 2 & 1);
