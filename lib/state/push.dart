import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/notifier.dart';
import '../lang.dart';
import 'online.dart';

/// Notifications envoyées par le serveur, Android seulement : messages d'équipage, messages privés, invitations en
/// coop. Le serveur trie selon les réglages. Sans les identifiants Firebase (android/…/Push.kt), rien ne se passe.
class Push {
  static const _channel = MethodChannel('fishing/push');
  static const _teamKey = 'reglage_notif_equipage', _dmKey = 'reglage_notif_prives', _inviteKey = 'reglage_notif_coop';
  static bool team = true, dm = true, invite = true;

  /// Ce que le serveur sait déjà, pour ne pas le lui redire à chaque signe de vie.
  static String? _sent;
  static bool _busy = false, _loaded = false;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      team = prefs.getBool(_teamKey) ?? true;
      dm = prefs.getBool(_dmKey) ?? true;
      invite = prefs.getBool(_inviteKey) ?? true;
      _loaded = true;
    } catch (e) {
      debugPrint('Réglages des notifications illisibles : $e');
    }
  }

  static void setTeam(bool on) => _set(_teamKey, team = on);
  static void setDm(bool on) => _set(_dmKey, dm = on);
  static void setInvite(bool on) => _set(_inviteKey, invite = on);

  static void _set(String key, bool on) {
    SharedPreferences.getInstance().then((p) => p.setBool(key, on));
    if (on) Notifier.requestPermission();
    unawaited(sync(Online.instance));
  }

  /// Donne au serveur l'adresse de ce téléphone et ses réglages. Appelé avec le signe de vie de l'équipage.
  static Future<void> sync(Online online) async {
    final account = online.token;
    // Réglages pas encore lus : on n'envoie pas des « oui » que le joueur a peut-être retirés.
    if (kIsWeb || _busy || !_loaded || account == null) return;
    final wanted = {'team': team, 'dm': dm, 'invite': invite, 'lang': Lang.en ? 'en' : 'fr'};
    final key = '$account ${jsonEncode(wanted)}';
    if (key == _sent) return;
    _busy = true;
    try {
      final token = await _channel.invokeMethod<String>('token');
      if (token == null) return;
      if (team || dm || invite) await Notifier.requestPermission();
      await online.call('POST', 'push', {'token': token, ...wanted});
      _sent = key;
    } catch (e) {
      // Hors ligne : ce sera pour le prochain signe de vie.
      debugPrint('Notifications non enregistrées : $e');
    } finally {
      _busy = false;
    }
  }

  /// La notification qui vient d'ouvrir le jeu, une seule fois. [kind] : « team », « dm » ou « invite ».
  static Future<({String kind, String from})?> opened() async {
    if (kIsWeb) return null;
    try {
      final m = await _channel.invokeMapMethod<String, String>('opened');
      return m == null ? null : (kind: m['k'] ?? '', from: m['from'] ?? '');
    } catch (_) {
      return null;
    }
  }
}
