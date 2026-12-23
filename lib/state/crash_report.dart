import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online.dart';
import 'updates.dart';

/// Android garde la raison de la dernière fermeture brutale du jeu (plantage, blocage, mémoire pleine).
/// Au lancement suivant, elle part toute seule au tableau de bord, avec les messages de « Nous écrire ».
class CrashReport {
  static const _channel = MethodChannel('fishing/plantage');
  static const _seenKey = 'plantage_vu';

  static bool get _on => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Ce que fait le jeu en ce moment : Android le rend avec le rapport si le jeu s'arrête là.
  static void note(String doing) {
    if (!_on) return;
    _channel.invokeMethod<void>('note', '$buildNumber $doing').then((_) {}, onError: (_) {});
  }

  static Future<void> send() async {
    if (!_on || !Online.enabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final exits = await _channel.invokeListMethod<Map<Object?, Object?>>('exits', prefs.getInt(_seenKey) ?? 0) ?? const [];
      // Les trois plus récentes suffisent, envoyées dans l'ordre : au premier échec, la suite attend le prochain lancement.
      for (final e in exits.take(3).toList().reversed) {
        final at = e['at'] as int;
        final report = '[Plantage automatique] ${e['reason']}, le ${DateTime.fromMillisecondsSinceEpoch(at).toIso8601String()}\n'
            'En cours : ${e['doing']}\n${e['details']}';
        await Online.instance.call('POST', 'request', {
          'message': report.length > 2000 ? report.substring(0, 2000) : report,
          'version': buildNumber,
          'device': Online.deviceName,
        });
        await prefs.setInt(_seenKey, at);
      }
    } catch (_) {}
  }
}
