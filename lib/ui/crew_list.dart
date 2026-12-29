import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'account_sheet.dart';
import 'flag_studio.dart' show showFlag;
import 'portrait.dart';
import 'profile_sheet.dart';
import 'theme.dart';

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18);

/// La page des équipages du jeu, pour qui en a déjà un.
Future<void> showCrewList(BuildContext context, Crew crew) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: Sea.cream,
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'serif'),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(children: [
                const BackArrow(onDark: false),
                const SizedBox(width: 6),
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Les équipages', 'Crews'), style: gameText(25, Sea.title)))),
                // La même largeur que la flèche, pour que le titre reste au milieu.
                const SizedBox(width: 6 + BackArrow.size),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 20), children: [CrewList(crew: crew)]),
            ),
          ]),
        ),
      ),
    ),
  ));
}

/// Tous les équipages du jeu, les plus avancés d'abord. Toucher un équipage montre ses membres.
class CrewList extends StatefulWidget {
  const CrewList({super.key, required this.crew});
  final Crew crew;

  @override
  State<CrewList> createState() => _CrewListState();
}

class _CrewListState extends State<CrewList> {
  List<ListedCrew>? _list;
  String? _error;
  bool _onlyJoinable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.crew.allCrews();
      if (!mounted) return;
      setState(() {
        _list = list;
        _error = null;
      });
    } on OnlineError catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _join(BuildContext context, ListedCrew c) async {
    if (await tryOnline(context, () => widget.crew.walkIn(c))) {
      Feel.play(Sfx.carteRare);
    } else if (mounted) {
      // Complet ou refermé entre-temps : la liste est à refaire.
      await _load();
    }
  }

  Future<void> _apply(BuildContext context, ListedCrew c) async {
    if (await tryOnline(context, () => widget.crew.applyToCrew(c))) {
      Feel.play(Sfx.clic);
      if (mounted) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: _error != null
            ? Text(_error!, textAlign: TextAlign.center, style: _soft)
            : const Center(child: CircularProgressIndicator(color: Sea.teal)),
      );
    }
    final shown = _onlyJoinable ? list.where((c) => c.join || c.apply).toList() : list;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!widget.crew.joined)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            for (final (v, label) in [(false, tr('Tous', 'All')), (true, tr('Ouverts / Candidatures', 'Open / Apply'))]) ...[
              if (v) const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Feel.select();
                    setState(() => _onlyJoinable = v);
                  },
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _onlyJoinable == v ? Sea.teal : Sea.cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _onlyJoinable == v ? Sea.tealShadow : Sea.border, width: 2),
                    ),
                    child: Text(label, style: TextStyle(color: _onlyJoinable == v ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
                  ),
                ),
              ),
            ],
          ]),
        ),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(tr('Aucun équipage ouvert avec des places pour le moment.', 'No open crews with free spots right now.'), textAlign: TextAlign.center, style: _soft),
        ),
      for (final (i, c) in shown.indexed)
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showCrew(context, c),
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
            decoration: Sea.row(i, rare: c.mine),
            child: Row(children: [
              SizedBox(width: 26, child: Text('${i + 1}', textAlign: TextAlign.center, style: gameText(17, Sea.title))),
              const SizedBox(width: 6),
              _Pennant(c.flag, width: 52),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: _strong),
                  Text(tr('Niveau ${c.level} · ${c.members.length}/${c.max} pêcheurs', 'Level ${c.level} · ${c.members.length}/${c.max} fishers'), style: _soft),
                  if (c.trophies > 0) _Trophies(c.trophies),
                  if (c.online > 0) Text(tr('${c.online} en ligne', '${c.online} online'), style: _soft.copyWith(color: Sea.tealShadow)),
                ]),
              ),
              if (c.join && !widget.crew.joined) ...[
                const SizedBox(width: 8),
                RopeButton(label: tr('Rejoindre', 'Join'), width: 112, height: 46, fontSize: 15, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _join(context, c)),
              ] else if (c.apply && !widget.crew.joined) ...[
                const SizedBox(width: 8),
                RopeButton(
                  label: c.applied ? tr('Envoyée', 'Sent') : tr('Postuler', 'Apply'),
                  width: 112,
                  height: 46,
                  fontSize: 15,
                  color: c.applied ? const Color(0xFFB9CDD0) : Sea.coral,
                  shadow: c.applied ? const Color(0xFF93ABAF) : Sea.coralShadow,
                  onTap: c.applied ? null : () => _apply(context, c),
                ),
              ],
            ]),
          ),
        ),
    ]);
  }
}

/// Les Abordages gagnés par l'équipage.
class _Trophies extends StatelessWidget {
  const _Trophies(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const GameIcon('trophy', size: 18),
        const SizedBox(width: 4),
        Text(count > 1 ? tr('$count trophées', '$count trophies') : tr('1 trophée', '1 trophy'), style: _soft.copyWith(color: Sea.rareShadow)),
      ]);
}

class _Pennant extends StatelessWidget {
  const _Pennant(this.flag, {required this.width});
  final CrewFlag? flag;
  final double width;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: width, child: Center(child: flag == null ? GameIcon('crew', size: width * 0.8) : FlagPicture(flag!, width: width)));
}

/// Un équipage : son fanion, son niveau et ses membres. Toucher un pêcheur montre son profil.
Future<void> _showCrew(BuildContext context, ListedCrew c) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (ctx, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(12, 16, 12, 20), children: [
        Center(
          child: GestureDetector(
            // Un fanion dessiné peut être signalé d'ici, au nom d'un de ses membres.
            onTap: c.flag == null || c.mine || c.members.isEmpty ? null : () => showFlag(ctx, c.flag!, owner: c.members.first.name),
            child: _Pennant(c.flag, width: 110),
          ),
        ),
        const SizedBox(height: 8),
        Text(c.name, style: Sea.titleStyle, textAlign: TextAlign.center),
        Text(tr('Niveau ${c.level} · ${c.members.length}/${c.max} pêcheurs', 'Level ${c.level} · ${c.members.length}/${c.max} fishers'), textAlign: TextAlign.center, style: _soft),
        if (c.trophies > 0) Center(child: _Trophies(c.trophies)),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (_, box) {
          final width = box.maxWidth / 4;
          return Wrap(runSpacing: 12, children: [
            for (final m in c.members)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  final player = Crew.instance.player;
                  m.me && player != null ? showMyProfile(ctx, player) : showProfile(ctx, m.name);
                },
                child: SizedBox(
                  width: width,
                  child: Center(child: Portrait(face: m.character, size: width - 18, label: m.me ? tr('Toi', 'You') : m.name, chief: m.chief)),
                ),
              ),
          ]);
        }),
      ]),
    ),
  );
}
