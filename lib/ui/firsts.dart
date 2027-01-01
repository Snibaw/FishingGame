/// Les « premiers du jeu » : leur liste dans les classements, la ligne des fiches et l'annonce (lib/state/firsts.dart).
library;

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/boards.dart';
import '../state/firsts.dart';
import '../state/player.dart';
import 'portrait.dart' show gameText;
import 'sheets.dart' show FishIcon;
import 'theme.dart';

String _day(DateTime d) => tr('${d.day}/${d.month.toString().padLeft(2, '0')}', '${d.month}/${d.day}');

String _who(First f) => f.crew == null ? f.names.first : '${f.crew} : ${f.names.join(', ')}';

/// Une ligne : l'exploit, et qui l'a réussi le premier (ou « À prendre ! »).
class _FirstRow extends StatelessWidget {
  const _FirstRow({required this.picture, required this.title, required this.first, this.index = 0});
  final Widget picture;
  final String title;
  final First? first;
  final int index;

  @override
  Widget build(BuildContext context) {
    final f = first;
    return Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: Sea.row(index, rare: f?.me ?? false),
      child: Row(children: [
        picture,
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: gameText(13.5, Sea.ink)),
            Text(f == null ? tr('À prendre !', 'Up for grabs!') : _who(f), style: gameText(f == null ? 12.5 : 14, f == null ? Sea.coralShadow : Sea.title)),
          ]),
        ),
        if (f != null) ...[const SizedBox(width: 6), Text(_day(f.at), style: gameText(11, Sea.inkSoft))],
      ]),
    );
  }
}

/// L'onglet « Premiers du jeu » des classements : les exploits, les poissons et les boss.
class FirstsList extends StatefulWidget {
  const FirstsList({super.key, required this.player});
  final Player player;

  @override
  State<FirstsList> createState() => _FirstsListState();
}

class _FirstsListState extends State<FirstsList> {
  int _part = 0;

  @override
  Widget build(BuildContext context) {
    final src = BoardSource.current;
    final parts = [tr('Exploits', 'Feats'), tr('Poissons', 'Fish'), tr('Boss', 'Bosses')];
    final species = [for (final s in allSpecies) if (s.boss == (_part == 2)) s];
    final note = switch (_part) {
      1 => tr('Le premier à pêcher la couleur alternative', 'First to catch the alternate color'),
      2 => tr('Le premier à ramener une mutation zébrée', 'First to bring up a striped mutation'),
      _ => null,
    };
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final (i, label) in parts.indexed)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Feel.select();
              setState(() => _part = i);
            },
            child: Container(
              margin: const EdgeInsets.all(4),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
              decoration: BoxDecoration(color: i == _part ? Sea.coral : const Color(0x55052338), borderRadius: BorderRadius.circular(14)),
              child: Text(label, style: gameText(14, Colors.white)),
            ),
          ),
      ]),
      const SizedBox(height: 4),
      Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: const BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: RefreshIndicator(
            color: Sea.coral,
            onRefresh: src.refreshBoards,
            child: ListView.builder(
              key: ValueKey(_part),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(8, 12, 8, MediaQuery.paddingOf(context).bottom + 8),
              itemCount: (_part == 0 ? firstFeats.length : species.length) + (note == null ? 0 : 1),
              itemBuilder: (_, i) {
                if (note != null && i == 0) {
                  // La règle du classement, en bandeau : en petit texte gris, personne ne la voyait (Romain).
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Sea.coral,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Sea.gold, width: 3),
                    ),
                    child: Row(children: [
                      const Icon(Icons.emoji_events_rounded, color: Sea.gold, size: 30),
                      const SizedBox(width: 10),
                      Expanded(child: Text(note, textAlign: TextAlign.center, style: gameText(17, Colors.white))),
                    ]),
                  );
                }
                final j = note == null ? i : i - 1;
                if (_part == 0) {
                  final f = firstFeats[j];
                  return _FirstRow(index: j, picture: GameIcon(f.icon, size: 42), title: f.title, first: src.firsts[f.key]);
                }
                final s = species[j];
                final first = src.firsts[firstKeyOf(s)];
                // Une espèce jamais vue reste une surprise, sauf si quelqu'un y a déjà son nom.
                final known = first != null || widget.player.bestiary.containsKey(s.id);
                return _FirstRow(
                  index: j,
                  picture: SizedBox(width: 62, height: 38, child: FittedBox(child: FishIcon(species: s, size: 62, grey: !known))),
                  title: known ? s.name : '???',
                  first: first,
                );
              },
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Sur la fiche d'un poisson ou d'un boss : qui a eu le premier sa forme la plus rare.
class FirstLine extends StatefulWidget {
  const FirstLine({super.key, required this.species});
  final Species species;

  @override
  State<FirstLine> createState() => _FirstLineState();
}

class _FirstLineState extends State<FirstLine> {
  final _src = BoardSource.current;

  @override
  void initState() {
    super.initState();
    _src.addListener(_changed);
    // Le dernier classement connu suffit : on ne le redemande pas à chaque fiche.
    final at = _src.boardsAt;
    if (at == null || DateTime.now().difference(at).inMinutes >= 30) _src.refreshBoards();
  }

  @override
  void dispose() {
    _src.removeListener(_changed);
    super.dispose();
  }

  void _changed() => mounted ? setState(() {}) : null;

  @override
  Widget build(BuildContext context) {
    // Jamais connecté au serveur : on ne sait pas, on n'affiche rien.
    if (_src.boardsAt == null) return const SizedBox.shrink();
    final s = widget.species;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _FirstRow(
        picture: const GameIcon('first', size: 40),
        title: s.boss ? tr('Premier en mutation zébrée', 'First striped mutation') : tr('Premier en couleur alternative', 'First alternate color'),
        first: _src.firsts[firstKeyOf(s)],
      ),
    );
  }
}

/// « Premier du jeu ! » : ce que le joueur vient de décrocher.
Future<void> showFirstsWon(BuildContext context, List<String> keys) {
  Feel.heavy();
  final titles = [
    for (final k in keys)
      if (firstFeats.where((f) => f.key == k).firstOrNull case final f?)
        (f.icon, f.title)
      else if (allSpecies.where((s) => firstKeyOf(s) == k).firstOrNull case final s?)
        ('first', '${s.name} : ${s.boss ? tr('mutation zébrée', 'striped mutation') : tr('couleur alternative', 'alternate color')}'),
  ];
  if (titles.isEmpty) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const GameIcon('first', size: 110),
          const SizedBox(height: 8),
          Text(tr('PREMIER DU JEU !', 'FIRST IN THE GAME!'), textAlign: TextAlign.center, style: gameText(25, Sea.coralShadow)),
          Text(tr('Personne ne l\'avait fait avant toi. Ton nom est affiché !', 'Nobody had done it before you. Your name is on display!'),
              textAlign: TextAlign.center, style: gameText(13, Sea.inkSoft)),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Column(children: [
                for (final (i, (icon, title)) in titles.indexed)
                  Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: Sea.row(i),
                    child: Row(children: [GameIcon(icon, size: 40), const SizedBox(width: 10), Expanded(child: Text(title, style: gameText(14, Sea.ink)))]),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => Navigator.pop(d), child: Text(tr('Génial !', 'Awesome!'))),
        ]),
      ),
    ),
  );
}
