import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';

/// Un poisson dessiné, pour les menus.
class FishIcon extends StatelessWidget {
  const FishIcon({
    super.key,
    required this.species,
    this.size = 80,
    this.silhouette = false,
    this.variant = Variant.normal,
    this.mutation = Mutation.aucune,
  });

  final Species species;
  final double size;
  final bool silhouette;
  final Variant variant;
  final Mutation mutation;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.6,
      child: CustomPaint(painter: _FishPainter(species, silhouette, variant, mutation)),
    );
  }
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.s, this.silhouette, this.variant, this.mutation);

  final Species s;
  final bool silhouette;
  final Variant variant;
  final Mutation mutation;

  @override
  void paint(Canvas canvas, Size size) {
    final len = min(size.width * 0.78, size.height / max(0.4, s.bodyRatio * 1.3));
    drawFish(canvas, s, Offset(size.width * 0.54, size.height / 2),
        length: len, silhouette: silhouette, showMouth: false, variant: variant, mutation: mutation, wobble: 2);
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) =>
      old.s != s || old.silhouette != silhouette || old.variant != variant || old.mutation != mutation;
}

const _sheetColor = Color(0xFF0D2740);

Future<void> showCatchDialog(BuildContext context, Catch c, int levelBefore, int levelAfter) {
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: _sheetColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.variant != Variant.normal ? c.variant.color : c.species.rarity.color, width: 2),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.isNew) const _Tag('Nouvelle espèce !', Color(0xFFFFD54F)),
          if (c.isNewVariant) _Tag('Nouvelle variante : ${c.variant.label} !', c.variant.color),
          if (c.isDaily) const _Tag('Poisson du jour ! Valeur ×3', Color(0xFFFF8A50)),
          if (c.isRecord) const _Tag('Record de taille !', Color(0xFF7CFC9A)),
          const SizedBox(height: 8),
          FishIcon(species: c.species, size: 180, variant: c.variant, mutation: c.mutation),
          const SizedBox(height: 8),
          Text(c.species.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(c.species.rarity.label, style: TextStyle(color: c.species.rarity.color, fontWeight: FontWeight.w600)),
          if (c.variant != Variant.normal || c.mutation != Mutation.aucune)
            Text(
              [
                if (c.variant != Variant.normal) '${c.variant.label} ×${c.variant.valueMult.round()}',
                if (c.mutation != Mutation.aucune) '${c.mutation.label} ×${_fmt(c.mutation.valueMult)}',
              ].join('  ·  '),
              style: TextStyle(color: c.variant != Variant.normal ? c.variant.color : Colors.white70, fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 12),
          Text('${c.sizeCm.toStringAsFixed(1)} cm', style: const TextStyle(fontSize: 18, color: Colors.white70)),
          const SizedBox(height: 12),
          Text('+${c.value} or   ·   +${c.xp} XP   ·   +${c.scales} écailles',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, color: Color(0xFFFFD54F), fontWeight: FontWeight.w600)),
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
            for (final u in Upgrade.values)
              if (player.level >= u.unlockLevel || player.levelOf(u) > 0) _UpgradeTile(player: player, upgrade: u),
            if (Upgrade.values.any((u) => player.level < u.unlockLevel && player.levelOf(u) == 0))
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Nouvelle amélioration au niveau ${Upgrade.values.where((u) => player.level < u.unlockLevel).map((u) => u.unlockLevel).reduce(min)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white54),
                ),
              ),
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
                if (known)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final v in Variant.values.skip(1))
                        Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            e.variants.contains(v.name) ? Icons.circle : Icons.circle_outlined,
                            size: 10,
                            color: e.variants.contains(v.name) ? v.color : Colors.white24,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

String _fmt(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

/// Coffres ouverts à la surface.
Future<void> showChestDialog(BuildContext context, List<ChestReward> rewards) {
  final gold = rewards.fold<int>(0, (a, r) => a + r.gold);
  final scales = rewards.fold<int>(0, (a, r) => a + r.scales);
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: _sheetColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFFFD54F), width: 2),
      ),
      title: Text(rewards.length > 1 ? '${rewards.length} trésors ouverts !' : '${rewards.first.tier.label} ouvert !',
          textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2, size: 64, color: Color(0xFFC98B4A)),
          const SizedBox(height: 12),
          for (final r in rewards)
            Text('${r.tier.label} : +${r.gold} or, +${r.scales} écailles', style: TextStyle(color: r.tier.color)),
          const SizedBox(height: 8),
          Text('Total : +$gold or  ·  +$scales écailles',
              style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Super'))],
    ),
  );
}

/// Une carte dessinée.
class CardTile extends StatelessWidget {
  const CardTile({super.key, required this.card, this.onTap, this.owned = true});

  final CardDef card;
  final VoidCallback? onTap;
  final bool owned;

  @override
  Widget build(BuildContext context) {
    final c = card.rarity.color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [c.withValues(alpha: owned ? 0.28 : 0.08), const Color(0xFF0D2740)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: owned ? c : Colors.white12, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(owned ? card.name : '???',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              Text(card.rarity.label, style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12)),
            ]),
            Text(card.family.label + (card.starter ? ' · Départ' : ''),
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 6),
            Text(owned ? card.description : 'Pas encore trouvée.', style: const TextStyle(color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}

/// Choix d'une carte parmi 3 (ou 4). Renvoie la carte choisie.
Future<CardDef?> showCardPickDialog(BuildContext context, Player player, Random rng) {
  var choices = player.drawCardChoice(rng);
  var rerolled = false;
  final starter = player.nextPickIsStarter;
  return showDialog<CardDef>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: _sheetColor,
        title: Text(starter ? 'Choisis ta première carte' : 'Nouvelle carte !',
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                starter
                    ? 'Les cartes changent ta façon de pêcher et se gardent pour toujours. Les deux autres restent trouvables plus tard.'
                    : 'Une carte se garde pour toujours.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 8),
              for (final c in choices) CardTile(card: c, onTap: () => Navigator.pop(ctx, c)),
              if (choices.isEmpty)
                const Text('Tu as déjà toutes les cartes ! +50 écailles à la place.',
                    textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
            ],
          ),
        ),
        actions: [
          if (player.stats.cards.reroll && !rerolled && !starter && choices.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() {
                rerolled = true;
                choices = player.drawCardChoice(rng);
              }),
              icon: const Icon(Icons.casino),
              label: const Text('Relancer'),
            ),
          if (choices.isEmpty) TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    ),
  );
}

/// Collection de cartes : possédées en couleur, les autres cachées.
Future<void> showCardsSheet(BuildContext context, Player player) {
  final sorted = [...allCards]..sort((a, b) {
      final oa = player.cards.contains(a.id) ? 0 : 1, ob = player.cards.contains(b.id) ? 0 : 1;
      return oa != ob ? oa - ob : b.rarity.index - a.rarity.index;
    });
  final next = player.nextCardLevel;
  return showModalBottomSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            const Text('Cartes', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
            const Spacer(),
            Text('${player.cards.length}/${allCards.length}', style: const TextStyle(fontSize: 18, color: Colors.white70)),
          ]),
          Text(next == null ? 'Tous les paliers sont atteints.' : 'Prochaine carte au niveau $next.',
              style: const TextStyle(color: Colors.white54)),
          const SizedBox(height: 8),
          for (final c in sorted) CardTile(card: c, owned: player.cards.contains(c.id)),
        ],
      ),
    ),
  );
}
