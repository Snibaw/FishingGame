import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../lang.dart';

/// Une version plus récente publiée sur GitHub (Releases).
class NewVersion {
  const NewVersion(this.build, this.url, this.notes);
  final int build;

  /// Lien direct vers l'APK (sinon, la page de la version).
  final String url;
  final String notes;
}

/// Résultat d'une vérification : nouvelle version, à jour, ou la raison de l'échec.
class UpdateCheck {
  const UpdateCheck({this.version, this.error});
  final NewVersion? version;
  final String? error;
  bool get upToDate => version == null && error == null;
}

const String buildNumber = String.fromEnvironment('BUILD', defaultValue: 'dev');

/// Vérifie s'il existe une version plus récente que celle installée.
/// Seulement pour l'APK des Releases : la version Play Store se met à jour toute seule.
class Updates {
  static const installed = int.fromEnvironment('BUILD', defaultValue: 0);
  static const _fromStore = String.fromEnvironment('STORE') == 'play';
  static const _skipKey = 'update_skipped';

  static bool get fromStore => !kIsWeb && Platform.isAndroid && _fromStore;

  static bool get enabled => !kIsWeb && Platform.isAndroid && !_fromStore && installed > 0;

  /// Vérification lancée dès l'écran de démarrage, récupérée par l'accueil.
  static Future<UpdateCheck>? pending;

  /// Une plongée est en cours : la fenêtre attend le retour à la surface.
  static bool diving = false;

  static void start() {
    if (enabled) pending = check();
  }

  static Future<UpdateCheck> check() async {
    if (!enabled) return UpdateCheck(error: tr('Version Play Store : elle se met à jour toute seule.', 'Play Store version: it updates on its own.'));
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(Uri.parse('https://api.github.com/repos/Snibaw/FishingGame/releases/latest'));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'FishingEvolved');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return UpdateCheck(error: tr('GitHub ne répond pas (code ${res.statusCode}).', 'GitHub isn\'t responding (code ${res.statusCode}).'));
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final tag = j['tag_name'] as String? ?? '';
      final n = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
      if (n <= installed) return const UpdateCheck();
      final apk = (j['assets'] as List? ?? [])
          .cast<Map<String, dynamic>>()
          .where((a) => (a['name'] as String? ?? '').endsWith('.apk'))
          .map((a) => a['browser_download_url'] as String?)
          .firstOrNull;
      final body = (j['body'] as String? ?? '')
          .split('\n')
          .where((l) => l.trim().isNotEmpty && !l.startsWith('Co-Authored') && !l.startsWith('Claude-Session'))
          .take(6)
          .join('\n');
      return UpdateCheck(
          version: NewVersion(n, apk ?? j['html_url'] as String? ?? 'https://github.com/Snibaw/FishingGame/releases/latest', body));
    } on SocketException {
      return UpdateCheck(error: tr('Pas de connexion internet.', 'No internet connection.'));
    } catch (e) {
      return UpdateCheck(error: tr('Vérification impossible pour le moment.', 'Can\'t check right now.'));
    } finally {
      client.close();
    }
  }

  /// « Plus tard » : on ne redemande pas pour cette version, seulement pour une suivante.
  static Future<bool> skipped(int build) async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getInt(_skipKey) ?? 0) >= build;
  }

  static Future<void> skip(int build) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_skipKey, build);
  }
}
