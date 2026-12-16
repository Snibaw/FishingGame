import 'dart:ui';

/// Les cinq zones de la mer, chacune avec son ambiance, son danger et son boss.
enum Hazard { aucun, oursins, courants, meduses, anguilles }

enum Zone {
  lagon('Le lagon', 0, 40, Hazard.aucun, 'boss_dorade', Color(0xFF1E8FB5)),
  recif('Le récif', 40, 100, Hazard.oursins, 'boss_barracuda', Color(0xFF0E6C8C)),
  grandBleu('Le grand bleu', 100, 200, Hazard.courants, 'boss_espadon', Color(0xFF06345C)),
  crepuscule('Le crépuscule', 200, 350, Hazard.meduses, 'boss_calmar', Color(0xFF021A33)),
  abysses('Les abysses', 350, 100000, Hazard.anguilles, 'boss_leviathan', Color(0xFF010A16));

  const Zone(this.label, this.top, this.bottom, this.hazard, this.bossId, this.color);

  final String label;
  final double top, bottom;
  final Hazard hazard;
  final String bossId;
  final Color color;

  /// Profondeur où le boss attend : le fond de la zone (500 m pour les abysses).
  double get bossDepth => this == abysses ? 500 : bottom;

  static Zone at(double depth) => values.lastWhere((z) => depth >= z.top, orElse: () => lagon);

  String get hazardText => switch (hazard) {
        Hazard.aucun => 'Aucun danger',
        Hazard.oursins => 'Oursins sur les bords : ils piquent (air perdu)',
        Hazard.courants => 'Courants qui déportent l\'hameçon',
        Hazard.meduses => 'Méduses : leur piqûre coûte de l\'air',
        Hazard.anguilles => 'Anguilles électriques : hameçon paralysé 1 s',
      };
}
