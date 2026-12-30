import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/dive_game.dart' show DiveOutcome;
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'boss_book.dart' show showBossResult;
import 'dive_screen.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

/// Il faut avoir rencontré au moins ce nombre de boss dans le monde pour les enchaîner.
const gauntletMin = 3;

/// En haut des boss d'un monde : le défilé, ou ce qu'il manque pour l'ouvrir.
class GauntletButton extends StatelessWidget {
  const GauntletButton({super.key, required this.player, required this.world, required this.onDone});
  final Player player;
  final int world;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final n = player.gauntletLadder(world).length;
    if (n < gauntletMin) {
      return Text(
          tr('Défilé des boss : il s\'ouvre quand tu connais $gauntletMin boss de ce monde.', 'Boss gauntlet: opens once you know $gauntletMin bosses of this world.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13));
    }
    final best = min(n, player.gauntletBoardBest[world] ?? 0);
    final apexOpen = player.apexWorlds.contains(world) || player.bathyscapheStage >= 1;
    final bestApex = min(n, player.gauntletApexBest[world] ?? 0);
    if (!apexOpen) {
      return RopeButton(
        label: tr('Défilé des boss ($best/$n)', 'Boss gauntlet ($best/$n)'),
        icon: 'rank_gauntlet',
        height: 52,
        fontSize: 17,
        onTap: () async {
          await _runGauntlet(context, player, world, apex: false);
          onDone();
        },
      );
    }
    return Row(children: [
      Expanded(
        child: RopeButton(
          label: tr('Défilé ($best/$n)', 'Gauntlet ($best/$n)'),
          icon: 'rank_gauntlet',
          height: 52,
          fontSize: 15,
          onTap: () async {
            await _runGauntlet(context, player, world, apex: false);
            onDone();
          },
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: RopeButton(
          label: tr('Apex ($bestApex/$n)', 'Apex ($bestApex/$n)'),
          icon: 'couronne_apex',
          height: 52,
          fontSize: 15,
          color: const Color(0xFFC62828),
          shadow: const Color(0xFF7F1414),
          onTap: () async {
            await _runGauntlet(context, player, world, apex: true);
            onDone();
          },
        ),
      ),
    ]);
  }
}

Future<void> _runGauntlet(BuildContext context, Player player, int world, {bool apex = false}) async {
  final ladder = player.gauntletLadder(world);
  Feel.play(Sfx.clic);
  if (await _intro(context, player, world, ladder, apex: apex) != true || !context.mounted) return;

  var wins = 0;
  final total = <String, num>{};
  final goldBefore = player.goldOf(world);
  await Sprites.focus(world);
  while (context.mounted && wins < ladder.length) {
    Feel.ambience(Ambience.fond, world: world);
    final stats = player.gauntletDive(world, apex: apex);
    final out = await Navigator.of(context).push(MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(player: player, stats: stats, boss: ladder[wins])));
    final r = out?.boss;
    if (r == null || !r.won) break;
    // Les étoiles des boss se gagnent aussi ici (Romain, 30/12).
    final stars = player.recordBossFight(r);
    wins++;
    // Noté tout de suite : un record ne se perd pas si le jeu se ferme.
    final got = player.recordGauntlet(world, wins, ladder[wins - 1], apex: apex);
    got.forEach((k, v) => total[k] = (total[k] ?? 0) + v);
    if (stars.isNotEmpty && context.mounted) await showBossResult(context, player, r, won: stars);
    if (wins == ladder.length || !context.mounted) break;
    final bestMap = apex ? player.gauntletApexBest : player.gauntletBest;
    final next = player.gauntletReward(world, ladder[wins], record: wins + 1 > (bestMap[world] ?? 0), apex: apex);
    final keepGoing = await _nextBoss(context, world, wins, ladder.length, ladder[wins], got, total, next);
    if (keepGoing != true) break;
  }
  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
  if (context.mounted) {
    await _end(context, world, wins, ladder.length, total, goldBefore: goldBefore, goldAfter: player.goldOf(world), otherSea: world != player.world);
  }
}

Widget _panel(List<Widget> children, {EdgeInsets padding = const EdgeInsets.fromLTRB(20, 22, 20, 16)}) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: padding,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: children)),
      ),
    );

/// Des gains, chacun avec son dessin.
class _Gains extends StatelessWidget {
  const _Gains(this.gains, {this.size = 26});
  final Map<String, num> gains;
  final double size;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 6,
        children: [
          for (final g in gains.entries)
            if (g.value > 0)
              Row(mainAxisSize: MainAxisSize.min, children: [
                GameIcon(g.key, size: size),
                const SizedBox(width: 5),
                Text('+${shortNumber(g.value)}', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: size * 0.7)),
              ]),
        ],
      );
}

const _title = TextStyle(color: Sea.title, fontSize: 21, fontWeight: FontWeight.w900);
const _soft = TextStyle(color: Sea.inkSoft, fontSize: 15, fontWeight: FontWeight.w700);

Future<bool?> _intro(BuildContext context, Player player, int world, List<Species> ladder, {bool apex = false}) {
  final n = ladder.length, best = (apex ? player.gauntletApexBest[world] : player.gauntletBest[world]) ?? 0;
  final sea = Player.worldNames[world.clamp(0, Player.worldNames.length - 1)];
  // Tout ce que rapporte le défilé mené jusqu'au bout.
  final all = <String, num>{};
  for (final (i, boss) in ladder.indexed) {
    player.gauntletReward(world, boss, record: i + 1 > best, apex: apex).forEach((k, v) => all[k] = (all[k] ?? 0) + v);
  }
  return showDialog<bool>(
    context: context,
    builder: (d) => _panel([
      Text(tr('Défilé des boss', 'Boss gauntlet'), style: _title),
      const SizedBox(height: 10),
      Text(
          tr('$n boss à la suite, avec une seule vie et sans aucun bonus : la carte Seconde chance ne compte pas. Les étoiles des boss se gagnent aussi.',
              '$n bosses in a row, with a single life and no bonuses: the Second Chance card does not count. Boss stars can be earned too.'),
          textAlign: TextAlign.center,
          style: _soft),
      const SizedBox(height: 10),
      Text(
          tr('Chaque boss battu paie tout de suite, à chaque fois, dans la bourse de $sea. Plus il est loin, plus il paie.',
              'Every boss you beat pays right away, every time, into the purse of $sea. The further it is, the more it pays.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Sea.ink, fontSize: 14, fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      Text(tr('Total cumulé jusqu\'au bout :', 'Cumulative total all the way:'), style: _soft),
      const SizedBox(height: 6),
      _Gains(all),
      const SizedBox(height: 16),
      RopeButton(label: tr('Partir', 'Start'), width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
      const SizedBox(height: 4),
      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Pas maintenant', 'Not now'), style: const TextStyle(color: Sea.inkSoft))),
    ]),
  );
}

Future<bool?> _nextBoss(
  BuildContext context,
  int world,
  int wins,
  int totalCount,
  Species next,
  Map<String, num> last,
  Map<String, num> won,
  Map<String, num> prize,
) {
  final sea = Player.worldNames[world.clamp(0, Player.worldNames.length - 1)];
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    // La touche retour n'arrête pas le défilé par mégarde.
    builder: (d) => PopScope(
      canPop: false,
      child: _panel(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 16),
        [
          Text(tr('$wins boss vaincu${wins > 1 ? 's' : ''} !', '$wins boss${wins > 1 ? 'es' : ''} defeated!'), style: _title),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFE7F3F2), borderRadius: BorderRadius.circular(20)),
            child: Text(
              tr('Progression : $wins / $totalCount', 'Progress: $wins / $totalCount'),
              style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 13),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: Sea.row(0),
            child: Column(children: [
              Text(tr('Gagné (crédité : $sea)', 'Earned (credited: $sea)'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5)),
              const SizedBox(height: 8),
              _Gains(last, size: 28),
              if (wins > 1) ...[
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xFFDCE7E4)),
                const SizedBox(height: 10),
                Text(tr('Total du défilé', 'Gauntlet total'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
                const SizedBox(height: 6),
                _Gains(won, size: 20),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: Sea.row(1),
            child: Column(children: [
              Text(tr('Boss suivant', 'Next boss'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5)),
              const SizedBox(height: 6),
              Text(next.name, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 8),
              FishIcon(species: next, size: 104),
              const SizedBox(height: 10),
              Text(tr('À gagner', 'Reward'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
              const SizedBox(height: 6),
              _Gains(prize, size: 22),
            ]),
          ),
          const SizedBox(height: 20),
          RopeButton(label: tr('Combattre', 'Fight'), width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
          const SizedBox(height: 6),
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Arrêter là', 'Stop here'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700))),
        ],
      ),
    ),
  );
}

Future<void> _end(
  BuildContext context,
  int world,
  int wins,
  int all,
  Map<String, num> gains, {
  required double goldBefore,
  required double goldAfter,
  required bool otherSea,
}) {
  final sea = Player.worldNames[world.clamp(0, Player.worldNames.length - 1)];
  return showDialog<void>(
    context: context,
    builder: (d) => _panel([
      Text(wins == all ? tr('Défilé terminé !', 'Gauntlet cleared!') : tr('Fin du défilé', 'End of the gauntlet'), style: _title),
      const SizedBox(height: 8),
      Text('$wins/$all', style: const TextStyle(color: Sea.ink, fontSize: 40, fontWeight: FontWeight.w900)),
      if (gains.isNotEmpty) ...[
        Text(tr('Ton butin (déjà crédité)', 'Your loot (already credited)'), style: _soft),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.65, end: 1.0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.elasticOut,
          builder: (_, s, child) => Transform.scale(scale: s, child: child),
          child: _Gains(gains, size: 32),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: Sea.row(0, rare: otherSea),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const GameIcon('coin', size: 22),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tr('Bourse de $sea : ${shortNumber(goldBefore)} → ${shortNumber(goldAfter)}',
                    '$sea purse: ${shortNumber(goldBefore)} → ${shortNumber(goldAfter)}'),
                textAlign: TextAlign.center,
                style: TextStyle(color: otherSea ? Sea.coralShadow : Sea.ink, fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 14),
      RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
    ]),
  );
}
