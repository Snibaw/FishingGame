import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/boss_stars.dart';
import '../data/crew.dart';
import '../data/species.dart';
import '../data/team_dive.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'account_sheet.dart';
import 'app_layer.dart';
import 'coop_lobby.dart';
import 'portrait.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';
import 'watch_screen.dart';

/// La plongée droit sur le boss, avec les alliés qui attendent : l'accueil sait la lancer.
Future<void> Function(Species boss, List<String> allies)? startHelpDive;

/// Lobby d'aide rejoint en tant qu'allié : on reste inscrit même en quittant l'écran pour faire autre chose
/// (sauf pêcher ou lancer une coop). Le MJ (hôte) n'est jamais bloqué par cet état.
class HelpLobby extends ChangeNotifier {
  HelpLobby._();
  static final instance = HelpLobby._();

  /// Nom du MJ dont on a rejoint la demande d'aide (null si on n'aide personne).
  String? joinedBy;
  HelpCall? call;
  bool screen = false;
  bool minimized = false;
  bool _polling = false;
  bool _launching = false;
  Timer? _clock;

  bool get isHelper => joinedBy != null;

  static const helpCooldown = Duration(hours: 1);
  static DateTime? lastAsked;
  static bool get canAsk => lastAsked == null || DateTime.now().difference(lastAsked!) >= helpCooldown;

  void _startPolling() {
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 4), (_) => unawaited(poll()));
  }

  Future<void> join(String by) async {
    if (by.isEmpty || by == Online.instance.playerName) return;
    if (joinedBy != null && joinedBy != by) await leave();
    joinedBy = by;
    call = Crew.instance.helps.where((h) => h.by == by).firstOrNull;
    minimized = false;
    _launching = false;
    _startPolling();
    notifyListeners();
    await poll(joining: true);
  }

  Future<void> poll({bool joining = false}) async {
    final by = joinedBy;
    if (by == null || _polling || _launching) return;
    _polling = true;
    try {
      final res = await Crew.instance.help({'op': joining ? 'join' : 'state', 'by': by});
      if (joinedBy != by) return;
      final me = Online.instance.playerName;
      if (res == null) {
        call = null;
        if (!screen) {
          showAppNote(tr('L\'appel de $by est terminé.', '$by\'s call is over.'), seconds: 4);
          _clear();
        } else {
          notifyListeners();
        }
        return;
      }
      call = res;
      if (res.launched case final going?) {
        if (going.contains(me)) {
          _launching = true;
          final wasScreen = screen;
          _clear(notify: false);
          notifyListeners();
          final nav = appNavigator.currentState;
          if (nav != null) {
            final route = MaterialPageRoute<void>(builder: (_) => WatchScreen(name: by, salon: true, help: true));
            if (wasScreen) {
              await nav.pushReplacement(route);
            } else {
              await nav.push(route);
            }
          }
          return;
        } else if (!screen) {
          showAppNote(tr('Le combat de $by est parti sans toi.', '$by\'s fight started without you.'), seconds: 4);
          _clear();
          return;
        }
      }
      notifyListeners();
    } on OnlineError catch (_) {
      // Erreur réseau passagère : le prochain poll réessaie.
    } finally {
      _polling = false;
    }
  }

  void _clear({bool notify = true}) {
    _clock?.cancel();
    _clock = null;
    joinedBy = null;
    call = null;
    minimized = false;
    _launching = false;
    if (notify) notifyListeners();
  }

  Future<void> leave() async {
    final by = joinedBy;
    if (by == null) return;
    _clear();
    await Crew.instance.help({'op': 'leave', 'by': by}).then((_) {}, onError: (Object _) {});
  }

  void minimize() {
    screen = false;
    minimized = true;
    notifyListeners();
  }

  void comeBack() {
    final by = joinedBy;
    final nav = appNavigator.currentState;
    if (by == null || nav == null || screen) return;
    minimized = false;
    notifyListeners();
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => _HelpScreen(by))));
  }
}

/// Boss raté : on appelle l'équipage, puis on attend ses alliés.
Future<void> callForHelp(BuildContext context, BossResult fight) async {
  final crew = Crew.instance, player = crew.player;
  if (player == null) return;
  final name = speciesById(fight.id).name;
  final ok = await tryOnline(
      context,
      () => crew.help({
            'op': 'ask',
            'boss': fight.id,
            'world': player.world,
            'apex': fight.apex,
            'name': name,
            'text': tr('Besoin d\'aide contre $name !', 'I need help against $name!'),
          }));
  if (ok) {
    HelpLobby.lastAsked = DateTime.now();
    if (context.mounted) await showHelp(context, Online.instance.playerName ?? '');
  }
}

/// L'écran d'attente de l'appel de [by] : le mien si c'est moi.
Future<void> showHelp(BuildContext context, String by) async {
  final isMine = by == Online.instance.playerName;
  if (!isMine && CoopLobby.instance.room != null) {
    final quit = await askSure(
      context,
      tr('Tu es en coop', 'You\'re in co-op'),
      tr('Veux-tu quitter la coop pour rejoindre la demande d\'aide de $by ?', 'Leave co-op to join $by\'s help request?'),
      tr('Quitter la coop', 'Leave co-op'),
    );
    if (!quit || !context.mounted) return;
    CoopLobby.instance.leave();
  }
  Feel.play(Sfx.clic);
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _HelpScreen(by)));
}

class _HelpScreen extends StatefulWidget {
  const _HelpScreen(this.by);
  final String by;

  @override
  State<_HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<_HelpScreen> {
  final crew = Crew.instance;
  final lobby = HelpLobby.instance;
  late final bool mine = widget.by == Online.instance.playerName;
  Timer? _clock;

  HelpCall? _call;

  /// Pourquoi il n'y a plus rien à attendre, ou le serveur ne répond pas.
  String? _end, _error;
  bool _asking = false, _left = false;

  @override
  void initState() {
    super.initState();
    _call = crew.helps.where((h) => h.by == widget.by).firstOrNull;
    if (mine) {
      _clock = Timer.periodic(const Duration(seconds: 4), (_) => _pollHost());
      _pollHost();
    } else {
      lobby.screen = true;
      lobby.minimized = false;
      lobby.addListener(_onLobby);
      if (lobby.joinedBy == widget.by) {
        _call = lobby.call ?? _call;
        unawaited(lobby.poll());
      } else {
        unawaited(lobby.join(widget.by));
      }
    }
  }

  void _onLobby() {
    if (!mounted) return;
    final res = lobby.call;
    setState(() {
      _error = null;
      _call = res ?? _call;
      if (res == null && lobby.joinedBy == widget.by) {
        _end = tr('L\'appel est terminé.', 'The call is over.');
      } else if (res?.launched != null && !(res!.launched!.contains(Online.instance.playerName))) {
        _end = tr('Le combat est parti sans toi.', 'The fight started without you.');
      }
    });
  }

  Future<void> _pollHost() async {
    if (_asking || _left || _end != null || !mounted) return;
    _asking = true;
    try {
      final call = await crew.help({'op': 'state', 'by': widget.by});
      if (!mounted || _left) return;
      setState(() {
        _error = null;
        _call = call ?? _call;
        if (call == null) {
          _end = tr('L\'appel est terminé.', 'The call is over.');
        }
      });
    } on OnlineError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _asking = false;
    }
  }

  Future<void> _launch() async {
    final call = _call, player = crew.player;
    if (call == null || player == null || _left) return;
    // Le boss appartient à un monde et à un mode : on y revient avant de lancer.
    if (player.world != call.world) {
      showAppNote(tr('Retourne dans le monde de ce boss', 'Go back to this boss\'s world'));
      return;
    }
    if (player.apexMode != call.apex) {
      showAppNote(call.apex ? tr('Repasse en mode Apex', 'Switch back to Apex mode') : tr('Quitte le mode Apex', 'Leave Apex mode'), seconds: 4);
      return;
    }
    List<String>? going;
    final ok = await tryOnline(context, () async => going = (await crew.help({'op': 'launch'}))?.launched);
    final allies = going;
    if (!ok || allies == null || !mounted) return;
    _left = true;
    final boss = speciesById(call.boss);
    Navigator.of(context).popUntil((r) => r.isFirst);
    await startHelpDive?.call(boss, allies);
  }

  Future<void> _cancel() async {
    if (await tryOnline(context, () => crew.help({'op': 'cancel'})) && mounted) {
      _left = true;
      Navigator.of(context).pop();
    }
  }

  Future<void> _leaveAsHelper() async {
    _left = true;
    await lobby.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _clock?.cancel();
    if (!mine) {
      lobby.removeListener(_onLobby);
      lobby.screen = false;
      if (!_left && _end == null && lobby.joinedBy == widget.by) {
        // On réduit simplement le lobby d'aide : le joueur peut faire sa vie ailleurs (sauf pêcher / coop).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!lobby.screen && lobby.joinedBy == widget.by) lobby.minimize();
        });
      } else if (_end != null && lobby.joinedBy == widget.by) {
        unawaited(lobby.leave());
      }
    }
    super.dispose();
  }

  String? _doingText(String? name) {
    if (name == null || name == Online.instance.playerName) return null;
    Mate? mateOf(String n) => crew.mates.where((x) => x.name == n && x.online).firstOrNull;
    var seen = mateOf(name);
    if (seen == null) return null;
    if (seen.doing == MateDoing.watch) seen = mateOf(seen.what) ?? seen;
    return switch (seen.doing) {
      MateDoing.dive => '${seen.depth} m',
      MateDoing.boss => 'Boss',
      MateDoing.watch => tr('En pêche', 'Fishing'),
      MateDoing.coop => 'Coop',
      MateDoing.menu => switch (seen.what) {
          'shop' => tr('Échoppe', 'Shop'),
          'rod' => tr('Canne', 'Rod'),
          'port' => 'Port',
          'book' => tr('Bestiaire', 'Bestiary'),
          'card' => tr('Cartes', 'Cards'),
          'report' => tr('Bilan', 'Results'),
          'ascension' => 'Ascension',
          _ => 'Menu',
        },
      MateDoing.home => tr('Accueil', 'Home'),
    };
  }

  Widget _seat(String? name, {bool chief = false, bool here = true}) {
    final mate = crew.mates.where((m) => m.name == name).firstOrNull;
    final doing = name == null ? null : (here ? _doingText(name) : tr('Absent', 'Away'));
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Portrait(face: name == null ? null : mate?.character ?? 'classique', label: name, size: 78, chief: chief, off: !here),
      const SizedBox(height: 4),
      SizedBox(
        height: 18,
        child: doing == null
            ? const SizedBox.shrink()
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(doing, maxLines: 1, style: const TextStyle(color: Color(0xCCFFFDF7), fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    final boss = call == null ? null : speciesById(call.boss);
    final allies = call?.allies ?? const [];
    final ready = allies.where((a) => a.here).length;
    final seats = <Widget>[
      _seat(widget.by, chief: true),
      for (final a in allies.take(maxHelpers)) _seat(a.name, here: a.here),
      for (var i = allies.length; i < maxHelpers; i++) _seat(null),
    ];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B4A66), Color(0xFF021522)])),
        child: SafeArea(
          child: Stack(children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 56, 14, 16),
                child: WoodPanel(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(mine ? tr('Ton appel', 'Your call') : tr('À la rescousse', 'To the rescue'), style: Sea.titleStyle),
                    if (boss != null) ...[
                      Text(boss.name.toUpperCase(), textAlign: TextAlign.center, style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 12)),
                      const SizedBox(height: 10),
                      SizedBox(height: 112, child: Center(child: FishIcon(species: boss, size: 220))),
                      const SizedBox(height: 14),
                      // Grille 2×2 (4 joueurs max) : 2 joueurs par ligne.
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        Expanded(child: Center(child: seats[0])),
                        Expanded(child: Center(child: seats[1])),
                      ]),
                      const SizedBox(height: 14),
                      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                        Expanded(child: Center(child: seats[2])),
                        Expanded(child: Center(child: seats[3])),
                      ]),
                    ],
                    const SizedBox(height: 18),
                    if (_error case final e?) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(e, textAlign: TextAlign.center, style: panelText)),
                    if (_end case final end?)
                      Text(end, textAlign: TextAlign.center, style: panelTitle)
                    else if (mine) ...[
                      RopeButton(
                          label: ready == 0 ? tr('En attente d\'un allié…', 'Waiting for an ally…') : tr('Lancer à ${ready + 1}', 'Start with ${ready + 1}'),
                          width: 260,
                          height: 58,
                          fontSize: ready == 0 ? 17 : 22,
                          onTap: ready == 0 ? null : _launch),
                      TextButton(onPressed: _cancel, child: Text(tr('Annuler l\'appel', 'Cancel the call'), style: panelText)),
                    ] else ...[
                      Text(tr('On attend que ${widget.by} lance…', 'Waiting for ${widget.by} to start…'), textAlign: TextAlign.center, style: panelTitle),
                      TextButton(onPressed: _leaveAsHelper, child: Text(tr('Quitter l\'appel', 'Leave the call'), style: panelText)),
                    ],
                  ]),
                ),
              ),
            ),
            const Positioned(left: 4, top: 4, child: BackArrow()),
            const Positioned(right: 10, top: 8, child: ChatBubble()),
          ]),
        ),
      ),
    );
  }
}
