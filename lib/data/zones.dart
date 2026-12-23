import 'dart:ui';

import '../lang.dart';

/// Les zones de chaque monde, chacune avec son ambiance, son danger et son boss.
/// Monde 0 : la mer.
/// Monde 1 : la mer préhistorique (bulles de gaz et algues géantes).
/// Monde 2 : les mers volcaniques (geysers, cendres, lave et chaleur).
/// Monde 3 : la mer astrale (météores, portails, éclipses et trous noirs).
/// Entrée de la fosse (coque renforcée), des grands fonds (bathyscaphe) et de leur deuxième moitié, en mètres.
const double trenchDepth = 1200, abyssDepth = 2000, hadalDepth = 3000;

enum Hazard {
  aucun,
  oursins,
  courants,
  meduses,
  anguilles,
  pression,
  bulles,
  algues,
  geysers,
  cendres,
  lave,
  meteores,
  portails,
  eclipse,
  trouNoir,
}

enum Zone {
  // --- Monde 1 : la mer ---
  lagon(Tr('Le lagon', 'The Lagoon'), 0, 65, Hazard.aucun, 'boss_dorade', Color(0xFF1E8FB5)),
  recif(Tr('Le récif', 'The Reef'), 65, 200, Hazard.oursins, 'boss_barracuda', Color(0xFF0E6C8C)),
  grandBleu(Tr('Le grand bleu', 'The Big Blue'), 200, 400, Hazard.courants, 'boss_espadon', Color(0xFF06345C)),
  crepuscule(Tr('Le crépuscule', 'The Twilight'), 400, 700, Hazard.meduses, 'boss_calmar', Color(0xFF021A33)),
  abysses(Tr('Les abysses', 'The Abyss'), 700, 1200, Hazard.anguilles, 'boss_baleine', Color(0xFF010A16)),
  fosse(Tr('La fosse', 'The Trench'), 1200, 2000, Hazard.pression, 'boss_kraken', Color(0xFF00040A)),
  plaineAbyssale(Tr('La plaine abyssale', 'The Abyssal Plain'), 2000, 3000, Hazard.pression, 'boss_cachalot_ab', Color(0xFF01060E)),
  fosseHadale(Tr('La fosse hadale', 'The Hadal Trench'), 3000, 100000, Hazard.pression, 'boss_charybde', Color(0xFF000205)),

  // --- Monde 2 : la mer préhistorique ---
  primitives(Tr('Les eaux primitives', 'The Primitive Waters'), 0, 65, Hazard.aucun, 'boss_anomalocaris', Color(0xFF2E9E86), world: 1),
  lysDeMer(Tr('La forêt de lys de mer', 'The Sea Lily Forest'), 65, 200, Hazard.algues, 'boss_scorpion', Color(0xFF1C7A66), world: 1),
  cuirassee(Tr('La mer cuirassée', 'The Armored Sea'), 200, 400, Hazard.bulles, 'boss_orthocone', Color(0xFF0F5248), world: 1),
  reptiles(Tr('Le lagon des reptiles', 'The Reptile Lagoon'), 400, 700, Hazard.algues, 'boss_kronosaure', Color(0xFF083531), world: 1),
  cimetiere(Tr('Le cimetière des géants', 'The Graveyard of Giants'), 700, 1200, Hazard.bulles, 'boss_helicoprion', Color(0xFF041D1B), world: 1),
  primordiale(Tr('La fosse primordiale', 'The Primordial Trench'), 1200, 2000, Hazard.bulles, 'boss_megalodon', Color(0xFF010C0B), world: 1),
  abyssesCambrien(Tr('Les abysses du Cambrien', 'The Cambrian Abyss'), 2000, 3000, Hazard.algues, 'boss_jaekelopterus', Color(0xFF010808), world: 1),
  berceauPrimordial(Tr('Le berceau primordial', 'The Primordial Cradle'), 3000, 100000, Hazard.bulles, 'boss_thalassa', Color(0xFF000404), world: 1),

  // --- Monde 3 : les mers volcaniques ---
  eauxSoufrees(Tr('Les eaux soufrées', 'The Sulfur Waters'), 0, 65, Hazard.aucun, 'boss_homard_braise', Color(0xFFC97B2E), world: 2),
  recifsBasalte(Tr('Les récifs de basalte', 'The Basalt Reefs'), 65, 200, Hazard.geysers, 'boss_murene_fumeuse', Color(0xFF9C4B26), world: 2),
  chemineesNoires(Tr('Les cheminées noires', 'The Black Smokers'), 200, 400, Hazard.cendres, 'boss_tortue_caldeira', Color(0xFF6B2D1F), world: 2),
  ruinesOrichalque(Tr('Les ruines d\'orichalque', 'The Orichalcum Ruins'), 400, 700, Hazard.geysers, 'boss_requin_obsidienne', Color(0xFF4F221A), world: 2),
  failleMagma(Tr('La faille de magma', 'The Magma Rift'), 700, 1200, Hazard.lave, 'boss_hydre_soufre', Color(0xFF331410), world: 2),
  coeurVolcan(Tr('Le cœur du volcan', 'The Heart of the Volcano'), 1200, 2000, Hazard.lave, 'boss_ignis_leviathan', Color(0xFF1A0706), world: 2),
  chambreMagmatique(Tr('La chambre magmatique', 'The Magma Chamber'), 2000, 3000, Hazard.geysers, 'boss_crabe_yeti_ab', Color(0xFF140504), world: 2),
  forgeNoyau(Tr('La forge du noyau', 'The Core Forge'), 3000, 100000, Hazard.lave, 'boss_surtr', Color(0xFF0A0202), world: 2),

  // --- Monde 4 : la mer astrale ---
  surfaceAurore(Tr('La surface d\'aurore', 'The Aurora Surface'), 0, 65, Hazard.aucun, 'boss_crabe_cancer', Color(0xFF3F51B5), world: 3),
  merCometes(Tr('La mer de comètes', 'The Sea of Comets'), 65, 200, Hazard.meteores, 'boss_narval_comete', Color(0xFF31358C), world: 3),
  nebuleuseViolette(Tr('La nébuleuse violette', 'The Violet Nebula'), 200, 400, Hazard.portails, 'boss_raie_nebuleuse', Color(0xFF4A2570), world: 3),
  merConstellations(Tr('La mer des constellations', 'The Sea of Constellations'), 400, 700, Hazard.meteores, 'boss_hydre_constellation', Color(0xFF281A55), world: 3),
  merEclipse(Tr('La mer d\'éclipse', 'The Eclipse Sea'), 700, 1200, Hazard.eclipse, 'boss_calmar_quasar', Color(0xFF150E36), world: 3),
  horizonEvenements(Tr('L\'horizon des événements', 'The Event Horizon'), 1200, 2000, Hazard.trouNoir, 'boss_baleine_galactique', Color(0xFF070516), world: 3),
  videIntergalactique(Tr('Le vide intergalactique', 'The Intergalactic Void'), 2000, 3000, Hazard.meteores, 'boss_dorado_ab', Color(0xFF04030E), world: 3),
  aubeCosmos(Tr('L\'aube du cosmos', 'The Dawn of the Cosmos'), 3000, 100000, Hazard.trouNoir, 'boss_ouroboros_ab', Color(0xFF020108), world: 3);

  const Zone(this._label, this.top, this.bottom, this.hazard, this.bossId, this.color, {this.world = 0});

  /// Monde de la zone (0 mer, 1 préhistoire, 2 volcanique, 3 astrale).
  final int world;

  /// Les zones d'un monde, de la surface au fond.
  static List<Zone> of(int world) => values.where((z) => z.world == world).toList();

  final Tr _label;
  String get label => _label.text;
  final double top, bottom;
  final Hazard hazard;
  final String bossId;
  final Color color;

  /// Profondeur max affichée (la fosse n'a pas de fond).
  bool get bottomless =>
      this == fosseHadale || this == berceauPrimordial || this == forgeNoyau || this == aubeCosmos;

  static Zone at(double depth, [int world = 0]) {
    final list = of(world);
    return list.lastWhere((z) => depth >= z.top, orElse: () => list.first);
  }

  String get hazardText => switch (hazard) {
        Hazard.aucun => tr('Aucun danger', 'No danger'),
        Hazard.oursins => tr('Oursins sur les bords : ils piquent (air perdu)', 'Sea urchins on the edges: they sting (you lose air)'),
        Hazard.courants => tr('Courants plongeants, bordés d\'oursins', 'Diving currents, lined with sea urchins'),
        Hazard.meduses => tr('Méduses : leur piqûre coûte de l\'air', 'Jellyfish: their sting costs air'),
        Hazard.anguilles => tr('Anguilles électriques : hameçon paralysé 1 s', 'Electric eels: hook paralyzed for 1 s'),
        Hazard.pression => tr('La pression : l\'air baisse plus vite', 'Pressure: air runs out faster'),
        Hazard.bulles => tr('Prédateurs en colère. Les bulles donnent 2 s d\'air', 'Angry predators. Bubbles give 2 s of air'),
        Hazard.algues => tr('Prédateurs en colère. Les algues te cachent', 'Angry predators. Kelp hides you'),
        Hazard.geysers => tr('Geysers : ils poussent, et annoncent les couloirs de lave', 'Geysers: they push you, and mark lava corridors'),
        Hazard.cendres => tr('Nuages de cendre : ils cachent des poissons rares', 'Ash clouds: they hide rare fish'),
        Hazard.lave => tr('Lave : la toucher coûte de l\'air', 'Lava: touching it costs air'),
        Hazard.meteores => tr('Météores : la tête pique, la queue t\'emmène', 'Meteors: the head stings, the tail takes you along'),
        Hazard.portails => tr('Portails : bleu, bien plus bas ; or, salle au trésor', 'Portals: blue, much deeper; gold, treasure room'),
        Hazard.eclipse => tr('Éclipses périodiques : valeur doublée dans le noir', 'Periodic eclipses: double value in the dark'),
        Hazard.trouNoir => tr('Trous noirs : tourne vite, ou tu es aspiré', 'Black holes: spin fast, or get sucked in'),
      };
}
