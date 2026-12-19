import 'dart:ui';

/// Les zones de chaque monde, chacune avec son ambiance, son danger et son boss.
/// Monde 0 : la mer. Monde 1 : la mer préhistorique (bulles de gaz et algues géantes).
enum Hazard { aucun, oursins, courants, meduses, anguilles, pression, bulles, algues }

enum Zone {
  lagon('Le lagon', 0, 40, Hazard.aucun, 'boss_dorade', Color(0xFF1E8FB5)),
  recif('Le récif', 40, 100, Hazard.oursins, 'boss_barracuda', Color(0xFF0E6C8C)),
  grandBleu('Le grand bleu', 100, 200, Hazard.courants, 'boss_espadon', Color(0xFF06345C)),
  crepuscule('Le crépuscule', 200, 350, Hazard.meduses, 'boss_calmar', Color(0xFF021A33)),
  abysses('Les abysses', 350, 600, Hazard.anguilles, 'boss_baleine', Color(0xFF010A16)),
  fosse('La fosse', 600, 100000, Hazard.pression, 'boss_kraken', Color(0xFF00040A)),

  // --- Monde 2 : la mer préhistorique ---
  primitives('Les eaux primitives', 0, 40, Hazard.aucun, 'boss_anomalocaris', Color(0xFF2E9E86), world: 1),
  lysDeMer('La forêt de lys de mer', 40, 100, Hazard.algues, 'boss_scorpion', Color(0xFF1C7A66), world: 1),
  cuirassee('La mer cuirassée', 100, 200, Hazard.bulles, 'boss_orthocone', Color(0xFF0F5248), world: 1),
  reptiles('Le lagon des reptiles', 200, 350, Hazard.algues, 'boss_kronosaure', Color(0xFF083531), world: 1),
  cimetiere('Le cimetière des géants', 350, 600, Hazard.bulles, 'boss_helicoprion', Color(0xFF041D1B), world: 1),
  primordiale('La fosse primordiale', 600, 100000, Hazard.bulles, 'boss_megalodon', Color(0xFF010C0B), world: 1);

  const Zone(this.label, this.top, this.bottom, this.hazard, this.bossId, this.color, {this.world = 0});

  /// Monde de la zone (0 : la mer, 1 : la mer préhistorique).
  final int world;

  /// Les zones d'un monde, de la surface au fond.
  static List<Zone> of(int world) => values.where((z) => z.world == world).toList();

  final String label;
  final double top, bottom;
  final Hazard hazard;
  final String bossId;
  final Color color;

  /// Profondeur max affichée (la fosse n'a pas de fond).
  bool get bottomless => this == fosse || this == primordiale;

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
      };
}
