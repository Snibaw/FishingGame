import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'dive_screen.dart';
import 'sheets.dart' show FishIcon, Tabs;
import 'theme.dart';

/// « Essayer un boss » : un combat tout de suite, sans récompense et sans rien changer à la partie.
/// Réservé aux comptes que le serveur marque comme testeurs.
Future<void> showBossTrial(BuildContext context, Player player) {
  var world = player.world;
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, set) {
          final bosses = bossLadderOf(world);
          return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
            Text(tr('Essayer un boss', 'Try a boss'), style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Tabs(
              labels: [tr('Mer', 'Sea'), tr('Préhist.', 'Prehist.'), tr('Volcans', 'Volcanoes'), 'Astral'],
              selected: world,
              onTap: (w) => set(() => world = w),
            ),
            const SizedBox(height: 10),
            for (final (i, b) in bosses.indexed)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                decoration: Sea.row(i),
                child: Row(children: [
                  FishIcon(species: b, size: 78),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.name, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                      Text('${b.minDepth.round()} m', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(child: RopeButton(label: 'Normal', height: 42, fontSize: 15, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _fight(context, player, b, false))),
                        const SizedBox(width: 8),
                        Expanded(child: RopeButton(label: 'Apex', height: 42, fontSize: 15, onTap: () => _fight(context, player, b, true))),
                      ]),
                    ]),
                  ),
                ]),
              ),
          ]);
        },
      ),
    ),
  );
}

Future<void> _fight(BuildContext context, Player player, Species boss, bool apex) async {
  Feel.play(Sfx.clic);
  await Sprites.focus(boss.world);
  if (!context.mounted) return;
  Feel.ambience(Ambience.fond, world: boss.world);
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DiveScreen(stats: player.trialDive(boss.world, apex: apex), boss: boss)));
  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
}
