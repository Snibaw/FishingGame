import 'dart:math';

import '../lang.dart';
import 'boss_stars.dart';
import 'endgame.dart';
import 'species.dart';
import 'town.dart';
import 'variants.dart';
import 'zones.dart';

/// Succès permanents : des objectifs à long terme, payés en écailles et en perles.
/// On équilibre ici (paliers et récompenses).
enum AchMetric {
  prises('rank_species'),
  profondeur('rank_depth'),
  especes('book'),
  variantes('star'),
  boss('trophy'),
  or('rank_gold'),
  combo('rank_combo'),
  coffres('chest'),
  niveau('xp'),
  ascensions('ascension'),
  cartes('card'),
  taille('rank_size'),

  // Le « 100 % » : un succès chacun, avec son propre compteur.
  especesSurface('book'),
  especesEnglouties('recif'),
  variantesMer('variante'),
  variantesPrehistoire('monde_prehistoire'),
  variantesVolcan('monde_volcan'),
  variantesAstral('monde_astral'),
  variantesToutes('star'),
  port('port'),
  bathyscaphe('bathyscaphe'),
  compagnons('paw'),
  bossTous('rank_boss'),
  bossApex('crane'),
  maitrise('rank_species'),
  mutations('mutation'),
  etoilesBoss('trophy'),
  defis('flamme'),
  aquarium('aquarium'),
  monuments('monument'),
  constellations('constellation'),

  // Les succès à skins : un chacun, avec le skin à gagner.
  combatsBoss('trophy'),
  comboParfait('rank_combo'),
  niveauGivre('xp'),
  sardines('rank_species'),
  poissonsCoop('rank_species'),
  serieQuotidienne('flamme'),
  bredouilles('rank_size'),
  nuits('constellation'),
  apexAscension('crane'),
  toutLeReste('trophy');

  const AchMetric(this.icon);

  /// Icône de assets/ui/icons.
  final String icon;
}

class Achievement {
  const Achievement(this.id, this._title, this._text, this.metric, this.goal, {this.scales = 0, this.pearls = 0, this.share = 0});

  final String id;
  final Tr _title, _text;
  String get title => _title.text;
  String get text => _text.text;
  final AchMetric metric;
  final num goal;
  final int scales, pearls;

  /// En pour cent du record d'écailles et de perles : la récompense vaut ça si c'est plus que [scales] et [pearls].
  final int share;
}

List<Achievement> _tiers(AchMetric m, String id, List<(Tr, Tr, num, int, int)> t) => [
      for (var i = 0; i < t.length; i++) Achievement('${id}_$i', t[i].$1, t[i].$2, m, t[i].$3, scales: t[i].$4, pearls: t[i].$5),
    ];

final List<Achievement> baseAchievements = [
  ..._tiers(AchMetric.prises, 'prises', [
    (Tr('Premières prises', 'First Catches'), Tr('Attrape 10 poissons', 'Catch 10 fish'), 10, 20, 0),
    (Tr('Pêcheur du dimanche', 'Sunday Fisher'), Tr('Attrape 100 poissons', 'Catch 100 fish'), 100, 60, 0),
    (Tr('Pêcheur confirmé', 'Seasoned Fisher'), Tr('Attrape 500 poissons', 'Catch 500 fish'), 500, 150, 20),
    (Tr('Loup de mer', 'Sea Dog'), Tr('Attrape 1 000 poissons', 'Catch 1,000 fish'), 1000, 300, 60),
    (Tr('Filet d\'or', 'Golden Net'), Tr('Attrape 2 000 poissons', 'Catch 2,000 fish'), 2000, 3000, 200),
  ]),
  ..._tiers(AchMetric.profondeur, 'prof', [
    (Tr('Tête sous l\'eau', 'Head Underwater'), Tr('Descends à 80 m', 'Dive to 80 m'), 80, 20, 0),
    (Tr('Grand bleu', 'Big Blue'), Tr('Descends à 200 m', 'Dive to 200 m'), 200, 50, 0),
    (Tr('Plongeur', 'Diver'), Tr('Descends à 400 m', 'Dive to 400 m'), 400, 100, 10),
    (Tr('Crépuscule', 'Twilight'), Tr('Descends à 700 m', 'Dive to 700 m'), 700, 150, 30),
    (Tr('Abysses', 'Abyss'), Tr('Descends à 1 000 m', 'Dive to 1,000 m'), 1000, 250, 60),
    (Tr('Gueule de la fosse', 'Maw of the Trench'), Tr('Descends à 1 600 m', 'Dive to 1,600 m'), 1600, 1500, 120),
    (Tr('Sous la limite', 'Beyond the Limit'), Tr('Descends à 2 400 m', 'Dive to 2,400 m'), 2400, 8000, 300),
    (Tr('Le vrai fond', 'The True Bottom'), Tr('Descends à 3 800 m', 'Dive to 3,800 m'), 3800, 30000, 600),
  ]),
  ..._tiers(AchMetric.especes, 'esp', [
    (Tr('Curieux', 'Curious'), Tr('Découvre 5 espèces', 'Discover 5 species'), 5, 30, 0),
    (Tr('Naturaliste', 'Naturalist'), Tr('Découvre 12 espèces', 'Discover 12 species'), 12, 80, 10),
    (Tr('Savant', 'Scholar'), Tr('Découvre 20 espèces', 'Discover 20 species'), 20, 200, 40),
    (Tr('Conservateur', 'Curator'), Tr('Découvre 60 espèces', 'Discover 60 species'), 60, 2000, 150),
    (Tr('Encyclopédie', 'Encyclopedia'), Tr('Découvre 100 espèces', 'Discover 100 species'), 100, 6000, 300),
    (Tr('Tout le bestiaire', 'The Whole Bestiary'), Tr('Découvre 157 espèces', 'Discover 157 species'), 157, 25000, 800),
  ]),
  ..._tiers(AchMetric.variantes, 'var', [
    (Tr('Ça brille !', 'It\'s Shiny!'), Tr('Attrape une première variante', 'Catch your first variant'), 1, 30, 0),
    (Tr('Collectionneur', 'Collector'), Tr('Trouve 10 variantes différentes', 'Find 10 different variants'), 10, 120, 20),
    (Tr('Chasseur de reflets', 'Shimmer Hunter'), Tr('Trouve 25 variantes différentes', 'Find 25 different variants'), 25, 250, 60),
    (Tr('Galerie de reflets', 'Shimmer Gallery'), Tr('Trouve 75 variantes différentes', 'Find 75 different variants'), 75, 3000, 200),
    (Tr('Arc-en-ciel complet', 'Full Rainbow'), Tr('Trouve 200 variantes différentes', 'Find 200 different variants'), 200, 15000, 500),
  ]),
  ..._tiers(AchMetric.boss, 'boss', [
    (Tr('Premier trophée', 'First Trophy'), Tr('Bats un boss', 'Beat a boss'), 1, 50, 10),
    (Tr('Chasseur de monstres', 'Monster Hunter'), Tr('Bats 3 boss', 'Beat 3 bosses'), 3, 120, 30),
    (Tr('Légende des mers', 'Legend of the Seas'), Tr('Bats 10 boss', 'Beat 10 bosses'), 10, 300, 80),
    (Tr('Fléau des géants', 'Bane of Giants'), Tr('Bats 40 boss', 'Beat 40 bosses'), 40, 3000, 200),
    (Tr('Dernier des titans', 'Last of the Titans'), Tr('Bats 100 boss', 'Beat 100 bosses'), 100, 10000, 400),
    (Tr('Roi des abysses', 'King of the Abyss'), Tr('Bats 250 boss', 'Beat 250 bosses'), 250, 30000, 800),
  ]),
  ..._tiers(AchMetric.or, 'or', [
    (Tr('Petite bourse', 'Small Purse'), Tr('Gagne 1 000 or au total', 'Earn 1,000 gold in total'), 1000, 20, 0),
    (Tr('Bonne affaire', 'Good Deal'), Tr('Gagne 20 000 or au total', 'Earn 20,000 gold in total'), 20000, 80, 0),
    (Tr('Armateur', 'Shipowner'), Tr('Gagne 250 000 or au total', 'Earn 250,000 gold in total'), 250000, 200, 30),
    (Tr('Magnat de la criée', 'Market Tycoon'), Tr('Gagne 2 000 000 or au total', 'Earn 2,000,000 gold in total'), 2000000, 400, 80),
    (Tr('Milliardaire', 'Billionaire'), Tr('Gagne 1 milliard d\'or au total', 'Earn 1 billion gold in total'), 1000000000, 4000, 200),
    (Tr('Banque des océans', 'Bank of the Oceans'), Tr('Gagne 1 000 milliards d\'or au total', 'Earn 1 trillion gold in total'), 1000000000000, 12000, 400),
    (Tr('Plus riche que la mer', 'Richer than the Sea'), Tr('Gagne 1 million de milliards d\'or au total', 'Earn 1 quadrillion gold in total'), 1000000000000000, 40000, 900),
  ]),
  ..._tiers(AchMetric.combo, 'combo', [
    (Tr('Enchaînement', 'Chain'), Tr('Fais un combo de 5', 'Reach a combo of 5'), 5, 30, 0),
    (Tr('Virtuose', 'Virtuoso'), Tr('Fais un combo de 15', 'Reach a combo of 15'), 15, 100, 10),
    (Tr('Intouchable', 'Untouchable'), Tr('Fais un combo de 30', 'Reach a combo of 30'), 30, 250, 40),
    (Tr('Danse avec les bancs', 'Dancing with Shoals'), Tr('Fais un combo de 60', 'Reach a combo of 60'), 60, 3000, 150),
    (Tr('Fantôme', 'Ghost'), Tr('Fais un combo de 100', 'Reach a combo of 100'), 100, 10000, 400),
  ]),
  ..._tiers(AchMetric.coffres, 'coffres', [
    (Tr('Trésor !', 'Treasure!'), Tr('Remonte 5 coffres ou bouteilles', 'Bring up 5 chests or bottles'), 5, 30, 0),
    (Tr('Chercheur d\'épaves', 'Wreck Seeker'), Tr('Remonte 20 coffres ou bouteilles', 'Bring up 20 chests or bottles'), 20, 120, 10),
    (Tr('Pilleur des fonds', 'Seabed Raider'), Tr('Remonte 60 coffres ou bouteilles', 'Bring up 60 chests or bottles'), 60, 250, 40),
    (Tr('Trésorier des abysses', 'Treasurer of the Abyss'), Tr('Remonte 200 coffres ou bouteilles', 'Bring up 200 chests or bottles'), 200, 5000, 250),
  ]),
  ..._tiers(AchMetric.niveau, 'niv', [
    (Tr('Apprenti', 'Apprentice'), Tr('Atteins le niveau 10', 'Reach level 10'), 10, 40, 0),
    (Tr('Matelot', 'Deckhand'), Tr('Atteins le niveau 20', 'Reach level 20'), 20, 100, 10),
    (Tr('Capitaine', 'Captain'), Tr('Atteins le niveau 25', 'Reach level 25'), 25, 150, 30),
    (Tr('Amiral', 'Admiral'), Tr('Atteins le niveau 100', 'Reach level 100'), 100, 2000, 100),
    (Tr('Vieux loup', 'Old Salt'), Tr('Atteins le niveau 300', 'Reach level 300'), 300, 6000, 250),
    (Tr('Légende vivante', 'Living Legend'), Tr('Atteins le niveau 1 000', 'Reach level 1,000'), 1000, 20000, 600),
  ]),
  ..._tiers(AchMetric.ascensions, 'asc', [
    (Tr('Renaissance', 'Rebirth'), Tr('Fais une ascension', 'Ascend once'), 1, 200, 50),
    (Tr('Vieux sage', 'Old Sage'), Tr('Fais 3 ascensions', 'Ascend 3 times'), 3, 400, 120),
    (Tr('Habitué du recommencement', 'Used to Starting Over'), Tr('Fais 7 ascensions', 'Ascend 7 times'), 7, 2500, 200),
    (Tr('Maître du temps', 'Master of Time'), Tr('Fais 15 ascensions', 'Ascend 15 times'), 15, 10000, 400),
    (Tr('Au-delà des mers', 'Beyond the Seas'), Tr('Fais 25 ascensions', 'Ascend 25 times'), 25, 30000, 800),
    (Tr('Éternel', 'Eternal'), Tr('Fais 30 ascensions', 'Ascend 30 times'), 30, 60000, 1500),
  ]),
  ..._tiers(AchMetric.cartes, 'cartes', [
    (Tr('Premier paquet', 'First Pack'), Tr('Possède 10 cartes', 'Own 10 cards'), 10, 40, 0),
    (Tr('Joueur de cartes', 'Card Player'), Tr('Possède 25 cartes', 'Own 25 cards'), 25, 120, 20),
    (Tr('Grand collectionneur', 'Great Collector'), Tr('Possède 40 cartes', 'Own 40 cards'), 40, 300, 60),
    (Tr('Main pleine', 'Full Hand'), Tr('Possède 80 cartes', 'Own 80 cards'), 80, 4000, 200),
    (Tr('Le jeu complet', 'The Complete Deck'), Tr('Possède 120 cartes', 'Own 120 cards'), 120, 15000, 600),
  ]),
  ..._tiers(AchMetric.taille, 'taille', [
    (Tr('Belle bête', 'What a Beast'), Tr('Attrape un poisson de plus d\'1 m', 'Catch a fish over 1 m long'), 100, 40, 0),
    (Tr('Monstre marin', 'Sea Monster'), Tr('Attrape un poisson de plus de 3 m', 'Catch a fish over 3 m long'), 300, 150, 20),
    (Tr('Plus long que le bateau', 'Longer than the Boat'), Tr('Attrape un poisson de plus de 15 m', 'Catch a fish over 15 m long'), 1500, 4000, 200),
  ]),
];

/// Les espèces (hors boss) d'un monde, ou de tous ([world] null), englouties ou non ([sunken] null : les deux).
List<Species> completionSpecies({int? world, bool? sunken}) => [
      for (final s in allSpecies)
        if (!s.boss && (world == null || s.world == world) && (sunken == null || (s.homeDepth >= abyssDepth) == sunken)) s,
    ];

final int _species = completionSpecies().length;
final int _bosses = allSpecies.where((s) => s.boss).length;
final int _variants = Variant.values.length - 1, _mutations = Mutation.values.length - 1;

/// Tout finir : un succès par sujet. Les objectifs suivent les tables du jeu.
final List<Achievement> completionAchievements = [
  Achievement('cent_especes', const Tr('La mer au grand complet', 'The Whole Sea'), const Tr('Découvre toutes les espèces des mers non englouties', 'Discover every species of the seas that are not sunken'),
      AchMetric.especesSurface, completionSpecies(sunken: false).length, scales: 20000, pearls: 600, share: 2),
  Achievement('cent_engloutis', const Tr('Rien ne reste englouti', 'Nothing Stays Sunken'), const Tr('Découvre toutes les espèces des mondes engloutis', 'Discover every species of the sunken worlds'),
      AchMetric.especesEnglouties, completionSpecies(sunken: true).length, scales: 40000, pearls: 1000, share: 3),
  for (final (w, m, title, text, scales, pearls, share) in const [
    (0, AchMetric.variantesMer, Tr('Les couleurs de la mer', 'Colors of the Sea'), Tr('Toutes les variantes de la mer (hors engloutis)', 'Every variant of the Sea (sunken excluded)'), 40000, 1000, 3),
    (1, AchMetric.variantesPrehistoire, Tr('Les couleurs d\'antan', 'Colors of the Past'), Tr('Toutes les variantes de la préhistoire (hors engloutis)', 'Every variant of Prehistory (sunken excluded)'), 50000, 1200, 3),
    (2, AchMetric.variantesVolcan, Tr('Les couleurs du feu', 'Colors of Fire'), Tr('Toutes les variantes du volcan (hors engloutis)', 'Every variant of the Volcano (sunken excluded)'), 60000, 1400, 4),
    (3, AchMetric.variantesAstral, Tr('Les couleurs des astres', 'Colors of the Stars'), Tr('Toutes les variantes de la mer astrale (hors engloutis)', 'Every variant of the Astral Sea (sunken excluded)'), 70000, 1600, 4),
  ])
    Achievement('cent_variantes_$w', title, text, m, completionSpecies(world: w, sunken: false).length * _variants, scales: scales, pearls: pearls, share: share),
  Achievement('cent_variantes', const Tr('Toutes les couleurs', 'Every Color'), const Tr('Toutes les variantes de toutes les espèces, engloutis compris', 'Every variant of every species, sunken included'),
      AchMetric.variantesToutes, _species * _variants, scales: 200000, pearls: 5000, share: 10),
  Achievement('cent_port', const Tr('Le port parfait', 'The Perfect Harbor'), const Tr('Monte toutes les améliorations des lieux du port au maximum', 'Max out every upgrade of the harbor places'),
      AchMetric.port, Place.values.where((p) => p.works).length * TownUpgrade.values.length * TownUpgrade.maxLevel, scales: 100000, pearls: 2500, share: 5),
  Achievement('cent_bathyscaphe', const Tr('Maître des abysses', 'Master of the Abyss'), const Tr('Monte le bathyscaphe au niveau 4', 'Upgrade the bathyscaphe to level 4'),
      AchMetric.bathyscaphe, bathyscapheGoldCosts.length, scales: 60000, pearls: 1500, share: 3),
  Achievement('cent_compagnons', const Tr('La fine équipe', 'The Dream Team'), const Tr('Monte tous les compagnons au niveau maximum', 'Max out every companion'),
      AchMetric.compagnons, Mascot.values.length, scales: 100000, pearls: 2500, share: 5),
  Achievement('cent_boss', const Tr('Aucun ne manque', 'Not One Missing'), Tr('Bats les $_bosses boss différents', 'Beat all $_bosses different bosses'),
      AchMetric.bossTous, _bosses, scales: 30000, pearls: 800, share: 2),
  Achievement('cent_apex', const Tr('Au sommet de la chaîne', 'Apex of the Apex'), Tr('Bats les $_bosses boss en mode Apex', 'Beat all $_bosses bosses in Apex mode'),
      AchMetric.bossApex, _bosses, scales: 80000, pearls: 2000, share: 4),
  Achievement('cent_maitrise', const Tr('Sur le bout des doigts', 'Know Them by Heart'), const Tr('Gagne les 5 étoiles de toutes les espèces', 'Earn all 5 stars of every species'),
      AchMetric.maitrise, _species, scales: 80000, pearls: 2000, share: 4),
  Achievement('cent_mutations', const Tr('Le cabinet de curiosités', 'Cabinet of Curiosities'), const Tr('Attrape toutes les mutations de toutes les espèces', 'Catch every mutation of every species'),
      AchMetric.mutations, _species * _mutations, scales: 150000, pearls: 4000, share: 8),
  Achievement('cent_etoiles', const Tr('Sans faute', 'Flawless'), const Tr('Gagne les 3 étoiles de tous les boss', 'Earn all 3 stars of every boss'),
      AchMetric.etoilesBoss, _bosses * BossStar.values.length, scales: 100000, pearls: 2500, share: 5),
  Achievement('cent_defis', const Tr('Parole tenue', 'Word Kept'), const Tr('Monte les 4 défis d\'ascension au rang V', 'Bring all 4 ascension challenges to rank V'),
      AchMetric.defis, Oath.values.length * Oath.maxRank, scales: 60000, pearls: 1500, share: 3),
  Achievement('cent_aquarium', const Tr('Le grand aquarium', 'The Grand Aquarium'), const Tr('Monte les 10 bassins de l\'aquarium au niveau maximum', 'Max out all 10 aquarium tanks'),
      AchMetric.aquarium, aquariumMaxTanks * aquariumMaxLevel, scales: 60000, pearls: 1500, share: 3),
  Achievement('cent_monuments', const Tr('La ville monumentale', 'The Monumental Town'), const Tr('Monte tous les monuments à 10 étoiles', 'Raise every monument to 10 stars'),
      AchMetric.monuments, Monument.values.length * Monument.maxStars, scales: 80000, pearls: 2000, share: 4),
  Achievement('cent_constellations', const Tr('La tête dans les étoiles', 'Head in the Stars'), const Tr('Gagne les 100 étoiles de constellation', 'Earn all 100 constellation stars'),
      AchMetric.constellations, 100, scales: 60000, pearls: 1500, share: 3),
];

/// Les succès à skins : chacun donne un bateau, ou tout un ensemble (bateau, marin, canne, hameçon, traînée).
final List<Achievement> skinAchievements = [
  const Achievement('skin_guerrier', Tr('Cœur de lion', 'Lion Heart'), Tr('Gagne 100 combats de boss', 'Win 100 boss fights'), AchMetric.combatsBoss, 100, scales: 30000, pearls: 800, share: 2),
  const Achievement('skin_samourai', Tr('L\'œil du cyclone', 'Eye of the Storm'), Tr('Fais un combo de 150', 'Reach a combo of 150'), AchMetric.comboParfait, 150, scales: 60000, pearls: 1500, share: 3),
  const Achievement('skin_glace', Tr('Plus vieux que la banquise', 'Older than the Ice'), Tr('Atteins le niveau 100 000', 'Reach level 100,000'), AchMetric.niveauGivre, 100000, scales: 80000, pearls: 2000, share: 4),
  const Achievement('skin_chat', Tr('La part du chat', 'The Cat\'s Share'), Tr('Attrape 100 sardines', 'Catch 100 sardines'), AchMetric.sardines, 100, scales: 500, pearls: 50),
  const Achievement('skin_loutre', Tr('La bande de loutres', 'The Otter Gang'), Tr('Pêche 100 poissons en coop (plongées à plusieurs et niveaux)', 'Catch 100 fish in co-op (shared dives and levels)'), AchMetric.poissonsCoop, 100, scales: 30000, pearls: 800, share: 2),
  const Achievement('skin_capybara', Tr('Sans se presser', 'No Rush'), Tr('Atteins le jour 14 de la série quotidienne', 'Reach day 14 of the daily streak'), AchMetric.serieQuotidienne, 14, scales: 2000, pearls: 100),
  const Achievement('skin_requin', Tr('Bredouille et fier', 'Empty-Handed and Proud'), Tr('Rentre 20 fois bredouille', 'Come back empty-handed 20 times'), AchMetric.bredouilles, 20, scales: 1000, pearls: 80),
  const Achievement('skin_ramen', Tr('Petit creux de minuit', 'Midnight Snack'), Tr('Plonge 10 fois entre minuit et 5 h', 'Dive 10 times between midnight and 5 a.m.'), AchMetric.nuits, 10, scales: 1000, pearls: 80),
  const Achievement('skin_souverain', Tr('Souverain des mers', 'Ruler of the Seas'), Tr('Bats les 64 boss en mode Apex dans la même ascension', 'Beat all 64 bosses in Apex mode within one ascension'), AchMetric.apexAscension, 64, scales: 150000, pearls: 4000, share: 8),
];

/// Le dernier de tous : il demande tous les autres.
final Achievement lastAchievement = Achievement('skin_maudit', const Tr('La malédiction', 'The Curse'), const Tr('Ramasse tous les autres succès du jeu', 'Collect every other achievement in the game'),
    AchMetric.toutLeReste, baseAchievements.length + completionAchievements.length + skinAchievements.length, scales: 200000, pearls: 5000, share: 10);

final List<Achievement> achievements = [...baseAchievements, ...completionAchievements, ...skinAchievements, lastAchievement];

/// Série de connexion : la récompense d'un jour, sans fin. L'or est multiplié par le niveau.
class StreakGift {
  const StreakGift({this.gold = 0, this.scales = 0, this.pearls = 0, this.pack, this.bait = 0, this.nacre = false, this.duplicate = false});

  final int gold, scales, pearls;

  /// Tirage de carte offert, avec la rareté minimale garantie (index de CardRarity), ou null.
  final int? pack;

  /// Plongées d'appât scintillant offertes.
  final int bait;

  /// De la nacre noire et un doublon de carte, pour ceux qui ont de quoi les recevoir.
  final bool nacre, duplicate;

  /// Les grands jours, mis en valeur : une carte.
  bool get big => pack != null;

  /// La première semaine : la même pour tout le monde, les suivantes ne descendent jamais en dessous.
  static const _firstWeek = [
    StreakGift(gold: 60),
    StreakGift(pack: 0),
    StreakGift(gold: 120),
    StreakGift(scales: 60),
    StreakGift(pearls: 20),
    StreakGift(gold: 250),
    StreakGift(pearls: 25, pack: 4),
  ];

  /// À partir du jour 8 : une semaine de nouveaux cadeaux, qui grossissent chaque semaine.
  static const _nextWeeks = [
    StreakGift(gold: 150),
    StreakGift(scales: 40, pack: 3),
    StreakGift(gold: 150, bait: 3),
    StreakGift(scales: 150),
    StreakGift(pearls: 40, nacre: true),
    StreakGift(gold: 400, duplicate: true),
    StreakGift(pearls: 50, pack: 4),
  ];

  /// Grands jours : 14, puis tous les 30, et mieux encore tous les 100.
  static const _day14 = StreakGift(gold: 400, pearls: 60, pack: 5);
  static const _every30 = StreakGift(gold: 600, scales: 250, pearls: 120, pack: 5, nacre: true);
  static const _every100 = StreakGift(gold: 1200, scales: 600, pearls: 300, pack: 6, nacre: true, duplicate: true);

  static bool isMilestone(int day) => day == 14 || (day > 0 && (day % 30 == 0 || day % 100 == 0));
  static int nextMilestone(int day) {
    var d = day + 1;
    while (!isMilestone(d)) {
      d++;
    }
    return d;
  }

  /// Semaines au-delà de la deuxième : +10 % chacune, jusqu'à ×3.
  static double _growth(int day) => min(3.0, 1 + 0.1 * max(0, (day - 1) ~/ 7 - 1));

  /// [milestones] : faux quand ce grand jour a déjà été ramassé (série perdue puis retrouvée).
  static StreakGift forDay(int day, {bool milestones = true}) {
    if (day <= 7) return _firstWeek[max(0, day - 1)];
    final g = milestones && isMilestone(day)
        ? (day % 100 == 0 ? _every100 : (day % 30 == 0 ? _every30 : _day14))
        : _nextWeeks[(day - 1) % 7];
    final k = _growth(day);
    return StreakGift(
        gold: (g.gold * k).round(),
        scales: (g.scales * k).round(),
        pearls: (g.pearls * k).round(),
        pack: g.pack,
        bait: g.bait,
        nacre: g.nacre,
        duplicate: g.duplicate);
  }
}

/// Le carnet de bord : une petite histoire en missions, une à la fois, dans l'ordre.
class CarnetPage {
  const CarnetPage(this._title, this._story, this._task, this.metric, this.goal, {this.scales = 0, this.pearls = 0});

  final Tr _title;
  String get title => _title.text;

  /// Le récit de la page.
  final Tr _story;
  String get story => _story.text;

  /// La mission, en une phrase.
  final Tr _task;
  String get task => _task.text;
  final AchMetric metric;
  final num goal;
  final int scales, pearls;
}

const List<CarnetPage> carnet = [
  CarnetPage(Tr('Le vieux carnet', 'The Old Logbook'), Tr('Un vieux carnet de bord traîne dans la cabine. Chaque page a sa mission.', 'An old logbook lies around in the cabin. Every page holds a mission.'),
      Tr('Attrape 20 poissons', 'Catch 20 fish'), AchMetric.prises, 20, scales: 30),
  CarnetPage(Tr('La baie du matin', 'Morning Bay'), Tr('Sous la surface, les algues cachent la vraie pêche. Va voir plus bas.', 'Below the surface, seaweed hides the real fishing. Go look deeper.'),
      Tr('Descends à 65 m', 'Dive to 65 m'), AchMetric.profondeur, 65, scales: 40),
  CarnetPage(Tr('Le crabe de la jetée', 'The Crab of the Pier'), Tr('Un crabe énorme vit sous la jetée. Les pêcheurs du coin le craignent.', 'A huge crab lives under the pier. The local fishers fear it.'),
      Tr('Bats ton premier boss', 'Beat your first boss'), AchMetric.boss, 1, scales: 60),
  CarnetPage(Tr('Mon premier herbier', 'My First Field Guide'), Tr('Chaque poisson mérite sa page. Remplis ton bestiaire.', 'Every fish deserves its page. Fill your bestiary.'),
      Tr('Découvre 8 espèces', 'Discover 8 species'), AchMetric.especes, 8, scales: 80),
  CarnetPage(Tr('Le récif d\'antan', 'The Reef of Old'), Tr('Le récif brille comme un trésor. Il paraît qu\'il cache des merveilles.', 'The reef glitters like treasure. They say it hides wonders.'),
      Tr('Descends à 200 m', 'Dive to 200 m'), AchMetric.profondeur, 200, scales: 100),
  CarnetPage(Tr('Les reflets d\'or', 'Glints of Gold'), Tr('On raconte qu\'une dorade toute en or nage par ici. Ouvre l\'œil.', 'Rumor has it a solid gold sea bream swims around here. Keep your eyes open.'),
      Tr('Trouve 5 variantes', 'Find 5 variants'), AchMetric.variantes, 5, scales: 120, pearls: 5),
  CarnetPage(Tr('Le grand bleu', 'The Big Blue'), Tr('Là où la lumière s\'arrête passe un espadon plus long que le bateau.', 'Where the light ends roams a swordfish longer than the boat.'),
      Tr('Descends à 400 m', 'Dive to 400 m'), AchMetric.profondeur, 400, scales: 150, pearls: 5),
  CarnetPage(Tr('Les trois monstres', 'The Three Monsters'), Tr('Trois géants gardent les profondeurs. Montre qui commande.', 'Three giants guard the depths. Show them who\'s in charge.'),
      Tr('Bats 3 boss', 'Beat 3 bosses'), AchMetric.boss, 3, scales: 200, pearls: 10),
  CarnetPage(Tr('Le crépuscule', 'Twilight'), Tr('Plus bas, les poissons fabriquent leur propre lumière.', 'Further down, fish make their own light.'),
      Tr('Descends à 700 m', 'Dive to 700 m'), AchMetric.profondeur, 700, scales: 250, pearls: 10),
  CarnetPage(Tr('Recommencer', 'Starting Over'), Tr('Un vrai marin sait tout reprendre à zéro, en plus fort.', 'A true sailor can start again from nothing, only stronger.'),
      Tr('Fais ta première ascension', 'Ascend for the first time'), AchMetric.ascensions, 1, scales: 300, pearls: 20),
  CarnetPage(Tr('Les abysses', 'The Abyss'), Tr('Les anciens disaient qu\'un serpent de mer gardait les abysses.', 'The elders said a sea serpent guarded the abyss.'),
      Tr('Descends à 1 000 m', 'Dive to 1,000 m'), AchMetric.profondeur, 1000, scales: 400, pearls: 25),
  CarnetPage(Tr('La fosse', 'The Trench'), Tr('Sous 1200 m, une gueule t\'attend. Renforce ta coque avant d\'y aller.', 'Below 1200 m, a gaping maw awaits you. Reinforce your hull before you go.'),
      Tr('Descends à 1 300 m', 'Dive to 1,300 m'), AchMetric.profondeur, 1300, scales: 500, pearls: 30),
  CarnetPage(Tr('La dernière page', 'The Last Page'), Tr('Le Kraken. Peu l\'ont vu, personne ne l\'a vaincu. Écris sa légende.', 'The Kraken. Few have seen it, no one has beaten it. Write its legend.'),
      Tr('Bats 10 boss', 'Beat 10 bosses'), AchMetric.boss, 10, scales: 800, pearls: 50),
  CarnetPage(Tr('Vers de nouveaux horizons', 'Toward New Horizons'), Tr('Les océans sont vastes : chaque renaissance te mène plus loin.', 'The oceans are vast: every rebirth takes you further.'),
      Tr('Fais 3 ascensions', 'Ascend 3 times'), AchMetric.ascensions, 3, scales: 1000, pearls: 60),
  CarnetPage(Tr('L\'écho des profondeurs', 'Echo of the Deep'), Tr('De nouvelles espèces peuplent les mers que tu viens de découvrir.', 'New species live in the seas you have just discovered.'),
      Tr('Découvre 40 espèces', 'Discover 40 species'), AchMetric.especes, 40, scales: 1200, pearls: 70),
  CarnetPage(Tr('Reflets de légende', 'Legendary Shimmers'), Tr('Les poissons rares scintillent dans l\'obscurité.', 'Rare fish sparkle in the dark.'),
      Tr('Trouve 40 variantes', 'Find 40 variants'), AchMetric.variantes, 40, scales: 1500, pearls: 80),
  CarnetPage(Tr('Chasseur de titans', 'Titan Hunter'), Tr('Les monstres s\'éveillent les uns après les autres.', 'The monsters are waking up one after another.'),
      Tr('Bats 20 boss', 'Beat 20 bosses'), AchMetric.boss, 20, scales: 1800, pearls: 100),
  CarnetPage(Tr('Le cercle des cartes', 'The Circle of Cards'), Tr('Une collection complète transforme n\'importe quel pêcheur en légende.', 'A full collection turns any fisher into a legend.'),
      Tr('Possède 35 cartes', 'Own 35 cards'), AchMetric.cartes, 35, scales: 2000, pearls: 100),
  CarnetPage(Tr('La fortune du capitaine', 'The Captain\'s Fortune'), Tr('Les criées du port parlent désormais de toi avec respect.', 'The port\'s fish markets now speak of you with respect.'),
      Tr('Gagne 10 000 000 or au total', 'Earn 10,000,000 gold in total'), AchMetric.or, 10000000, scales: 2500, pearls: 120),
  CarnetPage(Tr('L\'éveil des étoiles', 'Awakening of the Stars'), Tr('Ton nom brille jusque dans les Constellations marines.', 'Your name shines all the way to the Sea Constellations.'),
      Tr('Fais 6 ascensions', 'Ascend 6 times'), AchMetric.ascensions, 6, scales: 3000, pearls: 150),
  CarnetPage(Tr('L\'archiviste des mers', 'Archivist of the Seas'), Tr('Rares sont les marins capables d\'identifier tant de créatures.', 'Few sailors can identify so many creatures.'),
      Tr('Découvre 80 espèces', 'Discover 80 species'), AchMetric.especes, 80, scales: 3500, pearls: 175),
  CarnetPage(Tr('L\'épreuve des mondes', 'The Trial of Worlds'), Tr('À la dixième ascension, la Mer Astrale et le Bathyscaphe t\'attendent.', 'At the tenth ascension, the Astral Sea and the Bathyscaphe await you.'),
      Tr('Fais 10 ascensions', 'Ascend 10 times'), AchMetric.ascensions, 10, scales: 4500, pearls: 200),
  CarnetPage(Tr('Maître des flots', 'Master of the Waves'), Tr('Des centaines de prises, toujours la même précision.', 'Hundreds of catches, always the same precision.'),
      Tr('Attrape 750 poissons', 'Catch 750 fish'), AchMetric.prises, 750, scales: 5000, pearls: 220),
  CarnetPage(Tr('Le tueur de légendes', 'The Legend Slayer'), Tr('Plus aucun monstre marin n\'ose croiser ton hameçon.', 'No sea monster dares cross your hook anymore.'),
      Tr('Bats 40 boss', 'Beat 40 bosses'), AchMetric.boss, 40, scales: 6000, pearls: 250),
  CarnetPage(Tr('Cap sur les Abysses', 'Bound for the Abyss'), Tr('Les profondeurs de 2000 à 4000 m s\'ouvrent aux plus tenaces.', 'The depths from 2000 to 4000 m open to the most stubborn.'),
      Tr('Fais 15 ascensions', 'Ascend 15 times'), AchMetric.ascensions, 15, scales: 8000, pearls: 300),
  CarnetPage(Tr('L\'encyclopédie vivante', 'The Living Encyclopedia'), Tr('Ton herbier rivalise avec les plus grands musées du monde.', 'Your field guide rivals the world\'s greatest museums.'),
      Tr('Découvre 120 espèces', 'Discover 120 species'), AchMetric.especes, 120, scales: 10000, pearls: 350),
  CarnetPage(Tr('La couronne des océans', 'Crown of the Oceans'), Tr('Classiques ou Apex, tous les gardiens s\'inclinent.', 'Classic or Apex, every guardian bows.'),
      Tr('Bats 60 boss', 'Beat 60 bosses'), AchMetric.boss, 60, scales: 12000, pearls: 400),
  CarnetPage(Tr('Légende éternelle', 'Eternal Legend'), Tr('Ton sillage restera gravé dans la mémoire de chaque port.', 'Your wake will live on in the memory of every port.'),
      Tr('Fais 25 ascensions', 'Ascend 25 times'), AchMetric.ascensions, 25, scales: 15000, pearls: 500),
  CarnetPage(Tr('Au bout de la ligne', 'The End of the Line'), Tr('Personne n\'avait jamais déroulé autant de fil. La mer descend encore.', 'No one had ever let out so much line. The sea goes further down still.'),
      Tr('Descends à 3 000 m', 'Dive to 3,000 m'), AchMetric.profondeur, 3000, scales: 18000, pearls: 600),
  CarnetPage(Tr('Toutes les couleurs de l\'eau', 'Every Color of the Water'), Tr('Tes dernières pages débordent de reflets que personne ne croira.', 'Your latest pages overflow with shimmers no one will believe.'),
      Tr('Trouve 200 variantes', 'Find 200 variants'), AchMetric.variantes, 200, scales: 22000, pearls: 700),
  CarnetPage(Tr('Le centième trophée', 'The Hundredth Trophy'), Tr('Il n\'y a plus de place au mur de la cabine. Accroche quand même.', 'There is no room left on the cabin wall. Hang it up anyway.'),
      Tr('Bats 100 boss', 'Beat 100 bosses'), AchMetric.boss, 100, scales: 28000, pearls: 800),
  CarnetPage(Tr('La toute dernière page', 'The Very Last Page'), Tr('Trente renaissances. Referme le carnet : c\'est toi qu\'on racontera.', 'Thirty rebirths. Close the logbook: you are the story they will tell.'),
      Tr('Fais 30 ascensions', 'Ascend 30 times'), AchMetric.ascensions, 30, scales: 40000, pearls: 1000),
];
