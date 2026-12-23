import 'species.dart';

/// Familles de boss : un cri chacune, qui sonne différemment d'un monde à l'autre
/// (fichiers assets/sounds/cri_<famille>_<monde>.flac, fabriqués par tool/make_sounds.py).
enum BossVoice { carapace, poisson, requin, baleine, tentacule, serpent, colosse, astre }

const _voices = <BossVoice, List<String>>{
  BossVoice.carapace: [
    'crabe', 'isopode_titan', 'anomalocaris', 'scorpion', 'jaekelopterus', 'crabe_volcan', 'homard_braise',
    'tortue_caldeira', 'crabe_yeti_ab', 'crabe_cancer',
  ],
  BossVoice.poisson: ['dorade', 'barracuda', 'espadon', 'dorado_ab'],
  BossVoice.requin: [
    'requin', 'grande_gueule', 'dunkleosteus', 'helicoprion', 'megalodon', 'requin_obsidienne', 'requin_eclipse',
  ],
  BossVoice.baleine: [
    'orque', 'baleine', 'cachalot_ab', 'shastasaurus', 'narval_comete', 'baleine_galactique', 'delphinus_ab',
  ],
  BossVoice.tentacule: [
    'calmar', 'kraken', 'calmar_colossal', 'orthocone', 'parapuzosia', 'kraken_lave', 'pieuvre_astrolabe',
    'calmar_quasar',
  ],
  BossVoice.serpent: [
    'leviathan', 'jormungandr', 'archelon', 'liopleurodon', 'kronosaure', 'mosasaure', 'tylosaurus', 'predateur_x',
    'murene_fumeuse', 'hydre_soufre', 'ignis_leviathan', 'cerbere_cheminees', 'wyrm_magma', 'typhon',
    'hydre_constellation', 'dragon_cosmos', 'hydrus_ab', 'ouroboros_ab',
  ],
  BossVoice.colosse: ['charybde', 'thalassa', 'raie_cendre', 'golem_orichalque', 'talos', 'surtr'],
  BossVoice.astre: ['meduse_aurore', 'raie_nebuleuse', 'capricorne_ab', 'cetus_ab'],
};

/// Mondes pour lesquels chaque famille a un cri enregistré (le premier sert de repli).
const _worlds = <BossVoice, List<int>>{
  BossVoice.carapace: [0, 1, 2, 3],
  BossVoice.poisson: [0, 3],
  BossVoice.requin: [0, 1, 2, 3],
  BossVoice.baleine: [0, 1, 3],
  BossVoice.tentacule: [0, 1, 2, 3],
  BossVoice.serpent: [0, 1, 2, 3],
  BossVoice.colosse: [0, 2],
  BossVoice.astre: [3],
};

/// Le fichier du cri de ce boss (sans extension).
String bossCry(Species s) {
  final id = s.id.replaceFirst('boss_', '');
  final voice = _voices.entries.firstWhere((e) => e.value.contains(id), orElse: () => _voices.entries.first).key;
  // Thalassa (préhistoire) reprend le colosse de la mer.
  final worlds = _worlds[voice]!;
  return 'cri_${voice.name}_${worlds.contains(s.world) ? s.world : worlds.first}';
}
