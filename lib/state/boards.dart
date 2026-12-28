import 'package:flutter/foundation.dart';

import 'online.dart';

/// Une ligne de classement.
typedef BoardRow = ({int rank, String name, int raw, bool me, String? id, String? face});

/// Qui a réussi un exploit le premier : un pseudo, ou les membres d'un équipage ([crew]).
typedef First = ({List<String> names, String? crew, DateTime at, bool me});

/// D'où viennent les classements affichés : notre serveur.
abstract interface class BoardSource implements Listenable {
  static BoardSource get current => Online.instance;

  /// Derniers classements connus, et ton rang quand tu es plus loin que les premiers.
  Map<String, List<BoardRow>> get boardRows;
  Map<String, int> get boardRank;

  /// Les « premiers du jeu », par clé (lib/state/firsts.dart). Arrivent avec les classements.
  Map<String, First> get firsts;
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
