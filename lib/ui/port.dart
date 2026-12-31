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
import 'portrait.dart';
import 'anims.dart';
import 'buy_fx.dart';
import 'arrivals.dart';
import 'road.dart' show showChestOpening;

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
      builder: (ctx, _) => Column(children: [
        Expanded(
          child: ListView(
            controller: widget.scroll,
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
            children: [
              Text(tr('Le quai', 'The quay'), style: Sea.titleStyle, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              for (final t in BoatType.values) _BoatCard(key: ValueKey(t), player: p, type: t),
            ],
          ),
        ),
        if (p.fleet.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Builder(builder: (_) {
              final ready = p.fleet.values.any((b) => b.excursion == null && p.boatReady(b));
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
          ),
      ]),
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
  const _BoatCard({super.key, required this.player, required this.type});

  final Player player;
  final BoatType type;

  @override
  Widget build(BuildContext context) {
    final owned = player.fleet[type];
    final unlocked = player.boatUnlocked(type);
    return BoatArrival(owned: owned != null, builder: (context, t) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Sea.cream,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t > .9 ? Sea.gold : (owned != null && player.boatFill(owned) >= 1 ? Sea.coral : Sea.border), width: 3),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _scene(context, t),
        Padding(
          padding: const EdgeInsets.all(12),
          child: owned != null
              ? _OwnedBoat(player: player, boat: owned)
              : !unlocked
                  ? _Pill(text: type.unlockText, icon: Icons.lock_rounded, color: Sea.inkSoft)
                  : _BuyButton(
                      label: tr('Acheter', 'Buy'),
                      cost: player.boatCost(type),
                      enabled: player.canBuyBoat(type),
                      onTap: () {
                        Feel.play(Sfx.pieces);
                        Feel.medium();
                        player.buyBoat(type);
                      },
                    ),
        ),
      ]),
    ));
  }

  /// Le bateau sur l'eau ; pas encore à toi, il attend dans la brume. À toi, le toucher vide sa cale.
  Widget _scene(BuildContext context, double t) {
    final owned = player.fleet[type];
    final unlocked = player.boatUnlocked(type);
    final misty = owned == null || t >= 0 && t < .35;
    final full = owned != null && player.boatFill(owned) >= 1;
    Widget line(String text, TextStyle style) => SizedBox(
          width: 170,
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(text, style: style)),
        );
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
      child: SizedBox(
        height: 136,
        child: Builder(
          builder: (scene) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: owned == null || !player.boatReady(owned)
                ? null
                : () => _collect(scene, player, owned),
            child: Stack(fit: StackFit.expand, children: [
              CustomPaint(
                painter: _QuayPainter(misty: misty),
                foregroundPainter: _QuayPainter(misty: misty, front: true),
                child: CustomPaint(
                  foregroundPainter: ArrivalPainter(t),
                  child: Stack(children: [
                    Positioned(
                      left: 14,
                      top: 10,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        line(type.label, const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19)),
                        line(owned != null ? player.boatZone(owned).label : tr('Jusqu\'${_au(type.maxZone.label)}', 'Down to ${_au(type.maxZone.label)}'),
                            const TextStyle(color: Color(0xFF14687A), fontSize: 13, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    Positioned(
                      right: 16,
                      bottom: 14,
                      child: Opacity(opacity: unlocked ? 1 : 0.35, child: boatSlide(t, BoatPicture(type: type, width: 170))),
                    ),
                  ]),
                ),
              ),
              // Cale pleine : une pièce à toucher, par-dessus les vagues.
              if (full && t < 0)
                Positioned(
                  right: 12,
                  top: 8,
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Sea.coral,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x55000000), offset: Offset(0, 4))],
                    ),
                    child: const Center(child: GameIcon('coin', size: 38)),
                  ),
                ),
            ]),
          ),
        ),
      ),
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

/// Vide la cale d'un bateau : l'or et les écailles s'envolent depuis [context].
void _collect(BuildContext context, Player player, Boat boat) {
  final haul = player.collectBoat(boat);
  Feel.play(Sfx.pieces);
  Feel.medium();
  if (!haul.isEmpty) flyHaul(context, haul, player);
}

/// La cale, puis le marin, « Améliorer » et « Excursion ». Les places sont fixes : tout reste aligné d'une carte à l'autre.
class _OwnedBoat extends StatelessWidget {
  const _OwnedBoat({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  static const _sailor = 66.0;

  @override
  Widget build(BuildContext context) {
    final b = boat;
    final away = b.excursion != null && b.away();
    final back = b.excursion != null && !away;
    final maxed = BoatUpgrade.values.every((u) => b.level(u) >= BoatUpgrade.maxLevel);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // La toucher récolte aussi, comme le bateau.
      Builder(
        builder: (bar) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: player.boatReady(b) ? () => _collect(bar, player, b) : null,
          child: _HoldBar(player: player, boat: b),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: _sailor,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Le marin du bateau : on le touche pour le changer (pas pendant une excursion).
          SizedBox(
            width: _sailor,
            child: GestureDetector(
              onTap: b.excursion != null ? null : () => _pickSailor(context, player, b),
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: Portrait.heightFor(_sailor),
                child: Portrait(face: b.sailor, size: _sailor, off: b.excursion != null),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _BoatAction(
              icon: Icons.upgrade_rounded,
              label: tr('Améliorer', 'Upgrade'),
              color: Sea.teal,
              onTap: maxed
                  ? null
                  : () => _boatSheet(context, player, b, tr('Améliorer', 'Upgrade'), (ctx) => [
                    for (final u in BoatUpgrade.values)
                      BuyFx(
                        key: ValueKey((b.type, u)),
                        level: b.level(u),
                        stampAt: BoatUpgrade.maxLevel,
                        stamp: 'MAX',
                        soft: true,
                        sound: false,
                        child: _UpgradeBox(player: player, boat: b, upgrade: u),
                      ),
                  ]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: back
                ? _BoatAction(
                    icon: Icons.redeem_rounded,
                    label: tr('Ouvrir', 'Open'),
                    color: Sea.coral,
                    onTap: () => _openExcursion(context, player, b),
                  )
                : _BoatAction(
                    icon: Icons.explore_rounded,
                    label: tr('Excursion', 'Expedition'),
                    color: Sea.coral,
                    onTap: away ? null : () => showExcursions(context, player, b),
                  ),
          ),
        ]),
      ),
    ]);
  }
}

Future<void> _openExcursion(BuildContext context, Player player, Boat boat) async {
  final loot = player.claimExcursion(boat);
  if (loot == null) return;
  await showExcursionLoot(context, loot);
  if (context.mounted && (!player.deferCardDraws || player.nextPickIsStarter)) await drawPendingCards(context, player, Random());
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

/// Grand menu d'un bateau (Améliorer, Excursion), comme les autres menus, mis à jour en direct.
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('$title : ${boat.type.label.toLowerCase()}', style: Sea.titleStyle)),
            ),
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
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PopButton(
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

/// Remplissage de la cale, ou l'excursion en cours, dans la même barre.
class _HoldBar extends StatelessWidget {
  const _HoldBar({required this.player, required this.boat});

  final Player player;
  final Boat boat;

  static const _side = 64.0;

  @override
  Widget build(BuildContext context) {
    final b = boat;
    final e = b.excursion;
    final double fill;
    final String text, left;
    final Color color;
    if (e == null) {
      fill = player.boatFill(b);
      final full = fill >= 1;
      color = full ? Sea.coral : Sea.teal;
      text = full ? tr('Cale pleine !', 'Hold full!') : tr('Cale ${(fill * 100).floor()}$pct', 'Hold ${(fill * 100).floor()}$pct');
      left = full ? '' : durationText(Duration(seconds: ((player.boatHoldHours(b) - player.boatHours(b)) * 3600).round()));
    } else if (b.away()) {
      final rest = b.excursionLeft();
      fill = (1 - rest.inSeconds / (e.hours * 3600)).clamp(0.0, 1.0).toDouble();
      color = Sea.title;
      text = e.label;
      left = durationText(rest);
    } else {
      fill = 1;
      color = Sea.coral;
      text = tr('De retour !', 'Back!');
      left = '';
    }
    // Le texte est blanc dès que la couleur passe dessous.
    TextStyle style(double size, double from) =>
        TextStyle(color: fill > from ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: size);
    return Container(
      height: 38,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Sea.barBack, borderRadius: BorderRadius.circular(19)),
      foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(19), border: Border.all(color: color, width: 2.5)),
      child: Stack(children: [
        FractionallySizedBox(widthFactor: fill.clamp(0.0, 1.0).toDouble(), heightFactor: 1, child: ColoredBox(color: color)),
        Row(children: [
          SizedBox(
            width: _side,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Padding(padding: const EdgeInsets.only(left: 6), child: GameIcon(e == null ? 'caisses' : 'chest', size: 30)),
            ),
          ),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: style(16, .55)))),
          SizedBox(
            width: _side,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(left, style: style(14, .85))),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// Choix du marin : les cartes comme dans l'écran Cartes. Le marin actuel en haut, pour voir son bonus ;
/// on touche une carte pour la voir en grand, puis « Embarquer ».
Future<void> _pickSailor(BuildContext context, Player player, Boat boat) async {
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
              // À gauche, la place de la croix.
              padding: const EdgeInsets.fromLTRB(36, 16, 16, 6),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(tr('Marin : ${boat.type.label.toLowerCase()}', 'Sailor: ${boat.type.label.toLowerCase()}'), style: Sea.titleStyle),
                    ),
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

class _UpgradeBox extends StatelessWidget {
  const _UpgradeBox({required this.player, required this.boat, required this.upgrade});

  final Player player;
  final Boat boat;
  final BoatUpgrade upgrade;

  String get _icon => switch (upgrade) {
        BoatUpgrade.filet => 'epuisette',
        BoatUpgrade.cale => 'caisses',
        BoatUpgrade.sonar => 'p_sonar_flash',
        BoatUpgrade.radio => 'radio',
        BoatUpgrade.moteur => 'moteur',
        BoatUpgrade.treuil => 'treuil',
        BoatUpgrade.vivier => 'vivier',
        BoatUpgrade.nacre => 'black_nacre',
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
            child: Center(child: GameIcon(_icon, size: 42)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FitText(upgrade.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19)),
              FitText(upgrade.description, lines: 2, style: const TextStyle(color: Sea.inkSoft, fontSize: 14)),
            ]),
          ),
          const SizedBox(width: 8),
          // Largeur fixe : passer de 9 à 10 ne déplace rien.
          SizedBox(
            width: 76,
            child: FitText(tr('Niv. $lv/${BoatUpgrade.maxLevel}', 'Lv. $lv/${BoatUpgrade.maxLevel}'),
                align: TextAlign.center, style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 15)),
          ),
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
              ? FitText(now, align: TextAlign.center, style: valueStyle.copyWith(color: Sea.teal))
              : Row(children: [
                  Expanded(child: FitText(now, align: TextAlign.center, style: valueStyle)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward_rounded, color: Sea.teal, size: 24),
                  ),
                  Expanded(
                    child: FitText(next, align: TextAlign.center, style: valueStyle.copyWith(color: Sea.teal, fontWeight: FontWeight.w900)),
                  ),
                ]),
        ),
        const SizedBox(height: 8),
        // Bonus en plongée : chaque niveau, sur toute la flotte, aide aussi le joueur.
        _diveBonus(maxed),
        const SizedBox(height: 12),
        if (maxed)
          const SizedBox(height: 50, child: MaxButton(height: 46))
        else
          SizedBox(
            height: 50,
            child: HoldToRepeat(
              can: () => player.canUpgradeBoat(boat, upgrade),
              act: () {
                Feel.play(Sfx.pieces);
                Feel.medium();
                player.upgradeBoat(boat, upgrade);
              },
              builder: (onTap) => RopeButton(
                label: tr('Améliorer', 'Upgrade'),
                height: 46,
                fontSize: 17,
                trailing: Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const SizedBox(width: 12),
                      Text(shortNumber(player.boatUpgradeCost(boat, upgrade)), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                      const SizedBox(width: 4),
                      const GameIcon('coin', size: 20),
                      if (player.boatUpgradePearls(boat, upgrade) > 0) ...[
                        const SizedBox(width: 10),
                        Text('+ ${player.boatUpgradePearls(boat, upgrade)}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                        const SizedBox(width: 4),
                        const GameIcon('pearl', size: 20),
                      ],
                    ]),
                  ),
                ),
                onTap: onTap,
              ),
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
        FitText.rich(
          TextSpan(style: base, children: [
            TextSpan(text: BoatUpgrade.diveEffect(upgrade, total)),
            if (!maxed) ...[
              const TextSpan(text: ' >> '),
              TextSpan(
                  text: BoatUpgrade.diveEffect(upgrade, total + 1),
                  style: const TextStyle(color: Sea.teal, fontWeight: FontWeight.w900)),
            ],
          ]),
          align: TextAlign.center,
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
  final num cost;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return RopeButton(
      label: '$label  ${shortNumber(cost)}',
      height: 50,
      fontSize: 18,
      trailing: const Padding(padding: EdgeInsets.only(left: 6), child: GameIcon('coin', size: 22)),
      onTap: enabled ? onTap : null,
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
    'coin': haul.gold,
    'scale': (haul.scales * player.ascensionScaleMult).round(),
  };
  Wallet.hold(gains);
  Wallet.fly(context, from, gains);
}

/// Butin d'une excursion : un coffre rapporté par le bateau.
Future<void> showExcursionLoot(BuildContext context, ExcursionLoot loot) {
  return showChestOpening(
    context,
    loot.doubled ? tr('Butin d\'excursion ×2 !', 'Expedition loot ×2!') : tr('Butin d\'excursion', 'Expedition loot'),
    {
      if (loot.gold > 0) 'coin': loot.gold,
      'scale': loot.scales,
      'pearl': loot.pearls,
      if (loot.blackNacre > 0) 'black_nacre': loot.blackNacre,
    },
    big: loot.doubled,
    more: [
      if (loot.card case final card?)
        (const GameIcon('card', size: 40), tr('Une carte ${card.label.toLowerCase()} ou mieux !', 'A ${card.label.toLowerCase()} or better card!')),
    ],
    notes: [if (loot.card == null) tr('Pas de carte cette fois.', 'No card this time.')],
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
        return Image.asset('assets/sprites/boat.webp', width: width, height: h, fit: BoxFit.contain);
      case BoatType.palangrier:
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            0.35, 0.2, 0.45, 0, 0, //
            0.2, 0.55, 0.25, 0, 0,
            0.6, 0.3, 0.3, 0, 10,
            0, 0, 0, 1, 0,
          ]),
          child: Image.asset('assets/sprites/boat.webp', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.barque:
      case BoatType.sousMarin:
      case BoatType.bathyscapheMere:
        return CustomPaint(size: Size(width, h), painter: _BoatPainter(type));
      case BoatType.briseGlace:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x6680DEEA), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.webp', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.galionAbysses:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x66FF8A65), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.webp', width: width, height: h, fit: BoxFit.contain),
        );
      case BoatType.vaisseauAstral:
        return ColorFiltered(
          colorFilter: const ColorFilter.mode(Color(0x66B388FF), BlendMode.srcATop),
          child: Image.asset('assets/sprites/boat.webp', width: width, height: h, fit: BoxFit.contain),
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
