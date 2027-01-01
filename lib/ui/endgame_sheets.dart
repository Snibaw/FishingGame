import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../data/zones.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';
import 'anims.dart';
import 'buy_fx.dart';
import 'bathy_show.dart';
import 'arrivals.dart';

String _fmt(num n) => shortNumber(n);

/// Le dessin du bathyscaphe à ce niveau (pas encore acheté : celui du niveau 1).
String bathyArt(int stage) => 'assets/ui/bathy_${stage.clamp(1, 6)}.webp';

/// Ouvre les Constellations dans un grand panneau lagon clair (monnaies visibles en haut).
Future<void> showConstellationsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.86,
      child: _ConstellationTreeScreen(player: player),
    ),
  );
}

/// Ouvre les Monuments du Port dans un grand panneau lagon clair (monnaies visibles en haut).
Future<void> showMonumentsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.82,
      child: _MonumentsScreen(player: player),
    ),
  );
}

/// Ouvre l'Aquarium dans un grand panneau lagon clair (monnaies visibles en haut).
Future<void> showAquariumSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.86,
      child: _AquariumScreen(player: player),
    ),
  );
}

/// Ouvre les Compagnons dans un grand panneau lagon clair (monnaies visibles en haut).
Future<void> showCompanionsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.84,
      child: _CompanionsScreen(player: player),
    ),
  );
}

/// Ouvre le panneau « Défi » (ex-Autel des Abysses) dans le même panneau lagon clair que les autres menus.
/// Préparer la plongée : d'où l'on part, les appâts prêts, et les défis à activer.
Future<void> showPrepareSheet(BuildContext context, Player player, {required VoidCallback onShop}) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) {
        final depths = player.availableStartDepths;
        final baits = [
          if (player.bait case final b?) (b, player.baitDives),
          if (player.bait2 case final b?) (b, player.bait2Dives),
        ];
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetTitle(tr('Préparer la plongée', 'Prepare the dive')),
            if (player.oaths.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1E8FB),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF7A4DB8), width: 2),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                  for (final o in Oath.values.where(player.oaths.contains))
                    Text(tr('Défi ${o.label} : ${o.penalty.toLowerCase()}.', '${o.label} challenge: ${o.penalty.toLowerCase()}.'),
                        style: const TextStyle(color: Color(0xFF5B3593), fontWeight: FontWeight.w800, fontSize: 14.5)),
                ]),
              ),
            if (depths.length > 1 || _startDepthReason(player) != null) ...[
              _PrepTitle(tr('Départ', 'Start')),
              if (player.startDepthForbidden) ...[
                if (_reachedLockedStartDepths(player) case final locked when locked.isNotEmpty)
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final d in locked)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAE5E0),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFC5BCB3), width: 2),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.lock_rounded, size: 17, color: Sea.inkSoft),
                          const SizedBox(width: 5),
                          Text('${d.round()} m',
                              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 16)),
                        ]),
                      ),
                  ]),
              ] else if (depths.length > 1)
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final d in depths)
                    GestureDetector(
                      onTap: () {
                        Feel.select();
                        player.setStartDepth(d);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                        decoration: BoxDecoration(
                          color: player.startDepth == d ? Sea.title : Sea.rowA,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: player.startDepth == d ? Sea.title : Sea.border, width: 2),
                        ),
                        child: Text(d == 0 ? 'Surface' : '${d.round()} m',
                            style: TextStyle(color: player.startDepth == d ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                      ),
                    ),
                ]),
              if (_startDepthReason(player) case final reason?)
                Padding(
                  padding: EdgeInsets.only(top: (depths.length > 1 || (player.startDepthForbidden && _reachedLockedStartDepths(player).isNotEmpty)) ? 8 : 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: Sea.row(0),
                    child: Text(
                      reason,
                      style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                ),
            ],
            _PrepTitle(tr('Appâts', 'Bait')),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: Sea.row(0),
              child: Row(children: [
                Expanded(
                  child: baits.isEmpty
                      ? Text(tr('Aucun appât prêt', 'No bait ready'),
                          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 14.5))
                      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (var i = 0; i < baits.length; i++)
                            Row(children: [
                              Expanded(
                                child: Text(
                                  baits[i].$2 > 1
                                      ? tr('${baits[i].$1.label} (${baits[i].$2} plongées)', '${baits[i].$1.label} (${baits[i].$2} dives)')
                                      : baits[i].$1.label,
                                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14.5),
                                ),
                              ),
                              IconButton(
                                tooltip: tr('Supprimer l\'appât', 'Remove bait'),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Sea.coralShadow),
                                onPressed: () async {
                                  Feel.select();
                                  final label = baits[i].$1.label;
                                  final slot2 = i == 1;
                                  final ok = await showDialog<bool>(
                                    context: ctx,
                                    builder: (d) => AlertDialog(
                                      backgroundColor: Sea.cream,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(22),
                                        side: const BorderSide(color: Sea.border, width: 3),
                                      ),
                                      title: Text(tr('Supprimer cet appât ?', 'Remove this bait?'),
                                          style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
                                      content: Text(
                                        tr('$label sera retiré sans remboursement.',
                                            '$label will be removed without refund.'),
                                        style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.of(d).pop(false),
                                          child: Text(tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800)),
                                        ),
                                        PopButton(
                                          style: FilledButton.styleFrom(backgroundColor: Sea.coral, foregroundColor: Colors.white),
                                          onPressed: () => Navigator.of(d).pop(true),
                                          child: Text(tr('Supprimer', 'Remove'), style: const TextStyle(fontWeight: FontWeight.w900)),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) player.removeBait(slot2: slot2);
                                },
                              ),
                            ]),
                        ]),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onShop();
                  },
                  child: Text(tr('Échoppe', 'Shop'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                ),
              ]),
            ),
            if (player.ascensions >= 6) ...[
              _PrepTitle(tr('Défis', 'Challenges')),
              _AltarPanel(player: player),
            ],
          ]),
        );
      },
    ),
  );
}

class _PrepTitle extends StatelessWidget {
  const _PrepTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(text, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 17)),
      );
}

List<double> _reachedLockedStartDepths(Player player) {
  final unlocked = player.constellationBonuses.startDepths;
  final reach = player.worldCycleReach;
  return [
    for (final d in unlocked)
      if (d > 0 && reach >= d && (d < 2000 || player.abyssUnlocked)) d,
  ]..sort();
}

String? _startDepthReason(Player player) {
  final unlocked = player.constellationBonuses.startDepths;
  if (unlocked.isEmpty) return null;
  if (player.oaths.contains(Oath.souffleCourt)) {
    return tr('Impossible avec le défi ${Oath.souffleCourt.label}.', 'Unavailable with the ${Oath.souffleCourt.label} challenge.');
  }
  if (player.voie == Voie.marchand) {
    return tr('Impossible avec la voie du Marchand.', 'Unavailable with the Merchant path.');
  }
  final available = player.availableStartDepths;
  final reach = player.worldCycleReach;
  final pending = unlocked.where((d) => d > 0 && !available.contains(d)).toList()..sort();
  if (pending.isEmpty) return null;
  final next = pending.first;
  if (next >= 2000 && !player.abyssUnlocked) {
    return tr('Débloque les abysses de ce monde pour partir à ${next.round()} m.', 'Unlock this world\'s abysses to start at ${next.round()} m.');
  }
  if (reach < next) {
    return available.length > 1
        ? tr('Prochain départ différé : atteins ${next.round()} m dans ce cycle.', 'Next deep start: reach ${next.round()} m in this cycle.')
        : tr('Atteins ${next.round()} m dans ce cycle pour débloquer le départ différé.', 'Reach ${next.round()} m in this cycle to unlock deep start.');
  }
  return null;
}

Widget _topBar(BuildContext context, String title, {Widget? trailing}) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(40, 2, 8, 8),
    child: Row(children: [
      Expanded(
        child: Text(title, style: Sea.titleStyle.copyWith(fontSize: 24)),
      ),
      ?trailing,
    ]),
  );
}

// 2. AQUARIUM VIVANT (Grand bassin animé avec tes poissons qui nagent)
// ---------------------------------------------------------------------------
class _AquariumScreen extends StatefulWidget {
  const _AquariumScreen({required this.player});
  final Player player;

  @override
  State<_AquariumScreen> createState() => _AquariumScreenState();
}

class _AquariumScreenState extends State<_AquariumScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final bonusGold = ((p.aquariumGoldMult - 1) * 100).round();
        final bonusVar = ((p.aquariumVariantMult - 1) * 100).round();
        return Column(children: [
          _topBar(context, 'Aquarium'),
          // Grand bassin vitré animé
          Expanded(
            flex: 48,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(children: [
                Positioned.fill(child: Image.asset('assets/sprites/fond_aquarium.webp', fit: BoxFit.cover, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium)),
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, _) => CustomPaint(
                      painter: _LiveTankPainter(_anim.value * 12, p),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xCC06283D),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x8880DEEA), width: 1.5),
                    ),
                    child: Text(
                      tr('Bonus permanents : +$bonusGold % or  /  +$bonusVar % variantes', 'Permanent bonuses: +$bonusGold% gold  /  +$bonusVar% variants'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                ),
              ]),
            ),
            ),
            // Dock bois en bas : gestion des 10 bassins + déco / nourrir
            Expanded(
              flex: 48,
              child: Container(
                decoration: const BoxDecoration(
                  color: Sea.cream,
                  border: Border(top: BorderSide(color: Sea.border, width: 4)),
                ),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Builder(builder: (_) {
                      String fmtDur(Duration d) {
                        if (d <= Duration.zero) return tr('Prêt', 'Ready');
                        final h = d.inHours;
                        final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
                        final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
                        return h > 0 ? '${h}h$m' : '$m:$s';
                      }

                      final feedUses = p.aquariumFeedUsesActive;
                      final decorUses = p.aquariumDecorUsesActive;
                      final feedRem = p.aquariumFeedRemaining;
                      final decorRem = p.aquariumDecorRemaining;
                      return Row(children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3E0),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Sea.coral, width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(children: [
                                  const GameIcon('nourriture', size: 22),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(tr('Nourrir $feedUses/${Player.aquariumMaxUses}', 'Feed $feedUses/${Player.aquariumMaxUses}'),
                                        style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w900)),
                                  ),
                                  Text(fmtDur(feedRem),
                                      style: TextStyle(
                                        color: feedRem > Duration.zero ? Sea.coral : const Color(0xFF2E7D32),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      )),
                                ]),
                                const SizedBox(height: 2),
                                Text(tr('×1,2 or pendant 2 h', '×1.2 gold for 2 h'),
                                    style: TextStyle(color: Color(0xFF6D4C41), fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                PopButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: feedUses >= Player.aquariumMaxUses ? const Color(0xFF2E7D32) : Sea.coral,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    minimumSize: const Size(0, 38),
                                  ),
                                  onPressed: p.aquariumCanFeed
                                      ? () {
                                          Feel.play(Sfx.pieces);
                                          p.feedAquarium();
                                        }
                                      : null,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      feedUses >= Player.aquariumMaxUses ? 'Max (${fmtDur(feedRem)})' : tr('Nourrir ${_fmt(p.aquariumFeedCost)}', 'Feed ${_fmt(p.aquariumFeedCost)}'),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F7FA),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Sea.teal, width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(children: [
                                  const GameIcon('arche', size: 22),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(tr('Déco $decorUses/${Player.aquariumMaxUses}', 'Decor $decorUses/${Player.aquariumMaxUses}'),
                                        style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w900)),
                                  ),
                                  Text(fmtDur(decorRem),
                                      style: TextStyle(
                                        color: decorRem > Duration.zero ? Sea.teal : const Color(0xFF2E7D32),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      )),
                                ]),
                                const SizedBox(height: 2),
                                Text(tr('×1,1 var. pendant 2 h', '×1.1 var. for 2 h'),
                                    style: TextStyle(color: Color(0xFF00695C), fontSize: 12, fontWeight: FontWeight.w700),
                                    overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                PopButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: decorUses >= Player.aquariumMaxUses ? const Color(0xFF2E7D32) : Sea.coral,
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    minimumSize: const Size(0, 38),
                                  ),
                                  onPressed: p.aquariumCanDecor
                                      ? () {
                                          Feel.play(Sfx.pieces);
                                          p.buyAquariumDecor();
                                        }
                                      : null,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      decorUses >= Player.aquariumMaxUses ? 'Max (${fmtDur(decorRem)})' : tr('Décorer ${_fmt(p.aquariumDecorGoldCost)}', 'Decorate ${_fmt(p.aquariumDecorGoldCost)}'),
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ]);
                    }),
                  ),
                  Expanded(
                    child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.12,
                  ),
                  itemCount: aquariumMaxTanks,
                  itemBuilder: (ctx, i) {
                    final lv = p.aquariumLevels[i];
                    final fishId = p.aquariumFish[i];
                    final sp = fishId == null ? null : speciesById(fishId);
                    final isAbyss = i >= 6;
                    final unlockGold = p.tankUnlockCost(i);
                    final unlockNacre = aquariumNacreCost(i, 0);
                    final upGold = p.tankUpgradeCost(i);
                    final upNacre = aquariumNacreCost(i, lv);
                    return BuyFx(
                      key: ValueKey(i),
                      level: lv,
                      stampAt: aquariumMaxLevel,
                      stamp: 'MAX',
                      soft: true,
                      sound: false,
                      inset: EdgeInsets.zero,
                      radius: 14,
                      child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: lv > 0
                            ? (isAbyss ? const Color(0xFFD6EEF8) : const Color(0xFFE0F7FA))
                            : Sea.rowA,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: lv > 0 ? (isAbyss ? const Color(0xFF4527A0) : Sea.teal) : Sea.rowABorder,
                          width: 2,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            lv > 0
                                ? tr('${isAbyss ? 'Abysses ' : 'Bassin '}${i + 1} / $lv/$aquariumMaxLevel', '${isAbyss ? 'Abyss ' : 'Tank '}${i + 1} / $lv/$aquariumMaxLevel')
                                : (isAbyss ? tr('Abysses ${i + 1} (≥2000 m)', 'Abyss ${i + 1} (≥2000 m)') : tr('Bassin ${i + 1}', 'Tank ${i + 1}')),
                            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: lv > 0 ? () => _pickAquariumFish(ctx, p, i) : null,
                              child: Center(
                                child: sp != null
                                    ? Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          FishIcon(species: sp, size: 40),
                                          Builder(builder: (_) {
                                            final v = p.tankVariant(i);
                                            final m = p.tankMutation(i);
                                            final tags = [
                                              if (v != Variant.normal) v.label,
                                              if (m != Mutation.aucune) m.label,
                                            ];
                                            if (tags.isEmpty) return const SizedBox.shrink();
                                            return Text(
                                              tags.join(' + '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: v != Variant.normal ? const Color(0xFFB8860B) : Sea.inkSoft,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            );
                                          }),
                                        ],
                                      )
                                    : lv > 0
                                        ? const Icon(Icons.add_circle_rounded, color: Sea.teal, size: 38)
                                        : const GameIcon('lock', size: 38),
                              ),
                            ),
                          ),
                          if (lv == 0)
                            SizedBox(
                              height: 36,
                              width: double.infinity,
                              child: PopButton(
                                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                                onPressed: p.gold >= unlockGold && (unlockNacre <= 0 || p.blackNacre >= unlockNacre)
                                    ? () {
                                        Feel.play(Sfx.pieces);
                                        p.unlockTank(i);
                                      }
                                    : null,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const GameIcon('coin', size: 14),
                                    const SizedBox(width: 3),
                                    Text(_fmt(unlockGold), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                                    if (unlockNacre > 0) ...[
                                      const SizedBox(width: 4),
                                      const GameIcon('black_nacre', size: 13),
                                      const SizedBox(width: 2),
                                      Text('$unlockNacre', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                                    ],
                                  ]),
                                ),
                              ),
                            )
                          else if (lv < aquariumMaxLevel)
                            SizedBox(
                              height: 36,
                              width: double.infinity,
                              child: HoldToRepeat(
                                can: () {
                                  final n = aquariumNacreCost(i, p.aquariumLevels[i]);
                                  return p.aquariumLevels[i] < aquariumMaxLevel && p.gold >= p.tankUpgradeCost(i) && (n <= 0 || p.blackNacre >= n);
                                },
                                act: () {
                                  Feel.play(Sfx.pieces);
                                  p.upgradeTank(i);
                                },
                                builder: (onTap) => PopButton(
                                style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 6)),
                                onPressed: onTap,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const GameIcon('coin', size: 14),
                                    const SizedBox(width: 3),
                                    Text(_fmt(upGold), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                                    if (upNacre > 0) ...[
                                      const SizedBox(width: 4),
                                      const GameIcon('black_nacre', size: 13),
                                      const SizedBox(width: 2),
                                      Text('$upNacre', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                                    ],
                                  ]),
                                  ),
                              ),
                              ),
                            )
                          else
                            const SizedBox(height: 36, child: MaxButton(height: 34)),
                        ],
                      ),
                    ),
                    );
                  },
                ),
                  ),
                ]),
              ),
            ),
          ]);
        },
      );
  }
}

class _LiveTankPainter extends CustomPainter {
  _LiveTankPainter(this.t, this.player);
  final double t;
  final Player player;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Poissons exposés qui nagent librement !
    for (var i = 0; i < aquariumMaxTanks; i++) {
      final id = player.aquariumFish[i];
      if (id == null || player.aquariumLevels[i] <= 0) continue;
      final sp = speciesById(id);
      final e = player.bestiary[id];
      final bestVar = (e == null || e.variants.isEmpty)
          ? Variant.normal
          : e.variants
              .map((n) => Variant.values.where((v) => v.name == n).firstOrNull ?? Variant.normal)
              .reduce((a, b) => a.index > b.index ? a : b);
      final speed = 0.08 + (i % 3) * 0.03;
      final dir = i.isEven ? 1.0 : -1.0;
      var prog = ((t * speed + i * 0.27) % 1.4) - 0.2;
      if (dir < 0) prog = 1 - prog;
      final x = prog * w;
      final y = h * (0.28 + (i % 3) * 0.16) + sin(t * 1.6 + i) * 10;
      drawFish(canvas, sp, Offset(x, y), length: (66 + sp.rarity.index * 10).toDouble(), dir: dir, wobble: t * 6 + i, variant: bestVar, showMouth: false);
    }
    // Bulles.
    for (var i = 0; i < 12; i++) {
      final bx = (i * 53.0) % w;
      final by = h - 40 - ((t * 36 + i * 31) % max(40.0, h - 60));
      canvas.drawCircle(Offset(bx, by), 2.5 + (i % 3) * 1.5, Paint()..color = const Color(0x55FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _LiveTankPainter old) => old.t != t;
}

Future<void> _pickAquariumFish(BuildContext ctx, Player player, int tankIdx) async {
  await showWoodSheet(
    context: ctx,
    wallet: false,
    backgroundColor: Sea.cream,
    isScrollControlled: true,
    builder: (d) => TallSheet(
      builder: (d, sc) => _AquariumFishPicker(player: player, tankIdx: tankIdx, scroll: sc),
    ),
  );
}

class _AquariumFishPicker extends StatefulWidget {
  const _AquariumFishPicker({required this.player, required this.tankIdx, required this.scroll});
  final Player player;
  final int tankIdx;
  final ScrollController scroll;

  @override
  State<_AquariumFishPicker> createState() => _AquariumFishPickerState();
}

class _AquariumFishPickerState extends State<_AquariumFishPicker> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  Species? _selected;
  Variant _variant = Variant.normal;
  Mutation _mutation = Mutation.aucune;

  @override
  void initState() {
    super.initState();
    final curId = widget.player.aquariumFish[widget.tankIdx];
    if (curId != null && widget.player.bestiary.containsKey(curId)) {
      _selected = speciesById(curId);
      _variant = widget.player.tankVariant(widget.tankIdx);
      _mutation = widget.player.tankMutation(widget.tankIdx);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _selectSpecies(Species s) {
    final e = widget.player.bestiary[s.id];
    final bestVar = (e == null || e.variants.isEmpty)
        ? Variant.normal
        : e.variants
            .map((n) => Variant.values.where((v) => v.name == n).firstOrNull ?? Variant.normal)
            .reduce((a, b) => a.index > b.index ? a : b);
    final firstMut = (e == null || e.mutations.isEmpty)
        ? Mutation.aucune
        : (e.mutations
            .map((n) => Mutation.values.where((m) => m.name == n).firstOrNull ?? Mutation.aucune)
            .firstOrNull ?? Mutation.aucune);
    setState(() {
      _selected = s;
      _variant = bestVar;
      _mutation = firstMut;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final isAbyssTank = widget.tankIdx >= 6;
    final q = _query.trim().toLowerCase();
    final owned = p.bestiary.keys
        .map(speciesById)
        .where((s) => !isAbyssTank || s.minDepth >= abyssDepth)
        .where((s) => q.isEmpty || s.name.toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final sel = _selected;
    final selEntry = sel == null ? null : p.bestiary[sel.id];
    final availVariants = <Variant>[
      Variant.normal,
      if (selEntry != null)
        for (final v in Variant.values)
          if (v != Variant.normal && selEntry.variants.contains(v.name)) v,
    ];
    final availMutations = <Mutation>[
      Mutation.aucune,
      if (selEntry != null)
        for (final m in Mutation.values)
          if (m != Mutation.aucune && selEntry.mutations.contains(m.name)) m,
    ];

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetTitle(tr('Choisir un poisson', 'Choose a fish')),
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: tr('Rechercher une espèce…', 'Search for a species…'),
              prefixIcon: const Icon(Icons.search_rounded, color: Sea.teal),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Sea.border, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Sea.border, width: 1.5),
              ),
            ),
          ),
          if (sel != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Sea.teal, width: 2),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  FishIcon(species: sel, size: 36),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(sel.name, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
                      Text(
                        [
                          if (_variant != Variant.normal) _variant.label else 'Normal',
                          if (_mutation != Mutation.aucune) _mutation.label,
                        ].join(' + '),
                        style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ]),
                  ),
                  PopButton(
                    style: FilledButton.styleFrom(backgroundColor: Sea.teal, padding: const EdgeInsets.symmetric(horizontal: 12)),
                    onPressed: () {
                      Feel.play(Sfx.clic);
                      p.setTankFish(widget.tankIdx, sel.id, variant: _variant, mutation: _mutation);
                      Navigator.pop(context);
                    },
                    child: Text(tr('Placer', 'Place'), style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(tr('Variante pêchée', 'Variant caught'), style: TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final v in availVariants)
                    ChoiceChip(
                      label: Text(v.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      selected: _variant == v,
                      selectedColor: v.color.withValues(alpha: 0.35),
                      onSelected: (_) => setState(() => _variant = v),
                    ),
                ]),
                const SizedBox(height: 6),
                Text(tr('Mutation pêchée', 'Mutation caught'), style: TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final m in availMutations)
                    ChoiceChip(
                      label: Text(m == Mutation.aucune ? tr('Aucune', 'None') : m.label,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      selected: _mutation == m,
                      selectedColor: const Color(0xFFFFD54F).withValues(alpha: 0.45),
                      onSelected: (_) => setState(() => _mutation = m),
                    ),
                ]),
              ]),
            ),
          ],
        ]),
      ),
      Expanded(
        child: owned.isEmpty
            ? Center(
                child: Text(tr('Aucun poisson trouvé.', 'No fish found.'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
              )
            : ListView.builder(
                controller: widget.scroll,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                itemCount: owned.length,
                itemBuilder: (_, idx) {
                  final s = owned[idx];
                  final e = p.bestiary[s.id];
                  final isSel = _selected?.id == s.id;
                  final subParts = <String>[
                    tr('Rareté : ${s.rarity.label}', 'Rarity: ${s.rarity.label}'),
                    if (e != null && e.variants.isNotEmpty) '${e.variants.length} var.',
                    if (e != null && e.mutations.isNotEmpty) '${e.mutations.length} mut.',
                  ];
                  return ListTile(
                    selected: isSel,
                    selectedTileColor: Sea.teal.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    leading: FishIcon(species: s, size: 38),
                    title: Text(s.name, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
                    subtitle: Text(subParts.join(' / '), style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
                    onTap: () {
                      Feel.play(Sfx.clic);
                      _selectSpecies(s);
                    },
                  );
                },
              ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// 3. OBSERVATOIRE : VRAI ARBRE DE COMPÉTENCES (4 colonnes étoilées)
// ---------------------------------------------------------------------------
// 3. ARBRE DES CONSTELLATIONS (toile radiale interactive style Path of Exile)
// ---------------------------------------------------------------------------
class _ConstellationTreeScreen extends StatefulWidget {
  const _ConstellationTreeScreen({required this.player});
  final Player player;

  @override
  State<_ConstellationTreeScreen> createState() => _ConstellationTreeScreenState();
}

class _ConstellationTreeScreenState extends State<_ConstellationTreeScreen> with SingleTickerProviderStateMixin {
  static const double _canvasSize = 2000;
  static const double _center = _canvasSize / 2;

  late final TransformationController _view = TransformationController();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
  ConstellationNode _selected = constellationTree.first;
  bool _centered = false;

  @override
  void dispose() {
    _view.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _recenter(Size viewport) {
    final scale = (min(viewport.width, viewport.height) / 1080).clamp(0.32, 0.90);
    final tx = viewport.width / 2 - _center * scale;
    final ty = viewport.height / 2 - _center * scale;
    _view.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _showBonusSummary(BuildContext context, Player p) {
    final b = p.constellationBonuses;
    final items = <(String, String, Color)>[
      if (b.goldPct > 0) (tr('Or de vente', 'Sale gold'), '+${b.goldPct.round()}$pct', const Color(0xFFFFD54F)),
      if (b.xpPct > 0) (tr('XP de pêche', 'Fishing XP'), '+${b.xpPct.round()}$pct', const Color(0xFFFFE082)),
      if (b.airSec > 0) (tr('Air de plongée', 'Dive air'), '+${b.airSec.toStringAsFixed(b.airSec % 1 == 0 ? 0 : 1).dec} s', const Color(0xFF4FC3F7)),
      if (b.descentPct > 0) (tr('Vitesse de descente', 'Descent speed'), '+${b.descentPct.round()}$pct', const Color(0xFF81D4FA)),
      if (b.freeHits > 0) (tr('Chocs ignorés', 'Ignored hits'), '+${b.freeHits}', const Color(0xFF4FC3F7)),
      if (b.bossLootPct > 0) (tr('Or et écailles des boss', 'Boss gold and scales'), '+${b.bossLootPct.round()}$pct', const Color(0xFFFF7043)),
      if (b.bossPearls > 0) (tr('Perles par boss', 'Pearls per boss'), '+${b.bossPearls}', const Color(0xFFFFAB91)),
      if (b.extraPowerUses > 0) (tr('Utilisations pouvoir', 'Power uses'), '+${b.extraPowerUses}', const Color(0xFFFF8A65)),
      if (b.combatGain > 0) (tr('Jauge gagnée (boss)', 'Gauge gained (bosses)'), '+${b.combatGain.round()}$pct', const Color(0xFFEF5350)),
      if (b.combatGuard > 0) (tr('Perte sur erreur (boss)', 'Loss on mistakes (bosses)'), '-${b.combatGuard.round()}$pct', const Color(0xFFEF5350)),
      if (b.combatDrain > 0) (tr('Fuite de la jauge (boss)', 'Gauge drain (bosses)'), '-${b.combatDrain.round()}$pct', const Color(0xFFE57373)),
      if (b.combatSlow > 0) (tr('Temps ralenti (boss)', 'Slowed time (bosses)'), '${b.combatSlow.round()}$pct', const Color(0xFFE57373)),
      if (b.combatChances > 0) (tr('Seconde chance (boss)', 'Second chance (bosses)'), '+${b.combatChances}', const Color(0xFFE57373)),
      if (b.fleetPct > 0) (tr('Or de la flotte', 'Fleet gold'), '+${b.fleetPct.round()}$pct', const Color(0xFF66BB6A)),
      if (b.interWorldFleet) (tr('Flotte inter-mondes', 'Cross-world fleet'), tr('Actif', 'Active'), const Color(0xFF81C784)),
      if (b.scalePct > 0) (tr('Écailles gagnées', 'Scales earned'), '+${b.scalePct.round()}$pct', const Color(0xFFFFCA28)),
      if (b.pearlPct > 0) (tr('Perles gagnées', 'Pearls earned'), '+${b.pearlPct.round()}$pct', const Color(0xFFFFE082)),
      if (b.doubleBait) (tr('Double appât', 'Double bait'), tr('Actif', 'Active'), const Color(0xFFFFCA28)),
      if (b.variantPct > 0) (tr('Chance de variante', 'Variant chance'), '+${b.variantPct.round()}$pct', const Color(0xFFBA68C8)),
      if (b.mutationPct > 0) (tr('Chance de mutation', 'Mutation chance'), '+${b.mutationPct.round()}$pct', const Color(0xFFCE93D8)),
      if (b.cardSlots > 0) (tr('Emplacements carte', 'Card slots'), '+${b.cardSlots}', const Color(0xFFE1BEE7)),
      if (b.extraChoices > 0) (tr('Choix de carte', 'Card choices'), '+${b.extraChoices}', const Color(0xFFE1BEE7)),
      if (b.startDepths.isNotEmpty)
        (
          tr('Départs différés', 'Deep starts'),
          () {
            final sorted = b.startDepths.toList()..sort();
            final low = sorted.where((d) => d < 1000).map((d) => '${d.round()}\u00A0m').join(', ');
            final high = sorted.where((d) => d >= 1000).map((d) => '${d.round()}\u00A0m').join(', ');
            if (low.isNotEmpty && high.isNotEmpty) return '$low\n$high';
            return low.isNotEmpty ? low : high;
          }(),
          const Color(0xFF4FC3F7)
        ),
    ];
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Sea.cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: const BorderSide(color: Sea.border, width: 3)),
        title: Text(tr('Bonus des Constellations', 'Constellation bonuses'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
        content: items.isEmpty
            ? Text(tr('Aucun nœud actif pour le moment.\nChoisis une première étoile autour du centre !', 'No active node yet.\nChoose a first star around the center!'), style: TextStyle(color: Sea.inkSoft))
            : SizedBox(
                width: 300,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(color: Sea.rowABorder, height: 10),
                  itemBuilder: (_, i) {
                    final (k, v, col) = items[i];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(k, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            v,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: col == const Color(0xFFFFE082) || col == const Color(0xFFFFD54F) ? Sea.rareShadow : Sea.tealShadow,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Fermer', 'Close'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900))),
        ],
      ),
    );
  }

  static IconData _sectorIcon(ConstellationSector s) => switch (s) {
        ConstellationSector.fortune => Icons.monetization_on_rounded,
        ConstellationSector.plongee => Icons.scuba_diving_rounded,
        ConstellationSector.chasse => Icons.whatshot_rounded,
        ConstellationSector.flotte => Icons.sailing_rounded,
        ConstellationSector.combat => Icons.shield_rounded,
        ConstellationSector.collection => Icons.auto_awesome_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final unlocked = p.constellationNodes;
        final sel = _selected;
        final selOwned = unlocked.contains(sel.id);
        final selAdjacent = sel.neighbors.any(unlocked.contains);
        final selCanBuy = p.canBuyConstellationNode(sel.id);
        final selColor = sel.isCore ? Sea.rare : Color(sel.sector.colorValue);
        final activeCount = max(0, unlocked.length - 1);
        return Column(children: [
          _topBar(
            context,
            'Constellations',
            trailing: TextButton(
              onPressed: activeCount > 0
                  ? () async {
                      final cost = Player.constellationResetCost;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          backgroundColor: Sea.cream,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                            side: const BorderSide(color: Sea.border, width: 3),
                          ),
                          title: Text(tr('Réinitialiser ?', 'Reset?'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900)),
                          content: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(tr('Coût : ', 'Cost: '), style: TextStyle(color: Sea.ink, fontSize: 15, fontWeight: FontWeight.w700)),
                              const GameIcon('pearl', size: 20),
                              Text(' $cost', style: const TextStyle(color: Sea.ink, fontSize: 16, fontWeight: FontWeight.w900)),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(d).pop(false),
                              child: Text(tr('Annuler', 'Cancel'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800)),
                            ),
                            PopButton(
                              style: FilledButton.styleFrom(backgroundColor: Sea.coral, foregroundColor: Colors.white),
                              onPressed: p.pearls >= cost ? () => Navigator.of(d).pop(true) : null,
                              child: Text(tr('Confirmer', 'Confirm'), style: TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        Feel.play(Sfx.clic);
                        p.resetConstellations();
                      }
                    }
                  : null,
              style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 32)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('Remettre à zéro ', 'Reset '), style: TextStyle(color: Sea.coral, fontWeight: FontWeight.w800, fontSize: 13)),
                  GameIcon('pearl', size: 15),
                  Text(' ${Player.constellationResetCost}', style: TextStyle(color: Sea.coral, fontWeight: FontWeight.w900, fontSize: 12)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Sea.rowA,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Sea.border, width: 2),
                  ),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.star_rounded, color: Sea.rare, size: 18),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        tr('${p.ascStarsFree} / ${p.ascStarsTotal} étoiles', '${p.ascStarsFree} / ${p.ascStarsTotal} stars'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        Feel.play(Sfx.clic);
                        showDialog<void>(
                          context: context,
                          builder: (d) => Dialog(
                            backgroundColor: Colors.transparent,
                            child: WoodPanel(
                              padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Text(tr('Étoiles de constellation', 'Constellation stars'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 18, fontWeight: FontWeight.w900)),
                                const SizedBox(height: 10),
                                Text(
                                  tr('Tu as ${p.ascStarsTotal} étoiles au total (${p.constellationStars} d\'ascension + ${p.bonusConstellationStars} bonus).\n\nÉtoiles bonus :',
                                      'You have ${p.ascStarsTotal} stars total (${p.constellationStars} ascension + ${p.bonusConstellationStars} bonus).\n\nBonus stars:'),
                                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tr('• +1 ★ toutes les 10 étoiles de boss\n• +5 ★ par palier du Bathyscaphe\n• +5 ★ au rang IV et +15 ★ au rang V de chaque Défi d\'ascension\n• +3 ★ par Défilé de 16 boss terminé (normal et Apex)',
                                      '• +1 ★ every 10 boss stars\n• +5 ★ per Bathyscaphe stage\n• +5 ★ at Rank IV and +15 ★ at Rank V of each Ascension Challenge\n• +3 ★ per 16-boss Gauntlet cleared (normal and Apex)'),
                                  style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13, height: 1.4),
                                ),
                                const SizedBox(height: 14),
                                RopeButton(label: 'OK', height: 42, fontSize: 15, onTap: () => Navigator.pop(d)),
                              ]),
                            ),
                          ),
                        );
                      },
                      child: const Icon(Icons.info_outline_rounded, color: Sea.title, size: 17),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  Feel.play(Sfx.clic);
                  _showBonusSummary(context, p);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Sea.rowB,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Sea.rowBBorder, width: 2),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.bar_chart_rounded, color: Sea.title, size: 16),
                    SizedBox(width: 4),
                    Text(tr('Bonus', 'Bonuses'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          // Toile radiale interactive sur fond lagon clair
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const RadialGradient(
                    center: Alignment(0, 0),
                    radius: 1.0,
                    colors: [Color(0xFF2B3F86), Color(0xFF182558), Color(0xFF0C1433)],
                  ),
                  border: Border.all(color: Sea.border, width: 2),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: LayoutBuilder(builder: (context, constraints) {
                  final vp = Size(constraints.maxWidth, constraints.maxHeight);
                  if (!_centered && vp.width > 0 && vp.height > 0) {
                    _centered = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _recenter(vp);
                    });
                  }
                  return Stack(children: [
                    InteractiveViewer(
                      transformationController: _view,
                      constrained: false,
                      boundaryMargin: const EdgeInsets.all(240),
                      minScale: 0.28,
                      maxScale: 2.2,
                      child: SizedBox(
                        width: _canvasSize,
                        height: _canvasSize,
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (_, _) => Stack(clipBehavior: Clip.none, children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _ConstellationEdgesPainter(
                                  unlocked: unlocked,
                                  pulse: _pulse.value,
                                  center: _center,
                                ),
                              ),
                            ),
                            for (final node in constellationTree)
                              _buildNodeWidget(node, unlocked, p.ascStarsFree),
                          ]),
                        ),
                      ),
                    ),
                    // Bouton de recentrage
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: GestureDetector(
                        onTap: () {
                          Feel.play(Sfx.clic);
                          _recenter(vp);
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: Sea.cream,
                            shape: BoxShape.circle,
                            border: Border.all(color: Sea.border, width: 2),
                          ),
                          child: const Icon(Icons.my_location_rounded, color: Sea.title, size: 19),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      bottom: 12,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Sea.cream.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Sea.border, width: 1.5),
                          ),
                          child: Text(tr('Glisse et pince pour explorer', 'Drag and pinch to explore'),
                              style: TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ]);
                }),
              ),
            ),
          ),
          // Panneau de détail du nœud sélectionné (style lagon clair)
          Container(
            margin: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            padding: const EdgeInsets.all(12),
            decoration: Sea.row(0).copyWith(
              border: Border.all(color: selOwned ? selColor : Sea.border, width: 2.2),
            ),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selOwned ? selColor : selColor.withValues(alpha: 0.14),
                  border: Border.all(color: selColor, width: 2),
                ),
                child: Icon(sel.isCore ? Icons.wb_sunny_rounded : _sectorIcon(sel.sector), color: selOwned ? Colors.white : selColor, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: selColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        switch (sel.tier) {
                          ConstellationTier.core => tr('ORIGINE', 'ORIGIN'),
                          ConstellationTier.minor => tr('PASSIF', 'PASSIVE'),
                          ConstellationTier.notable => 'NOTABLE',
                          ConstellationTier.keystone => tr('CLÉ DE VOÛTE', 'KEYSTONE'),
                        },
                        style: TextStyle(color: selColor, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.5),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!sel.isCore)
                      Flexible(
                        child: Text(sel.sector.label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                  ]),
                  const SizedBox(height: 2),
                  Text(sel.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                  if (sel.bonusLines.isEmpty)
                    Text(sel.description, style: const TextStyle(color: Sea.inkSoft, fontSize: 12))
                  else
                    for (final bLine in sel.bonusLines)
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Text(bLine, style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
                      ),
                  if (!selOwned && !selAdjacent)
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Text(tr('Relie d\'abord une étoile voisine', 'Link a neighboring star first'), style: TextStyle(color: Sea.coralShadow, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                ]),
              ),
              const SizedBox(width: 8),
              if (selOwned)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Sea.teal,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(tr('Allumée', 'Lit'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                )
              else
                PopButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Sea.coral,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                  onPressed: selCanBuy
                      ? () {
                          Feel.play(sel.isKeystone ? Sfx.legendaire : (sel.isNotable ? Sfx.coffre : Sfx.pieces));
                          p.buyConstellationNode(sel.id);
                        }
                      : null,
                  child: Text(tr('Allumer\n${sel.cost} étoile${sel.cost > 1 ? 's' : ''}', 'Light up\n${sel.cost} star${sel.cost > 1 ? 's' : ''}'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, height: 1.15)),
                ),
            ]),
          ),
        ]);
      },
    );
  }

  Widget _buildNodeWidget(ConstellationNode node, Set<String> unlocked, int freeStars) {
    final owned = unlocked.contains(node.id);
    final adjacent = !owned && node.neighbors.any(unlocked.contains);
    final affordable = adjacent && freeStars >= node.cost;
    final selected = _selected.id == node.id;
    final baseColor = node.isCore ? const Color(0xFFFFD54F) : Color(node.sector.colorValue);

    final size = switch (node.tier) {
      ConstellationTier.core => 60.0,
      ConstellationTier.keystone => 54.0,
      ConstellationTier.notable => 44.0,
      ConstellationTier.minor => 30.0,
    };
    final hitPad = node.tier == ConstellationTier.minor ? 8.0 : 4.0;
    final boxSize = size + hitPad * 2;
    final pulse = _pulse.value;

    return Positioned(
      left: _center + node.x - boxSize / 2,
      top: _center + node.y - boxSize / 2,
      width: boxSize,
      height: boxSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Feel.play(Sfx.clic);
          setState(() => _selected = node);
        },
        child: Center(
          child: Container(
            width: selected ? size + 4 : size,
            height: selected ? size + 4 : size,
            decoration: BoxDecoration(
              shape: node.isKeystone ? BoxShape.rectangle : BoxShape.circle,
              borderRadius: node.isKeystone ? BorderRadius.circular(14) : null,
              gradient: owned
                  ? RadialGradient(colors: [Colors.white.withValues(alpha: 0.92), baseColor, baseColor.withValues(alpha: 0.78)])
                  : RadialGradient(colors: [
                      adjacent ? Color.lerp(const Color(0xFF1B2A5E), baseColor, affordable ? 0.45 : 0.28)! : const Color(0xFF24346E),
                      adjacent ? const Color(0xFF1B2A5E) : const Color(0xFF18244F),
                    ]),
              border: Border.all(
                color: selected
                    ? Colors.white
                    : owned
                        ? baseColor
                        : affordable
                            ? baseColor.withValues(alpha: 0.65 + pulse * 0.35)
                            : adjacent
                                ? baseColor.withValues(alpha: 0.55)
                                : const Color(0xFF5B6FAE),
                width: selected ? 3.5 : (node.isCore || node.isKeystone ? 2.8 : (node.isNotable ? 2.4 : 1.7)),
              ),
              boxShadow: owned
                  ? [BoxShadow(color: baseColor.withValues(alpha: 0.45), blurRadius: node.isKeystone ? 14 : 8, spreadRadius: node.isCore ? 2 : 0)]
                  : (affordable
                      ? [BoxShadow(color: baseColor.withValues(alpha: 0.25 + pulse * 0.2), blurRadius: 8 + pulse * 4)]
                      : (selected ? [BoxShadow(color: Colors.white.withValues(alpha: 0.35), blurRadius: 10)] : null)),
            ),
            child: Center(
              child: node.isCore
                  ? const Icon(Icons.wb_sunny_rounded, color: Color(0xFF5D4037), size: 30)
                  : node.isKeystone
                      ? Icon(_sectorIcon(node.sector), color: owned ? Colors.white : baseColor, size: 28)
                      : node.isNotable
                          ? Icon(_sectorIcon(node.sector), color: owned ? Colors.white : baseColor.withValues(alpha: adjacent ? 0.95 : 0.7), size: 22)
                          : Container(
                              width: owned ? 10 : 7,
                              height: owned ? 10 : 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: owned ? Colors.white : (adjacent ? baseColor : const Color(0xFF8E9FD6)),
                              ),
                            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConstellationEdgesPainter extends CustomPainter {
  _ConstellationEdgesPainter({required this.unlocked, required this.pulse, required this.center});
  final Set<String> unlocked;
  final double pulse;
  final double center;

  /// Les traits du décor, sombres : en couleur, on les prenait pour les liens entre les étoiles.
  static const _guide = Color(0x73050A1F);

  static final List<(double, double, double, double)> _stars = _genStars();
  static List<(double, double, double, double)> _genStars() {
    final rng = Random(77);
    return [
      for (var i = 0; i < 260; i++) (rng.nextDouble() * 2000, rng.nextDouble() * 2000, 0.9 + rng.nextDouble() * 2.2, rng.nextDouble() * pi * 2),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(center, center);

    // Ciel de nuit : des étoiles qui scintillent doucement
    final starP = Paint();
    for (final (sx, sy, sr, ph) in _stars) {
      final a = 0.18 + 0.5 * (0.5 + 0.5 * sin(ph + pulse * pi));
      starP.color = Color.fromRGBO(225, 236, 255, a);
      canvas.drawCircle(Offset(sx, sy), sr * 0.75, starP);
    }

    // Cercles guides concentriques turquoise
    final ringP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _guide;
    for (final r in const [95.0, 175.0, 260.0, 345.0, 430.0, 520.0, 620.0, 705.0, 780.0, 865.0]) {
      canvas.drawCircle(c, r, ringP);
    }

    // Halos très doux & rayons pour les 6 secteurs (tous les 60°)
    for (final s in ConstellationSector.values) {
      final rad = s.angleDeg * pi / 180.0;
      final sCol = Color(s.colorValue);
      canvas.drawLine(
        c,
        c + Offset(cos(rad) * 900, sin(rad) * 900),
        Paint()
          ..color = _guide
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        c + Offset(cos(rad) * 480, sin(rad) * 480),
        310,
        Paint()
          ..shader = RadialGradient(colors: [sCol.withValues(alpha: 0.2), Colors.transparent])
              .createShader(Rect.fromCircle(center: c + Offset(cos(rad) * 480, sin(rad) * 480), radius: 310)),
      );
      // Libellé du secteur en bordure extérieure
      final tp = TextPainter(
        text: TextSpan(
          text: s.label.toUpperCase(),
          style: TextStyle(color: sCol, fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: 1.6),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final lx = center + cos(rad) * 945 - tp.width / 2;
      final ly = center + sin(rad) * 945 - tp.height / 2;
      tp.paint(canvas, Offset(lx, ly));
    }

    // Liens entre nœuds (sans doublon)
    final drawn = <String>{};
    for (final a in constellationTree) {
      final aOwned = unlocked.contains(a.id);
      final pa = Offset(center + a.x, center + a.y);
      for (final bId in a.neighbors) {
        final key = a.id.compareTo(bId) < 0 ? '${a.id}|$bId' : '$bId|${a.id}';
        if (!drawn.add(key)) continue;
        final b = constellationNodeById(bId);
        if (b == null) continue;
        final bOwned = unlocked.contains(b.id);
        final pb = Offset(center + b.x, center + b.y);
        if (aOwned && bOwned) {
          final col = Color.lerp(Color(a.sector.colorValue), Color(b.sector.colorValue), 0.5)!;
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = col.withValues(alpha: 0.35)
              ..strokeWidth = 7
              ..strokeCap = StrokeCap.round,
          );
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = col
              ..strokeWidth = 2.6
              ..strokeCap = StrokeCap.round,
          );
        } else if (aOwned || bOwned) {
          final target = aOwned ? b : a;
          final col = Color(target.sector.colorValue);
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = col.withValues(alpha: 0.35 + pulse * 0.40)
              ..strokeWidth = 2.6
              ..strokeCap = StrokeCap.round,
          );
        } else {
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = const Color(0x557D93CF)
              ..strokeWidth = 1.6,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationEdgesPainter old) => old.pulse != pulse || old.unlocked != unlocked;
}

// ---------------------------------------------------------------------------
// 4. CABANE DES COMPAGNONS (sprites détourés sur le pont en bois)
// ---------------------------------------------------------------------------
class _CompanionsScreen extends StatefulWidget {
  const _CompanionsScreen({required this.player});
  final Player player;

  @override
  State<_CompanionsScreen> createState() => _CompanionsScreenState();
}

class _CompanionsScreenState extends State<_CompanionsScreen> with TickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();
  Mascot _view = Mascot.mouette;

  /// La scène d'adoption, et l'instant déjà joué.
  late final AnimationController _adopt = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))..addListener(_adoptTick);
  double _adoptAt = 0;

  void _adoptTick() {
    final t = _adopt.value * AdoptShow.length;
    AdoptShow.sounds(context, _adoptAt, t);
    if (_adoptAt < 1.4 && t >= 1.4) {
      final size = MediaQuery.sizeOf(context);
      Fx.at(context, Offset(size.width / 2, size.height * .28), (s, p) => s.confetti(p, 55));
    }
    _adoptAt = t;
  }

  @override
  void initState() {
    super.initState();
    _view = widget.player.activeMascot ?? Mascot.mouette;
  }

  @override
  void dispose() {
    _anim.dispose();
    _adopt.dispose();
    super.dispose();
  }

  static String _spritePath(Mascot m) => 'assets/sprites/mascots/${m.name}.webp';

  /// Toujours 5 étoiles : chaque tranche de 5 niveaux les repeint une par une avec la teinte suivante.
  static const List<Color> _starTints = [Sea.gold, Color(0xFFFF8A1F), Color(0xFFE53935), Color(0xFFD0207A), Color(0xFF8E3FD6)];

  static Color _mascotStarColor(int lv, int i) {
    if (lv <= i) return const Color(0x337D4E24);
    return _starTints[min((lv - 1 - i) ~/ 5, _starTints.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Column(children: [
      _topBar(context, tr('Compagnons', 'Companions')),
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(children: [
            // Ciel + coucher de soleil + pont en bois
            Positioned.fill(
              child: CustomPaint(painter: _CompanionStagePainter()),
            ),
            ListenableBuilder(
              listenable: p,
              builder: (context, _) {
                final lv = p.mascotLevel(_view);
                final unlocked = p.ascensions >= _view.ascensions;
                final active = p.activeMascots.contains(_view);
                return Column(children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Le compagnon est posé sur son socle, et rapetisse avec lui sur les petits écrans.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: 250,
                          height: 340,
                          child: Stack(alignment: Alignment.topCenter, children: [
                            Positioned(bottom: 0, child: Image.asset('assets/sprites/town/socle.webp', width: 230)),
                            Positioned(
                              top: 0,
                              child: AnimatedBuilder(
                      animation: _anim,
                      builder: (_, child) {
                        // Il respire, les pieds sur le socle.
                        final t = _anim.value * 2 * pi;
                        return Transform.scale(
                          alignment: Alignment.bottomCenter,
                          scaleY: 1 + sin(t) * 0.02,
                          scaleX: 1 - sin(t) * 0.01,
                          child: child,
                        );
                      },
                      child: Stack(alignment: Alignment.center, children: [
                        Container(
                          width: 210,
                          height: 210,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                active ? const Color(0x77FFE082) : const Color(0x55FFFFFF),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        AdoptShow(
                          anim: _adopt,
                          kind: switch (_view) { Mascot.phoque || Mascot.cachalot || Mascot.narval => 0, Mascot.crabe || Mascot.pieuvre => 1, _ => 2 },
                          child: SizedBox(
                          width: 220,
                          height: 220,
                          child: ColorFiltered(
                            colorFilter: unlocked
                                ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                : const ColorFilter.mode(Color(0xBB1C2B33), BlendMode.srcATop),
                            child: Image.asset(
                              _spritePath(_view),
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => _mascotFallback(_view, 110),
                            ),
                          ),
                        ),
                        ),
                        if (!unlocked)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0D1B2A),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white54, width: 2),
                            ),
                            child: const Icon(Icons.lock_rounded, color: Colors.white, size: 32),
                          ),
                      ]),
                    ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    BuyFx(
                      // Une clé par compagnon : passer de l'un à l'autre n'est pas un achat.
                      key: ValueKey(_view),
                      level: lv,
                      stampAt: Mascot.maxLevel,
                      stamp: 'MAX',
                      soft: true,
                      sound: false,
                      inset: const EdgeInsets.symmetric(horizontal: 24),
                      radius: 22,
                      child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                      decoration: BoxDecoration(
                        color: const Color(0xF5FFF8EA),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: active ? Sea.gold : const Color(0xFF7D4E24), width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 5))],
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_view.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 23)),
                          if (active) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: Sea.teal, borderRadius: BorderRadius.circular(8)),
                              child: Text(tr('Actif', 'Active'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            ),
                          ],
                        ]),
                        const SizedBox(height: 4),
                        FitText(
                          unlocked ? _view.descriptionAt(lv) : tr('Débloqué à l\'Ascension\u00A0${_view.ascensions}', 'Unlocked at Ascension\u00A0${_view.ascensions}'),
                          lines: 4,
                          align: TextAlign.center,
                          style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var i = 0; i < 5; i++)
                            Icon(Icons.star_rounded, color: _mascotStarColor(lv, i), size: 26),
                        ]),
                        const SizedBox(height: 10),
                        SizedBox(height: 48, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          // Deux places fixes : adopter ou finir d'améliorer ne déplace aucun bouton.
                          Expanded(child: lv == 0 ? const SizedBox() : Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: PopButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: active ? Sea.teal : const Color(0xFF607D8B),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                Feel.play(Sfx.clic);
                                p.selectMascot(_view);
                              },
                              icon: Icon(active ? Icons.check_circle_rounded : Icons.sailing_rounded, size: 18),
                              label: FittedBox(fit: BoxFit.scaleDown, child: Text(active ? tr('Embarqué', 'Aboard') : tr('Embarquer', 'Take aboard'), style: const TextStyle(fontWeight: FontWeight.w900))),
                            ))),
                          Expanded(key: ValueKey(_view), child: !unlocked ? const SizedBox() : lv >= Mascot.maxLevel ? const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: MaxButton(height: 40)) : Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: HoldToRepeat(
                              can: () => p.mascotLevel(_view) < Mascot.maxLevel && p.gold >= p.mascotCost(_view) && (p.mascotNacre(_view) <= 0 || p.blackNacre >= p.mascotNacre(_view)),
                              act: () {
                                Feel.play(Sfx.pieces);
                                final first = p.mascotLevel(_view) == 0;
                                p.buyOrUpgradeMascot(_view);
                                if (first && p.mascotLevel(_view) > 0) {
                                  _adoptAt = 0;
                                  _adopt.forward(from: 0);
                                }
                              },
                              builder: (onTap) => PopButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: Sea.coral, foregroundColor: Colors.white),
                              onPressed: onTap,
                              icon: const GameIcon('coin', size: 18),
                              label: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(
                                  tr('${lv == 0 ? 'Adopter' : 'Niv. ${lv + 1}'} / ${_fmt(p.mascotCost(_view))}', '${lv == 0 ? 'Adopt' : 'Lv. ${lv + 1}'} / ${_fmt(p.mascotCost(_view))}'),
                                  style: const TextStyle(fontWeight: FontWeight.w900),
                                ),
                                if (p.mascotNacre(_view) > 0) ...[
                                  const SizedBox(width: 5),
                                  const GameIcon('black_nacre', size: 16),
                                  const SizedBox(width: 2),
                                  Text('${p.mascotNacre(_view)}', style: const TextStyle(fontWeight: FontWeight.w900)),
                                ],
                              ])),
                              ),
                            ))),
                        ])),
                      ]),
                    ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  child: Row(children: [
                    for (final m in Mascot.values)
                      SizedBox(
                        width: 82,
                        child: GestureDetector(
                          onTap: () {
                            Feel.play(Sfx.clic);
                            _adopt.reset();
                            setState(() => _view = m);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                            decoration: BoxDecoration(
                              color: _view == m ? const Color(0xFFFFF8E1) : const Color(0xCC5D3A1E),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: p.activeMascots.contains(m) ? Sea.gold : (_view == m ? const Color(0xFF7D4E24) : Colors.white30),
                                width: p.activeMascots.contains(m) ? 3 : 2,
                              ),
                              boxShadow: _view == m ? const [BoxShadow(color: Color(0x55FFD54F), blurRadius: 8)] : null,
                            ),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              SizedBox(
                                width: 48,
                                height: 48,
                                child: ColorFiltered(
                                  colorFilter: p.ascensions >= m.ascensions
                                      ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                      : const ColorFilter.mode(Color(0xAA263238), BlendMode.srcATop),
                                  child: Image.asset(
                                    _spritePath(m),
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) => _mascotFallback(m, 34),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  m.label,
                                  style: TextStyle(color: _view == m ? Sea.ink : Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                                ),
                              ),
                              Text(
                                p.ascensions >= m.ascensions ? tr('niv. ${p.mascotLevel(m)}', 'lv. ${p.mascotLevel(m)}') : 'A${m.ascensions}',
                                style: TextStyle(color: _view == m ? Sea.inkSoft : Colors.white70, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ]),
      ),
      ),
    ]);
  }

  Widget _mascotFallback(Mascot m, double size) {
    final (icon, col) = switch (m) {
      Mascot.mouette => (Icons.air_rounded, const Color(0xFF90CAF9)),
      Mascot.phoque => (Icons.waves_rounded, const Color(0xFF4FC3F7)),
      Mascot.crabe => (Icons.monetization_on_rounded, const Color(0xFFFFB74D)),
      Mascot.dragonnet => (Icons.local_fire_department_rounded, const Color(0xFFFF8A65)),
      Mascot.narval => (Icons.diamond_rounded, const Color(0xFF80DEEA)),
      Mascot.pieuvre => (Icons.auto_awesome_rounded, const Color(0xFFCE93D8)),
      Mascot.cachalot => (Icons.water_rounded, const Color(0xFF5C6BC0)),
      Mascot.ophthalmosaure => (Icons.visibility_rounded, const Color(0xFF26A69A)),
      Mascot.salamandre => (Icons.whatshot_rounded, const Color(0xFFFF7043)),
      Mascot.ouroboros => (Icons.all_inclusive_rounded, const Color(0xFFAB47BC)),
    };
    return Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [col, Color.lerp(col, Colors.black, 0.35)!],
          ),
          border: Border.all(color: Colors.white70, width: 2),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.56),
      ),
    );
  }
}

class _CompanionStagePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Ciel chaleureux de fin d'après-midi
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B7FA3), Color(0xFF7EC8D9), Color(0xFFF6C68B), Color(0xFFE79E61)],
          stops: [0.0, 0.42, 0.66, 0.72],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    // Mer au loin
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.50, w, h * 0.14),
      Paint()..color = const Color(0xFF226F8E),
    );
    // Reflets dorés sur l'eau
    final reflP = Paint()..color = const Color(0x55FFF0B8);
    for (var i = 0; i < 6; i++) {
      final y = h * 0.52 + i * 10;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w * 0.5, y), width: 130 - i * 12.0, height: 3.5), const Radius.circular(3)), reflP);
    }
    // Pont en bois du port
    final deckTop = h * 0.59;
    canvas.drawRect(
      Rect.fromLTWH(0, deckTop, w, h - deckTop),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFB77B46), Color(0xFF8C5327), Color(0xFF633717)],
        ).createShader(Rect.fromLTWH(0, deckTop, w, h - deckTop)),
    );
    final plankP = Paint()
      ..color = const Color(0x443E200B)
      ..strokeWidth = 2;
    for (var i = 0; i < 12; i++) {
      final py = deckTop + i * ((h - deckTop) / 10);
      canvas.drawLine(Offset(0, py), Offset(w, py), plankP);
    }
    // Rambarde & cordage
    canvas.drawRect(Rect.fromLTWH(0, deckTop - 8, w, 10), Paint()..color = const Color(0xFF6E401C));
    canvas.drawLine(Offset(0, deckTop - 8), Offset(w, deckTop - 8), Paint()..color = const Color(0xFFCE9A66)..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 5. PLACE DU MARCHAND & MONUMENTS (étal illustré + parchemins)
// ---------------------------------------------------------------------------
class _MonumentsScreen extends StatelessWidget {
  const _MonumentsScreen({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final builtCount = p.monuments.length;
        final totalCount = Monument.values.length;
        return Column(children: [
          _topBar(
            context,
            'Monuments',
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: builtCount == totalCount ? Sea.rare : Sea.teal,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                tr('$builtCount/$totalCount bâtis', '$builtCount/$totalCount built'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
              children: [
                for (final m in Monument.values) ...[
                  _MonumentCard(player: p, monument: m),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ]);
      },
    );
  }
}

/// Ouvre le menu dédié du Bathyscaphe des Abysses (disponible à partir de P10).
Future<void> showBathyscapheSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  player.markBathyscapheSeen();
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.84,
      child: _BathyscapheScreen(player: player),
    ),
  );
}

class _BathyscapheScreen extends StatefulWidget {
  const _BathyscapheScreen({required this.player});
  final Player player;

  @override
  State<_BathyscapheScreen> createState() => _BathyscapheScreenState();
}

class _BathyscapheScreenState extends State<_BathyscapheScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  final _subKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _triggerUnlockAnim(int newStage) {
    final box = _subKey.currentContext?.findRenderObject() as RenderBox?;
    final size = MediaQuery.sizeOf(context);
    final label = switch (newStage) {
      5 => tr('Forge des Reliques', 'Relic Forge'),
      6 => tr('La fosse infinie', 'The Endless Pit'),
      _ => Player.worldNames[(newStage - 1).clamp(0, Player.worldNames.length - 1)],
    };
    showBathyShow(
      context,
      level: newStage,
      from: box?.localToGlobal(box.size.center(Offset.zero)) ?? Offset(size.width / 2, size.height * .35),
      world: label,
    );
  }

  Widget _reqRow({
    required bool ok,
    required String label,
    required String value,
    String? icon,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE8F5E9) : const Color(0xFFFFF3E0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ok ? const Color(0xFF66BB6A) : const Color(0xFFFFB74D),
          width: 1.5,
        ),
      ),
      child: Row(children: [
        Icon(
          ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: ok ? const Color(0xFF2E7D32) : const Color(0xFFE65100),
          size: 18,
        ),
        const SizedBox(width: 8),
        if (icon != null) ...[
          GameIcon(icon, size: 16),
          const SizedBox(width: 5),
        ],
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: ok ? const Color(0xFF2E7D32) : const Color(0xFFBF360C),
            fontWeight: FontWeight.w900,
            fontSize: 12.5,
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.player,
      builder: (context, _) {
        final p = widget.player;
        final stage = p.bathyscapheStage;
        const maxStage = 6;
        final maxed = stage >= maxStage;
        final nextAsc = maxed ? 0 : bathyscapheMinAsc[stage];
        final nextGold = maxed ? 0.0 : bathyscapheGoldCosts[stage];
        final nextScales = maxed ? 0 : bathyscapheScaleCosts[stage];
        final nextPearls = maxed ? 0 : bathyscaphePearlCosts[stage];
        final nextNacre = maxed ? 0 : bathyscapheNacreCosts[stage];
        final wallet = maxed
            ? 0.0
            : switch (stage) { 0 => p.gold0, 1 => p.gold2, 2 => p.gold3, _ => p.gold4 };
        final goldWorldNum = switch (stage) { 0 => 1, 1 => 2, 2 => 3, _ => 4 };
        final (bDone, bNeed, needApex) = maxed ? (0, 0, false) : p.abyssBossProgress(stage);
        final canBuy = p.canBuyBathyscaphe();
        final worldLabel = stage < 4 ? Player.worldNames[stage] : '';
        final depthMeters = min(stage, 4) * 1000;
        final stageShort = ['M1', 'M2', 'M3', 'M4', tr('Forge', 'Forge'), tr('Fosse', 'Pit')];

        return Column(children: [
          Padding(
            // À gauche, la place de la croix.
            padding: const EdgeInsets.fromLTRB(38, 8, 12, 6),
            child: Row(children: [
              const GameIcon('bathyscaphe', size: 28),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    tr('Bathyscaphe des Abysses', 'Bathyscaphe of the Abyss'),
                    style: TextStyle(color: Sea.ink, fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    tr('Ouvre les abysses, la Forge et La fosse infinie.', 'Opens the Abyss, the Forge and The Endless Pit.'),
                    style: TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF4527A0),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  tr('Niv. $stage/$maxStage', 'Lv. $stage/$maxStage'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                ),
              ),
            ]),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 16),
              children: [
                // Cuve animée : le bathyscaphe flotte doucement et descend selon son niveau (0 → 4000 m+).
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 190,
                    child: AnimatedBuilder(
                      animation: _anim,
                      builder: (context, _) {
                        final t = _anim.value;
                        final bob = sin(t * 2 * pi) * 7.0;
                        final tilt = cos(t * 2 * pi) * 0.04;
                        final targetFrac = 0.14 + (min(stage, 4) / 4.0) * 0.56;
                        return Stack(fit: StackFit.expand, children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0xFF4FC3F7),
                                  Color(0xFF0288D1),
                                  Color(0xFF01579B),
                                  Color(0xFF1A237E),
                                  Color(0xFF0D0B2B),
                                ],
                              ),
                            ),
                          ),
                          // Lignes de profondeur.
                          for (var i = 1; i <= 4; i++)
                            Positioned(
                              left: 10,
                              right: 10,
                              top: 190.0 * (0.14 + (i / 4.0) * 0.66),
                              child: Row(children: [
                                Text(
                                  '${i * 500} m',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: i <= stage ? 0.85 : 0.35),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Container(
                                    height: 1,
                                    color: Colors.white.withValues(alpha: i <= stage ? 0.35 : 0.12),
                                  ),
                                ),
                              ]),
                            ),
                          // Bulles qui montent en continu.
                          for (var i = 0; i < 9; i++)
                            Builder(builder: (_) {
                              final bt = (t + i * 0.113) % 1.0;
                              final bx = 36.0 + (i * 39) % 260;
                              final by = 185.0 * (1.0 - bt);
                              final r = 3.0 + (i % 3) * 2.2;
                              return Positioned(
                                left: bx,
                                top: by,
                                child: Container(
                                  width: r * 2,
                                  height: r * 2,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: (1.0 - bt) * 0.35),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: (1.0 - bt) * 0.55),
                                      width: 1,
                                    ),
                                  ),
                                ),
                              );
                            }),
                          // Bathyscaphe animé qui flotte.
                          AnimatedAlign(
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeInOutCubic,
                            alignment: Alignment(0, -1.0 + targetFrac * 2.0),
                            child: Transform.translate(
                              offset: Offset(0, bob),
                              child: Transform.rotate(
                                angle: tilt,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF80DEEA).withValues(alpha: 0.45),
                                        blurRadius: 18,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Image.asset(bathyArt(stage), key: _subKey, width: 104, height: 92, fit: BoxFit.contain, gaplessPlayback: true),
                                ),
                              ),
                            ),
                          ),
                          // Badge profondeur actuelle.
                          Positioned(
                            right: 10,
                            top: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0x88000000),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white30),
                              ),
                              child: Text(
                                stage >= 6
                                    ? tr('Profondeur : ∞', 'Depth: ∞')
                                    : stage >= 4
                                        ? tr('Profondeur max : 4000 m', 'Max depth: 4000 m')
                                        : tr('Profondeur : $depthMeters m', 'Depth: $depthMeters m'),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12),
                              ),
                            ),
                          ),
                        ]);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Aperçu des 6 niveaux.
                Row(
                  children: [
                    for (var i = 0; i < maxStage; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: i < stage
                                ? const Color(0xFFE8F5E9)
                                : (i == stage ? const Color(0xFFEDE7F6) : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: i < stage
                                  ? const Color(0xFF43A047)
                                  : (i == stage ? const Color(0xFF5E35B1) : const Color(0xFFCBD5E1)),
                              width: i == stage ? 2 : 1.2,
                            ),
                          ),
                          child: Column(children: [
                            Icon(
                              i < stage ? Icons.check_circle_rounded : Icons.lock_rounded,
                              size: 15,
                              color: i < stage
                                  ? const Color(0xFF2E7D32)
                                  : (i == stage ? const Color(0xFF4527A0) : const Color(0xFF94A3B8)),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${i + 1}',
                              style: TextStyle(
                                color: i < stage
                                    ? const Color(0xFF2E7D32)
                                    : (i == stage ? const Color(0xFF4527A0) : const Color(0xFF64748B)),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                stageShort[i],
                                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (maxed)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF43A047), width: 2),
                    ),
                    child: Text(
                      tr('Bathyscaphe complet ! Les Abysses, la Forge des Reliques et La fosse infinie sont ouverts.',
                          'Bathyscaphe complete! The Abyss, Relic Forge and The Endless Pit are open.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Sea.border, width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('Prochaine amélioration : Niveau ${stage + 1}', 'Next upgrade: Level ${stage + 1}'),
                          style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          switch (stage) {
                            4 => tr('Débloque la Forge des Reliques (3 pièces permanentes)', 'Unlocks the Relic Forge (3 permanent parts)'),
                            5 => tr('Débloque La fosse infinie (sans limite de profondeur)', 'Unlocks The Endless Pit (endless depth)'),
                            _ => tr('Ouvre $worldLabel de 2000 à 4000 m', 'Opens ${worldLabel.replaceFirst('The ', 'the ')} from 2000 to 4000 m'),
                          },
                          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        Text(
                          tr('Obligatoire pour passer à l\'ascension ${nextAsc + 1}', 'Required to reach ascension ${nextAsc + 1}'),
                          style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        _reqRow(
                          ok: p.ascensions >= nextAsc,
                          label: 'Ascensions',
                          value: '${p.ascensions} / $nextAsc',
                        ),
                        _reqRow(
                          ok: bDone >= bNeed,
                          label: switch (stage) {
                            1 => tr('Boss vaincus, monde 1 profond', 'Bosses beaten, deep world 1'),
                            2 => tr('Boss Apex vaincus, tous les mondes', 'Apex bosses beaten, all worlds'),
                            3 => tr('Boss Apex vaincus, monde 3 profond', 'Apex bosses beaten, deep world 3'),
                            4 => tr('Défilé normal 16/16 (4 mondes)', 'Normal gauntlet 16/16 (4 worlds)'),
                            5 => tr('Défilé Apex 16/16 (4 mondes)', 'Apex gauntlet 16/16 (4 worlds)'),
                            _ => tr('Boss vaincus, tous les mondes', 'Bosses beaten, all worlds'),
                          },
                          value: '$bDone / $bNeed',
                        ),
                        if (bDone < bNeed)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                            child: Text(
                              switch (stage) {
                                4 => tr('Réussis le Défilé normal (16/16) dans chacun des 4 mondes.', 'Clear the normal Gauntlet (16/16) in all 4 worlds.'),
                                5 => tr('Réussis le Défilé Apex (16/16) dans chacun des 4 mondes.', 'Clear the Apex Gauntlet (16/16) in all 4 worlds.'),
                                _ => needApex
                                    ? tr('Tous dans la même ascension, en mode Apex (« Préparer la plongée »).', 'All in the same ascension, in Apex mode ("Prepare the dive").')
                                    : tr('Tous dans la même ascension.', 'All in the same ascension.'),
                              },
                              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                        _reqRow(
                          ok: wallet >= nextGold,
                          icon: 'coin',
                          label: tr('Or du monde $goldWorldNum', 'World $goldWorldNum gold'),
                          value: '${_fmt(wallet)} / ${_fmt(nextGold)}',
                        ),
                        _reqRow(
                          ok: p.scales >= nextScales,
                          icon: 'scale',
                          label: tr('Écailles', 'Scales'),
                          value: '${_fmt(p.scales)} / ${_fmt(nextScales)}',
                        ),
                        _reqRow(
                          ok: p.pearls >= nextPearls,
                          icon: 'pearl',
                          label: tr('Perles', 'Pearls'),
                          value: '${_fmt(p.pearls)} / ${_fmt(nextPearls)}',
                        ),
                        if (nextNacre > 0)
                          _reqRow(
                            ok: p.blackNacre >= nextNacre,
                            icon: 'black_nacre',
                            label: tr('Nacre noire', 'Black nacre'),
                            value: '${_fmt(p.blackNacre)} / ${_fmt(nextNacre)}',
                          ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: PopButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: canBuy ? Sea.coral : const Color(0x6678909C),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: canBuy
                                ? () {
                                    if (p.buyBathyscaphe()) {
                                      _triggerUnlockAnim(p.bathyscapheStage);
                                    }
                                  }
                                : null,
                            child: Text(
                              canBuy
                                  ? tr('Améliorer au niveau ${stage + 1}', 'Upgrade to level ${stage + 1}')
                                  : tr('Conditions non remplies', 'Requirements not met'),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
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
        ]);
      },
    );
  }
}

class _MonumentCard extends StatelessWidget {
  const _MonumentCard({required this.player, required this.monument});
  final Player player;
  final Monument monument;

  static String _assetPath(Monument m) => switch (m) {
        Monument.phareOr => 'assets/ui/monument_phare.webp',
        Monument.statueKraken => 'assets/ui/monument_kraken.webp',
        Monument.observatoire => 'assets/ui/monument_observatoire.webp',
        Monument.grandQuai => 'assets/ui/monument_quai.webp',
      };

  @override
  Widget build(BuildContext context) {
    final lv = player.monumentLevel(monument);
    final built = lv > 0;
    final maxed = lv >= Monument.maxStars;
    final cost = player.monumentUpgradeCost(monument);
    final nacre = player.monumentUpgradeNacre(monument);
    final canBuy = !maxed && player.gold >= cost && (nacre <= 0 || player.blackNacre >= nacre);
    final tint = switch (monument) {
      Monument.phareOr => const Color(0xFF1E88E5),
      Monument.statueKraken => const Color(0xFF7B1FA2),
      Monument.observatoire => const Color(0xFF283593),
      Monument.grandQuai => const Color(0xFF00838F),
    };
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: built
              ? const [Color(0xFFFFFBE0), Color(0xFFFFE7A0)]
              : const [Color(0xFFFFFFFF), Color(0xFFF0F6F8)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: built ? Sea.gold : tint.withValues(alpha: 0.45), width: built ? 3.2 : 2.2),
        boxShadow: [
          BoxShadow(
            color: built ? const Color(0x44FFB300) : const Color(0x1E0E3B4A),
            blurRadius: built ? 16 : 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            // Grande vitrine visuelle du monument
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: built
                      ? const [Color(0xFFFFF8D6), Color(0xFFFFE082)]
                      : [tint.withValues(alpha: 0.14), tint.withValues(alpha: 0.04)],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: built ? Sea.gold : tint.withValues(alpha: 0.25), width: 2),
              ),
              child: Image.asset(
                _assetPath(monument),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => CustomPaint(painter: _MonumentArtPainter(monument, built: built)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FitText(
                    monument.label,
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18, height: 1.15),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: built ? Sea.teal : Sea.inkSoft, borderRadius: BorderRadius.circular(9)),
                    child: Text(tr('Niv. $lv/${Monument.maxStars}', 'Lv. $lv/${Monument.maxStars}'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11.5)),
                  ),
                  const SizedBox(height: 6),
                  FitText(
                    monument.descriptionAt(lv),
                    lines: 2,
                    style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700, height: 1.25),
                  ),
                  const SizedBox(height: 8),
                  if (maxed)
                    const SizedBox(height: 38, child: MaxButton(height: 36))
                  else
                    SizedBox(
                      height: 38,
                      width: double.infinity,
                      child: HoldToRepeat(
                        can: () =>
                            player.monumentLevel(monument) < Monument.maxStars &&
                            player.gold >= player.monumentUpgradeCost(monument) &&
                            player.blackNacre >= player.monumentUpgradeNacre(monument),
                        act: () {
                          Feel.play(Sfx.legendaire);
                          player.buyMonument(monument);
                        },
                        builder: (onTap) => PopButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: canBuy ? Sea.coral : const Color(0x5578909C),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        ),
                        onPressed: onTap,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(built ? tr('Niveau ${lv + 1}  ', 'Level ${lv + 1}  ') : tr('Bâtir  ', 'Build  '), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
                            const GameIcon('coin', size: 17),
                            const SizedBox(width: 4),
                            Text(_fmt(cost), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                            if (nacre > 0) ...[
                              const SizedBox(width: 6),
                              const GameIcon('black_nacre', size: 14),
                              const SizedBox(width: 2),
                              Text('$nacre', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                            ],
                          ]),
                        ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonumentArtPainter extends CustomPainter {
  const _MonumentArtPainter(this.m, {required this.built});
  final Monument m;
  final bool built;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h / 2);
    // Cercle de fond pastel
    final bg = switch (m) {
      Monument.phareOr => const Color(0xFFE3F2FD),
      Monument.statueKraken => const Color(0xFFF3E5F5),
      Monument.observatoire => const Color(0xFF263257),
      Monument.grandQuai => const Color(0xFFE0F7FA),
    };
    canvas.drawCircle(c, min(w, h) * 0.47, Paint()..color = bg);
    if (built) {
      canvas.drawCircle(c, min(w, h) * 0.47, Paint()..color = const Color(0x33FFD54F));
    }
    switch (m) {
      case Monument.phareOr:
        // Faisceau lumineux
        final beam = Path()
          ..moveTo(c.dx + 4, c.dy - 14)
          ..lineTo(c.dx + 28, c.dy - 24)
          ..lineTo(c.dx + 28, c.dy - 4)
          ..close();
        canvas.drawPath(beam, Paint()..color = const Color(0xAAFFD54F));
        // Tour rayée
        final tower = Path()
          ..moveTo(c.dx - 11, c.dy + 20)
          ..lineTo(c.dx - 7, c.dy - 12)
          ..lineTo(c.dx + 7, c.dy - 12)
          ..lineTo(c.dx + 11, c.dy + 20)
          ..close();
        canvas.drawPath(tower, Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(c.dx - 9, c.dy + 2, 18, 8), Paint()..color = const Color(0xFFD32F2F));
        canvas.drawRect(Rect.fromLTWH(c.dx - 7, c.dy - 10, 14, 6), Paint()..color = const Color(0xFFD32F2F));
        // Lanterne
        canvas.drawCircle(c + const Offset(0, -14), 5, Paint()..color = const Color(0xFFFFD54F));
        canvas.drawPath(Path()..moveTo(c.dx - 8, c.dy - 16)..lineTo(c.dx, c.dy - 24)..lineTo(c.dx + 8, c.dy - 16)..close(), Paint()..color = const Color(0xFFB71C1C));
      case Monument.statueKraken:
        // Socle pierre
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 16), width: 32, height: 12), const Radius.circular(3)), Paint()..color = const Color(0xFF90A4AE));
        // Tête kraken
        canvas.drawOval(Rect.fromCenter(center: c + const Offset(0, -4), width: 22, height: 26), Paint()..color = const Color(0xFF7B1FA2));
        // Tentacules
        final tp = Paint()..color = const Color(0xFF9C27B0)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(-13, 8), width: 16, height: 14), 0.2, 2.5, false, tp);
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(13, 8), width: 16, height: 14), 0.4, 2.5, false, tp);
        // Yeux
        canvas.drawCircle(c + const Offset(-4, -3), 2.5, Paint()..color = const Color(0xFFFFEB3B));
        canvas.drawCircle(c + const Offset(4, -3), 2.5, Paint()..color = const Color(0xFFFFEB3B));
        // Couronne
        canvas.drawPath(Path()..moveTo(c.dx - 7, c.dy - 15)..lineTo(c.dx - 5, c.dy - 22)..lineTo(c.dx, c.dy - 17)..lineTo(c.dx + 5, c.dy - 22)..lineTo(c.dx + 7, c.dy - 15)..close(), Paint()..color = const Color(0xFFFFD54F));
      case Monument.observatoire:
        // Lune & étoiles
        canvas.drawCircle(c + const Offset(14, -14), 6, Paint()..color = const Color(0xFFFFE082));
        canvas.drawCircle(c + const Offset(-14, -14), 2, Paint()..color = Colors.white);
        // Dôme
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(0, 6), width: 38, height: 36), pi, pi, true, Paint()..color = const Color(0xFF90CAF9));
        canvas.drawRect(Rect.fromCenter(center: c + const Offset(0, 14), width: 40, height: 16), Paint()..color = const Color(0xFFCFD8DC));
        // Télescope
        canvas.drawLine(c + const Offset(2, -4), c + const Offset(16, -10), Paint()..color = const Color(0xFFFFB300)..strokeWidth = 5..strokeCap = StrokeCap.round);
      case Monument.grandQuai:
        // Mer
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(0, 14), width: 52, height: 22), 0, pi, true, Paint()..color = const Color(0xFF0288D1));
        // Planches & poteaux
        canvas.drawRect(Rect.fromCenter(center: c + const Offset(0, 6), width: 46, height: 7), Paint()..color = const Color(0xFF8D5524));
        for (final dx in const [-16.0, 0.0, 16.0]) {
          canvas.drawRect(Rect.fromCenter(center: c + Offset(dx, 12), width: 5, height: 16), Paint()..color = const Color(0xFF5D3A1A));
        }
        // Drapeaux
        canvas.drawLine(c + const Offset(-14, 2), c + const Offset(-14, -18), Paint()..color = const Color(0xFF5D3A1A)..strokeWidth = 2.5);
        canvas.drawPath(Path()..moveTo(c.dx - 13, c.dy - 18)..lineTo(c.dx + 2, c.dy - 13)..lineTo(c.dx - 13, c.dy - 8)..close(), Paint()..color = Sea.coral);
        canvas.drawCircle(c + const Offset(14, -2), 5, Paint()..color = const Color(0xFFFFD54F));
    }
  }

  @override
  bool shouldRepaint(covariant _MonumentArtPainter old) => old.m != m || old.built != built;
}

// ---------------------------------------------------------------------------
// 6. AUTEL DES ABYSSES (Plongées maudites & Boss Apex)
// ---------------------------------------------------------------------------
class _AltarPanel extends StatelessWidget {
  const _AltarPanel({required this.player});
  final Player player;

  static String _curseIcon(Curse c) => switch (c) {
        Curse.nuitNoire => 'curse_nuit',
        Curse.eauxDechainees => 'curse_eaux',
        Curse.sansFilet => 'curse_filet',
        Curse.pressionMortelle => 'curse_pression',
      };

  static List<String> _rewardsOf(Curse c) => switch (c) {
        Curse.nuitNoire => [tr('+40 % écailles', '+40% scales'), tr('+40 % variantes', '+40% variants')],
        Curse.eauxDechainees => [tr('+50 % or', '+50% gold'), tr('+50 % XP', '+50% XP')],
        Curse.sansFilet => [tr('+50 % perles boss & coffres', '+50% boss pearls & chests')],
        Curse.pressionMortelle => [tr('+75 % poissons rares+', '+75% rare+ fish')],
      };

  @override
  Widget build(BuildContext context) {
    final p = player;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final ok = p.ascensions >= 6;
        return Padding(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < Curse.values.length; i++) ...[
                Builder(builder: (_) {
                  final c = Curse.values[i];
                  final on = p.activeCurses.contains(c);
                  return GestureDetector(
                    onTap: ok
                        ? () {
                            Feel.play(Sfx.clic);
                            p.toggleCurse(c);
                          }
                        : null,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                      decoration: Sea.row(i).copyWith(
                        border: Border.all(
                          color: on ? Sea.teal : (i.isEven ? Sea.rowABorder : Sea.rowBBorder),
                          width: on ? 2.6 : 2,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: on ? Sea.teal : const Color(0xFFDCEEEF),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(child: GameIcon(_curseIcon(c), size: 34)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                const SizedBox(height: 2),
                                Text(
                                  c.penalty,
                                  style: const TextStyle(color: Color(0xFFC6472B), fontWeight: FontWeight.w700, fontSize: 12.5),
                                ),
                                for (final r in _rewardsOf(c))
                                  Text(
                                    r,
                                    style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w800, fontSize: 12.5),
                                  ),
                              ],
                            ),
                          ),
                          if (ok)
                            Switch(
                              value: on,
                              onChanged: (_) {
                                Feel.play(Sfx.clic);
                                p.toggleCurse(c);
                              },
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.only(right: 8),
                              child: Icon(Icons.lock_rounded, color: Sea.inkSoft, size: 20),
                            ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
              // Mode Boss Apex
              Builder(builder: (_) {
                final unlocked = p.canToggleApex;
                final ascOk = p.ascensions >= 7;
                final (cDone, cNeed) = p.apexClassicProgressIn(p.world);
                return Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: Sea.row(0, rare: p.apexMode),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: !unlocked
                              ? const Color(0xFFCFD8DC)
                              : (p.apexMode ? Sea.rare : const Color(0xFFFFE5B8)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          unlocked ? Icons.local_fire_department_rounded : Icons.lock_rounded,
                          color: !unlocked ? const Color(0xFF546E7A) : (p.apexMode ? Colors.white : Sea.rareShadow),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Boss Apex', 'Apex bosses'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                            Text(
                              unlocked
                                  ? tr('+150 % d\'or, d\'XP et de nacre, +${Player.apexBossPearls} perles. Ni Seconde chance ni carte pendant le combat. Encore ${p.apexRemaining} sur ${p.apexTotal}.', '+150% gold, XP and nacre, +${Player.apexBossPearls} pearls. No Second Chance or cards during the fight. ${p.apexRemaining} of ${p.apexTotal} left.')
                                  : (!ascOk
                                      ? tr('À partir de l\'ascension 7', 'From ascension 7')
                                      : tr('Bats tous les boss du monde ($cDone/$cNeed)', 'Beat every boss in this world ($cDone/$cNeed)')),
                              style: const TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      if (unlocked)
                        Switch(
                          value: p.apexMode,
                          onChanged: (_) => p.toggleApex(),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.only(right: 10),
                          child: Icon(Icons.lock_rounded, color: Color(0xFF78909C), size: 22),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }
}
