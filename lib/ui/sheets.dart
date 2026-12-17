import 'dart:math';

import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/daily.dart';
import '../data/features.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';
import 'fx.dart' show SizeCompare;
import 'theme.dart';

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
    final len = min(size.width * 0.78, size.height * 0.85 / max(0.3, fishHeightRatio(s)));
    drawFish(canvas, s, Offset(size.width * 0.54, size.height / 2),
        length: len, silhouette: silhouette, showMouth: false, variant: variant, mutation: mutation, wobble: 2);
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) =>
      old.s != s || old.silhouette != silhouette || old.variant != variant || old.mutation != mutation;
}

const _sheetColor = Color(0xFFFFFDF7);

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
  return showWoodSheet(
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
              Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text('Améliorations', style: Sea.titleStyle))),
              Text('${player.gold} or', style: const TextStyle(fontSize: 18, color: Color(0xFFCF8806))),
            ]),
            const SizedBox(height: 12),
            for (final u in Upgrade.values)
              if (player.level >= u.unlockLevel || player.levelOf(u) > 0) _UpgradeTile(player: player, upgrade: u),
            if (Upgrade.values.any((u) => u.maxLevel > 0 && player.level < u.unlockLevel && player.levelOf(u) == 0))
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Nouvelle amélioration au niveau ${Upgrade.values.where((u) => u.maxLevel > 0 && player.level < u.unlockLevel).map((u) => u.unlockLevel).reduce(min)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.inkSoft),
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
      color: const Color(0xFFF0FBFB),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('${upgrade.label}  ·  niv. $lvl/${upgrade.maxLevel}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Sea.ink, fontSize: 16)),
                    if (!player.seenUpgrades.contains(upgrade.name)) const _Tag('Nouveau', Color(0xFFE0573A)),
                  ]),
                  Text(upgrade.description, style: const TextStyle(color: Sea.inkSoft)),
                  const SizedBox(height: 4),
                  Text(
                    maxed ? upgrade.effectAt(lvl) : '${upgrade.effectAt(lvl)}  →  ${upgrade.effectAt(lvl + 1)}',
                    style: const TextStyle(color: Color(0xFF0F8EA0)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: player.canBuy(upgrade) ? () => player.buy(upgrade) : null,
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
              child: maxed
                  ? const Text('Max')
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_short(cost)),
                      const SizedBox(width: 4),
                      const GameIcon('coin', size: 18),
                    ]),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showBestiarySheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => CustomScrollView(
          controller: scroll,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text('Bestiaire', style: Sea.titleStyle))),
                  Text('${player.bestiary.length}/${allSpecies.length}', style: const TextStyle(fontSize: 18, color: Sea.inkSoft)),
                ]),
              ),
            ),
            if (player.unclaimedSpecies > 0)
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: Text('Touche les nouvelles espèces (point jaune) pour découvrir leur fiche et gagner de l\'or.',
                      style: TextStyle(color: Color(0xFFE0573A))),
                ),
              ),
            // Une section par zone : on ne voit le nom d'une zone qu'une fois qu'on l'a atteinte.
            for (final z in Zone.values) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    player.bestDepth >= z.top ? '${z.label} · ${z.top.round()} m${z == Zone.abysses ? ' et plus' : '–${z.bottom.round()} m'}' : 'Zone inconnue',
                    style: const TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 1.0,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                  ),
                  itemCount: _speciesOf(z).length,
                  itemBuilder: (ctx, i) => _BestiaryTile(player: player, species: _speciesOf(z)[i]),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      ),
    ),
  );
}

/// Espèces rangées par zone (selon le haut de leur profondeur), boss à la fin.
List<Species> _speciesOf(Zone z) {
  final list = allSpecies.where((s) => Zone.at(s.boss ? s.minDepth - 1 : s.minDepth) == z).toList()
    ..sort((a, b) => a.boss != b.boss ? (a.boss ? 1 : -1) : a.minDepth.compareTo(b.minDepth));
  return list;
}

/// Case du bestiaire. Une espèce tout juste découverte a un point jaune :
/// la toucher révèle sa fiche et rapporte de l'or, avec une petite animation.
class _BestiaryTile extends StatefulWidget {
  const _BestiaryTile({required this.player, required this.species});

  final Player player;
  final Species species;

  @override
  State<_BestiaryTile> createState() => _BestiaryTileState();
}

class _BestiaryTileState extends State<_BestiaryTile> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  int _gained = 0;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _tap() {
    final g = widget.player.claimSpecies(widget.species.id);
    if (g == 0) return;
    Feel.medium();
    Feel.play(Sfx.pieces);
    setState(() => _gained = g);
    _anim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.species;
    final e = widget.player.bestiary[s.id];
    final known = e != null;
    final fresh = known && !e.claimed;
    return GestureDetector(
      onTap: fresh ? _tap : (known ? () => showSpeciesSheet(context, widget.player, s) : null),
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final t = _anim.value;
          final bump = t > 0 && t < 1 ? 1 + 0.12 * sin(t * pi) : 1.0;
          return Transform.scale(
            scale: bump,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FBFB),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: fresh ? const Color(0xFFE0573A) : (known ? s.rarity.color.withValues(alpha: 0.7) : Sea.rowABorder),
                      width: fresh ? 2.5 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FishIcon(species: s, size: 110, silhouette: !known || fresh),
                      Text(known && !fresh ? s.name : (fresh ? 'Nouveau !' : '???'),
                          style: TextStyle(color: fresh ? const Color(0xFFE0573A) : Sea.ink, fontWeight: FontWeight.bold)),
                      Text(s.rarity.label, style: TextStyle(color: s.rarity.color, fontSize: 12)),
                      Text(
                        fresh
                            ? 'Touche pour découvrir'
                            : known
                                ? '${'★' * masteryStars(e.count)}×${e.count} · record ${e.bestSize.toStringAsFixed(0)} cm'
                                : '${s.minDepth.round()}–${s.maxDepth.round()} m',
                        style: const TextStyle(color: Sea.inkSoft, fontSize: 12),
                      ),
                      if (known && !fresh)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final v in Variant.values.skip(1))
                              Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  e.variants.contains(v.name) ? Icons.circle : Icons.circle_outlined,
                                  size: 10,
                                  color: e.variants.contains(v.name) ? v.color : Sea.inkFaint,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (widget.player.wanted == s.id)
                  const Positioned(
                    left: 8,
                    top: 8,
                    child: Row(children: [
                      Icon(Icons.my_location_rounded, color: Color(0xFFE0573A), size: 18),
                      Text(' ×1,5', style: TextStyle(color: Color(0xFFE0573A), fontSize: 11, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                if (fresh)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: const BoxDecoration(color: Color(0xFFE0573A), shape: BoxShape.circle),
                    ),
                  ),
                if (t > 0 && t < 1)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Align(
                        alignment: Alignment(0, -0.2 - t * 1.2),
                        child: Opacity(
                          opacity: (1 - t).clamp(0.0, 1.0),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.monetization_on_rounded, color: Color(0xFFE0573A), size: 26),
                            Text(' +$_gained',
                                style: const TextStyle(color: Color(0xFFE0573A), fontSize: 26, fontWeight: FontWeight.w900, shadows: [
                                  Shadow(color: Colors.black, blurRadius: 6),
                                ])),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}


/// Fiche détaillée d'une espèce : taille, rareté, profondeurs, variantes, taille comparée,
/// et le bouton pour la marquer « recherchée » (repère doré pendant la plongée).
Future<void> showSpeciesSheet(BuildContext context, Player player, Species s) {
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) {
        final e = player.bestiary[s.id]!;
        final stars = masteryStars(e.count);
        final zone = Zone.at(s.boss ? s.minDepth - 1 : s.minDepth);
        final wanted = player.wanted == s.id;
        Widget row(String k, String v, [Color? c]) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Text(k, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
                const Spacer(),
                Text(v, style: TextStyle(color: c ?? Sea.ink, fontSize: 15, fontWeight: FontWeight.w700)),
              ]),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.name, style: Sea.titleStyle),
                Text(s.boss ? 'Boss · ${s.rarity.label}' : s.rarity.label,
                    style: TextStyle(color: s.rarity.color, fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                FishIcon(species: s, size: 200),
                if (stars > 0)
                  Text('★' * stars + '☆' * (3 - stars), style: const TextStyle(color: Color(0xFFE0573A), fontSize: 22)),
                const SizedBox(height: 8),
                row('Zone', zone.label),
                row('Profondeur', '${s.minDepth.round()}–${s.maxDepth.round()} m'),
                row('Taille moyenne', '${s.sizeCm.round()} cm'),
                row('Ton record', '${e.bestSize.round()} cm', const Color(0xFFE0573A)),
                row('Prix moyen', '${s.value} or'),
                row('Attrapés', '${e.count}'),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Variantes', style: TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final v in Variant.values.skip(1))
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: const Color(0x33000000),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: e.variants.contains(v.name) ? v.color : Sea.rowABorder),
                            ),
                            child: FishIcon(species: s, size: 56, variant: v, silhouette: !e.variants.contains(v.name)),
                          ),
                          const SizedBox(height: 2),
                          Text(e.variants.contains(v.name) ? v.label : '???',
                              style: TextStyle(color: e.variants.contains(v.name) ? v.color : Sea.inkFaint, fontSize: 11)),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SizeCompare(species: s, sizeCm: s.sizeCm, color: Sea.inkSoft),
                const SizedBox(height: 16),
                RopeButton(
                  label: wanted ? 'Ne plus rechercher' : 'Rechercher ce poisson',
                  onTap: () {
                    Feel.select();
                    player.toggleWanted(s.id);
                  },
                  height: 54,
                  fontSize: 18,
                ),
                const SizedBox(height: 6),
                Text(
                  wanted
                      ? 'Recherché : il se montre un peu plus souvent (×1,5), et une flèche dorée le signale en plongée.'
                      : 'Un poisson recherché se montre un peu plus souvent (×1,5), avec une flèche dorée en plongée.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.inkSoft, fontSize: 13),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Coffres ouverts à la surface.
Future<void> showChestDialog(BuildContext context, List<ChestReward> rewards) {
  Feel.play(Sfx.coffre);
  final gold = rewards.fold<int>(0, (a, r) => a + r.gold);
  final scales = rewards.fold<int>(0, (a, r) => a + r.scales);
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: _sheetColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFCF8806), width: 2),
      ),
      title: Text(rewards.length > 1 ? '${rewards.length} trésors ouverts !' : '${rewards.first.tier.label} ouvert !',
          textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2, size: 64, color: Color(0xFFC98B4A)),
          const SizedBox(height: 12),
          for (final r in rewards)
            Text('${r.tier.label} : +${r.gold} or, +${r.scales} écailles', style: TextStyle(color: r.tier.color)),
          const SizedBox(height: 8),
          Text('Total : +$gold or  ·  +$scales écailles',
              style: const TextStyle(color: Color(0xFFCF8806), fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Super'))],
    ),
  );
}

/// Une carte dessinée.
class CardTile extends StatelessWidget {
  const CardTile({super.key, required this.card, this.onTap, this.owned = true, this.level = 1, this.action});

  final CardDef card;

  /// Bouton en bas de la carte (par exemple « Équiper » pour un pouvoir).
  final Widget? action;
  final int level;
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
            colors: [c.withValues(alpha: owned ? 0.28 : 0.08), const Color(0xFFFFFDF7)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: owned ? c : Sea.rowABorder, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(owned ? '${card.name}${card.maxLevel > 1 ? '  ${'★' * level}${'☆' * (card.maxLevel - level)}' : ''}' : '???',
                    style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.bold)),
              ),
              Text(card.rarity.label, style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12)),
            ]),
            Text(card.family.label + (card.starter ? ' · Départ' : ''),
                style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
            const SizedBox(height: 6),
            Text(
                owned
                    ? card.description +
                        (card.maxLevel > 1
                            ? (level > 1 ? '\nNiveau $level/${card.maxLevel} : effet renforcé.' : '')
                            : '')
                    : 'Pas encore trouvée.',
                style: const TextStyle(color: Sea.inkSoft)),
            if (action != null) Align(alignment: Alignment.centerRight, child: action),
          ],
        ),
      ),
    );
  }
}

/// Collection de cartes : possédées en couleur, les autres cachées.
Future<void> showCardsSheet(BuildContext context, Player player) {
  final sorted = [...allCards]..sort((a, b) {
      final oa = player.cards.contains(a.id) ? 0 : 1, ob = player.cards.contains(b.id) ? 0 : 1;
      return oa != ob ? oa - ob : b.rarity.index - a.rarity.index;
    });
  final next = player.nextCardLevel;
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text('Cartes', style: Sea.titleStyle))),
            Text('${player.cards.length}/${allCards.length}', style: const TextStyle(fontSize: 18, color: Sea.inkSoft)),
          ]),
          Text(next == null ? 'Tous les paliers sont atteints.' : 'Prochaine carte au niveau $next.',
              style: const TextStyle(color: Sea.inkSoft)),
          if (player.pearls > 0 || player.ascensions > 0 || player.cardCopies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  'Perles : ${player.pearls}. Une carte s\'améliore avec des doublons et des perles (perles gagnées à l\'ascension).',
                  style: const TextStyle(color: Color(0xFF8E5BB5))),
            ),
          if (player.cards.any((id) => cardById(id)?.isPower ?? false))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  player.equippedPower == null
                      ? 'Aucun pouvoir équipé : choisis-en un ci-dessous.'
                      : 'Pouvoir équipé : ${cardById(player.equippedPower!)!.name} (bouton rond pendant la plongée).',
                  style: const TextStyle(color: Color(0xFF0F8EA0))),
            ),
          const SizedBox(height: 8),
          for (final c in sorted)
            CardTile(
              card: c,
              owned: player.cards.contains(c.id),
              level: max(1, player.cardLevel(c.id)),
              action: _cardActions(player, c),
            ),
        ],
      ),
      ),
    ),
  );
}

/// Boutons d'une carte possédée : amélioration (doublons + perles) et, pour un pouvoir, « Équiper ».
Widget? _cardActions(Player player, CardDef c) {
  if (!player.cards.contains(c.id)) return null;
  final cost = player.cardUpgradeCost(c.id);
  final equip = c.isPower
                  ? (player.equippedPower == c.id
                      ? const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('Équipé', style: TextStyle(color: Color(0xFF0F8EA0), fontWeight: FontWeight.w800)),
                        )
                      : TextButton(
                          onPressed: () {
                            Feel.select();
                            player.equipPower(c.id);
                          },
                          child: const Text('Équiper', style: TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w800)),
                        ))
                  : null;
  final upgrade = cost == null
      ? null
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Niv. ${player.cardLevel(c.id) + 1} : doublons ${player.copiesOf(c.id)}/${cost.$1} · ${cost.$2} perle${cost.$2 > 1 ? 's' : ''}',
                style: TextStyle(
                    color: player.canUpgradeCard(c.id) ? const Color(0xFF11998D) : Sea.inkSoft, fontSize: 12)),
            if (player.canUpgradeCard(c.id))
              TextButton(
                onPressed: () {
                  Feel.medium();
                  Feel.play(Sfx.niveau);
                  player.upgradeCard(c.id);
                },
                child: const Text('Améliorer', style: TextStyle(color: Color(0xFF11998D), fontWeight: FontWeight.w800)),
              ),
          ],
        );
  if (equip == null && upgrade == null) return null;
  return Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
    ?upgrade,
    ?equip,
  ]);
}

/// L'ascension : ce qu'on gagne, ce qu'on garde, ce qu'on perd.
Future<void> showAscensionSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    builder: (ctx) {
      final gain = player.pearlsForAscension;
      Widget line(IconData icon, String text, Color color) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: const TextStyle(color: Sea.ink, fontSize: 15))),
            ]),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Ascension', style: Sea.titleStyle),
              Text('Ascensions faites : ${player.ascensions} · or ×${player.ascensionGoldMult.toStringAsFixed(2).replaceAll('.', ',')}',
                  style: const TextStyle(color: Sea.inkSoft)),
              const SizedBox(height: 12),
              line(Icons.add_circle_rounded, '+$gain perles (plus tu montes haut, plus tu en gagnes)', const Color(0xFF8E5BB5)),
              line(Icons.add_circle_rounded, 'Une de tes cartes améliorée, à choisir parmi 3', const Color(0xFF8E5BB5)),
              line(Icons.add_circle_rounded,
                  'Or des poissons ×${(player.ascensionGoldMult + 0.25).toStringAsFixed(2).replaceAll('.', ',')} pour toujours', const Color(0xFF8E5BB5)),
              line(Icons.check_circle_rounded, 'Tu gardes : cartes, doublons, bestiaire, écailles, records', const Color(0xFF11998D)),
              line(Icons.remove_circle_rounded, 'Tu repars au niveau 1, sans or et avec une canne neuve', const Color(0xFFE0573A)),
              line(Icons.style_rounded, 'Les paliers de cartes se regagnent : encore des tirages, donc des doublons', const Color(0xFFE0573A)),
              const SizedBox(height: 16),
              RopeButton(
                label: 'Faire l\'ascension',
                height: 58,
                fontSize: 20,
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                      title: const Text('Repartir au niveau 1 ?'),
                      content: Text('Tu gagnes $gain perles. Ton or et ta canne repartent de zéro.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Pas encore')),
                        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Ascension !')),
                      ],
                    ),
                  );
                  if (ok == true && ctx.mounted) {
                    Feel.heavy();
                    Feel.play(Sfx.niveau);
                    player.ascend();
                    Navigator.pop(ctx);
                  }
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Après l'ascension : une carte améliorée d'un niveau, à choisir parmi 3.
Future<CardDef?> showAscensionPick(BuildContext context, List<CardDef> choices) {
  return showWoodSheet<CardDef?>(
    context: context,
    backgroundColor: _sheetColor,
    isDismissible: false,
    enableDrag: false,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Une carte améliorée', textAlign: TextAlign.center,
                style: Sea.titleStyle),
            const Text('Choisis la carte qui gagne un niveau.', textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft)),
            const SizedBox(height: 8),
            if (choices.isEmpty) ...[
              const Text('Toutes tes cartes sont au maximum : +3 perles à la place.',
                  textAlign: TextAlign.center, style: TextStyle(color: Sea.ink)),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
            for (final c in choices) CardTile(card: c, onTap: () => Navigator.pop(ctx, c)),
          ],
        ),
      ),
    ),
  );
}


/// Défis du jour : trois missions, une récompense chacune, et un bonus pour les trois.
Future<void> showChallengesSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) {
        final list = player.todayChallenges();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Quêtes du jour',
                    style: Sea.titleStyle),
                const Text('Nouvelles quêtes chaque jour à minuit.', style: TextStyle(color: Sea.inkSoft)),
                const SizedBox(height: 12),
                for (var i = 0; i < list.length; i++) _ChallengeTile(player: player, index: i),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF0FBFB), borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      const GameIcon('chest', size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          player.challengeBonusClaimed
                              ? 'Bonus des trois quêtes ramassé. À demain !'
                              : 'Les trois réussies : +${Challenge.allDoneBonus} écailles et +${_short(player.questBonusGold)} or',
                          style: const TextStyle(color: Sea.ink),
                        ),
                      ),
                      if (player.allChallengesClaimed && !player.challengeBonusClaimed)
                        FilledButton(
                          onPressed: () {
                            Feel.play(Sfx.pieces);
                            player.claimChallengeBonus();
                          },
                          child: const Text('Ramasser'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({required this.player, required this.index});
  final Player player;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = player.challenges[index];
    final p = player.challengeProgress[index];
    final done = player.challengeDone(index);
    final claimed = player.challengeClaimed[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FBFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: done && !claimed ? const Color(0xFFE0573A) : Colors.transparent, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.text,
                    style: TextStyle(
                        color: claimed ? Sea.inkFaint : Sea.ink,
                        fontWeight: FontWeight.w700,
                        decoration: claimed ? TextDecoration.lineThrough : null)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: p / c.goal,
                    minHeight: 7,
                    color: const Color(0xFFE0573A),
                    backgroundColor: Sea.rowABorder,
                  ),
                ),
                const SizedBox(height: 2),
                Text('$p / ${c.goal}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (done && !claimed)
            FilledButton(
              onPressed: () {
                Feel.play(Sfx.pieces);
                player.claimChallenge(index);
              },
              child: _QuestReward(player: player, index: index, color: Colors.white),
            )
          else
            _QuestReward(player: player, index: index, color: Sea.inkSoft),
        ],
      ),
    );
  }
}

/// L'échoppe : appâts pour la prochaine plongée et paquets de cartes, payés en écailles.
Future<void> showShopSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(12),
          children: [
            Row(children: [
              Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text('L\'échoppe', style: Sea.titleStyle))),
              const GameIcon('scale', size: 22),
              const SizedBox(width: 4),
              Text('${player.scales}', style: const TextStyle(fontSize: 18, color: Color(0xFF11998D), fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 4),
            Text(
              player.bait != null
                  ? 'Appât prêt pour la prochaine plongée : ${player.bait!.label}.'
                  : 'Un appât sert pour une seule plongée. Un seul à la fois.',
              style: const TextStyle(color: Sea.inkSoft),
            ),
            const SizedBox(height: 10),
            for (final b in Bait.values)
              _ShopTile(
                icon: 'rod',
                title: b.label,
                text: b.description,
                price: b.price,
                tag: player.bait == b ? 'Prêt' : null,
                enabled: player.bait == null && player.scales >= b.price,
                onBuy: () {
                  Feel.play(Sfx.pieces);
                  player.buyBait(b);
                },
              ),
            if (player.unlocked(Feature.cartes) && player.canDrawMoreCards)
              _ShopTile(
                icon: 'card',
                title: 'Paquet de cartes',
                text: 'Un tirage de carte de plus, tout de suite. Le prix monte à chaque paquet.',
                price: player.cardPackPrice,
                enabled: player.scales >= player.cardPackPrice,
                onBuy: () {
                  Feel.play(Sfx.coffre);
                  player.buyCardPack();
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    ),
  );
}

class _ShopTile extends StatelessWidget {
  const _ShopTile(
      {required this.icon,
      required this.title,
      required this.text,
      required this.price,
      required this.enabled,
      required this.onBuy,
      this.tag});
  final String icon, title, text;
  final int price;
  final bool enabled;
  final VoidCallback onBuy;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF0FBFB), borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          GameIcon(icon, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
                Text(text, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (tag != null)
            _Tag(tag!, const Color(0xFF20C3B5))
          else
            FilledButton(
              onPressed: enabled ? onBuy : null,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('$price'),
                const SizedBox(width: 4),
                const GameIcon('scale', size: 18),
              ]),
            ),
        ],
      ),
    );
  }
}


/// Nombre court : 1 250 → « 1,3 k », 2 400 000 → « 2,4 M ».
String _short(int n) {
  if (n < 10000) return '$n';
  if (n < 1000000) return '${(n / 1000).toStringAsFixed(n < 100000 ? 1 : 0).replaceAll('.', ',')} k';
  return '${(n / 1000000).toStringAsFixed(1).replaceAll('.', ',')} M';
}

/// Récompense d'une quête : or et écailles, l'un sous l'autre.
class _QuestReward extends StatelessWidget {
  const _QuestReward({required this.player, required this.index, required this.color});
  final Player player;
  final int index;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_short(player.questGold(index)), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          const GameIcon('coin', size: 16),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text('${player.questScales(index)}', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          const GameIcon('scale', size: 16),
        ]),
      ]);
}

/// Classements : pour l'instant, les records du joueur dans chaque catégorie
/// (les rangs viendront avec Google Play Jeux).
Future<void> showRecordsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  final big = player.biggestFishId == null ? null : speciesById(player.biggestFishId!);
  final rows = [
    ('rank_gold', 'Or gagné au total', _short(player.totalGoldEarned), 'or'),
    ('rank_depth', 'Plongée la plus profonde', '${player.bestDepth.round()}', 'm'),
    ('rank_dive', 'Meilleure plongée', _short(player.bestDiveGold), 'or'),
    ('rank_species', 'Espèces découvertes', '${player.bestiary.length}', '/ ${allSpecies.length}'),
    ('rank_size', big == null ? 'Plus gros poisson' : 'Plus gros poisson · ${big.name}', '${player.biggestFishCm.round()}', 'cm'),
    ('rank_combo', 'Meilleur combo d\'esquive', '${player.bestCombo}', 'poissons'),
  ];
  return showWoodSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              GameIcon('trophy', size: 40),
              SizedBox(width: 8),
              Text('Classements', style: Sea.titleStyle),
            ]),
            const SizedBox(height: 4),
            const Text('Tes records. Bientôt, ton rang face aux autres pêcheurs.',
                textAlign: TextAlign.center, style: TextStyle(color: Sea.subtitle, fontStyle: FontStyle.italic)),
            const SizedBox(height: 12),
            for (var i = 0; i < rows.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                decoration: Sea.row(i),
                child: Row(children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: Center(child: GameIcon(rows[i].$1, size: 34)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(rows[i].$2, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15))),
                  Text(rows[i].$3, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 20)),
                  const SizedBox(width: 4),
                  Text(rows[i].$4, style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
                ]),
              ),
          ],
        ),
      ),
    ),
  );
}
