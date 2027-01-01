import 'dart:convert';

import 'dive_slip_app.dart' if (dart.library.js_interop) 'dive_slip_web.dart';

export 'dive_slip_app.dart' if (dart.library.js_interop) 'dive_slip_web.dart' show keepsSlip;

/// La pêche en cours, gardée sur le site seulement : Safari peut fermer la page et la recharger au milieu d'une
/// plongée (mémoire). L'accueil la reprend au retour (home_screen.dart), là où elle en était (lib/game/dive_resume.dart).
///
/// Écrite à chaque changement, effacée quand la pêche se termine, de quelque façon que ce soit. Chaque écran de
/// plongée la marque à son nom : ouverte dans un deuxième onglet, la pêche change de main et la première ne rapporte
/// plus rien.
class DiveSlip {
  static Map<String, dynamic>? read() {
    try {
      final text = readSlip();
      return text == null ? null : jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Prend la main, sans toucher à ce qui est gardé si la pêche est reprise.
  static void claim(String owner, {required bool resumed}) => writeSlip(jsonEncode({if (resumed) ...?read(), 'qui': owner}));

  static bool owns(String owner) => !keepsSlip || read()?['qui'] == owner;

  static void write(String owner, Map<String, dynamic> header, Map<String, dynamic>? state) =>
      writeSlip(jsonEncode({...header, 'etat': state, 'qui': owner}));

  static void clear() => removeSlip();
}
