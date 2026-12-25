import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../state/crew.dart';
import 'coop_lobby.dart';
import 'crew_chat.dart';
import 'theme.dart';

/// Ce qui vit au-dessus de tous les menus : la bulle de discussion et les courts messages.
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

  /// La pastille de retour en coop, qu'on peut glisser aussi.
  static Offset? _coop;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) => ListenableBuilder(
            listenable: Listenable.merge([Crew.instance, CoopLobby.instance, quietScreens, chatOpen, appNote, homeFront]),
            builder: (context, _) {
              final crew = Crew.instance;
              final pad = MediaQuery.paddingOf(context);
              final rest = Offset(_left ? 4 : box.maxWidth - _size - 4, (box.maxHeight * _height).clamp(pad.top, box.maxHeight - _size - pad.bottom));
              final at = _drag ?? rest;
              final lobby = CoopLobby.instance;
              final coopAt = _coop ?? Offset(8, box.maxHeight * 0.24);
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
