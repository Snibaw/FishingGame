import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/dive_game.dart' show DiveOutcome;
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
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
    final best = min(n, player.gauntletBest[world] ?? 0);
    return RopeButton(
      label: tr('Défilé des boss · $best/$n', 'Boss gauntlet · $best/$n'),
      icon: 'rank_gauntlet',
      height: 52,
      fontSize: 17,
      onTap: () async {
        await _runGauntlet(context, player, world);
        onDone();
      },
    );
  }
}

/// Les bonus proposés entre deux boss.
enum _Boon {
  rescue(Tr('Seconde chance', 'Second chance'), Tr('Une erreur fatale de plus est pardonnée', 'One more fatal mistake is forgiven'), 'seconde_chance'),
  grip(Tr('Poigne', 'Grip'), Tr('Les boss suivants sont 15 % moins coriaces', 'The next bosses are 15% less tough'), 'moulinet'),
  calm(Tr('Sang-froid', 'Cool head'), Tr('Les combats vont 10 % moins vite', 'Fights run 10% slower'), 'p_ralenti'),
  hide(Tr('Cuir épais', 'Thick hide'), Tr('Tes erreurs coûtent 40 % de barre en moins', 'Your mistakes cost 40% less of the bar'), 'coque');

  const _Boon(this._label, this._text, this.icon);
  final Tr _label, _text;
  final String icon;
  String get label => _label.text;
  String get text => _text.text;
}

Future<void> _runGauntlet(BuildContext context, Player player, int world) async {
  final ladder = player.gauntletLadder(world);
  Feel.play(Sfx.clic);
  if (await _intro(context, player, world, ladder) != true || !context.mounted) return;

  var wins = 0, rescues = 0;
  final total = <String, int>{};
  var ease = 1.0, hurt = 1.0, speed = 1.0;
  final rng = Random();
  await Sprites.focus(world);
  while (context.mounted && wins < ladder.length) {
    Feel.ambience(Ambience.fond, world: world);
    final stats = player.gauntletDive(world, rescues: rescues, ease: ease, hurt: hurt, speed: speed);
    final out = await Navigator.of(context).push(MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(player: player, stats: stats, boss: ladder[wins])));
    final r = out?.boss;
    if (r == null || !r.won) break;
    wins++;
    // Noté tout de suite : un record ne se perd pas si le jeu se ferme.
    player.recordGauntlet(world, wins, ladder[wins - 1]).forEach((k, v) => total[k] = (total[k] ?? 0) + v);
    if (r.rescued) rescues = max(0, rescues - 1);
    if (wins == ladder.length || !context.mounted) break;
    final next = player.gauntletReward(world, ladder[wins], record: wins + 1 > (player.gauntletBest[world] ?? 0));
    final boon = await _pickBoon(context, ([..._Boon.values]..shuffle(rng)).take(3).toList(), wins, ladder[wins], total, next);
    if (boon == null) break;
    switch (boon) {
      case _Boon.rescue:
        rescues++;
      case _Boon.grip:
        ease = max(0.5, ease * 0.85);
      case _Boon.calm:
        speed = max(0.7, speed * 0.9);
      case _Boon.hide:
        hurt = max(0.3, hurt * 0.6);
    }
  }
  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
  if (context.mounted) await _end(context, wins, ladder.length, total, otherSea: world != player.world);
}

Widget _panel(List<Widget> children) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: children)),
      ),
    );

/// Des gains, chacun avec son dessin.
class _Gains extends StatelessWidget {
  const _Gains(this.gains, {this.size = 26});
  final Map<String, int> gains;
  final double size;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        spacing: 14,
        runSpacing: 4,
        children: [
          for (final g in gains.entries)
            if (g.value > 0)
              Row(mainAxisSize: MainAxisSize.min, children: [
                GameIcon(g.key, size: size),
                const SizedBox(width: 4),
                Text('+${shortNumber(g.value)}', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: size * 0.7)),
              ]),
        ],
      );
}

const _title = TextStyle(color: Sea.title, fontSize: 21, fontWeight: FontWeight.w900);
const _soft = TextStyle(color: Sea.inkSoft, fontSize: 15, fontWeight: FontWeight.w700);

Future<bool?> _intro(BuildContext context, Player player, int world, List<Species> ladder) {
  final n = ladder.length, best = player.gauntletBest[world] ?? 0;
  // Tout ce que rapporte le défilé mené jusqu'au bout.
  final all = <String, int>{};
  for (final (i, boss) in ladder.indexed) {
    player.gauntletReward(world, boss, record: i + 1 > best).forEach((k, v) => all[k] = (all[k] ?? 0) + v);
  }
  return showDialog<bool>(
    context: context,
    builder: (d) => _panel([
      Text(tr('Défilé des boss', 'Boss gauntlet'), style: _title),
      const SizedBox(height: 8),
      Text(
          tr('$n boss à la suite, avec une seule vie : la carte Seconde chance ne compte pas. Après chaque victoire, un bonus au choix.',
              '$n bosses in a row, with a single life: the Second Chance card does not count. After each win, pick a bonus.'),
          textAlign: TextAlign.center,
          style: _soft),
      const SizedBox(height: 8),
      Text(
          tr('Chaque boss battu paie, à chaque fois. Plus il est loin, plus il paie.',
              'Every boss you beat pays, every time. The further it is, the more it pays.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Sea.ink, fontSize: 14, fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      Text(tr('Jusqu\'au bout :', 'All the way:'), style: _soft),
      const SizedBox(height: 4),
      _Gains(all),
      const SizedBox(height: 14),
      RopeButton(label: tr('Partir', 'Start'), width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
      TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Pas maintenant', 'Not now'), style: const TextStyle(color: Sea.inkSoft))),
    ]),
  );
}

Future<_Boon?> _pickBoon(BuildContext context, List<_Boon> boons, int wins, Species next, Map<String, int> won, Map<String, int> prize) =>
    showDialog<_Boon>(
      context: context,
      barrierDismissible: false,
      // La touche retour n'arrête pas le défilé par mégarde.
      builder: (d) => PopScope(
        canPop: false,
        child: _panel([
          Text(tr('$wins boss vaincu${wins > 1 ? 's' : ''} !', '$wins boss${wins > 1 ? 'es' : ''} down!'), style: _title),
          const SizedBox(height: 6),
          _Gains(won),
          const SizedBox(height: 10),
          Text(tr('Au suivant : ${next.name}', 'Next: ${next.name}'), textAlign: TextAlign.center, style: _soft),
          FishIcon(species: next, size: 100),
          _Gains(prize, size: 22),
          const SizedBox(height: 10),
          for (final (i, b) in boons.indexed)
            GestureDetector(
              onTap: () {
                Feel.select();
                Navigator.pop(d, b);
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: Sea.row(i),
                child: Row(children: [
                  GameIcon(b.icon, size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5)),
                      Text(b.text, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                    ]),
                  ),
                ]),
              ),
            ),
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Arrêter là', 'Stop here'), style: const TextStyle(color: Sea.inkSoft))),
        ]),
      ),
    );

Future<void> _end(BuildContext context, int wins, int all, Map<String, int> gains, {required bool otherSea}) => showDialog<void>(
      context: context,
      builder: (d) => _panel([
        Text(wins == all ? tr('Défilé terminé !', 'Gauntlet cleared!') : tr('Fin du défilé', 'End of the gauntlet'), style: _title),
        const SizedBox(height: 8),
        Text('$wins/$all', style: const TextStyle(color: Sea.ink, fontSize: 40, fontWeight: FontWeight.w900)),
        if (gains.isNotEmpty) ...[
          Text(tr('Ton butin', 'Your loot'), style: _soft),
          const SizedBox(height: 8),
          _Gains(gains, size: 32),
          if (otherSea) ...[
            const SizedBox(height: 6),
            Text(tr('L\'or est dans la bourse de cette mer.', 'The gold is in that sea\'s purse.'), textAlign: TextAlign.center, style: _soft),
          ],
        ],
        const SizedBox(height: 14),
        RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
      ]),
    );
