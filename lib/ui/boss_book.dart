import 'package:material_ui/material_ui.dart';

import '../data/boss_stars.dart';
import '../data/species.dart';
import '../data/zones.dart' show abyssDepth;
import '../game/dive_game.dart' show DiveOutcome;
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'dive_screen.dart';
import 'gauntlet.dart';
import 'sheets.dart' show FishIcon, Tabs;
import 'theme.dart';

/// Les boss d'un monde, leurs trois étoiles, et l'entraînement : un boss déjà rencontré se refait
/// quand on veut, sans récompense et sans rien changer à la partie.
/// [sunken] : seulement les boss engloutis, ou seulement les autres (null : tous).
/// [test] : tous les boss, en normal et en Apex (comptes que le serveur marque comme testeurs).
Future<void> showBossBook(BuildContext context, Player player, {int? world, bool? sunken, bool test = false}) {
  final worlds = [for (var w = 0; w < 4; w++) if (sunken == true ? player.abyssUnlockedOf(w) : test || player.worldUnlocked(w) || player.bestDepthOf(w) > 0) w];
  var w = worlds.contains(world ?? player.world) ? world ?? player.world : worlds.first;
  final names = [tr('Mer', 'Sea'), tr('Préhist.', 'Prehist.'), tr('Volcans', 'Volcanoes'), 'Astral'];
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, set) {
          final (got, all) = player.bossStarsOf(w, sunken: sunken);
          return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
            // De chaque côté, la place de la croix.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(test ? tr('Essayer un boss', 'Try a boss') : (sunken == true ? tr('Boss engloutis', 'Sunken bosses') : 'Boss'), style: Sea.titleStyle),
                  if (!test) ...[
                    const SizedBox(width: 14),
                    BossStarCount(got, all),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 10),
            if (worlds.length > 1) ...[
              Tabs(labels: [for (final w in worlds) names[w]], selected: worlds.indexOf(w), onTap: (i) => set(() => w = worlds[i])),
              const SizedBox(height: 10),
            ],
            if (!test) ...[
              GauntletButton(player: player, world: w, onDone: () => set(() {})),
              const SizedBox(height: 10),
            ],
            for (final (i, b) in bossLadderOf(w).indexed)
              if (sunken != null ? (b.minDepth >= abyssDepth) == sunken : test || b.minDepth < abyssDepth || player.abyssUnlockedOf(w)) _BossRow(player: player, boss: b, world: w, index: i, test: test),
          ]);
        },
      ),
    ),
  );
}

/// « ★ 12/48 »
class BossStarCount extends StatelessWidget {
  const BossStarCount(this.got, this.all, {super.key});
  final int got, all;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(7, 3, 11, 3),
        decoration: BoxDecoration(color: const Color(0xFFFFF3C9), borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.rare, width: 2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, color: Sea.rare, size: 22),
          const SizedBox(width: 3),
          Text('$got/$all', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
      );
}

String _starGoal(BossStar s, Species b) => switch (s) {
      BossStar.beaten => tr('Vaincu', 'Beaten'),
      BossStar.clean => tr('Sans erreur', 'No mistake'),
      BossStar.fast => _fastGoal(b),
    };

/// Le temps à tenir, et celui de l'Apex quand il diffère.
String _fastGoal(Species b) {
  final normal = bossParOf(b.id), apex = bossParOf(b.id, apex: true);
  final base = tr('En $normal s', 'In $normal s');
  return apex == normal ? base : '$base\nApex $apex s';
}

class _Star extends StatelessWidget {
  const _Star(this.star, this.boss, {required this.won, this.size = 26});
  final BossStar star;
  final Species boss;
  final bool won;
  final double size;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(won ? Icons.star_rounded : Icons.star_outline_rounded, color: won ? Sea.rare : const Color(0xFF9DB6BD), size: size),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_starGoal(star, boss),
              textAlign: TextAlign.center,
              style: TextStyle(color: won ? Sea.ink : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: size > 30 ? 14 : 12)),
        ),
      ]);
}

/// Les trois étoiles d'un combat : les nouvelles ([won]) surgissent. Sans aucune (entraînement), celles du combat.
class BossStarsRow extends StatelessWidget {
  const BossStarsRow({super.key, required this.player, required this.result, this.won = const [], this.size = 58});
  final Player player;
  final BossResult result;
  final List<BossStar> won;
  final double size;

  @override
  Widget build(BuildContext context) {
    final boss = speciesById(result.id);
    return Row(children: [
      for (final s in BossStar.values)
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: won.contains(s) ? 0 : 1, end: 1),
            duration: Duration(milliseconds: 500 + 250 * s.index),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: _Star(s, boss, won: won.isEmpty ? result.stars & s.bit != 0 : player.hasBossStar(result.id, s), size: size),
          ),
        ),
    ]);
  }
}

class _BossRow extends StatelessWidget {
  const _BossRow({required this.player, required this.boss, required this.world, required this.index, required this.test});
  final Player player;
  final Species boss;
  final int world, index;
  final bool test;

  @override
  Widget build(BuildContext context) {
    final met = test || player.bossStars.containsKey(boss.id);
    final full = BossStar.values.every((s) => player.hasBossStar(boss.id, s));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
      decoration: Sea.row(index, rare: full && !test),
      child: Row(children: [
        FishIcon(species: boss, size: 78, silhouette: !met),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(met ? boss.name : '???', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
              ),
              Text('${boss.minDepth.round()} m', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
            if (met && !test) ...[
              const SizedBox(height: 4),
              Row(children: [for (final s in BossStar.values) Expanded(child: _Star(s, boss, won: player.hasBossStar(boss.id, s)))]),
            ],
            if (met) ...[
              const SizedBox(height: 6),
              if (test)
                Row(children: [
                  Expanded(child: RopeButton(label: 'Normal', height: 42, fontSize: 15, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _train(context, player, boss, world: world, test: true))),
                  const SizedBox(width: 8),
                  Expanded(child: RopeButton(label: 'Apex', height: 42, fontSize: 15, onTap: () => _train(context, player, boss, world: world, apex: true, test: true))),
                ])
              else
                RopeButton(label: tr('S\'entraîner', 'Practice'), height: 42, fontSize: 15, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _train(context, player, boss, world: world)),
            ],
          ]),
        ),
      ]),
    );
  }
}

Future<void> _train(BuildContext context, Player player, Species boss, {required int world, bool apex = false, bool test = false}) async {
  Feel.play(Sfx.clic);
  await Sprites.focus(world);
  if (!context.mounted) return;
  Feel.ambience(Ambience.fond, world: world);
  final stats = player.trialDive(world, apex: apex);
  // En essai, l'explication du combat revient à chaque fois : c'est elle aussi qu'on vérifie.
  if (test) {
    stats.cards
      ..bossTutosSeen = {}
      ..bossTutorial = true
      ..harpoonTutorial = true;
  }
  final out = await Navigator.of(context).push(MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(stats: stats, boss: boss)));
  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
  final r = out?.boss;
  if (r != null && context.mounted) await showBossResult(context, player, r);
}

/// Le combat qui vient de finir : les étoiles, le temps et les erreurs. [won] : les étoiles nouvelles
/// (vide : un entraînement, rien n'est gagné).
Future<void> showBossResult(BuildContext context, Player player, BossResult r, {List<BossStar> won = const []}) {
  final boss = speciesById(r.id);
  final training = won.isEmpty;
  final pearls = won.fold(0, (n, s) => n + s.pearls);
  if (!training) Feel.play(Sfx.carteRare);
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(boss.name, textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          FishIcon(species: boss, size: 130),
          const SizedBox(height: 8),
          BossStarsRow(player: player, result: r, won: won),
          const SizedBox(height: 10),
          if (r.won)
            Text(
                switch (r.errors) {
                  0 => tr('${r.seconds.ceil()} secondes, sans erreur', '${r.seconds.ceil()} seconds, no mistake'),
                  1 => tr('${r.seconds.ceil()} secondes, 1 erreur', '${r.seconds.ceil()} seconds, 1 mistake'),
                  _ => tr('${r.seconds.ceil()} secondes, ${r.errors} erreurs', '${r.seconds.ceil()} seconds, ${r.errors} mistakes'),
                },
                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15))
          else
            Text(tr('Il s\'est échappé…', 'It got away…'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
          if (pearls > 0) ...[
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const GameIcon('pearl', size: 30),
              const SizedBox(width: 6),
              Text('+$pearls', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 24)),
            ]),
          ],
          const SizedBox(height: 14),
          RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
        ]),
      ),
    ),
  );
}
