import 'package:material_ui/material_ui.dart';

import '../data/features.dart';
import '../data/town.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'theme.dart';

/// Où mène une ligne de « Ma journée ». [carte] : la carte des régions.
enum DayTask { carte, route, quetes, boutique, port, equipage }

/// « Ma journée » : le prochain objectif, puis tout ce qui reste à faire aujourd'hui. Rend la ligne touchée.
Future<DayTask?> showMyDay(BuildContext context, Player player, {Widget? goal}) => showWoodSheet<DayTask>(
      context: context,
      isScrollControlled: true,
      wallet: false,
      builder: (ctx) => ListenableBuilder(
        listenable: Listenable.merge([player, Crew.instance]),
        builder: (ctx, _) {
          final rows = _rows(player);
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Text(tr('Ma journée', 'My day'), style: Sea.titleStyle, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                if (goal != null) ...[
                  goal,
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, DayTask.carte),
                    child: Text(tr('Voir la carte', 'See the map'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  ),
                ],
                for (final (i, r) in rows.indexed) _DayRow(i, r, onTap: () => Navigator.pop(ctx, r.task)),
              ]),
            ),
          );
        },
      ),
    );

typedef _Row = ({DayTask task, String icon, String title, String state, bool done});

/// Ce qui reste d'abord, ce qui est fait ensuite.
List<_Row> _rows(Player p) {
  final list = <_Row>[];
  if (p.roadHasReward) {
    list.add((task: DayTask.route, icon: 'chest', title: tr('Route des récompenses', 'Reward road'), state: tr('Un cadeau t\'attend', 'A gift is waiting'), done: false));
  }
  if (p.unlocked(Feature.defis)) {
    final quests = p.todayChallenges(), got = p.challengeClaimed.where((c) => c).length;
    final claim = p.claimableChallenges > 0 || (p.allChallengesClaimed && !p.challengeBonusClaimed);
    list.add((
      task: DayTask.quetes,
      icon: 'quest',
      title: tr('Quêtes du jour', 'Daily quests'),
      state: claim ? tr('À récupérer', 'Ready to claim') : tr('$got sur ${quests.length}', '$got of ${quests.length}'),
      done: p.challengeBonusClaimed,
    ));
  }
  if (p.unlocked(Feature.boutique) && p.unlocked(Feature.cartes) && p.dailyShopCard != null) {
    list.add((
      task: DayTask.boutique,
      icon: 'card',
      title: tr('Carte du jour', 'Card of the day'),
      state: p.dailyCardBought ? tr('Prise', 'Taken') : tr('À l\'échoppe', 'In the shop'),
      done: p.dailyCardBought,
    ));
  }
  if (p.unlocked(Feature.boutique) && p.unlocked(Feature.cartes) && p.doublonTargets.isNotEmpty) {
    list.add((
      task: DayTask.boutique,
      icon: 'card',
      title: tr('Doublon au choix', 'Duplicate of choice'),
      state: p.doublonBought ? tr('Pris', 'Taken') : tr('À l\'échoppe', 'In the shop'),
      done: p.doublonBought,
    ));
  }
  if (p.ascensions >= 3 && p.ascStarsFree > 0) {
    final s = p.ascStarsFree;
    list.add((
      task: DayTask.port,
      icon: 'star',
      title: tr('Constellations', 'Constellations'),
      state: tr('$s étoile${s > 1 ? 's' : ''} à placer', '$s star${s > 1 ? 's' : ''} to spend'),
      done: false,
    ));
  }
  if (p.unlocked(Feature.port)) {
    p.town.refreshMerchant();
    final ready = [for (final x in Place.values) if (p.town.ready(x)) x.label];
    final merchant = p.town.merchantFish;
    final parts = [
      if (p.town.goalReady != null) tr('un coffre', 'a chest'),
      if (ready.isNotEmpty) tr('${ready.length} à récolter', '${ready.length} to collect'),
      if (merchant != null) p.town.merchantReady ? tr('marchand prêt', 'merchant ready') : tr('marchand ${p.town.merchantGot}/${p.town.merchantNeed}', 'merchant ${p.town.merchantGot}/${p.town.merchantNeed}'),
    ];
    final text = parts.join(', ');
    list.add((
      task: DayTask.port,
      icon: 'port',
      title: 'Port',
      state: parts.isEmpty ? tr('Rien à récolter', 'Nothing to collect') : text[0].toUpperCase() + text.substring(1),
      done: parts.isEmpty,
    ));
  }
  if (Crew.instance.joined && p.crew.level > 0) {
    final (_, m, n) = p.crew.missions().first;
    list.add((task: DayTask.equipage, icon: 'crew', title: tr('Mission d\'équipage', 'Crew mission'), state: n >= m.goal ? tr('Faite', 'Done') : '${m.label} ($n/${m.goal})', done: n >= m.goal));
  }
  if (p.weeklyUnlocked) {
    final medals = p.weeklyMedals;
    list.add((task: DayTask.quetes, icon: 'trophy', title: tr('Plongée de la semaine', 'Weekly dive'), state: tr('$medals médaille${medals > 1 ? 's' : ''} sur 3', '$medals of 3 medals'), done: medals >= 3));
  }
  return [...list.where((r) => !r.done), ...list.where((r) => r.done)];
}

class _DayRow extends StatelessWidget {
  const _DayRow(this.index, this.row, {required this.onTap});
  final int index;
  final _Row row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          Feel.play(Sfx.clic);
          onTap();
        },
        child: Opacity(
          opacity: row.done ? 0.55 : 1,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: Sea.row(index),
            child: Row(children: [
              GameIcon(row.icon, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(row.title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(row.state, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13.5)),
                ]),
              ),
              Icon(row.done ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: row.done ? Sea.teal : Sea.title, size: 28),
            ]),
          ),
        ),
      );
}
