import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/cards.dart';
import '../data/features.dart';
import '../data/fleet.dart';
import '../game/feel.dart';
import '../game/sprites.dart';
import '../state/player.dart';
import 'fx.dart' show drawPendingCards, CardFace, LivelyCard;
import 'sheets.dart' show showCardDetail;
import 'theme.dart';

/// Le quai : la flotte.
Future<void> showFleetSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => _Port(player: player, scroll: scroll),
    ),
  );
}

class _Port extends StatefulWidget {
  const _Port({required this.player, required this.scroll});

  final Player player;
  final ScrollController scroll;

  @override
  State<_Port> createState() => _PortState();
}

class _PortState extends State<_Port> {
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return ListenableBuilder(
      listenable: p,
      builder: (ctx, _) => ListView(
        controller: widget.scroll,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        children: [
          Text(tr('Le quai', 'The quay'), style: Sea.titleStyle, textAlign: TextAlign.center),
          if (p.fleet.isNotEmpty) ...[
            const SizedBox(height: 10),
            Builder(builder: (_) {
              final ready = p.fleet.values.any((b) => !b.away() && b.excursion == null && p.boatWork(b) * p.boatFishPerHour(b) >= 1);
              return RopeButton(
                label: tr('Tout récolter', 'Collect all'),
                icon: 'port',
                height: 54,
                color: ready ? Sea.coral : const Color(0xFFB9CDD0),
                shadow: ready ? Sea.coralShadow : const Color(0xFF93ABAF),
                onTap: ready
                    ? () {
                        final haul = p.collectFleet();
                        Feel.play(Sfx.pieces);
                        Feel.medium();
                        if (!haul.isEmpty) flyHaul(ctx, haul, p);
                      }
                    : null,
              );
            }),
          ],
          const SizedBox(height: 12),
          for (final t in BoatType.values) _BoatCard(player: p, type: t),
        ],
      ),
    );
  }
}

/// « Le récif » devient « au récif », « Les abysses » devient « aux abysses ».
String _au(String label) => Lang.en
    ? label.replaceFirst('The ', 'the ')
    : label.startsWith('Les ')
    ? 'aux ${label.substring(4)}'
    : label.startsWith('Le ')
        ? 'au ${label.substring(3)}'
        : 'à ${label.toLowerCase()}';

String durationText(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h > 0) return '$h h ${m.toString().padLeft(2, '0')}';
  if (d.inMinutes > 0) return '$m min';
  return '${d.inSeconds} s';
}

class _BoatCard extends StatelessWidget {
  const _BoatCard({required this.player, required this.type});

  final Player player;
  final BoatType type;

  @override
  Widget build(BuildContext context) {
    final owned = player.fleet[type];
    final unlocked = player.boatUnlocked(type);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Sea.cream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: owned != null && player.boatFill(owned) >= 1 ? Sea.coral : Sea.border, width: 3),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Le bateau sur l'eau ; pas encore à toi, il attend dans la brume.
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
          child: SizedBox(
            height: 112,
            child: CustomPaint(
              painter: _QuayPainter(misty: owned == null),
              foregroundPainter: _QuayPainter(misty: owned == null, front: true),
              child: Row(children: [
                const SizedBox(width: 12),
                Opacity(opacity: unlocked ? 1 : 0.35, child: BoatPicture(type: type, width: 132)),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12, bottom: 26),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(type.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19)),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                            owned != null ? owned.zone.label : tr('Jusqu\'${_au(type.maxZone.label)}', 'Down to ${_au(type.maxZone.label)}'),
                            style: const TextStyle(color: Color(0xFF14687A), fontSize: 14, fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!unlocked)
          _Pill(text: type.unlockText, icon: Icons.lock_rounded, color: Sea.inkSoft)
        else if (owned == null)
          _BuyButton(
            label: tr('Acheter', 'Buy'),
            cost: type.price,
            enabled: player.canBuyBoat(type),
            onTap: () {
              Feel.play(Sfx.pieces);
              Feel.medium();
              player.buyBoat(type);
            },
          )
        else
          _OwnedBoat(player: player, boat: owned),
          ]),
        ),
      ]),
    );
  }
}

/// Décor d'une carte de bateau : le ciel, puis l'eau. [front] : la vague qui passe devant la coque.
class _QuayPainter extends CustomPainter {
  const _QuayPainter({required this.misty, this.front = false});
  final bool misty, front;

  @override
  void paint(Canvas canvas, Size s) {
    final sea = misty ? const Color(0xFFA9C9CE) : const Color(0xFF2FB3C4);
    Path wave(double y, double shift) {
      final p = Path()..moveTo(0, s.height)..lineTo(0, y);
      for (var x = 0.0; x <= s.width + 4; x += 4) {
        p.lineTo(x, y + 3 * sin(x / 17 + shift));
      }
      return p
        ..lineTo(s.width, s.height)
        ..close();
    }

    if (front) {
      canvas.drawPath(wave(s.height * 0.8, 2), Paint()..color = sea);
      canvas.drawPath(wave(s.height * 0.9, 0), Paint()..color = Color.lerp(sea, const Color(0xFF0B6C82), 0.3)!);
      return;
    }
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: misty ? const [Color(0xFFE6EFF0), Color(0xFFD3E2E4)] : const [Color(0xFFBDEBF5), Color(0xFFFFF1D6)],
          ).createShader(Offset.zero & s));
    canvas.drawPath(wave(s.height * 0.72, 0.8), Paint()..color = Color.lerp(sea, Colors.white, 0.35)!);
  }

  @override
  bool shouldRepaint(_QuayPainter old) => old.misty != misty || old.front != front;
}

class _OwnedBoat extends StatelessWidget {
  const _OwnedBoat({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  @override
  Widget build(BuildContext context) {
    final b = boat;
    if (b.excursion != null) return _ExcursionState(player: player, boat: b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _HoldBar(player: player, boat: b),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: _BoatAction(
            icon: Icons.upgrade_rounded,
            label: tr('Améliorer', 'Upgrade'),
            color: Sea.teal,
            onTap: () => _boatSheet(context, player, b, tr('Améliorer', 'Upgrade'), (ctx) => [
                  for (final u in BoatUpgrade.values) _UpgradeBox(player: player, boat: b, upgrade: u),
                ]),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BoatAction(
            icon: Icons.tune_rounded,
            label: tr('Gérer', 'Manage'),
            color: Sea.title,
            onTap: () => _boatSheet(context, player, b, tr('Gérer', 'Manage'), (ctx) => [
                  Text(tr('Zone de pêche', 'Fishing area'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  _ZoneChips(player: player, boat: b),
                  const SizedBox(height: 12),
                  Text(tr('Marin', 'Sailor'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  _SailorRow(player: player, boat: b),
                  const SizedBox(height: 12),
                  _HoldBar(player: player, boat: b, withButton: true),
                ]),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BoatAction(
            icon: Icons.explore_rounded,
            label: tr('Excursion', 'Expedition'),
            color: Sea.coral,
            onTap: () => showExcursions(context, player, b),
          ),
        ),
      ]),
    ]);
  }
}

/// Choisir l'excursion d'un bateau.
Future<void> showExcursions(BuildContext context, Player player, Boat b) =>
    _boatSheet(context, player, b, tr('Excursions', 'Expeditions'), (ctx) => [
          for (final e in Excursion.values)
            _ExcursionCard(
              player: player,
              boat: b,
              excursion: e,
              onGo: () {
                Feel.play(Sfx.plouf);
                final haul = player.collectBoat(b, save: false);
                player.startExcursion(b, e);
                Navigator.of(ctx).pop();
                if (!haul.isEmpty) flyHaul(context, haul, player);
              },
            ),
        ], wallet: false);

/// Grand menu d'un bateau (Améliorer, Gérer, Excursion), comme les autres menus, mis à jour en direct.
Future<void> _boatSheet(BuildContext context, Player player, Boat boat, String title, List<Widget> Function(BuildContext) body, {bool wallet = true}) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    wallet: wallet,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) => SafeArea(
        child: SingleChildScrollView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('$title : ${boat.type.label.toLowerCase()}', style: Sea.titleStyle),
                ),
              ),
              // Croix pour fermer.
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Sea.coral),
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
            ]),
            const SizedBox(height: 12),
            ...body(ctx),
          ]),
        ),
      ),
    ),
    ),
  );
}

class _BoatAction extends StatelessWidget {
  const _BoatAction({required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: color,
          padding: const EdgeInsets.fromLTRB(6, 7, 6, 10),
        ),
        onPressed: onTap,
        // Icône au-dessus du mot : le texte garde toute la largeur.
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 24),
          const SizedBox(height: 2),
          SizedBox(height: 20, child: FittedBox(fit: BoxFit.scaleDown, child: Text(label))),
        ]),
      );
}

/// Les régions où le bateau peut pêcher.
class _ZoneChips extends StatelessWidget {
  const _ZoneChips({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final z in player.boatZones(boat.type))
          GestureDetector(
            onTap: z == boat.zone
                ? null
                : () {
                    Feel.play(Sfx.clic);
                    final haul = player.sendBoat(boat, z);
                    if (haul != null && !haul.isEmpty) flyHaul(context, haul, player);
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: z == boat.zone ? Sea.teal : Sea.rowA,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: z == boat.zone ? Sea.tealShadow : Sea.border, width: 1.5),
              ),
              child: Text(z.label,
                  style: TextStyle(color: z == boat.zone ? Colors.white : Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          ),
      ]);
}

/// Remplissage de la cale ; avec [withButton], le bouton Récolter.
class _HoldBar extends StatelessWidget {
  const _HoldBar({required this.player, required this.boat, this.withButton = false});

  final Player player;
  final Boat boat;
  final bool withButton;

  @override
  Widget build(BuildContext context) {
    final b = boat;
    final fill = player.boatFill(b);
    final hours = player.boatHours(b);
    final left = Duration(seconds: ((player.boatHoldHours(b) - hours) * 3600).round());
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProgressLine(value: fill, color: fill >= 1 ? Sea.coral : Sea.teal, height: 14),
          const SizedBox(height: 3),
          Text(
            fill >= 1 ? tr('Cale pleine !', 'Hold full!') : tr('Cale ${(fill * 100).floor()} %, pleine dans ${durationText(left)}', 'Hold ${(fill * 100).floor()}%, full in ${durationText(left)}'),
            style: TextStyle(color: fill >= 1 ? Sea.coral : Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ]),
      ),
      if (withButton) ...[
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Sea.coral),
          onPressed: player.boatWork(b) * player.boatFishPerHour(b) < 1
              ? null
              : () {
                  final haul = player.collectBoat(b);
                  Feel.play(Sfx.pieces);
                  Feel.medium();
                  flyHaul(context, haul, player);
                },
          child: Text(tr('Récolter', 'Collect')),
        ),
      ],
    ]);
  }
}

/// Le marin embarqué sur ce bateau.
class _SailorRow extends StatelessWidget {
  const _SailorRow({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  @override
  Widget build(BuildContext context) {
    final card = boat.sailor == null ? null : cardById(boat.sailor!);
    final free = player.freeSailors(boat);
    if (player.ownedSailors.isEmpty) {
      return Text(tr('Aucun marin pour l\'instant.', 'No sailor yet.'),
          style: TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700));
    }
    return GestureDetector(
      onTap: () => _pick(context, free),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
        decoration: BoxDecoration(
          color: card == null ? Sea.rowA : card.rarity.color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: card == null
                ? Sea.border
                : (card.rarity == CardRarity.legendaire ? const Color(0xFFF5C518) : card.rarity.color),
            width: 2.5,
          ),
        ),
        child: Row(children: [
          Icon(
            Icons.sailing_rounded,
            color: card == null
                ? Sea.title
                : (card.rarity == CardRarity.legendaire ? const Color(0xFFB8860B) : card.rarity.color),
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              card == null ? tr('Aucun marin à bord', 'No sailor aboard') : tr('${card.name}, niveau ${player.cardLevel(card.id)}', '${card.name}, level ${player.cardLevel(card.id)}'),
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          Text(tr('Changer', 'Change'), style: TextStyle(color: Sea.coral, fontWeight: FontWeight.w900, fontSize: 13)),
        ]),
      ),
    );
  }

  /// Choix du marin : les cartes comme dans l'écran Cartes. Le marin actuel en haut, pour voir son bonus ;
  /// on touche une carte pour la voir en grand, puis « Embarquer ».
  Future<void> _pick(BuildContext context, List<String> free) async {
    Feel.play(Sfx.clic);
    await showWoodSheet(
      context: context,
      wallet: false,
      isScrollControlled: true,
      builder: (ctx) => TallSheet(
        builder: (ctx, scroll) => ListenableBuilder(
          listenable: player,
          builder: (ctx, _) {
            final current = boat.sailor == null ? null : cardById(boat.sailor!);
            final others = player.freeSailors(boat).where((id) => id != boat.sailor).toList()
              ..sort((a, b) => cardById(b)!.rarity.index - cardById(a)!.rarity.index);
            final width = MediaQuery.sizeOf(ctx).width;
            Widget card(CardDef c, double w, int seed) => LivelyCard(
                  rarity: c.rarity,
                  seed: seed,
                  child: CardFace(card: c, width: w, level: player.cardLevel(c.id), equipped: boat.sailor == c.id),
                );
            return CustomScrollView(controller: scroll, slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                sliver: SliverToBoxAdapter(
                  child: Row(children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(tr('Marin : ${boat.type.label.toLowerCase()}', 'Sailor: ${boat.type.label.toLowerCase()}'), style: Sea.titleStyle),
                      ),
                    ),
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: Sea.coral),
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(children: [
                    Text(tr('Marin actuel', 'Current sailor'), style: TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w900, fontSize: 18)),
                    const SizedBox(height: 10),
                    if (current != null) ...[
                      GestureDetector(
                        onTap: () => showCardDetail(ctx, player, current),
                        child: card(current, min(width * 0.5, 210), 0),
                      ),
                      const SizedBox(height: 10),
                      RopeButton(
                        label: tr('Débarquer', 'Send ashore'),
                        width: 220,
                        height: 52,
                        color: const Color(0xFF7D9BA3),
                        shadow: const Color(0xFF5E7A82),
                        onTap: () {
                          Feel.select();
                          player.setSailor(boat, null);
                        },
                      ),
                    ] else
                      Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(tr('Aucun marin à bord.', 'No sailor aboard.'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(others.isEmpty ? tr('Aucun autre marin libre', 'No other free sailor') : tr('Marins libres', 'Free sailors'),
                      style: const TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w900, fontSize: 18)),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 20, crossAxisSpacing: 18, childAspectRatio: 1 / 1.5),
                  delegate: SliverChildBuilderDelegate(
                    childCount: others.length,
                    (ctx, i) {
                      final c = cardById(others[i])!;
                      return LayoutBuilder(
                        builder: (ctx, box) => GestureDetector(
                          onTap: () => showCardDetail(ctx, player, c, selectLabel: tr('Embarquer', 'Take aboard'), onSelect: () {
                            player.setSailor(boat, c.id);
                            Feel.medium();
                          }),
                          child: card(c, box.maxWidth, i + 1),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _ExcursionState extends StatelessWidget {
  const _ExcursionState({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  @override
  Widget build(BuildContext context) {
    final e = boat.excursion!;
    if (boat.away()) {
      return Row(children: [
        const Icon(Icons.sailing_rounded, color: Sea.title, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Text(tr('${e.label} en cours : retour dans ${durationText(boat.excursionLeft())}', '${e.label} in progress: back in ${durationText(boat.excursionLeft())}'),
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
        ),
      ]);
    }
    return Row(children: [
      const GameIcon('chest', size: 34),
      const SizedBox(width: 8),
      Expanded(
        child: Text(tr('Le bateau est rentré de son excursion !', 'The boat is back from its expedition!'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: Sea.coral),
        onPressed: () async {
          final loot = player.claimExcursion(boat);
          if (loot == null) return;
          Feel.play(Sfx.coffre);
          Feel.heavy();
          await showExcursionLoot(context, loot);
          if (context.mounted && (!player.deferCardDraws || player.nextPickIsStarter)) await drawPendingCards(context, player, Random());
        },
        child: Text(tr('Ouvrir', 'Open')),
      ),
    ]);
  }
}

class _UpgradeBox extends StatelessWidget {
  const _UpgradeBox({required this.player, required this.boat, required this.upgrade});

  final Player player;
  final Boat boat;
  final BoatUpgrade upgrade;

  IconData get _icon => switch (upgrade) {
        BoatUpgrade.filet => Icons.set_meal_rounded,
        BoatUpgrade.cale => Icons.inventory_2_rounded,
        BoatUpgrade.sonar => Icons.radar_rounded,
        BoatUpgrade.radio => Icons.cell_tower_rounded,
        BoatUpgrade.moteur => Icons.speed_rounded,
        BoatUpgrade.treuil => Icons.precision_manufacturing_rounded,
        BoatUpgrade.vivier => Icons.water_rounded,
        BoatUpgrade.nacre => Icons.diamond_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final lv = boat.level(upgrade);
    final maxed = lv >= BoatUpgrade.maxLevel;
    final can = player.canUpgradeBoat(boat, upgrade);
    final (now, next) = _effect(lv);
    const valueStyle = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 16);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Sea.cream,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: can ? Sea.teal : Sea.border, width: 2.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Titre : icône, nom, niveau.
        Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: Sea.teal, borderRadius: BorderRadius.circular(14)),
            child: Icon(_icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(upgrade.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19)),
              Text(upgrade.description, style: const TextStyle(color: Sea.inkSoft, fontSize: 14)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(tr('Niv. $lv/${BoatUpgrade.maxLevel}', 'Lv. $lv/${BoatUpgrade.maxLevel}'),
              style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
        const SizedBox(height: 10),
        // Niveaux : une case par niveau.
        Row(children: [
          for (var i = 0; i < BoatUpgrade.maxLevel; i++)
            Expanded(
              child: Container(
                height: 8,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: i < lv ? Sea.teal : Sea.barBack,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        // Avant / après, comme pour la canne.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(12)),
          child: maxed
              ? Text(now, textAlign: TextAlign.center, style: valueStyle.copyWith(color: Sea.teal))
              : Row(children: [
                  Expanded(child: Text(now, textAlign: TextAlign.center, style: valueStyle)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward_rounded, color: Sea.teal, size: 24),
                  ),
                  Expanded(
                    child: Text(next,
                        textAlign: TextAlign.center, style: valueStyle.copyWith(color: Sea.teal, fontWeight: FontWeight.w900)),
                  ),
                ]),
        ),
        const SizedBox(height: 8),
        // Bonus en plongée : chaque niveau, sur toute la flotte, aide aussi le joueur.
        _diveBonus(maxed),
        const SizedBox(height: 12),
        if (maxed)
          Center(child: Text(tr('Niveau maximum', 'Max level'), style: TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 16)))
        else
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Sea.teal,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: can
                  ? () {
                      Feel.play(Sfx.pieces);
                      Feel.medium();
                      player.upgradeBoat(boat, upgrade);
                    }
                  : null,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(tr('Améliorer', 'Upgrade'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(width: 12),
                Text(shortNumber(player.boatUpgradeCost(boat, upgrade)), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(width: 4),
                const GameIcon('coin', size: 20),
                if (player.boatUpgradePearls(boat, upgrade) > 0) ...[
                  const SizedBox(width: 10),
                  Text('+ ${player.boatUpgradePearls(boat, upgrade)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(width: 4),
                  const GameIcon('pearl', size: 20),
                ],
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _diveBonus(bool maxed) {
    final total = player.fleetLevel(upgrade);
    const base = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 14);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Sea.rowB, borderRadius: BorderRadius.circular(12)),
      child: Column(children: [
        Text(tr('En plongée (toute la flotte)', 'When diving (whole fleet)'), style: TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 13)),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(style: base, children: [
            TextSpan(text: BoatUpgrade.diveEffect(upgrade, total)),
            if (!maxed) ...[
              const TextSpan(text: ' >> '),
              TextSpan(
                  text: BoatUpgrade.diveEffect(upgrade, total + 1),
                  style: const TextStyle(color: Sea.teal, fontWeight: FontWeight.w900)),
            ],
          ]),
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }

  /// Effet au niveau actuel et au suivant (mêmes formules que Player.boatFishPerHour, boatLoad et le sonar).
  (String, String) _effect(int lv) {
    switch (upgrade) {
      case BoatUpgrade.filet:
        final now = player.boatFishPerHour(boat) * player.boatLoad(boat);
        final next = now * (1 + 0.4 * (lv + 1)) / (1 + 0.4 * lv);
        return _hold(now, next);
      case BoatUpgrade.cale:
        final now = player.boatFishPerHour(boat) * player.boatLoad(boat);
        return _hold(now, now * boat.type.loadAt(lv + 1) / boat.type.loadAt(lv));
      case BoatUpgrade.sonar:
        final extra = boat.type == BoatType.sousMarin ? 0.5 : 0.0;
        String f(double x) => tr('Rares ×${x.toStringAsFixed(2).dec}', 'Rares ×${x.toStringAsFixed(2)}');
        return (f(1 + 0.5 * lv + extra), f(1 + 0.5 * (lv + 1) + extra));
      case BoatUpgrade.radio:
      case BoatUpgrade.moteur:
      case BoatUpgrade.treuil:
      case BoatUpgrade.vivier:
      case BoatUpgrade.nacre:
        return (upgrade.effectAt(boat.type, lv), upgrade.effectAt(boat.type, lv + 1));
    }
  }

  /// Une cale pleine, en poissons.
  static (String, String) _hold(double now, double next) =>
      (tr('${shortNumber(now.round())} poissons', '${shortNumber(now.round())} fish'), tr('${shortNumber(next.round())} poissons', '${shortNumber(next.round())} fish'));
}

class _BuyButton extends StatelessWidget {
  const _BuyButton({required this.label, required this.cost, required this.enabled, required this.onTap});

  final String label;
  final int cost;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(vertical: 12)),
      onPressed: enabled ? onTap : null,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$label  ${shortNumber(cost)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(width: 6),
        const GameIcon('coin', size: 20),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.icon, required this.color});

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: Sea.rowABorder, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w900)),
        ]),
      );
}

/// Fait voler l'or, les écailles et l'XP de la pêche vers les compteurs.
void flyHaul(BuildContext context, IdleHaul haul, Player player) {
  final box = context.findRenderObject() as RenderBox?;
  final from = box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
  final gains = {
    'coin': haul.gold.round(),
    'scale': (haul.scales * player.ascensionScaleMult).round(),
  };
  Wallet.hold(gains);
  Wallet.fly(context, from, gains);
}

/// Butin d'une excursion.
Future<void> showExcursionLoot(BuildContext context, ExcursionLoot loot) {
  return showWoodSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(loot.doubled ? tr('Butin d\'excursion ×2 !', 'Expedition loot ×2!') : tr('Butin d\'excursion', 'Expedition loot'), style: Sea.titleStyle),
          const SizedBox(height: 14),
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
            if (loot.gold > 0) _LootChip(icon: 'coin', text: '+${shortNumber(loot.gold)}'),
            _LootChip(icon: 'scale', text: '+${shortNumber(loot.scales)}'),
            _LootChip(icon: 'pearl', text: '+${shortNumber(loot.pearls)}'),
            if (loot.blackNacre > 0) _LootChip(icon: 'black_nacre', text: '+${shortNumber(loot.blackNacre)}'),
          ]),
          if (loot.card != null) ...[
            const SizedBox(height: 10),
            _LootChip(icon: 'card', text: tr('Une carte ${loot.card!.label.toLowerCase()} ou mieux !', 'A ${loot.card!.label.toLowerCase()} or better card!')),
          ] else ...[
            const SizedBox(height: 10),
            Text(tr('Pas de carte cette fois.', 'No card this time.'), style: TextStyle(color: Sea.inkSoft)),
          ],
          const SizedBox(height: 16),
          RopeButton(label: tr('Super !', 'Great!'), width: 200, onTap: () => Navigator.of(ctx).pop()),
        ]),
      ),
    ),
  );
}

class _LootChip extends StatelessWidget {
  const _LootChip({required this.icon, required this.text});

  final String icon, text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        decoration: BoxDecoration(
          color: Sea.cream,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Sea.border, width: 2),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GameIcon(icon, size: 26),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
        ]),
      );
}

/// Dessin d'un bateau de la flotte (provisoire : le visuel définitif viendra plus tard).
class BoatPicture extends StatelessWidget {
  const BoatPicture({super.key, required this.type, this.width = 96});

  final BoatType type;
  final double width;

  @override
  Widget build(BuildContext context) {
    final h = width * 0.64;
    final own = Sprites.boats[type.name];
    if (own != null) {
      return SizedBox(width: width, height: h, child: RawImage(image: own, fit: BoxFit.contain, filterQuality: FilterQuality.medium));
    }
    switch (type) {
      case BoatType.chalutier:
        return Image.asset('assets/sprites/boat.png', width: width, height: h, fit: BoxFit.contain);
      case BoatType.palangrier:
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            0.35, 0.2, 0.45, 0, 0, //
            0.2, 0.55, 0.25, 0, 0,
            0.6, 0.3, 0.3, 0, 10,
            0, 0, 0, 1, 0,
          ]),
          child: Image.asset('assets/sprites/boat.png', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.barque:
      case BoatType.sousMarin:
      case BoatType.bathyscapheMere:
        return CustomPaint(size: Size(width, h), painter: _BoatPainter(type));
      case BoatType.briseGlace:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x6680DEEA), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.png', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.galionAbysses:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x66FF8A65), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.png', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.vaisseauAstral:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x66B388FF), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.png', width: width, height: h, fit: BoxFit.contain),
        );
    }
  }
}

class _BoatPainter extends CustomPainter {
  _BoatPainter(this.type);

  final BoatType type;

  @override
  void paint(Canvas canvas, Size s) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width * 0.025
      ..strokeJoin = StrokeJoin.round
      ..color = Sea.ink;
    if (type == BoatType.barque) {
      // Barque en bois : coque arrondie, deux rames.
      final hull = Path()
        ..moveTo(s.width * 0.08, s.height * 0.45)
        ..lineTo(s.width * 0.92, s.height * 0.42)
        ..quadraticBezierTo(s.width * 0.85, s.height * 0.85, s.width * 0.5, s.height * 0.86)
        ..quadraticBezierTo(s.width * 0.2, s.height * 0.86, s.width * 0.08, s.height * 0.45)
        ..close();
      canvas.drawPath(hull, Paint()..color = const Color(0xFFB9783F));
      canvas.drawRect(Rect.fromLTWH(s.width * 0.1, s.height * 0.44, s.width * 0.8, s.height * 0.07), Paint()..color = const Color(0xFF8A5229));
      for (final y in [0.6, 0.72]) {
        canvas.drawLine(Offset(s.width * 0.16, s.height * y), Offset(s.width * 0.86, s.height * (y - 0.02)),
            Paint()
              ..color = const Color(0x55603515)
              ..strokeWidth = s.width * 0.012);
      }
      canvas.drawPath(hull, ink);
      final oar = Paint()
        ..color = const Color(0xFFDDB27A)
        ..strokeWidth = s.width * 0.03
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(s.width * 0.3, s.height * 0.3), Offset(s.width * 0.12, s.height * 0.95), oar);
      canvas.drawLine(Offset(s.width * 0.62, s.height * 0.28), Offset(s.width * 0.82, s.height * 0.95), oar);
    } else {
      // Sous-marin jaune : coque en gélule, kiosque, hublots, périscope.
      final body = RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.06, s.height * 0.4, s.width * 0.84, s.height * 0.45), Radius.circular(s.height * 0.23));
      final tower = RRect.fromRectAndRadius(Rect.fromLTWH(s.width * 0.38, s.height * 0.2, s.width * 0.24, s.height * 0.25), Radius.circular(s.width * 0.04));
      final yellow = Paint()..color = const Color(0xFFFFC93C);
      canvas.drawLine(Offset(s.width * 0.55, s.height * 0.22), Offset(s.width * 0.55, s.height * 0.04), ink);
      canvas.drawLine(Offset(s.width * 0.55, s.height * 0.05), Offset(s.width * 0.63, s.height * 0.05), ink);
      canvas.drawRRect(tower, yellow);
      canvas.drawRRect(tower, ink);
      canvas.drawRRect(body, yellow);
      canvas.drawRRect(body, ink);
      for (final x in [0.3, 0.5, 0.7]) {
        final c = Offset(s.width * x, s.height * 0.6);
        canvas.drawCircle(c, s.height * 0.09, Paint()..color = const Color(0xFF8BE9FD));
        canvas.drawCircle(c, s.height * 0.09, ink);
      }
      // Hélice.
      final prop = Path()
        ..moveTo(s.width * 0.9, s.height * 0.62)
        ..lineTo(s.width * 0.98, s.height * 0.46)
        ..lineTo(s.width * 0.98, s.height * 0.78)
        ..close();
      canvas.drawPath(prop, Paint()..color = const Color(0xFFE0A21C));
      canvas.drawPath(prop, ink);
    }
  }

  @override
  bool shouldRepaint(_BoatPainter old) => old.type != type;
}


/// Durée lisible : « 3 h », « 3 h 36 ».
String _hoursText(double h) {
  final m = (h * 60).round();
  if (m < 60) return '$m min';
  return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
}

/// Une excursion en grand : durée, butin prévu, chance de carte et raretés, bouton Partir.
class _ExcursionCard extends StatelessWidget {
  const _ExcursionCard({required this.player, required this.boat, required this.excursion, required this.onGo});

  final Player player;
  final Boat boat;
  final Excursion excursion;
  final VoidCallback onGo;

  static const _rarities = [CardRarity.commune, CardRarity.peuCommune, CardRarity.rare, CardRarity.epique, CardRarity.legendaire];

  @override
  Widget build(BuildContext context) {
    final loot = player.excursionPreview(boat, excursion);
    final chance = player.excursionCardChanceOf(boat, excursion);
    final split = player.excursionRarity(boat);
    final cards = player.unlocked(Feature.cartes);
    Widget chip(String icon, int n) => Row(mainAxisSize: MainAxisSize.min, children: [
          GameIcon(icon, size: 24),
          const SizedBox(width: 4),
          Text(shortNumber(n), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
        ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Sea.rowB,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Sea.rowBBorder, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(excursion.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.schedule_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 4),
              Text(_hoursText(player.excursionHours(boat, excursion)),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 6, children: [
          if (loot.gold > 0) chip('coin', loot.gold),
          if (loot.scales > 0) chip('scale', loot.scales),
          if (loot.pearls > 0) chip('pearl', loot.pearls),
          if (loot.blackNacre > 0) chip('black_nacre', loot.blackNacre),
        ]),
        if (cards) ...[
          const SizedBox(height: 10),
          Text(
            chance <= 0 ? tr('Pas de carte sur une excursion si courte.', 'No card on such a short expedition.') : tr('Carte : ${CardDef.fmt((chance * 1000).round() / 10)} % de chance', 'Card: ${CardDef.fmt((chance * 1000).round() / 10)}% chance'),
            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14),
          ),
          if (chance > 0) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(children: [
                  for (var i = 0; i < 5; i++)
                    if (split[i] > 0) Expanded(flex: (split[i] * 10).round().clamp(1, 1000), child: Container(color: _rarities[i].color)),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            // Une petite carte de couleur par rareté, et sa chance : tout tient sur une ligne.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(children: [
                for (var i = 0; i < 5; i++)
                  if (split[i] > 0) ...[
                    CardLogo(_rarities[i].color, size: 20),
                    const SizedBox(width: 4),
                    Text('${CardDef.fmt((split[i] * 10).round() / 10)}$pct',
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                    const SizedBox(width: 12),
                  ],
              ]),
            ),
          ],
        ],
        const SizedBox(height: 12),
        RopeButton(label: tr('Partir', 'Set off'), onTap: onGo, height: 54, fontSize: 19),
      ]),
    );
  }
}
