import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../state/dive_setup.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'theme.dart';

List<String> get _medalNames => ['Bronze', tr('Argent', 'Silver'), tr('Or', 'Gold')];

/// Une médaille de la semaine, pâlie tant qu'elle n'est pas gagnée.
class Medal extends StatelessWidget {
  const Medal({super.key, required this.rank, required this.won, this.size = 40});
  final int rank;
  final bool won;
  final double size;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: won ? 1 : 0.35,
        child: Image.asset('assets/ui/icons/medaille_${const ['bronze', 'argent', 'or'][rank]}.webp',
            width: size, height: size * 1.2, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      );
}

/// Règles et barème exact de la plongée de la semaine (aligné sur DiveSetup.weeklyScore).
Future<void> _showWeeklyInfo(BuildContext context, Player p) {
  Feel.play(Sfx.clic);
  final world = Player.worldNames[p.weeklyWorld()];
  Widget row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14))),
          const SizedBox(width: 10),
          Text(value, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 14)),
        ]),
      );
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Règles de la semaine', 'Weekly rules'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text(
              tr('Mer imposée : $world.\nCanne prêtée identique pour tous, sans tes cartes (double crochet inclus) et sans boss.\nRien n\'est vendu : seul ton meilleur score compte, avec essais illimités.',
                  'Sea of the week: $world.\nBorrowed rod identical for everyone, without your cards (double hook included) and no bosses.\nNothing is sold: only your best score counts, with unlimited tries.'),
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.3),
            ),
            const SizedBox(height: 12),
            Text(tr('Points gagnés', 'Points earned'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: Sea.row(0),
              child: Column(children: [
                row(tr('Profondeur', 'Depth'), tr('+1 pt / 10 m', '+1 pt / 10 m')),
                row(tr('Poisson commun', 'Common fish'), '+10 pts'),
                row(tr('Poisson peu commun', 'Uncommon fish'), '+20 pts'),
                row(tr('Poisson rare', 'Rare fish'), '+45 pts'),
                row(tr('Poisson épique', 'Epic fish'), '+90 pts'),
                row(tr('Poisson légendaire', 'Legendary fish'), '+200 pts'),
                row(tr('Variante', 'Variant'), '×2'),
                row(tr('Mutation (cumulable : ×4)', 'Mutation (stacks: ×4)'), '×2'),
              ]),
            ),
            const SizedBox(height: 10),
            Text(tr('Médailles', 'Medals'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: Sea.row(0),
              child: Column(children: [
                for (var i = 0; i < 3; i++) row(_medalNames[i], '${weeklyMedalPoints[i]} pts'),
              ]),
            ),
            const SizedBox(height: 14),
            Center(child: RopeButton(label: tr('Compris', 'Got it'), width: 180, height: 48, fontSize: 17, onTap: () => Navigator.pop(d))),
          ]),
        ),
      ),
    ),
  );
}

/// La plongée de la semaine, en tête des quêtes : canne prêtée, trois médailles à prendre.
class WeeklyCard extends StatelessWidget {
  const WeeklyCard({super.key, required this.player, required this.onDive});
  final Player player;
  final VoidCallback onDive;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final medals = p.weeklyMedals;
    final left = Player.weekStart(DateTime.now()).add(const Duration(days: 7, hours: 2)).difference(DateTime.now()).inDays;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF17A2AE), Color(0xFF1C4F86)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(tr('Plongée de la semaine', 'Dive of the week'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            ),
          ),
          const SizedBox(width: 8),
          Text(left <= 0 ? tr('Dernier jour', 'Last day') : tr('Encore $left j', '$left days left'), style: const TextStyle(color: Color(0xDDFFFFFF), fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(width: 6),
          Tooltip(
            message: tr('Classement de la semaine', 'Weekly leaderboard'),
            child: Material(
              color: const Color(0x33FFFFFF),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _showWeeklyBoard(context),
                child: const SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(Icons.emoji_events_rounded, color: Color(0xFFFFE082), size: 18),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: tr('Règles et points', 'Rules and scoring'),
            child: Material(
              color: const Color(0x33FFFFFF),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _showWeeklyInfo(context, p),
                child: const SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(Icons.info_outline_rounded, color: Colors.white, size: 18),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 2),
        Text(tr('${Player.worldNames[p.weeklyWorld()]}, avec une canne prêtée et sans tes cartes', '${Player.worldNames[p.weeklyWorld()]}, with a borrowed rod and without your cards'),
            style: const TextStyle(color: Color(0xEEFFFFFF), fontWeight: FontWeight.w600, fontSize: 13.5)),
        const SizedBox(height: 12),
        Row(children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: Container(
                margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: i < medals ? const Color(0x55FFFFFF) : const Color(0x22FFFFFF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  Medal(rank: i, won: i < medals, size: 34),
                  const SizedBox(height: 4),
                  Text('${weeklyMedalPoints[i]} pts', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
                  const SizedBox(height: 3),
                  if (i < medals)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFFB8F5C9), size: 20)
                  else
                    _Reward(p.weeklyReward(i), card: i == 2, forgeToken: i == 2 && p.forgeUnlocked),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text(p.weeklyBest > 0 ? tr('Ton record : ${p.weeklyBest} pts', 'Your record: ${p.weeklyBest} pts') : tr('Pas encore tentée', 'Not tried yet'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          RopeButton(label: p.weeklyBest > 0 ? tr('Rejouer', 'Play again') : tr('Plonger', 'Dive'), height: 44, fontSize: 17, onTap: onDive),
        ]),
      ]),
    );
  }
}

class _Reward extends StatelessWidget {
  const _Reward(this.r, {this.card = false, this.forgeToken = false});
  final (int, int) r;
  final bool card, forgeToken;

  @override
  Widget build(BuildContext context) {
    Widget bit(int n, String icon) => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(shortNumber(n), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(width: 3),
          GameIcon(icon, size: 16),
        ]);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        bit(r.$1, 'scale'),
        const SizedBox(width: 5),
        bit(r.$2, 'pearl'),
        if (card) ...[const SizedBox(width: 5), const GameIcon('card', size: 18)],
        if (forgeToken) ...[const SizedBox(width: 5), const GameIcon('jeton_forge', size: 18)],
      ]),
    );
  }
}

/// Résultat de la plongée de la semaine : le score, le record et les médailles qui tombent.
Future<void> showWeeklyResult(BuildContext context, Player player, {required int points, required int before, required List<int> won}) {
  final medals = player.weeklyMedals;
  final next = medals < 3 ? weeklyMedalPoints[medals] : null;
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Plongée de la semaine', 'Dive of the week'), textAlign: TextAlign.center, style: TextStyle(color: Sea.title, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text('$points pts', style: const TextStyle(color: Sea.ink, fontSize: 38, fontWeight: FontWeight.w900, height: 1)),
          const SizedBox(height: 4),
          Text(points > before && before > 0 ? tr('Nouveau record !', 'New record!') : (points > before ? tr('Premier score de la semaine', 'First score of the week') : tr('Record : $before pts', 'Record: $before pts')),
              style: TextStyle(color: points > before ? Sea.coralShadow : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: won.contains(i) ? 0 : 1, end: 1),
                  duration: Duration(milliseconds: 500 + 200 * i),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Medal(rank: i, won: i < medals, size: 52),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          for (final i in won)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                  tr('${_medalNames[i]} : +${shortNumber(player.weeklyReward(i).$1)} écailles, +${shortNumber(player.weeklyReward(i).$2)} perles${i == 2 ? (player.forgeUnlocked ? ', 1 carte, +1 Jeton de Forge' : ', une carte') : ''}',
                      '${_medalNames[i]}: +${shortNumber(player.weeklyReward(i).$1)} scales, +${shortNumber(player.weeklyReward(i).$2)} pearls${i == 2 ? (player.forgeUnlocked ? ', 1 card, +1 Forge Token' : ', one card') : ''}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
          if (won.isEmpty && next != null)
            Text(tr('Prochaine médaille à $next pts', 'Next medal at $next pts'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 14),
          RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
        ]),
      ),
    ),
  );
}

Future<void> _showWeeklyBoard(BuildContext context) {
  Feel.play(Sfx.clic);
  var tab = 0;
  final future = Online.instance.fetchWeeklyBoard();
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.78),
        child: FutureBuilder<Map<String, dynamic>?>(
          future: future,
          builder: (ctx, snap) {
            final data = snap.data;
            final top = (data?['top'] as List? ?? const []).cast<Map<String, dynamic>>();
            final crew = (data?['crew'] as List? ?? const []).cast<Map<String, dynamic>>();
            final me = data?['me'] as Map<String, dynamic>?;
            final rows = tab == 0 ? top : crew;
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Text(tr('Classement de la semaine', 'Weekly leaderboard'), style: Sea.titleStyle, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                Row(children: [
                  for (final (i, label) in [(0, tr('Mondial', 'Global')), (1, tr('Équipage', 'Crew'))]) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Feel.select();
                          setState(() => tab = i);
                        },
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tab == i ? Sea.coral : Sea.cream,
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: tab == i ? Sea.coralShadow : Sea.border, width: 2),
                          ),
                          child: Text(label, style: TextStyle(color: tab == i ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 12),
                if (snap.connectionState == ConnectionState.waiting)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: Sea.teal)))
                else if (data == null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(tr('Impossible de charger le classement.', 'Could not load leaderboard.'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
                  )
                else if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      tab == 0 ? tr('Aucun score cette semaine pour l\'instant.', 'No scores this week yet.') : tr('Aucun score dans ton équipage cette semaine.', 'No crew scores this week yet.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700),
                    ),
                  )
                else ...[
                  for (final (i, r) in rows.indexed)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: Sea.row(i, rare: r['me'] == true),
                      child: Row(children: [
                        SizedBox(width: 28, child: Text('${i + 1}', style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 16))),
                        Expanded(child: Text('${r['name'] ?? ''}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15))),
                        Text('${r['score'] ?? 0} pts', style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
                      ]),
                    ),
                  if (tab == 0 && me != null && (me['rank'] as num) > top.length)
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: Sea.row(0, rare: true),
                      child: Row(children: [
                        SizedBox(width: 36, child: Text('#${me['rank']}', style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 15))),
                        Expanded(child: Text(tr('Toi', 'You'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15))),
                        Text('${me['score']} pts', style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
                      ]),
                    ),
                ],
              ]),
            );
          },
        ),
      ),
    ),
  );
}

