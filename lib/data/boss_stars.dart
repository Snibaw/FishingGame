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

int bossParOf(Species s) => bossPar[s.id] ?? 30;

/// Secondes à ne pas dépasser pour l'étoile de vitesse. Mesuré avec le joueur automatique de
/// test/bosses_test.dart, qui réagit comme une main ordinaire, plus un cinquième.
const bossPar = <String, int>{
  // Mer
  'boss_crabe': 20,
  'boss_dorade': 15,
  'boss_barracuda': 20,
  'boss_requin': 15,
  'boss_espadon': 20,
  'boss_orque': 50,
  'boss_calmar': 15,
  'boss_baleine': 15,
  'boss_leviathan': 15,
  'boss_kraken': 15,
  'boss_cachalot_ab': 20,
  'boss_grande_gueule': 15,
  'boss_calmar_colossal': 20,
  'boss_isopode_titan': 30,
  'boss_jormungandr': 30,
  'boss_charybde': 30,
  // Mer préhistorique
  'boss_anomalocaris': 35,
  'boss_scorpion': 35,
  'boss_dunkleosteus': 30,
  'boss_orthocone': 20,
  'boss_archelon': 25,
  'boss_liopleurodon': 25,
  'boss_kronosaure': 20,
  'boss_helicoprion': 25,
  'boss_mosasaure': 25,
  'boss_megalodon': 20,
  'boss_jaekelopterus': 45,
  'boss_tylosaurus': 35,
  'boss_parapuzosia': 30,
  'boss_shastasaurus': 20,
  'boss_predateur_x': 25,
  'boss_thalassa': 30,
  // Mers volcaniques
  'boss_crabe_volcan': 35,
  'boss_homard_braise': 30,
  'boss_murene_fumeuse': 35,
  'boss_tortue_caldeira': 15,
  'boss_raie_cendre': 20,
  'boss_golem_orichalque': 25,
  'boss_requin_obsidienne': 25,
  'boss_hydre_soufre': 30,
  'boss_kraken_lave': 25,
  'boss_ignis_leviathan': 25,
  'boss_crabe_yeti_ab': 30,
  'boss_cerbere_cheminees': 25,
  'boss_talos': 25,
  'boss_wyrm_magma': 25,
  'boss_typhon': 50,
  'boss_surtr': 35,
  // Mer astrale
  'boss_meduse_aurore': 25,
  'boss_crabe_cancer': 25,
  'boss_narval_comete': 35,
  'boss_raie_nebuleuse': 15,
  'boss_pieuvre_astrolabe': 45,
  'boss_requin_eclipse': 20,
  'boss_hydre_constellation': 30,
  'boss_calmar_quasar': 30,
  'boss_dragon_cosmos': 35,
  'boss_baleine_galactique': 60,
  'boss_dorado_ab': 40,
  'boss_delphinus_ab': 45,
  'boss_capricorne_ab': 45,
  'boss_cetus_ab': 30,
  'boss_hydrus_ab': 35,
  'boss_ouroboros_ab': 40,
};
