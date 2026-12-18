import 'dart:math';
import 'dart:ui';

import 'species.dart';
import 'zones.dart';

enum CardRarity {
  /// Les cartes du tout premier choix : une rareté à part, pour que « légendaire » garde son sens.
  depart('Carte de départ', Color(0xFF4DD0C8), 0),
  commune('Commune', Color(0xFFB0BEC5), 50),
  peuCommune('Peu commune', Color(0xFF81C784), 26),
  rare('Rare', Color(0xFF4FC3F7), 14),
  epique('Épique', Color(0xFFBA68C8), 7),
  legendaire('Légendaire', Color(0xFFFFD54F), 2.5),
  mythique('Mythique', Color(0xFFFF5252), 0.6);

  const CardRarity(this.label, this.color, this.weight);

  final String label;
  final Color color;

  /// Poids de tirage dans un choix de cartes.
  final double weight;
}

enum CardFamily {
  gameplay('Gameplay'),
  bonus('Bonus'),
  meta('Méta'),

  /// Pouvoir actif : un bouton rond pendant la plongée, à utiliser au bon moment.
  pouvoir('Pouvoir'),

  /// Marin : s'embarque sur un bateau de la flotte (dès le niveau 15).
  marin('Marin');

  const CardFamily(this.label);
  final String label;
}

/// Une carte. Les effets sont lus par [CardEffects] à partir de l'identifiant.
class CardDef {
  const CardDef(this.id, this.name, this.family, this.rarity, this.description, {this.starter = false});

  final String id;
  final String name;
  final CardFamily family;
  final CardRarity rarity;
  final String description;

  /// Proposée au tout premier choix (vers 5 minutes de jeu).
  final bool starter;

  /// Cartes à effet chiffré : on les améliore (5 niveaux) avec des doublons et des perles.
  /// Les autres (effet tout ou rien) n'ont qu'un niveau ; leurs doublons deviennent des écailles.
  static const _fixed = {'coup_de_plomb', 'hamecon_total', 'sonar', 'aimant', 'seconde_chance', 'relance', 'quatrieme_choix', 'main_doree', 'nerfs_acier'};

  int get maxLevel => _fixed.contains(id) ? 1 : 5;

  bool get isPower => family == CardFamily.pouvoir;
  bool get isSailor => family == CardFamily.marin;

  /// Plus proposée dans les tirages (fusionnée, devenue pouvoir ou inutile avec le carrousel),
  /// mais gardée par ceux qui l'ont.
  bool get retired => id == 'crochet_sup' || id == 'hamecon_total' || id == 'quatrieme_choix';
}

const List<CardDef> allCards = [
  // --- Marins (flotte du port, à partir du niveau 15) ---
  CardDef('marin_mousse', 'Le mousse', CardFamily.marin, CardRarity.commune,
      'Embarqué sur un bateau : +20 % de poissons par heure (+10 % par niveau).'),
  CardDef('marin_cuisinier', 'Le cuisinier', CardFamily.marin, CardRarity.commune,
      'Embarqué sur un bateau : la cale tient 1 h de plus (+30 min par niveau).'),
  CardDef('marin_timonier', 'Le timonier', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué sur un bateau : excursions 20 % plus courtes (+5 % par niveau).'),
  CardDef('marin_vigie', 'La vigie', CardFamily.marin, CardRarity.rare,
      'Embarquée sur un bateau : +40 % de poissons rares (+15 % par niveau).'),
  CardDef('marin_perliere', 'La pêcheuse de perles', CardFamily.marin, CardRarity.rare,
      'Embarquée sur un bateau : +50 % de perles en excursion (+20 % par niveau).'),
  CardDef('marin_vieux_loup', 'Le vieux loup', CardFamily.marin, CardRarity.epique,
      'Embarqué sur un bateau : +40 % d\'or ramené (+15 % par niveau).'),

  // --- Cartes de départ ---
  CardDef('double_crochet', 'Double crochet', CardFamily.gameplay, CardRarity.depart,
      'Un crochet de plus : accroche 2 poissons pendant la descente, puis ferre le plus coriace pour garder les deux.',
      starter: true),
  CardDef('oeil_shiny', 'Œil du shiny', CardFamily.bonus, CardRarity.depart,
      'Les variantes rares (argenté, doré, arc-en-ciel…) apparaissent 3 fois plus souvent.',
      starter: true),
  CardDef('chasseur_tresors', 'Chasseur de trésors', CardFamily.gameplay, CardRarity.depart,
      'Deux fois plus de coffres, et on les garde même si la plongée finit sans poisson.',
      starter: true),

  // --- Gameplay ---
  CardDef('coup_de_plomb', 'Coup de plomb', CardFamily.gameplay, CardRarity.peuCommune,
      'Double tap : l\'hameçon plonge d\'un coup pour traverser un banc.'),
  CardDef('hamecon_total', 'Hameçon total', CardFamily.gameplay, CardRarity.epique,
      'Toucher n\'importe quelle partie d\'un poisson l\'accroche, pas seulement la bouche.'),
  CardDef('sonar', 'Sonar', CardFamily.gameplay, CardRarity.epique,
      'Des flèches indiquent les poissons qui manquent à ton bestiaire (espèce ou variante), même dans le noir.'),
  CardDef('aimant', 'Aimant', CardFamily.gameplay, CardRarity.rare,
      'Les coffres et bouteilles proches sont attirés vers l\'hameçon.'),
  CardDef('seconde_chance', 'Seconde chance', CardFamily.gameplay, CardRarity.rare,
      'Si le combat final rate, seul le plus coriace s\'échappe et tu gardes les autres. Avec un seul poisson : un deuxième essai.'),

  // --- Bonus ---
  CardDef('crochet_sup', 'Crochet supplémentaire', CardFamily.bonus, CardRarity.epique,
      '+1 crochet : un poisson de plus accroché à chaque plongée.'),
  CardDef('chance_shiny', 'Chance shiny', CardFamily.bonus, CardRarity.commune,
      '+50 % de chance de variante.'),
  CardDef('poumons_acier', 'Poumons d\'acier', CardFamily.bonus, CardRarity.commune,
      '+4 secondes sous l\'eau.'),
  CardDef('sens_marche', 'Sens du marché', CardFamily.bonus, CardRarity.commune,
      '+20 % au prix de vente.'),
  CardDef('lampe_frontale', 'Lampe frontale', CardFamily.bonus, CardRarity.commune,
      '+35 % de lumière autour de l\'hameçon.'),
  CardDef('lest', 'Lest', CardFamily.bonus, CardRarity.peuCommune,
      '+20 % de vitesse de descente.'),
  CardDef('main_sure', 'Main sûre', CardFamily.bonus, CardRarity.peuCommune,
      'Zone de ferrage plus large.'),
  CardDef('sagesse', 'Sagesse', CardFamily.bonus, CardRarity.rare,
      '+30 % d\'XP gagnée.'),
  CardDef('collectionneur', 'Collectionneur', CardFamily.bonus, CardRarity.epique,
      '+50 % d\'écailles par poisson.'),
  CardDef('coffre_chanceux', 'Coffre chanceux', CardFamily.bonus, CardRarity.rare,
      '+60 % de chance de coffre pendant les plongées, et de meilleurs coffres.'),
  CardDef('mutagene', 'Mutagène', CardFamily.bonus, CardRarity.rare,
      'Les mutations (géant, lumineux, à deux têtes…) apparaissent 2 fois plus souvent.'),

  // --- Méta ---
  CardDef('relance', 'Relance', CardFamily.meta, CardRarity.rare,
      'Relancer une des cartes proposées, une fois par tirage.'),
  CardDef('quatrieme_choix', 'Quatrième choix', CardFamily.meta, CardRarity.epique,
      'Choisir parmi 4 cartes au lieu de 3.'),
  CardDef('main_doree', 'Main dorée', CardFamily.meta, CardRarity.legendaire,
      'Plus aucune carte commune proposée : la rareté minimale monte d\'un cran.'),

  // --- Zones : les poissons d'une zone valent plus ---
  CardDef('roi_lagon', 'Roi du lagon', CardFamily.bonus, CardRarity.commune,
      'Les poissons du lagon (0 à 40 m) valent +40 %.'),
  CardDef('gardien_recif', 'Gardien du récif', CardFamily.bonus, CardRarity.commune,
      'Les poissons du récif (40 à 100 m) valent +40 %.'),
  CardDef('grand_large', 'Grand large', CardFamily.bonus, CardRarity.peuCommune,
      'Les poissons du grand bleu (100 à 200 m) valent +40 %.'),
  CardDef('veilleur_crepuscule', 'Veilleur du crépuscule', CardFamily.bonus, CardRarity.rare,
      'Les poissons du crépuscule (200 à 350 m) valent +40 %.'),
  CardDef('seigneur_abysses', 'Seigneur des abysses', CardFamily.bonus, CardRarity.epique,
      'Les poissons des abysses (350 m et plus) valent +40 %.'),

  // --- Espèces : une famille de poissons vaut le double ---
  CardDef('sardinier', 'Sardinier', CardFamily.bonus, CardRarity.commune,
      'Sardines et maquereaux valent 2 fois plus.'),
  CardDef('petits_tresors', 'Petits trésors', CardFamily.bonus, CardRarity.peuCommune,
      'Poissons-clowns, girelles et hippocampes valent 2 fois plus.'),
  CardDef('poissonnier', 'Poissonnier', CardFamily.bonus, CardRarity.commune,
      'Dorades, bars et rougets valent 2 fois plus.'),
  CardDef('thonier', 'Thonier', CardFamily.bonus, CardRarity.peuCommune,
      'Thons et coryphènes valent 2 fois plus.'),
  CardDef('roche_secrete', 'Roche secrète', CardFamily.bonus, CardRarity.rare,
      'Mérous, murènes et poissons-perroquets valent 2 fois plus.'),
  CardDef('lumieres_profondes', 'Lumières profondes', CardFamily.bonus, CardRarity.rare,
      'Poissons-lanternes, calmars lucioles et poissons-haches valent 2 fois plus.'),

  // --- Esquive ---
  CardDef('funambule', 'Funambule', CardFamily.gameplay, CardRarity.peuCommune,
      'Chaque poisson frôlé ajoute +2 % de plus au butin.'),
  CardDef('nerfs_acier', 'Nerfs d\'acier', CardFamily.gameplay, CardRarity.rare,
      'Toucher un poisson ne retire plus que le quart du bonus de butin (au lieu de la moitié).'),
  CardDef('second_souffle', 'Second souffle', CardFamily.gameplay, CardRarity.rare,
      'Chaque poisson frôlé sans le toucher rend 0,3 s d\'air.'),

  // --- Coffres ---
  CardDef('pilleur_epaves', 'Pilleur d\'épaves', CardFamily.bonus, CardRarity.peuCommune,
      'Les coffres et bouteilles donnent +50 % d\'or.'),
  CardDef('nez_tresor', 'Nez pour les trésors', CardFamily.bonus, CardRarity.commune,
      '+40 % de coffres pendant les plongées.'),
  CardDef('coffre_ecailles', 'Coffre à écailles', CardFamily.bonus, CardRarity.rare,
      'Les coffres et bouteilles donnent +50 % d\'écailles.'),

  // --- Poisson du jour et bestiaire ---
  CardDef('marche_du_jour', 'Marché du jour', CardFamily.bonus, CardRarity.peuCommune,
      'Le poisson du jour vaut ×4 au lieu de ×3.'),
  CardDef('appat_du_jour', 'Flair du jour', CardFamily.bonus, CardRarity.rare,
      'Le poisson du jour se montre 3 fois plus souvent.'),
  CardDef('naturaliste', 'Naturaliste', CardFamily.meta, CardRarity.peuCommune,
      'Les récompenses de découverte du bestiaire sont doublées.'),

  // --- Pouvoirs : un bouton en plongée, une utilisation par plongée (deux au niveau 3) ---
  CardDef('gros_hamecon', 'Gros hameçon', CardFamily.pouvoir, CardRarity.rare,
      'Pendant 5 s, l\'hameçon grossit et accroche n\'importe quelle partie d\'un poisson.'),
  CardDef('turbo', 'Turbo', CardFamily.pouvoir, CardRarity.peuCommune,
      'Pendant 3 s, l\'hameçon descend 3 fois plus vite et traverse les poissons.'),
  CardDef('ralenti', 'Ralenti', CardFamily.pouvoir, CardRarity.epique,
      'Pendant 4 s, les poissons et les dangers nagent au ralenti.'),
  CardDef('pilote_auto', 'Pilote automatique', CardFamily.pouvoir, CardRarity.legendaire,
      'Pendant 5 s, l\'hameçon esquive seul les poissons (et chaque esquive compte pour le butin).'),
  CardDef('bulle_air', 'Bulle d\'air', CardFamily.pouvoir, CardRarity.commune,
      '+5 secondes d\'air, tout de suite.'),
  CardDef('repulsif', 'Répulsif', CardFamily.pouvoir, CardRarity.rare,
      'Pendant 4 s, les poissons autour de l\'hameçon s\'écartent.'),
  CardDef('leurre', 'Leurre lumineux', CardFamily.pouvoir, CardRarity.epique,
      'Le poisson le plus précieux à l\'écran nage vers l\'hameçon pendant 4 s.'),
  CardDef('bouclier', 'Bouclier', CardFamily.pouvoir, CardRarity.peuCommune,
      'Le prochain choc (poisson, oursin, méduse, anguille) ne coûte rien.'),
  CardDef('coup_filet', 'Coup de filet', CardFamily.pouvoir, CardRarity.rare,
      'Ramasse tous les coffres et bouteilles visibles à l\'écran.'),
  CardDef('sonar_flash', 'Sonar flash', CardFamily.pouvoir, CardRarity.peuCommune,
      'Pendant 3 s, l\'obscurité se lève et les raretés brillent.'),
];


CardDef? cardById(String id) {
  for (final c in allCards) {
    if (c.id == id) return c;
  }
  return null;
}

/// Niveaux auxquels on gagne un choix de carte. Le premier (niveau 3, vers 5 minutes)
/// propose les 3 cartes de départ. Rythme : 3 à 4 cartes la première heure, puis plus lent.
const List<int> cardMilestones = [3, 6, 10, 14, 19, 25, 32, 40, 50, 60, 72, 85, 100];

/// Tire [count] cartes différentes parmi celles qui ne sont pas encore possédées.
List<CardDef> drawCards(Random rng, Set<String> owned, int count,
    {bool noCommons = false, Map<String, int> levels = const {}, CardRarity? atLeast, bool sailors = false}) {
  int lvl(String id) => owned.contains(id) ? (levels[id] ?? 1) : 0;
  // Une carte déjà possédée peut revenir en doublon tant qu'elle n'est pas au niveau maximum
  // (les doublons servent à l'améliorer avec des perles).
  final pool = allCards.where((c) => !c.retired && lvl(c.id) < c.maxLevel && (sailors || !c.isSailor)).toList();
  // Les cartes de départ non choisies reviennent plus tard, aussi rares qu'une épique.
  double weight(CardDef c) => (c.starter ? CardRarity.epique.weight : c.rarity.weight) * (owned.contains(c.id) ? 0.6 : 1);
  if (noCommons && pool.any((c) => c.rarity != CardRarity.commune)) {
    pool.removeWhere((c) => c.rarity == CardRarity.commune);
  }
  final result = <CardDef>[];
  // Paquet rare ou épique : la première carte est garantie d'au moins cette rareté.
  if (atLeast != null) {
    final good = pool.where((c) => !c.starter && c.rarity.index >= atLeast.index).toList();
    if (good.isNotEmpty) {
      final total = good.fold<double>(0, (a, c) => a + weight(c));
      var r = rng.nextDouble() * total;
      var pick = good.last;
      for (final c in good) {
        r -= weight(c);
        if (r <= 0) {
          pick = c;
          break;
        }
      }
      result.add(pick);
      pool.remove(pick);
    }
  }
  while (result.length < count && pool.isNotEmpty) {
    final total = pool.fold<double>(0, (a, c) => a + weight(c));
    var r = rng.nextDouble() * total;
    var pick = pool.last;
    for (final c in pool) {
      r -= weight(c);
      if (r <= 0) {
        pick = c;
        break;
      }
    }
    result.add(pick);
    pool.remove(pick);
  }
  return result;
}

/// Effets cumulés des cartes possédées.
class CardEffects {
  CardEffects(Set<String> owned, [Map<String, int> levels = const {}]) {
    bool has(String id) => owned.contains(id);
    // Puissance d'une carte : 0 si absente, 1 à 3 pour les niveaux 1 à 3, puis +0,5 par niveau (4 au niveau 5).
    double l(String id) {
      if (!has(id)) return 0;
      final lv = levels[id] ?? 1;
      return lv <= 3 ? lv.toDouble() : 3 + 0.5 * (lv - 3);
    }
    hooks += (l('double_crochet') + l('crochet_sup')).floor();
    if (has('oeil_shiny')) variantLuck *= 2 + l('oeil_shiny');
    if (has('chance_shiny')) variantLuck *= 1 + 0.5 * l('chance_shiny');
    if (has('mutagene')) mutationLuck *= 1 + l('mutagene');
    if (has('chasseur_tresors')) {
      chestChance *= 1 + l('chasseur_tresors');
      keepChestsWithoutFish = true;
    }
    if (has('coffre_chanceux')) {
      chestChance *= 1 + 0.6 * l('coffre_chanceux');
      betterChests = true;
    }
    extraDiveTime += 4 * l('poumons_acier');
    sellMult *= 1 + 0.2 * l('sens_marche');
    lightMult *= 1 + 0.35 * l('lampe_frontale');
    descentMult *= 1 + 0.2 * l('lest');
    reelZoneBonus += 0.06 * l('main_sure');
    xpMult *= 1 + 0.3 * l('sagesse');
    scaleMult *= 1 + 0.5 * l('collectionneur');
    anyPartHooks = has('hamecon_total');
    sonar = has('sonar');
    dash = has('coup_de_plomb');
    magnet = has('aimant');
    secondChance = has('seconde_chance');
    reroll = has('relance');
    fourthChoice = has('quatrieme_choix');
    noCommons = has('main_doree');

    zoneValue = {
      Zone.lagon: 1 + 0.4 * l('roi_lagon'),
      Zone.recif: 1 + 0.4 * l('gardien_recif'),
      Zone.grandBleu: 1 + 0.4 * l('grand_large'),
      Zone.crepuscule: 1 + 0.4 * l('veilleur_crepuscule'),
      Zone.abysses: 1 + 0.4 * l('seigneur_abysses'),
    };
    void fam(String card, List<String> ids) {
      if (!has(card)) return;
      for (final id in ids) {
        speciesValue[id] = (speciesValue[id] ?? 1) * (1 + l(card));
      }
    }

    fam('sardinier', ['sardine', 'maquereau']);
    fam('petits_tresors', ['poisson_clown', 'girelle', 'hippocampe']);
    fam('poissonnier', ['dorade', 'bar', 'rouget']);
    fam('thonier', ['thon', 'coryphene']);
    fam('roche_secrete', ['merou', 'murene', 'perroquet']);
    fam('lumieres_profondes', ['lanterne', 'calmar_luciole', 'hache']);
    dodgeBonus = 0.02 * l('funambule');
    softTouch = has('nerfs_acier');
    grazeAir = 0.3 * l('second_souffle');
    chestGoldMult = 1 + 0.5 * l('pilleur_epaves');
    chestChance *= 1 + 0.4 * l('nez_tresor');
    chestScaleMult = 1 + 0.5 * l('coffre_ecailles');
    dailyMult = 1 + l('marche_du_jour') / 3;
    dailyLure = has('appat_du_jour') ? 1 + 2 * l('appat_du_jour') : 1;
    discoveryMult = 1 + l('naturaliste');
  }

  /// Valeur d'une espèce selon les cartes de zone et d'espèce, et le poisson du jour.
  double valueFor(Species s, {bool daily = false}) =>
      (zoneValue[Zone.at(s.boss ? s.minDepth - 1 : s.minDepth)] ?? 1) * (speciesValue[s.id] ?? 1) * (daily ? dailyMult : 1);

  Map<Zone, double> zoneValue = {};
  final Map<String, double> speciesValue = {};
  double dodgeBonus = 0, grazeAir = 0, chestGoldMult = 1, chestScaleMult = 1, dailyMult = 1, dailyLure = 1, discoveryMult = 1;
  bool softTouch = false;

  /// Pouvoir équipé pour la plongée (réglé par le joueur), son niveau et ses utilisations.
  String? power;
  int powerLevel = 1;
  int get powerUses => power == null ? 0 : (powerLevel >= 3 ? 2 : 1);

  /// Les pouvoirs à durée durent 25 % de plus par niveau.
  double get powerDurationMult => 1 + 0.25 * (powerLevel - 1);

  int hooks = 1;
  double variantLuck = 1, mutationLuck = 1, chestChance = 1;
  double extraDiveTime = 0, sellMult = 1, lightMult = 1, descentMult = 1, reelZoneBonus = 0;
  double xpMult = 1, scaleMult = 1;
  bool keepChestsWithoutFish = false, betterChests = false;
  bool anyPartHooks = false, sonar = false, dash = false, magnet = false, secondChance = false;
  bool reroll = false, fourthChoice = false, noCommons = false;

  /// Réglés par les appâts et la marée, pour une plongée.
  double rareWeight = 1, favoredWeight = 1;
  String? favoredSpecies;

  /// Espèce marquée « recherchée » dans le bestiaire : signalée pendant la plongée.
  String? wanted;

  /// Le Léviathan ne se montre qu'une fois par jour ; record de profondeur affiché pendant la plongée.
  bool leviathan = true, bosses = true;
  double recordDepth = 0;

  /// Espèces déjà vues au bestiaire (les autres s'affichent « ??? ») et boss déjà vaincus (ils ne reviennent plus).
  Set<String> known = const {}, bossesBeaten = const {};

  /// Variantes déjà attrapées, sous la forme « espèce:variante ».
  Set<String> knownVariants = const {};

  /// Expliquer la jauge de tension la première fois qu'elle apparaît.
  bool tensionTutorial = false;

  /// Expliquer le combat de boss la première fois.
  bool bossTutorial = false;

  /// Expliquer le harpon la première fois que sa jauge est pleine.
  bool harpoonTutorial = false;

  /// Expliquer le frein à deux doigts (plomb niveau 3).
  bool brakeTutorial = false;

  /// Expliquer l'étoile des variantes pas encore attrapées.
  bool starTutorial = false;
}
