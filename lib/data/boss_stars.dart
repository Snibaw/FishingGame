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
  const BossResult(this.id, {required this.won, required this.errors, required this.seconds});
  final String id;
  final bool won;
  final int errors;
  final double seconds;

  /// Étoiles méritées par ce combat, une par bit.
  int get stars => !won
      ? 0
      : BossStar.beaten.bit | (errors == 0 ? BossStar.clean.bit : 0) | (seconds <= (bossPar[id] ?? 30) ? BossStar.fast.bit : 0);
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
  'boss_baleine': 2.6,
  'boss_leviathan': 2.6,
  'boss_kraken': 2.6,
  'boss_cachalot_ab': 1.8,
  'boss_grande_gueule': 0.9,
  'boss_calmar_colossal': 1.15,
  'boss_jormungandr': 1.1,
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
  'boss_crabe_volcan': 1.2,
  'boss_homard_braise': 1.25,
  'boss_murene_fumeuse': 1.2,
  'boss_tortue_caldeira': 1.6,
  'boss_raie_cendre': 1.4,
  'boss_golem_orichalque': 1.4,
  'boss_requin_obsidienne': 1.4,
  'boss_hydre_soufre': 1.3,
  'boss_kraken_lave': 1.35,
  'boss_ignis_leviathan': 1.4,
  'boss_crabe_yeti_ab': 1.3,
  'boss_cerbere_cheminees': 1.35,
  'boss_talos': 1.4,
  'boss_wyrm_magma': 1.4,
  'boss_surtr': 1.25,
  // Mer astrale
  'boss_meduse_aurore': 1.4,
  'boss_crabe_cancer': 1.4,
  'boss_narval_comete': 1.2,
  'boss_raie_nebuleuse': 1.8,
  'boss_pieuvre_astrolabe': 1.1,
  'boss_requin_eclipse': 1.3,
  'boss_hydre_constellation': 1.05,
  'boss_calmar_quasar': 1.2,
  'boss_dragon_cosmos': 1.3,
  'boss_dorado_ab': 1.1,
  'boss_capricorne_ab': 1.1,
  'boss_cetus_ab': 1.35,
  'boss_hydrus_ab': 1.25,
  'boss_ouroboros_ab': 1.2,
};

int bossParOf(Species s) => bossPar[s.id] ?? 30;

/// Secondes à ne pas dépasser pour l'étoile de vitesse. Mesuré avec le joueur automatique de
/// test/bosses_test.dart, qui réagit comme une main ordinaire, plus un cinquième.
const bossPar = <String, int>{
  // Mer
  'boss_crabe': 20,
  'boss_dorade': 20,
  'boss_barracuda': 25,
  'boss_requin': 20,
  'boss_espadon': 25,
  'boss_orque': 30,
  'boss_calmar': 25,
  'boss_baleine': 25,
  'boss_leviathan': 30,
  'boss_kraken': 30,
  'boss_cachalot_ab': 25,
  'boss_grande_gueule': 40,
  'boss_calmar_colossal': 35,
  'boss_isopode_titan': 30,
  'boss_jormungandr': 35,
  'boss_charybde': 30,
  // Mer préhistorique
  'boss_anomalocaris': 45,
  'boss_scorpion': 35,
  'boss_dunkleosteus': 30,
  'boss_orthocone': 30,
  'boss_archelon': 30,
  'boss_liopleurodon': 30,
  'boss_kronosaure': 25,
  'boss_helicoprion': 35,
  'boss_mosasaure': 30,
  'boss_megalodon': 25,
  'boss_jaekelopterus': 50,
  'boss_tylosaurus': 40,
  'boss_parapuzosia': 35,
  'boss_shastasaurus': 30,
  'boss_predateur_x': 35,
  'boss_thalassa': 40,
  // Mers volcaniques
  'boss_crabe_volcan': 40,
  'boss_homard_braise': 35,
  'boss_murene_fumeuse': 40,
  'boss_tortue_caldeira': 25,
  'boss_raie_cendre': 30,
  'boss_golem_orichalque': 30,
  'boss_requin_obsidienne': 30,
  'boss_hydre_soufre': 35,
  'boss_kraken_lave': 30,
  'boss_ignis_leviathan': 30,
  'boss_crabe_yeti_ab': 35,
  'boss_cerbere_cheminees': 30,
  'boss_talos': 30,
  'boss_wyrm_magma': 30,
  'boss_typhon': 50,
  'boss_surtr': 40,
  // Mer astrale
  'boss_meduse_aurore': 30,
  'boss_crabe_cancer': 30,
  'boss_narval_comete': 30,
  'boss_raie_nebuleuse': 35,
  'boss_pieuvre_astrolabe': 40,
  'boss_requin_eclipse': 30,
  'boss_hydre_constellation': 30,
  'boss_calmar_quasar': 40,
  'boss_dragon_cosmos': 35,
  'boss_baleine_galactique': 45,
  'boss_dorado_ab': 40,
  'boss_delphinus_ab': 45,
  'boss_capricorne_ab': 40,
  'boss_cetus_ab': 30,
  'boss_hydrus_ab': 35,
  'boss_ouroboros_ab': 35,
};
