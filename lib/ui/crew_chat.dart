import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'account_sheet.dart';
import 'help_screen.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

/// La discussion est-elle ouverte ? La bulle se cache pendant ce temps.
final chatOpen = ValueNotifier<bool>(false);

/// La discussion : un panneau à part, qui s'ouvre par-dessus n'importe quel menu et le laisse en place en se fermant.
/// Un canal pour tout l'équipage, et un par équipier pour les messages privés.
/// [newest] : ouvre la discussion qui a le dernier message non lu, au lieu de [to].
Future<void> showCrewChat(BuildContext context, {String? to, bool newest = false}) async {
  if (chatOpen.value) return;
  if (newest) to = Crew.instance.newestUnread;
  chatOpen.value = true;
  Feel.play(Sfx.clic);
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr('Fermer', 'Close'),
      barrierColor: const Color(0x66031523),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, _, _) => _ChatPanel(to: to),
      transitionBuilder: (_, a, _, child) =>
          SlideTransition(position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    );
  } finally {
    chatOpen.value = false;
  }
}

class _ChatPanel extends StatefulWidget {
  const _ChatPanel({this.to});
  final String? to;

  @override
  State<_ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<_ChatPanel> {
  /// L'équipier de la conversation privée, ou null : tout l'équipage.
  late String? _to = widget.to;

  /// L'onglet choisi à l'ouverture, amené à l'écran s'il est au bout de la rangée.
  final _opened = GlobalKey();

  /// Ce qui était lu à l'ouverture : l'ordre des onglets en dépend.
  late final Map<String, int> _readAtOpening;

  @override
  void initState() {
    super.initState();
    _readAtOpening = Crew.instance.dmReadMarks;
    if (widget.to == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _opened.currentContext;
      if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final crew = Crew.instance;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        // Le champ reste au-dessus du clavier.
        padding: EdgeInsets.only(bottom: keyboard),
        child: SizedBox(
          width: min(400, size.width * 0.9),
          height: double.infinity,
          child: Material(
            color: const Color(0xFFFFFDF7),
            elevation: 12,
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              right: false,
              child: Column(children: [
                Container(
                  color: const Color(0xFF0E5C8C),
                  padding: const EdgeInsets.fromLTRB(8, 6, 6, 6),
                  child: Row(children: [
                    IconButton(tooltip: tr('Fermer', 'Close'), onPressed: () => Navigator.pop(context), icon: const CrossDot(onDark: true)),
                    Expanded(
                      child: ListenableBuilder(
                        listenable: crew,
                        builder: (_, _) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(children: [
                            _channel(null, tr('Équipage', 'Crew'), crew.unreadIn(null)),
                            for (final m in crew.chatOrder(_readAtOpening)) _channel(m.name, m.name, crew.unreadIn(m.name), online: m.online),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _Chat(key: ValueKey(_to), to: _to))),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _channel(String? name, String label, int unread, {bool online = false}) {
    final chosen = name == _to;
    return Padding(
      key: name != null && name == widget.to ? _opened : null,
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: () => setState(() => _to = name),
        child: Badge(
          isLabelVisible: unread > 0 && !chosen,
          label: Text('$unread'),
          backgroundColor: Sea.coral,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: chosen ? Sea.cream : const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(16)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (online) const Padding(padding: EdgeInsets.only(right: 5), child: Icon(Icons.circle, size: 9, color: Color(0xFF7CE38B))),
              Text(label, style: TextStyle(color: chosen ? Sea.title : Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Chat extends StatefulWidget {
  const _Chat({super.key, this.to});
  final String? to;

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

  /// Battements depuis le dernier message : une discussion calme est relue moins souvent (3, puis 6, puis 12 s).
  int _quiet = 0;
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
    _since = crew.chatReadOf(widget.to);
    // Les appels à l'aide changent avec le signe de vie, pas avec les messages.
    crew.addListener(_news);
    _load();
    _timer = Timer.periodic(_pace, (_) {
      // Recouvert (une question par-dessus) : rien n'est lu à la place du joueur.
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      _quiet++;
      if (Online.instance.serverDown.value) {
        if (_quiet % 20 == 0) _load();
      } else if (_quiet <= 10 || _quiet % (_quiet <= 40 ? 2 : 4) == 0) {
        _load();
      }
    });
  }

  void _news() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    crew.removeListener(_news);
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
    final news = await crew.chat(after: _messages.keys.fold(0, max), text: text, to: widget.to);
    if (!mounted || round != _round) return;
    final opening = !_loaded && round == 0;
    if (news.messages.isNotEmpty) _quiet = 0;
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
    crew.readChat(_messages.keys.fold(0, max), from: widget.to);
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || _sending) return;
    if (!await acceptRules(context) || !mounted || _sending) return;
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
              if (!m.me && widget.to == null) Text(m.name, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 13)),
              Text(m.text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16, height: 1.25)),
              Text(_time(m.at), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11)),
            ]),
          ),
        ),
      );

  /// Un appel à l'aide encore ouvert prend la place de son message.
  Widget _helpCard(HelpCall call) {
    final boss = speciesById(call.boss);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: Sea.row(0, rare: true),
      child: Column(children: [
        Text(call.mine ? tr('Ton appel à l\'aide', 'Your call for help') : tr('${call.by} a besoin d\'aide !', '${call.by} needs help!'),
            textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 18)),
        Text(boss.name, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
        SizedBox(height: 90, child: Center(child: FishIcon(species: boss, size: 180))),
        RopeButton(
            label: call.mine ? tr('Voir', 'View') : tr('Rejoindre', 'Join'),
            icon: 'flare',
            width: 220,
            height: 46,
            fontSize: 18,
            onTap: () => showHelp(context, call.by)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.25);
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
                  if (widget.to == null ? crew.helps.where((h) => h.message == m.id).firstOrNull : null case final call?) _helpCard(call) else _bubble(m),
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
              icon: const GameIcon('envoyer', size: 30),
            ),
          ),
        ),
      ),
    );
    final error = _error != null && lines.isNotEmpty ? Text(_error!, textAlign: TextAlign.center, style: soft.copyWith(color: Sea.coralShadow)) : null;
    return Column(children: [
      list,
      if (_blocked.isNotEmpty)
        Wrap(alignment: WrapAlignment.center, children: [
          for (final name in _blocked)
            TextButton(onPressed: () => _block(name, false), child: Text(tr('Débloquer $name', 'Unblock $name'), style: soft)),
        ]),
      ?error,
      field,
    ]);
  }
}
