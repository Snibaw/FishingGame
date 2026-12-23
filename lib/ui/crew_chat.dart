import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'account_sheet.dart';
import 'theme.dart';

/// Le chat de l'équipage : texte libre entre membres. Toucher le message d'un autre permet de le signaler ou de le bloquer.
Future<void> showCrewChat(BuildContext context) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    // Faire défiler les messages ne doit pas fermer le chat.
    enableDrag: false,
    wallet: false,
    builder: (_) => const _Chat(),
  );
}

/// Le même chat, posé dans un écran : les derniers messages et de quoi écrire.
class CrewChatBox extends StatelessWidget {
  const CrewChatBox({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        decoration: BoxDecoration(color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(18), border: Border.all(color: Sea.border, width: 3)),
        child: const _Chat(embedded: true),
      );
}

/// La bulle du chat, avec le nombre de messages pas encore lus. Rien sans équipage.
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Crew.instance,
        builder: (context, _) {
          final crew = Crew.instance, n = crew.chatUnread;
          if (!crew.joined) return const SizedBox.shrink();
          return Semantics(
            button: true,
            label: tr('Chat d\'équipage', 'Crew chat'),
            child: GestureDetector(
              onTap: () => showCrewChat(context),
              child: Badge(
                isLabelVisible: n > 0,
                label: Text('$n'),
                backgroundColor: Sea.coral,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.border, width: 3)),
                  child: const Icon(Icons.chat_bubble_rounded, color: Sea.title, size: 23),
                ),
              ),
            ),
          );
        },
      );
}

class _Chat extends StatefulWidget {
  const _Chat({this.embedded = false});
  final bool embedded;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  static const _pace = Duration(seconds: 3);
  final crew = Crew.instance;
  final _field = TextEditingController();
  final _messages = <int, ChatLine>{};
  List<String> _blocked = const [];
  Timer? _timer;
  String? _error;
  bool _loaded = false, _loading = false, _sending = false;

  /// Change quand la liste repart de zéro : une réponse demandée avant est jetée.
  int _round = 0;

  /// Le premier message pas encore lu à l'ouverture : le repère « nouveaux messages » se pose juste avant.
  late final int _since;
  int? _firstNew;
  final _mark = GlobalKey();

  @override
  void initState() {
    super.initState();
    _since = crew.chatRead;
    _load();
    _timer = Timer.periodic(_pace, (_) {
      // Recouvert (une plongée par-dessus) : rien n'est lu à la place du joueur.
      if (mounted && (!widget.embedded || ModalRoute.of(context)?.isCurrent == true)) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _field.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    final round = _round;
    try {
      await _ask(round);
    } on OnlineError catch (e) {
      if (mounted && !_loaded) setState(() => _error = e.message);
    } finally {
      _loading = false;
    }
  }

  Future<void> _ask(int round, {String? text}) async {
    final news = await crew.chat(after: _messages.keys.fold(0, max), text: text);
    if (!mounted || round != _round) return;
    final opening = !_loaded && round == 0 && !widget.embedded;
    setState(() {
      for (final m in news.messages) {
        _messages[m.id] = m;
      }
      _blocked = news.blocked;
      _loaded = true;
      _error = null;
      if (opening) _firstNew = news.messages.where((m) => !m.me && m.id > _since).firstOrNull?.id;
    });
    // Beaucoup de nouveautés : le repère monte en haut de l'écran.
    if (opening && _firstNew != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _mark.currentContext;
        if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: 1);
      });
    }
    crew.readChat(_messages.keys.fold(0, max));
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _ask(_round, text: text);
      _field.clear();
      Feel.light();
    } on OnlineError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _sending = false);
  }

  /// Après un blocage ou un déblocage, tout est redemandé.
  Future<void> _restart() async {
    setState(() {
      _round++;
      _messages.clear();
      _loaded = false;
    });
    _loading = false;
    await _load();
  }

  Future<void> _block(String name, bool on) async {
    if (await tryOnline(context, () => crew.block(name, on)) && mounted) await _restart();
  }

  Future<void> _actions(ChatLine m) async {
    Feel.light();
    final choice = await showPanel<int>(
        context,
        (d) => [
              Text(m.name, textAlign: TextAlign.center, style: panelTitle),
              const SizedBox(height: 8),
              Text(tr('« ${m.text} »', '"${m.text}"'), textAlign: TextAlign.center, style: panelText),
              const SizedBox(height: 16),
              RopeButton(label: tr('Signaler ce message', 'Report this message'), width: 250, height: 50, fontSize: 17, onTap: () => Navigator.pop(d, 1)),
              const SizedBox(height: 8),
              RopeButton(label: tr('Bloquer ${m.name}', 'Block ${m.name}'), width: 250, height: 50, fontSize: 17, onTap: () => Navigator.pop(d, 2)),
              TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Annuler', 'Cancel'), style: panelText)),
            ]);
    if (!mounted) return;
    if (choice == 1) {
      if (await tryOnline(context, () => crew.report(m.id)) && mounted) {
        await tell(context, tr('Message signalé', 'Message reported'), tr('Merci, il sera regardé.', 'Thanks, it will be reviewed.'));
      }
    } else if (choice == 2) {
      final sure = await askSure(context, tr('Bloquer ${m.name} ?', 'Block ${m.name}?'),
          tr('Tu ne verras plus ses messages ni ses signes.', 'You won\'t see their messages or waves anymore.'), tr('Bloquer', 'Block'));
      if (sure && mounted) await _block(m.name, true);
    }
  }

  static String _time(int at) {
    final t = DateTime.fromMillisecondsSinceEpoch(at), now = DateTime.now();
    String two(int n) => '$n'.padLeft(2, '0');
    final hour = '${two(t.hour)}:${two(t.minute)}';
    return t.year == now.year && t.month == now.month && t.day == now.day ? hour : '${two(t.day)}/${two(t.month)} $hour';
  }

  Widget _bubble(ChatLine m) => Align(
        alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onTap: m.me ? null : () => _actions(m),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 270),
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 8),
            decoration: BoxDecoration(
              color: m.me ? const Color(0xFFD5F2EE) : Sea.cream,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: m.me ? Sea.teal : Sea.rowABorder, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!m.me) Text(m.name, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 13)),
              Text(m.text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16, height: 1.25)),
              Text(_time(m.at), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.25);
    final screen = MediaQuery.sizeOf(context).height, keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final lines = _messages.values.toList()..sort((a, b) => a.id - b.id);
    final list = Expanded(
      child: lines.isEmpty
          ? Center(child: Text(_loaded ? tr('Personne n\'a encore écrit.', 'Nobody has written yet.') : (_error ?? tr('Un instant…', 'One moment…')), textAlign: TextAlign.center, style: soft))
          : SingleChildScrollView(
              // Ancré en bas, sur le dernier message.
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final m in lines) ...[
                  if (m.id == _firstNew)
                    Padding(
                      key: _mark,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        const Expanded(child: Divider(color: Sea.coral, thickness: 2)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(tr('Nouveaux messages', 'New messages'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 12.5)),
                        ),
                        const Expanded(child: Divider(color: Sea.coral, thickness: 2)),
                      ]),
                    ),
                  _bubble(m),
                ],
              ]),
            ),
    );
    final field = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          controller: _field,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.send,
          // Le clavier reste ouvert après l'envoi.
          onEditingComplete: () {},
          onSubmitted: (_) => _send(),
          style: const TextStyle(color: Sea.ink, fontSize: 16, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            hintText: tr('Ton message', 'Your message'),
            counterText: '',
            isDense: true,
            filled: true,
            fillColor: Sea.cream,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
            suffixIcon: IconButton(
              tooltip: tr('Envoyer', 'Send'),
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send_rounded, color: Sea.tealShadow),
            ),
          ),
        ),
      ),
    );
    final error = _error != null && lines.isNotEmpty ? Text(_error!, textAlign: TextAlign.center, style: soft.copyWith(color: Sea.coralShadow)) : null;
    if (widget.embedded) return Column(children: [list, ?error, field]);
    return Padding(
      // Le champ reste au-dessus du clavier.
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: max(220.0, screen * 0.8 - keyboard),
        child: Column(children: [
          Text(tr('Chat d\'équipage', 'Crew chat'), style: Sea.titleStyle),
          Text(tr('Touche un message pour le signaler ou bloquer son auteur.', 'Tap a message to report it or block its author.'), textAlign: TextAlign.center, style: soft),
          const SizedBox(height: 4),
          list,
          if (_blocked.isNotEmpty)
            Wrap(alignment: WrapAlignment.center, children: [
              for (final name in _blocked)
                TextButton(onPressed: () => _block(name, false), child: Text(tr('Débloquer $name', 'Unblock $name'), style: soft)),
            ]),
          ?error,
          field,
        ]),
      ),
    );
  }
}
