import 'dart:math';
import 'dart:ui';

import '../lang.dart';
import 'bubble.dart';
import 'species.dart';
import 'zones.dart';

enum CardRarity {
  /// Les cartes du tout premier choix : une rareté à part, pour que « légendaire » garde son sens.
  depart(Tr('Carte de départ', 'Starter card'), Color(0xFF4DD0C8), 0),
  commune(Tr('Commune', 'Common'), Color(0xFFB0BEC5), 50),
  peuCommune(Tr('Peu commune', 'Uncommon'), Color(0xFF81C784), 26),
  rare(Tr.same('Rare'), Color(0xFF4FC3F7), 14),
  epique(Tr('Épique', 'Epic'), Color(0xFFBA68C8), 7),
  legendaire(Tr('Légendaire', 'Legendary'), Color(0xFFFFD54F), 2.5),
  mythique(Tr('Mythique', 'Mythic'), Color(0xFFFF5252), 0.6);

  const CardRarity(this._label, this.color, this.weight);

  final Tr _label;
  String get label => _label.text;
  final Color color;

  /// Poids de tirage dans un choix de cartes.
  final double weight;
}

enum CardFamily {
  gameplay(Tr.same('Gameplay')),
  bonus(Tr.same('Bonus')),
  meta(Tr('Méta', 'Meta')),

  /// Pouvoir actif : un bouton rond pendant la plongée, à utiliser au bon moment.
  pouvoir(Tr('Pouvoir', 'Power')),

  /// Marin : s'embarque sur un bateau de la flotte (dès le niveau 15).
  marin(Tr('Marin', 'Sailor'));

  const CardFamily(this._label);
  final Tr _label;
  String get label => _label.text;
}

/// Une carte. Les effets sont lus par [CardEffects] à partir de l'identifiant.
///
/// Toutes les cartes progressent : 5 niveaux (3 pour les légendaires et la mythique).
/// Le texte affiche toujours la valeur du niveau : `{v}` et `{w}` sont remplacés par
/// la valeur de [v] et [w] à ce niveau, `{s}` par un « s » si `{v}` vaut plus de 1.
/// [steps] remplace le texte entier, niveau par niveau, pour les effets qui changent de nature.
class CardDef {
  const CardDef(this.id, this._name, this.family, this.rarity, this._text,
      {this.v = const [],
      this.w = const [],
      this.steps = const [],
      this.starter = false,
      this.uses = const [],
      this.delay = 0,
      this.levels,
      this.world,
      this.coop,
      this.minAscension = 0});

  /// Carte propre à un monde : gagnable seulement en plongeant dans ce monde (null = tous).
  final int? world;

  /// Carte de coop : offerte à la première victoire de ce niveau. Tirée ensuite en doublon, comme les autres (et donnée
  /// aussi en doublon par les boss de coop) ; jamais tirée tant qu'on ne l'a pas.
  final int? coop;

  /// Jamais tirée avant cette ascension.
  final int minAscension;

  /// Nombre de niveaux imposé (sinon : 5, ou 3 pour les légendaires et la mythique).
  final int? levels;

  final String id;
  final Tr _name;
  String get name => _name.text;
  final CardFamily family;
  final CardRarity rarity;
  final Tr _text;
  String get text => _text.text;
  final List<num> v, w;
  final List<Tr> steps;

  /// Pouvoirs : utilisations par plongée selon le niveau, et secondes entre deux utilisations.
  final List<int> uses;
  final double delay;

  /// Proposée au tout premier choix (vers 5 minutes de jeu).
  final bool starter;

  int get maxLevel => retired ? 1 : levels ?? (rarity == CardRarity.legendaire || rarity == CardRarity.mythique ? 3 : 5);

  bool get isPower => family == CardFamily.pouvoir;
  bool get isSailor => family == CardFamily.marin;

  /// Plus proposée dans les tirages, mais gardée par ceux qui l'ont.
  bool get retired =>
      id == 'crochet_sup' ||
      id == 'hamecon_total' ||
      id == 'quatrieme_choix' ||
      id == 'marche_du_jour' ||
      id == 'appat_du_jour';

  static T _at<T>(List<T> l, int level) => l[(level.clamp(1, l.length)) - 1];

  /// Valeur principale au niveau donné (0 si la carte n'en a pas).
  double vAt(int level) => v.isEmpty ? 0 : _at(v, level).toDouble();
  double wAt(int level) => w.isEmpty ? 0 : _at(w, level).toDouble();
  int usesAt(int level) => uses.isEmpty ? 1 : _at(uses, level);

  /// Texte de la carte à un niveau, avec les valeurs de ce niveau.
  String describe(int level, {bool stats = true}) {
    final lv = level.clamp(1, maxLevel);
    var t = steps.isNotEmpty ? _at(steps, lv).text : text;
    if (v.isNotEmpty) {
      final x = vAt(lv);
      t = t.replaceAll('{v}', fmt(x)).replaceAll('{s}', x > 1 ? 's' : '');
    }
    if (w.isNotEmpty) t = t.replaceAll('{w}', fmt(wAt(lv)));
    if (isPower && stats) {
      final u = usesAt(lv);
      t += uses.isEmpty || delay == 0 ? '' : tr('\n$u fois par plongée, ${fmt(delay)} s entre deux.', '\n$u ${u > 1 ? 'uses' : 'use'} per dive, ${fmt(delay)} s apart.');
    }
    return t;
  }

  /// Texte au niveau 1 (aperçu d'une carte pas encore possédée).
  String get description => describe(1);

  /// Ce qui change en passant au niveau suivant, par exemple « 55 → 70 % » (null au maximum).
  String? nextStep(int level) {
    if (level >= maxLevel) return null;
    final parts = <String>[];
    if (steps.isNotEmpty) return _at(steps, level + 1).text;
    if (v.isNotEmpty && vAt(level) != vAt(level + 1)) parts.add('${fmt(vAt(level))} → ${fmt(vAt(level + 1))}');
    if (w.isNotEmpty && wAt(level) != wAt(level + 1)) parts.add('${fmt(wAt(level))} → ${fmt(wAt(level + 1))}');
    if (uses.isNotEmpty && usesAt(level) != usesAt(level + 1)) parts.add(tr('${usesAt(level)} → ${usesAt(level + 1)} fois par plongée', '${usesAt(level)} → ${usesAt(level + 1)} uses per dive'));
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// Nombre en français : 2,5 plutôt que 2.5, et pas de « ,0 ».
  static String fmt(num x) {
    if (x == x.roundToDouble()) return x.round().toString();
    final s = x.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
    return s.dec;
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
  CardDef('double_crochet', Tr('Double crochet', 'Double Hook'), CardFamily.gameplay, CardRarity.depart,
      Tr('+{v} crochet{s} : accroche plus de poissons pendant la descente, puis ferre le plus coriace pour tous les garder.', '+{v} hook{s}: hooks more fish on the way down, then reel in the toughest one to keep them all.'),
      v: [1, 2, 3, 3, 4], starter: true),
  // Remplace le Chasseur de trésors au choix de départ (Romain) : 3 niveaux, attente 10 s, 5 s puis aucune.
  CardDef('verrou_hamecon', Tr('Hameçon verrouillé', 'Locked Hook'), CardFamily.gameplay, CardRarity.depart,
      Tr('Un bouton cadenas : tant qu\'il est allumé, l\'hameçon n\'accroche plus rien et rebondit sur les poissons. Attente entre deux changements : {v} s.', 'A padlock button: while it is on, the hook catches nothing and bounces off fish. Wait between two switches: {v} s.'),
      v: [10, 5, 0], starter: true, levels: 3),
  CardDef('oeil_shiny', Tr('Œil du shiny', 'Shiny Eye'), CardFamily.bonus, CardRarity.depart,
      Tr('Les variantes (argenté, doré, arc-en-ciel…) apparaissent ×{v} plus souvent.', 'Variants (silver, golden, rainbow…) show up ×{v} more often.'),
      v: [3, 4, 5, 5.5, 6], starter: true),
  // Ancienne carte de départ, devenue légendaire (Romain) : 3 niveaux, sans jamais baisser
  // pour ceux qui l'avaient déjà montée au niveau 5.
  CardDef('chasseur_tresors', Tr('Chasseur de trésors', 'Treasure Hunter'), CardFamily.gameplay, CardRarity.legendaire,
      Tr('Coffres ×{v}, gardés même sans poisson. Carte dans {w} % des bouteilles, et 10 fois plus souvent dans un coffre.', 'Chests ×{v}, kept even without a fish. A card in {w}% of bottles, and 10 times more often in a chest.'),
      v: [3, 4, 5], w: [3, 4.5, 6]),

  // --- Pouvoirs : un bouton en plongée ---
  CardDef('bulle_air', Tr('Bulle d\'air', 'Air Bubble'), CardFamily.pouvoir, CardRarity.commune, Tr('+{v} s d\'air, tout de suite.', '+{v} s of air, right away.'),
      v: [4, 5, 6, 7, 8], uses: _u11223, delay: 20),
  CardDef('coup_filet', Tr('Coup de filet', 'Net Sweep'), CardFamily.pouvoir, CardRarity.commune,
      Tr('Ramasse tous les coffres et bouteilles visibles à l\'écran, avec +{v} % d\'or.', 'Grabs every chest and bottle on screen, with +{v}% gold.'),
      v: [10, 25, 40, 55, 75], uses: _u11223, delay: 15),
  CardDef('hamecon_collant', Tr('Hameçon collant', 'Sticky Hook'), CardFamily.pouvoir, CardRarity.commune,
      Tr('Pendant 5 s, la zone d\'accroche de l\'hameçon est ×{v} plus grande.', 'For 5 s, the hook\'s catch area is ×{v} bigger.'),
      v: [1.5, 1.75, 2, 2.25, 2.5], uses: [2, 2, 3, 3, 4], delay: 15),
  CardDef('gros_hamecon', Tr('Gros hameçon', 'Big Hook'), CardFamily.pouvoir, CardRarity.peuCommune,
      Tr('Pendant {v} s, l\'hameçon grossit et accroche n\'importe quelle partie d\'un poisson.', 'For {v} s, the hook grows and catches any part of a fish.'),
      v: [4, 5, 6, 7, 8], uses: [1, 1, 2, 2, 2], delay: 20),
  CardDef('sonar_flash', Tr('Sonar flash', 'Flash Sonar'), CardFamily.pouvoir, CardRarity.peuCommune,
      Tr('Pendant {v} s, l\'obscurité se lève et les raretés brillent.', 'For {v} s, the darkness lifts and rare fish glow.'), v: _s37, uses: [1, 2, 2, 3, 3], delay: 15),
  CardDef('bouclier', Tr('Bouclier', 'Shield'), CardFamily.pouvoir, CardRarity.peuCommune,
      Tr('Le prochain choc (poisson, oursin, méduse, anguille) ne coûte rien et rend {v} s d\'air.', 'The next hit (fish, sea urchin, jellyfish, eel) costs nothing and gives back {v} s of air.'),
      v: [0.5, 1, 1.5, 2, 3], uses: _u11223, delay: 20),
  CardDef('souffle_profond', Tr('Souffle profond', 'Deep Breath'), CardFamily.pouvoir, CardRarity.peuCommune,
      Tr('Pendant {v} s, l\'air ne baisse plus.', 'For {v} s, your air stops dropping.'), v: _s37, uses: _u11122, delay: 30),
  CardDef('repulsif', Tr('Répulsif', 'Repellent'), CardFamily.pouvoir, CardRarity.rare, Tr('Pendant {v} s, les poissons autour de l\'hameçon s\'écartent.', 'For {v} s, fish around the hook swim away.'),
      v: _s37, uses: _u11223, delay: 20),
  CardDef('grappin', Tr('Grappin', 'Grapple'), CardFamily.pouvoir, CardRarity.rare,
      Tr('Accroche à distance le poisson le plus proche, jusqu\'à {v} m de l\'hameçon.', 'Hooks the nearest fish from a distance, up to {v} m from the hook.'), v: [4, 5, 6, 7, 8], uses: _u11223, delay: 20),
  CardDef('onde_choc', Tr('Onde de choc', 'Shockwave'), CardFamily.pouvoir, CardRarity.rare,
      Tr('Détruit les oursins et les méduses à moins de {v} m.', 'Destroys sea urchins and jellyfish within {v} m.'), v: [5, 6.5, 8, 9, 10], uses: _u11223, delay: 20),
  CardDef('remontee', Tr('Remontée express', 'Express Ascent'), CardFamily.pouvoir, CardRarity.rare,
      Tr('Remonte d\'un coup en gardant tout, avec +{v} % d\'or et d\'XP.', 'Go straight back up and keep everything, with +{v}% gold and XP.'), v: [10, 15, 20, 25, 30]),
  CardDef('turbo', Tr.same('Turbo'), CardFamily.pouvoir, CardRarity.epique,
      Tr('Pendant {v} s, l\'hameçon file 400 m vers le fond et traverse les poissons.', 'For {v} s, the hook rushes 400 m down and passes through fish.'), v: _s37, uses: _u11122, delay: 30),
  CardDef('ralenti', Tr('Ralenti', 'Slow Motion'), CardFamily.pouvoir, CardRarity.epique, Tr('Pendant {v} s, les poissons et les dangers nagent au ralenti.', 'For {v} s, fish and dangers move in slow motion.'),
      v: _s37, uses: _u11122, delay: 30),
  CardDef('leurre', Tr('Leurre lumineux', 'Glowing Lure'), CardFamily.pouvoir, CardRarity.epique,
      Tr('Le poisson le plus précieux à l\'écran nage vers l\'hameçon pendant {v} s.', 'The most valuable fish on screen swims toward the hook for {v} s.'), v: _s37, uses: _u11122, delay: 30),
  CardDef('gel', Tr('Gel', 'Freeze'), CardFamily.pouvoir, CardRarity.epique, Tr('Fige tous les poissons et les dangers pendant {v} s.', 'Freezes every fish and danger for {v} s.'),
      v: [2, 2.5, 3, 3.5, 4], uses: _u11122, delay: 40),
  CardDef('appat_dore', Tr('Appât doré', 'Golden Bait'), CardFamily.pouvoir, CardRarity.epique,
      Tr('Le prochain poisson accroché a {v} % de chance de devenir doré.', 'The next fish you hook has a {v}% chance to turn golden.'), v: [30, 40, 50, 60, 70], uses: _u11122, delay: 30),
  // Sur un boss : or et XP ×2 au niveau 1, puis +30 %/+30 %, +40 %/+30 %, +50 %/+50 % (idée de Romain).
  CardDef('jumeau', Tr('Jumeau', 'Twin'), CardFamily.pouvoir, CardRarity.epique, Tr.same(''), steps: [
    Tr('Le prochain poisson accroché est ramené en double. Sur un boss : or et XP ×2.', 'The next fish you hook counts double. On a boss: gold and XP ×2.'),
    Tr('Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,3 et XP ×2,3.', 'The next fish you hook counts double. On a boss: gold ×2.3 and XP ×2.3.'),
    Tr('Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,4 et XP ×2,3.', 'The next fish you hook counts double. On a boss: gold ×2.4 and XP ×2.3.'),
    Tr('Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,5 et XP ×2,5.', 'The next fish you hook counts double. On a boss: gold ×2.5 and XP ×2.5.'),
    Tr('Le prochain poisson accroché est ramené en double. Sur un boss : or ×2,5 et XP ×2,5.', 'The next fish you hook counts double. On a boss: gold ×2.5 and XP ×2.5.'),
  ], uses: [1, 1, 1, 1, 2], delay: 40),
  CardDef('pilote_auto', Tr('Pilote automatique', 'Autopilot'), CardFamily.pouvoir, CardRarity.legendaire,
      Tr('Pendant {v} s, l\'hameçon esquive seul les poissons (et chaque esquive compte pour le bonus d\'or et d\'XP).', 'For {v} s, the hook dodges fish on its own (and every dodge counts toward your gold and XP bonus).'), v: [4, 6, 8], uses: [1, 1, 2], delay: 40),
  CardDef('banc_or', Tr('Banc d\'or', 'Golden Shoal'), CardFamily.pouvoir, CardRarity.legendaire,
      Tr('Fait apparaître sous l\'hameçon un banc de {v} poissons dorés.', 'Summons a shoal of {v} golden fish below the hook.'), v: [5, 7, 9], uses: [1, 1, 2], delay: 60),

  // La seconde mythique (idée d'un ami de Romain) : un filet géant qui prend tout ce qui est à l'écran.
  // v : chance (%) qu'un poisson pris sans mutation en reçoive une ; w : de même pour les variantes.
  CardDef('filet_titan', Tr('Filet titan', 'Titan Net'), CardFamily.pouvoir, CardRarity.mythique, Tr.same(''), steps: [
    Tr('Une fois par plongée, un filet géant attrape tous les poissons à l\'écran, même au-delà de tes crochets. Ferre ensuite le plus coriace : raté, tu perds tout. Sans effet sur les boss.', 'Once per dive, a giant net catches every fish on screen, even beyond your hooks. Then reel in the toughest one: miss it and you lose everything. No effect on bosses.'),
    Tr('Dans le filet, chaque poisson sans mutation a 25 % de chance d\'en recevoir une.', 'In the net, each fish without a mutation has a 25% chance to gain one.'),
    Tr('Dans le filet, chaque poisson a 25 % de chance de recevoir une mutation et 25 % de chance de recevoir une variante, s\'il n\'en a pas déjà.', 'In the net, each fish has a 25% chance to gain a mutation and a 25% chance to gain a variant, if it has none yet.'),
  ], v: [0, 25, 25], w: [0, 0, 25], minAscension: 20),

  // Carte mythique d'ascension 40 : pendant 10 s, toutes les variantes/mutations des poissons sont des nouveautés.
  CardDef('eclat_inedit', Tr('Éclat inédit', 'Unseen Gleam'), CardFamily.pouvoir, CardRarity.mythique,
      Tr('Pendant {v} s, toutes les variantes et mutations sur les espèces sont nouvelles (non encore découvertes).',
          'For {v} s, every variant and mutation on species is a new one you have not discovered yet.'),
      v: [10, 12, 15], uses: [1, 1, 2], delay: 75, minAscension: 40),

  // --- Marins : pêche de la flotte ---
  CardDef('marin_mousse', Tr('Le mousse', 'The Cabin Boy'), CardFamily.marin, CardRarity.commune,
      Tr('Embarqué sur un bateau : +{v} % de poissons par heure.', 'Aboard a boat: +{v}% fish per hour.'), v: [50, 70, 90, 100, 110]),
  CardDef('marin_bosco', Tr('Le bosco', 'The Boatswain'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarqué : +{v} % de poissons par heure pour TOUS les bateaux.', 'Aboard: +{v}% fish per hour for ALL boats.'), v: [50, 60, 70, 75, 80]),
  CardDef('marin_cuisinier', Tr('Le cuisinier', 'The Cook'), CardFamily.marin, CardRarity.commune,
      Tr('Embarqué sur un bateau : la cale contient {v} % de poissons en plus.', 'Aboard a boat: the hold carries {v}% more fish.'), v: [50, 65, 80, 90, 100]),
  CardDef('marin_vigie', Tr('La vigie', 'The Lookout'), CardFamily.marin, CardRarity.epique,
      Tr('Embarquée sur un bateau : +{v} % de poissons rares, et +{w} % de chance de tirage en excursion.', 'Aboard a boat: +{v}% rare fish, and +{w}% card odds on expeditions.'),
      v: [60, 80, 100, 110, 120], w: [5, 7, 9, 10, 11]),
  CardDef('marin_vieux_loup', Tr('Le vieux loup', 'The Old Sea Dog'), CardFamily.marin, CardRarity.epique,
      Tr('Embarqué sur un bateau : +{v} % d\'or ramené.', 'Aboard a boat: +{v}% gold brought back.'), v: [60, 80, 100, 110, 120]),
  CardDef('marin_contrebandier', Tr('Le contrebandier', 'The Smuggler'), CardFamily.marin, CardRarity.rare,
      Tr('Embarqué sur un bateau : +{v} % d\'écailles ramenées.', 'Aboard a boat: +{v}% scales brought back.'), v: [50, 70, 90, 100, 110]),
  CardDef('marin_apprentie', Tr('L\'apprentie', 'The Apprentice'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarquée sur un bateau : +{v} % d\'XP ramenée.', 'Aboard a boat: +{v}% XP brought back.'), v: [50, 70, 90, 100, 110]),
  CardDef('marin_mareyeur', Tr('Le mareyeur', 'The Fishmonger'), CardFamily.marin, CardRarity.commune,
      Tr('Embarqué sur un bateau : le poisson du jour ramené rapporte ×{v} d\'or.', 'Aboard a boat: the fish of the day it brings back gives ×{v} gold.'), v: [2, 2.5, 3, 3.25, 3.5]),
  CardDef('marin_plongeur', Tr('Le plongeur', 'The Diver'), CardFamily.marin, CardRarity.rare,
      Tr('Embarqué sur un bateau : {v} % de chance par heure de ramener un coffre.', 'Aboard a boat: {v}% chance per hour to bring back a chest.'), v: [15, 20, 25, 28, 30]),
  CardDef('marin_harponneur', Tr('Le harponneur', 'The Harpooner'), CardFamily.marin, CardRarity.epique,
      Tr('Embarqué sur un bateau : {v} % de chance par heure de ramener un gros poisson à 10 fois son or.', 'Aboard a boat: {v}% chance per hour to bring back a big fish with ×10 gold.'), v: [15, 20, 25, 28, 30]),
  CardDef('marin_dresseur', Tr('Le dresseur de mouettes', 'The Seagull Tamer'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarqué sur un bateau : {v} % de chance par heure qu\'une mouette rapporte des perles.', 'Aboard a boat: {v}% chance per hour that a seagull brings pearls.'), v: [20, 27, 34, 37, 40]),
  CardDef('marin_chef_quai', Tr('Le chef de quai', 'The Dockmaster'), CardFamily.marin, CardRarity.epique,
      Tr('Embarqué : « Tout récolter » donne +{v} %.', 'Aboard: “Collect all” gives +{v}%.'), v: [50, 60, 70, 75, 80]),
  CardDef('marin_capitaine', Tr('Le capitaine', 'The Captain'), CardFamily.marin, CardRarity.legendaire,
      Tr('Embarqué sur un bateau : +{v} % sur tout ce qu\'il ramène.', 'Aboard a boat: +{v}% to everything it brings back.'), v: [60, 80, 100]),
  // --- Marins : excursions ---
  CardDef('marin_timonier', Tr('Le timonier', 'The Helmsman'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarqué sur un bateau : excursions {v} % plus courtes.', 'Aboard a boat: expeditions are {v}% shorter.'), v: [10, 12.5, 15, 16, 17.5]),
  CardDef('marin_perliere', Tr('La pêcheuse de perles', 'The Pearl Diver'), CardFamily.marin, CardRarity.rare,
      Tr('Embarquée sur un bateau : +{v} % de perles en excursion.', 'Aboard a boat: +{v}% pearls from expeditions.'), v: [50, 70, 90, 100, 110]),
  CardDef('marin_epaves', Tr('Le pêcheur d\'épaves', 'The Wreck Fisher'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarqué sur un bateau : +{v} % d\'or en excursion.', 'Aboard a boat: +{v}% gold from expeditions.'), v: [60, 80, 100, 110, 120]),
  // --- Marins : tirages de cartes en excursion ---
  CardDef('marin_matelot', Tr('Le matelot', 'The Deckhand'), CardFamily.marin, CardRarity.commune,
      Tr('Embarqué : en excursion, +{v} % de cartes peu communes.', 'Aboard: on expeditions, +{v}% uncommon cards.'), v: [5, 7, 9, 10, 11]),
  CardDef('marin_second', Tr('Le second', 'The First Mate'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Embarqué : en excursion, +{v} % de cartes rares.', 'Aboard: on expeditions, +{v}% rare cards.'), v: [4, 5.5, 7, 7.7, 8.5]),
  CardDef('marin_cartographe', Tr('Le cartographe', 'The Cartographer'), CardFamily.marin, CardRarity.epique,
      Tr('Embarqué : en excursion, +{v} % de cartes épiques.', 'Aboard: on expeditions, +{v}% epic cards.'), v: [3, 4, 5, 5.5, 6]),
  CardDef('marin_amiral', Tr('L\'amiral', 'The Admiral'), CardFamily.marin, CardRarity.legendaire,
      Tr('Embarqué : en excursion, +{v} % de cartes légendaires.', 'Aboard: on expeditions, +{v}% legendary cards.'), v: [2, 3, 4]),
  CardDef('marin_joueur', Tr('Le joueur de cartes', 'The Card Player'), CardFamily.marin, CardRarity.rare,
      Tr('Embarqué : en excursion, +{v} % sur chaque rareté de carte.', 'Aboard: on expeditions, +{v}% to every card rarity.'), v: [1, 1.5, 2, 2.25, 2.5]),
  // --- Marins : aide en plongée ---
  CardDef('marin_nageur', Tr('Le maître nageur', 'The Swimming Coach'), CardFamily.marin, CardRarity.rare,
      Tr('Au travail : +{v} s d\'air en plongée.', 'At work: +{v} s of air when diving.'), v: [2, 3, 4, 4.5, 5]),
  CardDef('marin_conteuse', Tr('La conteuse', 'The Storyteller'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Au travail : +{v} % d\'XP en plongée.', 'At work: +{v}% XP when diving.'), v: [10, 15, 20, 22, 25]),
  CardDef('marin_pilote', Tr('Le pilote', 'The Pilot'), CardFamily.marin, CardRarity.peuCommune,
      Tr('Au travail : descente +{v} % en plongée.', 'At work: +{v}% descent speed when diving.'), v: [10, 15, 20, 22, 25]),
  CardDef('marin_soigneuse', Tr('La soigneuse', 'The Healer'), CardFamily.marin, CardRarity.rare,
      Tr('Au travail : {v} choc{s} gratuit{s} par plongée.', 'At work: {v} free hit{s} per dive.'), v: _u11223),
  CardDef('marin_tresorier', Tr('Le trésorier', 'The Treasurer'), CardFamily.marin, CardRarity.rare,
      Tr('Au travail : +{v} % d\'or en plongée.', 'At work: +{v}% gold when diving.'), v: [10, 15, 20, 22, 25]),
  CardDef('marin_ligne', Tr('Le pêcheur à la ligne', 'The Line Fisher'), CardFamily.marin, CardRarity.epique,
      Tr('Au travail : zone de ferrage +{v} %.', 'At work: reeling zone +{v}%.'), v: [5, 8, 11, 13, 15]),

  // --- Pêche et plongée ---
  CardDef('coup_de_plomb', Tr('Coup de plomb', 'Lead Drop'), CardFamily.pouvoir, CardRarity.peuCommune,
      Tr('L\'hameçon plonge de {v} m d\'un coup.', 'The hook plunges {v} m in one go.'), v: [400, 425, 450, 475, 500], uses: [3, 4, 5, 6, 8], delay: 4),
  CardDef('aimant', Tr('Aimant', 'Magnet'), CardFamily.gameplay, CardRarity.rare,
      Tr('Les coffres et bouteilles à moins de {v} m sont attirés vers l\'hameçon.', 'Chests and bottles within {v} m are pulled toward the hook.'), v: [7, 9, 11, 13, 15]),
  CardDef('seconde_chance', Tr('Seconde chance', 'Second Chance'), CardFamily.gameplay, CardRarity.rare,
      Tr('Si le combat final rate, seul le plus coriace s\'échappe (avec un seul poisson : un nouvel essai). {v} fois par plongée. Sans effet contre un boss Apex.', 'If you lose the final fight, only the toughest fish escapes (with a single fish: a new try). Uses per dive: {v}. No effect against an Apex boss.'),
      v: _u11223),
  CardDef('coupe_fil', Tr('Coupe-fil', 'Line Cutter'), CardFamily.gameplay, CardRarity.legendaire,
      Tr('Un bouton ciseaux décroche le dernier poisson accroché et libère son crochet : la plongée continue. {v} fois par plongée.', 'A scissors button releases the last fish you hooked and frees its hook: the dive goes on. Uses per dive: {v}.'),
      v: [1, 2, 3]),
  CardDef('sonar', Tr.same('Sonar'), CardFamily.gameplay, CardRarity.epique, Tr.same(''), steps: [
    Tr('Une grosse flèche mène aux espèces que tu n\'as jamais pêchées.', 'A big arrow leads to species you have never caught.'),
    Tr('En plus, une étoile marque les variantes que tu n\'as pas encore.', 'Plus, a star marks the variants you don\'t have yet.'),
    Tr('Les flèches et l\'étoile, avec une portée plus longue (+50 %).', 'Arrows and star, with a longer range (+50%).'),
    Tr('La flèche prend aussi la couleur de la rareté du poisson.', 'The arrow also takes the color of the fish\'s rarity.'),
    Tr('Sans espèce nouvelle autour, une petite flèche mène aux variantes que tu n\'as pas encore.', 'With no new species around, a small arrow leads to variants you don\'t have yet.'),
  ]),
  CardDef('poumons_acier', Tr('Poumons d\'acier', 'Lungs of Steel'), CardFamily.bonus, CardRarity.commune, Tr('+{v} s sous l\'eau.', '+{v} s underwater.'), v: [4, 8, 12, 14, 16]),
  CardDef('lampe_frontale', Tr('Lampe frontale', 'Headlamp'), CardFamily.bonus, CardRarity.commune, Tr('+{v} % de lumière autour de l\'hameçon.', '+{v}% light around the hook.'),
      v: [35, 70, 105, 120, 140]),
  CardDef('lest', Tr('Lest', 'Ballast'), CardFamily.bonus, CardRarity.peuCommune, Tr('+{v} % de vitesse de descente.', '+{v}% descent speed.'), v: _pct),
  CardDef('main_sure', Tr('Main sûre', 'Steady Hand'), CardFamily.bonus, CardRarity.peuCommune, Tr('Zone de ferrage +{v} %.', 'Reeling zone +{v}%.'), v: [6, 12, 18, 21, 24]),
  CardDef('fil_tresse', Tr('Fil tressé', 'Braided Line'), CardFamily.gameplay, CardRarity.peuCommune, Tr('Le combat final est {v} % plus court.', 'The final fight is {v}% shorter.'),
      v: [10, 15, 20, 22, 25]),
  CardDef('expert_ferrage', Tr('Expert du ferrage', 'Reeling Expert'), CardFamily.gameplay, CardRarity.rare,
      Tr('Un combat final sans laisser filer le poisson donne +{v} % d\'or et d\'XP.', 'A final fight without ever losing the fish gives +{v}% gold and XP.'), v: [20, 30, 40, 45, 50]),
  CardDef('plongeur_profond', Tr('Plongeur des profondeurs', 'Deep Diver'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('Sous 400 m, l\'air baisse {v} % moins vite.', 'Below 400 m, air drops {v}% slower.'), v: [10, 20, 30, 35, 40]),
  CardDef('peau_dure', Tr('Peau dure', 'Thick Skin'), CardFamily.bonus, CardRarity.commune,
      Tr('Les chocs (poissons, méduses, anguilles, oursins) coûtent {v} % d\'air en moins.', 'Hits (fish, jellyfish, eels, sea urchins) cost {v}% less air.'), v: [20, 30, 40, 45, 50]),
  CardDef('ricochet', Tr.same('Ricochet'), CardFamily.gameplay, CardRarity.peuCommune,
      Tr('L\'hameçon rebondit sur un oursin sans le faire exploser, {v} fois par plongée.', 'The hook bounces off sea urchins without setting them off. Uses per dive: {v}.'), v: _u11223),
  CardDef('bancs_fournis', Tr('Bancs fournis', 'Packed Shoals'), CardFamily.bonus, CardRarity.commune, Tr('+{v} % de poissons dans les bancs.', '+{v}% fish in shoals.'),
      v: [15, 25, 35, 40, 45]),
  CardDef('chasseur_boss', Tr('Chasseur de boss', 'Boss Hunter'), CardFamily.gameplay, CardRarity.epique,
      Tr('Le boss errant rôde ×{v} plus souvent. Il faut le bathyscaphe.', 'The roaming boss prowls ×{v} more often. Requires the bathyscaphe.'), v: [1.5, 1.75, 2, 2.25, 2.5]),

  // --- Esquive et combo ---
  CardDef('funambule', Tr('Funambule', 'Tightrope Walker'), CardFamily.gameplay, CardRarity.peuCommune, Tr('Chaque poisson frôlé ajoute +{v} % au bonus d\'or et d\'XP.', 'Each fish you graze adds +{v}% to your gold and XP bonus.'),
      v: [2, 4, 6, 7, 8]),
  CardDef('nerfs_acier', Tr('Nerfs d\'acier', 'Nerves of Steel'), CardFamily.gameplay, CardRarity.rare,
      Tr('Un choc ne retire plus que {v} % du bonus d\'or et d\'XP (au lieu de 50 %).', 'A hit only removes {v}% of your gold and XP bonus (instead of 50%).'), v: [25, 20, 15, 10, 5]),
  CardDef('second_souffle', Tr('Second souffle', 'Second Wind'), CardFamily.gameplay, CardRarity.epique,
      Tr('Chaque poisson frôlé sans le toucher rend {v} s d\'air.', 'Each fish grazed without touching it gives back {v} s of air.'), v: [0.3, 0.6, 0.9, 1, 1.2]),
  CardDef('combo_fou', Tr('Combo fou', 'Crazy Combo'), CardFamily.gameplay, CardRarity.peuCommune, Tr('Le multiplicateur de combo monte {v} % plus vite.', 'The combo multiplier climbs {v}% faster.'),
      v: [10, 20, 30, 35, 40]),

  // --- Gains ---
  CardDef('sens_marche', Tr('Sens du marché', 'Business Sense'), CardFamily.bonus, CardRarity.commune, Tr('+{v} % au prix de vente.', '+{v}% selling price.'), v: _pct),
  CardDef('sagesse', Tr('Sagesse', 'Wisdom'), CardFamily.bonus, CardRarity.rare, Tr('+{v} % d\'XP gagnée.', '+{v}% XP earned.'), v: [30, 60, 90, 105, 120]),
  CardDef('collectionneur', Tr('Collectionneur', 'Collector'), CardFamily.bonus, CardRarity.epique, Tr('+{v} % d\'écailles par poisson.', '+{v}% scales per fish.'), v: _pctBig),
  CardDef('ecailleur', Tr('Écailleur', 'Fish Scaler'), CardFamily.bonus, CardRarity.commune, Tr('+{v} écaille{s} par poisson.', '+{v} scale{s} per fish.'), v: [1, 2, 3, 4, 5]),
  CardDef('perlier', Tr('Perlier', 'Pearl Fisher'), CardFamily.bonus, CardRarity.epique, Tr('{v} % de chance qu\'un poisson contienne une perle.', '{v}% chance for a fish to hold a pearl.'),
      v: [1, 2, 3, 3.5, 4]),
  CardDef('coup_chance', Tr('Coup de chance', 'Lucky Strike'), CardFamily.bonus, CardRarity.commune, Tr('{v} % de chance qu\'un poisson rapporte 5 fois plus d\'or.', '{v}% chance for a fish to give ×5 gold.'),
      v: [2, 4, 6, 7, 8]),
  CardDef('premier_lancer', Tr('Premier lancer', 'First Cast'), CardFamily.bonus, CardRarity.commune,
      Tr('La première plongée de chaque heure rapporte ×{v} d\'or.', 'The first dive of every hour brings ×{v} gold.'), v: [2, 2.5, 3, 3.25, 3.5]),
  CardDef('fidele', Tr('Fidèle', 'Loyal'), CardFamily.bonus, CardRarity.rare, Tr('+2 % d\'or par jour de série de connexion, jusqu\'à +{v} %.', '+2% gold per day of login streak, up to +{v}%.'),
      v: [20, 30, 40, 45, 50]),
  CardDef('trophee_boss', Tr('Trophée de boss', 'Boss Trophy'), CardFamily.bonus, CardRarity.rare, Tr('Boss : +{v} % d\'or et d\'écailles.', 'Bosses: +{v}% gold and scales.'), v: [30, 50, 70, 80, 90]),

  // --- Variantes et mutations ---
  CardDef('chance_shiny', Tr('Chance shiny', 'Shiny Luck'), CardFamily.bonus, CardRarity.epique, Tr('+{v} % de chance de variante.', '+{v}% variant chance.'), v: _pctBig),
  // --- Monde 2 : la mer préhistorique (gagnables seulement là-bas) ---
  CardDef('treve', Tr('Trêve', 'Truce'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mer préhistorique : {v} % de chance qu\'un prédateur en colère te laisse tranquille.', 'Prehistoric Sea: {v}% chance for an angry predator to leave you alone.'), v: [50, 60, 70, 85, 100], world: 1),
  CardDef('catalyseur', Tr('Catalyseur', 'Catalyst'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mer préhistorique : les cocons éclosent +{v} % plus vite.', 'Prehistoric Sea: cocoons hatch +{v}% faster.'), v: [30, 60, 90, 120, 150], world: 1),
  CardDef('echo_coquille', Tr('Écho de coquille', 'Shell Echo'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mer préhistorique : percer une carapace attire les poissons à {v} m autour vers l\'hameçon.', 'Prehistoric Sea: breaking a shell draws fish within {v} m toward the hook.'), v: [4, 5, 6, 7, 8], world: 1),
  CardDef('cocon_taille', Tr('Cocon de taille', 'Size Cocoon'), CardFamily.bonus, CardRarity.epique,
      Tr('Mer préhistorique : un poisson sorti d\'un cocon sans mutation a {v} % de chance de devenir aussi minuscule ou géant.', 'Prehistoric Sea: a fish hatched without a mutation has a {v}% chance to also become tiny or giant.'), v: [15, 25, 35, 42, 50], world: 1),
  CardDef('cocon_mutant', Tr('Cocon mutant', 'Mutant Cocoon'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Mer préhistorique : un poisson sorti d\'un cocon sans variante a {v} % de chance d\'en prendre aussi une au hasard.', 'Prehistoric Sea: a fish hatched without a variant has a {v}% chance to also gain a random one.'), v: [10, 18, 25], world: 1),
  CardDef('evolution_legendaire', Tr('Évolution légendaire', 'Legendary Evolution'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Mer préhistorique : un cocon qui éclot a {v} % de chance de faire sortir un boss.', 'Prehistoric Sea: a hatching cocoon has a {v}% chance to release a boss.'), v: [3, 5, 8], world: 1),

  // --- Monde 3 : les mers volcaniques ---
  CardDef('coeur_froid', Tr('Cœur froid', 'Cold Heart'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mers volcaniques : quand la lave te touche, tu perds {v} % d\'air en moins.', 'Volcanic Seas: you lose {v}% less air when lava touches you.'), v: [20, 30, 40, 50, 60], world: 2),
  CardDef('maitre_trempe', Tr('Maître de trempe', 'Quenching Master'), CardFamily.bonus, CardRarity.rare,
      Tr('Mers volcaniques : une prise sans rater une seule trempe vaut encore +{v} % d\'or.', 'Volcanic Seas: a catch without a single missed quench is worth another +{v}% gold.'), v: [25, 45, 65, 85, 110], world: 2),
  CardDef('pare_geyser', Tr('Pare-cendre', 'Ash Guard'), CardFamily.gameplay, CardRarity.peuCommune,
      Tr('Mers volcaniques : les nuages de cendre sont {v} % plus transparents.', 'Volcanic Seas: ash clouds are {v}% more see-through.'), v: [25, 40, 55, 70, 85], world: 2),
  CardDef('forgeron_abysses', Tr('Forgeron des abysses', 'Abyssal Blacksmith'), CardFamily.gameplay, CardRarity.epique,
      Tr('Mers volcaniques : la zone de trempe des poissons est {v} % plus large (pas celle des boss).', 'Volcanic Seas: the quenching zone of fish is {v}% wider (not for bosses).'), v: [15, 25, 35, 45, 55], world: 2),
  CardDef('ecaille_braise', Tr('Écaille de braise', 'Ember Scale'), CardFamily.bonus, CardRarity.epique,
      Tr('Mers volcaniques : +{v} % d\'écailles sur les variantes et les boss.', 'Volcanic Seas: +{v}% scales from variants and bosses.'), v: [30, 55, 80, 110, 140], world: 2),
  CardDef('sang_magma', Tr('Sang de magma', 'Magma Blood'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Mers volcaniques : ×{v} d\'or et d\'XP sous 700 m.', 'Volcanic Seas: ×{v} gold and XP below 700 m.'), v: [1.5, 2.0, 2.6], world: 2),

  // --- Monde 4 : la mer astrale ---
  CardDef('stabilisateur', Tr('Stabilisateur', 'Stabilizer'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mer astrale : les trous noirs attirent l\'hameçon {v} % moins fort.', 'Astral Sea: black holes pull the hook {v}% less.'), v: [25, 40, 55, 70, 85], world: 3),
  CardDef('oeil_etoiles', Tr('Œil des étoiles', 'Eye of the Stars'), CardFamily.gameplay, CardRarity.rare,
      Tr('Mer astrale : +{v} % de temps pour relier la constellation d\'un poisson (pas celle d\'un boss).', 'Astral Sea: +{v}% time to link a fish\'s constellation (not a boss\'s).'), v: [20, 35, 50, 65, 80], world: 3),
  CardDef('comete_doree', Tr('Comète dorée', 'Golden Comet'), CardFamily.bonus, CardRarity.epique,
      Tr('Mer astrale : après avoir frôlé un météore, le prochain poisson accroché rapporte +{v} % d\'or et d\'XP.', 'Astral Sea: after grazing a meteor, the next fish you hook gives +{v}% gold and XP.'), v: [30, 55, 80, 110, 140], world: 3),
  CardDef('chasseur_eclipse', Tr('Chasseur d\'éclipse', 'Eclipse Hunter'), CardFamily.bonus, CardRarity.epique,
      Tr('Mer astrale : un poisson accroché pendant une éclipse rapporte encore +{v} % d\'or et d\'XP.', 'Astral Sea: a fish hooked during an eclipse gives another +{v}% gold and XP.'), v: [40, 75, 110, 150, 190], world: 3),
  CardDef('lien_celeste', Tr('Lien céleste', 'Celestial Bond'), CardFamily.gameplay, CardRarity.peuCommune,
      Tr('Mer astrale : pendant une éclipse, ta lanterne éclaire {v} % plus loin.', 'Astral Sea: during an eclipse, your lantern shines {v}% farther.'), v: [25, 45, 65, 85, 105], world: 3),
  CardDef('ame_cosmos', Tr('Âme du cosmos', 'Soul of the Cosmos'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Mer astrale : +{v} % de chance de variante et +{v} % d\'or.', 'Astral Sea: +{v}% variant chance and +{v}% gold.'), v: [35, 60, 90], world: 3),

  CardDef('mutagene', Tr('Mutagène', 'Mutagen'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Les mutations (géant, lumineux, zébré…) apparaissent ×{v} plus souvent.', 'Mutations (giant, glowing, striped…) show up ×{v} more often.'), v: [2, 3.5, 5]),

  // --- Zones : les poissons d'une zone valent plus ---
  CardDef('roi_lagon', Tr('Roi du lagon', 'King of the Lagoon'), CardFamily.bonus, CardRarity.commune, Tr('Les poissons entre 0 et 65 m rapportent +{v} % d\'or.', 'Fish between 0 and 65 m give +{v}% gold.'),
      v: [40, 80, 120, 140, 160]),
  CardDef('gardien_recif', Tr('Gardien du récif', 'Guardian of the Reef'), CardFamily.bonus, CardRarity.commune, Tr('Les poissons entre 65 et 200 m rapportent +{v} % d\'or.', 'Fish between 65 and 200 m give +{v}% gold.'),
      v: [40, 80, 120, 140, 160]),
  CardDef('grand_large', Tr('Grand large', 'Open Sea'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('Les poissons entre 200 et 400 m rapportent +{v} % d\'or.', 'Fish between 200 and 400 m give +{v}% gold.'), v: [40, 80, 120, 140, 160]),
  CardDef('veilleur_crepuscule', Tr('Veilleur du crépuscule', 'Twilight Watcher'), CardFamily.bonus, CardRarity.rare,
      Tr('Les poissons entre 400 et 700 m rapportent +{v} % d\'or.', 'Fish between 400 and 700 m give +{v}% gold.'), v: [40, 80, 120, 140, 160]),
  CardDef('seigneur_abysses', Tr('Seigneur des abysses', 'Lord of the Abyss'), CardFamily.bonus, CardRarity.epique,
      Tr('Les poissons entre 700 et 1200 m rapportent +{v} % d\'or.', 'Fish between 700 and 1200 m give +{v}% gold.'), v: [40, 80, 120, 140, 160]),
  CardDef('maitre_fosse', Tr('Maître de la fosse', 'Master of the Trench'), CardFamily.bonus, CardRarity.legendaire,
      Tr('Tous les poissons sous 1200 m rapportent +{v} % d\'or.', 'All fish below 1200 m give +{v}% gold.'), v: [60, 120, 180]),

  // --- Familles d'espèces ---
  CardDef('sardinier', Tr('Sardinier', 'Sardine Fisher'), CardFamily.bonus, CardRarity.commune, Tr('Sardines, maquereaux et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Sardines, mackerels and their cousins from other worlds give ×{v} gold.'), v: _x5),
  CardDef('petits_tresors', Tr('Petits trésors', 'Little Treasures'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('Poissons-clowns, girelles, hippocampes et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Clownfish, wrasses, seahorses and their cousins from other worlds give ×{v} gold.'), v: _x5),
  CardDef('poissonnier', Tr('Poissonnier', 'Fish Seller'), CardFamily.bonus, CardRarity.commune, Tr('Dorades, bars, rougets et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Sea breams, sea bass, red mullets and their cousins from other worlds give ×{v} gold.'), v: _x5),
  CardDef('thonier', Tr('Thonier', 'Tuna Fisher'), CardFamily.bonus, CardRarity.peuCommune, Tr('Thons, coryphènes et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Tunas, mahi-mahi and their cousins from other worlds give ×{v} gold.'), v: _x5),
  CardDef('roche_secrete', Tr('Roche secrète', 'Secret Rock'), CardFamily.bonus, CardRarity.rare, Tr('Mérous, murènes, poissons-perroquets et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Groupers, moray eels, parrotfish and their cousins from other worlds give ×{v} gold.'),
      v: _x5),
  CardDef('lumieres_profondes', Tr('Lumières profondes', 'Deep Lights'), CardFamily.bonus, CardRarity.rare,
      Tr('Poissons-lanternes, calmars lucioles, poissons-haches et leurs cousins des autres mondes rapportent ×{v} d\'or.', 'Lanternfish, firefly squid, hatchetfish and their cousins from other worlds give ×{v} gold.'), v: _x5),

  // --- Coffres ---
  CardDef('coffre_chanceux', Tr('Coffre chanceux', 'Lucky Chest'), CardFamily.bonus, CardRarity.rare,
      Tr('+{v} % de chance de coffre pendant les plongées, et de meilleurs coffres.', '+{v}% chest chance during dives, and better chests.'), v: [60, 120, 180, 210, 240]),
  CardDef('nez_tresor', Tr('Nez pour les trésors', 'Nose for Treasure'), CardFamily.bonus, CardRarity.commune, Tr('+{v} % de coffres pendant les plongées.', '+{v}% chests during dives.'),
      v: [40, 80, 120, 140, 160]),
  CardDef('pilleur_epaves', Tr('Pilleur d\'épaves', 'Wreck Raider'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('Les coffres et bouteilles donnent +{v} % d\'or.', 'Chests and bottles give +{v}% gold.'), v: _pctBig),
  CardDef('coffre_ecailles', Tr('Coffre à écailles', 'Chest of Scales'), CardFamily.bonus, CardRarity.rare,
      Tr('Les coffres et bouteilles donnent +{v} % d\'écailles.', 'Chests and bottles give +{v}% scales.'), v: _pctBig),

  // --- Poisson du jour et bestiaire ---
  CardDef('marche_du_jour', Tr('Marché du jour', 'Market of the Day'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('Le poisson du jour rapporte ×{v} d\'or au lieu de ×3.', 'The fish of the day gives ×{v} gold instead of ×3.'), v: [4, 5, 6, 6.5, 7]),
  CardDef('appat_du_jour', Tr('Flair du jour', 'Flair of the Day'), CardFamily.bonus, CardRarity.rare, Tr('Le poisson du jour se montre ×{v} plus souvent.', 'The fish of the day shows up ×{v} more often.'),
      v: [3, 5, 7, 8, 9]),
  CardDef('naturaliste', Tr('Naturaliste', 'Naturalist'), CardFamily.meta, CardRarity.peuCommune,
      Tr('Les récompenses de découverte du bestiaire sont ×{v}.', 'Bestiary discovery rewards are ×{v}.'), v: _x5),
  CardDef('mouette_apprivoisee', Tr('Mouette apprivoisée', 'Tame Seagull'), CardFamily.meta, CardRarity.rare,
      Tr('La mouette de l\'accueil passe ×{v} plus souvent et sa bouteille vaut +{w} %.', 'The home screen seagull flies by ×{v} more often and its bottle is worth +{w}%.'),
      v: [1.25, 1.35, 1.5, 1.6, 1.75], w: _pctBig),

  // --- Cartes et progression ---
  CardDef('relance', Tr('Relance', 'Reroll'), CardFamily.meta, CardRarity.rare, Tr('Relancer jusqu\'à {v} carte{s} proposée{s}, à chaque tirage.', 'Reroll up to {v} offered card{s} on every draw.'),
      v: [1, 2, 3, 4, 5]),
  CardDef('main_doree', Tr('Main dorée', 'Golden Hand'), CardFamily.meta, CardRarity.legendaire, Tr.same(''), steps: [
    Tr('Plus aucune carte commune proposée.', 'No more common cards offered.'),
    Tr('Plus aucune carte commune, et les rares sortent 1,5 fois plus souvent.', 'No more common cards, and rare ones show up 1.5 times more often.'),
    Tr('Plus aucune carte commune ni peu commune, et les rares sortent 1,5 fois plus souvent.', 'No more common or uncommon cards, and rare ones show up 1.5 times more often.'),
  ]),
  CardDef('grand_choix', Tr('Grand choix', 'Wide Choice'), CardFamily.meta, CardRarity.legendaire, Tr('+{v} carte{s} proposée{s} à chaque tirage.', '+{v} card{s} offered on every draw.'),
      v: [1, 2, 3]),
  CardDef('doublon', Tr('Doublon', 'Duplicate'), CardFamily.meta, CardRarity.epique,
      Tr('{v} % de chance de recevoir un doublon en plus de la carte choisie.', '{v}% chance to get a duplicate on top of the card you pick.'), v: [10, 15, 20, 22, 25]),
  CardDef('deux_mains', Tr('Deux mains', 'Two Hands'), CardFamily.meta, CardRarity.legendaire, Tr.same(''), steps: [
    Tr('Tu emportes 2 pouvoirs en plongée.', 'You take 2 powers on your dive.'),
    Tr('Tu emportes 2 pouvoirs, et le délai entre deux utilisations baisse de 10 %.', 'You take 2 powers, and the delay between two uses drops by 10%.'),
    Tr('Tu emportes 2 pouvoirs, et le délai entre deux utilisations baisse de 25 %.', 'You take 2 powers, and the delay between two uses drops by 25%.'),
  ]),
  CardDef('ame_ancienne', Tr('Âme ancienne', 'Ancient Soul'), CardFamily.meta, CardRarity.mythique, Tr('+{v} % d\'or, d\'XP et d\'écailles par ascension faite.', '+{v}% gold, XP and scales per ascension done.'),
      v: [10, 15, 20]),

  // --- Cartes de coop : gagnées à plusieurs, elles aident la pêche en solo, jamais contre les boss ---
  CardDef('esprit_equipe', Tr('Esprit d\'équipe', 'Team Spirit'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('+{v} % d\'XP par équipier connecté (4 au plus).', '+{v}% XP per crewmate online (up to 4).'), v: [8, 10, 11, 12, 13], coop: 2),
  CardDef('froleur', Tr('Frôleur', 'Grazer'), CardFamily.gameplay, CardRarity.rare,
      Tr('Tous les {v} poissons frôlés sans en toucher un, un poisson rare arrive.', 'Every {v} fish grazed without touching one, a rare fish shows up.'), v: [12, 11, 10, 9, 8], coop: 7),
  CardDef('commande_speciale', Tr('Commande spéciale', 'Special Order'), CardFamily.bonus, CardRarity.rare,
      Tr('À chaque plongée, une espèce est tirée au sort : elle rapporte ×{v} d\'or.', 'Each dive, one species is drawn: it gives ×{v} gold.'), v: [5, 5.5, 6, 6.5, 7], coop: 10),
  CardDef('tresor_partage', Tr('Trésor partagé', 'Shared Treasure'), CardFamily.bonus, CardRarity.epique,
      Tr('Un coffre ou une bouteille que tu ramènes en offre un à un équipier connecté. {v} cadeau{s} par jour au plus.', 'A chest or bottle you bring back also gives one to a crewmate online. Gifts per day: {v} at most.'),
      v: [1, 2, 3, 4, 5], coop: 15),
  CardDef('ligne_jumelle', Tr('Ligne jumelle', 'Twin Line'), CardFamily.gameplay, CardRarity.legendaire, Tr.same(''), coop: 20, v: [1.5, 1.75, 2], steps: [
    Tr('Le boss pris passe sur un deuxième hameçon. Remonte avec, ou tente un quitte ou double contre le boss suivant.', 'A beaten boss moves to a second hook. Head up with it, or go double or nothing against the next boss.'),
    Tr('Après un quitte ou double réussi, la bulle a encore plus de chances d\'être rare.', 'After winning a double or nothing, the bubble is even more likely to be rare.'),
    Tr('Après un quitte ou double réussi, la bulle a les meilleures chances d\'être rare.', 'After winning a double or nothing, the bubble has the best odds of being rare.'),
  ]),

  // --- Phase 2 : 8 cartes Or & XP par monde ---
  CardDef('tresor_flots', Tr('Trésor des flots', 'Tide Treasure'), CardFamily.bonus, CardRarity.commune,
      Tr('+{v} % d\'or en Mer.', '+{v}% gold in the Sea.'), v: [30, 55, 85, 115, 150], world: 0),
  CardDef('savoir_marin', Tr('Savoir marin', 'Sea Lore'), CardFamily.bonus, CardRarity.commune,
      Tr('+{v} % d\'XP en Mer.', '+{v}% XP in the Sea.'), v: [25, 45, 70, 95, 125], world: 0),
  CardDef('or_fossile', Tr('Or fossile', 'Fossil Gold'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('+{v} % d\'or en Mer préhistorique.', '+{v}% gold in the Prehistoric Sea.'), v: [35, 65, 100, 135, 175], world: 1),
  CardDef('memoire_ancestrale', Tr('Mémoire ancestrale', 'Ancestral Memory'), CardFamily.bonus, CardRarity.peuCommune,
      Tr('+{v} % d\'XP en Mer préhistorique.', '+{v}% XP in the Prehistoric Sea.'), v: [30, 55, 85, 115, 150], world: 1),
  CardDef('lingot_magma', Tr('Lingot de magma', 'Magma Ingot'), CardFamily.bonus, CardRarity.rare,
      Tr('+{v} % d\'or dans les Mers volcaniques.', '+{v}% gold in the Volcanic Seas.'), v: [40, 75, 115, 155, 200], world: 2),
  CardDef('flammes_savoir', Tr('Flammes du savoir', 'Flames of Lore'), CardFamily.bonus, CardRarity.rare,
      Tr('+{v} % d\'XP dans les Mers volcaniques.', '+{v}% XP in the Volcanic Seas.'), v: [35, 65, 100, 135, 175], world: 2),
  CardDef('poussiere_stellaire', Tr('Poussière stellaire', 'Stardust Gold'), CardFamily.bonus, CardRarity.epique,
      Tr('+{v} % d\'or en Mer astrale.', '+{v}% gold in the Astral Sea.'), v: [50, 90, 140, 195, 250], world: 3),
  CardDef('eveil_cosmique', Tr('Éveil cosmique', 'Cosmic Awakening'), CardFamily.bonus, CardRarity.epique,
      Tr('+{v} % d\'XP en Mer astrale.', '+{v}% XP in the Astral Sea.'), v: [40, 75, 115, 155, 200], world: 3),

  // --- Phase 2 : Cartes Casino, Bulle, Quitte ou double & Jackpot ---
  CardDef('saut_bulle', Tr('Saut de bulle', 'Bubble Leap'), CardFamily.bonus, CardRarity.epique,
      Tr('{v} % de chance qu\'une bulle de boss saute un rang de plus.', '{v}% chance for a boss bubble to jump an extra tier.'), v: [12, 18, 24, 30, 35]),
  CardDef('bulle_tetue', Tr('Bulle têtue', 'Stubborn Bubble'), CardFamily.bonus, CardRarity.rare,
      Tr('{v} % de chance de relancer une bulle Commune un rang au-dessus.', '{v}% chance to upgrade a Common boss bubble one tier higher.'), v: [25, 38, 50, 62, 75]),
  CardDef('quitte_triple', Tr('Quitte ou triple', 'Triple or Nothing'), CardFamily.bonus, CardRarity.legendaire,
      Tr('{v} % de chance qu\'un quitte ou double réussi passe en ×3.', '{v}% chance for a won double-or-nothing to pay ×3.'), v: [20, 35, 50]),
  CardDef('chaine_infernale', Tr('Chaîne infernale', 'Infernal Chain'), CardFamily.gameplay, CardRarity.mythique,
      Tr('Gains du quitte ou double ×{v} (risque maximal, récompense maximale).', 'Double-or-nothing gains ×{v} (high risk, huge payoff).'), v: [1.5, 1.75, 2.0], minAscension: 25),
  CardDef('de_capitaine', Tr('Dé du capitaine', 'Captain\'s Die'), CardFamily.bonus, CardRarity.rare,
      Tr('{v} % de chance en fin de plongée de tirer un bonus d\'or ×2, ×3 ou ×5.', '{v}% chance after a dive to roll a ×2, ×3 or ×5 gold bonus.'), v: [15, 22, 30, 38, 45]),
  CardDef('pluie_coffres', Tr('Pluie de coffres', 'Chest Rain'), CardFamily.bonus, CardRarity.rare,
      Tr('{v} % de chance sur un boss vaincu de ramener 2 à 4 coffres bonus.', '{v}% chance on a boss kill to bring back 2 to 4 bonus chests.'), v: [15, 22, 30, 38, 45]),
  CardDef('fievre_doree', Tr('Fièvre dorée', 'Gold Fever'), CardFamily.gameplay, CardRarity.legendaire,
      Tr('{v} % de chance après un poisson rare+ d\'augmenter fortement les variantes des 3 prises suivantes.', '{v}% chance after a rare+ catch to boost variants on the next 3 fish.'), v: [10, 20, 30]),
  CardDef('main_chaude', Tr('Main chaude', 'Hot Hand'), CardFamily.bonus, CardRarity.epique,
      Tr('+{v} % d\'or en plus sur toute prise parfaite.', '+{v}% extra gold on every perfect catch.'), v: [25, 32, 40, 50, 60]),

  // --- Phase 2 : Esquive, Bestiaire, Élan, Maîtrise & Requin Squelette ---
  CardDef('danseur_courants', Tr('Danseur des courants', 'Current Dancer'), CardFamily.gameplay, CardRarity.rare,
      Tr('Chaque esquive compte ×{v} pour le combo et charge l\'Élan 2× plus vite.', 'Every graze counts ×{v} for combo and charges Surge 2× faster.'), v: [2, 2.5, 3, 3.5, 4]),
  CardDef('halo_esquive', Tr('Halo d\'esquive', 'Graze Halo'), CardFamily.gameplay, CardRarity.peuCommune,
      Tr('Zone de frôlement agrandie de +{v} % autour de l\'hameçon.', 'Graze zone enlarged by +{v}% around the hook.'), v: [35, 50, 65, 82, 100]),
  CardDef('pisteur_especes', Tr('Pisteur d\'espèces', 'Species Tracker'), CardFamily.gameplay, CardRarity.epique,
      Tr('Ton espèce « Recherchée » apparaît ×{v} plus souvent, avec +{w} % de chance de variante.', 'Your Wanted species shows up ×{v} more often, with +{w}% variant chance.'),
      v: [3, 4, 5, 6.5, 8], w: [50, 75, 100, 125, 150]),
  CardDef('turbo_elan', Tr('Turbo Élan', 'Turbo Surge'), CardFamily.gameplay, CardRarity.peuCommune,
      Tr('L\'Élan se charge +{v} % plus vite et va +{w} % plus loin.', 'Surge charges +{v}% faster and travels +{w}% further.'),
      v: [25, 38, 50, 62, 75], w: [20, 30, 40, 50, 60]),
  CardDef('double_mutation', Tr('Double mutation', 'Double Mutation'), CardFamily.bonus, CardRarity.legendaire,
      Tr('{v} % de chance qu\'un poisson muté voie ses gains de mutation doublés.', '{v}% chance for a mutated fish to double its mutation bonus.'), v: [15, 30, 45]),
  CardDef('maitre_etoiles', Tr('Maître des étoiles', 'Star Master'), CardFamily.bonus, CardRarity.rare,
      Tr('+{v} % d\'or et d\'XP sur les espèces et boss à maîtrise maximale.', '+{v}% gold and XP on max-mastery species and bosses.'), v: [20, 35, 50, 65, 80]),
  CardDef('chasseur_squelettes', Tr('Chasseur de squelettes', 'Skeleton Hunter'), CardFamily.bonus, CardRarity.legendaire,
      Tr('×{v} de chance de croiser le Requin Squelette, et +{w} % sur son butin.', '×{v} chance to meet the Skeleton Shark, and +{w}% on its loot.'),
      v: [2, 3, 4], w: [20, 40, 60], minAscension: 15),

  // --- Phase 2 : Effets fun & pêtés ---
  CardDef('aimant_abyssal', Tr('Aimant abyssal', 'Abyssal Magnet'), CardFamily.gameplay, CardRarity.epique,
      Tr('Après une prise, attire les poissons rares proches pendant {v} s.', 'After a catch, pulls nearby rare fish for {v} s.'), v: [1.5, 1.8, 2.2, 2.6, 3.0]),
  CardDef('appetit_sans_fin', Tr('Appétit sans fin', 'Endless Appetite'), CardFamily.gameplay, CardRarity.legendaire,
      Tr('{v} % de chance qu\'un poisson ferré ne consomme pas de crochet.', '{v}% chance a hooked fish uses no hook slot.'), v: [20, 35, 50]),
  CardDef('echo_boss', Tr('Écho de boss', 'Boss Echo'), CardFamily.bonus, CardRarity.mythique,
      Tr('{v} % de chance de doubler tout le butin d\'un boss vaincu (or, XP, écailles, nacre).', '{v}% chance to double all loot from a beaten boss (gold, XP, scales, nacre).'),
      v: [15, 25, 35], minAscension: 30),
  CardDef('courant_or', Tr('Courant d\'or', 'Golden Current'), CardFamily.bonus, CardRarity.rare,
      Tr('+{v} % d\'or et d\'écailles bonus sur les plongées avec descente accélérée.', '+{v}% bonus gold and scales on dives with speed boosts.'), v: [20, 35, 50, 65, 80]),
  CardDef('surcharge_appat', Tr('Surcharge d\'appât', 'Bait Overcharge'), CardFamily.meta, CardRarity.epique,
      Tr('{v} % de chance qu\'un appât ne soit pas consommé en fin de plongée.', '{v}% chance a bait is not consumed at the end of a dive.'), v: [20, 30, 40, 50, 60]),

  // --- Retirées (gardées pour les anciennes sauvegardes) ---
  CardDef('crochet_sup', Tr('Crochet supplémentaire', 'Extra Hook'), CardFamily.bonus, CardRarity.epique, Tr('+1 crochet : un poisson de plus accroché à chaque plongée.', '+1 hook: one more fish hooked on every dive.'),
      v: [1]),
  CardDef('hamecon_total', Tr('Hameçon total', 'Total Hook'), CardFamily.gameplay, CardRarity.epique,
      Tr('Toucher n\'importe quelle partie d\'un poisson l\'accroche, pas seulement la bouche.', 'Touching any part of a fish hooks it, not just the mouth.')),
  CardDef('quatrieme_choix', Tr('Quatrième choix', 'Fourth Choice'), CardFamily.meta, CardRarity.epique, Tr('Choisir parmi 4 cartes au lieu de 3.', 'Choose from 4 cards instead of 3.')),
];

final Map<String, CardDef> _byId = {for (final c in allCards.reversed) c.id: c};
CardDef? cardById(String id) => _byId[id];

/// Ce que fait une carte : pour la chercher par son effet, et pour « Remplir » selon le but choisi.
enum CardGoal {
  or(Tr('Or', 'Gold'), {
    'sens_marche', 'coup_chance', 'premier_lancer', 'fidele', 'roi_lagon', 'gardien_recif', 'grand_large', 'veilleur_crepuscule', //
    'seigneur_abysses', 'maitre_fosse', 'sardinier', 'petits_tresors', 'poissonnier', 'thonier', 'roche_secrete', 'lumieres_profondes',
    'double_crochet', 'funambule', 'nerfs_acier', 'combo_fou', 'expert_ferrage', 'pilleur_epaves', 'marche_du_jour', 'appat_du_jour',
    'commande_speciale', 'ligne_jumelle', 'ame_cosmos', 'sang_magma', 'maitre_trempe', 'comete_doree', 'chasseur_eclipse',
    'coup_filet', 'appat_dore', 'banc_or', 'jumeau', 'remontee', 'leurre', 'filet_titan',
    'tresor_flots', 'or_fossile', 'lingot_magma', 'poussiere_stellaire', 'de_capitaine', 'main_chaude', 'maitre_etoiles', 'courant_or',
    'quitte_triple', 'chaine_infernale', 'echo_boss', 'appetit_sans_fin',
  }),
  profondeur(Tr('Air et profondeur', 'Air and depth'), {
    'poumons_acier', 'plongeur_profond', 'peau_dure', 'second_souffle', 'lest', 'lampe_frontale', 'ricochet', 'coeur_froid', //
    'pare_geyser', 'stabilisateur', 'lien_celeste', 'bulle_air', 'souffle_profond', 'bouclier', 'turbo', 'coup_de_plomb',
    'repulsif', 'ralenti', 'gel', 'onde_choc', 'pilote_auto', 'turbo_elan', 'danseur_courants', 'halo_esquive',
  }),
  boss(Tr.same('Boss'), {'seconde_chance', 'trophee_boss', 'chasseur_boss', 'evolution_legendaire', 'ecaille_braise', 'jumeau', 'saut_bulle', 'bulle_tetue', 'quitte_triple', 'chaine_infernale', 'pluie_coffres', 'chasseur_squelettes', 'echo_boss'}),
  variantes(Tr('Variantes', 'Variants'), {
    'oeil_shiny', 'chance_shiny', 'mutagene', 'cocon_mutant', 'cocon_taille', 'ame_cosmos', 'sonar', 'naturaliste', 'appat_dore', 'eclat_inedit',
    'fievre_doree', 'pisteur_especes', 'double_mutation', 'aimant_abyssal',
  }),
  ecailles(Tr('Écailles et perles', 'Scales and pearls'), {
    'collectionneur', 'ecailleur', 'perlier', 'coffre_ecailles', 'coffre_chanceux', 'nez_tresor', 'aimant', 'chasseur_tresors', //
    'ecaille_braise', 'mouette_apprivoisee', 'pluie_coffres', 'courant_or', 'echo_boss', 'surcharge_appat',
  }),
  xp(Tr.same('XP'), {'sagesse', 'sang_magma', 'esprit_equipe', 'savoir_marin', 'memoire_ancestrale', 'flammes_savoir', 'eveil_cosmique', 'maitre_etoiles'}),
  ferrage(Tr('Ferrage', 'Reeling'), {'main_sure', 'fil_tresse', 'expert_ferrage', 'forgeron_abysses', 'oeil_etoiles', 'seconde_chance', 'main_chaude'});

  const CardGoal(this._label, this.cards);
  final Tr _label;
  String get label => _label.text;
  final Set<String> cards;

  /// Buts proposés par le bouton « Remplir ».
  static const fillable = [or, profondeur, boss, variantes];
}

/// Niveaux auxquels on gagne un choix de carte. Le premier (niveau 3, vers 5 minutes)
/// propose les 3 cartes de départ. Rythme : 3 à 4 cartes la première heure, puis plus lent.
const List<int> cardMilestones = [3, 6, 10, 14, 19, 25, 32, 40, 50, 60, 72, 85, 100];

/// Tire [count] cartes différentes parmi celles qui ne sont pas encore possédées.
List<CardDef> drawCards(Random rng, Set<String> owned, int count,
    {bool noCommons = false,
    bool noUncommons = false,
    bool allowFallback = true,
    double rareBoost = 1,
    Map<String, int> levels = const {},
    CardRarity? atLeast,
    bool sailors = false,
    bool onlySailors = false,
    int world = 0,
    int ascensions = 0,
    Set<String> full = const {}}) {
  int lvl(String id) => owned.contains(id) ? (levels[id] ?? 1) : 0;
  // Une carte déjà possédée peut revenir en doublon tant qu'elle n'est pas au niveau maximum
  // (les doublons servent à l'améliorer avec des perles).
  final pool = allCards
      .where((c) => !c.retired && (c.coop == null || owned.contains(c.id)) && lvl(c.id) < c.maxLevel && !full.contains(c.id) && (sailors || !c.isSailor) && (!onlySailors || c.isSailor) && (c.world == null || c.world == world) && ascensions >= c.minAscension)
      .toList();
  // Les cartes de départ non choisies reviennent plus tard, aussi rares qu'une épique.
  double weight(CardDef c) =>
      (c.starter ? CardRarity.epique.weight : c.rarity.weight) *
      (owned.contains(c.id) ? 0.6 : 1) *
      (c.rarity.index >= CardRarity.rare.index ? rareBoost : 1);
  if (noCommons && (!allowFallback || pool.any((c) => c.rarity != CardRarity.commune))) {
    pool.removeWhere((c) => c.rarity == CardRarity.commune);
  }
  if (noUncommons && (!allowFallback || pool.any((c) => c.rarity.index > CardRarity.peuCommune.index))) {
    pool.removeWhere((c) => c.rarity.index <= CardRarity.peuCommune.index);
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
              < 65 => 'roi_lagon',
              < 200 => 'gardien_recif',
              < 400 => 'grand_large',
              < 700 => 'veilleur_crepuscule',
              < 1200 => 'seigneur_abysses',
              _ => 'maitre_fosse',
            }),
    };
    for (final MapEntry(key: card, value: ids) in cardSpecies.entries) {
      if (!has(card)) continue;
      for (final id in ids) {
        speciesValue[id] = (speciesValue[id] ?? 1) * v(card);
      }
    }
    teamXp = pct('esprit_equipe');
    grazeRare = v('froleur').round();
    orderValue = v('commande_speciale');
    giftsPerDay = v('tresor_partage').round();
    twinBoost = v('ligne_jumelle');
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
    if (has('chasseur_boss')) wandererRate = v('chasseur_boss');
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
    lavaGuard = pct('coeur_froid');
    temperGold = pct('maitre_trempe');
    ashGuard = pct('pare_geyser');
    forgeZone = pct('forgeron_abysses');
    emberScales = pct('ecaille_braise');
    magmaMult = has('sang_magma') ? v('sang_magma') : 1;
    gravityGuard = pct('stabilisateur');
    starTime = pct('oeil_etoiles');
    meteorGold = pct('comete_doree');
    eclipseGold = pct('chasseur_eclipse');
    eclipseLight = pct('lien_celeste');
    cosmosGold = pct('ame_cosmos');
    // Phase 2 : 8 cartes Or & XP par monde
    worldGold = [1 + pct('tresor_flots'), 1 + pct('or_fossile'), 1 + pct('lingot_magma'), 1 + pct('poussiere_stellaire')];
    worldXp = [1 + pct('savoir_marin'), 1 + pct('memoire_ancestrale'), 1 + pct('flammes_savoir'), 1 + pct('eveil_cosmique')];
    // Phase 2 : Casino, bulle, quitte ou double, esquive, bestiaire, fun
    bubbleSkipChance = pct('saut_bulle');
    bubbleRerollCommon = pct('bulle_tetue');
    twinTripleChance = pct('quitte_triple');
    if (has('chaine_infernale')) twinChainMult = v('chaine_infernale');
    casinoDieChance = pct('de_capitaine');
    bossChestRainChance = pct('pluie_coffres');
    goldFeverChance = pct('fievre_doree');
    hotHandBonus = pct('main_chaude');
    if (has('danseur_courants')) dodgeCountMult = v('danseur_courants');
    grazeRangeMult = 1 + pct('halo_esquive');
    if (has('pisteur_especes')) {
      wantedTrackMult = v('pisteur_especes');
      wantedVariantBonus = w('pisteur_especes') / 100;
    }
    elanChargeMult = 1 + pct('turbo_elan') + (has('danseur_courants') ? 1.0 : 0);
    elanDistMult = 1 + w('turbo_elan') / 100;
    doubleMutChance = pct('double_mutation');
    masteryMaxBonus = pct('maitre_etoiles');
    if (has('chasseur_squelettes')) {
      wandererRate *= v('chasseur_squelettes');
      skeletonLootBonus = w('chasseur_squelettes') / 100;
    }
    abyssMagnetSec = v('aimant_abyssal');
    freeHookChance = pct('appetit_sans_fin');
    bossEchoChance = pct('echo_boss');
    boostLootBonus = pct('courant_or');
    baitSaveChance = pct('surcharge_appat');
  }

  /// Cartes Phase 2 : bonus Or/XP par monde, casino, bulles, esquives, bestiaire et effets fun.
  List<double> worldGold = const [1, 1, 1, 1];
  List<double> worldXp = const [1, 1, 1, 1];
  double bubbleSkipChance = 0, bubbleRerollCommon = 0, twinTripleChance = 0, twinChainMult = 1;
  double casinoDieChance = 0, bossChestRainChance = 0, goldFeverChance = 0, hotHandBonus = 0;
  double dodgeCountMult = 1, grazeRangeMult = 1, wantedTrackMult = 1, wantedVariantBonus = 0;
  double elanChargeMult = 1, elanDistMult = 1, doubleMutChance = 0, masteryMaxBonus = 0, skeletonLootBonus = 0;
  double abyssMagnetSec = 0, freeHookChance = 0, bossEchoChance = 0, boostLootBonus = 0, baitSaveChance = 0;

  /// Cartes des mers volcaniques et de la mer astrale. Rien ici ne rend un boss plus facile.
  double lavaGuard = 0, temperGold = 0, ashGuard = 0, forgeZone = 0, emberScales = 0, magmaMult = 1;
  double gravityGuard = 0, starTime = 0, meteorGold = 0, eclipseGold = 0, eclipseLight = 0, cosmosGold = 0;

  /// Cartes de coop : XP par équipier, frôlements pour un rare, valeur de l'espèce commandée, cadeaux par jour,
  /// et portée du deuxième hameçon (0 : pas de carte).
  double teamXp = 0, orderValue = 0, twinBoost = 0;

  /// Compagnons : bulles Épiques et mieux plus fréquentes, garantie plus tôt, chance de prise en double, et gain d'un
  /// quitte ou double réussi.
  double epicBoost = 1, doubleCatch = 0, doubleWin = 1;
  int pityMax = bubblePityMax;

  /// Bulles de boss d'affilée sous Épique (garantie).
  int bubblePity = 0;
  int grazeRare = 0, giftsPerDay = 0;

  /// L'espèce de la commande spéciale, tirée au départ de la plongée.
  String? orderSpecies;

  /// Le boss errant rôde plus souvent (Chasseur de boss).
  double wandererRate = 1;

  /// Bonus d'un défilé des boss : endurance des boss et barre perdue par erreur (aucune carte n'y touche).
  double bossEase = 1, bossHurt = 1;

  /// Branche Combat des constellations (en parts) : jauge gagnée en plus, perte en moins sur une erreur, fuite ralentie,
  /// temps ralenti pendant les boss ; et secondes chances en plus. Sans effet en Apex.
  double combatGain = 0, combatGuard = 0, combatDrain = 0, combatSlow = 0;
  int combatChances = 0;

  /// Cartes de la mer préhistorique.
  double truceChance = 0, catalyst = 1, echoRange = 0, sizeCocoon = 0, mutantCocoon = 0, bossEvolve = 0;

  late int Function(String) _lv;

  /// Niveau d'une carte possédée (0 sinon).
  int levelOf(String id) => _lv(id);

  /// Valeur d'une espèce selon les cartes de zone et d'espèce, et le poisson du jour.
  double valueFor(Species s, {bool daily = false}) =>
      (zoneValue[Zone.at(s.boss ? s.homeDepth - 1 : s.minDepth, s.world)] ?? 1) * (speciesValue[s.id] ?? 1) * (daily ? dailyMult : 1);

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
  double reelShorter = 0, cleanReelBonus = 0, deepAir = 0, hitCost = 1, schoolBonus = 0, comboSpeed = 1;
  double pearlChance = 0, luckyChance = 0, firstDiveMult = 1, loyalCap = 0, bossLoot = 1, doublonChance = 0;
  double ancientSoul = 0, seagullRate = 1, seagullLoot = 1, rareBoost = 1;
  bool noUncommons = false;

  /// Améliorations de la canne qui passent par les cartes : Épuisette (chance de garder un poisson raté),
  /// Combinaison (chocs moins chers), et les chocs gratuits de la soigneuse.
  double netChance = 0;
  int freeHits = 0;

  int hooks = 1;

  /// Voie du cycle : part des poissons dans la mer, et vitesse des mini-jeux (combats et ferrage).
  double fishDensity = 1, miniGameSpeed = 1;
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

  /// Les records des équipiers dans ce monde (pseudo, mètres) : un repère dans la plongée, sans bonus.
  List<(String, int)> mateRecords = const [];

  /// Niveau du joueur, pour faire arriver les mécaniques de descente une par une (99 : tout est ouvert).
  int mechLevel = 99;

  /// Espèces déjà vues au bestiaire (les autres s'affichent « ??? ») et boss déjà vaincus (ils ne reviennent plus).
  Set<String> known = const {}, bossesBeaten = const {};

  /// Variantes déjà attrapées, sous la forme « espèce:variante ».
  Set<String> knownVariants = const {};
  Set<String> knownMutations = const {};

  /// Prises déjà faites par espèce, pour la maîtrise (null : canne prêtée, pas de maîtrise en plongée).
  Map<String, int>? catchCounts;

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
