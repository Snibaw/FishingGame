import 'package:shared_preferences/shared_preferences.dart';

import 'updates.dart';

/// La demande de note sur le Play Store : une seule fois, après un quart d'heure de jeu, et seulement si le jeu vient
/// du Play Store. Aucune récompense et aucun tri des joueurs : Google l'interdit.
class Rating {
  static const _secondsKey = 'note_temps', _askedKey = 'note_demandee';
  static const _after = 15 * 60;

  static final Stopwatch _open = Stopwatch();

  /// L'appli est à l'écran : le temps compte.
  static void resume() {
    if (Updates.fromStore) _open.start();
  }

  static Future<void> pause() async {
    if (!_open.isRunning) return;
    _open.stop();
    await _store(await SharedPreferences.getInstance());
  }

  static Future<int> _store(SharedPreferences prefs) async {
    final total = (prefs.getInt(_secondsKey) ?? 0) + _open.elapsed.inSeconds;
    _open.reset();
    await prefs.setInt(_secondsKey, total);
    return total;
  }

  static Future<bool> due() async {
    if (!Updates.fromStore) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_askedKey) == true) return false;
    return await _store(prefs) >= _after;
  }

  static Future<void> asked() async => (await SharedPreferences.getInstance()).setBool(_askedKey, true);
}
