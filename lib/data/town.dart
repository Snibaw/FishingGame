import 'dart:math';
import 'dart:ui' show Color;

import '../lang.dart';

/// Le port : des lieux qui produisent tout seuls, même appli fermée. On équilibre ici.
/// Les gains suivent les plongées du joueur (voir [Town]) : le port ne devient jamais inutile.
enum Place {
  quai(Tr('Le quai', 'The quay'), 'coin', level: 15),
  casiers(Tr('Les casiers', 'The crab pots'), 'scale', level: 16, price: 3000, hours: 0.25, maxHours: 1),
  criee(Tr('La criée', 'The fish market'), 'coin', level: 18, price: 8000, hours: 0.25, maxHours: 0.25),
  auberge(Tr('L\'auberge', 'The inn'), 'card', level: 20),
  phare(Tr('Le phare', 'The lighthouse'), 'chest', level: 20),
  fumoir(Tr('Le fumoir', 'The smokehouse'), 'fish', ascensions: 1, price: 100000, hours: 1, maxHours: 1),
  huitres(Tr('Le parc à huîtres', 'The oyster beds'), 'pearl', ascensions: 2, price: 200000, hours: 4, maxHours: 12),
  aquarium(Tr('L\'aquarium', 'The aquarium'), 'coin', ascensions: 3),
  atelier(Tr('L\'atelier de cartes', 'The card workshop'), 'card', ascensions: 5, price: 15000000, hours: 6, maxHours: 12),
  cale(Tr('La cale abyssale', 'The abyssal dock'), 'black_nacre', ascensions: 15, price: 10000000000, hours: 6, maxHours: 12);

  const Place(this._label, this.icon, {this.level = 0, this.ascensions = 0, this.price = 0, this.hours = 0, this.maxHours = 0});
  final Tr _label;
  String get label => _label.text;

  /// Ce qu'il produit (icône dessinée).
  final String icon;

  /// Condition d'ouverture : un niveau ou un nombre d'ascensions.
  final int level, ascensions;

  /// Prix de la construction, puis base des améliorations.
  final int price;

  /// Heures pour être plein, au premier niveau de stock et au dernier. Jamais plus de 12 h.
  final double hours, maxHours;

  /// Un lieu qu'on construit et qu'on améliore. Le quai a ses bateaux, l'auberge ses marins, le phare ses excursions,
  /// l'aquarium ses bassins.
  bool get works => price > 0;

  String get unlockText => ascensions > 0
      ? tr('$ascensions ascension${ascensions > 1 ? 's' : ''}', '$ascensions ascension${ascensions > 1 ? 's' : ''}')
      : tr('Niveau $level', 'Level $level');
}

/// Fanion planté sur un lieu selon le total de ses niveaux.
enum TownFlag {
  bronze(10, Color(0xFFD98148)),
  argent(60, Color(0xFFC9D4DC)),
  or(150, Color(0xFFFFC83D));

  const TownFlag(this.from, this.color);
  final int from;
  final Color color;
  static TownFlag? of(int total) => values.where((f) => total >= f.from).lastOrNull;
}

enum TownUpgrade {
  production(Tr('Production', 'Production')),
  stock(Tr('Stock', 'Storage')),
  qualite(Tr('Qualité', 'Quality'));

  const TownUpgrade(this._label);
  final Tr _label;
  String get label => _label.text;

  static const maxLevel = 100;

  /// Plafond : 10 niveaux, puis 5 de plus par ascension.
  static int capAt(int ascensions) => min(maxLevel, 10 + 5 * ascensions);

  /// De 0 à 1 : les premiers niveaux comptent le plus.
  static double curve(int level) => pow(level / maxLevel, 0.6).toDouble();

  static double productionMult(int level) => 1 + 2 * curve(level);
  static double doubleChance(int level) => 0.5 * curve(level);

  double costAt(Place p, int level) => costFor(p.price, level);
  double costFor(int price, int level) => price * 0.25 * (this == production ? 1.2 : 1) * pow(1.22, level);

  /// Des perles tous les 5 niveaux, de la nacre noire à partir du niveau 50.
  int pearlsAt(int level) => (level + 1) % 5 == 0 ? 10 + 2 * (level + 1) : 0;
  int nacreAt(int level) => level + 1 >= 50 && (level + 1) % 5 == 0 ? level - 29 : 0;
}

/// Coup de pouce d'un équipier en visite : la caisse qu'il laisse et le merci qu'il reçoit (en plongées moyennes,
/// or et écailles), ou la part du temps de production d'un lieu qu'il fait gagner.
const boostCrate = 0.5, boostThanks = 0.25, boostSpeed = 0.5;

/// Le deuxième poste de marin s'ouvre à ce niveau (somme des trois améliorations).
const secondPostLevel = 10;

/// Bonus d'un marin sur son lieu ; il compte double au bon poste.
const sailorBonus = 0.5;

/// En plus, par niveau de métier au-dessus du premier.
const jobBonus = 0.05;

/// Heures de travail pour atteindre les niveaux de métier 2 à 10.
const jobHours = [3, 8, 18, 36, 70, 120, 200, 320, 500];
int jobLevelAt(double hours) => 1 + jobHours.where((h) => hours >= h).length;

/// Le lieu où chaque marin est vraiment fort.
const sailorPlace = <String, Place>{
  'marin_capitaine': Place.quai,
  'marin_bosco': Place.quai,
  'marin_mousse': Place.quai,
  'marin_vigie': Place.quai,
  'marin_timonier': Place.quai,
  'marin_matelot': Place.casiers,
  'marin_contrebandier': Place.casiers,
  'marin_plongeur': Place.casiers,
  'marin_nageur': Place.casiers,
  'marin_mareyeur': Place.criee,
  'marin_tresorier': Place.criee,
  'marin_vieux_loup': Place.criee,
  'marin_chef_quai': Place.criee,
  'marin_cuisinier': Place.fumoir,
  'marin_conteuse': Place.fumoir,
  'marin_perliere': Place.huitres,
  'marin_dresseur': Place.huitres,
  'marin_soigneuse': Place.fumoir,
  'marin_ligne': Place.fumoir,
  'marin_apprentie': Place.huitres,
  'marin_cartographe': Place.atelier,
  'marin_joueur': Place.atelier,
  'marin_second': Place.atelier,
  'marin_pilote': Place.cale,
  'marin_harponneur': Place.cale,
  'marin_amiral': Place.cale,
  'marin_epaves': Place.cale,
};

/// Deux marins qui vont ensemble doublent la production de leur lieu.
enum Duo {
  passe('marin_matelot', 'marin_contrebandier', Tr('La passe de nuit', 'The night run')),
  palmes('marin_plongeur', 'marin_nageur', Tr('Les palmes', 'The flippers')),
  marche('marin_mareyeur', 'marin_tresorier', Tr('Le bon prix', 'The right price')),
  anciens('marin_vieux_loup', 'marin_chef_quai', Tr('Les anciens du port', 'The old hands')),
  veillee('marin_cuisinier', 'marin_conteuse', Tr('La veillée', 'The evening tales')),
  nacre('marin_perliere', 'marin_dresseur', Tr('Bec et nacre', 'Beak and pearl')),
  berceuse('marin_soigneuse', 'marin_ligne', Tr('Les mains douces', 'The gentle hands')),
  tresor('marin_cartographe', 'marin_joueur', Tr('La carte au trésor', 'The treasure map')),
  robot('marin_pilote', 'marin_harponneur', Tr('Les bras du robot', 'The robot\'s arms')),
  epaves('marin_amiral', 'marin_epaves', Tr('La flotte engloutie', 'The sunken fleet'));

  const Duo(this.a, this.b, this._label);
  final String a, b;
  final Tr _label;
  String get label => _label.text;
  Place get place => sailorPlace[a]!;

  static Duo? of(Iterable<String?> posts) => values.where((d) => posts.contains(d.a) && posts.contains(d.b)).firstOrNull;
}

/// Gains d'un lieu sans amélioration ni marin, en « plongées moyennes » du joueur.
const potDive = 0.1; // écailles, par casier
const orderDive = 0.12; // or, par commande

/// L'aquarium était un bâtiment qui rapportait de l'or : ce prix sert à rembourser ceux qui l'avaient construit.
const oldAquariumPrice = 400000;

/// Commandes en attente au plus : 3, puis une de plus tous les 25 niveaux de stock.
int maxOrders(int stock) => 3 + min(2, stock ~/ 25);

/// Minutes entre deux commandes.
double orderMinutes(int stock) => 15 / (1 + TownUpgrade.curve(stock));

/// Perles d'un parc à huîtres plein à 4 h, avant le bonus d'ascension.
const oysterPearls = 12;

/// Fragments d'un atelier plein à 6 h, et ce qu'il en faut pour un doublon au choix.
const workshopShards = 1.0, shardsPerCopy = 10;

/// Part du record de nacre noire (divisé, voir `nacreRecordFloor`) ramenée quand la cale abyssale est pleine à 6 h.
const abyssNacre = 0.015;

/// Les plats du fumoir : un seul à la fois, pour les prochaines plongées.
enum Dish {
  grillade(Tr('Grillade', 'Grill'), 'coin'),
  bouillabaisse(Tr('Bouillabaisse', 'Fish stew'), 'scale'),
  cafe(Tr('Café corsé', 'Strong coffee'), 'air');

  const Dish(this._label, this.icon);
  final Tr _label;
  String get label => _label.text;
  final String icon;

  /// Effet pour une force donnée (1 : sans amélioration).
  double bonus(double force) => this == cafe ? 6 + 4 * force : 0.25 + 0.25 * force;
  String effect(double force) => switch (this) {
        grillade => tr('+${(bonus(force) * 100).round()} % d\'or', '+${(bonus(force) * 100).round()}% gold'),
        bouillabaisse => tr('+${(bonus(force) * 100).round()} % d\'écailles', '+${(bonus(force) * 100).round()}% scales'),
        cafe => tr('+${bonus(force).round()} s d\'air', '+${bonus(force).round()} s of air'),
      };

  static const dives = 5;
}

/// Repas prêts en attente : 1, puis un de plus tous les 20 niveaux de stock, 4 au plus.
int maxMeals(int stock) => 1 + min(3, stock ~/ 20);

/// Heures pour préparer un repas, sans marin.
double mealHours(int stock) => Place.fumoir.hours / (1 + TownUpgrade.curve(stock));
