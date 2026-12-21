import 'dart:ui';

import '../lang.dart';

/// Les zones de chaque monde, chacune avec son ambiance, son danger et son boss.
/// Monde 0 : la mer.
/// Monde 1 : la mer préhistorique (bulles de gaz et algues géantes).
/// Monde 2 : les mers volcaniques (geysers, cendres, lave et chaleur).
/// Monde 3 : la mer astrale (météores, portails, éclipses et trous noirs).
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
  lagon(Tr('Le lagon', 'The Lagoon'), 0, 40, Hazard.aucun, 'boss_dorade', Color(0xFF1E8FB5)),
  recif(Tr('Le récif', 'The Reef'), 40, 100, Hazard.oursins, 'boss_barracuda', Color(0xFF0E6C8C)),
  grandBleu(Tr('Le grand bleu', 'The Big Blue'), 100, 200, Hazard.courants, 'boss_espadon', Color(0xFF06345C)),
  crepuscule(Tr('Le crépuscule', 'The Twilight'), 200, 350, Hazard.meduses, 'boss_calmar', Color(0xFF021A33)),
  abysses(Tr('Les abysses', 'The Abyss'), 350, 600, Hazard.anguilles, 'boss_baleine', Color(0xFF010A16)),
  fosse(Tr('La fosse', 'The Trench'), 600, 1000, Hazard.pression, 'boss_kraken', Color(0xFF00040A)),
  plaineAbyssale(Tr('La plaine abyssale', 'The Abyssal Plain'), 1000, 1500, Hazard.pression, 'boss_cachalot_ab', Color(0xFF01060E)),
  fosseHadale(Tr('La fosse hadale', 'The Hadal Trench'), 1500, 100000, Hazard.pression, 'boss_charybde', Color(0xFF000205)),

  // --- Monde 2 : la mer préhistorique ---
  primitives(Tr('Les eaux primitives', 'The Primitive Waters'), 0, 40, Hazard.aucun, 'boss_anomalocaris', Color(0xFF2E9E86), world: 1),
  lysDeMer(Tr('La forêt de lys de mer', 'The Sea Lily Forest'), 40, 100, Hazard.algues, 'boss_scorpion', Color(0xFF1C7A66), world: 1),
  cuirassee(Tr('La mer cuirassée', 'The Armored Sea'), 100, 200, Hazard.bulles, 'boss_orthocone', Color(0xFF0F5248), world: 1),
  reptiles(Tr('Le lagon des reptiles', 'The Reptile Lagoon'), 200, 350, Hazard.algues, 'boss_kronosaure', Color(0xFF083531), world: 1),
  cimetiere(Tr('Le cimetière des géants', 'The Graveyard of Giants'), 350, 600, Hazard.bulles, 'boss_helicoprion', Color(0xFF041D1B), world: 1),
  primordiale(Tr('La fosse primordiale', 'The Primordial Trench'), 600, 1000, Hazard.bulles, 'boss_megalodon', Color(0xFF010C0B), world: 1),
  abyssesCambrien(Tr('Les abysses du Cambrien', 'The Cambrian Abyss'), 1000, 1500, Hazard.algues, 'boss_jaekelopterus', Color(0xFF010808), world: 1),
  berceauPrimordial(Tr('Le berceau primordial', 'The Primordial Cradle'), 1500, 100000, Hazard.bulles, 'boss_thalassa', Color(0xFF000404), world: 1),

  // --- Monde 3 : les mers volcaniques ---
  eauxSoufrees(Tr('Les eaux soufrées', 'The Sulfur Waters'), 0, 40, Hazard.aucun, 'boss_homard_braise', Color(0xFFC97B2E), world: 2),
  recifsBasalte(Tr('Les récifs de basalte', 'The Basalt Reefs'), 40, 100, Hazard.geysers, 'boss_murene_fumeuse', Color(0xFF9C4B26), world: 2),
  chemineesNoires(Tr('Les cheminées noires', 'The Black Smokers'), 100, 200, Hazard.cendres, 'boss_tortue_caldeira', Color(0xFF6B2D1F), world: 2),
  ruinesOrichalque(Tr('Les ruines d\'orichalque', 'The Orichalcum Ruins'), 200, 350, Hazard.geysers, 'boss_requin_obsidienne', Color(0xFF4F221A), world: 2),
  failleMagma(Tr('La faille de magma', 'The Magma Rift'), 350, 600, Hazard.lave, 'boss_hydre_soufre', Color(0xFF331410), world: 2),
  coeurVolcan(Tr('Le cœur du volcan', 'The Heart of the Volcano'), 600, 1000, Hazard.lave, 'boss_ignis_leviathan', Color(0xFF1A0706), world: 2),
  chambreMagmatique(Tr('La chambre magmatique', 'The Magma Chamber'), 1000, 1500, Hazard.geysers, 'boss_crabe_yeti_ab', Color(0xFF140504), world: 2),
  forgeNoyau(Tr('La forge du noyau', 'The Core Forge'), 1500, 100000, Hazard.lave, 'boss_surtr', Color(0xFF0A0202), world: 2),

  // --- Monde 4 : la mer astrale ---
  surfaceAurore(Tr('La surface d\'aurore', 'The Aurora Surface'), 0, 40, Hazard.aucun, 'boss_crabe_cancer', Color(0xFF3F51B5), world: 3),
  merCometes(Tr('La mer de comètes', 'The Sea of Comets'), 40, 100, Hazard.meteores, 'boss_narval_comete', Color(0xFF31358C), world: 3),
  nebuleuseViolette(Tr('La nébuleuse violette', 'The Violet Nebula'), 100, 200, Hazard.portails, 'boss_raie_nebuleuse', Color(0xFF4A2570), world: 3),
  merConstellations(Tr('La mer des constellations', 'The Sea of Constellations'), 200, 350, Hazard.meteores, 'boss_hydre_constellation', Color(0xFF281A55), world: 3),
  merEclipse(Tr('La mer d\'éclipse', 'The Eclipse Sea'), 350, 600, Hazard.eclipse, 'boss_calmar_quasar', Color(0xFF150E36), world: 3),
  horizonEvenements(Tr('L\'horizon des événements', 'The Event Horizon'), 600, 1000, Hazard.trouNoir, 'boss_baleine_galactique', Color(0xFF070516), world: 3),
  videIntergalactique(Tr('Le vide intergalactique', 'The Intergalactic Void'), 1000, 1500, Hazard.meteores, 'boss_dorado_ab', Color(0xFF04030E), world: 3),
  aubeCosmos(Tr('L\'aube du cosmos', 'The Dawn of the Cosmos'), 1500, 100000, Hazard.trouNoir, 'boss_ouroboros_ab', Color(0xFF020108), world: 3);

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
        Hazard.courants => tr('Courants qui déportent l\'hameçon', 'Currents that push the hook sideways'),
        Hazard.meduses => tr('Méduses : leur piqûre coûte de l\'air', 'Jellyfish: their sting costs air'),
        Hazard.anguilles => tr('Anguilles électriques : hameçon paralysé 1 s', 'Electric eels: hook paralyzed for 1 s'),
        Hazard.pression => tr('La pression : l\'air baisse plus vite', 'Pressure: air runs out faster'),
        Hazard.bulles => tr('Bulles de gaz qui remontent l\'hameçon', 'Gas bubbles that push the hook up'),
        Hazard.algues => tr('Algues géantes qui ralentissent l\'hameçon', 'Giant kelp that slows the hook'),
        Hazard.geysers => tr('Geysers de vapeur : déportent et chauffent la ligne', 'Steam geysers: push and heat the line'),
        Hazard.cendres => tr('Nuages de cendre : réduisent la visibilité', 'Ash clouds: reduce visibility'),
        Hazard.lave => tr('Coulées de lave : surchauffent la ligne', 'Lava flows: overheat the line'),
        Hazard.meteores => tr('Micro-météores rapides en diagonale', 'Fast diagonal micro-meteors'),
        Hazard.portails => tr('Portails stellaires qui téléportent l\'hameçon', 'Star portals that teleport the hook'),
        Hazard.eclipse => tr('Éclipses périodiques : valeur doublée dans le noir', 'Periodic eclipses: double value in the dark'),
        Hazard.trouNoir => tr('Mini-trous noirs qui attirent l\'hameçon', 'Mini black holes that pull the hook in'),
      };
}
