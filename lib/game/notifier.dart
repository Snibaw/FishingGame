import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../lang.dart';
import '../state/player.dart';

/// Notification locale (sans internet) : « Ton port est plein » quand tout est prêt à récolter.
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

  /// Programme une seule notification, à l'heure où tout sera prêt : cales, excursions et lieux du port.
  static Future<void> scheduleFleet(Player p) async {
    if (!_ready) return;
    await _cancel();
    if (!fleetOn) return;
    final now = DateTime.now();
    var when = p.town.fullAt(now);
    for (final b in p.fleet.values) {
      final t = b.excursion != null
          ? DateTime.fromMillisecondsSinceEpoch(b.excursionEnd)
          : now.add(Duration(seconds: ((p.boatHoldHours(b) - p.boatHours(b, now)) * 3600).round()));
      if (when == null || t.isAfter(when)) when = t;
    }
    if (when == null || !when.isAfter(now.add(const Duration(minutes: 1)))) return;
    final title = tr('Ton port est plein', 'Your port is full');
    final body = tr('Tout est prêt à récolter !', 'Everything is ready to collect!');
    // Présentée comme un message du capitaine : son portrait en grand, l'icône du jeu en coin (Push.kt, « jeu »).
    final captain = Person(name: title, key: 'jeu', icon: const DrawableResourceAndroidIcon('ic_capitaine'));
    try {
      await _plugin.zonedSchedule(
        id: _id,
        scheduledDate: tz.TZDateTime.from(when, tz.UTC),
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails('flotte', tr('Le port', 'The Port'),
              channelDescription: tr('Quand tout est prêt à récolter', 'When everything is ready to collect'),
              importance: Importance.defaultImportance, largeIcon: const DrawableResourceAndroidBitmap('ic_capitaine'), color: const Color(0xFF02B4A8),
              category: AndroidNotificationCategory.message, shortcutId: 'jeu',
              styleInformation: MessagingStyleInformation(Person(name: tr('Toi', 'You')), messages: [Message(body, when, captain)])),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Notification non programmée : $e');
    }
  }
}
