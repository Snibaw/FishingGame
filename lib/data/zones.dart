import 'dart:ui';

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
  lagon('Le lagon', 0, 40, Hazard.aucun, 'boss_dorade', Color(0xFF1E8FB5)),
  recif('Le récif', 40, 100, Hazard.oursins, 'boss_barracuda', Color(0xFF0E6C8C)),
  grandBleu('Le grand bleu', 100, 200, Hazard.courants, 'boss_espadon', Color(0xFF06345C)),
  crepuscule('Le crépuscule', 200, 350, Hazard.meduses, 'boss_calmar', Color(0xFF021A33)),
  abysses('Les abysses', 350, 600, Hazard.anguilles, 'boss_baleine', Color(0xFF010A16)),
  fosse('La fosse', 600, 1000, Hazard.pression, 'boss_kraken', Color(0xFF00040A)),
  plaineAbyssale('La plaine abyssale', 1000, 1500, Hazard.pression, 'boss_cachalot_ab', Color(0xFF01060E)),
  fosseHadale('La fosse hadale', 1500, 100000, Hazard.pression, 'boss_charybde', Color(0xFF000205)),

  // --- Monde 2 : la mer préhistorique ---
  primitives('Les eaux primitives', 0, 40, Hazard.aucun, 'boss_anomalocaris', Color(0xFF2E9E86), world: 1),
  lysDeMer('La forêt de lys de mer', 40, 100, Hazard.algues, 'boss_scorpion', Color(0xFF1C7A66), world: 1),
  cuirassee('La mer cuirassée', 100, 200, Hazard.bulles, 'boss_orthocone', Color(0xFF0F5248), world: 1),
  reptiles('Le lagon des reptiles', 200, 350, Hazard.algues, 'boss_kronosaure', Color(0xFF083531), world: 1),
  cimetiere('Le cimetière des géants', 350, 600, Hazard.bulles, 'boss_helicoprion', Color(0xFF041D1B), world: 1),
  primordiale('La fosse primordiale', 600, 1000, Hazard.bulles, 'boss_megalodon', Color(0xFF010C0B), world: 1),
  abyssesCambrien('Les abysses du Cambrien', 1000, 1500, Hazard.algues, 'boss_jaekelopterus', Color(0xFF010808), world: 1),
  berceauPrimordial('Le berceau primordial', 1500, 100000, Hazard.bulles, 'boss_thalassa', Color(0xFF000404), world: 1),

  // --- Monde 3 : les mers volcaniques ---
  eauxSoufrees('Les eaux soufrées', 0, 40, Hazard.aucun, 'boss_homard_braise', Color(0xFFC97B2E), world: 2),
  recifsBasalte('Les récifs de basalte', 40, 100, Hazard.geysers, 'boss_murene_fumeuse', Color(0xFF9C4B26), world: 2),
  chemineesNoires('Les cheminées noires', 100, 200, Hazard.cendres, 'boss_tortue_caldeira', Color(0xFF6B2D1F), world: 2),
  ruinesOrichalque('Les ruines d\'orichalque', 200, 350, Hazard.geysers, 'boss_requin_obsidienne', Color(0xFF4F221A), world: 2),
  failleMagma('La faille de magma', 350, 600, Hazard.lave, 'boss_hydre_soufre', Color(0xFF331410), world: 2),
  coeurVolcan('Le cœur du volcan', 600, 1000, Hazard.lave, 'boss_ignis_leviathan', Color(0xFF1A0706), world: 2),
  chambreMagmatique('La chambre magmatique', 1000, 1500, Hazard.geysers, 'boss_crabe_yeti_ab', Color(0xFF140504), world: 2),
  forgeNoyau('La forge du noyau', 1500, 100000, Hazard.lave, 'boss_surtr', Color(0xFF0A0202), world: 2),

  // --- Monde 4 : la mer astrale ---
  surfaceAurore('La surface d\'aurore', 0, 40, Hazard.aucun, 'boss_crabe_cancer', Color(0xFF3F51B5), world: 3),
  merCometes('La mer de comètes', 40, 100, Hazard.meteores, 'boss_narval_comete', Color(0xFF31358C), world: 3),
  nebuleuseViolette('La nébuleuse violette', 100, 200, Hazard.portails, 'boss_raie_nebuleuse', Color(0xFF4A2570), world: 3),
  merConstellations('La mer des constellations', 200, 350, Hazard.meteores, 'boss_hydre_constellation', Color(0xFF281A55), world: 3),
  merEclipse('La mer d\'éclipse', 350, 600, Hazard.eclipse, 'boss_calmar_quasar', Color(0xFF150E36), world: 3),
  horizonEvenements('L\'horizon des événements', 600, 1000, Hazard.trouNoir, 'boss_baleine_galactique', Color(0xFF070516), world: 3),
  videIntergalactique('Le vide intergalactique', 1000, 1500, Hazard.meteores, 'boss_dorado_ab', Color(0xFF04030E), world: 3),
  aubeCosmos('L\'aube du cosmos', 1500, 100000, Hazard.trouNoir, 'boss_ouroboros_ab', Color(0xFF020108), world: 3);

  const Zone(this.label, this.top, this.bottom, this.hazard, this.bossId, this.color, {this.world = 0});

  /// Monde de la zone (0 mer, 1 préhistoire, 2 volcanique, 3 astrale).
  final int world;

  /// Les zones d'un monde, de la surface au fond.
  static List<Zone> of(int world) => values.where((z) => z.world == world).toList();

  final String label;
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
        Hazard.aucun => 'Aucun danger',
        Hazard.oursins => 'Oursins sur les bords : ils piquent (air perdu)',
        Hazard.courants => 'Courants qui déportent l\'hameçon',
        Hazard.meduses => 'Méduses : leur piqûre coûte de l\'air',
        Hazard.anguilles => 'Anguilles électriques : hameçon paralysé 1 s',
        Hazard.pression => 'La pression : l\'air baisse plus vite',
        Hazard.bulles => 'Bulles de gaz qui remontent l\'hameçon',
        Hazard.algues => 'Algues géantes qui ralentissent l\'hameçon',
        Hazard.geysers => 'Geysers de vapeur : déportent et chauffent la ligne',
        Hazard.cendres => 'Nuages de cendre : réduisent la visibilité',
        Hazard.lave => 'Coulées de lave : surchauffent la ligne',
        Hazard.meteores => 'Micro-météores rapides en diagonale',
        Hazard.portails => 'Portails stellaires qui téléportent l\'hameçon',
        Hazard.eclipse => 'Éclipses périodiques : valeur doublée dans le noir',
        Hazard.trouNoir => 'Mini-trous noirs qui attirent l\'hameçon',
      };
}
