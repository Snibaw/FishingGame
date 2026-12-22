import 'species.dart' show Species;

/// Les trois étoiles d'un boss. Chacune se gagne une seule fois et reste à l'ascension. On équilibre ici.
enum BossStar {
  beaten(25),
  clean(50),
  fast(50);

  const BossStar(this.pearls);

  /// Perles offertes la première fois.
  final int pearls;

  int get bit => 1 << index;
}

/// Ce qu'a donné un combat de boss.
class BossResult {
  const BossResult(this.id, {required this.won, required this.errors, required this.seconds, this.apex = false, this.rescued = false});
  final String id;
  final bool won, apex;

  /// Une Seconde chance a servi pendant le combat.
  final bool rescued;
  final int errors;
  final double seconds;

  /// Étoiles méritées par ce combat, une par bit.
  int get stars => !won
      ? 0
      : BossStar.beaten.bit | (errors == 0 ? BossStar.clean.bit : 0) | (seconds <= bossParOf(id, apex: apex) ? BossStar.fast.bit : 0);
}

int bossParOf(String id, {bool apex = false}) {
  final (normal, furious) = bossPar[id] ?? (30, 30);
  return apex ? furious : normal;
}

/// Endurance d'un boss : à 1,5, il faut une fois et demie plus de coups réussis pour remplir la barre.
/// C'est ici qu'on règle la durée d'un combat sans erreur. Un boss absent, ou un poisson, vaut 1.
double bossStaminaOf(Species s) => bossStamina[s.id] ?? 1;

const bossStamina = <String, double>{
  // Mer
  'boss_crabe': 0.75,
  'boss_dorade': 1.8,
  'boss_barracuda': 2.7,
  'boss_requin': 4.5,
  'boss_espadon': 3.5,
  'boss_orque': 2.5,
  'boss_calmar': 2.4,
  'boss_baleine': 3.1,
  'boss_leviathan': 3.1,
  'boss_kraken': 3.1,
  'boss_cachalot_ab': 1.8,
  'boss_grande_gueule': 1.2,
  'boss_calmar_colossal': 1.35,
  'boss_jormungandr': 1.3,
  'boss_charybde': 1.1,
  // Mer préhistorique
  'boss_anomalocaris': 1.1,
  'boss_scorpion': 1.25,
  'boss_dunkleosteus': 1.35,
  'boss_orthocone': 1.4,
  'boss_archelon': 1.35,
  'boss_liopleurodon': 1.35,
  'boss_kronosaure': 1.5,
  'boss_helicoprion': 1.35,
  'boss_mosasaure': 1.35,
  'boss_megalodon': 1.4,
  'boss_jaekelopterus': 1.1,
  'boss_tylosaurus': 1.2,
  'boss_parapuzosia': 1.3,
  'boss_shastasaurus': 1.5,
  'boss_predateur_x': 1.5,
  'boss_thalassa': 1.4,
  // Mers volcaniques
  'boss_crabe_volcan': 0.9,
  'boss_homard_braise': 0.95,
  'boss_murene_fumeuse': 1.05,
  'boss_tortue_caldeira': 1.4,
  'boss_raie_cendre': 1.25,
  'boss_golem_orichalque': 1.25,
  'boss_requin_obsidienne': 1.25,
  'boss_hydre_soufre': 1.0,
  'boss_kraken_lave': 1.2,
  'boss_ignis_leviathan': 1.25,
  'boss_crabe_yeti_ab': 1.15,
  'boss_cerbere_cheminees': 1.2,
  'boss_talos': 1.25,
  'boss_wyrm_magma': 1.25,
  'boss_typhon': 0.9,
  'boss_surtr': 1.1,
  // Mer astrale
  'boss_meduse_aurore': 1.0,
  'boss_crabe_cancer': 1.0,
  'boss_narval_comete': 1.0,
  'boss_raie_nebuleuse': 1.8,
  'boss_pieuvre_astrolabe': 1.1,
  'boss_requin_eclipse': 1.3,
  'boss_hydre_constellation': 1.05,
  'boss_calmar_quasar': 0.9,
  'boss_dragon_cosmos': 1.0,
  'boss_dorado_ab': 1.1,
  'boss_capricorne_ab': 1.1,
  'boss_cetus_ab': 1.2,
  'boss_hydrus_ab': 1.15,
  'boss_ouroboros_ab': 0.85,
};

/// Secondes à ne pas dépasser pour l'étoile de vitesse, en mode normal puis en Apex. Seul le combat compte : ni la
/// scène de colère, ni les explications, ni la prise à l'hameçon. Mesuré avec le joueur automatique de
/// test/bosses_test.dart, qui réagit comme une main ordinaire, avec de la marge. Une étoile gagnée reste acquise.
const bossPar = <String, (int, int)>{
  // Mer
  'boss_crabe': (20, 20),
  'boss_dorade': (21, 23),
  'boss_barracuda': (25, 30),
  'boss_requin': (20, 35),
  'boss_espadon': (25, 25),
  'boss_orque': (30, 30),
  'boss_calmar': (25, 34),
  'boss_baleine': (25, 34),
  'boss_leviathan': (30, 38),
  'boss_kraken': (30, 38),
  'boss_cachalot_ab': (26, 34),
  'boss_grande_gueule': (40, 40),
  'boss_calmar_colossal': (35, 35),
  'boss_isopode_titan': (30, 30),
  'boss_jormungandr': (35, 41),
  'boss_charybde': (30, 30),
  // Mer préhistorique
  'boss_anomalocaris': (45, 45),
  'boss_scorpion': (35, 36),
  'boss_dunkleosteus': (30, 30),
  'boss_orthocone': (30, 30),
  'boss_archelon': (31, 36),
  'boss_liopleurodon': (30, 30),
  'boss_kronosaure': (25, 25),
  'boss_helicoprion': (45, 55),
  'boss_mosasaure': (45, 50),
  'boss_megalodon': (40, 45),
  'boss_jaekelopterus': (50, 50),
  'boss_tylosaurus': (40, 40),
  'boss_parapuzosia': (35, 36),
  'boss_shastasaurus': (39, 43),
  'boss_predateur_x': (40, 45),
  'boss_thalassa': (44, 49),
  // Mers volcaniques
  'boss_crabe_volcan': (30, 33),
  'boss_homard_braise': (30, 31),
  'boss_murene_fumeuse': (35, 38),
  'boss_tortue_caldeira': (22, 22),
  'boss_raie_cendre': (27, 27),
  'boss_golem_orichalque': (31, 31),
  'boss_requin_obsidienne': (27, 30),
  'boss_hydre_soufre': (28, 28),
  'boss_kraken_lave': (27, 27),
  'boss_ignis_leviathan': (27, 27),
  'boss_crabe_yeti_ab': (31, 34),
  'boss_cerbere_cheminees': (28, 31),
  'boss_talos': (27, 30),
  'boss_wyrm_magma': (27, 27),
  'boss_typhon': (45, 45),
  'boss_surtr': (37, 51),
  // Mer astrale
  'boss_meduse_aurore': (18, 18),
  'boss_crabe_cancer': (18, 18),
  'boss_narval_comete': (18, 18),
  'boss_raie_nebuleuse': (37, 62),
  'boss_pieuvre_astrolabe': (40, 47),
  'boss_requin_eclipse': (30, 30),
  'boss_hydre_constellation': (30, 30),
  'boss_calmar_quasar': (38, 60),
  'boss_dragon_cosmos': (25, 25),
  'boss_baleine_galactique': (46, 66),
  'boss_dorado_ab': (22, 22),
  'boss_delphinus_ab': (35, 35),
  'boss_capricorne_ab': (28, 28),
  'boss_cetus_ab': (31, 65),
  'boss_hydrus_ab': (35, 48),
  'boss_ouroboros_ab': (55, 95),
};
