import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/coop.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'app_layer.dart';
import 'coop_screen.dart';
import 'help_screen.dart';

/// Mon groupe de coop, où que je sois dans le jeu. On s'y inscrit depuis l'équipage et on continue à se balader ;
/// quand le chef valide, l'écran coop s'ouvre chez tous. En partie de pêche, il attend le retour.
class CoopLobby extends ChangeNotifier {
  CoopLobby._();
  static final instance = CoopLobby._();

  CoopRoom? room;
  Player? _player;

  /// L'écran coop est ouvert.
  bool screen = false;

  /// « Quitter » demandé (bouton de l'écran coop, ou sur un bilan) : fermer l'écran fait alors sortir du groupe.
  bool quitAsked = false;

  /// Sorti de l'écran coop pour aller dans les menus, sans quitter le groupe.
  bool minimized = false;

  /// Une pêche solo est en cours, bilan compris.
  bool get holding => _holding > 0;

  int _holding = 0;
  String? _chief;
  Set<String> _inside = {};
  bool _listening = false;
  AppLifecycleListener? _life;

  /// Une pêche en solo et tout ce qui la suit : on ne coupe pas la parole.
  void hold(bool on) {
    _holding += on ? 1 : -1;
    notifyListeners();
    if (!on) unawaited(_show());
  }

  void join(Player player) {
    final online = Online.instance, me = online.playerName, token = online.token;
    if (room != null || me == null || token == null) return;
    if (HelpLobby.instance.isHelper) {
      showAppNote(tr('Quitte d\'abord la demande d\'aide', 'Leave the help request first'));
      return;
    }
    if (!_listening) {
      _listening = true;
      // Veille ou autre application : les autres voient un « Zzz ».
      _life ??= AppLifecycleListener(onHide: () => room?.sleep(true), onShow: () => room?.sleep(false));
      quietScreens.addListener(() => unawaited(_show()));
      online.addListener(() {
        if (!Online.instance.signedIn && !screen) leave();
      });
    }
    Feel.play(Sfx.clic);
    // Entré par un autre chemin (le cadre « Coop ») : la question ne se pose plus.
    if (Crew.instance.coopInvite case (final who, _)) Crew.instance.closeInvite(who);
    _player = player;
    _chief = null;
    _inside = {};
    quitAsked = false;
    minimized = false;
    room = CoopRoom(token: token, me: me, host: me, next: player.coop.next, won: player.coop.wonBits, crew: true)..addListener(_news);
    notifyListeners();
  }

  void leave() {
    final r = room;
    if (r == null) return;
    room = null;
    minimized = false;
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

  /// Chef, et au moins un équipier attend sur l'écran coop : une pêche partirait à plusieurs.
  bool get wouldLeadDive {
    final r = room;
    return r != null &&
        r.lead &&
        r.open &&
        (r.phase == CoopPhase.lobby || r.phase == CoopPhase.won) &&
        r.diving == null &&
        r.mates.any((m) => m.name != r.me && m.here && m.on);
  }

  /// Équipier d'un groupe : une pêche lancée de l'accueil le ferait partir seul.
  bool get wouldLeaveGroup {
    final r = room;
    return r != null && !r.lead && r.phase != CoopPhase.closed && r.mates.length > 1;
  }

  /// À lancer dès que l'écran coop est ouvert.
  bool _launch = false;
  bool takeLaunch() {
    final asked = _launch;
    _launch = false;
    return asked;
  }

  /// Retour à l'écran coop, depuis n'importe quel menu. [launch] : et la plongée du groupe part aussitôt.
  void comeBack({bool launch = false}) {
    if (room == null) return;
    minimized = false;
    _launch = launch;
    notifyListeners();
    unawaited(_show());
    if (!screen) _launch = false;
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
    if (r == null || navigator == null || player == null || screen || minimized || !r.open || _holding > 0 || quietScreens.value > 0 || r.phase == CoopPhase.closed) return;
    screen = true;
    r.screen();
    try {
      await navigator.push(MaterialPageRoute<void>(builder: (_) => CoopScreen(player: player, room: r)));
    } finally {
      screen = false;
      // Revenir en arrière ne fait pas quitter le groupe : seul « Quitter » le fait.
      if (room == r) {
        if (quitAsked || r.phase == CoopPhase.closed) {
          leave();
        } else {
          minimized = true;
          r.away();
          Crew.instance
            ..salonMates = const []
            ..doing(MateDoing.menu);
          notifyListeners();
        }
      }
    }
  }
}
