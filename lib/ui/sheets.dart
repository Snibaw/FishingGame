import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../data/achievements.dart';
import '../data/cards.dart';
import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/features.dart';
import '../data/fleet.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import '../game/fish_painter.dart';
import '../game/notifier.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/play_games.dart';
import '../state/updates.dart';
import '../state/player.dart';
import 'aquarium.dart';
import 'fx.dart' show CardFace, LivelyCard, SizeCompare, drawPendingCards, showCardUpgradeFx, showCardUpgradePick;
import 'port.dart' show showExchangerSheet;
import 'theme.dart';

/// Un poisson dessiné, pour les menus.
class FishIcon extends StatelessWidget {
  const FishIcon({
    super.key,
    required this.species,
    this.size = 80,
    this.silhouette = false,
    this.grey = false,
    this.variant = Variant.normal,
    this.mutation = Mutation.aucune,
  });

  final Species species;
  final double size;
  final bool silhouette;

  /// Silhouette grise : espèce connue, variante pas encore attrapée (le noir = espèce inconnue).
  final bool grey;
  final Variant variant;
  final Mutation mutation;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.6,
      child: CustomPaint(painter: _FishPainter(species, silhouette || grey, variant, mutation, grey: grey)),
    );
  }
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.s, this.silhouette, this.variant, this.mutation, {this.grey = false});
  final bool grey;

  final Species s;
  final bool silhouette;
  final Variant variant;
  final Mutation mutation;

  @override
  void paint(Canvas canvas, Size size) {
    final len = min(size.width * 0.78, size.height * 0.85 / max(0.3, fishHeightRatio(s)));
    drawFish(canvas, s, Offset(size.width * 0.54, size.height / 2),
        length: len, silhouette: silhouette, silhouetteColor: grey ? const Color(0xFF9DB0BA) : const Color(0xFF10202E), showMouth: false, variant: variant, mutation: mutation, wobble: 2);
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) =>
      old.s != s || old.silhouette != silhouette || old.grey != grey || old.variant != variant || old.mutation != mutation;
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
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    switch (player.world) {
                      1 => 'Canne en os',
                      2 => 'Canne d\'obsidienne',
                      3 => 'Canne stellaire',
                      _ => 'Améliorations',
                    },
                    style: Sea.titleStyle,
                  ),
                ),
              ),
              Text('${shortNumber(player.gold)} or', style: const TextStyle(fontSize: 18, color: Color(0xFFCF8806))),
            ]),
            const SizedBox(height: 12),
            if (player.bathyscapheStage > player.world && player.ascensions >= bathyscapheMinAsc[player.world])
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFE8EAF6), Color(0xFFE1F5FE)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: player.rodAllMaxed() ? const Color(0xFF4527A0) : const Color(0xFF90A4AE),
                    width: 2,
                  ),
                ),
                child: player.rodAllMaxed()
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Expanded(
                              child: Text('Surcharge de canne',
                                  style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                            ),
                            Text('${player.currentRodOvercharge}/10',
                                style: const TextStyle(color: Color(0xFF4527A0), fontWeight: FontWeight.w900, fontSize: 14)),
                          ]),
                          const SizedBox(height: 6),
                          for (final line in [
                            player.currentRodOvercharge >= 10
                                ? '+30 % d\'or'
                                : '+${player.currentRodOvercharge * 3} % d\'or (+3 % / niv.)',
                            player.currentRodOvercharge >= 10
                                ? '+30 % d\'air'
                                : '+${player.currentRodOvercharge * 3} % d\'air (+3 % / niv.)',
                            player.currentRodOvercharge >= 10
                                ? '+30 % de vitesse'
                                : '+${player.currentRodOvercharge * 3} % de vitesse (+3 % / niv.)',
                            player.currentRodOvercharge >= 10
                                ? 'Abysses 1000–2000 m ouverts'
                                : 'Niv. 10 : ouvre 1000–2000 m',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                line,
                                style: const TextStyle(
                                  color: Color(0xFF2E7D32),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          if (player.currentRodOvercharge < 10) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              height: 36,
                              child: FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4527A0)),
                                onPressed: player.gold >= player.rodOverchargeCost()
                                    ? () {
                                        Feel.play(Sfx.legendaire);
                                        player.buyRodOvercharge();
                                      }
                                    : null,
                                child: Text(
                                  'Surcharger : ${shortNumber(player.rodOverchargeCost())} or',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ],
                      )
                    : const Row(
                        children: [
                          Icon(Icons.lock_rounded, color: Color(0xFF607D8B), size: 22),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Surcharge de canne',
                              style: TextStyle(color: Color(0xFF546E7A), fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ),
                        ],
                      ),
              ),
            for (final u in [...Upgrade.values]..sort((a, b) => a.unlockLevel - b.unlockLevel))
              if (player.upgradeVisible(u) && (player.level >= u.unlockLevel || player.levelOf(u) > 0 || u == Upgrade.coque))
                _UpgradeTile(player: player, upgrade: u),
            if (Upgrade.values.any((u) => u != Upgrade.coque && player.upgradeVisible(u) && u.maxLevel > 0 && player.level < u.unlockLevel && player.levelOf(u) == 0))
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Nouvelle amélioration au niveau ${Upgrade.values.where((u) => u != Upgrade.coque && player.upgradeVisible(u) && u.maxLevel > 0 && player.level < u.unlockLevel).map((u) => u.unlockLevel).reduce(min)}',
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

class _UpgradeTile extends StatefulWidget {
  const _UpgradeTile({required this.player, required this.upgrade});

  final Player player;
  final Upgrade upgrade;

  @override
  State<_UpgradeTile> createState() => _UpgradeTileState();
}

class _UpgradeTileState extends State<_UpgradeTile> {
  Timer? _delay;
  Timer? _repeat;

  Player get player => widget.player;
  Upgrade get upgrade => widget.upgrade;

  void _buyOnce() {
    if (!player.canBuy(upgrade)) {
      _stopRepeat();
      return;
    }
    player.buy(upgrade);
    Feel.select();
    Feel.play(Sfx.clic, volume: 0.4);
  }

  void _startRepeat() {
    _stopRepeat();
    if (!player.canBuy(upgrade)) return;
    _delay = Timer(const Duration(milliseconds: 350), () {
      _buyOnce();
      _repeat = Timer.periodic(const Duration(milliseconds: 90), (_) => _buyOnce());
    });
  }

  void _stopRepeat() {
    _delay?.cancel();
    _delay = null;
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lvl = player.levelOf(upgrade);
    final over = upgrade.canOvercharge && lvl >= upgrade.maxLevel;
    final maxed = !upgrade.canOvercharge && lvl >= upgrade.maxLevel;
    final lock = lvl > 0
        ? null
        : !player.upgradeOpen(upgrade)
            ? 'Ascension 1'
            : player.level < upgrade.unlockLevel
                ? 'Niveau ${upgrade.unlockLevel}'
                : null;
    final cost = player.upgradeCost(upgrade);
    final isNew = !player.seenUpgrades.contains(upgrade.name);
    final canBuy = player.canBuy(upgrade);
    return Stack(clipBehavior: Clip.none, children: [
      Card(
      color: over ? const Color(0xFFFFF8E1) : const Color(0xFFF0FBFB),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: upgrade.label, style: const TextStyle(fontWeight: FontWeight.bold, color: Sea.ink, fontSize: 16)),
                    TextSpan(
                        text: over ? '   Surcharge +${lvl - upgrade.maxLevel}' : '   niv. $lvl/${upgrade.maxLevel}',
                        style: TextStyle(color: over ? Sea.coral : Sea.inkSoft, fontSize: 13, fontWeight: over ? FontWeight.w800 : FontWeight.normal)),
                  ])),
                  Text(upgrade.description, style: const TextStyle(color: Sea.inkSoft)),
                  const SizedBox(height: 4),
                  Text(
                    maxed ? upgrade.effectAt(lvl) : '${upgrade.effectValue(lvl)}  →  ${upgrade.effectValue(lvl + 1)}${upgrade.effectUnit}',
                    style: const TextStyle(color: Color(0xFF0F8EA0)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Listener(
              onPointerDown: canBuy ? (_) => _startRepeat() : null,
              onPointerUp: (_) => _stopRepeat(),
              onPointerCancel: (_) => _stopRepeat(),
              child: FilledButton(
                onPressed: canBuy ? _buyOnce : null,
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                child: maxed
                    ? const Text('Max')
                    : lock != null
                        // Cadenas : ce qui manque pour l'acheter.
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.lock_rounded, size: 16),
                            const SizedBox(width: 4),
                            Text(lock),
                          ])
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_short(cost)),
                        const SizedBox(width: 4),
                        const GameIcon('coin', size: 18),
                      ]),
              ),
            ),
          ],
        ),
      ),
      ),
      // « Nouveau » toujours dans le coin en haut à droite de la carte.
      if (isNew) const Positioned(right: 2, top: -4, child: _Tag('Nouveau', Color(0xFFE0573A))),
    ]);
  }
}

Future<void> showBestiarySheet(BuildContext context, Player player) {
  const shortWorldNames = ['La mer', 'Préhistoire', 'Volcanique', 'Astrale'];
  final unlockedWorlds = [
    for (var w = 0; w < Player.playableWorlds; w++)
      if (w == 0 || player.ascensions >= Player.worldAscensions[w] || player.bestiary.keys.any((id) => speciesById(id).world == w)) w,
  ];
  var selectedWorld = unlockedWorlds.contains(player.world) ? player.world : 0;

  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, setSheet) => ListenableBuilder(
          listenable: player,
          builder: (ctx, _) {
            bool hasUnclaimed(int w) => player.bestiary.entries.any((e) {
                  if (e.value.claimed) return false;
                  final s = speciesById(e.key);
                  return s.world == w && (s.minDepth < 1000 || player.abyssUnlockedOf(w));
                });
            final worldSpecies = allSpecies
                .where((s) => s.world == selectedWorld && (s.minDepth < 1000 || player.abyssUnlockedOf(selectedWorld)))
                .toList();
            final worldGot = worldSpecies.where((s) => player.bestiary.containsKey(s.id)).length;
            final zones = Zone.of(selectedWorld).where((z) => z.top < 1000 || player.abyssUnlockedOf(selectedWorld)).toList();

            return CustomScrollView(
              controller: scroll,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const Expanded(
                            child: Text('Bestiaire', style: Sea.titleStyle),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(horizontal: 12)),
                            onPressed: () => showRegionMap(ctx, player),
                            icon: const Icon(Icons.map_rounded, size: 18),
                            label: const Text('Carte'),
                          ),
                          const SizedBox(width: 6),
                          IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: Sea.coral),
                            tooltip: 'Exemple d\'espèce et de variante',
                            onPressed: () => showAquarium(ctx, player),
                            icon: const Icon(Icons.water_rounded, size: 20),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Sea.rowA,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$worldGot / ${worldSpecies.length} espèces découvertes',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Sea.inkSoft),
                          ),
                        ),
                        if (unlockedWorlds.length > 1) ...[
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(top: 4, right: 4),
                            child: Row(
                              children: [
                                for (final w in unlockedWorlds)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () {
                                        Feel.select();
                                        setSheet(() => selectedWorld = w);
                                        if (scroll.hasClients) scroll.jumpTo(0);
                                      },
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: selectedWorld == w ? Sea.teal : Sea.rowA,
                                              borderRadius: BorderRadius.circular(14),
                                              border: Border.all(
                                                color: selectedWorld == w ? Sea.title : Sea.border,
                                                width: 1.5,
                                              ),
                                            ),
                                            child: Text(
                                              shortWorldNames[w],
                                              style: TextStyle(
                                                color: selectedWorld == w ? Colors.white : Sea.ink,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          if (hasUnclaimed(w))
                                            Positioned(
                                              right: 2,
                                              top: 2,
                                              child: Container(
                                                width: 11,
                                                height: 11,
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFE53935),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(color: Colors.white, width: 1.6),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                // Une section par zone du monde sélectionné : on ne voit le nom d'une zone qu'une fois qu'on l'a atteinte.
                for (final z in zones) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        player.bestDepthOf(z.world) >= z.top
                            ? '${z.label}  (${z.top.round()} m${z.bottomless ? ' et plus' : ' à ${z.bottom.round()} m'})'
                            : 'Zone inconnue',
                        style: const TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                  ),
                  if (player.bestDepthOf(z.world) >= z.top)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                      sliver: SliverToBoxAdapter(child: _ZoneCollection(player: player, zone: z)),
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
                      itemCount: _speciesOf(z).where((s) => s.minDepth < 1000 || player.abyssUnlockedOf(z.world)).length,
                      itemBuilder: (ctx, i) {
                        final list = _speciesOf(z).where((s) => s.minDepth < 1000 || player.abyssUnlockedOf(z.world)).toList();
                        return _BestiaryTile(player: player, species: list[i]);
                      },
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Collection d'une région : toutes ses espèces attrapées = écailles et un tirage de carte.
class _ZoneCollection extends StatelessWidget {
  const _ZoneCollection({required this.player, required this.zone});

  final Player player;
  final Zone zone;

  @override
  Widget build(BuildContext context) {
    final list = Player.speciesOfZone(zone);
    final got = list.where((s) => player.bestiary[s.id]?.claimed ?? false).length;
    final claimed = player.zoneCollections.contains(zone.name);
    final ready = player.zoneCollectionClaimable(zone);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: ready ? const Color(0xFFFFF6EF) : Sea.rowA,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ready ? Sea.coral : Sea.rowABorder, width: 2),
      ),
      child: Row(children: [
        const GameIcon('chest', size: 26),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            claimed
                ? 'Collection complète, récompense ramassée'
                : 'Collection $got/${list.length} : ${Player.zoneCollectionScales(zone)} écailles et un tirage de carte',
            style: TextStyle(color: claimed ? Sea.inkSoft : Sea.ink, fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        if (ready)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 12)),
            onPressed: () {
              Feel.play(Sfx.coffre);
              Feel.medium();
              player.claimZoneCollection(zone);
            },
            child: const Text('Ramasser'),
          ),
      ]),
    );
  }
}

/// Série de connexion : sept jours de récompenses, celle du jour à ramasser.
Future<void> showStreakSheet(BuildContext context, Player player, int day) {
  var claimed = false;
  // Toucher à côté ferme aussi le cadeau : il est alors ramassé quand même.
  return showWoodSheet(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => PopScope(
        canPop: true,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Le cadeau du jour', style: Sea.titleStyle, textAlign: TextAlign.center),
              Text('Jour $day de ta série. Reviens demain pour le suivant !',
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft)),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var d = 1; d <= 7; d++) _StreakTile(player: player, day: d, today: day, claimed: claimed),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: RopeButton(
                  label: 'Récupérer',
                  width: 200,
                  onTap: () {
                    if (claimed) return;
                    Feel.play(Sfx.pieces);
                    Feel.medium();
                    player.claimStreak(day);
                    set(() => claimed = true);
                    // Le temps de voir la case cochée, puis on ferme.
                    Future.delayed(const Duration(milliseconds: 700), () {
                      if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
                    });
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    ),
  ).then((_) {
    if (claimed) return;
    Feel.play(Sfx.pieces);
    player.claimStreak(day);
  });
}

class _StreakTile extends StatelessWidget {
  const _StreakTile({required this.player, required this.day, required this.today, required this.claimed});

  final Player player;
  final int day, today;
  final bool claimed;

  @override
  Widget build(BuildContext context) {
    final r = StreakReward.values[day - 1];
    final isToday = day == today;
    final past = day < today || (isToday && claimed);
    final m = player.ascensionGoldMult, ms = player.ascensionScaleMult;
    final amount = r.big
        ? r.label
        : r.gold > 0
            ? _short((r.gold * player.level * m).round())
            : r.scales > 0
                ? '${(r.scales * ms).round()}'
                : '${(r.pearls * ms).round()}';
    // Jours 2 et 7 : une carte, en grand, bordure dorée et fond doré.
    final border = isToday ? Sea.coral : (r.big ? Sea.gold : Sea.border);
    return Container(
      width: day == 7 ? 152 : 70,
      height: 96,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: r.big && !past
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3C4), Color(0xFFFFE08A)])
            : null,
        color: r.big && !past ? null : (isToday ? const Color(0xFFFFF6EF) : (past ? Sea.rowA : Sea.cream)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: isToday || r.big ? 3 : 2),
        boxShadow: r.big && !past ? [BoxShadow(color: Sea.gold.withValues(alpha: 0.6), blurRadius: 12, spreadRadius: 1)] : null,
      ),
      child: Stack(alignment: Alignment.center, children: [
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text('Jour $day', style: TextStyle(color: isToday ? Sea.coral : Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 12)),
          const SizedBox(height: 4),
          Row(mainAxisSize: MainAxisSize.min, children: [
            GameIcon(r.icon, size: r.big ? 34 : 28),
            if (r.big && r.pearls > 0) ...[
              const SizedBox(width: 6),
              const GameIcon('pearl', size: 26),
            ],
          ]),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(r.big && r.pearls > 0 ? '$amount + ${(r.pearls * ms).round()}' : amount,
                style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: r.big ? 12 : 13)),
          ),
        ]),
        if (past)
          const Positioned(
            right: 0,
            bottom: 0,
            child: Icon(Icons.check_circle_rounded, color: Sea.teal, size: 20),
          ),
      ]),
    );
  }
}

/// Espèces rangées par zone (selon le haut de leur profondeur), boss à la fin.
List<Species> _speciesOf(Zone z) {
  final list = allSpecies.where((s) => s.world == z.world && Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world) == z).toList()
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
    // Les pièces volent de la case vers le compteur d'or.
    Wallet.hold({'coin': g});
    final rb = context.findRenderObject() as RenderBox?;
    if (rb != null) Wallet.fly(context, rb.localToGlobal(rb.size.center(Offset.zero)), {'coin': g});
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
                  // Toute la case, contenu centré (même pour les petites cases inconnues).
                  constraints: const BoxConstraints.expand(),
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: fresh ? const Color(0xFFE0573A) : Sea.ink, fontWeight: FontWeight.bold)),
                      Text(s.rarity.label, style: TextStyle(color: s.rarity.color, fontSize: 12)),
                      Text(
                        fresh
                            ? 'Touche pour découvrir'
                            : known
                                ? '${'★' * masteryStars(e.count)} ×${e.count}, record ${e.bestSize.toStringAsFixed(0)} cm'
                                : '${s.minDepth.round()}–${s.maxDepth.round()} m',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Sea.inkSoft, fontSize: 12),
                      ),
                      if (known && !fresh && s.hasVariants)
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
                            const SizedBox(width: 3),
                            Text('${e.variants.length}/${Variant.values.length - 1}',
                                style: const TextStyle(color: Sea.inkSoft, fontSize: 11, fontWeight: FontWeight.w800)),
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
                      GameIcon('wanted', size: 22),
                      Text(' ×1,5', style: TextStyle(color: Sea.rareShadow, fontSize: 12, fontWeight: FontWeight.w900)),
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
                            const GameIcon('coin', size: 26),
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
        final zone = Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world);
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
          child: Stack(children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.name, style: Sea.titleStyle)),
                ),
                Text(s.boss ? 'Boss ${s.rarity.label.toLowerCase()}' : s.rarity.label,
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
                row('Prix moyen', '${shortNumber(s.value)} or'),
                row('Attrapés', '${e.count}'),
                if (s.hasVariants) ...[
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
                              color: Sea.rowA,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: e.variants.contains(v.name) ? v.color : Sea.rowABorder),
                            ),
                            // Variante manquante : silhouette grise (le noir est réservé aux espèces jamais attrapées).
                            child: FishIcon(species: s, size: 56, variant: v, grey: !e.variants.contains(v.name)),
                          ),
                          const SizedBox(height: 2),
                          Text(e.variants.contains(v.name) ? v.label : '???',
                              style: TextStyle(color: e.variants.contains(v.name) ? v.color : Sea.inkFaint, fontSize: 11)),
                        ],
                      ),
                  ],
                ),
                ],
                const SizedBox(height: 14),
                SizeCompare(species: s, sizeCm: s.sizeCm, color: Sea.inkSoft),
                const SizedBox(height: 16),
                // Bouton « Rechercher » : encadré d'or avec une bulle ×1,5 quand l'espèce est recherchée.
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: wanted ? Sea.rare : Colors.transparent, width: 3),
                      ),
                      child: RopeButton(
                        label: wanted ? 'Recherché' : 'Rechercher',
                        icon: 'wanted',
                        color: wanted ? Sea.teal : Sea.coral,
                        shadow: wanted ? Sea.tealShadow : Sea.coralShadow,
                        width: 230,
                        onTap: () {
                          Feel.select();
                          player.toggleWanted(s.id);
                        },
                        height: 54,
                        fontSize: 18,
                      ),
                    ),
                    if (wanted)
                      Positioned(
                        right: -12,
                        top: -14,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Sea.rare,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Sea.cream, width: 2),
                            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))],
                          ),
                          child: const Text('×1,5', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 6,
            top: 6,
            child: IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close_rounded, color: Sea.inkSoft, size: 30),
              tooltip: 'Fermer',
            ),
          ),
          ]),
        );
      },
    ),
  );
}

/// Récapitulatif « Butin de plongée » (maquette du style final) : profondeur, trouvailles, multiplicateur et gains.
Future<void> showDiveLoot(BuildContext context,
    {required double depth,
    required List<Catch> catches,
    required List<ChestReward> chests,
    required double mult,
    int pearls = 0,
    String title = 'Butin de plongée'}) {
  if (chests.isNotEmpty) Feel.play(Sfx.coffre);
  final gold = catches.fold<int>(0, (a, c) => a + c.value) + chests.fold<int>(0, (a, r) => a + r.gold);
  final scales = catches.fold<int>(0, (a, c) => a + c.scales) + chests.fold<int>(0, (a, r) => a + r.scales);
  final nacre = catches.fold<int>(0, (a, c) => a + c.blackNacre);
  final xp = catches.fold<int>(0, (a, c) => a + c.xp);
  // Les compteurs attendent « Récupérer » : les pièces y voleront à ce moment-là.
  final gains = {'coin': gold, 'scale': scales, 'xp': xp, if (nacre > 0) 'black_nacre': nacre, if (pearls > 0) 'pearl': pearls};
  Wallet.hold(gains);
  int count(ChestTier t) => chests.where((r) => r.tier == t).length;
  final tiles = <(String, String, int)>[
    if (catches.isNotEmpty) ('fish', catches.length > 1 ? 'Poissons' : 'Poisson', catches.length),
    if (count(ChestTier.bouteille) > 0) ('bottle', count(ChestTier.bouteille) > 1 ? 'Bouteilles' : 'Bouteille', count(ChestTier.bouteille)),
    if (count(ChestTier.coffre) > 0) ('chest', count(ChestTier.coffre) > 1 ? 'Coffres' : 'Coffre', count(ChestTier.coffre)),
    if (count(ChestTier.grosCoffre) > 0) ('chest', 'Gros coffre', count(ChestTier.grosCoffre)),
  ];
  Widget line(String icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          GameIcon(icon, size: 26),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.w800))),
          Text(value, style: const TextStyle(color: Sea.ink, fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      );
  var flown = false;
  // Toucher à côté ferme aussi le butin : les gains volent quand même vers les compteurs.
  return showDialog(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => PopScope(canPop: true, child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(title, style: Sea.titleStyle)),
            if (depth > 0) ...[
              const SizedBox(height: 4),
              Text('REMONTÉ DE ${depth.round()} M',
                  style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w800, letterSpacing: 1.5, fontSize: 13)),
            ],
            const SizedBox(height: 14),
            if (tiles.isNotEmpty)
              Row(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                        child: _LootTile(
                            icon: tiles[i].$1,
                            label: tiles[i].$2,
                            count: tiles[i].$3,
                            fish: tiles[i].$1 == 'fish' ? catches.reduce((a, b) => b.value > a.value ? b : a).species : null)),
                  ],
                ],
              ),
            if (mult > 1.001) ...[
              const SizedBox(height: 12),
              CustomPaint(
                painter: _DashedBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    const Expanded(
                        child: Text('Esquives', style: TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 17))),
                    Text('×${mult.toStringAsFixed(1).replaceAll('.', ',')}',
                        style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 26)),
                  ]),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: Sea.row(0),
              child: Column(children: [
                line('coin', 'Or', '+${shortNumber(gold)}'),
                if (scales > 0) line('scale', 'Écailles', '+${shortNumber(scales)}'),
                if (pearls > 0) line('pearl', 'Boss errant', '+${shortNumber(pearls)}'),
                if (nacre > 0) line('black_nacre', 'Nacre noire', '+${shortNumber(nacre)}'),
                if (xp > 0) line('xp', 'XP', '+${shortNumber(xp)}'),
              ]),
            ),
            const SizedBox(height: 16),
            Builder(
              builder: (bctx) => RopeButton(
                  label: 'Récupérer',
                  width: 210,
                  height: 58,
                  onTap: () {
                    final rb = bctx.findRenderObject() as RenderBox?;
                    final from = rb == null ? Offset.zero : rb.localToGlobal(rb.size.center(Offset.zero));
                    Feel.play(Sfx.pieces);
                    flown = true;
                    Wallet.fly(ctx, from, gains);
                    Navigator.pop(ctx);
                  }),
            ),
          ],
        ),
      ),
    ),)
  ).then((_) {
    if (flown) return;
    if (!context.mounted) return Wallet.release(gains);
    Feel.play(Sfx.pieces);
    final size = MediaQuery.sizeOf(context);
    Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
  });
}

class _LootTile extends StatelessWidget {
  const _LootTile({required this.icon, required this.label, required this.count, this.fish});
  final String icon, label;
  final int count;

  /// Tuile des poissons : le plus précieux, dessiné.
  final Species? fish;

  @override
  Widget build(BuildContext context) => Container(
        height: 104,
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        decoration: Sea.row(0),
        child: Stack(children: [
          Positioned(
              right: 2,
              top: 0,
              child: Text('×$count', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15))),
          Center(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              fish != null ? FishIcon(species: fish!, size: 70) : GameIcon(icon, size: 48),
              const SizedBox(height: 6),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14))),
            ]),
          ),
        ]),
      );
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFE6F8F6));
    final path = Path()..addRRect(rr.deflate(1));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Sea.teal;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 14) {
        canvas.drawPath(m.extractPath(d, d + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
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
            Text(card.family.label + (card.starter ? ', carte de départ' : ''),
                style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
            const SizedBox(height: 6),
            Text(
                owned
                    ? card.describe(level)
                    : 'Pas encore trouvée.',
                style: const TextStyle(color: Sea.inkSoft)),
            if (action != null) Align(alignment: Alignment.centerRight, child: action),
          ],
        ),
      ),
    );
  }
}

/// Collection de cartes : une grille de cartes (possédées d'abord, puis par rareté), les autres en « ??? ».
Future<void> showCardsSheet(BuildContext context, Player player) {
  final catalog = allCards.where((c) => !c.retired || player.cards.contains(c.id)).toList();
  final sorted = [...catalog]..sort((a, b) {
      final oa = player.cards.contains(a.id) ? 0 : 1, ob = player.cards.contains(b.id) ? 0 : 1;
      return oa != ob ? oa - ob : b.rarity.index - a.rarity.index;
    });
  final next = player.nextCardLevel;
  var showMissing = false;
  List<CardDef> vis(List<CardDef> l) => showMissing ? l : l.where((c) => player.cards.contains(c.id)).toList();
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => StatefulBuilder(builder: (ctx, setMissing) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => CustomScrollView(
          controller: scroll,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Expanded(
                      child: FittedBox(
                          fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const Text('Cartes', style: Sea.titleStyle))),
                  if (player.pearls > 0 || player.ascensions > 0) ...[
                    const GameIcon('pearl', size: 22),
                    const SizedBox(width: 4),
                    Text('${player.pearls}', style: const TextStyle(fontSize: 16, color: Sea.ink, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 14),
                  ],
                  Text('${player.cards.length}/${catalog.length}', style: const TextStyle(fontSize: 18, color: Sea.inkSoft)),
                ]),
              ),
            ),
            if (next != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: Text('Prochaine carte au niveau $next', style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
              sliver: SliverToBoxAdapter(
                child: GestureDetector(
                  onTap: () => setMissing(() => showMissing = !showMissing),
                  child: Row(children: [
                    Checkbox(
                      value: showMissing,
                      activeColor: Sea.teal,
                      onChanged: (v) => setMissing(() => showMissing = v ?? false),
                    ),
                    const Text('Afficher les cartes manquantes', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
            // Les pouvoirs (à équiper) d'abord, pour changer de pouvoir facilement, puis les cartes passives.
            for (final (title, list, total) in [
              ('Pouvoirs', vis(sorted.where((c) => c.isPower).toList()), catalog.where((c) => c.isPower).length),
              ('Cartes passives', vis(sorted.where((c) => !c.isPower && !c.isSailor).toList()),
                  catalog.where((c) => !c.isPower && !c.isSailor).length),
              if (player.sailorsUnlocked)
                ('Marins', vis(sorted.where((c) => c.isSailor).toList()), catalog.where((c) => c.isSailor).length),
            ]) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(children: [
                    Text(title, style: const TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w900, fontSize: 18)),
                    const SizedBox(width: 8),
                    Text('${list.where((c) => player.cards.contains(c.id)).length}/$total',
                        style: const TextStyle(color: Sea.inkSoft, fontSize: 14)),
                    if (title == 'Cartes passives') ...[
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Sea.gold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Sea.gold, width: 1.5),
                        ),
                        child: Text('Équipées ${player.usedSlots}/${player.cardSlots}',
                            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
                      ),
                    ],
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 20, crossAxisSpacing: 18, childAspectRatio: 1 / 1.5),
                  delegate: SliverChildBuilderDelegate(
                    childCount: list.length,
                    (ctx, i) {
                      final c = list[i];
                      return LayoutBuilder(builder: (ctx, box) {
                        if (!player.cards.contains(c.id)) return _UnknownCard(width: box.maxWidth);
                        final off = Player.usesSlot(c) && !player.isEquipped(c.id);
                        return GestureDetector(
                          onTap: () => showCardDetail(ctx, player, c),
                          child: Opacity(
                            opacity: off ? 0.5 : 1,
                            child: LivelyCard(
                            rarity: c.rarity,
                            seed: i + (c.isPower ? 0 : 50),
                            child: CardFace(
                              card: c,
                              width: box.maxWidth,
                              level: player.cardLevel(c.id),
                              equipped: player.equippedPower == c.id || player.equippedPower2 == c.id || (Player.usesSlot(c) && player.isEquipped(c.id)),
                              copies: c.maxLevel > 1 ? player.copiesShown(c.id) : null,
                            ),
                          ),
                          ),
                        );
                      });
                    },
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      )),
    ),
  );
}

/// Carte pas encore trouvée : dos de carte assombri, « ??? ».
class _UnknownCard extends StatelessWidget {
  const _UnknownCard({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width * 1.45,
        decoration: BoxDecoration(
          color: const Color(0xFFDCE9EA),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Sea.rowABorder, width: 2),
        ),
        alignment: Alignment.center,
        child: const Text('???', style: TextStyle(color: Sea.inkFaint, fontSize: 22, fontWeight: FontWeight.w900)),
      );
}

/// Détail d'une carte : la carte en très grand sur fond sombre, « Améliorer » et son coût dessous,
/// une croix en haut à droite ; toucher à côté de la carte referme.
/// Carte en grand. Avec [selectLabel] et [onSelect] : un bouton de choix en plus (ex. embarquer un marin).
Future<void> showCardDetail(BuildContext context, Player player, CardDef c, {String? selectLabel, VoidCallback? onSelect}) {
  return withWallet(context, Navigator.of(context).push(PageRouteBuilder(
    opaque: false,
    barrierColor: const Color(0xD903111F),
    barrierDismissible: true,
    transitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)), child: child),
    ),
    // Un Material sous la page : sans lui, tout le texte est souligné deux fois en jaune.
    pageBuilder: (ctx, _, _) => Material(type: MaterialType.transparency, child: ListenableBuilder(
      listenable: player,
      builder: (ctx, _) {
        final cost = player.cardUpgradeCost(c.id);
        final lv = player.cardLevel(c.id);
        final size = MediaQuery.sizeOf(ctx);
        final w = min(size.width * 0.82, (size.height - 270) / 1.45);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(ctx),
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  // Les boutons (même grisés) ne ferment pas la carte : seul le fond la ferme.
                  child: GestureDetector(onTap: () {}, child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () {},
                        child: LivelyCard(
                          rarity: c.rarity,
                          child: CardFace(
                            card: c,
                            width: w,
                            level: lv,
                            equipped: player.equippedPower == c.id || player.equippedPower2 == c.id || (Player.usesSlot(c) && player.isEquipped(c.id)),
                            copies: c.maxLevel > 1 ? player.copiesShown(c.id) : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (onSelect != null) ...[
                        RopeButton(
                          label: selectLabel ?? 'Sélectionner',
                          width: 260,
                          height: 58,
                          onTap: () {
                            Feel.select();
                            Navigator.pop(ctx);
                            onSelect();
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (cost != null)
                        // Grisé quand il manque des doublons ou des perles : le toucher ne ferme pas la carte.
                        GestureDetector(
                        onTap: () {},
                        child: RopeButton(
                          label: 'Améliorer',
                          width: 240,
                          height: 58,
                          color: player.canUpgradeCard(c.id) ? Sea.teal : const Color(0xFF7D9BA3),
                          shadow: player.canUpgradeCard(c.id) ? Sea.tealShadow : const Color(0xFF5E7A82),
                          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                            const SizedBox(width: 10),
                            const GameIcon('pearl', size: 24),
                            const SizedBox(width: 3),
                            Text('${cost.$2}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                          ]),
                          onTap: player.canUpgradeCard(c.id)
                              ? () {
                                  final before = player.cardLevel(c.id);
                                  player.upgradeCard(c.id);
                                  // Même mise en scène que le tirage : la carte se retourne et brille.
                                  showCardUpgradeFx(ctx, c, before, player.cardLevel(c.id));
                                }
                              : null,
                        ),
                        ),
                      if (Player.usesSlot(c)) ...[
                        const SizedBox(height: 12),
                        RopeButton(
                          label: player.isEquipped(c.id)
                              ? 'Retirer'
                              : player.usedSlots >= player.cardSlots
                                  ? 'Emplacements pleins'
                                  : 'Équiper',
                          width: 260,
                          height: 58,
                          color: player.isEquipped(c.id) || player.usedSlots >= player.cardSlots ? const Color(0xFF7D9BA3) : Sea.teal,
                          shadow: player.isEquipped(c.id) || player.usedSlots >= player.cardSlots ? const Color(0xFF5E7A82) : Sea.tealShadow,
                          onTap: player.isEquipped(c.id) || player.usedSlots < player.cardSlots
                              ? () {
                                  Feel.select();
                                  player.toggleEquip(c.id);
                                }
                              : null,
                        ),
                        const SizedBox(height: 6),
                        Text('Emplacements ${player.usedSlots}/${player.cardSlots}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ],
                      if (Player.canSwitchOff(c) && player.cards.contains(c.id)) ...[
                        const SizedBox(height: 12),
                        RopeButton(
                          label: player.disabledCards.contains(c.id) ? 'Activer' : 'Désactiver',
                          width: 260,
                          height: 58,
                          color: player.disabledCards.contains(c.id) ? Sea.teal : const Color(0xFF7D9BA3),
                          shadow: player.disabledCards.contains(c.id) ? Sea.tealShadow : const Color(0xFF5E7A82),
                          onTap: () {
                            Feel.select();
                            player.toggleCardOff(c.id);
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(player.disabledCards.contains(c.id) ? 'Carte désactivée : les communes reviennent.' : 'Carte active.',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ],
                      if (c.isPower) ...[
                        const SizedBox(height: 12),
                        if (player.equippedPower == c.id)
                          const Text('Équipé', style: TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 20))
                        else if (player.equippedPower2 == c.id)
                          const Text('Équipé en deuxième pouvoir', style: TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 18))
                        else
                          RopeButton(
                            label: player.stats.cards.twoPowers ? 'Pouvoir 1' : 'Équiper',
                            width: 240,
                            height: 58,
                            onTap: () {
                              Feel.select();
                              player.equipPower(c.id);
                            },
                          ),
                        if (player.stats.cards.twoPowers && player.equippedPower != c.id && player.equippedPower2 != c.id) ...[
                          const SizedBox(height: 8),
                          RopeButton(
                            label: 'Pouvoir 2',
                            width: 240,
                            height: 58,
                            onTap: () {
                              Feel.select();
                              player.equipPower2(c.id);
                            },
                          ),
                        ],
                      ],
                    ],
                  ),
                )),
                Positioned(
                  right: 8,
                  top: 8,
                  child: IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 34),
                    tooltip: 'Fermer',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  ))));
}

/// L'ascension : ce qu'on gagne, ce qu'on garde, ce qu'on perd.
/// Renvoie true si le joueur a fait l'ascension.
Future<bool> showAscensionSheet(BuildContext context, Player player) async {
  final done = await showWoodSheet<bool>(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) {
      final reqLv = player.currentAscensionLevel;
      final belowReq = player.level < reqLv;
      final belowBest = player.belowBestAscension;
      final gain = belowReq ? 0 : player.pearlsForAscension;
      final bosses = player.bossesBeaten.length;
      final bossBonus = player.pendingAscensionBossBonus;
      final now = player.ascensionGoldMult, next = now + 0.5 + bossBonus;
      // Palier atteint et prochain palier : si sous le niveau requis, à droite on montre les gains au niveau minimum requis.
      final tier = player.ascensionTierAt(belowReq ? player.level : max(player.level, reqLv));
      final nextTier = belowReq ? reqLv : player.nextAscensionTier;
      final starsGain = player.starsIfAscendNow;
      const later = Color(0xFFE0573A);
      Widget cmp(String icon, String left, [String? right]) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              GameIcon(icon, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: left),
                  if (right != null && right != left) ...[
                    const TextSpan(text: '  >>  ', style: TextStyle(color: Sea.inkSoft)),
                    TextSpan(text: right, style: const TextStyle(color: later)),
                  ],
                ]), style: const TextStyle(color: Sea.ink, fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ]),
          );
      final nowS = player.ascensionScaleMult, nextS = nowS + 0.25;
      String x(double m) => '×${m.toStringAsFixed(2).replaceAll('.', ',')}';
      // Lignes courtes, une icône chacune.
      Widget line(String icon, String text, {Color color = Sea.ink}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              GameIcon(icon, size: 26),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 15, fontWeight: FontWeight.w700))),
            ]),
          );
      Widget title(String text, Color color) => Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(text, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w900)),
            ),
          );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Ascension', style: Sea.titleStyle),
              Text('Ascension : ${player.ascensions}', style: const TextStyle(color: Sea.inkSoft)),
              // Niveau actuel  >>  prochain palier (dans une autre couleur).
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Niveau ${player.level}'),
                    if (nextTier != null) ...[
                      const TextSpan(text: '  >>  ', style: TextStyle(color: Sea.inkSoft)),
                      TextSpan(text: '$nextTier', style: const TextStyle(color: later)),
                    ],
                  ]),
                  style: const TextStyle(color: Sea.ink, fontSize: 24, fontWeight: FontWeight.w900),
                ),
              ),
              if (nextTier != null && !belowBest)
                const Text(
                  'À gauche, ce que tu as. À droite, ce que tu aurais au prochain palier.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Sea.inkSoft, fontSize: 13),
                ),
              title('Tu gagnes', const Color(0xFF8E5BB5)),
              cmp('pearl', '+${shortNumber(gain)} perles',
                  nextTier == null ? null : '+${shortNumber((player.pearlsAt(nextTier) * player.pearlGainMult).round())} perles'),
              cmp('card', Player.ascensionTierNames[max(0, tier)],
                  nextTier == null ? null : Player.ascensionTierNames[max(0, player.ascensionTierAt(nextTier))]),
              line(
                'star',
                player.bestAscensionLevel >= Player.maxConstellationStars * 10 && starsGain == 0
                    ? '0 ★ (maximum d\'étoiles atteint)'
                    : starsGain > 0
                        ? '+$starsGain ★ de Constellation (record : niv. ${player.bestAscensionLevel})'
                        : '0 ★ (prochaine étoile au niv. ${player.nextStarLevel}, record : ${player.bestAscensionLevel})',
              ),
              line('card', 'Une carte améliorée, au choix parmi 3'),
              line('trophy', 'Boss vaincus : $bosses, soit +${(bossBonus * 100).toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '')} % de bonus en plus'),
              line('coin', 'Or et XP : ${x(now)} devient ${x(next)}'),
              line('scale', 'Écailles et perles : ${x(nowS)} devient ${x(nextS)}'),
              line('trophy', 'Les boss reviennent'),
              title('Tu gardes', const Color(0xFF11998D)),
              line('card', 'Cartes, doublons et perles'),
              line('book', 'Bestiaire, écailles et records'),
              const SizedBox(height: 16),
              RopeButton(
                label: player.level < reqLv ? 'Niveau $reqLv requis' : 'Faire l\'ascension',
                width: 260,
                height: 58,
                fontSize: 20,
                color: player.level < reqLv ? const Color(0xFFB0BEC5) : Sea.coral,
                shadow: player.level < reqLv ? const Color(0xFF8A9AA3) : Sea.coralShadow,
                trailing: player.level < reqLv ? const Icon(Icons.lock_rounded, color: Colors.white, size: 24) : null,
                onTap: player.level < reqLv ? null : () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (d) => Dialog(
                      backgroundColor: Colors.transparent,
                      child: WoodPanel(
                        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Text('Repartir au niveau 1 ?', style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          Text('Tu gagnes $gain perles. Ton or et ta canne repartent de zéro.',
                              textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
                          const SizedBox(height: 16),
                          RopeButton(label: 'Ascension !', width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Pas encore', style: TextStyle(color: Sea.inkSoft))),
                        ]),
                      ),
                    ),
                  );
                  if (ok == true && ctx.mounted) {
                    player.ascend();
                    // Nouveau record d'ascensions : envoyé tout de suite à Google.
                    PlayGames.instance.submitScores();
                    Navigator.pop(ctx, true);
                  }
                },
              ),
            ],
          ),
        ),
      );
    },
  );
  return done == true;
}

/// Après l'ascension : une carte améliorée d'un niveau, à choisir parmi 3.
/// Défis du jour : trois missions, une récompense chacune, et un bonus pour les trois.
Future<void> showChallengesSheet(BuildContext context, Player player, {bool achievementsFirst = false, int? startTab}) {
  var tab = startTab ?? (achievementsFirst ? 1 : 0);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setTab) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) {
          final list = player.todayChallenges();
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Tabs(
                      labels: const ['Quêtes', 'Succès', 'Carnet'],
                      badges: [player.claimableChallenges > 0, player.claimableAchievements > 0, player.carnetReady],
                      selected: tab,
                      onTap: (i) => setTab(() => tab = i),
                    ),
                    const SizedBox(height: 12),
                    if (tab == 2)
                      _Carnet(player: player)
                    else if (tab == 1)
                      _AchievementsList(player: player)
                    else ...[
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
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

/// Onglets en pastilles (crème et lagon), avec un point corail quand il y a quelque chose à ramasser.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.labels, required this.selected, required this.onTap, this.badges = const []});

  final List<String> labels;
  final List<bool> badges;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(22), border: Border.all(color: Sea.border, width: 2)),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () {
                Feel.play(Sfx.clic);
                onTap(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(color: i == selected ? Sea.teal : Colors.transparent, borderRadius: BorderRadius.circular(18)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Flexible(
                    child: Text(labels[i],
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: i == selected ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                  ),
                  if (i < badges.length && badges[i]) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: Sea.coral, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Liste des succès : ceux à ramasser d'abord, puis le palier en cours de chaque famille.
class _AchievementsList extends StatelessWidget {
  const _AchievementsList({required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final claimable = achievements.where((a) => player.achDone(a) && !player.achClaimed.contains(a.id)).toList();
    final current = <Achievement>[];
    for (final m in AchMetric.values) {
      final next = achievements.where((a) => a.metric == m && !player.achDone(a)).firstOrNull;
      if (next != null) current.add(next);
    }
    final done = player.achClaimed.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$done succès sur ${achievements.length} ramassés. Ils se gardent pour toujours, même après une ascension.',
          style: const TextStyle(color: Sea.inkSoft)),
      const SizedBox(height: 12),
      for (final a in claimable) _AchievementTile(player: player, a: a),
      for (final a in current) _AchievementTile(player: player, a: a),
      if (claimable.isEmpty && current.isEmpty)
        const Text('Tous les succès sont réussis. Chapeau !', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700)),
    ]);
  }
}

/// Le carnet de bord : la page en cours en grand, les pages lues au-dessus, la suite cachée.
class _Carnet extends StatelessWidget {
  const _Carnet({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final page = player.carnetPage;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Carnet de bord : ${player.carnetStep}/${carnet.length} pages',
          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      if (page == null)
        Parchment(
          child: const Text('Tu as rempli tout le carnet. La suite... plus tard.',
              textAlign: TextAlign.center, style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15)),
        )
      else
        Parchment(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Page ${player.carnetStep + 1} : ${page.title}',
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 6),
            Text('« ${page.story} »', style: const TextStyle(color: Sea.ink, fontStyle: FontStyle.italic, fontSize: 14)),
            const SizedBox(height: 12),
            _AchievementTile(
              player: player,
              a: Achievement('carnet', page.task, 'Mission du carnet', page.metric, page.goal, scales: page.scales, pearls: page.pearls),
              onClaim: () => player.claimCarnet(),
            ),
          ]),
        ),
      const SizedBox(height: 12),
      for (var i = player.carnetStep - 1; i >= 0; i--)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, color: Sea.teal, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Page ${i + 1} : ${carnet[i].title}',
                  style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
    ]);
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.player, required this.a, this.onClaim});

  final Player player;
  final Achievement a;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final v = player.achValue(a.metric);
    final ready = v >= a.goal;
    String fmt(num n) => n >= 10000 ? _short(n.round()) : '${n.floor()}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ready ? const Color(0xFFFFF6EF) : Sea.rowA,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ready ? Sea.coral : Sea.rowABorder, width: 2),
      ),
      child: Row(children: [
        GameIcon(a.metric.icon, size: 34),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
            Text(a.text, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (v / a.goal).clamp(0.0, 1.0).toDouble(),
                minHeight: 7,
                color: ready ? Sea.coral : Sea.teal,
                backgroundColor: Sea.rowABorder,
              ),
            ),
            const SizedBox(height: 2),
            Text('${fmt(min(v, a.goal))} / ${fmt(a.goal)}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 10),
        _RewardChips(
          scales: a.scales,
          pearls: a.pearls,
          onClaim: ready
              ? () {
                  Feel.play(Sfx.pieces);
                  Feel.medium();
                  if (onClaim != null) {
                    onClaim!();
                  } else {
                    player.claimAchievement(a);
                  }
                }
              : null,
        ),
      ]),
    );
  }
}

/// Récompense en écailles et perles ; un bouton « Ramasser » quand c'est prêt.
class _RewardChips extends StatelessWidget {
  const _RewardChips({this.scales = 0, this.pearls = 0, this.onClaim});

  final int scales, pearls;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final color = onClaim != null ? Colors.white : Sea.inkSoft;
    final col = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (n, icon) in [(scales, 'scale'), (pearls, 'pearl')])
        if (n > 0)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_short(n), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            GameIcon(icon, size: 16),
          ]),
    ]);
    if (onClaim == null) return col;
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      onPressed: onClaim,
      child: col,
    );
  }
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
              Text(shortNumber(player.scales), style: const TextStyle(fontSize: 18, color: Color(0xFF11998D), fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            Builder(builder: (_) {
              final w = player.world;
              final rate = player.exchangerRateOf(w);
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFEAF9FC), Color(0xFFFFFFFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Sea.teal, width: 2.2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1800695C), blurRadius: 8, offset: Offset(0, 3)),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Sea.teal.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.currency_exchange_rounded, color: Sea.teal, size: 22),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Changeur du port',
                          style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Sea.teal,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'MONDE ${w + 1}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3FBFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFB2DFDB), width: 1.2),
                      ),
                      child: rate > 0
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('Cours actuel : ',
                                    style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                const Text('1 ', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
                                const GameIcon('scale', size: 15),
                                const Text('  ≈  ', style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                                Text('${shortNumber(rate.round())} ',
                                    style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.w900, fontSize: 13.5)),
                                const GameIcon('coin', size: 15),
                              ],
                            )
                          : const Text(
                              'Cours en cours d\'initialisation',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Sea.teal,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => showExchangerSheet(ctx, player, initialChart: false),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: const Text('Convertir', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Sea.teal,
                            side: const BorderSide(color: Sea.teal, width: 1.8),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => showExchangerSheet(ctx, player, initialChart: true),
                          icon: const Icon(Icons.show_chart_rounded, size: 18),
                          label: const Text('Voir le cours', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                        ),
                      ),
                    ]),
                  ],
                ),
              );
            }),
            if (player.unlocked(Feature.cartes)) ...[
              const _ShopSection(icon: 'card', title: 'Cartes'),
            ],
            if (player.unlocked(Feature.cartes) && !player.canDrawMoreCards)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Tu as déjà toutes les cartes.', textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft)),
              ),
            if (player.unlocked(Feature.cartes) && player.dailyShopCard != null)
              _ShopTile(
                icon: 'card',
                leading: CardLogo(player.dailyShopCard!.rarity.color, size: 36),
                title: 'Carte du jour : ${player.dailyShopCard!.name}',
                text: player.dailyShopCard!.describe(max(1, player.cardLevel(player.dailyShopCard!.id))),
                price: Player.dailyCardPrice(player.dailyShopCard!.rarity),
                tag: player.dailyCardBought ? 'Achetée' : null,
                enabled: player.scales >= Player.dailyCardPrice(player.dailyShopCard!.rarity),
                onBuy: () {
                  Feel.play(Sfx.carteRare);
                  player.buyDailyCard();
                },
              ),
            if (player.unlocked(Feature.cartes) && player.doublonTargets.isNotEmpty)
              _ShopTile(
                icon: 'card',
                title: 'Doublon au choix',
                text: 'Un exemplaire de plus de la carte de ton choix, une fois par jour.',
                price: Player.doublonPrice,
                tag: player.doublonBought ? 'Acheté' : null,
                enabled: player.scales >= Player.doublonPrice,
                onBuy: () => _pickDoublon(ctx, player),
              ),
            if (player.unlocked(Feature.cartes) && player.canDrawMoreCards)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: CardRarity.legendaire.color.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: CardRarity.legendaire.color, width: 2),
                  ),
                  child: Column(children: [
                    Text(
                      player.packsBeforePity <= 1
                          ? 'Légendaire garantie au prochain paquet'
                          : 'Légendaire garantie dans ${player.packsBeforePity} paquets',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    if (player.scales > Player.packScaleThreshold)
                      const Text(
                        'Prix indexé sur tes écailles (> 10 000)',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11),
                      ),
                  ]),
                ),
              ),
            if (player.unlocked(Feature.cartes) && player.canDrawMoreCards)
              for (final p in CardPack.values)
                if (p != CardPack.marins || player.sailorsUnlocked)
                _ShopTile(
                  icon: 'card',
                  // La carte de couleur de la rareté garantie.
                  leading: CardLogo((p.atLeast ?? (p == CardPack.marins ? CardRarity.rare : CardRarity.commune)).color,
                      size: 36,
                      symbol: p == CardPack.marins
                          ? Icons.anchor_rounded
                          : (p == CardPack.legendaire ? Icons.workspace_premium_rounded : Icons.star_rounded)),
                  title: p.label,
                  text: p.description,
                  price: player.packPrice(p),
                  enabled: player.scales >= player.packPrice(p),
                  onBuy: () {
                    Feel.play(Sfx.coffre);
                    // Le tirage s'ouvre par-dessus l'échoppe, qui reste ouverte ensuite.
                    if (player.buyCardPack(p)) drawPendingCards(ctx, player, Random(), one: true);
                  },
                ),
            // Appâts en bas : les cartes passent en premier (Romain).
            if (player.unlocked(Feature.cartes)) const SizedBox(height: 14),
            _ShopSection(
              icon: 'rod',
              title: player.doubleBaitUnlocked
                  ? 'Appâts (${(player.bait != null ? 1 : 0) + (player.bait2 != null ? 1 : 0)}/2)'
                  : 'Appâts',
            ),
            for (final b in Bait.values)
              Builder(builder: (_) {
                final in1 = player.bait == b;
                final in2 = player.bait2 == b;
                final canSlot1 = player.bait == null;
                final canSlot2 = player.doubleBaitUnlocked && player.bait != null && player.bait2 == null && !in1;
                final tag = in1
                    ? (player.baitDives > 1 ? 'Prêt (${player.baitDives})' : 'Prêt')
                    : (in2 ? (player.bait2Dives > 1 ? 'Prêt 2 (${player.bait2Dives})' : 'Prêt 2') : null);
                return _ShopTile(
                  icon: 'rod',
                  title: b.label,
                  text: b.description,
                  price: player.baitPrice(b),
                  tag: tag,
                  enabled: (canSlot1 || canSlot2) && player.scales >= player.baitPrice(b),
                  onBuy: () {
                    Feel.play(Sfx.pieces);
                    player.buyBait(b, slot2: !canSlot1 && canSlot2);
                  },
                );
              }),
          ],
        ),
      ),
    ),
  );
}

/// Choix de la carte qui reçoit le doublon acheté.
Future<void> _pickDoublon(BuildContext context, Player player) async {
  Feel.play(Sfx.clic);
  final targets = [...player.doublonTargets]..sort((a, b) => b.rarity.index - a.rarity.index);
  // Même écran que le tirage : on fait défiler ses cartes et on choisit celle qui reçoit l'exemplaire.
  final c = await showCardUpgradePick(context, player, targets,
      title: 'Doublon au choix', subtitle: 'Celle que tu choisis reçoit un exemplaire.', copies: true, canCancel: true);
  if (c != null && player.buyDoublon(c.id)) Feel.play(Sfx.carteRare);
}

/// Titre de catégorie de l'échoppe : icône, nom, petite explication.
class _ShopSection extends StatelessWidget {
  const _ShopSection({required this.icon, required this.title});
  final String icon, title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
        child: Row(children: [
          GameIcon(icon, size: 28),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 18)),
        ]),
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
      this.tag,
      this.leading});
  final String icon, title, text;

  /// Remplace l'icône : par exemple la petite carte de couleur d'un paquet.
  final Widget? leading;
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
          SizedBox(width: 40, height: 40, child: Center(child: leading ?? GameIcon(icon, size: 40))),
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
                Text(shortNumber(price)),
                const SizedBox(width: 4),
                const GameIcon('scale', size: 18),
              ]),
            ),
        ],
      ),
    );
  }
}


/// Nombre court : 1 250 → « 1,3 k », 2 400 000 → « 2,4 M », 5 000 000 000 → « 5 Md ».
String _short(int n) => shortNumber(n);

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

/// Écran Statistiques globales : toutes les stats utiles du joueur qui ne sont pas dans les classements.
Future<void> showStatsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  String x(double m) => '×${m.toStringAsFixed(2).replaceAll('.', ',')}';
  String pct(double p) => '+${p.round()} %';
  String sec(double s) => '${s.toStringAsFixed(s % 1 == 0 ? 0 : 1).replaceAll('.', ',')} s';

  final fx = player.stats.cards;
  final cb = player.constellationBonuses;
  final ascBaseGold = 1.0 + 0.5 * player.ascensions;
  final ascBoss = player.ascensionBossBonus;
  final ascTotalGoldXp = player.ascensionGoldMult; // = ascBaseGold + ascBoss
  final totalGoldMult = player.stats.sellMultiplier * ascTotalGoldXp;
  final totalXpMult = fx.xpMult * ascTotalGoldXp;
  final totalScaleMult = fx.scaleMult * player.ascensionScaleMult;
  final phareLv = player.monumentLevel(Monument.phareOr);
  final phareMult = phareLv <= 0 ? 1.0 : 1.15 + 0.05 * (phareLv - 1);
  final fleetPearlMult = 1.0 + BoatUpgrade.nacrePearlPct / 100.0 * player.fleetLevel(BoatUpgrade.nacre);
  final constPearlMult = 1.0 + cb.pearlPct / 100.0;
  final mascotPearlMult = player.activeMascots.contains(Mascot.pieuvre)
      ? 1.0 + 0.10 * player.mascotLevel(Mascot.pieuvre)
      : 1.0;
  final totalPearlMult = player.pearlGainMult;
  final totalNacreMult = 1.0 + cb.nacrePct / 100.0;
  final bonusAirSec = fx.extraDiveTime + cb.airSec;
  final variantPct = (fx.variantLuck - 1.0) * 100.0;
  final mutationPct = (fx.mutationLuck - 1.0) * 100.0;
  final startDepths = cb.startDepths.toList()..sort();
  final depthsLabel = startDepths.isEmpty
      ? 'Aucun'
      : startDepths.map((d) => '${d.round()}\u00A0m').join(', ');

  final rows = <(String, String, bool)>[
    // bool = true pour une ligne Total (en gras/couleur)
    ('— Or —', '', false),
    ('Base (canne, cartes, bonus)', x(player.stats.sellMultiplier), false),
    ('Ascensions (${player.ascensions} × +50 %)', x(ascBaseGold), false),
    ('Trophées boss (inclus ascension)', pct(ascBoss * 100), false),
    ('Total Ascension (or & XP)', x(ascTotalGoldXp), false),
    ('Total Or', x(totalGoldMult), true),
    ('— XP —', '', false),
    ('Cartes', x(fx.xpMult), false),
    ('Ascension (inclut trophées boss)', x(ascTotalGoldXp), false),
    ('Total XP', x(totalXpMult), true),
    ('— Écailles —', '', false),
    ('Cartes', x(fx.scaleMult), false),
    ('Ascension', x(player.ascensionScaleMult), false),
    ('Total Écailles', x(totalScaleMult), true),
    ('— Perles —', '', false),
    ('Coffre de nacre (bateaux)', x(fleetPearlMult), false),
    ('Phare d\'or', x(phareMult), false),
    ('Constellations', x(constPearlMult), false),
    ('Pieuvre (compagnon)', x(mascotPearlMult), false),
    ('Total Perles', x(totalPearlMult), true),
    ('— Nacre noire —', '', false),
    ('Constellations', x(totalNacreMult), false),
    ('Total Nacre noire', x(totalNacreMult), true),
    ('— Plongée (hors canne) —', '', false),
    ('Respiration bonus', '+${sec(bonusAirSec)}', false),
    ('Vitesse de descente', x(fx.descentMult * (1.0 + cb.descentPct / 100.0)), false),
    ('Crochets', '${1 + fx.hooks}', false),
    ('Chocs ignorés', '${cb.freeHits}', false),
    ('Secondes chances', '${fx.secondChances}', false),
    ('Pouvoirs bonus', '+${cb.extraPowerUses}', false),
    ('Départs accélérés', depthsLabel, false),
    ('— Rareté & Butin —', '', false),
    ('Variantes', pct(max(0, variantPct)), false),
    ('Mutations', pct(max(0, mutationPct)), false),
    ('Butin des boss', x(fx.bossLoot * (1.0 + cb.bossLootPct / 100.0)), false),
    ('Perles par boss', '+${cb.bossPearls}', false),
    ('Chance de coffre', x(fx.chestChance), false),
    ('Or de la flotte', x(1.0 + cb.fleetPct / 100.0), false),
    ('— Progression —', '', false),
    ('Poissons pêchés', _short(player.totalCatches), false),
    ('Coffres ouverts', _short(player.totalChests), false),
    ('Victoires sur boss', _short(player.bossWins), false),
    ('Cartes équipées max', '${player.cardSlots}', false),
    ('Choix par tirage', '${3 + fx.extraChoices + cb.extraChoices}', false),
    ('Étoiles Constellation', '${player.constellationStars} / ${Player.maxConstellationStars}', false),
    ('Bathyscaphe', 'Niv. ${player.bathyscapheStage} / 4', false),
  ];

  return showWoodSheet<void>(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    wallet: false,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.80),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Statistiques', style: Sea.titleStyle),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: rows.length,
                  separatorBuilder: (_, i) => rows[i].$2.isEmpty
                      ? const SizedBox.shrink()
                      : const Divider(color: Sea.rowABorder, height: 10),
                  itemBuilder: (_, i) {
                    final (label, val, isTotal) = rows[i];
                    if (val.isEmpty) {
                      return Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 2 : 12, bottom: 4),
                        child: Text(
                          label.replaceAll('—', '').trim(),
                          style: const TextStyle(
                            color: Sea.tealShadow,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
                        ),
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: isTotal ? Sea.ink : Sea.inkSoft,
                              fontSize: isTotal ? 14.5 : 13.5,
                              fontWeight: isTotal ? FontWeight.w900 : FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            val,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: isTotal ? Sea.tealShadow : Sea.ink,
                              fontSize: isTotal ? 15 : 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Classements : pour l'instant, les records du joueur dans chaque catégorie
/// (les rangs viendront avec Google Play Jeux).
Future<void> showRecordsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
    pageBuilder: (_, _, _) => _Leaderboard(player: player),
  ));
}

/// Une catégorie de classement : icône, nom, score du joueur (valeur pour trier, texte affiché).
class _Board {
  const _Board(this.icon, this.title, this.value, this.text, this.unit);
  final String icon, title, text, unit;
  final double value;
}

/// Écran Classements, version finale : catégories, Amis / Monde, podium, liste des rangs,
/// et ta position collée en bas. Scores de Google Play Jeux quand on est connecté, sinon toi seul.
class _Leaderboard extends StatefulWidget {
  const _Leaderboard({required this.player});
  final Player player;

  @override
  State<_Leaderboard> createState() => _LeaderboardState();
}

class _LeaderboardState extends State<_Leaderboard> {
  int _cat = 0;

  // Connexion Google ou classement qui arrive pendant qu'on regarde : on redessine.
  void _onGames() => mounted ? setState(() {}) : null;

  /// Fait vivre « mis à jour il y a X min ».
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    PlayGames.instance.addListener(_onGames);
    // Rien n'est envoyé à l'ouverture. On recharge seulement si le classement a plus d'une minute :
    // l'onglet regardé d'abord, puis les autres en fond.
    PlayGames.instance.openBoards(_boards[_cat].icon);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => _onGames());
  }

  @override
  void dispose() {
    _clock?.cancel();
    PlayGames.instance.removeListener(_onGames);
    super.dispose();
  }

  /// « Mis à jour il y a 3 min ».
  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return 'Mis à jour à l\'instant';
    if (m < 60) return 'Mis à jour il y a $m min';
    final h = m ~/ 60;
    if (h < 24) return 'Mis à jour il y a $h h';
    final d = h ~/ 24;
    return 'Mis à jour il y a $d jour${d > 1 ? 's' : ''}';
  }

  List<_Board> get _boards {
    final p = widget.player;
    return [
      _Board('rank_gold', 'Or max', p.maxGoldHeld.toDouble(), _short(p.maxGoldHeld), 'or'),
      _Board('rank_depth', 'Profondeur', p.bestDepth, '${p.bestDepth.round()}', 'm'),
      _Board('rank_dive', 'Meilleure plongée', p.bestDiveGold.toDouble(), _short(p.bestDiveGold), 'or'),
      // Espèces et variantes : chaque espèce découverte, plus chaque variante trouvée.
      _Board('rank_species', 'Espèces et variantes', p.speciesAndVariants.toDouble(), _short(p.speciesAndVariants), 'trouvailles'),
      _Board('rank_size', 'Plus gros poisson', p.biggestFishCm, _short(p.biggestFishCm.round()), 'cm'),
      _Board('rank_combo', 'Combo', p.bestCombo.toDouble(), _short(p.bestCombo), 'esquives'),
      _Board('ascension', 'Ascensions', p.ascensions.toDouble(), _short(p.ascensions), p.ascensions > 1 ? 'ascensions' : 'ascension'),
      _Board('rank_level', 'Niveau maximum', (p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level).toDouble(),
          _short(p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level), 'niv.'),
      _Board('rank_boss', 'Boss vaincus', p.uniqueBossesScore.toDouble(), _short(p.uniqueBossesScore), 'boss'),
      _Board('rank_worlds', 'Mondes', p.unlockedWorldsScore.toDouble(), '${p.unlockedWorldsScore}', '/ 8'),
    ];
  }

  String _fmt(String board, int raw) => board == 'rank_depth' || board == 'rank_worlds' ? '$raw' : _short(raw);

  @override
  Widget build(BuildContext context) {
    final b = _boards[_cat];
    final key = b.icon;
    final online = PlayGames.instance.boardRows[key];
    // Avec Google Play Jeux : les vrais joueurs. Sinon (ou en attendant) : toi seul.
    final g = PlayGames.instance;
    // Ton pseudo et ta photo Google Play quand tu es connecté.
    final onlineMe = online?.where((e) => e.me).firstOrNull;
    final meEntry = (name: g.playerName ?? onlineMe?.name ?? 'Toi', score: b.text, me: true, icon: g.myPhoto);
    // Ton record local passe avant un score Google pas encore à jour : le haut et le bas concordent.
    final localRaw = g.scoresOf(widget.player)[b.icon] ?? 0;
    final sorted = online == null
        ? null
        : ([for (final e in online) (row: e, raw: e.me ? max(e.raw, localRaw) : e.raw)]..sort((a, c) => c.raw - a.raw));
    final entries = sorted == null || sorted.isEmpty
        ? [meEntry]
        : [
            for (final e in sorted)
              (name: e.row.name, score: _fmt(b.icon, e.raw), me: e.row.me, icon: g.photoOf(e.row))
          ];
    final meIndex = sorted?.indexWhere((e) => e.row.me) ?? -1;
    final myRank = sorted == null || sorted.isEmpty
        ? 1
        : (meIndex >= 0 ? meIndex + 1 : (PlayGames.instance.boardRank[key] ?? 0));
    return Scaffold(
      backgroundColor: const Color(0xFF0E5C8C),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF5FB8E0), Color(0xFF1E8FB5), Color(0xFF0E5C8C), Color(0xFF06345C)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // En-tête : retour, titre.
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 12, 0),
                child: Row(children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 28),
                  ),
                  const Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('Classements',
                          style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, fontFamily: 'serif', shadows: [
                            Shadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2)),
                          ])),
                    ),
                  ),
                  // Statistiques globales du joueur (hors classements Google Play).
                  GestureDetector(
                    onTap: () {
                      Feel.play(Sfx.clic);
                      showStatsSheet(context, widget.player);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: Sea.cream,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Sea.border, width: 2.5),
                        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6, offset: Offset(0, 2))],
                      ),
                      child: const Text('Stats', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ),
                  if (PlayGames.instance.available) ...[
                    const SizedBox(width: 6),
                    // Succès Google : ouvre directement la page Google Play Jeux des succès.
                    GestureDetector(
                      onTap: () {
                        Feel.play(Sfx.clic);
                        PlayGames.instance.showAchievements();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Sea.cream,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: Sea.rare, width: 2.5),
                          boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 6, offset: Offset(0, 2))],
                        ),
                        child: const Text('Succès', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                      ),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 10),
              // Catégories.
              SizedBox(
                height: 98,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _boards.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final sel = i == _cat;
                    return GestureDetector(
                      onTap: () {
                        Feel.select();
                        setState(() => _cat = i);
                        // Actualisation en cours : cet onglet passe devant les autres.
                        PlayGames.instance.focus = _boards[i].icon;
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 82,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: sel ? Sea.cream : const Color(0x33FFFFFF),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: sel ? Sea.rare : const Color(0x55FFFFFF), width: sel ? 3 : 1.5),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          GameIcon(_boards[i].icon, size: 38),
                          const SizedBox(height: 2),
                          // Les noms longs passent à la ligne au lieu d'être coupés.
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(_boards[i].title,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                style: TextStyle(color: sel ? Sea.ink : Colors.white, fontSize: 11, fontWeight: FontWeight.w800, height: 1.1)),
                          ),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              // Actualisation en cours : une petite roue, pour que le joueur sache que ça arrive.
              // Sinon : l'âge du classement affiché.
              if (PlayGames.instance.online && !PlayGames.instance.boardLoading(key) && PlayGames.instance.signedIn && PlayGames.instance.boardsAt != null && online != null && online.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(14)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.update_rounded, color: Colors.white, size: 16),
                      const SizedBox(width: 6),
                      Text(_ago(PlayGames.instance.boardsAt!), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                    ]),
                  ),
                ),
              if (PlayGames.instance.online && PlayGames.instance.boardLoading(key))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(14)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                      SizedBox(width: 8),
                      Text('Actualisation…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                    ]),
                  ),
                ),
              // Sans réseau ou sans compte Google : tes records seulement, et on le dit.
              if (!PlayGames.instance.online || ((online == null || online.isEmpty) && !PlayGames.instance.boardLoading(key)))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(14)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: 6),
                      Text(
                          !PlayGames.instance.online
                              ? (online == null || online.isEmpty ? 'Hors ligne : tes records seulement' : 'Hors ligne : dernier classement connu')
                              : (PlayGames.instance.signedIn ? 'Classement indisponible : tes records seulement' : 'Non connecté : tes records seulement'),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                    ]),
                  ),
                ),
              const SizedBox(height: 14),
              // Podium : 2e, 1er, 3e.
              SizedBox(
                height: 215,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _Podium(rank: 2, height: 56, entry: entries.length > 1 ? entries[1] : null, unit: b.unit),
                    _Podium(rank: 1, height: 80, entry: entries.first, unit: b.unit),
                    _Podium(rank: 3, height: 40, entry: entries.length > 2 ? entries[2] : null, unit: b.unit),
                  ],
                ),
              ),
              // Liste des rangs.
              Expanded(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                  decoration: const BoxDecoration(
                    color: Sea.cream,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  // Glisser vers le bas : actualisation tout de suite, même avant la minute.
                  child: RefreshIndicator(
                    color: Sea.coral,
                    onRefresh: () {
                      PlayGames.instance.focus = b.icon;
                      return PlayGames.instance.refreshBoards();
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                      children: [
                        for (var i = 0; i < entries.length; i++) _RankRow(rank: i + 1, entry: entries[i], unit: b.unit),
                        for (var i = entries.length; i < 6; i++) _RankRow(rank: i + 1, entry: null, unit: b.unit),
                      ],
                    ),
                  ),
                ),
              ),
              // Ta position, toujours visible.
              Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: Sea.cream,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, -2))],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                  child: _RankRow(rank: myRank, entry: meEntry, unit: b.unit, sticky: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Avatar rond du joueur (initiale sur fond corail).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.size = 40, this.me = false, this.icon});
  final String name;
  final double size;
  final bool me;

  /// Photo Google Play (PNG en base64), décodée une seule fois.
  final String? icon;
  static final Map<int, Uint8List> _decoded = {};

  @override
  Widget build(BuildContext context) {
    final raw = icon;
    if (raw != null && raw.isNotEmpty) {
      final bytes = _decoded[raw.hashCode] ??= () {
        try {
          return base64Decode(raw.contains(',') ? raw.substring(raw.indexOf(',') + 1) : raw);
        } catch (_) {
          return Uint8List(0);
        }
      }();
      if (bytes.isNotEmpty) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: me ? Sea.coral : Colors.white, width: 2.5),
            image: DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover),
          ),
        );
      }
    }
    return _letter();
  }

  Widget _letter() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: me ? const [Color(0xFFFFB08F), Sea.coralShadow] : const [Color(0xFF8FE3FF), Color(0xFF2F7BF0)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white, width: 2.5),
        ),
        alignment: Alignment.center,
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.45)),
      );
}

class _Podium extends StatelessWidget {
  const _Podium({required this.rank, required this.height, required this.entry, required this.unit});
  final int rank;
  final double height;
  final ({String name, String score, bool me, String? icon})? entry;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final col = switch (rank) { 1 => Sea.rare, 2 => const Color(0xFFB8C7CC), _ => const Color(0xFFD08A52) };
    final e = entry;
    return SizedBox(
      width: 104,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (rank == 1) const Icon(Icons.workspace_premium_rounded, color: Sea.gold, size: 30),
          if (e != null) ...[
            _Avatar(name: e.name, size: rank == 1 ? 58 : 46, me: e.me, icon: e.icon),
            const SizedBox(height: 4),
            Text(e.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
            Text('${e.score} $unit',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w800, fontSize: 12)),
          ] else
            const Text('—', style: TextStyle(color: Color(0x88FFFFFF), fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Container(
            height: height,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [Color.lerp(col, Colors.white, 0.35)!, col], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 6),
            child: Text(rank > 0 ? '$rank' : '-',
                style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, shadows: [
                  Shadow(color: Color(0x55000000), blurRadius: 4),
                ])),
          ),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.entry, required this.unit, this.sticky = false});
  final int rank;
  final ({String name, String score, bool me, String? icon})? entry;
  final String unit;
  final bool sticky;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final me = e?.me ?? false;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: me ? const Color(0xFFFFF1E0) : Sea.rowA,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: me ? Sea.rare : Sea.rowABorder, width: me ? 2.5 : 1.5),
      ),
      child: Row(children: [
        SizedBox(
          width: 34,
          child: Text(rank > 0 ? '$rank' : '-',
              textAlign: TextAlign.center,
              style: TextStyle(color: rank <= 3 && e != null ? Sea.rareShadow : Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 18)),
        ),
        const SizedBox(width: 8),
        if (e != null) _Avatar(name: e.name, size: 36, me: me, icon: e.icon) else const SizedBox(width: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Text(e?.name ?? '—',
              style: TextStyle(color: e == null ? Sea.inkFaint : Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        if (e != null)
          Text.rich(TextSpan(children: [
            TextSpan(text: e.score, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            TextSpan(text: ' $unit', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
          ])),
      ]),
    );
  }
}

/// Bouton réglages (roue), le même sur l'accueil et en plongée.
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onTap,
        icon: const Icon(Icons.settings_rounded, color: Colors.white70, shadows: [Shadow(color: Color(0x66000000), blurRadius: 6)]),
        tooltip: 'Réglages',
      );
}

/// Réglages (son, vibrations). En plongée, [inDive] ajoute « Reprendre » et « Abandonner et remonter ».
/// Renvoie true si le joueur abandonne la plongée.
Future<bool> showSettingsSheet(BuildContext context, {bool inDive = false, Player? player}) async {
  final quit = await showWoodSheet<bool>(
    context: context,
    wallet: !inDive,
    backgroundColor: Sea.cream,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(inDive ? 'Pause' : 'Réglages', style: Sea.titleStyle),
              SwitchListTile(
                title: const Text('Son', style: TextStyle(color: Sea.ink)),
                value: Feel.soundOn,
                onChanged: (v) => setSheet(() => Feel.setSound(v)),
              ),
              SwitchListTile(
                title: const Text('Vibrations', style: TextStyle(color: Sea.ink)),
                value: Feel.hapticsOn,
                onChanged: (v) => setSheet(() => Feel.setHaptics(v)),
              ),
              SwitchListTile(
                title: const Text('Mode 60 FPS', style: TextStyle(color: Sea.ink)),
                subtitle: const Text('Plus fluide, consomme plus de batterie (60 FPS par défaut)',
                    style: TextStyle(color: Sea.inkSoft)),
                value: Feel.targetFps >= 60,
                onChanged: (v) => setSheet(() => Feel.setTargetFps(v ? 60 : 30)),
              ),
              SwitchListTile(
                title: const Text('Notification de la flotte', style: TextStyle(color: Sea.ink)),
                subtitle: const Text('Quand une cale est pleine', style: TextStyle(color: Sea.inkSoft)),
                value: Notifier.fleetOn,
                onChanged: (v) => setSheet(() => Notifier.setFleet(v)),
              ),
              SwitchListTile(
                title: const Text('Masquer l\'interface (captures)', style: TextStyle(color: Sea.ink)),
                subtitle: const Text('Double-tape l\'écran pour tout réafficher', style: TextStyle(color: Sea.inkSoft)),
                value: Feel.hideUi.value,
                onChanged: (v) {
                  setSheet(() => Feel.setHideUi(v));
                  if (v) Navigator.pop(ctx, false);
                },
              ),
              if (player != null && player.unlocked(Feature.cartes))
                SwitchListTile(
                  title: const Text('Tirages de cartes plus tard', style: TextStyle(color: Sea.ink)),
                  subtitle: const Text('Ils attendent sur le bouton carte de l\'accueil', style: TextStyle(color: Sea.inkSoft)),
                  value: player.deferCardDraws,
                  onChanged: (v) => setSheet(() => player.setDeferCardDraws(v)),
                ),
              // Annonces en plongée : un interrupteur par type de message.
              ExpansionTile(
                title: const Text('Annonces en plongée', style: TextStyle(color: Sea.ink)),
                subtitle: Text('${Feel.announces.length} sur ${Feel.announceKinds.length} affichées',
                    style: const TextStyle(color: Sea.inkSoft)),
                children: [
                  for (final (key, label) in Feel.announceKinds)
                    SwitchListTile(
                      dense: true,
                      title: Text(label, style: const TextStyle(color: Sea.ink)),
                      value: Feel.announce(key),
                      onChanged: (v) => setSheet(() => Feel.setAnnounce(key, v)),
                    ),
                ],
              ),
              if (!inDive && PlayGames.instance.available) const _PlayGamesBox(),
              if (!inDive && Updates.enabled) const _UpdateBox(),
              if (!inDive)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text('Version : build $buildNumber',
                      style: const TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              if (inDive) ...[
                const SizedBox(height: 10),
                RopeButton(
                    label: 'Reprendre',
                    width: 240,
                    height: 56,
                    color: Sea.teal,
                    shadow: Sea.tealShadow,
                    onTap: () => Navigator.pop(ctx, false)),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Abandonner et remonter', style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
  return quit == true;
}

/// Fenêtre « Nouvelle version disponible ». Renvoie true si le joueur télécharge.
Future<bool?> showUpdateDialog(BuildContext context, NewVersion v) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.system_update_rounded, color: Sea.teal, size: 44),
          const SizedBox(height: 6),
          const Text('Nouvelle version disponible',
              textAlign: TextAlign.center, style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
          Text('Build ${v.build} (tu as le build ${Updates.installed})',
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
          if (v.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 160),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(12)),
              child: SingleChildScrollView(child: Text(v.notes, style: const TextStyle(color: Sea.ink, fontSize: 13))),
            ),
          ],
          const SizedBox(height: 14),
          RopeButton(label: 'Télécharger', width: 220, height: 54, fontSize: 19, onTap: () => Navigator.pop(d, true)),
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Plus tard', style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700))),
        ]),
      ),
    ),
  );
  // Lien direct vers l'APK : le téléphone le télécharge, il n'y a plus qu'à l'ouvrir.
  if (go == true) await launchUrl(Uri.parse(v.url), mode: LaunchMode.externalApplication);
  return go;
}

/// Réglages : vérifier soi-même s'il existe une nouvelle version.
class _UpdateBox extends StatefulWidget {
  const _UpdateBox();

  @override
  State<_UpdateBox> createState() => _UpdateBoxState();
}

class _UpdateBoxState extends State<_UpdateBox> {
  bool _busy = false;
  String? _msg;

  Future<void> _check() async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    final r = await Updates.check();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = r.error ?? (r.upToDate ? 'Tu as la dernière version (build ${Updates.installed}).' : null);
    });
    final v = r.version;
    if (v != null) await showUpdateDialog(context, v);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _check,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Icon(Icons.system_update_rounded, color: Sea.teal),
            label: const Text('Vérifier les mises à jour', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_msg!, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
}

/// Réglages : compte Google Play Jeux et sauvegarde dans le cloud.
class _PlayGamesBox extends StatelessWidget {
  const _PlayGamesBox();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: PlayGames.instance,
        builder: (context, _) {
          final g = PlayGames.instance;
          final last = g.lastCloudSave;
          String ago() {
            if (last == null) return 'pas encore';
            final m = DateTime.now().difference(last).inMinutes;
            return m < 1 ? 'à l\'instant' : 'il y a $m min';
          }

          return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Sea.rowA,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Sea.rowABorder, width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Icon(Icons.sports_esports_rounded, color: Sea.teal, size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(g.signedIn ? 'Google Play Jeux : ${g.playerName ?? 'connecté'}' : 'Google Play Jeux',
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                ),
              ]),
              const SizedBox(height: 6),
              if (!g.signedIn)
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                  onPressed: g.signIn,
                  child: const Text('Se connecter', style: TextStyle(fontWeight: FontWeight.w900)),
                )
              else ...[
                Text('Sauvegarde Google : ${ago()}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(horizontal: 6)),
                      onPressed: g.busy ? null : () => g.uploadNow(),
                      child: const FittedBox(child: Text('Sauvegarder', style: TextStyle(fontWeight: FontWeight.w900))),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: g.busy ? null : () => _restore(context),
                      child: const FittedBox(child: Text('Récupérer', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900))),
                    ),
                  ),
                ]),
              ],
            ]),
          );
        },
      );

  Future<void> _restore(BuildContext context) async {
    final g = PlayGames.instance;
    final cloud = await g.readCloud();
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(cloud == null ? 'Aucune sauvegarde Google' : 'Récupérer la sauvegarde Google ?',
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            if (cloud != null)
              Text('Niveau ${cloud.level}, ${shortNumber(cloud.totalGold)} or gagnés. Elle remplace la partie de ce téléphone.',
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
            const SizedBox(height: 16),
            if (cloud != null)
              RopeButton(label: 'Récupérer', width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(cloud == null ? 'OK' : 'Annuler', style: const TextStyle(color: Sea.inkSoft))),
          ]),
        ),
      ),
    );
    if (ok == true && cloud != null) {
      final p = g.player;
      if (p != null) await p.importSave(cloud.raw);
    }
  }
}

/// Carte des régions : une coupe de l'océan, de la surface à la fosse, avec ce qu'on y a trouvé.
Future<void> showRegionMap(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        children: [
          const Text('Carte des régions', style: Sea.titleStyle),
          Text('${Player.worldNames[player.world]}, ton record : ${player.worldBest.round()} m',
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Column(children: [
              for (final z in Zone.of(player.world).where((z) => z.top < 1000 || player.abyssUnlockedOf(player.world)))
                _RegionBand(player: player, zone: z),
            ]),
          ),
        ],
      ),
    ),
  );
}

class _RegionBand extends StatelessWidget {
  const _RegionBand({required this.player, required this.zone});

  final Player player;
  final Zone zone;

  @override
  Widget build(BuildContext context) {
    final z = zone;
    final best = player.bestDepthOf(z.world);
    final known = best >= z.top || z == Zone.of(z.world).first;
    final species = Player.speciesOfZone(z);
    final got = species.where((s) => player.bestiary.containsKey(s.id)).length;
    final bosses = bossLadderOf(z.world).where((b) => Zone.at(b.minDepth - 1, z.world) == z).toList();
    final locked = z == Zone.fosse && player.levelOf(Upgrade.coque) == 0;
    final light = z == Zone.of(z.world).first;
    final text = light ? Sea.ink : Colors.white;
    final soft = light ? Sea.inkSoft : const Color(0xCCFFFFFF);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(z.color, Colors.white, light ? 0.45 : 0.08)!, Color.lerp(z.color, Colors.black, 0.15)!],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(known ? z.label : 'Région inconnue',
                style: TextStyle(color: text, fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          Text(z.bottomless ? '${z.top.round()} m et plus' : '${z.top.round()} à ${z.bottom.round()} m',
              style: TextStyle(color: soft, fontWeight: FontWeight.w800)),
        ]),
        if (known) ...[
          const SizedBox(height: 4),
          Text(z.hazardText, style: TextStyle(color: soft, fontSize: 13)),
          if (locked)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  player.ascensions > 0 ? 'Il faut la coque renforcée pour y entrer.' : 'Fermée pour l\'instant : la pression est trop forte.',
                  style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text('Espèces : $got/${species.length}',
                  style: TextStyle(color: text, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
            for (final b in bosses)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 50,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: player.bossesBeaten.contains(b.id) ? Sea.gold : const Color(0x66FFFFFF), width: 2),
                    ),
                    child: Center(
                      child: FishIcon(species: b, size: 40, silhouette: !player.bestiary.containsKey(b.id)),
                    ),
                  ),
                  if (player.bossesBeaten.contains(b.id))
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 11),
                      ),
                    ),
                  Positioned(
                    right: -4,
                    bottom: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(6)),
                      child: Text('${b.minDepth.round()} m',
                          style: const TextStyle(color: Sea.ink, fontSize: 9, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ]),
              ),
          ]),
        ],
        if (best >= z.top && (z.bottomless || best < z.bottom)) ...[
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.flag_rounded, color: Sea.gold, size: 18),
            const SizedBox(width: 4),
            Text('Ton record est ici : ${best.round()} m',
                style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 13)),
          ]),
        ],
      ]),
    );
  }
}

/// Historique : les dernières plongées, des plus récentes aux plus anciennes.
Future<void> showHistorySheet(BuildContext context, Player player) {
  String when(DateTime t) {
    final now = DateTime.now();
    final hm = '${t.hour}h${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return 'Aujourd\'hui, $hm';
    final y = now.subtract(const Duration(days: 1));
    if (t.year == y.year && t.month == y.month && t.day == y.day) return 'Hier, $hm';
    return '${t.day}/${t.month}, $hm';
  }

  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(14),
          children: [
            const Text('Historique', style: Sea.titleStyle),
            const SizedBox(height: 10),
            if (player.history.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Aucune plongée pour l\'instant.', textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft)),
              ),
            for (final h in player.history)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Sea.rowA,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Sea.rowABorder, width: 2),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(when(h.time), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                    const Spacer(),
                    if (h.depth > 0) ...[
                      const GameIcon('rank_depth', size: 18),
                      const SizedBox(width: 3),
                      Text('${h.depth.round()} m', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 12),
                    ],
                    if (h.gold > 0) ...[
                      const GameIcon('coin', size: 18),
                      const SizedBox(width: 3),
                      Text('+${_short(h.gold)}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    h.fish.isEmpty ? (h.note.isEmpty ? 'Rien cette fois' : h.note) : h.fish.join(', '),
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  if (h.fish.isNotEmpty && h.note.isNotEmpty)
                    Text(h.note, style: const TextStyle(color: Sea.coral, fontWeight: FontWeight.w700, fontSize: 13)),
                ]),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Choix du monde : la mer, puis la mer préhistorique (ascension 2). Les mondes 3 et 4 sont annoncés, verrouillés.
Future<void> showWorldsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  const blurbs = [
    'La mer du papy : du lagon à la fosse.',
    'On y est chassé : prédateurs en colère, cocons qui évoluent, carapaces à percer. Sa propre canne en os.',
    'Chaleur, geysers de magma et ruines d\'orichalque. Canne d\'obsidienne.',
    'Gravité variable, météores, éclipses et constellations. Canne stellaire.',
  ];
  const icons = ['sardine', 'ammonite', 'hippocampe_pyro', 'poisson_saturne'];
  const colors = [Color(0xFF1E8FB5), Color(0xFF2A9E8F), Color(0xFFB84A27), Color(0xFF3F3D9E)];
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(14),
          children: [
            const Text('Mondes', style: Sea.titleStyle),
            const SizedBox(height: 10),
            for (var w = 0; w < Player.worldNames.length; w++)
              Builder(builder: (_) {
                final open = player.worldUnlocked(w);
                final soon = w >= Player.playableWorlds;
                final chosen = player.world == w;
                final icon = icons[w];
                return GestureDetector(
                  onTap: open
                      ? () {
                          Feel.play(Sfx.clic);
                          player.setWorld(w);
                          Navigator.of(ctx).pop();
                        }
                      : null,
                  child: Opacity(
                    opacity: open ? 1 : 0.6,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [colors[w], Color.lerp(colors[w], Colors.black, 0.35)!]),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: chosen ? Sea.gold : Colors.white24, width: chosen ? 3 : 2),
                      ),
                      child: Row(children: [
                        SizedBox(
                          width: 56,
                          height: 44,
                          child: (open || w == 1)
                              ? FishIcon(species: speciesById(icon), size: 44)
                              : const Icon(Icons.lock_rounded, color: Colors.white70, size: 30),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(soon && !open ? '???' : Player.worldNames[w],
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                            const SizedBox(height: 2),
                            Text(
                                open
                                    ? blurbs[w]
                                    : soon
                                        ? 'Ascension ${Player.worldAscensions[w]} requise'
                                        : [
                                            if (player.ascensions < Player.worldAscensions[w])
                                              'Ascension ${Player.worldAscensions[w]} requise (${player.ascensions}/${Player.worldAscensions[w]})',
                                            if (player.level < Player.worldMinLevels[w])
                                              'Niv. ${Player.worldMinLevels[w]} requis (${player.level}/${Player.worldMinLevels[w]})',
                                          ].join(' / '),
                                style: const TextStyle(color: Color(0xDDFFFFFF), fontWeight: FontWeight.w600)),
                            if (open && player.ascensions >= 10 && w <= player.bathyscapheStage) ...[
                              const SizedBox(height: 6),
                              Builder(builder: (_) {
                                final abOpen = player.abyssUnlockedOf(w);
                                final oc = player.rodOverchargeOf(w);
                                final msg = abOpen
                                    ? 'Surcharge $oc/10'
                                    : 'Nécessite Bathyscaphe niveau ${w + 1}';
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: abOpen ? const Color(0x6611998D) : const Color(0x66000000),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: abOpen ? const Color(0xFF4ADE80) : Colors.white30,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!abOpen) ...[
                                        const Icon(Icons.lock_rounded, color: Color(0xFFFFD54F), size: 13),
                                        const SizedBox(width: 5),
                                      ],
                                      Flexible(
                                        child: Text(
                                          msg,
                                          style: TextStyle(
                                            color: abOpen ? const Color(0xFFA7F3D0) : const Color(0xFFFFECB3),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ]),
                        ),
                        if (chosen) const Icon(Icons.check_circle_rounded, color: Sea.gold, size: 28),
                        if (!open) const Icon(Icons.lock_rounded, color: Colors.white70),
                      ]),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    ),
  );
}
