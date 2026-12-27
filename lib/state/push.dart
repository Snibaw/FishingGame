import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/flag_painter.dart';
import '../game/notifier.dart';
import '../lang.dart';
import 'online.dart';

/// Notifications envoyées par le serveur, Android seulement : messages d'équipage, messages privés, invitations en
/// coop, et messages de Snibaw. Le serveur trie selon les réglages. Sans les identifiants Firebase (android/…/Push.kt), rien ne se passe.
class Push {
  static const _channel = MethodChannel('fishing/push');
  static const _teamKey = 'reglage_notif_equipage', _dmKey = 'reglage_notif_prives', _inviteKey = 'reglage_notif_coop';
  static bool team = true, dm = true, invite = true;

  /// Sans équipage, aucun message à rattraper : le téléphone ne demande rien au serveur, jeu fermé.
  static bool crewed = false;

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
      debugPrint('Push settings unreadable: $e');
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
    // « v » : ce jeu lit l'expéditeur sous « who » (server/src/push.js).
    final wanted = {'team': team, 'dm': dm, 'invite': invite, 'lang': Lang.en ? 'en' : 'fr', 'v': 2};
    final key = '$account $crewed ${jsonEncode(wanted)}';
    if (key == _sent) return;
    _busy = true;
    try {
      // Le rattrapage des messages (MailCheck.kt) marche même si Firebase ne répond pas.
      await _channel.invokeMethod<void>('watch', {'url': '${Online.address}', 'session': account, ...wanted, 'team': team && crewed, 'dm': dm && crewed});
      if (team || dm || invite) await Notifier.requestPermission();
      final token = await _channel.invokeMethod<String>('token');
      if (token == null) return;
      await online.call('POST', 'push', {'token': token, ...wanted});
      _sent = key;
    } catch (e) {
      // Hors ligne : ce sera pour le prochain signe de vie.
      debugPrint('Push registration failed: $e');
    } finally {
      _busy = false;
    }
  }

  /// Faux : le joueur ou son téléphone a coupé les notifications du jeu.
  static Future<bool> allowed() async {
    if (kIsWeb) return true;
    try {
      return await _channel.invokeMethod<bool>('allowed') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// La page du téléphone où les notifications du jeu se rallument.
  static Future<void> openSystemSettings() async {
    try {
      await _channel.invokeMethod<void>('settings');
    } catch (e) {
      debugPrint('Notification settings unavailable: $e');
    }
  }

  static CrewFlag? _flag;

  /// Garde sur le téléphone l'image du fanion : la notification d'un message d'équipage le montre, jeu fermé compris.
  static Future<void> keepFlag(CrewFlag flag) async {
    if (kIsWeb || flag == _flag) return;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFFD9F6FB), BlendMode.src);
      drawFlag(canvas, const Offset(30, 52), const Size(132, 88), flag);
      final picture = recorder.endRecording();
      final image = await picture.toImage(192, 192);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      image.dispose();
      if (png == null) return;
      await _channel.invokeMethod<void>('flag', png.buffer.asUint8List());
      _flag = flag;
    } catch (e) {
      debugPrint('Crew flag not saved: $e');
    }
  }

  /// La notification qui vient d'ouvrir le jeu, une seule fois. [kind] : « team », « dm », « invite » ou « admin ».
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
