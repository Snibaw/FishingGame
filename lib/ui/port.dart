import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/features.dart';
import '../data/fleet.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'fx.dart' show drawPendingCards, CardFace, LivelyCard;
import 'sheets.dart' show FishIcon, showCardDetail;
import 'theme.dart';

/// Le port : la flotte (mode idle).
Future<void> showPortSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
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
          Row(children: [
            const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Le port', style: Sea.titleStyle))),
            if (p.fleet.isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Sea.coral),
                onPressed: p.fleet.values.any((b) => !b.away() && b.excursion == null && p.boatHours(b) * p.boatFishPerHour(b) >= 1)
                    ? () {
                        final haul = p.collectFleet();
                        Feel.play(Sfx.pieces);
                        Feel.medium();
                        if (!haul.isEmpty) _flyHaul(ctx, haul, p);
                      }
                    : null,
                icon: const Icon(Icons.inventory_2_rounded, size: 18),
                label: const Text('Tout récolter'),
              ),
          ]),
          const SizedBox(height: 10),
          _PortExchangerBanner(player: p),
          const SizedBox(height: 12),
          for (final t in BoatType.values) _BoatCard(player: p, type: t),
        ],
      ),
    );
  }
}

/// Bannière indépendante du changeur de monnaie en haut du port (taux dynamique par monde).
class _PortExchangerBanner extends StatelessWidget {
  const _PortExchangerBanner({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final w = player.world;
    final rate = player.exchangerRateOf(w);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F7FA),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Sea.teal, width: 2),
      ),
      child: Row(children: [
        const Icon(Icons.currency_exchange_rounded, color: Sea.teal, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Changeur · Monde ${w + 1}',
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
              Text(
                rate > 0 ? '1 écaille ≈ ${shortNumber(rate.round())} or' : 'Cours en initialisation',
                style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.w700, fontSize: 11.5),
              ),
            ],
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Sea.teal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 34),
          ),
          onPressed: () => _showExchangerSheet(context, player, initialChart: false),
          child: const Text('Convertir', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
        ),
        const SizedBox(width: 6),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Sea.teal,
            side: const BorderSide(color: Sea.teal, width: 1.5),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 34),
          ),
          onPressed: () => _showExchangerSheet(context, player, initialChart: true),
          child: const Text('Voir le cours', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }
}

Future<void> _showExchangerSheet(BuildContext context, Player player, {bool initialChart = false}) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _ExchangerSheetBody(player: player, initialChart: initialChart),
  );
}

class _ExchangerSheetBody extends StatefulWidget {
  const _ExchangerSheetBody({required this.player, required this.initialChart});
  final Player player;
  final bool initialChart;

  @override
  State<_ExchangerSheetBody> createState() => _ExchangerSheetBodyState();
}

class _ExchangerSheetBodyState extends State<_ExchangerSheetBody> {
  late bool _showChart = widget.initialChart;
  double _fraction = 0.25;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return ListenableBuilder(
      listenable: p,
      builder: (ctx, _) {
        final w = p.world;
        final rate = max(1.0, p.exchangerRateOf(w));
        final history = p.exchangerHistory[w.clamp(0, 3)];
        final scalesToSell = max(0, (p.scales * _fraction).floor());
        final goldPreviewRaw = scalesToSell * rate;
        final goldPreview = (!goldPreviewRaw.isFinite || goldPreviewRaw >= Upgrade.maxSafeGold)
            ? Upgrade.maxSafeGold
            : goldPreviewRaw.round();
        final goldToSpend = max(0, (p.gold * _fraction).floor());
        final scalesPreviewRaw = goldToSpend / rate;
        final scalesPreview = (!scalesPreviewRaw.isFinite || scalesPreviewRaw >= Upgrade.maxSafeGold)
            ? Upgrade.maxSafeGold
            : scalesPreviewRaw.floor();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('MONDE ${w + 1}',
                  textAlign: TextAlign.center,
                  style: Sea.titleStyle.copyWith(fontSize: 22)),
              const SizedBox(height: 6),
              Text(
                'Cours actuel : 1 écaille ≈ ${shortNumber(rate.round())} or',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: _showChart
                      ? OutlinedButton(
                          onPressed: () => setState(() => _showChart = false),
                          child: const Text('Convertir'),
                        )
                      : FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                          onPressed: () {},
                          child: const Text('Convertir'),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _showChart
                      ? FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Sea.teal),
                          onPressed: () {},
                          child: const Text('Voir le cours'),
                        )
                      : OutlinedButton(
                          onPressed: () => setState(() => _showChart = true),
                          child: const Text('Voir le cours'),
                        ),
                ),
              ]),
              const SizedBox(height: 14),
              if (_showChart) ...[
                Container(
                  height: 200,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Sea.border, width: 2),
                  ),
                  child: history.isEmpty
                      ? const Center(
                          child: Text('Pas encore d\'évolution du cours dans ce monde.',
                              style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w700)),
                        )
                      : CustomPaint(
                          painter: _RateHistoryPainter(history),
                        ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Points enregistrés : ${history.length}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final f in [0.10, 0.25, 0.50, 1.0])
                      ChoiceChip(
                        label: Text('${(f * 100).round()}%'),
                        selected: (_fraction - f).abs() < 0.01,
                        onSelected: (_) => setState(() => _fraction = f),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Sea.coral,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: scalesToSell > 0
                      ? () {
                          Feel.play(Sfx.pieces);
                          p.exchangeScalesForGold(scalesToSell);
                        }
                      : null,
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: Text('${shortNumber(scalesToSell)} écailles → ${shortNumber(goldPreview)} or',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Sea.teal,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: scalesPreview > 0
                      ? () {
                          Feel.play(Sfx.pieces);
                          p.exchangeGoldForScales(goldToSpend);
                        }
                      : null,
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: Text('${shortNumber(goldToSpend)} or → ${shortNumber(scalesPreview)} écailles',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RateHistoryPainter extends CustomPainter {
  _RateHistoryPainter(this.points);
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const padL = 44.0, padR = 12.0, padT = 12.0, padB = 22.0;
    final cw = max(1.0, size.width - padL - padR);
    final ch = max(1.0, size.height - padT - padB);
    final minV = points.reduce(min);
    final maxV = points.reduce(max);
    final span = max(1.0, maxV - minV);

    final grid = Paint()
      ..color = const Color(0xFFE0ECEF)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = padT + ch * (i / 3);
      canvas.drawLine(Offset(padL, y), Offset(padL + cw, y), grid);
      final val = maxV - span * (i / 3);
      final tp = TextPainter(
        text: TextSpan(
          text: shortNumber(val.round()),
          style: const TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(padL - tp.width - 6, y - tp.height / 2));
    }

    final axis = Paint()
      ..color = const Color(0xFF8FA8B2)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(padL, padT), Offset(padL, padT + ch), axis);
    canvas.drawLine(Offset(padL, padT + ch), Offset(padL + cw, padT + ch), axis);

    final line = Paint()
      ..color = Sea.teal
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = Sea.coral;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1 ? padL + cw / 2 : padL + cw * (i / (points.length - 1));
      final y = padT + ch - ((points[i] - minV) / span) * ch;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 3.0, dot);
    }
    canvas.drawPath(path, line);

    // Repères axe X (numéros de changement, jamais de dates)
    for (final i in {0, points.length - 1}) {
      final x = points.length == 1 ? padL + cw / 2 : padL + cw * (i / (points.length - 1));
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, padT + ch + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _RateHistoryPainter old) => old.points != points;
}

/// « Le récif » devient « au récif », « Les abysses » devient « aux abysses ».
String _au(String label) => label.startsWith('Les ')
    ? 'aux ${label.substring(4)}'
    : label.startsWith('Le ')
        ? 'au ${label.substring(3)}'
        : 'à ${label.toLowerCase()}';

String _duration(Duration d) {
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: owned != null ? Sea.cream : Sea.rowA,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: owned != null && player.boatFill(owned) >= 1 ? Sea.coral : Sea.border, width: 2.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Opacity(opacity: unlocked ? 1 : 0.35, child: BoatPicture(type: type, width: 96)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(type.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
              Text(type.description, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
              const SizedBox(height: 2),
              Text('Cale de ${type.holdHours.round()} h, va jusqu\'${_au(type.maxZone.label)}',
                  style: const TextStyle(color: Sea.subtitle, fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        if (!unlocked)
          _Pill(text: type.unlockText, icon: Icons.lock_rounded, color: Sea.inkSoft)
        else if (owned == null)
          _BuyButton(
            label: 'Acheter',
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
    );
  }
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
            label: 'Améliorer',
            color: Sea.teal,
            onTap: () => _boatSheet(context, player, b, 'Améliorer', (ctx) => [
                  for (final u in BoatUpgrade.values) _UpgradeBox(player: player, boat: b, upgrade: u),
                ]),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _BoatAction(
            icon: Icons.tune_rounded,
            label: 'Gérer',
            color: Sea.title,
            onTap: () => _boatSheet(context, player, b, 'Gérer', (ctx) => [
                  const Text('Zone de pêche', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  _ZoneChips(player: player, boat: b),
                  const SizedBox(height: 12),
                  const Text('Marin', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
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
            label: 'Excursion',
            color: Sea.coral,
            onTap: () => _boatSheet(context, player, b, 'Excursions', (ctx) => [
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
                        if (!haul.isEmpty) _flyHaul(context, haul, player);
                      },
                    ),
                ]),
          ),
        ),
      ]),
    ]);
  }
}

/// Grand menu d'un bateau (Améliorer, Gérer, Excursion), comme les autres menus, mis à jour en direct.
Future<void> _boatSheet(BuildContext context, Player player, Boat boat, String title, List<Widget> Function(BuildContext) body) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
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
  Widget build(BuildContext context) => FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: color,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w900))),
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
                    if (haul != null && !haul.isEmpty) _flyHaul(context, haul, player);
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
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fill.clamp(0.0, 1.0),
              minHeight: 12,
              color: fill >= 1 ? Sea.coral : Sea.teal,
              backgroundColor: Sea.barBack,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            fill >= 1 ? 'Cale pleine !' : 'Cale ${(fill * 100).floor()} %, pleine dans ${_duration(left)}',
            style: TextStyle(color: fill >= 1 ? Sea.coral : Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ]),
      ),
      if (withButton) ...[
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Sea.coral),
          onPressed: hours * player.boatFishPerHour(b) < 1
              ? null
              : () {
                  final haul = player.collectBoat(b);
                  Feel.play(Sfx.pieces);
                  Feel.medium();
                  _flyHaul(context, haul, player);
                },
          child: const Text('Récolter'),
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
      return const Text('Aucun marin pour l\'instant.',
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
              card == null ? 'Aucun marin à bord' : '${card.name}, niveau ${player.cardLevel(card.id)}',
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
          const Text('Changer', style: TextStyle(color: Sea.coral, fontWeight: FontWeight.w900, fontSize: 13)),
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
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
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
                        child: Text('Marin : ${boat.type.label.toLowerCase()}', style: Sea.titleStyle),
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
                    const Text('Marin actuel', style: TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w900, fontSize: 18)),
                    const SizedBox(height: 10),
                    if (current != null) ...[
                      GestureDetector(
                        onTap: () => showCardDetail(ctx, player, current),
                        child: card(current, min(width * 0.5, 210), 0),
                      ),
                      const SizedBox(height: 10),
                      RopeButton(
                        label: 'Débarquer',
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
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Aucun marin à bord.', style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 15)),
                      ),
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(others.isEmpty ? 'Aucun autre marin libre' : 'Marins libres',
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
                          onTap: () => showCardDetail(ctx, player, c, selectLabel: 'Embarquer', onSelect: () {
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
          child: Text('${e.label} en cours : retour dans ${_duration(boat.excursionLeft())}',
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
        ),
      ]);
    }
    return Row(children: [
      const GameIcon('chest', size: 34),
      const SizedBox(width: 8),
      const Expanded(
        child: Text('Le bateau est rentré de son excursion !', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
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
        child: const Text('Ouvrir'),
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
          Text('Niv. $lv/${BoatUpgrade.maxLevel}',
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
          const Center(child: Text('Niveau maximum', style: TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 16)))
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
                const Text('Améliorer', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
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
        const Text('En plongée (toute la flotte)', style: TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 13)),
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

  /// Effet au niveau actuel et au suivant (mêmes formules que Player.boatFishPerHour, boatHoldHours et le sonar).
  (String, String) _effect(int lv) {
    switch (upgrade) {
      case BoatUpgrade.filet:
        final now = player.boatFishPerHour(boat);
        final next = now * (1 + 0.4 * (lv + 1)) / (1 + 0.4 * lv);
        return ('${now.round()} poissons/h', '${next.round()} poissons/h');
      case BoatUpgrade.cale:
        final now = player.boatHoldHours(boat);
        final next = now + boat.type.holdHours * 0.4;
        return (_hours(now), _hours(next));
      case BoatUpgrade.sonar:
        final extra = boat.type == BoatType.sousMarin ? 0.5 : 0.0;
        String f(double x) => 'Rares ×${x.toStringAsFixed(2).replaceAll('.', ',')}';
        return (f(1 + 0.5 * lv + extra), f(1 + 0.5 * (lv + 1) + extra));
      case BoatUpgrade.radio:
      case BoatUpgrade.moteur:
      case BoatUpgrade.treuil:
      case BoatUpgrade.vivier:
      case BoatUpgrade.nacre:
        return (upgrade.effectAt(boat.type, lv), upgrade.effectAt(boat.type, lv + 1));
    }
  }

  static String _hours(double h) {
    final m = (h * 60).round();
    return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
  }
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
void _flyHaul(BuildContext context, IdleHaul haul, Player player) {
  final box = context.findRenderObject() as RenderBox?;
  final from = box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
  final gains = {
    'coin': haul.gold.round(),
    'scale': (haul.scales * player.ascensionScaleMult).round(),
  };
  Wallet.hold(gains);
  Wallet.fly(context, from, gains);
}

/// Récap « Pendant ton absence » : les poissons de la cale tout de suite, un seul clic pour tout ramasser.
Future<void> showAwayRecap(BuildContext context, Player player) {
  var done = false;
  // Vraie durée d'absence (et non la somme des heures de chaque bateau), et les cales pleines.
  final away = player.lastAbsence;
  final full = player.fullBoats().map((b) => b.type.label).toList();
  // La pêche est comptée tout de suite (rien ne se perd si l'appli se ferme), mais les compteurs
  // attendent le clic : c'est là que l'or, les écailles et l'XP s'envolent vers eux.
  final haul = player.collectFleet();
  final gains = {
    'coin': haul.gold.round(),
    'scale': (haul.scales * player.ascensionScaleMult).round(),
    'xp': (haul.xp * player.ascensionGoldMult).round(),
    if (haul.pearls > 0) 'pearl': haul.pearls,
  };
  Wallet.hold(gains);
  // Toucher à côté ferme aussi le récapitulatif : les gains volent quand même vers les compteurs.
  return showWoodSheet(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return PopScope(
        canPop: true,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Pendant ton absence', style: Sea.titleStyle, textAlign: TextAlign.center),
              Text(
                'Tu es parti ${_duration(away)}.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Sea.inkSoft),
              ),
              if (full.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    full.length == 1 ? 'Cale pleine : ${full.first}' : 'Cales pleines : ${full.join(', ')}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sea.coral, fontWeight: FontWeight.w800),
                  ),
                ),
              const SizedBox(height: 14),
              HaulFish(haul: haul),
              const SizedBox(height: 12),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                if (gains['coin']! > 0) _LootChip(icon: 'coin', text: '+${shortNumber(gains['coin']!)}'),
                if (gains['scale']! > 0) _LootChip(icon: 'scale', text: '+${shortNumber(gains['scale']!)}'),
                if (gains['xp']! > 0) _LootChip(icon: 'xp', text: '+${shortNumber(gains['xp']!)}'),
                if (haul.pearls > 0) _LootChip(icon: 'pearl', text: '+${haul.pearls}'),
                if (haul.cards > 0) _LootChip(icon: 'card', text: haul.cards > 1 ? '${haul.cards} cartes' : 'Une carte'),
              ]),
              const SizedBox(height: 16),
              Center(
                child: RopeButton(
                  label: 'Récupérer',
                  width: 230,
                  onTap: () {
                    if (done) return;
                    done = true;
                    Feel.play(Sfx.pieces);
                    Feel.medium();
                    final box = ctx.findRenderObject() as RenderBox?;
                    final from = box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero));
                    Wallet.fly(ctx, from, gains);
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
            ]),
          ),
        ),
      );
    }),
  ).then((_) {
    if (done) return;
    done = true;
    Feel.play(Sfx.pieces);
    if (!context.mounted) return Wallet.release(gains);
    final size = MediaQuery.sizeOf(context);
    Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
  });
}

/// Butin d'une excursion.
Future<void> showExcursionLoot(BuildContext context, ExcursionLoot loot) {
  return showWoodSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(loot.doubled ? 'Butin d\'excursion ×2 !' : 'Butin d\'excursion', style: Sea.titleStyle),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (loot.gold > 0) ...[
              _LootChip(icon: 'coin', text: '+${shortNumber(loot.gold)}'),
              const SizedBox(width: 10),
            ],
            _LootChip(icon: 'scale', text: '+${shortNumber(loot.scales)}'),
            const SizedBox(width: 10),
            _LootChip(icon: 'pearl', text: '+${shortNumber(loot.pearls)}'),
          ]),
          if (loot.card != null) ...[
            const SizedBox(height: 10),
            _LootChip(icon: 'card', text: 'Une carte ${loot.card!.label.toLowerCase()} ou mieux !'),
          ] else ...[
            const SizedBox(height: 10),
            const Text('Pas de carte cette fois.', style: TextStyle(color: Sea.inkSoft)),
          ],
          const SizedBox(height: 16),
          RopeButton(label: 'Super !', width: 200, onTap: () => Navigator.of(ctx).pop()),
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

/// Petits poissons de la pêche (pour un futur récap détaillé).
class HaulFish extends StatelessWidget {
  const HaulFish({super.key, required this.haul});

  final IdleHaul haul;

  @override
  Widget build(BuildContext context) {
    final list = haul.fish.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
      if (haul.doubled)
        const SizedBox(
          width: double.infinity,
          child: Text('Coffre de nacre : récolte ×2 !',
              textAlign: TextAlign.center, style: TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 17)),
        ),
      for (final e in list.take(min(8, list.length)))
        Column(mainAxisSize: MainAxisSize.min, children: [
          FishIcon(species: speciesById(e.key), size: 44),
          Text('×${e.value}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
        ]),
    ]);
  }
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
        ]),
        if (cards) ...[
          const SizedBox(height: 10),
          Text(
            chance <= 0 ? 'Pas de carte sur une excursion si courte.' : 'Carte : ${CardDef.fmt((chance * 1000).round() / 10)} % de chance',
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
                    Text('${CardDef.fmt((split[i] * 10).round() / 10)} %',
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                    const SizedBox(width: 12),
                  ],
              ]),
            ),
          ],
        ],
        const SizedBox(height: 12),
        RopeButton(label: 'Partir', onTap: onGo, height: 54, fontSize: 19),
      ]),
    );
  }
}
