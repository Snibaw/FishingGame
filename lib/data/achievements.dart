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
  taille('rank_size');

  const AchMetric(this.icon);

  /// Icône de assets/ui/icons.
  final String icon;
}

class Achievement {
  const Achievement(this.id, this.title, this.text, this.metric, this.goal, {this.scales = 0, this.pearls = 0});

  final String id, title, text;
  final AchMetric metric;
  final num goal;
  final int scales, pearls;
}

List<Achievement> _tiers(AchMetric m, String id, List<(String, String, num, int, int)> t) => [
      for (var i = 0; i < t.length; i++) Achievement('${id}_$i', t[i].$1, t[i].$2, m, t[i].$3, scales: t[i].$4, pearls: t[i].$5),
    ];

final List<Achievement> achievements = [
  ..._tiers(AchMetric.prises, 'prises', [
    ('Premières prises', 'Attrape 10 poissons', 10, 20, 0),
    ('Pêcheur du dimanche', 'Attrape 100 poissons', 100, 60, 0),
    ('Pêcheur confirmé', 'Attrape 500 poissons', 500, 150, 20),
    ('Loup de mer', 'Attrape 1 000 poissons', 1000, 300, 60),
    ('Filet d\'or', 'Attrape 2 000 poissons', 2000, 3000, 200),
  ]),
  ..._tiers(AchMetric.profondeur, 'prof', [
    ('Tête sous l\'eau', 'Descends à 50 m', 50, 20, 0),
    ('Grand bleu', 'Descends à 100 m', 100, 50, 0),
    ('Plongeur', 'Descends à 200 m', 200, 100, 10),
    ('Crépuscule', 'Descends à 350 m', 350, 150, 30),
    ('Abysses', 'Descends à 500 m', 500, 250, 60),
    ('Gueule de la fosse', 'Descends à 800 m', 800, 1500, 120),
    ('Sous la limite', 'Descends à 1 200 m', 1200, 8000, 300),
    ('Le vrai fond', 'Descends à 1 900 m', 1900, 30000, 600),
  ]),
  ..._tiers(AchMetric.especes, 'esp', [
    ('Curieux', 'Découvre 5 espèces', 5, 30, 0),
    ('Naturaliste', 'Découvre 12 espèces', 12, 80, 10),
    ('Savant', 'Découvre 20 espèces', 20, 200, 40),
    ('Conservateur', 'Découvre 60 espèces', 60, 2000, 150),
    ('Encyclopédie', 'Découvre 100 espèces', 100, 6000, 300),
    ('Tout le bestiaire', 'Découvre 157 espèces', 157, 25000, 800),
  ]),
  ..._tiers(AchMetric.variantes, 'var', [
    ('Ça brille !', 'Attrape une première variante', 1, 30, 0),
    ('Collectionneur', 'Trouve 10 variantes différentes', 10, 120, 20),
    ('Chasseur de reflets', 'Trouve 25 variantes différentes', 25, 250, 60),
    ('Galerie de reflets', 'Trouve 75 variantes différentes', 75, 3000, 200),
    ('Arc-en-ciel complet', 'Trouve 200 variantes différentes', 200, 15000, 500),
  ]),
  ..._tiers(AchMetric.boss, 'boss', [
    ('Premier trophée', 'Bats un boss', 1, 50, 10),
    ('Chasseur de monstres', 'Bats 3 boss', 3, 120, 30),
    ('Légende des mers', 'Bats 10 boss', 10, 300, 80),
    ('Fléau des géants', 'Bats 40 boss', 40, 3000, 200),
    ('Dernier des titans', 'Bats 100 boss', 100, 10000, 400),
    ('Roi des abysses', 'Bats 250 boss', 250, 30000, 800),
  ]),
  ..._tiers(AchMetric.or, 'or', [
    ('Petite bourse', 'Gagne 1 000 or au total', 1000, 20, 0),
    ('Bonne affaire', 'Gagne 20 000 or au total', 20000, 80, 0),
    ('Armateur', 'Gagne 250 000 or au total', 250000, 200, 30),
    ('Magnat de la criée', 'Gagne 2 000 000 or au total', 2000000, 400, 80),
    ('Milliardaire', 'Gagne 1 milliard d\'or au total', 1000000000, 4000, 200),
    ('Banque des océans', 'Gagne 1 000 milliards d\'or au total', 1000000000000, 12000, 400),
    ('Plus riche que la mer', 'Gagne 1 million de milliards d\'or au total', 1000000000000000, 40000, 900),
  ]),
  ..._tiers(AchMetric.combo, 'combo', [
    ('Enchaînement', 'Fais un combo de 5', 5, 30, 0),
    ('Virtuose', 'Fais un combo de 15', 15, 100, 10),
    ('Intouchable', 'Fais un combo de 30', 30, 250, 40),
    ('Danse avec les bancs', 'Fais un combo de 60', 60, 3000, 150),
    ('Fantôme', 'Fais un combo de 100', 100, 10000, 400),
  ]),
  ..._tiers(AchMetric.coffres, 'coffres', [
    ('Trésor !', 'Remonte 5 coffres', 5, 30, 0),
    ('Chercheur d\'épaves', 'Remonte 40 coffres', 40, 120, 10),
    ('Pilleur des fonds', 'Remonte 150 coffres', 150, 250, 40),
    ('Trésorier des abysses', 'Remonte 500 coffres', 500, 5000, 250),
  ]),
  ..._tiers(AchMetric.niveau, 'niv', [
    ('Apprenti', 'Atteins le niveau 10', 10, 40, 0),
    ('Matelot', 'Atteins le niveau 20', 20, 100, 10),
    ('Capitaine', 'Atteins le niveau 25', 25, 150, 30),
    ('Amiral', 'Atteins le niveau 100', 100, 2000, 100),
    ('Vieux loup', 'Atteins le niveau 300', 300, 6000, 250),
    ('Légende vivante', 'Atteins le niveau 1 000', 1000, 20000, 600),
  ]),
  ..._tiers(AchMetric.ascensions, 'asc', [
    ('Renaissance', 'Fais une ascension', 1, 200, 50),
    ('Vieux sage', 'Fais 3 ascensions', 3, 400, 120),
    ('Habitué du recommencement', 'Fais 7 ascensions', 7, 2500, 200),
    ('Maître du temps', 'Fais 15 ascensions', 15, 10000, 400),
    ('Au-delà des mers', 'Fais 25 ascensions', 25, 30000, 800),
    ('Éternel', 'Fais 30 ascensions', 30, 60000, 1500),
  ]),
  ..._tiers(AchMetric.cartes, 'cartes', [
    ('Premier paquet', 'Possède 10 cartes', 10, 40, 0),
    ('Joueur de cartes', 'Possède 25 cartes', 25, 120, 20),
    ('Grand collectionneur', 'Possède 40 cartes', 40, 300, 60),
    ('Main pleine', 'Possède 80 cartes', 80, 4000, 200),
    ('Le jeu complet', 'Possède 120 cartes', 120, 15000, 600),
  ]),
  ..._tiers(AchMetric.taille, 'taille', [
    ('Belle bête', 'Attrape un poisson de plus d\'1 m', 100, 40, 0),
    ('Monstre marin', 'Attrape un poisson de plus de 3 m', 300, 150, 20),
    ('Plus long que le bateau', 'Attrape un poisson de plus de 15 m', 1500, 4000, 200),
  ]),
];

/// Série de connexion : la récompense de chaque jour (1 à 7). L'or est multiplié par le niveau.
enum StreakReward {
  or1('Or', 'coin', gold: 60),
  carte('Nouvelle carte', 'card', pack: 0),
  or2('Or', 'coin', gold: 120),
  ecailles('Écailles', 'scale', scales: 60),
  perles('Perles', 'pearl', pearls: 20),
  or3('Or', 'coin', gold: 250),
  paquet('Carte épique', 'card', pearls: 25, pack: 4);

  const StreakReward(this.label, this.icon, {this.gold = 0, this.scales = 0, this.pearls = 0, this.pack});

  final String label, icon;
  final int gold, scales, pearls;

  /// Tirage de carte offert, avec la rareté minimale garantie (index de CardRarity), ou null.
  final int? pack;

  /// Les grands jours, mis en valeur : une carte.
  bool get big => pack != null;
}

/// Le carnet de bord : une petite histoire en missions, une à la fois, dans l'ordre.
class CarnetPage {
  const CarnetPage(this.title, this.story, this.task, this.metric, this.goal, {this.scales = 0, this.pearls = 0});

  final String title;

  /// Le récit de la page.
  final String story;

  /// La mission, en une phrase.
  final String task;
  final AchMetric metric;
  final num goal;
  final int scales, pearls;
}

const List<CarnetPage> carnet = [
  CarnetPage('Le vieux carnet', 'Un vieux carnet de bord traîne dans la cabine. Chaque page a sa mission.',
      'Attrape 20 poissons', AchMetric.prises, 20, scales: 30),
  CarnetPage('La baie du matin', 'Sous la surface, les algues cachent la vraie pêche. Va voir plus bas.',
      'Descends à 40 m', AchMetric.profondeur, 40, scales: 40),
  CarnetPage('Le crabe de la jetée', 'Un crabe énorme vit sous la jetée. Les pêcheurs du coin le craignent.',
      'Bats ton premier boss', AchMetric.boss, 1, scales: 60),
  CarnetPage('Mon premier herbier', 'Chaque poisson mérite sa page. Remplis ton bestiaire.',
      'Découvre 8 espèces', AchMetric.especes, 8, scales: 80),
  CarnetPage('Le récif d\'antan', 'Le récif brille comme un trésor. Il paraît qu\'il cache des merveilles.',
      'Descends à 100 m', AchMetric.profondeur, 100, scales: 100),
  CarnetPage('Les reflets d\'or', 'On raconte qu\'une dorade toute en or nage par ici. Ouvre l\'œil.',
      'Trouve 5 variantes', AchMetric.variantes, 5, scales: 120, pearls: 5),
  CarnetPage('Le grand bleu', 'Là où la lumière s\'arrête passe un espadon plus long que le bateau.',
      'Descends à 200 m', AchMetric.profondeur, 200, scales: 150, pearls: 5),
  CarnetPage('Les trois monstres', 'Trois géants gardent les profondeurs. Montre qui commande.',
      'Bats 3 boss', AchMetric.boss, 3, scales: 200, pearls: 10),
  CarnetPage('Le crépuscule', 'Plus bas, les poissons fabriquent leur propre lumière.',
      'Descends à 350 m', AchMetric.profondeur, 350, scales: 250, pearls: 10),
  CarnetPage('Recommencer', 'Un vrai marin sait tout reprendre à zéro, en plus fort.',
      'Fais ta première ascension', AchMetric.ascensions, 1, scales: 300, pearls: 20),
  CarnetPage('Les abysses', 'Les anciens disaient qu\'un serpent de mer gardait les abysses.',
      'Descends à 500 m', AchMetric.profondeur, 500, scales: 400, pearls: 25),
  CarnetPage('La fosse', 'Sous 600 m, une gueule t\'attend. Renforce ta coque avant d\'y aller.',
      'Descends à 650 m', AchMetric.profondeur, 650, scales: 500, pearls: 30),
  CarnetPage('La dernière page', 'Le Kraken. Peu l\'ont vu, personne ne l\'a vaincu. Écris sa légende.',
      'Bats 10 boss', AchMetric.boss, 10, scales: 800, pearls: 50),
  CarnetPage('Vers de nouveaux horizons', 'Les océans sont vastes : chaque renaissance te mène plus loin.',
      'Fais 3 ascensions', AchMetric.ascensions, 3, scales: 1000, pearls: 60),
  CarnetPage('L\'écho des profondeurs', 'De nouvelles espèces peuplent les mers que tu viens de découvrir.',
      'Découvre 40 espèces', AchMetric.especes, 40, scales: 1200, pearls: 70),
  CarnetPage('Reflets de légende', 'Les poissons rares scintillent dans l\'obscurité.',
      'Trouve 40 variantes', AchMetric.variantes, 40, scales: 1500, pearls: 80),
  CarnetPage('Chasseur de titans', 'Les monstres s\'éveillent les uns après les autres.',
      'Bats 20 boss', AchMetric.boss, 20, scales: 1800, pearls: 100),
  CarnetPage('Le cercle des cartes', 'Une collection complète transforme n\'importe quel pêcheur en légende.',
      'Possède 35 cartes', AchMetric.cartes, 35, scales: 2000, pearls: 100),
  CarnetPage('La fortune du capitaine', 'Les criées du port parlent désormais de toi avec respect.',
      'Gagne 10 000 000 or au total', AchMetric.or, 10000000, scales: 2500, pearls: 120),
  CarnetPage('L\'éveil des étoiles', 'Ton nom brille jusque dans les Constellations marines.',
      'Fais 6 ascensions', AchMetric.ascensions, 6, scales: 3000, pearls: 150),
  CarnetPage('L\'archiviste des mers', 'Rares sont les marins capables d\'identifier tant de créatures.',
      'Découvre 80 espèces', AchMetric.especes, 80, scales: 3500, pearls: 175),
  CarnetPage('L\'épreuve des mondes', 'À la dixième ascension, la Mer Astrale et le Bathyscaphe t\'attendent.',
      'Fais 10 ascensions', AchMetric.ascensions, 10, scales: 4500, pearls: 200),
  CarnetPage('Maître des flots', 'Des centaines de prises, toujours la même précision.',
      'Attrape 750 poissons', AchMetric.prises, 750, scales: 5000, pearls: 220),
  CarnetPage('Le tueur de légendes', 'Plus aucun monstre marin n\'ose croiser ton hameçon.',
      'Bats 40 boss', AchMetric.boss, 40, scales: 6000, pearls: 250),
  CarnetPage('Cap sur les Abysses', 'Les profondeurs de 1000 à 2000 m s\'ouvrent aux plus tenaces.',
      'Fais 15 ascensions', AchMetric.ascensions, 15, scales: 8000, pearls: 300),
  CarnetPage('L\'encyclopédie vivante', 'Ton herbier rivalise avec les plus grands musées du monde.',
      'Découvre 120 espèces', AchMetric.especes, 120, scales: 10000, pearls: 350),
  CarnetPage('La couronne des océans', 'Classiques ou Apex, tous les gardiens s\'inclinent.',
      'Bats 60 boss', AchMetric.boss, 60, scales: 12000, pearls: 400),
  CarnetPage('Légende éternelle', 'Ton sillage restera gravé dans la mémoire de chaque port.',
      'Fais 25 ascensions', AchMetric.ascensions, 25, scales: 15000, pearls: 500),
];
