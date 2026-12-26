import 'package:shared_preferences/shared_preferences.dart';

import 'updates.dart';

/// La demande de note sur le Play Store, après une demi-heure de jeu et seulement si le jeu vient du Play Store.
/// « Donner une note » : plus jamais redemandé. Refusée : à nouveau 7 jours plus tard au plus tôt, 3 demandes au plus.
/// Aucune récompense et aucun tri des joueurs : Google l'interdit.
class Rating {
  static const _secondsKey = 'note_temps', _givenKey = 'note_donnee', _countKey = 'note_demandes', _lastKey = 'note_derniere';
  static const _maxAsks = 3, _wait = Duration(days: 7);
  static const _after = 30 * 60;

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
    if (prefs.getBool(_givenKey) == true || (prefs.getInt(_countKey) ?? 0) >= _maxAsks) return false;
    if (DateTime.now().millisecondsSinceEpoch - (prefs.getInt(_lastKey) ?? 0) < _wait.inMilliseconds) return false;
    return await _store(prefs) >= _after;
  }

  /// Le capitaine arrive : une demande de plus.
  static Future<void> asked() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_countKey, (prefs.getInt(_countKey) ?? 0) + 1);
    await prefs.setInt(_lastKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Le joueur a touché « Donner une note » : on ne sait pas s'il l'a fait, mais on ne redemande plus.
  static Future<void> given() async => (await SharedPreferences.getInstance()).setBool(_givenKey, true);
}
