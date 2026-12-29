import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'coop_lobby.dart';
import 'crew_chat.dart';
import 'help_screen.dart';
import 'theme.dart';

/// Ce qui vit au-dessus de tous les menus : la bulle de discussion, l'invitation en coop et les courts messages.
final appNavigator = GlobalKey<NavigatorState>();

/// Le nombre d'écrans ouverts où l'on ne dérange pas (plongée, direct, niveau de coop en cours).
final quietScreens = ValueNotifier<int>(0);

/// L'accueil est devant : il porte lui-même la bulle, sous son bouton Équipage.
final homeFront = ValueNotifier<bool>(false);

/// Tant qu'il est [active], la bulle se cache et le salon attend.
class Quiet extends StatefulWidget {
  const Quiet({super.key, required this.child, this.active = true});
  final Widget child;
  final bool active;

  @override
  State<Quiet> createState() => _QuietState();
}

class _QuietState extends State<Quiet> {
  bool _held = false;

  /// Après l'image en cours : on ne prévient personne pendant une construction.
  void _hold(bool hold) {
    if (hold == _held) return;
    _held = hold;
    WidgetsBinding.instance.addPostFrameCallback((_) => quietScreens.value += hold ? 1 : -1);
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void initState() {
    super.initState();
    _hold(widget.active);
  }

  @override
  void didUpdateWidget(Quiet old) {
    super.didUpdateWidget(old);
    _hold(widget.active);
  }

  @override
  void dispose() {
    _hold(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Un court message qui passe par-dessus tout (« Vous êtes maintenant le chef »).
final appNote = ValueNotifier<String?>(null);
int _noteRound = 0;
void showAppNote(String text, {int seconds = 3}) {
  appNote.value = text;
  final round = ++_noteRound;
  Future<void>.delayed(Duration(seconds: seconds), () {
    if (round == _noteRound) appNote.value = null;
  });
}

class AppLayer extends StatefulWidget {
  const AppLayer({super.key});

  @override
  State<AppLayer> createState() => _AppLayerState();
}

class _AppLayerState extends State<AppLayer> {
  static const _size = ChatBubble.size;

  /// La place de la bulle, en part de l'écran : on peut la glisser ailleurs si elle gêne.
  static bool _left = false;
  static double _height = 0.66;
  Offset? _drag;

  @override
  void initState() {
    super.initState();
    Online.instance.serverDown.addListener(_serverNews);
    Crew.instance.addListener(_helpNews);
  }

  @override
  void dispose() {
    Online.instance.serverDown.removeListener(_serverNews);
    Crew.instance.removeListener(_helpNews);
    super.dispose();
  }

  /// Le serveur tombe : on le dit une fois, où que soit le joueur.
  void _serverNews() {
    if (Online.instance.serverDown.value) showAppNote(serverDownText, seconds: 6);
  }

  /// Appels à l'aide et alliés déjà annoncés.
  final _told = <String>{};

  /// Jeu à l'écran, pas de notification : un mot annonce l'appel d'un équipier, ou l'allié qui arrive.
  void _helpNews() {
    for (final h in Crew.instance.helps) {
      if (!h.mine && _told.add('${h.message}')) {
        showAppNote(tr('${h.by} a besoin d\'aide : va voir la discussion', '${h.by} needs help: check the chat'), seconds: 5);
      }
      if (h.mine) {
        for (final a in h.allies) {
          if (_told.add('${h.message} ${a.name}')) showAppNote(tr('${a.name} vient t\'aider', '${a.name} is coming to help'), seconds: 4);
        }
      }
    }
  }

  /// La pastille de retour en coop / aide, qu'on peut glisser aussi.
  static Offset? _coop;
  static Offset? _help;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) => ListenableBuilder(
            listenable: Listenable.merge([Crew.instance, CoopLobby.instance, HelpLobby.instance, quietScreens, chatOpen, appNote, homeFront]),
            builder: (context, _) {
              final crew = Crew.instance;
              final pad = MediaQuery.paddingOf(context);
              final rest = Offset(_left ? 4 : box.maxWidth - _size - 4, (box.maxHeight * _height).clamp(pad.top, box.maxHeight - _size - pad.bottom));
              final at = _drag ?? rest;
              final lobby = CoopLobby.instance;
              final help = HelpLobby.instance;
              final coopAt = _coop ?? Offset(8, box.maxHeight * 0.24);
              final helpAt = _help ?? Offset(8, box.maxHeight * 0.32);
              return Stack(children: [
                if (lobby.room != null && lobby.minimized && !lobby.holding && quietScreens.value == 0 && !chatOpen.value)
                  Positioned(
                    left: coopAt.dx.clamp(0.0, box.maxWidth - 90),
                    top: coopAt.dy.clamp(pad.top, box.maxHeight - pad.bottom - 44),
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() => _coop = (_coop ?? coopAt) + d.delta),
                      onTap: lobby.comeBack,
                      child: const _CoopPill(),
                    ),
                  ),
                if (help.isHelper && help.minimized && quietScreens.value == 0 && !chatOpen.value)
                  Positioned(
                    left: helpAt.dx.clamp(0.0, box.maxWidth - 90),
                    top: helpAt.dy.clamp(pad.top, box.maxHeight - pad.bottom - 44),
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() => _help = (_help ?? helpAt) + d.delta),
                      onTap: help.comeBack,
                      child: const _HelpPill(),
                    ),
                  ),
                if (crew.joined && quietScreens.value == 0 && !chatOpen.value && !homeFront.value)
                  Positioned(
                    left: at.dx,
                    top: at.dy,
                    child: GestureDetector(
                      onPanUpdate: (d) => setState(() => _drag = (_drag ?? rest) + d.delta),
                      onPanEnd: (_) => setState(() {
                        if (_drag case final end?) {
                          _left = end.dx + _size / 2 < box.maxWidth / 2;
                          _height = (end.dy / box.maxHeight).clamp(0.0, 1.0);
                        }
                        _drag = null;
                      }),
                      child: const ChatBubble(faded: true),
                    ),
                  ),
                // Déjà dans un groupe : rien à proposer.
                if (crew.coopInvite case (final who, final at) when crew.joined && lobby.room == null)
                  _CoopInvite(key: ValueKey((who, at)), who: who, fishing: quietScreens.value > 0, top: pad.top + 84),
                if (appNote.value case final note?)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: pad.top + 90,
                    child: IgnorePointer(
                      child: Center(
                        child: Parchment(child: Text(note, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17))),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        ),
      );
}

/// « Untel t'invite en coop », par-dessus tout : accepter ou refuser. Dans les menus, la fenêtre bloque l'écran tant
/// qu'on n'a pas répondu. En pleine pêche, elle se tient en haut sans rien bloquer, s'efface au bout de dix secondes
/// pour rendre la vue, et la question revient à la sortie.
class _CoopInvite extends StatefulWidget {
  const _CoopInvite({super.key, required this.who, required this.fishing, required this.top});
  final String who;
  final bool fishing;
  final double top;

  @override
  State<_CoopInvite> createState() => _CoopInviteState();
}

class _CoopInviteState extends State<_CoopInvite> {
  Timer? _hide;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    Feel.play(Sfx.clic);
    Feel.light();
    _announce();
  }

  @override
  void didUpdateWidget(_CoopInvite old) {
    super.didUpdateWidget(old);
    if (widget.fishing != old.fishing) _announce();
  }

  void _announce() {
    _hide?.cancel();
    _hidden = false;
    if (widget.fishing) _hide = Timer(const Duration(seconds: 10), () => setState(() => _hidden = true));
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  void _accept() {
    final player = Crew.instance.player;
    if (player == null) return;
    Crew.instance.closeInvite(widget.who);
    CoopLobby.instance.join(player);
    if (CoopLobby.instance.room == null) return;
    showAppNote(widget.fishing
        ? tr('Tu es dans le groupe. Finis ta pêche.', 'You\'re in the group. Finish your fishing.')
        : tr('Tu es dans le groupe', 'You\'re in the group'));
  }

  @override
  Widget build(BuildContext context) {
    final card = Center(
      child: Parchment(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('${widget.who} t\'invite en coop', '${widget.who} invites you to co-op'),
              textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'serif', color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 10),
          Row(mainAxisSize: MainAxisSize.min, children: [
            RopeButton(label: tr('Accepter', 'Accept'), width: 140, height: 46, fontSize: 17, onTap: _accept),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => Crew.instance.closeInvite(widget.who),
              child: Text(tr('Refuser', 'Decline'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ]),
        ]),
      ),
    );
    return Positioned.fill(
      child: Stack(children: [
        if (!widget.fishing) ...[
          const ModalBarrier(dismissible: false, color: Color(0x8A000000)),
          Positioned.fill(left: 20, right: 20, child: card),
        ] else if (!_hidden)
          // En haut, loin du pouce qui dirige l'hameçon ; le reste de l'écran va au jeu.
          Positioned(left: 20, right: 20, top: widget.top, child: card),
      ]),
    );
  }
}

/// Toujours dans un groupe de coop : de quoi y retourner depuis n'importe quel menu.
class _CoopPill extends StatelessWidget {
  const _CoopPill();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Revenir à la coop', 'Back to co-op'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
          decoration: BoxDecoration(
              color: Sea.teal,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Sea.tealShadow, offset: Offset(0, 3))]),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            GameIcon('crew', size: 28),
            SizedBox(width: 6),
            Text('Coop', style: TextStyle(fontFamily: 'serif', color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
        ),
      );
}

/// Toujours dans le lobby d'aide d'un allié : de quoi y retourner depuis n'importe quel menu.
class _HelpPill extends StatelessWidget {
  const _HelpPill();

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Revenir à l\'aide', 'Back to help'),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 12, 6),
          decoration: BoxDecoration(
              color: Sea.coral,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Sea.coralShadow, offset: Offset(0, 3))]),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.support_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 6),
            Text(tr('Aide', 'Help'), style: const TextStyle(fontFamily: 'serif', color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
        ),
      );
}

/// La bulle qui ouvre la discussion : le seul accès.
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, this.faded = false});

  /// Ailleurs que sur l'accueil : presque effacée, pour ne pas prendre l'œil. Le nombre rouge reste net.
  final bool faded;

  static const size = 40.0;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Chat d\'équipage', 'Crew chat'),
        child: GestureDetector(
          onTap: () {
            final under = appNavigator.currentState?.overlay?.context;
            if (under != null) showCrewChat(under, newest: true);
          },
          child: ListenableBuilder(
            listenable: Crew.instance,
            builder: (_, _) => SizedBox(width: size, height: size, child: ChatIcon(unread: Crew.instance.chatUnread, faded: faded)),
          ),
        ),
      );
}

/// La bulle dessinée, sans rond autour, et le nombre de messages à lire.
class ChatIcon extends StatelessWidget {
  const ChatIcon({super.key, required this.unread, this.faded = false});
  final int unread;
  final bool faded;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Opacity(opacity: faded ? 0.4 : 1, child: const GameIcon('bulle', size: ChatBubble.size)),
        if (unread > 0)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(color: const Color(0xFFE53935), borderRadius: BorderRadius.circular(11), border: Border.all(color: Colors.white, width: 2)),
              child: Text('${unread > 99 ? 99 : unread}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, height: 1.1)),
            ),
          ),
      ]);
}
