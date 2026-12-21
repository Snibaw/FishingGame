import 'package:flutter/foundation.dart';

import 'online.dart';
import 'play_games.dart';

/// Une ligne de classement.
typedef BoardRow = ({int rank, String name, int raw, bool me, String? id});

/// D'où viennent les classements affichés : notre serveur, ou Google Play Jeux tant que le serveur n'est pas en place.
abstract interface class BoardSource implements Listenable {
  static BoardSource get current => Online.enabled ? Online.instance : PlayGames.instance;

  /// Derniers classements connus, et ton rang quand tu es plus loin que les premiers.
  Map<String, List<BoardRow>> get boardRows;
  Map<String, int> get boardRank;
  DateTime? get boardsAt;

  bool get signedIn;
  bool get online;
  String? get playerName;
  String? get myPhoto;
  String? photoOf(BoardRow r);

  bool boardLoading(String board);

  /// L'onglet regardé.
  set focus(String? board);
  void openBoards(String visible);
  Future<void> refreshBoards();
}
