import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Une version plus récente publiée sur GitHub (Releases).
class NewVersion {
  const NewVersion(this.build, this.url, this.notes);
  final int build;
  final String url, notes;
}

/// Vérifie s'il existe une version plus récente que celle installée.
/// Seulement pour l'APK des Releases : la version Play Store se met à jour toute seule.
class Updates {
  static const _installed = int.fromEnvironment('BUILD', defaultValue: 0);
  static const _fromStore = String.fromEnvironment('STORE') == 'play';
  static const _skipKey = 'update_skipped';

  static Future<NewVersion?> check() async {
    if (kIsWeb || !Platform.isAndroid || _fromStore || _installed == 0) return null;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
      final req = await client.getUrl(Uri.parse('https://api.github.com/repos/Snibaw/FishingGame/releases/latest'));
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      req.headers.set(HttpHeaders.userAgentHeader, 'FishingEvolved');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      client.close();
      final tag = j['tag_name'] as String? ?? '';
      final n = int.tryParse(tag.replaceFirst('build-', '')) ?? 0;
      if (n <= _installed) return null;
      // « Plus tard » : on ne redemande pas pour cette version, seulement pour une suivante.
      final prefs = await SharedPreferences.getInstance();
      if ((prefs.getInt(_skipKey) ?? 0) >= n) return null;
      final body = (j['body'] as String? ?? '').split('\n').where((l) => l.trim().isNotEmpty && !l.startsWith('Co-Authored') && !l.startsWith('Claude-Session')).take(6).join('\n');
      return NewVersion(n, j['html_url'] as String? ?? 'https://github.com/Snibaw/FishingGame/releases/latest', body);
    } catch (_) {
      return null;
    }
  }

  static Future<void> skip(int build) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_skipKey, build);
  }
}
