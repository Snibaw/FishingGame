import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/species.dart';
import '../data/town.dart';
import '../game/feel.dart';
import '../game/notifier.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/player.dart';
import 'account_sheet.dart' show panelTitle, showPanel;
import 'boss_book.dart';
import 'card_icons.dart';
import 'endgame_sheets.dart';
import 'fx.dart' show drawPendingCards, showCardUpgradePick;
import 'port.dart' show BoatPicture, durationText, flyHaul, showExcursionLoot, showExcursions, showFleetSheet;
import 'sheets.dart' show FishIcon, showCardDetail;
import 'theme.dart';
import 'anims.dart';
import 'road.dart' show showChestOpening;
import 'port_show.dart';
import 'town_painter.dart';
import 'visit.dart';

/// Le port : une ville vue de haut, un lieu par île. On touche un lieu pour l'ouvrir, sa bulle pour le vider.
Future<void> showTown(BuildContext context, Player player) async {
  if (Sprites.town.isEmpty) await Sprites.loadTown();
  if (!context.mounted) return;
  await Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => TownScreen(player: player),
    // Les monnaies ne glissent pas avec la page.
    transitionsBuilder: (_, a, _, child) => Stack(fit: StackFit.expand, children: [
      SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
      const WalletLayer(),
    ]),
  ));
}

/// De bas en haut, deux par ligne : les premiers lieux ouverts sont sous le pouce.
const _rows = <List<TownSpot?>>[
  [TownSpot.casiers, TownSpot.quai],
  [TownSpot.criee, TownSpot.phare],
  [TownSpot.auberge, TownSpot.fumoir],
  [TownSpot.huitres, TownSpot.aquarium],
  [TownSpot.monuments, TownSpot.constellations],
  [TownSpot.compagnons, TownSpot.trophees],
  [TownSpot.atelier, TownSpot.cale],
];

/// Le bathyscaphe : tout en haut tant qu'il est fermé, puis tout en bas, sous le pouce.
List<List<TownSpot?>> _rowsFor(bool bathyscaphe) => [
      if (bathyscaphe) const [null, TownSpot.bathyscaphe],
      ..._rows,
      [bathyscaphe ? null : TownSpot.bathyscaphe, TownSpot.voyage],
    ];

/// Largeur d'une île et écart entre deux lignes, en part de la largeur de l'écran.
const islandShare = 0.44, _rowShare = 0.55;

/// Bord gauche de l'île, selon sa colonne.
double _islandLeft(int col) => col == 0 ? 0.02 : 1 - 0.02 - islandShare;

/// La mer, les îles et ce qui vit entre elles. Sert à ta ville et à celles des autres.
class TownMap extends StatelessWidget {
  const TownMap({super.key, required this.life, required this.top, required this.bottom, required this.has, required this.spot, required this.bathyscaphe});

  /// Le bathyscaphe est ouvert.
  final bool bathyscaphe;
  final Animation<double> life;

  /// Place laissée libre au-dessus et en dessous des îles.
  final double top, bottom;
  final bool Function(Place) has;
  final Widget Function(TownSpot) spot;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), w = size.width;
    final rows = _rowsFor(bathyscaphe);
    return SingleChildScrollView(
      reverse: true,
      child: SizedBox(
        height: max(rows.length * w * _rowShare + top + bottom, size.height),
        child: Stack(children: [
          const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _SeaPainter()))),
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BridgePainter(rows, bottom)))),
          for (final (i, r) in rows.indexed.toList().reversed)
            for (final (j, s) in r.indexed)
              if (s != null) Positioned(
                left: _islandLeft(j) * w,
                bottom: bottom + i * w * _rowShare + (j == 0 ? 0 : 44),
                width: w * islandShare,
                child: spot(s),
              ),
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: CustomPaint(painter: _LifePainter(life, rows, bottom, has))),
            ),
          ),
        ]),
      ),
    );
  }
}

class TownScreen extends StatefulWidget {
  const TownScreen({super.key, required this.player});
  final Player player;

  @override
  State<TownScreen> createState() => _TownScreenState();
}

class _TownScreenState extends State<TownScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _life = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  late final Timer _tick;
  final _bubbles = {for (final x in Place.values) x: GlobalKey()};
  bool _busy = false;

  Player get p => widget.player;
  Town get town => p.town;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    _life.dispose();
    super.dispose();
  }

  Offset _from(Place x) {
    final rb = _bubbles[x]?.currentContext?.findRenderObject() as RenderBox?;
    return rb == null ? MediaQuery.sizeOf(context).center(Offset.zero) : rb.localToGlobal(rb.size.center(Offset.zero));
  }

  Future<void> _guard(Future<void> Function() run) async {
    if (_busy) return;
    _busy = true;
    try {
      await run();
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  /// La bulle d'un lieu : on ramasse tout de suite, ou on ouvre le lieu s'il y a un choix à faire.
  Future<void> _bubble(Place x) => _guard(() async {
        final t = town.places[x];
        switch (x) {
          case Place.quai:
            Feel.play(Sfx.pieces);
            Feel.medium();
            flyHaul(_bubbles[x]!.currentContext ?? context, p.collectFleet(), p);
          case Place.phare:
            await _openExcursions(context, p);
          case Place.criee || Place.fumoir || Place.auberge:
            await showPlace(context, p, x);
          default:
            if (t != null) _collect(t);
        }
      });

  void _collect(TownPlace t) {
    final gains = <String, num>{};
    var doubled = false;
    for (var i = 0; i < t.since.length; i++) {
      final r = town.collect(t, i: i);
      r.gains.forEach((k, v) => gains[k] = (gains[k] ?? 0) + v);
      doubled |= r.doubled;
    }
    flyGains(context, _from(t.place), gains, doubled: doubled);
  }

  bool _simple(Place x) => x == Place.quai || (x.works && x != Place.criee && x != Place.fumoir);
  List<Place> get _ready => [for (final x in Place.values) if (_simple(x) && town.ready(x)) x];

  /// Tout ramasser : les lieux se vident l'un après l'autre.
  Future<void> _all() => _guard(() async {
        for (final x in _ready) {
          if (!mounted) return;
          Feel.play(Sfx.pieces);
          Feel.light();
          if (x == Place.quai) {
            flyHaul(_bubbles[x]!.currentContext ?? context, p.collectFleet(), p);
          } else {
            _collect(town.places[x]!);
          }
          setState(() {});
          await Future<void>.delayed(const Duration(milliseconds: 260));
        }
      });

  Future<void> _tapSpot(TownSpot s) async {
    Feel.play(Sfx.clic);
    switch (s) {
      case TownSpot.trophees:
        await showBossBook(context, p);
      case TownSpot.voyage:
        await showTravel(context, p);
      case TownSpot.monuments || TownSpot.constellations || TownSpot.compagnons || TownSpot.bathyscaphe when p.ascensions < s.ascensions:
        await _locked(s);
      case TownSpot.monuments:
        await showMonumentsSheet(context, p);
      case TownSpot.constellations:
        await showConstellationsSheet(context, p);
      case TownSpot.compagnons:
        await showCompanionsSheet(context, p);
      case TownSpot.bathyscaphe:
        await showBathyscapheSheet(context, p);
      case TownSpot.aquarium when town.open(Place.aquarium):
        await showAquariumSheet(context, p);
      case TownSpot.quai when town.open(Place.quai):
        final had = p.fleet.isNotEmpty;
        await showFleetSheet(context, p);
        if (!had && p.fleet.isNotEmpty) await Notifier.requestPermission();
      default:
        await showPlace(context, p, s.place!);
    }
    if (mounted) setState(() {});
  }

  Future<void> _locked(TownSpot s) => showPanel<void>(context, (d) => [
        Text(s.label, textAlign: TextAlign.center, style: panelTitle),
        const SizedBox(height: 10),
        Center(child: TownTag(text: _ascensionsText(s.ascensions), lock: true)),
      ]);

  static String _ascensionsText(int n) => tr('$n ascensions', '$n ascensions');

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF2FB9C9),
      body: GestureDetector(
        // Glisser vers la droite ramène à la pêche.
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 350) Navigator.maybePop(context);
        },
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) {
            town.refreshMerchant();
            final ready = _ready;
            final merchant = town.merchantFish;
            return Stack(children: [
              Positioned.fill(
                child: TownMap(life: _life, top: pad.top + (merchant == null ? 190 : 260), bottom: 96 + pad.bottom, has: town.has, spot: _spot, bathyscaphe: p.ascensions >= TownSpot.bathyscaphe.ascensions),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Container(
                  padding: EdgeInsets.fromLTRB(12, pad.top + 60, 12, 16),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.8, 1], colors: [Color(0xE60C5E73), Color(0x000C5E73)]),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    // La flèche de retour est à gauche de l'objectif.
                    Padding(
                      padding: const EdgeInsets.only(left: BackArrow.size + 4),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: BackArrow.size),
                        child: TownGoal(player: p, onTap: (x) => _tapSpot(TownSpot.of(x))),
                      ),
                    ),
                    if (merchant != null) ...[const SizedBox(height: 8), _MerchantCard(player: p, onTap: () => showMerchant(context, p))],
                  ]),
                ),
              ),
              // Sous les monnaies.
              Positioned(left: 8, top: pad.top + 60, child: const BackArrow()),
              if (ready.isNotEmpty)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12 + pad.bottom,
                  child: RopeButton(label: tr('Tout récolter', 'Collect all'), icon: 'chest', height: 54, onTap: _all),
                ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _spot(TownSpot s) {
    final x = s.place;
    final open = x == null ? p.ascensions >= s.ascensions : town.open(x);
    final state = !open ? SpotState.closed : (x == null || town.has(x) ? SpotState.open : SpotState.toBuild);
    final t = town.places[x];
    final (got, all) = p.bossStarsOf(p.world);
    final ready = x != null && open && town.ready(x);
    // Quelque chose à améliorer : un bassin de l'aquarium, ou le bathyscaphe.
    final dot = open && (s == TownSpot.aquarium ? p.aquariumCanImprove : s == TownSpot.bathyscaphe && p.canBuyBathyscaphe());
    final stars = s == TownSpot.constellations && open && p.ascStarsFree > 0;
    final w = MediaQuery.sizeOf(context).width * islandShare;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _tapSpot(s),
      child: SizedBox(
        height: w * 1.02 + 26,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: w * 1.02,
            child: RepaintBoundary(
              child: CustomPaint(painter: SpotPainter(s, state: state, flag: t?.flag, trophies: s == TownSpot.trophees ? _bestTrophies() : const [])),
            ),
          ),
          if (s == TownSpot.quai && open && p.fleet.isNotEmpty)
            Positioned(right: -4, top: w * 0.60, child: BoatPicture(type: p.fleet.keys.reduce((a, b) => a.index > b.index ? a : b), width: 86)),
          Positioned(
            top: w * 0.9,
            child: switch (state) {
              SpotState.closed => TownTag(text: x?.unlockText ?? _ascensionsText(s.ascensions), lock: true),
              SpotState.toBuild => TownTag(text: shortNumber(town.priceOf(x!)), icon: 'coin', bright: town.canBuild(x)),
              SpotState.open when s == TownSpot.voyage => TownTag(text: tr('Visites', 'Visits')),
              SpotState.open => s == TownSpot.trophees
                  ? TownTag(text: '$got/$all', star: true)
                  : TownTag(text: s.label, fill: t == null || x == Place.criee ? null : town.fill(t)),
            },
          ),
          if (ready)
            Positioned(
              top: w * (x == Place.casiers || x == Place.huitres ? 0.3 : 0.12),
              child: AnimatedBuilder(
                animation: _life,
                builder: (_, child) => Transform.translate(offset: Offset(0, -5 * sin(_life.value * 16 * pi + s.index).abs()), child: child),
                child: GestureDetector(
                  key: _bubbles[x],
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _bubble(x),
                  child: _Bubble(x),
                ),
              ),
            ),
          if (dot)
            Positioned(
              top: w * 0.16,
              right: w * 0.12,
              child: IgnorePointer(
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(color: Sea.coral, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                ),
              ),
            ),
          // Des étoiles à placer.
          if (stars)
            Positioned(
              top: w * 0.12,
              child: IgnorePointer(child: _Pin(child: const Icon(Icons.star_rounded, color: Sea.rare, size: 34))),
            ),
        ]),
      ),
    );
  }

  /// Les trois plus beaux boss vaincus : le plus d'étoiles, puis le plus profond.
  List<String> _bestTrophies() {
    final l = p.bossStars.entries.where((e) => e.value & 1 != 0 && speciesById(e.key).world == p.world).toList()
      ..sort((a, b) {
        int n(int v) => (v & 1) + (v >> 1 & 1) + (v >> 2 & 1);
        final d = n(b.value) - n(a.value);
        return d != 0 ? d : speciesById(b.key).minDepth.compareTo(speciesById(a.key).minDepth);
      });
    return [for (final e in l.take(3)) e.key];
  }
}

/// Fait voler les gains d'un lieu. Les fragments n'ont pas de compteur en haut : un message les annonce.
void flyGains(BuildContext context, Offset from, Map<String, num> gains, {bool doubled = false}) {
  if (gains.isEmpty) return;
  Feel.play(doubled ? Sfx.carteRare : Sfx.pieces);
  Feel.medium();
  Wallet.hold({...gains}..remove('shard'));
  Wallet.fly(context, from, gains);
  if (doubled) _toast(context, from, '×2 !');
}

void _toast(BuildContext context, Offset at, String text) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => Positioned(
      left: at.dx - 60,
      top: at.dy - 70,
      width: 120,
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1100),
          onEnd: () => e.remove(),
          builder: (_, v, _) => Opacity(
            opacity: (v < 0.7 ? 1 : (1 - v) / 0.3).clamp(0, 1).toDouble(),
            child: Transform.translate(
              offset: Offset(0, -30 * v),
              child: Material(
                type: MaterialType.transparency,
                child: Text(text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sea.gold, fontSize: 34, fontWeight: FontWeight.w900, shadows: [Shadow(color: Sea.ink, blurRadius: 6)])),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(e);
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.place);
  final Place place;

  @override
  Widget build(BuildContext context) =>
      _Pin(child: place == Place.fumoir ? const GameIcon('grillade', size: 34) : GameIcon(place.icon, size: 30));
}

/// La pastille ronde posée sur un bâtiment où quelque chose attend.
class _Pin extends StatelessWidget {
  const _Pin({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Sea.cream,
          shape: BoxShape.circle,
          border: Border.all(color: Sea.coral, width: 4),
          boxShadow: const [BoxShadow(color: Color(0x55003250), blurRadius: 8, offset: Offset(0, 4))],
        ),
        child: child,
      );
}

/// Étiquette sous un lieu : son nom et son remplissage, son prix, ou ce qu'il faut pour l'ouvrir.
class TownTag extends StatelessWidget {
  const TownTag({super.key, required this.text, this.icon, this.lock = false, this.bright = false, this.star = false, this.fill});
  final String text;
  final String? icon;
  final bool lock, bright, star;
  final double? fill;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: bright ? Sea.coral : (lock ? const Color(0xE6D9E8EA) : Sea.cream),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: bright ? Colors.white : Sea.border, width: 2),
        ),
        child: IntrinsicWidth(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (lock) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.lock_rounded, size: 15, color: Sea.inkSoft)),
                if (star) const Padding(padding: EdgeInsets.only(right: 3), child: Icon(Icons.star_rounded, size: 18, color: Sea.rare)),
                Text(text, style: TextStyle(color: bright ? Colors.white : (lock ? Sea.inkSoft : Sea.ink), fontWeight: FontWeight.w900, fontSize: 14)),
                if (icon != null) Padding(padding: const EdgeInsets.only(left: 4), child: GameIcon(icon!, size: 18)),
              ]),
            ),
            if (fill != null)
              SizedBox(
                height: 5,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: fill!.clamp(0, 1), child: ColoredBox(color: fill! >= 1 ? Sea.coral : Sea.teal, child: const SizedBox.expand())),
                ),
              ),
          ]),
        ),
      );
}

/// L'objectif du port, avec sa progression ; on le touche pour aller au lieu concerné.
class TownGoal extends StatelessWidget {
  const TownGoal({super.key, required this.player, required this.onTap, this.openOnly = false});
  final Player player;
  final ValueChanged<Place> onTap;

  /// Depuis l'accueil : même un coffre prêt ouvre le port, où on le prend.
  final bool openOnly;

  @override
  Widget build(BuildContext context) {
    final town = player.town;
    final chest = town.goalReady;
    final g = town.goal;
    if (chest == null && g == null) return const SizedBox.shrink();
    final place = chest ?? g!.place;
    return Builder(
      builder: (ctx) => GestureDetector(
        onTap: () {
          if (chest == null || openOnly) return onTap(place);
          final gains = town.takeChest(place);
          if (gains.isNotEmpty) showChestOpening(ctx, tr('Coffre : ${place.label}', 'Chest: ${place.label}'), gains, big: true);
        },
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
          decoration: BoxDecoration(
            color: chest != null ? null : Sea.cream,
            gradient: chest != null ? const LinearGradient(colors: [Color(0xFFFFF3C9), Color(0xFFFFE0B8)]) : null,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: chest != null ? Sea.rare : Sea.border, width: 3),
          ),
          child: Row(children: [
            const GameIcon('chest', size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(place.label, style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 13)),
                Text(chest != null ? tr('Prends ton coffre !', 'Take your chest!') : g!.next!,
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15, height: 1.15)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(chest != null ? '5/5' : '${g!.done}/5', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
        ),
      ),
    );
  }
}

// --- Le marchand ---

/// Le marchand à quai, sous l'objectif du port.
class _MerchantCard extends StatelessWidget {
  const _MerchantCard({required this.player, required this.onTap});
  final Player player;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final town = player.town, fish = town.merchantFish!, done = town.merchantReady;
    return GestureDetector(
      onTap: () {
        Feel.play(Sfx.clic);
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
        decoration: BoxDecoration(
          color: done ? const Color(0xFFFFEBC4) : Sea.cream,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: done ? Sea.rare : Sea.border, width: 3),
        ),
        child: Row(children: [
          FishIcon(species: fish, size: 44),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Le marchand est à quai', 'The merchant has docked'), style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 13)),
              Text(done ? tr('Commande prête !', 'Order ready!') : fish.name,
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15, height: 1.15)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('${town.merchantGot}/${town.merchantNeed}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
        ]),
      ),
    );
  }
}

/// La commande du marchand : ce qu'il veut, ce qu'il paie.
Future<void> showMerchant(BuildContext context, Player p) => showWoodSheet<void>(
      context: context,
      builder: (ctx) => ListenableBuilder(
        listenable: p,
        builder: (ctx, _) {
          final town = p.town, fish = town.merchantFish;
          if (fish == null) return const SizedBox.shrink();
          final done = town.merchantReady;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Le marchand', 'The merchant'), style: Sea.titleStyle, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Center(child: FishIcon(species: fish, size: 90)),
              const SizedBox(height: 8),
              Text(tr('Pêche-moi ${town.merchantNeed} × ${fish.name} en plongée.', 'Catch me ${town.merchantNeed} × ${fish.name} while diving.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 10),
              ProgressLine(value: min(1, town.merchantGot / town.merchantNeed), color: done ? Sea.coral : Sea.teal, height: 14),
              const SizedBox(height: 4),
              Text('${town.merchantGot}/${town.merchantNeed}', textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final e in town.merchantPay.entries) ...[
                  GameIcon(e.key, size: 24),
                  const SizedBox(width: 4),
                  Text(shortNumber(e.value), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(width: 14),
                ],
              ]),
              const SizedBox(height: 14),
              RopeButton(
                label: tr('Livrer', 'Deliver'),
                height: 58,
                onTap: done
                    ? () {
                        final from = MediaQuery.sizeOf(ctx).center(Offset.zero);
                        flyGains(context, from, town.claimMerchant());
                        Navigator.of(ctx).pop();
                      }
                    : null,
              ),
              if (!done)
                TextButton(
                  onPressed: () {
                    town.dismissMerchant();
                    Navigator.of(ctx).pop();
                  },
                  child: Text(tr('Refuser, il reviendra plus tard', 'Decline, they will come back later'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800)),
                ),
            ]),
          );
        },
      ),
    );

// --- Le menu d'un lieu ---

Future<void> showPlace(BuildContext context, Player p, Place x) => showWoodSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TallSheet(builder: (ctx, scroll) => _PlaceSheet(player: p, place: x, scroll: scroll)),
    );

class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet({required this.player, required this.place, required this.scroll});
  final Player player;
  final Place place;
  final ScrollController scroll;

  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  late final Timer _tick;
  Player get p => widget.player;
  Town get town => p.town;
  Place get x => widget.place;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Offset _center(BuildContext c) {
    final rb = c.findRenderObject() as RenderBox;
    return rb.localToGlobal(rb.size.center(Offset.zero));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final t = town.places[x];
          final state = !town.open(x) ? SpotState.closed : (town.has(x) ? SpotState.open : SpotState.toBuild);
          return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(14, 10, 14, 24), children: [
            Text(x.label, style: Sea.titleStyle, textAlign: TextAlign.center),
            if (state != SpotState.open || x.works)
              Center(
                child: SizedBox(
                  width: 210,
                  height: 200,
                  child: CustomPaint(painter: SpotPainter(TownSpot.of(x), flag: t?.flag, state: state == SpotState.toBuild ? SpotState.open : state)),
                ),
              ),
            const SizedBox(height: 10),
            if (state == SpotState.closed) ...[
              Text(_what(x), textAlign: TextAlign.center, style: _soft),
              const SizedBox(height: 12),
              Center(child: TownTag(text: x.unlockText, lock: true)),
            ] else if (state == SpotState.toBuild) ...[
              Text(_what(x), textAlign: TextAlign.center, style: _soft),
              const SizedBox(height: 14),
              RopeButton(
                label: tr('Construire', 'Build'),
                height: 58,
                trailing: _price([('coin', town.priceOf(x))]),
                onTap: town.canBuild(x)
                    ? () {
                        town.build(x);
                        showBuildShow(context, TownSpot.of(x));
                      }
                    : null,
              ),
            ] else ...[
              ...switch (x) {
                Place.criee => _orders(),
                Place.fumoir => _meals(),
                Place.auberge => _inn(),
                Place.phare => _boats(),
                _ => t == null ? const <Widget>[] : _harvest(t),
              },
              if (t != null) ...[
                const SizedBox(height: 16),
                _Posts(player: p, place: t),
                const SizedBox(height: 16),
                for (final u in TownUpgrade.values) _upgrade(t, u),
              ],
            ],
          ]);
        },
      );

  static const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 15, height: 1.25);
  static const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);

  static String _what(Place x) => switch (x) {
        Place.casiers => tr('Quatre casiers à relever, pleins d\'écailles.', 'Four pots to lift, full of scales.'),
        Place.criee => tr('Des commandes qui paient cher tes poissons.', 'Orders that pay well for your fish.'),
        Place.fumoir => tr('Un bon repas aide tes prochaines plongées.', 'A good meal helps your next dives.'),
        Place.huitres => tr('Des perles, sans plonger.', 'Pearls, without diving.'),
        Place.aquarium => tr('Tes plus beaux poissons y donnent des bonus pour toujours.', 'Your finest fish give lasting bonuses there.'),
        Place.atelier => tr('$shardsPerCopy fragments font le doublon de ton choix.', '$shardsPerCopy shards make the duplicate of your choice.'),
        Place.cale => tr('Un robot remonte de la nacre noire.', 'A robot brings up black nacre.'),
        Place.auberge => tr('Les marins s\'y retrouvent.', 'Where the sailors gather.'),
        Place.phare => tr('Il guide les excursions.', 'It guides the expeditions.'),
        Place.quai => tr('Tes bateaux y accostent.', 'Your boats dock here.'),
      };

  static Widget _price(List<(String, num)> parts) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (icon, n) in parts)
          if (n > 0) ...[
            const SizedBox(width: 10),
            Text(shortNumber(n), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 3),
            GameIcon(icon, size: 20),
          ],
      ]);

  Duration _left(TownPlace t, int i) => Duration(seconds: ((1 - town.fill(t, i)) * town.hours(t) * 3600).ceil());

  // Récolte simple : une barre par casier (une seule ailleurs).
  List<Widget> _harvest(TownPlace t) {
    final icon = x == Place.atelier ? 'card' : x.icon;
    return [
      for (var i = 0; i < t.since.length; i++)
        Builder(builder: (row) {
          final f = town.fill(t, i);
          final now = town.yieldOf(t, f).values.firstOrNull ?? 0, full = town.yieldOf(t, 1).values.firstOrNull ?? 0;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: Sea.row(i, rare: f >= 1),
            child: Row(children: [
              GameIcon(icon, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Text('${shortNumber(now)}/${shortNumber(full)}', style: _strong)))),
                    if (f < 1) Text(' ${durationText(_left(t, i))}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                  ]),
                  const SizedBox(height: 5),
                  ProgressLine(value: f, color: f >= 1 ? Sea.coral : Sea.teal, height: 12),
                ]),
              ),
              const SizedBox(width: 10),
              PopButton(
                onPressed: now < 1
                    ? null
                    : () {
                        final r = town.collect(t, i: i);
                        flyGains(context, _center(row), r.gains, doubled: r.doubled);
                      },
                child: Text(x == Place.casiers ? tr('Relever', 'Lift') : tr('Récolter', 'Collect')),
              ),
            ]),
          );
        }),
      if (x == Place.atelier) ...[
        const SizedBox(height: 4),
        if (p.doublonTargets.isEmpty && p.forgeUnlocked)
          RopeButton(
            label: tr('1 Jeton de Forge', '1 Forge Token'),
            icon: 'jeton_forge',
            height: 54,
            fontSize: 17,
            color: town.canCraftToken ? const Color(0xFF8E24AA) : const Color(0xFFB9CDD0),
            shadow: town.canCraftToken ? const Color(0xFF5C1070) : const Color(0xFF93ABAF),
            trailing: Text('  ${town.shards}/$shardsPerCopy', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
            onTap: town.canCraftToken
                ? () {
                    town.craftToken();
                    Feel.play(Sfx.carteRare);
                  }
                : null,
          )
        else
          RopeButton(
            label: tr('Doublon au choix', 'Duplicate of your choice'),
            height: 54,
            fontSize: 17,
            trailing: Text('  ${town.shards}/$shardsPerCopy', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
            onTap: town.canCraft ? _craft : null,
          ),
        if (p.doublonTargets.isEmpty && !p.forgeUnlocked) ...[
          const SizedBox(height: 4),
          Text(tr('Plus aucune carte à doubler.', 'No card left to duplicate.'),
              textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ],
    ];
  }

  Future<void> _craft() async {
    final targets = [...p.doublonTargets]..shuffle();
    final c = await showCardUpgradePick(context, p, targets.take(3).toList(),
        title: tr('Doublon au choix', 'Duplicate of your choice'), subtitle: tr('Celle que tu choisis reçoit un exemplaire.', 'The one you choose gets one more copy.'), copies: true, canCancel: true);
    if (c != null) {
      town.craft(c.id);
      Feel.play(Sfx.carteRare);
    }
  }

  List<Widget> _orders() {
    town.refreshOrders();
    final t = town.places[Place.criee]!;
    final full = town.orders.length >= maxOrders(t.level(TownUpgrade.stock));
    return [
      for (final (i, o) in town.orders.indexed)
        Builder(builder: (row) {
          final have = town.crates[o.zone] ?? 0, can = town.canDeliver(o);
          final fish = Player.speciesOfZone(o.zone).where((s) => p.bestiary.containsKey(s.id)).firstOrNull;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            decoration: Sea.row(i, rare: can),
            child: Row(children: [
              if (fish != null) FishIcon(species: fish, size: 62),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('${o.count} poissons', '${o.count} fish'), style: _strong),
                  Text(o.zone.label, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(child: ProgressLine(value: min(1, have / o.count), color: can ? Sea.coral : Sea.teal, height: 10)),
                    const SizedBox(width: 6),
                    Text('${min(have, o.count)}/${o.count}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12)),
                  ]),
                ]),
              ),
              const SizedBox(width: 8),
              Column(children: [
                PopButton(
                  onPressed: can
                      ? () {
                          final r = town.deliver(o);
                          if (r != null) flyGains(context, _center(row), r.gains, doubled: r.doubled);
                        }
                      : null,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(shortNumber(town.orderGold(o))),
                    const SizedBox(width: 4),
                    const GameIcon('coin', size: 20),
                  ]),
                ),
                if (!can)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Feel.play(Sfx.clic);
                      town.refuse(o);
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
                      child: Text(tr('Refuser', 'Refuse'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                    ),
                  ),
              ]),
            ]),
          );
        }),
      if (!full)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(tr('Prochaine commande dans ${durationText(town.nextOrderIn())}', 'Next order in ${durationText(town.nextOrderIn())}'), textAlign: TextAlign.center, style: _soft),
        ),
    ];
  }

  List<Widget> _meals() {
    final n = town.mealsReady(), t = town.places[Place.fumoir]!, all = maxMeals(t.level(TownUpgrade.stock));
    final f = town.fill(t) * all;
    return [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < all; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox(width: 60, child: ProgressLine(value: (f - i).clamp(0, 1).toDouble(), color: f >= i + 1 ? Sea.coral : Sea.teal, height: 12)),
          ),
      ]),
      const SizedBox(height: 6),
      Text(
          n > 0
              ? (n > 1 ? tr('$n repas prêts : choisis un plat', '$n meals ready: pick a dish') : tr('Un repas est prêt : choisis un plat', 'A meal is ready: pick a dish'))
              : tr('Repas prêt dans ${durationText(Duration(seconds: ((1 - f) * town.hours(t) / all * 3600).ceil()))}', 'Meal ready in ${durationText(Duration(seconds: ((1 - f) * town.hours(t) / all * 3600).ceil()))}'),
          textAlign: TextAlign.center,
          style: _soft),
      const SizedBox(height: 10),
      for (final (i, d) in Dish.values.indexed)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: Sea.row(i, rare: town.activeDish == d),
          child: Row(children: [
            GameIcon(switch (d) { Dish.grillade => 'grillade', Dish.bouillabaisse => 'bouillabaisse', Dish.cafe => 'cafe' }, size: 46),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.label, style: _strong),
                Text(
                    town.activeDish == d
                        ? tr('${d.effect(town.dishForce)}, encore ${town.dishDives} plongées', '${d.effect(town.dishForce)}, ${town.dishDives} dives left')
                        : tr('${d.effect(town.kitchenForce)} pendant ${Dish.dives} plongées', '${d.effect(town.kitchenForce)} for ${Dish.dives} dives'),
                    style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
              ]),
            ),
            PopButton(
              onPressed: n > 0 && (town.activeDish == null || town.activeDish == d)
                  ? () {
                      town.serve(d);
                      Feel.play(Sfx.carteRare);
                      Feel.medium();
                    }
                  : null,
              child: Text(tr('Manger', 'Eat')),
            ),
          ]),
        ),
    ];
  }

  // --- L'auberge : tous les marins, leur métier et leur lieu ---

  List<Widget> _inn() {
    final all = [...p.ownedSailors]..sort((a, b) => town.jobLevel(b) - town.jobLevel(a));
    return [
      if (all.isEmpty)
        Text(tr('Aucun marin pour l\'instant. Ils se trouvent dans les paquets de cartes et sur la route des récompenses.', 'No sailor yet. Find them in card packs and on the reward road.'), textAlign: TextAlign.center, style: _soft),
      for (final (i, id) in all.indexed) _sailor(i, id),
      if (all.isNotEmpty) ...[
        const SizedBox(height: 14),
        Text(tr('Les duos', 'The duos'), textAlign: TextAlign.center, style: Sea.titleStyle.copyWith(fontSize: 21)),
        const SizedBox(height: 4),
        Text(tr('Ensemble dans leur lieu, ils doublent sa production.', 'Together in their place, they double its production.'), textAlign: TextAlign.center, style: _soft),
        const SizedBox(height: 10),
        for (final (i, d) in Duo.values.indexed) _duo(i, d),
      ],
    ];
  }

  Widget _sailor(int i, String id) {
    final c = cardById(id)!;
    final at = town.postOf(id);
    final boat = p.fleet.values.where((b) => b.sailor == id).firstOrNull;
    final job = town.jobLevel(id), hours = town.work[id] ?? 0;
    final from = job == 1 ? 0 : jobHours[job - 2], to = job > jobHours.length ? null : jobHours[job - 1];
    return GestureDetector(
      onTap: () => showCardDetail(context, p, c),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        decoration: Sea.row(i),
        child: Row(children: [
          SailorFace(c, size: 50),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: _strong),
              Text(boat?.type.label ?? at?.label ?? tr('Libre', 'Free'),
                  style: TextStyle(color: at == null && boat == null ? Sea.coralShadow : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
              const SizedBox(height: 4),
              Row(children: [
                Text(tr('Métier $job', 'Job $job'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12)),
                const SizedBox(width: 6),
                Expanded(child: ProgressLine(value: to == null ? 1 : ((hours - from) / (to - from)).clamp(0, 1).toDouble(), color: Sea.teal, height: 8)),
              ]),
            ]),
          ),
          const SizedBox(width: 10),
          // Son lieu de prédilection.
          Column(children: [
            const Icon(Icons.favorite_rounded, color: Sea.coral, size: 16),
            Text(sailorPlace[id]!.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 12)),
          ]),
        ]),
      ),
    );
  }

  Widget _duo(int i, Duo d) {
    final got = [d.a, d.b].map(p.ownedSailors.contains).toList();
    final on = town.places.values.any((t) => town.duoOf(t) == d);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: Sea.row(i, rare: on),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.label, style: _strong),
            Text('${got[0] ? cardById(d.a)!.name : '???'} + ${got[1] ? cardById(d.b)!.name : '???'}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
        Text(d.place.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
        if (on) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.check_circle_rounded, color: Sea.teal, size: 22)),
      ]),
    );
  }

  // --- Le phare : les bateaux partis et rentrés ---

  List<Widget> _boats() => [
        if (p.fleet.isEmpty) Text(tr('Il te faut un bateau, au quai.', 'You need a boat, at the quay.'), textAlign: TextAlign.center, style: _soft),
        for (final (i, b) in p.fleet.values.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            decoration: Sea.row(i, rare: b.excursion != null && !b.away()),
            child: Row(children: [
              BoatPicture(type: b.type, width: 74),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.type.label, style: _strong),
                  Text(
                      b.away()
                          ? tr('Rentre dans ${durationText(b.excursionLeft())}', 'Back in ${durationText(b.excursionLeft())}')
                          : (b.excursion != null ? tr('Rentré avec son butin !', 'Back with its loot!') : tr('Pêche au quai', 'Fishing from the quay')),
                      style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                ]),
              ),
              if (!b.away())
                PopButton(
                  style: b.excursion == null ? FilledButton.styleFrom(backgroundColor: Sea.teal) : null,
                  onPressed: () => b.excursion != null ? _openLoot(context, p, b) : showExcursions(context, p, b),
                  child: Text(b.excursion != null ? tr('Ouvrir', 'Open') : tr('Partir', 'Set off')),
                ),
            ]),
          ),
      ];

  // --- Améliorations ---

  Widget _upgrade(TownPlace t, TownUpgrade u) {
    final lv = t.level(u), top = lv >= TownUpgrade.maxLevel, capped = !top && lv >= town.cap;
    final can = town.canUpgrade(t, u);
    return Container(
      // La clé garde l'appui long en cours même si des lignes s'ajoutent au-dessus.
      key: ValueKey(u),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(18), border: Border.all(color: can ? Sea.teal : Sea.border, width: 2.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: FitText(u.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17))),
          Text(tr('Niv. $lv/${town.cap}', 'Lv. $lv/${town.cap}'), style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 14)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: FitText(_effect(t, u, lv), align: TextAlign.center, style: _soft)),
          if (!top) ...[
            const Icon(Icons.arrow_forward_rounded, color: Sea.teal, size: 20),
            Expanded(child: FitText(_effect(t, u, lv + 1), align: TextAlign.center, style: _soft.copyWith(color: Sea.teal, fontWeight: FontWeight.w900))),
          ],
        ]),
        const SizedBox(height: 8),
        // Toujours la même hauteur, avec le bouton d'achat ou celui du niveau maximum.
        SizedBox(
          height: 52,
          child: top || capped
              ? MaxButton(label: top ? null : tr('Niveau max · +5 à la prochaine ascension', 'Max level · +5 next ascension'))
              : HoldToRepeat(
                  can: () => town.canUpgrade(t, u),
                  act: () {
                    final flag = t.flag;
                    town.upgrade(t, u);
                    Feel.play(t.flag != flag ? Sfx.niveau : Sfx.pieces);
                    Feel.medium();
                    UpgradePop.show(context, TownSpot.of(t.place), t.flag, tr('${u.label} : niveau ${t.level(u)}', '${u.label}: level ${t.level(u)}'));
                  },
                  builder: (onTap) => RopeButton(
                    label: tr('Améliorer', 'Upgrade'),
                    height: 48,
                    fontSize: 16,
                    // Trois monnaies avec de gros montants : le prix rapetisse au lieu de déborder.
                    trailing: Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _price([('coin', town.costOf(t, u)), ('pearl', u.pearlsAt(lv)), ('black_nacre', u.nacreAt(lv))]),
                      ),
                    ),
                    onTap: onTap,
                  ),
                ),
        ),
      ]),
    );
  }

  String _effect(TownPlace t, TownUpgrade u, int lv) {
    switch (u) {
      case TownUpgrade.production:
        return '+${((TownUpgrade.productionMult(lv) - 1) * 100).round()} %'.replaceFirst(' %', pct);
      case TownUpgrade.qualite:
        final n = (TownUpgrade.doubleChance(lv) * 100).round();
        return tr('$n % de récoltes doublées', '$n% doubled harvests');
      case TownUpgrade.stock:
        if (x == Place.criee) return tr('${maxOrders(lv)} commandes, ${orderMinutes(lv).toStringAsFixed(1).dec} min', '${maxOrders(lv)} orders, ${orderMinutes(lv).toStringAsFixed(1).dec} min');
        if (x == Place.fumoir) {
          final wait = durationText(Duration(minutes: (mealHours(lv) / sqrt(town.mult(t)) * 60).round()));
          return tr('${maxMeals(lv)} repas, $wait', '${maxMeals(lv)} ${maxMeals(lv) > 1 ? 'meals' : 'meal'}, $wait');
        }
        final h = x.hours + (x.maxHours - x.hours) * TownUpgrade.curve(lv);
        return durationText(Duration(minutes: (h * 60).round()));
    }
  }
}

/// Le portrait d'un marin, sur la couleur de sa rareté.
class SailorFace extends StatelessWidget {
  const SailorFace(this.card, {super.key, this.size = 50});
  final CardDef card;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(card.rarity.color, Colors.white, 0.25)!, deepTint(card.rarity.color)]),
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x33003250), blurRadius: 4, offset: Offset(0, 2))],
        ),
        clipBehavior: Clip.antiAlias,
        child: CardPicture(card, margin: const EdgeInsets.fromLTRB(1, 2, 1, 0), iconSize: size * 0.56),
      );
}

/// Les postes de marin d'un lieu.
class _Posts extends StatelessWidget {
  const _Posts({required this.player, required this.place});
  final Player player;
  final TownPlace place;

  @override
  Widget build(BuildContext context) {
    final town = player.town;
    final duo = town.duoOf(place);
    return Column(children: [
      Row(children: [
        for (var i = 0; i < 2; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _post(context, i)),
        ],
      ]),
      if (duo != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(tr('Duo « ${duo.label} » : production doublée', 'Duo “${duo.label}”: production doubled'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
        ),
    ]);
  }

  Widget _post(BuildContext context, int i) {
    final locked = i >= place.openPosts;
    final id = locked ? null : place.posts[i];
    final c = id == null ? null : cardById(id);
    final bonus = id == null ? 0 : (player.town.sailorBonusOf(id, place.place) * 100).round();
    return GestureDetector(
      onTap: locked ? null : () => _pickSailor(context, player, place, i),
      child: Container(
        height: 112,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c == null ? Sea.rowA : c.rarity.color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c == null ? Sea.border : c.rarity.color, width: 2.5),
        ),
        child: c != null
            ? Row(children: [
                SailorFace(c, size: 56),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13, height: 1.1)),
                    FittedBox(fit: BoxFit.scaleDown, child: Text('+$bonus$pct', style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 18))),
                    if (sailorPlace[c.id] == place.place) const Icon(Icons.favorite_rounded, color: Sea.coral, size: 16),
                  ]),
                ),
              ])
            : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(locked ? Icons.lock_rounded : Icons.person_add_alt_1_rounded, color: locked ? Sea.inkSoft : Sea.title, size: 30),
                const SizedBox(height: 4),
                Text(locked ? tr('$secondPostLevel améliorations', '$secondPostLevel upgrades') : tr('Placer un marin', 'Assign a sailor'),
                    textAlign: TextAlign.center, style: TextStyle(color: locked ? Sea.inkSoft : Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
              ]),
      ),
    );
  }
}

/// Choisir un marin pour un lieu : les plus utiles d'abord. Un marin déjà au travail change de poste.
Future<void> _pickSailor(BuildContext context, Player p, TownPlace t, int post) {
  Feel.play(Sfx.clic);
  final town = p.town;
  return showWoodSheet(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (_) => TallSheet(
      builder: (ctx, scroll) {
        final other = t.posts[1 - post];
        double worth(String id) => town.sailorBonusOf(id, t.place) + (Duo.of([id, other]) != null ? 5 : 0) - (p.sailorBusy(id) ? 0.01 : 0);
        final list = p.ownedSailors.where((id) => id != other && id != t.posts[post]).toList()..sort((a, b) => worth(b).compareTo(worth(a)));
        void choose(String? id) {
          town.hire(t, post, id);
          Feel.medium();
          Navigator.pop(ctx);
        }

        return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(14, 10, 14, 24), children: [
          Text(t.place.label, style: Sea.titleStyle, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          if (t.posts[post] != null) ...[
            RopeButton(label: tr('Libérer le poste', 'Free the post'), height: 48, fontSize: 16, color: const Color(0xFF7D9BA3), shadow: const Color(0xFF5E7A82), onTap: () => choose(null)),
            const SizedBox(height: 12),
          ],
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('Aucun autre marin. Ils se trouvent dans les paquets de cartes et sur la route des récompenses.', 'No other sailor. Find them in card packs and on the reward road.'), textAlign: TextAlign.center, style: _PlaceSheetState._soft),
            ),
          for (final (i, id) in list.indexed)
            GestureDetector(
              onTap: () => choose(id),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                decoration: Sea.row(i, rare: Duo.of([id, other]) != null),
                child: Row(children: [
                  SailorFace(cardById(id)!, size: 54),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(cardById(id)!.name, style: _PlaceSheetState._strong),
                      Text(
                          Duo.of([id, other])?.label ??
                              p.fleet.values.where((b) => b.sailor == id).firstOrNull?.type.label ??
                              town.postOf(id)?.label ??
                              tr('Libre', 'Free'),
                          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                    ]),
                  ),
                  if (sailorPlace[id] == t.place) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.favorite_rounded, color: Sea.coral, size: 20)),
                  Text(Duo.of([id, other]) != null ? '×2' : '+${(town.sailorBonusOf(id, t.place) * 100).round()}$pct', style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 19)),
                ]),
              ),
            ),
        ]);
      },
    ),
  );
}

Future<void> _openLoot(BuildContext context, Player p, Boat b) async {
  final loot = p.claimExcursion(b);
  if (loot == null) return;
  await showExcursionLoot(context, loot);
  if (context.mounted && (!p.deferCardDraws || p.nextPickIsStarter)) await drawPendingCards(context, p, Random());
}

/// Ouvre les butins de tous les bateaux rentrés.
Future<void> _openExcursions(BuildContext context, Player p) async {
  for (final b in p.fleet.values.where((b) => b.excursion != null && !b.away()).toList()) {
    if (context.mounted) await _openLoot(context, p, b);
  }
}

// --- La vie autour des îles ---

class _SeaPainter extends CustomPainter {
  const _SeaPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(r, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF12768F), Color(0xFF2FB9C9), Color(0xFF55D3D3)]).createShader(r));
    final rng = Random(5);
    final foam = Paint()
      ..color = const Color(0x33FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 70; i++) {
      final x = rng.nextDouble() * s.width, y = rng.nextDouble() * s.height, l = 12 + rng.nextDouble() * 16;
      canvas.drawPath(Path()..moveTo(x, y)..quadraticBezierTo(x + l / 4, y - 4, x + l / 2, y)..quadraticBezierTo(x + l * 0.75, y + 4, x + l, y), foam);
    }
  }

  @override
  bool shouldRepaint(_SeaPainter old) => false;
}

/// Centre d'une île dans la page.
Offset _islandAt(Size s, double bottom, int row, int col) {
  final w = s.width * islandShare;
  return Offset(_islandLeft(col) * s.width + w / 2, s.height - bottom - row * s.width * _rowShare - (col == 0 ? 0 : 44) - 26 - w * (12.2 - 5) / 21);
}

/// Les passerelles de bois entre les îles.
class _BridgePainter extends CustomPainter {
  _BridgePainter(this.rows, this.bottom);
  final List<List<TownSpot?>> rows;
  final double bottom;

  @override
  void paint(Canvas canvas, Size s) {
    void bridge(Offset a, Offset b) {
      final d = (b - a) / (b - a).distance, n = Offset(-d.dy, d.dx) * 9;
      canvas.drawPath(Path()..addPolygon([a + n + const Offset(0, 7), b + n + const Offset(0, 7), b - n + const Offset(0, 7), a - n + const Offset(0, 7)], true), Paint()..color = const Color(0x55063A4A));
      canvas.drawPath(Path()..addPolygon([a + n, b + n, b - n, a - n], true), Paint()..color = const Color(0xFFCB9560));
      final line = Paint()
        ..color = const Color(0xFF9C6A3C)
        ..strokeWidth = 1.6;
      for (var t = 0.0; t < (b - a).distance; t += 9) {
        canvas.drawLine(a + d * t + n, a + d * t - n, line);
      }
    }

    for (var i = 0; i < rows.length; i++) {
      if (!rows[i].contains(null)) bridge(_islandAt(s, bottom, i, 0), _islandAt(s, bottom, i, 1));
      if (i + 1 < rows.length) {
        var col = i.isEven ? 1 : 0;
        if (rows[i][col] == null || rows[i + 1][col] == null) col = 1 - col;
        bridge(_islandAt(s, bottom, i, col), _islandAt(s, bottom, i + 1, col));
      }
    }
  }

  @override
  bool shouldRepaint(_BridgePainter old) => old.bottom != bottom || old.rows.length != rows.length || old.rows.first.first != rows.first.first;
}

/// Ce qui bouge : les marins sur les passerelles, la fumée du fumoir, le faisceau du phare, les mouettes.
class _LifePainter extends CustomPainter {
  _LifePainter(this.life, this.rows, this.bottom, this.has) : super(repaint: life);
  final Animation<double> life;
  final List<List<TownSpot?>> rows;
  final double bottom;
  final bool Function(Place) has;

  @override
  void paint(Canvas canvas, Size s) {
    final t = life.value;
    for (var i = 0; i < rows.length; i++) {
      final walkers = rows[i].map((x) => x?.place).whereType<Place>().where(has).length;
      if (walkers < 2) continue;
      final a = _islandAt(s, bottom, i, 0), b = _islandAt(s, bottom, i, 1);
      for (var k = 0; k < 2; k++) {
        final u = (t + k * 0.5 + i * 0.17) % 1, v = 0.36 + 0.28 * (u < 0.5 ? u * 2 : 2 - u * 2);
        _walker(canvas, a, b, v, who: (i * 2 + k) % _walkers, back: u >= 0.5, dy: k == 0 ? -5 : 5);
      }
    }
    if (has(Place.fumoir)) {
      final o = _islandAt(s, bottom, rows.indexWhere((r) => r.contains(TownSpot.fumoir)), 1) + Offset(s.width * 0.19, -s.width * 0.47) * islandShare;
      for (var i = 0; i < 5; i++) {
        final u = (t * 2 + i / 5) % 1;
        canvas.drawCircle(o + Offset(10 * sin(u * 4 + i), -46 * u), 4 + 8 * u, Paint()..color = Colors.white.withValues(alpha: 0.55 * (1 - u)));
      }
    }
    for (var i = 0; i < 3; i++) {
      final u = (t + i / 3) % 1;
      final o = Offset(-20 + (s.width + 40) * u, s.height * (0.25 + 0.27 * i) + 18 * sin(u * 9 + i));
      final f = 5 * sin(t * 2 * pi * 10 + i);
      canvas.drawPath(
          Path()..moveTo(o.dx - 11, o.dy - f)..quadraticBezierTo(o.dx - 4, o.dy - 5, o.dx, o.dy)..quadraticBezierTo(o.dx + 4, o.dy - 5, o.dx + 11, o.dy - f),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round);
    }
  }

  /// Passants : une colonne par personnage dans passants.webp, la foulée au-dessus, les pieds joints en dessous.
  static const _walkers = 8, _walkerSize = 42.0, _stride = 8.0;

  /// Un passant sur le pont de [a] à [b], tourné vers là où il va. Ses pas suivent la distance, il ne glisse pas.
  static void _walker(Canvas c, Offset a, Offset b, double v, {required int who, required bool back, required double dy}) {
    final sheet = Sprites.town['passants'];
    if (sheet == null) return;
    final walked = (b - a).distance * v / _stride, step = walked.floor();
    final o = Offset.lerp(a, b, v)! + Offset(0, dy);
    final cell = Size(sheet.width / _walkers, sheet.height / 2);
    c.drawOval(Rect.fromCenter(center: o, width: 20, height: 6), Paint()..color = const Color(0x44063A4A));
    c.save();
    c.translate(o.dx, o.dy + 1 - 1.5 * sin((walked - step) * pi));
    if (back) c.scale(-1, 1);
    c.drawImageRect(sheet, Rect.fromLTWH(who * cell.width, step.isEven ? 0 : cell.height, cell.width, cell.height),
        const Rect.fromLTWH(-_walkerSize / 2, -_walkerSize, _walkerSize, _walkerSize), Paint()..filterQuality = FilterQuality.medium);
    c.restore();
  }

  @override
  bool shouldRepaint(_LifePainter old) => old.bottom != bottom || old.rows.length != rows.length;
}
