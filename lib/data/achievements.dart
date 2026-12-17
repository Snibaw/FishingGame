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
    ('Loup de mer', 'Attrape 2 000 poissons', 2000, 300, 60),
  ]),
  ..._tiers(AchMetric.profondeur, 'prof', [
    ('Tête sous l\'eau', 'Descends à 50 m', 50, 20, 0),
    ('Grand bleu', 'Descends à 100 m', 100, 50, 0),
    ('Plongeur', 'Descends à 200 m', 200, 100, 10),
    ('Crépuscule', 'Descends à 350 m', 350, 150, 30),
    ('Abysses', 'Descends à 500 m', 500, 250, 60),
  ]),
  ..._tiers(AchMetric.especes, 'esp', [
    ('Curieux', 'Découvre 5 espèces', 5, 30, 0),
    ('Naturaliste', 'Découvre 12 espèces', 12, 80, 10),
    ('Savant', 'Découvre 20 espèces', 20, 200, 40),
  ]),
  ..._tiers(AchMetric.variantes, 'var', [
    ('Ça brille !', 'Attrape une première variante', 1, 30, 0),
    ('Collectionneur', 'Trouve 10 variantes différentes', 10, 120, 20),
    ('Chasseur de reflets', 'Trouve 25 variantes différentes', 25, 250, 60),
  ]),
  ..._tiers(AchMetric.boss, 'boss', [
    ('Premier trophée', 'Bats un boss', 1, 50, 10),
    ('Chasseur de monstres', 'Bats 3 boss', 3, 120, 30),
    ('Légende des mers', 'Bats 10 boss', 10, 300, 80),
  ]),
  ..._tiers(AchMetric.or, 'or', [
    ('Petite bourse', 'Gagne 1 000 or au total', 1000, 20, 0),
    ('Bonne affaire', 'Gagne 20 000 or au total', 20000, 80, 0),
    ('Armateur', 'Gagne 250 000 or au total', 250000, 200, 30),
    ('Magnat de la criée', 'Gagne 2 000 000 or au total', 2000000, 400, 80),
  ]),
  ..._tiers(AchMetric.combo, 'combo', [
    ('Enchaînement', 'Fais un combo de 5', 5, 30, 0),
    ('Virtuose', 'Fais un combo de 15', 15, 100, 10),
    ('Intouchable', 'Fais un combo de 30', 30, 250, 40),
  ]),
  ..._tiers(AchMetric.coffres, 'coffres', [
    ('Trésor !', 'Remonte 5 coffres', 5, 30, 0),
    ('Chercheur d\'épaves', 'Remonte 40 coffres', 40, 120, 10),
    ('Pilleur des fonds', 'Remonte 150 coffres', 150, 250, 40),
  ]),
  ..._tiers(AchMetric.niveau, 'niv', [
    ('Apprenti', 'Atteins le niveau 10', 10, 40, 0),
    ('Matelot', 'Atteins le niveau 20', 20, 100, 10),
    ('Capitaine', 'Atteins le niveau 25', 25, 150, 30),
  ]),
  ..._tiers(AchMetric.ascensions, 'asc', [
    ('Renaissance', 'Fais une ascension', 1, 200, 50),
    ('Vieux sage', 'Fais 3 ascensions', 3, 400, 120),
  ]),
  ..._tiers(AchMetric.cartes, 'cartes', [
    ('Premier paquet', 'Possède 10 cartes', 10, 40, 0),
    ('Joueur de cartes', 'Possède 25 cartes', 25, 120, 20),
    ('Grand collectionneur', 'Possède 40 cartes', 40, 300, 60),
  ]),
  ..._tiers(AchMetric.taille, 'taille', [
    ('Belle bête', 'Attrape un poisson de plus d\'1 m', 100, 40, 0),
    ('Monstre marin', 'Attrape un poisson de plus de 3 m', 300, 150, 20),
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

/// Le carnet du papy : une petite histoire en missions, une à la fois, dans l'ordre.
class CarnetPage {
  const CarnetPage(this.title, this.story, this.task, this.metric, this.goal, {this.scales = 0, this.pearls = 0});

  final String title;

  /// Ce que raconte le papy.
  final String story;

  /// La mission, en une phrase.
  final String task;
  final AchMetric metric;
  final num goal;
  final int scales, pearls;
}

const List<CarnetPage> carnet = [
  CarnetPage('Le vieux carnet', 'J\'ai retrouvé mon carnet de pêche ! Ramène-moi du poisson et je te raconte.',
      'Attrape 20 poissons', AchMetric.prises, 20, scales: 30),
  CarnetPage('La baie du matin', 'À ton âge, je plongeais déjà jusqu\'aux algues. Va voir plus bas.',
      'Descends à 40 m', AchMetric.profondeur, 40, scales: 40),
  CarnetPage('Le crabe de la jetée', 'Un crabe énorme vivait sous la jetée. Il m\'a pincé trois fois.',
      'Bats ton premier boss', AchMetric.boss, 1, scales: 60),
  CarnetPage('Mon premier herbier', 'Je dessinais chaque poisson dans ce carnet. Remplis le tien.',
      'Découvre 8 espèces', AchMetric.especes, 8, scales: 80),
  CarnetPage('Le récif d\'antan', 'Le récif brillait comme un trésor. Il paraît qu\'il brille encore.',
      'Descends à 100 m', AchMetric.profondeur, 100, scales: 100),
  CarnetPage('Les reflets d\'or', 'Ma plus belle prise ? Une dorade toute en or. Personne ne m\'a cru.',
      'Trouve 5 variantes', AchMetric.variantes, 5, scales: 120, pearls: 5),
  CarnetPage('Le grand bleu', 'Là où la lumière s\'arrête, j\'ai vu passer un espadon plus long que le bateau.',
      'Descends à 200 m', AchMetric.profondeur, 200, scales: 150, pearls: 5),
  CarnetPage('Les trois monstres', 'Trois géants, trois nuits blanches. Montre-moi que tu as plus de souffle que moi.',
      'Bats 3 boss', AchMetric.boss, 3, scales: 200, pearls: 10),
  CarnetPage('Le crépuscule', 'Plus bas, les poissons fabriquent leur propre lumière. Je n\'y suis jamais allé.',
      'Descends à 350 m', AchMetric.profondeur, 350, scales: 250, pearls: 10),
  CarnetPage('Recommencer', 'Un vrai marin sait tout reprendre à zéro. Moi, je l\'ai fait trois fois.',
      'Fais ta première ascension', AchMetric.ascensions, 1, scales: 300, pearls: 20),
  CarnetPage('Les abysses', 'Les anciens disaient qu\'un serpent de mer gardait les abysses.',
      'Descends à 500 m', AchMetric.profondeur, 500, scales: 400, pearls: 25),
  CarnetPage('La fosse', 'Sous 600 m, une gueule t\'attend. Renforce ta coque avant d\'y aller.',
      'Descends à 650 m', AchMetric.profondeur, 650, scales: 500, pearls: 30),
  CarnetPage('La dernière page', 'Le Kraken. Je l\'ai vu une fois, de loin. Ramène-moi sa légende.',
      'Bats 10 boss', AchMetric.boss, 10, scales: 800, pearls: 50),
];
