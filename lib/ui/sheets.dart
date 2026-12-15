import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';

/// Un poisson dessiné, pour les menus.
class FishIcon extends StatelessWidget {
  const FishIcon({super.key, required this.species, this.size = 80, this.silhouette = false});

  final Species species;
  final double size;
  final bool silhouette;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.6,
      child: CustomPaint(painter: _FishPainter(species, silhouette)),
    );
  }
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.s, this.silhouette);

  final Species s;
  final bool silhouette;

  @override
  void paint(Canvas canvas, Size size) {
    final len = min(size.width * 0.78, size.height / max(0.4, s.bodyRatio * 1.3));
    drawFish(canvas, s, Offset(size.width * 0.54, size.height / 2),
        length: len, silhouette: silhouette, showMouth: false);
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) => old.s != s || old.silhouette != silhouette;
}

const _sheetColor = Color(0xFF0D2740);

Future<void> showCatchDialog(BuildContext context, Catch c, int levelBefore, int levelAfter) {
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: _sheetColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.species.rarity.color, width: 2),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.isNew) const _Tag('Nouvelle espèce !', Color(0xFFFFD54F)),
          if (c.isRecord) const _Tag('Record de taille !', Color(0xFF7CFC9A)),
          const SizedBox(height: 8),
          FishIcon(species: c.species, size: 180),
          const SizedBox(height: 8),
          Text(c.species.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(c.species.rarity.label, style: TextStyle(color: c.species.rarity.color, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Text('${c.sizeCm.toStringAsFixed(1)} cm', style: const TextStyle(fontSize: 18, color: Colors.white70)),
          const SizedBox(height: 12),
          Text('+${c.value} or   ·   +${c.xp} XP',
              style: const TextStyle(fontSize: 18, color: Color(0xFFFFD54F), fontWeight: FontWeight.w600)),
          if (levelAfter > levelBefore) ...[
            const SizedBox(height: 12),
            _Tag('Niveau $levelAfter !', const Color(0xFF8BE9FD)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Super')),
      ],
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }
}

Future<void> showUpgradesSheet(BuildContext context, Player player) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              const Text('Canne à pêche', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
              const Spacer(),
              Text('${player.gold} or', style: const TextStyle(fontSize: 18, color: Color(0xFFFFD54F))),
            ]),
            const SizedBox(height: 12),
            for (final u in Upgrade.values) _UpgradeTile(player: player, upgrade: u),
          ],
        ),
      ),
    ),
  );
}

class _UpgradeTile extends StatelessWidget {
  const _UpgradeTile({required this.player, required this.upgrade});

  final Player player;
  final Upgrade upgrade;

  @override
  Widget build(BuildContext context) {
    final lvl = player.levelOf(upgrade);
    final maxed = lvl >= upgrade.maxLevel;
    final cost = upgrade.costAt(lvl);
    return Card(
      color: const Color(0xFF14385A),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${upgrade.label}  ·  niv. $lvl',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
                  Text(upgrade.description, style: const TextStyle(color: Colors.white60)),
                  const SizedBox(height: 4),
                  Text(
                    maxed ? upgrade.effectAt(lvl) : '${upgrade.effectAt(lvl)}  →  ${upgrade.effectAt(lvl + 1)}',
                    style: const TextStyle(color: Color(0xFF8BE9FD)),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: player.canBuy(upgrade) ? () => player.buy(upgrade) : null,
              child: Text(maxed ? 'Max' : '$cost or'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showBestiarySheet(BuildContext context, Player player) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => GridView.builder(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 1.05,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        itemCount: allSpecies.length,
        itemBuilder: (ctx, i) {
          final s = allSpecies[i];
          final e = player.bestiary[s.id];
          final known = e != null;
          return Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF14385A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: known ? s.rarity.color.withValues(alpha: 0.7) : Colors.white12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FishIcon(species: s, size: 110, silhouette: !known),
                Text(known ? s.name : '???',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                Text(s.rarity.label, style: TextStyle(color: s.rarity.color, fontSize: 12)),
                Text(
                  known
                      ? '×${e.count} · record ${e.bestSize.toStringAsFixed(0)} cm'
                      : '${s.minDepth.round()}–${s.maxDepth.round()} m',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
