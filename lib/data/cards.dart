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
///
/// Toutes les cartes progressent : 5 niveaux (3 pour les légendaires et la mythique).
/// Le texte affiche toujours la valeur du niveau : `{v}` et `{w}` sont remplacés par
/// la valeur de [v] et [w] à ce niveau, `{s}` par un « s » si `{v}` vaut plus de 1.
/// [steps] remplace le texte entier, niveau par niveau, pour les effets qui changent de nature.
class CardDef {
  const CardDef(this.id, this.name, this.family, this.rarity, this.text,
      {this.v = const [],
      this.w = const [],
      this.steps = const [],
      this.starter = false,
      this.uses = const [],
      this.delay = 0,
      this.levels,
      this.world});

  /// Carte propre à un monde : gagnable seulement en plongeant dans ce monde (null = tous).
  final int? world;

  /// Nombre de niveaux imposé (sinon : 5, ou 3 pour les légendaires et la mythique).
  final int? levels;

  final String id;
  final String name;
  final CardFamily family;
  final CardRarity rarity;
  final String text;
  final List<num> v, w;
  final List<String> steps;

  /// Pouvoirs : utilisations par plongée selon le niveau, et secondes entre deux utilisations.
  final List<int> uses;
  final double delay;

  /// Proposée au tout premier choix (vers 5 minutes de jeu).
  final bool starter;

  int get maxLevel => retired ? 1 : levels ?? (rarity == CardRarity.legendaire || rarity == CardRarity.mythique ? 3 : 5);

  bool get isPower => family == CardFamily.pouvoir;
  bool get isSailor => family == CardFamily.marin;

  /// Plus proposée dans les tirages, mais gardée par ceux qui l'ont.
  bool get retired => id == 'crochet_sup' || id == 'hamecon_total' || id == 'quatrieme_choix';

  static T _at<T>(List<T> l, int level) => l[(level.clamp(1, l.length)) - 1];

  /// Valeur principale au niveau donné (0 si la carte n'en a pas).
  double vAt(int level) => v.isEmpty ? 0 : _at(v, level).toDouble();
  double wAt(int level) => w.isEmpty ? 0 : _at(w, level).toDouble();
  int usesAt(int level) => uses.isEmpty ? 1 : _at(uses, level);

  /// Texte de la carte à un niveau, avec les valeurs de ce niveau.
  String describe(int level, {bool stats = true}) {
    final lv = level.clamp(1, maxLevel);
    var t = steps.isNotEmpty ? _at(steps, lv) : text;
    if (v.isNotEmpty) {
      final x = vAt(lv);
      t = t.replaceAll('{v}', fmt(x)).replaceAll('{s}', x > 1 ? 's' : '');
    }
    if (w.isNotEmpty) t = t.replaceAll('{w}', fmt(wAt(lv)));
    if (isPower && stats) {
      final u = usesAt(lv);
      t += uses.isEmpty || delay == 0 ? '' : '\n$u fois par plongée, ${fmt(delay)} s entre deux.';
    }
    return t;
  }

  /// Texte au niveau 1 (aperçu d'une carte pas encore possédée).
  String get description => describe(1);

  /// Ce qui change en passant au niveau suivant, par exemple « 55 → 70 % » (null au maximum).
  String? nextStep(int level) {
    if (level >= maxLevel) return null;
    final parts = <String>[];
    if (steps.isNotEmpty) return _at(steps, level + 1);
    if (v.isNotEmpty && vAt(level) != vAt(level + 1)) parts.add('${fmt(vAt(level))} → ${fmt(vAt(level + 1))}');
    if (w.isNotEmpty && wAt(level) != wAt(level + 1)) parts.add('${fmt(wAt(level))} → ${fmt(wAt(level + 1))}');
    if (uses.isNotEmpty && usesAt(level) != usesAt(level + 1)) parts.add('${usesAt(level)} → ${usesAt(level + 1)} fois par plongée');
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// Nombre en français : 2,5 plutôt que 2.5, et pas de « ,0 ».
  static String fmt(num x) {
    if (x == x.roundToDouble()) return x.round().toString();
    final s = x.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
    return s.replaceAll('.', ',');
  }
}

const _pct = [20, 40, 60, 70, 80];
const _pctBig = [50, 100, 150, 175, 200];
/// Espèces visées par les cartes de famille, dans les quatre mondes.
const cardSpecies = <String, List<String>>{
  'sardinier': [
    'sardine', 'maquereau', 'pikaia', 'trilobite', 'gobie_soufre', 'crevette_braise', 'vairon_etoile', 'anchois_aurore', //
  ],
  'petits_tresors': [
    'poisson_clown', 'girelle', 'hippocampe', 'sacabambaspis', 'opabinia', //
    'blennie_cendre', 'hippocampe_pyro', 'papillon_lune', 'hippocampe_comete',
  ],
  'poissonnier': [
    'dorade', 'bar', 'rouget', 'dipterus', 'bothriolepis', 'ammonite', //
    'perche_basalte', 'crabe_fumeur', 'poisson_scorie', 'exocet_meteore', 'crabe_cratere', 'etoile_filante',
  ],
  'thonier': [
    'thon', 'coryphene', 'cladoselache', 'xiphactinus', 'anguille_vapeur', 'raie_obsidienne', 'meduse_nebuleuse', 'raie_voile', //
  ],
  'roche_secrete': [
    'merou', 'murene', 'perroquet', 'eurypteride', 'stethacanthus', 'leedsichthys', //
    'rascasse_braise', 'ver_pompei', 'meduse_lanterne_feu', 'poisson_saturne', 'calmar_prisme', 'ange_astral',
  ],
  'lumieres_profondes': [
    'lanterne', 'calmar_luciole', 'hache', 'belemnite', 'ichtyosaure', 'onchopristis', //
    'carpe_orichalque', 'nautile_cuivre', 'murene_solaire', 'carpe_zodiaque', 'espadon_lyre', 'murene_voie_lactee',
  ],
};

const _x5 = [2, 3, 4, 4.5, 5];
const _s37 = [3, 4, 5, 6, 7];
const _u11223 = [1, 1, 2, 2, 3];
const _u11122 = [1, 1, 1, 2, 2];

const List<CardDef> allCards = [
  // --- Cartes de départ ---
  CardDef('double_crochet', 'Double crochet', CardFamily.gameplay, CardRarity.depart,
      '+{v} crochet{s} : accroche plus de poissons pendant la descente, puis ferre le plus coriace pour tous les garder.',
      v: [1, 2, 3, 3, 4], starter: true),
  // Remplace le Chasseur de trésors au choix de départ (Romain) : 3 niveaux, attente 10 s, 5 s puis aucune.
  CardDef('verrou_hamecon', 'Hameçon verrouillé', CardFamily.gameplay, CardRarity.depart,
      'Un bouton cadenas : tant qu\'il est allumé, l\'hameçon n\'accroche plus rien et rebondit sur les poissons. Attente entre deux changements : {v} s.',
      v: [10, 5, 0], starter: true, levels: 3),
  CardDef('oeil_shiny', 'Œil du shiny', CardFamily.bonus, CardRarity.depart,
      'Les variantes (argenté, doré, arc-en-ciel…) apparaissent ×{v} plus souvent.',
      v: [3, 4, 5, 5.5, 6], starter: true),
  // Ancienne carte de départ, devenue légendaire (Romain) : 3 niveaux, sans jamais baisser
  // pour ceux qui l'avaient déjà montée au niveau 5.
  CardDef('chasseur_tresors', 'Chasseur de trésors', CardFamily.gameplay, CardRarity.legendaire,
      'Coffres ×{v}, gardés même sans poisson. {w} % des coffres contiennent une carte (ceux de la flotte aussi).',
      v: [3, 4, 5], w: [3, 4.5, 6]),

  // --- Pouvoirs : un bouton en plongée ---
  CardDef('bulle_air', 'Bulle d\'air', CardFamily.pouvoir, CardRarity.commune, '+{v} s d\'air, tout de suite.',
      v: [4, 5, 6, 7, 8], uses: _u11223, delay: 20),
  CardDef('coup_filet', 'Coup de filet', CardFamily.pouvoir, CardRarity.commune,
      'Ramasse tous les coffres et bouteilles visibles à l\'écran, avec +{v} % d\'or.',
      v: [10, 25, 40, 55, 75], uses: _u11223, delay: 15),
  CardDef('hamecon_collant', 'Hameçon collant', CardFamily.pouvoir, CardRarity.commune,
      'Pendant 5 s, la zone d\'accroche de l\'hameçon est ×{v} plus grande.',
      v: [1.5, 1.75, 2, 2.25, 2.5], uses: [2, 2, 3, 3, 4], delay: 15),
  CardDef('gros_hamecon', 'Gros hameçon', CardFamily.pouvoir, CardRarity.peuCommune,
      'Pendant {v} s, l\'hameçon grossit et accroche n\'importe quelle partie d\'un poisson.',
      v: [4, 5, 6, 7, 8], uses: [1, 1, 2, 2, 2], delay: 20),
  CardDef('sonar_flash', 'Sonar flash', CardFamily.pouvoir, CardRarity.peuCommune,
      'Pendant {v} s, l\'obscurité se lève et les raretés brillent.', v: _s37, uses: [1, 2, 2, 3, 3], delay: 15),
  CardDef('bouclier', 'Bouclier', CardFamily.pouvoir, CardRarity.peuCommune,
      'Le prochain choc (poisson, oursin, méduse, anguille) ne coûte rien et rend {v} s d\'air.',
      v: [0.5, 1, 1.5, 2, 3], uses: _u11223, delay: 20),
  CardDef('souffle_profond', 'Souffle profond', CardFamily.pouvoir, CardRarity.peuCommune,
      'Pendant {v} s, l\'air ne baisse plus.', v: _s37, uses: _u11122, delay: 30),
  CardDef('repulsif', 'Répulsif', CardFamily.pouvoir, CardRarity.rare, 'Pendant {v} s, les poissons autour de l\'hameçon s\'écartent.',
      v: _s37, uses: _u11223, delay: 20),
  CardDef('grappin', 'Grappin', CardFamily.pouvoir, CardRarity.rare,
      'Accroche à distance le poisson le plus proche, jusqu\'à {v} m de l\'hameçon.', v: [4, 5, 6, 7, 8], uses: _u11223, delay: 20),
  CardDef('onde_choc', 'Onde de choc', CardFamily.pouvoir, CardRarity.rare,
      'Détruit les oursins et les méduses à moins de {v} m.', v: [5, 6.5, 8, 9, 10], uses: _u11223, delay: 20),
  CardDef('remontee', 'Remontée express', CardFamily.pouvoir, CardRarity.rare,
      'Remonte d\'un coup en gardant tout, avec +{v} % de butin.', v: [10, 15, 20, 25, 30]),
  CardDef('turbo', 'Turbo', CardFamily.pouvoir, CardRarity.epique,
      'Pendant {v} s, l\'hameçon descend 3 fois plus vite et traverse les poissons.', v: _s37, uses: _u11122, delay: 30),
  CardDef('ralenti', 'Ralenti', CardFamily.pouvoir, CardRarity.epique, 'Pendant {v} s, les poissons et les dangers nagent au ralenti.',
      v: _s37, uses: _u11122, delay: 30),
  CardDef('leurre', 'Leurre lumineux', CardFamily.pouvoir, CardRarity.epique,
      'Le poisson le plus précieux à l\'écran nage vers l\'hameçon pendant {v} s.', v: _s37, uses: _u11122, delay: 30),
  CardDef('gel', 'Gel', CardFamily.pouvoir, CardRarity.epique, 'Fige tous les poissons et les dangers pendant {v} s.',
      v: [2, 2.5, 3, 3.5, 4], uses: _u11122, delay: 40),
  CardDef('appat_dore', 'Appât doré', CardFamily.pouvoir, CardRarity.epique,
      'Le prochain poisson accroché a {v} % de chance de devenir doré.', v: [30, 40, 50, 60, 70], uses: _u11122, delay: 30),
  // Sur un boss : or et XP ×2 au niveau 1, puis +30 %/+30 %, +40 %/+30 %, +50 %/+50 % (idée de Romain).
  CardDef('jumeau', 'Jumeau', CardFamily.pouvoir, CardRarity.epique, '', steps: [
    'Le prochain poisson accroché est ramené en double. Sur un boss : or et XP ×2.',
    'Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,3 et XP ×2,3.',
    'Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,4 et XP ×2,3.',
    'Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,5 et XP ×2,5.',
    'Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,5 et XP ×2,5.',
  ], uses: [1, 1, 1, 1, 2], delay: 40),
  CardDef('pilote_auto', 'Pilote automatique', CardFamily.pouvoir, CardRarity.legendaire,
      'Pendant {v} s, l\'hameçon esquive seul les poissons (et chaque esquive compte pour le butin).', v: [4, 6, 8], uses: [1, 1, 2], delay: 40),
  CardDef('banc_or', 'Banc d\'or', CardFamily.pouvoir, CardRarity.legendaire,
      'Fait apparaître sous l\'hameçon un banc de {v} poissons dorés.', v: [5, 7, 9], uses: [1, 1, 2], delay: 60),

  // --- Marins : pêche de la flotte ---
  CardDef('marin_mousse', 'Le mousse', CardFamily.marin, CardRarity.commune,
      'Embarqué sur un bateau : +{v} % de poissons par heure.', v: [20, 30, 40, 45, 50]),
  CardDef('marin_bosco', 'Le bosco', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué : +{v} % de poissons par heure pour TOUS les bateaux.', v: [10, 15, 20, 22, 25]),
  CardDef('marin_cuisinier', 'Le cuisinier', CardFamily.marin, CardRarity.commune,
      'Embarqué sur un bateau : la cale tient {v} h de plus.', v: [1, 1.5, 2, 2.25, 2.5]),
  CardDef('marin_vigie', 'La vigie', CardFamily.marin, CardRarity.epique,
      'Embarquée sur un bateau : +{v} % de poissons rares, et +{w} % de chance de tirage en excursion.',
      v: [40, 55, 70, 77, 85], w: [5, 7, 9, 10, 11]),
  CardDef('marin_vieux_loup', 'Le vieux loup', CardFamily.marin, CardRarity.epique,
      'Embarqué sur un bateau : +{v} % d\'or ramené.', v: [40, 55, 70, 77, 85]),
  CardDef('marin_contrebandier', 'Le contrebandier', CardFamily.marin, CardRarity.rare,
      'Embarqué sur un bateau : +{v} % d\'écailles ramenées.', v: [30, 40, 50, 55, 60]),
  CardDef('marin_apprentie', 'L\'apprentie', CardFamily.marin, CardRarity.peuCommune,
      'Embarquée sur un bateau : +{v} % d\'XP ramenée.', v: [20, 30, 40, 45, 50]),
  CardDef('marin_mareyeur', 'Le mareyeur', CardFamily.marin, CardRarity.commune,
      'Embarqué sur un bateau : le poisson du jour ramené vaut ×{v}.', v: [2, 2.5, 3, 3.25, 3.5]),
  CardDef('marin_plongeur', 'Le plongeur', CardFamily.marin, CardRarity.rare,
      'Embarqué sur un bateau : {v} % de chance par heure de ramener un coffre.', v: [5, 7, 9, 10, 11]),
  CardDef('marin_harponneur', 'Le harponneur', CardFamily.marin, CardRarity.epique,
      'Embarqué sur un bateau : {v} % de chance par heure de ramener un gros poisson qui vaut ×10.', v: [3, 4, 5, 5.5, 6]),
  CardDef('marin_dresseur', 'Le dresseur de mouettes', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué sur un bateau : {v} % de chance par heure qu\'une mouette rapporte des perles.', v: [3, 4, 5, 5.5, 6]),
  CardDef('marin_chef_quai', 'Le chef de quai', CardFamily.marin, CardRarity.epique,
      'Embarqué : « Tout récolter » donne +{v} %.', v: [15, 20, 25, 27, 30]),
  CardDef('marin_capitaine', 'Le capitaine', CardFamily.marin, CardRarity.legendaire,
      'Embarqué sur un bateau : +{v} % sur tout ce qu\'il ramène.', v: [20, 30, 40]),
  // --- Marins : excursions ---
  CardDef('marin_timonier', 'Le timonier', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué sur un bateau : excursions {v} % plus courtes.', v: [10, 12.5, 15, 16, 17.5]),
  CardDef('marin_perliere', 'La pêcheuse de perles', CardFamily.marin, CardRarity.rare,
      'Embarquée sur un bateau : +{v} % de perles en excursion.', v: [50, 70, 90, 100, 110]),
  CardDef('marin_epaves', 'Le pêcheur d\'épaves', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué sur un bateau : +{v} % d\'or en excursion.', v: [20, 28, 36, 40, 44]),
  // --- Marins : tirages de cartes en excursion ---
  CardDef('marin_matelot', 'Le matelot', CardFamily.marin, CardRarity.commune,
      'Embarqué : en excursion, +{v} % de cartes peu communes.', v: [5, 7, 9, 10, 11]),
  CardDef('marin_second', 'Le second', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué : en excursion, +{v} % de cartes rares.', v: [4, 5.5, 7, 7.7, 8.5]),
  CardDef('marin_cartographe', 'Le cartographe', CardFamily.marin, CardRarity.epique,
      'Embarqué : en excursion, +{v} % de cartes épiques.', v: [3, 4, 5, 5.5, 6]),
  CardDef('marin_amiral', 'L\'amiral', CardFamily.marin, CardRarity.legendaire,
      'Embarqué : en excursion, +{v} % de cartes légendaires.', v: [2, 3, 4]),
  CardDef('marin_joueur', 'Le joueur de cartes', CardFamily.marin, CardRarity.rare,
      'Embarqué : en excursion, +{v} % sur chaque rareté de carte.', v: [1, 1.5, 2, 2.25, 2.5]),
  // --- Marins : aide en plongée ---
  CardDef('marin_nageur', 'Le maître nageur', CardFamily.marin, CardRarity.rare,
      'Embarqué sur un bateau : +{v} s d\'air en plongée.', v: [2, 3, 4, 4.5, 5]),
  CardDef('marin_conteuse', 'La conteuse', CardFamily.marin, CardRarity.peuCommune,
      'Embarquée sur un bateau : +{v} % d\'XP en plongée.', v: [10, 15, 20, 22, 25]),
  CardDef('marin_pilote', 'Le pilote', CardFamily.marin, CardRarity.peuCommune,
      'Embarqué sur un bateau : descente +{v} % en plongée.', v: [10, 15, 20, 22, 25]),
  CardDef('marin_soigneuse', 'La soigneuse', CardFamily.marin, CardRarity.rare,
      'Embarquée sur un bateau : {v} choc{s} gratuit{s} par plongée.', v: _u11223),
  CardDef('marin_tresorier', 'Le trésorier', CardFamily.marin, CardRarity.rare,
      'Embarqué sur un bateau : +{v} % d\'or en plongée.', v: [10, 15, 20, 22, 25]),
  CardDef('marin_ligne', 'Le pêcheur à la ligne', CardFamily.marin, CardRarity.epique,
      'Embarqué sur un bateau : zone de ferrage +{v} %.', v: [5, 8, 11, 13, 15]),

  // --- Pêche et plongée ---
  CardDef('coup_de_plomb', 'Coup de plomb', CardFamily.pouvoir, CardRarity.peuCommune,
      'L\'hameçon plonge d\'un coup (distance ×{v}).', v: [1, 1.25, 1.5, 1.75, 2], uses: [3, 4, 5, 6, 8], delay: 4),
  CardDef('aimant', 'Aimant', CardFamily.gameplay, CardRarity.rare,
      'Les coffres et bouteilles à moins de {v} m sont attirés vers l\'hameçon.', v: [7, 9, 11, 13, 15]),
  CardDef('seconde_chance', 'Seconde chance', CardFamily.gameplay, CardRarity.rare,
      'Si le combat final rate, seul le plus coriace s\'échappe (avec un seul poisson : un nouvel essai). {v} fois par plongée.',
      v: _u11223),
  CardDef('coupe_fil', 'Coupe-fil', CardFamily.gameplay, CardRarity.legendaire,
      'Un bouton ciseaux décroche le dernier poisson accroché et libère son crochet : la plongée continue. {v} fois par plongée.',
      v: [1, 2, 3]),
  CardDef('sonar', 'Sonar', CardFamily.gameplay, CardRarity.epique, '', steps: [
    'Des flèches indiquent les espèces qui manquent à ton bestiaire.',
    'Des flèches indiquent les espèces et les variantes qui manquent à ton bestiaire.',
    'Flèches vers les espèces et variantes manquantes, de plus loin (+50 %).',
    'Flèches de plus loin, colorées selon la rareté du poisson.',
    'Flèches colorées de plus loin, qui montrent aussi les coffres.',
  ]),
  CardDef('poumons_acier', 'Poumons d\'acier', CardFamily.bonus, CardRarity.commune, '+{v} s sous l\'eau.', v: [4, 8, 12, 14, 16]),
  CardDef('lampe_frontale', 'Lampe frontale', CardFamily.bonus, CardRarity.commune, '+{v} % de lumière autour de l\'hameçon.',
      v: [35, 70, 105, 120, 140]),
  CardDef('lest', 'Lest', CardFamily.bonus, CardRarity.peuCommune, '+{v} % de vitesse de descente.', v: _pct),
  CardDef('main_sure', 'Main sûre', CardFamily.bonus, CardRarity.peuCommune, 'Zone de ferrage +{v} %.', v: [6, 12, 18, 21, 24]),
  CardDef('fil_tresse', 'Fil tressé', CardFamily.gameplay, CardRarity.peuCommune, 'Le combat final est {v} % plus court.',
      v: [10, 15, 20, 22, 25]),
  CardDef('expert_ferrage', 'Expert du ferrage', CardFamily.gameplay, CardRarity.rare,
      'Un combat final sans laisser filer le poisson donne +{v} % de valeur.', v: [20, 30, 40, 45, 50]),
  CardDef('plongeur_profond', 'Plongeur des profondeurs', CardFamily.bonus, CardRarity.peuCommune,
      'Sous 200 m, l\'air baisse {v} % moins vite.', v: [10, 20, 30, 35, 40]),
  CardDef('peau_dure', 'Peau dure', CardFamily.bonus, CardRarity.commune,
      'Les chocs (poissons, méduses, anguilles, oursins) coûtent {v} % d\'air en moins.', v: [20, 30, 40, 45, 50]),
  CardDef('ricochet', 'Ricochet', CardFamily.gameplay, CardRarity.peuCommune,
      'L\'hameçon rebondit sur un oursin sans le faire exploser, {v} fois par plongée.', v: _u11223),
  CardDef('bancs_fournis', 'Bancs fournis', CardFamily.bonus, CardRarity.commune, '+{v} % de poissons dans les bancs.',
      v: [15, 25, 35, 40, 45]),
  CardDef('chasseur_boss', 'Chasseur de boss', CardFamily.gameplay, CardRarity.epique,
      'Contre un boss, la barre de capture se remplit {v} % plus vite.', v: _pct),

  // --- Esquive et combo ---
  CardDef('funambule', 'Funambule', CardFamily.gameplay, CardRarity.peuCommune, 'Chaque poisson frôlé ajoute +{v} % de plus au butin.',
      v: [2, 4, 6, 7, 8]),
  CardDef('nerfs_acier', 'Nerfs d\'acier', CardFamily.gameplay, CardRarity.rare,
      'Un choc ne retire plus que {v} % du bonus de butin (au lieu de 50 %).', v: [25, 20, 15, 10, 5]),
  CardDef('second_souffle', 'Second souffle', CardFamily.gameplay, CardRarity.epique,
      'Chaque poisson frôlé sans le toucher rend {v} s d\'air.', v: [0.3, 0.6, 0.9, 1, 1.2]),
  CardDef('combo_fou', 'Combo fou', CardFamily.gameplay, CardRarity.peuCommune, 'Le multiplicateur de combo monte {v} % plus vite.',
      v: [10, 20, 30, 35, 40]),

  // --- Gains ---
  CardDef('sens_marche', 'Sens du marché', CardFamily.bonus, CardRarity.commune, '+{v} % au prix de vente.', v: _pct),
  CardDef('sagesse', 'Sagesse', CardFamily.bonus, CardRarity.rare, '+{v} % d\'XP gagnée.', v: [30, 60, 90, 105, 120]),
  CardDef('collectionneur', 'Collectionneur', CardFamily.bonus, CardRarity.epique, '+{v} % d\'écailles par poisson.', v: _pctBig),
  CardDef('ecailleur', 'Écailleur', CardFamily.bonus, CardRarity.commune, '+{v} écaille{s} par poisson.', v: [1, 2, 3, 4, 5]),
  CardDef('perlier', 'Perlier', CardFamily.bonus, CardRarity.epique, '{v} % de chance qu\'un poisson contienne une perle.',
      v: [1, 2, 3, 3.5, 4]),
  CardDef('coup_chance', 'Coup de chance', CardFamily.bonus, CardRarity.commune, '{v} % de chance qu\'un poisson vaille ×5.',
      v: [2, 4, 6, 7, 8]),
  CardDef('premier_lancer', 'Premier lancer', CardFamily.bonus, CardRarity.commune,
      'La première plongée de chaque heure rapporte ×{v} d\'or.', v: [2, 2.5, 3, 3.25, 3.5]),
  CardDef('fidele', 'Fidèle', CardFamily.bonus, CardRarity.rare, '+2 % d\'or par jour de série de connexion, jusqu\'à +{v} %.',
      v: [20, 30, 40, 45, 50]),
  CardDef('trophee_boss', 'Trophée de boss', CardFamily.bonus, CardRarity.rare, 'Les boss rapportent +{v} %.', v: [30, 50, 70, 80, 90]),

  // --- Variantes et mutations ---
  CardDef('chance_shiny', 'Chance shiny', CardFamily.bonus, CardRarity.epique, '+{v} % de chance de variante.', v: _pctBig),
  // --- Monde 2 : la mer préhistorique (gagnables seulement là-bas) ---
  CardDef('treve', 'Trêve', CardFamily.gameplay, CardRarity.rare,
      'Mer préhistorique : {v} % de chance qu\'un prédateur en colère te laisse tranquille.', v: [50, 60, 70, 85, 100], world: 1),
  CardDef('catalyseur', 'Catalyseur', CardFamily.gameplay, CardRarity.rare,
      'Mer préhistorique : les cocons évoluent +{v} % plus vite.', v: [30, 60, 90, 120, 150], world: 1),
  CardDef('echo_coquille', 'Écho de coquille', CardFamily.gameplay, CardRarity.rare,
      'Mer préhistorique : percer une carapace attire les poissons à {v} m autour vers l\'hameçon.', v: [4, 5, 6, 7, 8], world: 1),
  CardDef('cocon_taille', 'Cocon de taille', CardFamily.bonus, CardRarity.epique,
      'Mer préhistorique : un poisson qui évolue a {v} % de chance de devenir minuscule ou géant.', v: [15, 25, 35, 42, 50], world: 1),
  CardDef('cocon_mutant', 'Cocon mutant', CardFamily.bonus, CardRarity.legendaire,
      'Mer préhistorique : un poisson qui évolue a {v} % de chance de prendre une variante au hasard.', v: [10, 18, 25], world: 1),
  CardDef('evolution_legendaire', 'Évolution légendaire', CardFamily.bonus, CardRarity.legendaire,
      'Mer préhistorique : un poisson qui évolue a {v} % de chance de devenir un boss.', v: [3, 5, 8], world: 1),

  // --- Monde 3 : les mers volcaniques ---
  CardDef('coeur_froid', 'Cœur froid', CardFamily.gameplay, CardRarity.rare,
      'Mers volcaniques : la ligne chauffe -{v} % moins vite.', v: [20, 30, 40, 50, 60], world: 2),
  CardDef('maitre_trempe', 'Maître de trempe', CardFamily.bonus, CardRarity.rare,
      'Mers volcaniques : +{v} % d\'or en plus quand la ligne est chaude.', v: [25, 45, 65, 85, 110], world: 2),
  CardDef('pare_geyser', 'Pare-geyser', CardFamily.gameplay, CardRarity.peuCommune,
      'Mers volcaniques : les geysers et cendres gênent -{v} % moins.', v: [25, 40, 55, 70, 85], world: 2),
  CardDef('forgeron_abysses', 'Forgeron des abysses', CardFamily.gameplay, CardRarity.epique,
      'Mers volcaniques : la fenêtre de trempe est +{v} % plus large.', v: [15, 25, 35, 45, 55], world: 2),
  CardDef('ecaille_braise', 'Écaille de braise', CardFamily.bonus, CardRarity.epique,
      'Mers volcaniques : +{v} % d\'écailles sur les poissons d\'obsidienne et boss.', v: [30, 55, 80, 110, 140], world: 2),
  CardDef('sang_magma', 'Sang de magma', CardFamily.bonus, CardRarity.legendaire,
      'Mers volcaniques : ×{v} d\'or et d\'XP sous 350 m.', v: [1.5, 2.0, 2.6], world: 2),

  // --- Monde 4 : la mer astrale ---
  CardDef('stabilisateur', 'Stabilisateur', CardFamily.gameplay, CardRarity.rare,
      'Mer astrale : les trous noirs et gravités dévient -{v} % moins l\'hameçon.', v: [25, 40, 55, 70, 85], world: 3),
  CardDef('oeil_etoiles', 'Œil des étoiles', CardFamily.gameplay, CardRarity.rare,
      'Mer astrale : +{v} % de temps pour relier chaque constellation.', v: [20, 35, 50, 65, 80], world: 3),
  CardDef('comete_doree', 'Comète dorée', CardFamily.bonus, CardRarity.epique,
      'Mer astrale : les comètes durent +{v} % plus longtemps.', v: [30, 55, 80, 110, 140], world: 3),
  CardDef('chasseur_eclipse', 'Chasseur d\'éclipse', CardFamily.bonus, CardRarity.epique,
      'Mer astrale : +{v} % de valeur pendant les éclipses.', v: [40, 75, 110, 150, 190], world: 3),
  CardDef('lien_celeste', 'Lien céleste', CardFamily.gameplay, CardRarity.peuCommune,
      'Mer astrale : les poissons en phase restent +{v} % plus longtemps visibles.', v: [25, 45, 65, 85, 105], world: 3),
  CardDef('ame_cosmos', 'Âme du cosmos', CardFamily.bonus, CardRarity.legendaire,
      'Mer astrale : +{v} % de chance de variante et d\'or cosmique.', v: [35, 60, 90], world: 3),

  CardDef('mutagene', 'Mutagène', CardFamily.bonus, CardRarity.legendaire,
      'Les mutations (géant, lumineux, zébré…) apparaissent ×{v} plus souvent.', v: [2, 3.5, 5]),

  // --- Zones : les poissons d'une zone valent plus ---
  CardDef('roi_lagon', 'Roi du lagon', CardFamily.bonus, CardRarity.commune, 'Les poissons entre 0 et 40 m valent +{v} %.',
      v: [40, 80, 120, 140, 160]),
  CardDef('gardien_recif', 'Gardien du récif', CardFamily.bonus, CardRarity.commune, 'Les poissons entre 40 et 100 m valent +{v} %.',
      v: [40, 80, 120, 140, 160]),
  CardDef('grand_large', 'Grand large', CardFamily.bonus, CardRarity.peuCommune,
      'Les poissons entre 100 et 200 m valent +{v} %.', v: [40, 80, 120, 140, 160]),
  CardDef('veilleur_crepuscule', 'Veilleur du crépuscule', CardFamily.bonus, CardRarity.rare,
      'Les poissons entre 200 et 350 m valent +{v} %.', v: [40, 80, 120, 140, 160]),
  CardDef('seigneur_abysses', 'Seigneur des abysses', CardFamily.bonus, CardRarity.epique,
      'Les poissons entre 350 et 600 m valent +{v} %.', v: [40, 80, 120, 140, 160]),
  CardDef('maitre_fosse', 'Maître de la fosse', CardFamily.bonus, CardRarity.legendaire,
      'Tous les poissons sous 600 m valent +{v} %.', v: [60, 120, 180]),

  // --- Familles d'espèces ---
  CardDef('sardinier', 'Sardinier', CardFamily.bonus, CardRarity.commune, 'Sardines, maquereaux et leurs cousins des autres mondes valent ×{v}.', v: _x5),
  CardDef('petits_tresors', 'Petits trésors', CardFamily.bonus, CardRarity.peuCommune,
      'Poissons-clowns, girelles, hippocampes et leurs cousins des autres mondes valent ×{v}.', v: _x5),
  CardDef('poissonnier', 'Poissonnier', CardFamily.bonus, CardRarity.commune, 'Dorades, bars, rougets et leurs cousins des autres mondes valent ×{v}.', v: _x5),
  CardDef('thonier', 'Thonier', CardFamily.bonus, CardRarity.peuCommune, 'Thons, coryphènes et leurs cousins des autres mondes valent ×{v}.', v: _x5),
  CardDef('roche_secrete', 'Roche secrète', CardFamily.bonus, CardRarity.rare, 'Mérous, murènes, poissons-perroquets et leurs cousins des autres mondes valent ×{v}.',
      v: _x5),
  CardDef('lumieres_profondes', 'Lumières profondes', CardFamily.bonus, CardRarity.rare,
      'Poissons-lanternes, calmars lucioles, poissons-haches et leurs cousins des autres mondes valent ×{v}.', v: _x5),

  // --- Coffres ---
  CardDef('coffre_chanceux', 'Coffre chanceux', CardFamily.bonus, CardRarity.rare,
      '+{v} % de chance de coffre pendant les plongées, et de meilleurs coffres.', v: [60, 120, 180, 210, 240]),
  CardDef('nez_tresor', 'Nez pour les trésors', CardFamily.bonus, CardRarity.commune, '+{v} % de coffres pendant les plongées.',
      v: [40, 80, 120, 140, 160]),
  CardDef('pilleur_epaves', 'Pilleur d\'épaves', CardFamily.bonus, CardRarity.peuCommune,
      'Les coffres et bouteilles donnent +{v} % d\'or.', v: _pctBig),
  CardDef('coffre_ecailles', 'Coffre à écailles', CardFamily.bonus, CardRarity.rare,
      'Les coffres et bouteilles donnent +{v} % d\'écailles.', v: _pctBig),

  // --- Poisson du jour et bestiaire ---
  CardDef('marche_du_jour', 'Marché du jour', CardFamily.bonus, CardRarity.peuCommune,
      'Le poisson du jour vaut ×{v} au lieu de ×3.', v: [4, 5, 6, 6.5, 7]),
  CardDef('appat_du_jour', 'Flair du jour', CardFamily.bonus, CardRarity.rare, 'Le poisson du jour se montre ×{v} plus souvent.',
      v: [3, 5, 7, 8, 9]),
  CardDef('naturaliste', 'Naturaliste', CardFamily.meta, CardRarity.peuCommune,
      'Les récompenses de découverte du bestiaire sont ×{v}.', v: _x5),
  CardDef('mouette_apprivoisee', 'Mouette apprivoisée', CardFamily.meta, CardRarity.rare,
      'La mouette de l\'accueil passe ×{v} plus souvent et sa bouteille vaut +{w} %.',
      v: [1.5, 2, 2.5, 2.75, 3], w: _pctBig),

  // --- Cartes et progression ---
  CardDef('relance', 'Relance', CardFamily.meta, CardRarity.rare, 'Relancer jusqu\'à {v} carte{s} proposée{s}, à chaque tirage.',
      v: [1, 2, 3, 4, 5]),
  CardDef('main_doree', 'Main dorée', CardFamily.meta, CardRarity.legendaire, '', steps: [
    'Plus aucune carte commune proposée.',
    'Plus aucune carte commune, et les rares sortent 1,5 fois plus souvent.',
    'Plus aucune carte commune ni peu commune, et les rares sortent 1,5 fois plus souvent.',
  ]),
  CardDef('grand_choix', 'Grand choix', CardFamily.meta, CardRarity.legendaire, '+{v} carte{s} proposée{s} à chaque tirage.',
      v: [1, 2, 3]),
  CardDef('doublon', 'Doublon', CardFamily.meta, CardRarity.epique,
      '{v} % de chance de recevoir un doublon en plus de la carte choisie.', v: [10, 15, 20, 22, 25]),
  CardDef('deux_mains', 'Deux mains', CardFamily.meta, CardRarity.legendaire, '', steps: [
    'Tu emportes 2 pouvoirs en plongée.',
    'Tu emportes 2 pouvoirs, et le délai entre deux utilisations baisse de 10 %.',
    'Tu emportes 2 pouvoirs, et le délai entre deux utilisations baisse de 25 %.',
  ]),
  CardDef('ame_ancienne', 'Âme ancienne', CardFamily.meta, CardRarity.mythique, '+{v} % sur tous les gains par ascension faite.',
      v: [10, 15, 20]),

  // --- Retirées (gardées pour les anciennes sauvegardes) ---
  CardDef('crochet_sup', 'Crochet supplémentaire', CardFamily.bonus, CardRarity.epique, '+1 crochet : un poisson de plus accroché à chaque plongée.',
      v: [1]),
  CardDef('hamecon_total', 'Hameçon total', CardFamily.gameplay, CardRarity.epique,
      'Toucher n\'importe quelle partie d\'un poisson l\'accroche, pas seulement la bouche.'),
  CardDef('quatrieme_choix', 'Quatrième choix', CardFamily.meta, CardRarity.epique, 'Choisir parmi 4 cartes au lieu de 3.'),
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
    {bool noCommons = false,
    bool noUncommons = false,
    double rareBoost = 1,
    Map<String, int> levels = const {},
    CardRarity? atLeast,
    bool sailors = false,
    bool onlySailors = false,
    int world = 0,
    Set<String> full = const {}}) {
  int lvl(String id) => owned.contains(id) ? (levels[id] ?? 1) : 0;
  // Une carte déjà possédée peut revenir en doublon tant qu'elle n'est pas au niveau maximum
  // (les doublons servent à l'améliorer avec des perles).
  final pool = allCards
      .where((c) => !c.retired && lvl(c.id) < c.maxLevel && !full.contains(c.id) && (sailors || !c.isSailor) && (!onlySailors || c.isSailor) && (c.world == null || c.world == world))
      .toList();
  // Les cartes de départ non choisies reviennent plus tard, aussi rares qu'une épique.
  double weight(CardDef c) =>
      (c.starter ? CardRarity.epique.weight : c.rarity.weight) *
      (owned.contains(c.id) ? 0.6 : 1) *
      (c.rarity.index >= CardRarity.rare.index ? rareBoost : 1);
  if (noCommons && pool.any((c) => c.rarity != CardRarity.commune)) {
    pool.removeWhere((c) => c.rarity == CardRarity.commune);
  }
  if (noUncommons && pool.any((c) => c.rarity.index > CardRarity.peuCommune.index)) {
    pool.removeWhere((c) => c.rarity == CardRarity.peuCommune);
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
    int lv(String id) => has(id) ? (levels[id] ?? 1) : 0;
    // Valeurs de la carte à son niveau (0 si absente).
    double v(String id) => has(id) ? (cardById(id)?.vAt(lv(id)) ?? 0) : 0;
    double w(String id) => has(id) ? (cardById(id)?.wAt(lv(id)) ?? 0) : 0;
    double pct(String id) => v(id) / 100;
    _lv = lv;

    hooks += (v('double_crochet') + v('crochet_sup')).round();
    if (has('oeil_shiny')) variantLuck *= v('oeil_shiny');
    variantLuck *= 1 + pct('chance_shiny');
    if (has('mutagene')) mutationLuck *= v('mutagene');
    if (has('chasseur_tresors')) {
      chestChance *= v('chasseur_tresors');
      keepChestsWithoutFish = true;
      chestCardChance = w('chasseur_tresors') / 100;
    }
    if (has('coffre_chanceux')) {
      chestChance *= 1 + pct('coffre_chanceux');
      betterChests = true;
    }
    extraDiveTime += v('poumons_acier');
    sellMult *= 1 + pct('sens_marche');
    lightMult *= 1 + pct('lampe_frontale');
    descentMult *= 1 + pct('lest');
    reelZoneBonus += pct('main_sure');
    xpMult *= 1 + pct('sagesse');
    scaleMult *= 1 + pct('collectionneur');
    anyPartHooks = has('hamecon_total');
    sonarLevel = lv('sonar');
    sonar = sonarLevel > 0;
    magnet = has('aimant');
    magnetRange = v('aimant');
    secondChances = v('seconde_chance').round();
    secondChance = secondChances > 0;
    lineCuts = v('coupe_fil').round();
    hookLock = has('verrou_hamecon');
    hookLockDelay = v('verrou_hamecon');
    rerolls = v('relance').round();
    reroll = rerolls > 0;
    extraChoices = v('grand_choix').round() + (has('quatrieme_choix') ? 1 : 0);
    fourthChoice = extraChoices > 0;
    noCommons = has('main_doree');
    final md = lv('main_doree');
    rareBoost = md >= 2 ? 1.5 : 1;
    noUncommons = md >= 3;

    // Une carte de zone vaut pour la même profondeur dans les quatre mondes, jusqu'au fond.
    zoneValue = {
      for (final z in Zone.values)
        z: 1 +
            pct(switch (z.top) {
              < 40 => 'roi_lagon',
              < 100 => 'gardien_recif',
              < 200 => 'grand_large',
              < 350 => 'veilleur_crepuscule',
              < 600 => 'seigneur_abysses',
              _ => 'maitre_fosse',
            }),
    };
    for (final MapEntry(key: card, value: ids) in cardSpecies.entries) {
      if (!has(card)) continue;
      for (final id in ids) {
        speciesValue[id] = (speciesValue[id] ?? 1) * v(card);
      }
    }
    dodgeBonus = pct('funambule');
    softTouch = has('nerfs_acier');
    comboLoss = has('nerfs_acier') ? pct('nerfs_acier') : 0.5;
    grazeAir = v('second_souffle');
    chestGoldMult = 1 + pct('pilleur_epaves');
    chestChance *= 1 + pct('nez_tresor');
    chestScaleMult = 1 + pct('coffre_ecailles');
    dailyMult = has('marche_du_jour') ? v('marche_du_jour') / 3 : 1;
    dailyLure = has('appat_du_jour') ? v('appat_du_jour') : 1;
    discoveryMult = has('naturaliste') ? v('naturaliste') : 1;
    reelShorter = pct('fil_tresse');
    cleanReelBonus = pct('expert_ferrage');
    deepAir = pct('plongeur_profond');
    hitCost = 1 - pct('peau_dure');
    ricochets = v('ricochet').round();
    schoolBonus = pct('bancs_fournis');
    bossPower = 1 + pct('chasseur_boss');
    comboSpeed = 1 + pct('combo_fou');
    flatScales = v('ecailleur').round();
    pearlChance = pct('perlier');
    luckyChance = pct('coup_chance');
    firstDiveMult = has('premier_lancer') ? v('premier_lancer') : 1;
    loyalCap = pct('fidele');
    bossLoot = 1 + pct('trophee_boss');
    doublonChance = pct('doublon');
    twoPowers = has('deux_mains');
    final dm = lv('deux_mains');
    powerDelayMult = dm >= 3 ? 0.75 : (dm >= 2 ? 0.9 : 1);
    ancientSoul = pct('ame_ancienne');
    seagullRate = has('mouette_apprivoisee') ? v('mouette_apprivoisee') : 1;
    seagullLoot = 1 + w('mouette_apprivoisee') / 100;
    truceChance = pct('treve');
    catalyst = 1 + pct('catalyseur');
    echoRange = v('echo_coquille');
    sizeCocoon = pct('cocon_taille');
    mutantCocoon = pct('cocon_mutant');
    bossEvolve = pct('evolution_legendaire');
  }

  /// Cartes de la mer préhistorique.
  double truceChance = 0, catalyst = 1, echoRange = 0, sizeCocoon = 0, mutantCocoon = 0, bossEvolve = 0;

  late int Function(String) _lv;

  /// Niveau d'une carte possédée (0 sinon).
  int levelOf(String id) => _lv(id);

  /// Valeur d'une espèce selon les cartes de zone et d'espèce, et le poisson du jour.
  double valueFor(Species s, {bool daily = false}) =>
      (zoneValue[Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world)] ?? 1) * (speciesValue[s.id] ?? 1) * (daily ? dailyMult : 1);

  Map<Zone, double> zoneValue = {};
  final Map<String, double> speciesValue = {};
  double dodgeBonus = 0, grazeAir = 0, chestGoldMult = 1, chestScaleMult = 1, dailyMult = 1, dailyLure = 1, discoveryMult = 1;
  bool softTouch = false;

  /// Pouvoirs emportés en plongée (un, ou deux avec « Deux mains »), avec leur niveau.
  List<(String, int)> powers = [];
  String? get power => powers.isEmpty ? null : powers.first.$1;

  /// Utilisations en plus (Batterie, Pile) et délai entre deux utilisations (Deux mains, Batterie).
  int extraPowerUses = 0;
  double powerDelayMult = 1;
  bool twoPowers = false;

  bool hookLock = false;
  double hookLockDelay = 0;
  int sonarLevel = 0, secondChances = 0, lineCuts = 0, rerolls = 0, extraChoices = 0, ricochets = 0, flatScales = 0;
  double dashMult = 1, dashCooldown = 4, magnetRange = 0, comboLoss = 0.5, chestCardChance = 0;
  double reelShorter = 0, cleanReelBonus = 0, deepAir = 0, hitCost = 1, schoolBonus = 0, bossPower = 1, comboSpeed = 1;
  double pearlChance = 0, luckyChance = 0, firstDiveMult = 1, loyalCap = 0, bossLoot = 1, doublonChance = 0;
  double ancientSoul = 0, seagullRate = 1, seagullLoot = 1, rareBoost = 1;
  bool noUncommons = false;

  /// Améliorations de la canne qui passent par les cartes : Épuisette (chance de garder un poisson raté),
  /// Combinaison (chocs moins chers), et les chocs gratuits de la soigneuse.
  double netChance = 0;
  int freeHits = 0;

  int hooks = 1;
  double variantLuck = 1, mutationLuck = 1, chestChance = 1;
  double extraDiveTime = 0, sellMult = 1, lightMult = 1, descentMult = 1, reelZoneBonus = 0;
  double xpMult = 1, scaleMult = 1;
  bool keepChestsWithoutFish = false, betterChests = false;
  bool anyPartHooks = false, sonar = false, dash = false, magnet = false, secondChance = false;
  bool reroll = false, fourthChoice = false, noCommons = false;

  /// Réglés par les appâts, pour une plongée.
  double rareWeight = 1, favoredWeight = 1;

  /// Espèces maîtrisées (5 étoiles) : deux fois plus de variantes.
  Set<String> masteredVariants = const {};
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

  /// Expliquer comment esquiver les prédateurs en colère du monde 2.
  bool predatorTutorial = false;

  /// Clés des tutoriels de boss déjà vus par le joueur.
  Set<String> bossTutosSeen = {};
}
