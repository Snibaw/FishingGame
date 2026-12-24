import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/coop.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'app_layer.dart';
import 'coop_screen.dart';

/// Mon groupe de coop, où que je sois dans le jeu. On s'y inscrit depuis l'équipage et on continue à se balader ;
/// quand le chef valide, l'écran coop s'ouvre chez tous. En partie de pêche, il attend le retour.
class CoopLobby extends ChangeNotifier {
  CoopLobby._();
  static final instance = CoopLobby._();

  CoopRoom? room;
  Player? _player;

  /// L'écran coop est ouvert.
  bool screen = false;

  /// « Quitter » demandé sur un bilan : l'écran coop se fermera au retour.
  bool quitAsked = false;

  int _holding = 0;
  String? _chief;
  Set<String> _inside = {};
  bool _listening = false;

  /// Une pêche en solo et tout ce qui la suit : on ne coupe pas la parole.
  void hold(bool on) {
    _holding += on ? 1 : -1;
    if (!on) unawaited(_show());
  }

  void join(Player player) {
    final online = Online.instance, me = online.playerName, token = online.token;
    if (room != null || me == null || token == null) return;
    if (!_listening) {
      _listening = true;
      quietScreens.addListener(() => unawaited(_show()));
      online.addListener(() {
        if (!Online.instance.signedIn && !screen) leave();
      });
    }
    Feel.play(Sfx.clic);
    _player = player;
    _chief = null;
    _inside = {};
    quitAsked = false;
    room = CoopRoom(token: token, me: me, host: me, next: player.coop.next, won: player.coop.wonBits, crew: true)..addListener(_news);
    notifyListeners();
  }

  void leave() {
    final r = room;
    if (r == null) return;
    room = null;
    r
      ..removeListener(_news)
      ..dispose();
    Crew.instance
      ..salon = null
      ..salonMates = const []
      ..coop = null
      ..beat();
    notifyListeners();
  }

  void _news() {
    final r = room;
    if (r == null) return;
    if (r.phase == CoopPhase.closed && !screen) {
      if (r.problem case final why?) showAppNote(why);
      leave();
      return;
    }
    if (r.mates.isNotEmpty) {
      // Qui n'est plus là : on le dit à tous, où qu'ils soient dans le jeu.
      final names = {for (final m in r.mates) m.name};
      final chief = r.mates.first.name;
      final notes = [
        for (final name in _inside.difference(names))
          if (name != r.me) tr('$name a quitté le groupe', '$name left the group'),
        if (_chief != null && _chief != chief && chief == r.me) tr('Vous êtes maintenant le chef', 'You are now the leader'),
      ];
      _inside = names;
      _chief = chief;
      if (notes.isNotEmpty) showAppNote(notes.join('\n'), seconds: 4);
    }
    notifyListeners();
    unawaited(_show());
  }

  Future<void> _show() async {
    final r = room, navigator = appNavigator.currentState, player = _player;
    if (r == null || navigator == null || player == null || screen || !r.open || _holding > 0 || quietScreens.value > 0 || r.phase == CoopPhase.closed) return;
    screen = true;
    r.screen();
    try {
      await navigator.push(MaterialPageRoute<void>(builder: (_) => CoopScreen(player: player, room: r)));
    } finally {
      screen = false;
      // Sortir de l'écran, c'est quitter le groupe.
      leave();
    }
  }
}
