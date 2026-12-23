import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online.dart';
import 'updates.dart';

/// Boîte noire du jeu : les dernières actions et la situation en cours, gardées côté Android. Si le jeu s'arrête
/// brutalement (plantage, blocage, mémoire pleine), tout part au tableau de bord au lancement suivant.
/// Uniquement des informations sur la partie en cours et l'appareil, rien de personnel.
class CrashReport {
  static const _channel = MethodChannel('fishing/plantage');
  static const _seenKey = 'plantage_vu';

  /// Ce que le serveur accepte pour un rapport (server/src/index.js).
  static const _maxLength = 8000;
  static const _maxEvents = 30;

  static final List<String> _events = [];
  static String _now = '';

  static bool get _on => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Une action du joueur ou un moment du jeu, gardé avec son heure.
  static void event(String what) {
    if (!_on) return;
    final t = DateTime.now().toIso8601String().substring(11, 19);
    _events.add('$t $what');
    if (_events.length > _maxEvents) _events.removeAt(0);
    _write('$buildNumber $what');
  }

  /// La situation du moment (plongée en cours), remplacée à chaque appel.
  static void now(String state) {
    if (!_on) return;
    _now = state;
    _write(null);
  }

  // Android garde le texte et l'écrit à part du jeu : la plongée n'attend rien.
  static void _write(String? short) {
    _channel.invokeMethod<void>('journal', {
      'short': short,
      'text': 'Build $buildNumber\n$_now\n${_events.reversed.join('\n')}',
    }).then((_) {}, onError: (_) {});
  }

  static bool _errorSent = false;

  /// Une erreur du jeu rattrapée en cours de partie : envoyée tout de suite, une seule fois par lancement.
  static Future<void> error(Object e, StackTrace stack, String doing) async {
    if (_errorSent || !Online.enabled) return;
    _errorSent = true;
    event('erreur en plongee');
    try {
      final report = '[Plantage automatique] erreur rattrapee en plongee\nEn cours : $doing\n$e\n$stack';
      await Online.instance.call('POST', 'request', {
        'message': report.length > _maxLength ? report.substring(0, _maxLength) : report,
        'version': buildNumber,
        'device': Online.deviceName,
      });
    } catch (_) {}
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
          'message': report.length > _maxLength ? report.substring(0, _maxLength) : report,
          'version': buildNumber,
          'device': Online.deviceName,
        });
        await prefs.setInt(_seenKey, at);
      }
    } catch (_) {}
  }
}
