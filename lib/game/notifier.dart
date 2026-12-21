import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../state/player.dart';

/// Notification locale (sans internet) : « Ta cale est pleine » quand un bateau de la flotte a fini.
class Notifier {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool fleetOn = true;
  static const _id = 1;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      fleetOn = prefs.getBool('reglage_notif_flotte') ?? true;
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notif')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  static void setFleet(bool on) {
    fleetOn = on;
    SharedPreferences.getInstance().then((p) => p.setBool('reglage_notif_flotte', on));
    if (on) requestPermission();
    if (!on) _cancel();
  }

  /// Demande l'autorisation (Android 13 et plus), une fois qu'on a un bateau.
  static Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
    } catch (_) {}
  }

  static Future<void> _cancel() async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _id);
    } catch (_) {}
  }

  /// Programme la notification pour le premier bateau qui aura fini (cale pleine ou excursion rentrée).
  static Future<void> scheduleFleet(Player p) async {
    if (!_ready) return;
    await _cancel();
    if (!fleetOn || p.fleet.isEmpty) return;
    final now = DateTime.now();
    DateTime? when;
    var text = '';
    for (final b in p.fleet.values) {
      DateTime t;
      String what;
      if (b.excursion != null) {
        t = DateTime.fromMillisecondsSinceEpoch(b.excursionEnd);
        what = '${b.type.label} est rentré d\'excursion avec son butin.';
      } else {
        final left = p.boatHoldHours(b) - p.boatHours(b, now);
        t = now.add(Duration(seconds: (left * 3600).round()));
        what = 'La cale de ${b.type.label.toLowerCase()} est pleine : viens la vider !';
      }
      if (t.isAfter(now.add(const Duration(minutes: 1))) && (when == null || t.isBefore(when))) {
        when = t;
        text = what[0].toUpperCase() + what.substring(1);
      }
    }
    if (when == null) return;
    try {
      await _plugin.zonedSchedule(
        id: _id,
        scheduledDate: tz.TZDateTime.from(when, tz.UTC),
        title: 'Ta flotte',
        body: text,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('flotte', 'Flotte du port',
              channelDescription: 'Quand un bateau a fini de pêcher', importance: Importance.defaultImportance),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Notification non programmée : $e');
    }
  }
}
