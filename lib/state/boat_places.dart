import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/boat_painter.dart' show boatPlaces;
import 'online.dart';

/// Les places des personnages sur les bateaux, choisies par l'administrateur pour tous les joueurs.
/// La dernière liste reçue est gardée : hors ligne, chacun reste à sa place.
class BoatPlaces extends ChangeNotifier {
  static final instance = BoatPlaces();
  static const _key = 'boat_places';

  /// Ce compte peut-il les déplacer ? C'est le serveur qui le dit, et qui le vérifie à chaque envoi.
  bool editor = false;

  Future<void> start() async {
    if (!Online.enabled) return;
    final kept = (await SharedPreferences.getInstance()).getString(_key);
    if (kept != null) _apply(jsonDecode(kept));
    unawaited(refresh());
  }

  Future<void> refresh() async {
    try {
      final j = await Online.instance.call('GET', 'places');
      editor = j['editor'] == true;
      _apply(j['places']);
      await _keep();
    } on OnlineError {
      // Pas de réseau : la liste gardée suffit.
    }
    notifyListeners();
  }

  /// Envoie les places de [boat] à tout le monde. Lance [OnlineError].
  Future<void> save(String boat, List<Offset?> seats) async {
    await Online.instance.call('PUT', 'places', {'boat': boat, 'seats': _json(seats)});
    boatPlaces[boat] = [...seats];
    await _keep();
    notifyListeners();
  }

  static List<List<int>?> _json(List<Offset?> seats) => [for (final s in seats) s == null ? null : [s.dx.round(), s.dy.round()]];

  void _apply(Object? places) {
    if (places is! Map) return;
    boatPlaces = {
      for (final e in places.entries)
        e.key as String: [
          for (final s in e.value as List) s is List ? Offset((s[0] as num).toDouble(), (s[1] as num).toDouble()) : null,
        ],
    };
  }

  Future<void> _keep() async =>
      (await SharedPreferences.getInstance()).setString(_key, jsonEncode({for (final e in boatPlaces.entries) e.key: _json(e.value)}));
}
