import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/endgame.dart' show bathyscapheMinAsc;
import '../data/road.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../game/boat_painter.dart';
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/player.dart';
import 'boss_book.dart';
import 'fx.dart' show SunburstPainter, drawPendingCards, pickDuplicate;
import 'sheets.dart' show FishIcon;
import 'theme.dart';
import 'chest_show.dart';

/// La route des récompenses : une remontée de rivière, du niveau 1 en bas vers le large en haut.
/// Le bateau est au niveau du joueur, les prochaines récompenses se voient au-dessus.
Future<void> showRoad(BuildContext context, Player player) => Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => RoadScreen(player: player),
      // Les monnaies ne glissent pas avec la page.
      transitionsBuilder: (_, a, _, child) => Stack(fit: StackFit.expand, children: [
        SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
        const WalletLayer(),
      ]),
    ));

/// Ce que dit une récompense en un mot ou un nombre.
String roadLabel(Player p, RoadReward r) {
  final g = p.roadGains(r);
  return switch (r.gift) {
    RoadGift.gold || RoadGift.scales || RoadGift.pearls || RoadGift.nacre => shortNumber(g.values.first),
    RoadGift.boat => tr('Barque', 'Rowboat'),
    RoadGift.bait => tr('Appât', 'Bait'),
    RoadGift.duplicate => tr('Doublon', 'Duplicate'),
    RoadGift.sailor => tr('Marin', 'Sailor'),
    RoadGift.draw => tr('Carte', 'Card'),
    RoadGift.chest when r.sunken => tr('Coffre englouti', 'Sunken chest'),
    RoadGift.chest => tr('Grand coffre', 'Great chest'),
  };
}

/// Le coffre d'un monde englouti : bleui par les grands fonds, avec sa nacre noire.
class SunkenChest extends StatelessWidget {
  const SunkenChest({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(clipBehavior: Clip.none, children: [
          ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              0.25, 0.25, 0.05, 0, 0, //
              0.20, 0.65, 0.10, 0, 14, //
              0.25, 0.50, 0.45, 0, 40, //
              0, 0, 0, 1, 0,
            ]),
            child: GameIcon('chest', size: size),
          ),
          Positioned(right: -size * 0.06, bottom: -size * 0.04, child: GameIcon('black_nacre', size: size * 0.46)),
        ]),
      );
}

/// Image d'une récompense : une carte prend la couleur de sa rareté garantie.
class RoadGiftIcon extends StatelessWidget {
  const RoadGiftIcon(this.reward, {super.key, this.size = 40});
  final RoadReward reward;
  final double size;

  @override
  Widget build(BuildContext context) => switch (reward.gift) {
        RoadGift.draw => CardLogo(reward.min.color, size: size, symbol: reward.min.index >= CardRarity.legendaire.index ? Icons.workspace_premium_rounded : Icons.star_rounded),
        RoadGift.duplicate => SizedBox(
            width: size,
            height: size,
            child: Stack(children: [
              Positioned(left: 0, top: 0, child: CardLogo(const Color(0xFF8FB7C4), size: size * 0.82)),
              Positioned(right: 0, bottom: 0, child: CardLogo(Sea.teal, size: size * 0.82, symbol: Icons.add_rounded)),
            ]),
          ),
        RoadGift.sailor => CardLogo(Sea.title, size: size, symbol: Icons.anchor_rounded),
        RoadGift.chest when reward.sunken => SunkenChest(size: size),
        RoadGift.bait => Icon(Icons.phishing_rounded, size: size, color: Sea.coral),
        _ => GameIcon(reward.icon, size: size),
      };
}

enum _Kind { level, region, boat, record }

class _Row {
  const _Row(this.kind, this.level, [this.region]);
  final _Kind kind;
  final int level;
  final RoadRegion? region;

  double get height => switch (kind) { _Kind.level => 96, _Kind.region => 132, _Kind.boat => 118, _Kind.record => 54 };
}

class RoadScreen extends StatefulWidget {
  const RoadScreen({super.key, required this.player});
  final Player player;

  @override
  State<RoadScreen> createState() => _RoadScreenState();
}

class _RoadScreenState extends State<RoadScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  final _rng = Random();
  bool _busy = false;
  late final ScrollController _scroll;
  late List<_Row> _rows;

  Player get p => widget.player;

  @override
  void initState() {
    super.initState();
    _rows = _build();
    _scroll = ScrollController(initialScrollOffset: _offsetOf(_Kind.boat));
  }

  /// Défilement qui met la première ligne de ce genre au-dessus des boutons du bas.
  double _offsetOf(_Kind kind) => max(0, _rows.takeWhile((r) => r.kind != kind).fold(0.0, (y, r) => y + r.height) - 170);

  /// Revient au bateau. S'il est déjà là, va au record, quand une ascension les a séparés.
  void _backToMe() {
    Feel.play(Sfx.clic);
    final end = _scroll.position.maxScrollExtent;
    final boat = min(end, _offsetOf(_Kind.boat));
    final there = (_scroll.offset - boat).abs() < 40 && _rows.any((r) => r.kind == _Kind.record);
    final to = there ? min(end, _offsetOf(_Kind.record)) : boat;
    // De très loin, on saute près du but : faire défiler toute la route ferait ramer.
    if ((_scroll.offset - to).abs() > 2400) _scroll.jumpTo(to + (_scroll.offset > to ? 1200 : -1200));
    _scroll.animateTo(to, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
  }

  /// Du bas vers le haut : les niveaux qui donnent quelque chose, les régions, le bateau et le record.
  List<_Row> _build() {
    final best = p.bestLevelEver, level = p.level;
    final top = ((max(260, best + 160) / 100).ceil()) * 100;
    final out = <_Row>[];
    var boat = false, record = best <= level;
    for (var l = 1; l <= top; l++) {
      for (final r in RoadRegion.values) {
        if (r.from == l) out.add(_Row(_Kind.region, l, r));
      }
      if (onRoad(l)) out.add(_Row(_Kind.level, l));
      if (!boat && l == level) {
        out.add(_Row(_Kind.boat, l));
        boat = true;
      }
      if (!record && l == best) {
        out.add(_Row(_Kind.record, l));
        record = true;
      }
    }
    // Plus loin, seulement les mondes qui restent à découvrir.
    for (final r in RoadRegion.values) {
      if (r.from > top) out.add(_Row(_Kind.region, r.from, r));
    }
    return out;
  }

  @override
  void dispose() {
    _pulse.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Offset _center(BuildContext c) {
    final rb = c.findRenderObject() as RenderBox?;
    return rb == null ? Offset.zero : rb.localToGlobal(rb.size.center(Offset.zero));
  }

  /// Une seule récompense à la fois : l'animation finit avant la suivante.
  Future<void> _guard(Future<void> Function() run) async {
    if (_busy) return;
    _busy = true;
    try {
      await run();
    } finally {
      _busy = false;
    }
  }

  void _collect(BuildContext from, List<int> levels) {
    final gains = <String, int>{};
    for (final l in levels) {
      p.claimRoad(l, opens: false).forEach((k, v) => gains[k] = (gains[k] ?? 0) + v);
    }
    Feel.play(Sfx.pieces);
    Feel.medium();
    if (gains.isEmpty) return;
    Wallet.hold(gains);
    Wallet.fly(context, _center(from), gains);
  }

  Future<void> _open(int level) => _guard(() async {
        final rewards = roadRewardsAt(level).where((r) => r.gift.opens).toList();
        final picksBefore = p.pendingCardPicks;
        final duplicate = rewards.any((r) => r.gift == RoadGift.duplicate) && p.doublonTargets.isNotEmpty;
        final gains = p.claimRoad(level, opens: true);
        final chest = rewards.any((r) => r.gift == RoadGift.chest), sunken = rewards.any((r) => r.sunken);
        if (gains.isNotEmpty) {
          Wallet.hold(gains);
          if (chest && mounted) {
            await showChestOpening(context, sunken ? tr('Coffre du ${RoadRegion.at(level).label.replaceFirst('M', 'm')}', 'Chest of ${RoadRegion.at(level).label}') : tr('Grand coffre du niveau $level', 'Great chest of level $level'), gains, big: true, sunken: sunken, card: p.pendingCardPicks > picksBefore, fly: false);
          }
          if (mounted) {
            final size = MediaQuery.sizeOf(context);
            Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
          } else {
            Wallet.release(gains);
          }
        }
        for (var i = p.pendingCardPicks - picksBefore; i > 0 && mounted; i--) {
          await drawPendingCards(context, p, _rng, one: true);
        }
        if (duplicate && mounted) {
          final c = await pickDuplicate(context, p, _rng);
          if (c != null) p.giveDuplicate(c.id);
        }
      });

  /// Toute la route d'un coup, avec un seul récapitulatif. Les cartes attendent sur l'accueil.
  Future<void> _openAll() => _guard(() async {
        final all = p.claimWholeRoad();
        final gains = all.gains;
        Wallet.hold(gains);
        await showChestOpening(context, tr('Tout est ouvert !', 'All opened!'), gains, big: true, fly: false, notes: [
          if (all.boat) tr('La barque est à toi', 'The rowboat is yours'),
          if (all.bait > 0) tr('${Player.roadBait.label} : ${all.bait} plongées', '${Player.roadBait.label}: ${all.bait} dives'),
          if (all.cards > 0) all.cards > 1 ? tr('${all.cards} cartes mises de côté', '${all.cards} cards set aside') : tr('1 carte mise de côté', '1 card set aside'),
          if (all.duplicates > 0) all.duplicates > 1 ? tr('${all.duplicates} doublons à choisir', '${all.duplicates} duplicates to choose') : tr('1 doublon à choisir', '1 duplicate to choose'),
          if (all.cards + all.duplicates > 0) tr('Ouvre-les quand tu veux depuis l\'accueil', 'Open them whenever you like from the home screen'),
        ]);
        if (mounted) {
          final size = MediaQuery.sizeOf(context);
          Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
        } else {
          Wallet.release(gains);
        }
      });

  Future<void> _milestone() => _guard(() => drawPendingCards(context, p, _rng, one: true));

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: const Color(0xFF1C9DB4),
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final piles = p.roadWaiting(opens: false), gifts = p.roadWaiting(opens: true);
          return Stack(children: [
            Positioned.fill(
              child: ListView.builder(
                controller: _scroll,
                reverse: true,
                padding: EdgeInsets.only(bottom: 96 + pad.bottom, top: 150 + pad.top),
                itemCount: _rows.length,
                itemExtentBuilder: (i, _) => i < _rows.length ? _rows[i].height : null,
                itemBuilder: (_, i) => _row(i),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Padding(
                padding: EdgeInsets.fromLTRB(8 + BackArrow.size + 8, pad.top + 62, 12, 14),
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _backToMe, child: _BigChest(player: p)),
              ),
            ),
            // Sous les monnaies.
            Positioned(left: 8, top: pad.top + 62, child: const BackArrow()),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12 + pad.bottom,
              child: Row(children: [
                if (piles.isNotEmpty || gifts.isNotEmpty)
                  Expanded(
                    child: Builder(
                      builder: (b) => RopeButton(
                        label: gifts.length > 1 ? tr('Tout ouvrir (${gifts.length})', 'Open all (${gifts.length})') : (piles.isNotEmpty ? tr('Tout récupérer', 'Collect all') : tr('Ouvrir', 'Open')),
                        icon: gifts.length > 1 || piles.isEmpty ? 'chest' : 'coin',
                        height: 54,
                        onTap: () => gifts.length > 1 ? _openAll() : (piles.isNotEmpty ? _collect(b, piles) : _open(gifts.first)),
                      ),
                    ),
                  ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _row(int i) {
    final r = _rows[i];
    // Couleur de l'eau au bas et au haut de la ligne : les régions se fondent l'une dans l'autre.
    final here = _water(r.level), above = i + 1 < _rows.length ? _water(_rows[i + 1].level) : here;
    return CustomPaint(
      painter: _WaterPainter(i, here, above, r.kind == _Kind.level || r.kind == _Kind.boat || r.kind == _Kind.record, r.level <= p.bestLevelEver, RoadRegion.at(r.level)),
      child: switch (r.kind) {
        _Kind.level => _LevelRow(
            player: p,
            level: r.level,
            left: i.isOdd,
            pulse: _pulse,
            onCollect: (c) => _guard(() async => _collect(c, [r.level])),
            onOpen: () => _open(r.level),
            onMilestone: _milestone,
          ),
        _Kind.region => _RegionBanner(player: p, region: r.region!),
        _Kind.boat => _BoatRow(player: p, pulse: _pulse),
        _Kind.record => Center(
            child: _Pill(tr('Ton record : niveau ${p.bestLevelEver}', 'Your record: level ${p.bestLevelEver}'), Sea.rare, icon: Icons.flag_rounded),
          ),
      },
    );
  }

  static Color _water(int level) {
    const c = {
      RoadRegion.crique: Color(0xFF35C6CB),
      RoadRegion.large: Color(0xFF1B8FC4),
      RoadRegion.prehistoire: Color(0xFF2E9E86),
      RoadRegion.volcans: Color(0xFFB4532C),
      RoadRegion.astral: Color(0xFF3B3F94),
      RoadRegion.englouti1: Color(0xFF0D3F6B),
      RoadRegion.englouti2: Color(0xFF0E4A44),
      RoadRegion.englouti3: Color(0xFF4C1A22),
      RoadRegion.englouti4: Color(0xFF221A5C),
    };
    return c[RoadRegion.at(level)]!;
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color, {this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white, width: 2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, color: Colors.white, size: 18), const SizedBox(width: 6)],
          Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
        ]),
      );
}

/// Le prochain grand coffre, toujours affiché en haut.
class _BigChest extends StatelessWidget {
  const _BigChest({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final best = player.bestLevelEver, at = nextBigChest(best);
    final sunken = roadRewardsAt(at).any((r) => r.sunken), name = sunken ? tr('Coffre englouti', 'Sunken chest') : tr('Grand coffre', 'Great chest');
    var from = at - 1;
    while (from > 0 && !roadRewardsAt(from).any((r) => r.gift == RoadGift.chest)) {
      from--;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFFF3C9), Color(0xFFFFE0B8)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Sea.rare, width: 3),
      ),
      child: Row(children: [
        sunken ? const SunkenChest(size: 52) : const GameIcon('chest', size: 52),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                at - best > 1
                    ? tr('$name dans ${at - best} niveaux', '$name in ${at - best} levels')
                    : tr('$name au prochain niveau', '$name at the next level'),
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ProgressLine(value: (best - from) / (at - from), color: Sea.rare, height: 12)),
              const SizedBox(width: 8),
              Text(tr('Niv. $at', 'Lv. $at'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Où passe le chenal, à la hauteur de la ligne [i] (de -1 à 1).
double _bend(double i) => sin(i * 0.8) * 0.5 + sin(i * 0.37) * 0.3;
double _channelX(double w, double i) => w / 2 + _bend(i) * 16;

/// L'eau, le chenal en pointillé et quelques vagues.
class _WaterPainter extends CustomPainter {
  _WaterPainter(this.i, this.low, this.high, this.path, this.reached, this.region);
  final int i;
  final Color low, high;
  final bool path, reached;
  final RoadRegion region;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Un pixel de plus : pas de trait entre deux lignes.
    final r = Rect.fromLTWH(0, 0, w, h + 1);
    canvas.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [low, high]).createShader(r));
    final rng = Random(i * 7919);
    final foam = Paint()
      ..color = const Color(0x2EFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    if (region == RoadRegion.astral) {
      for (var k = 0; k < 14; k++) {
        canvas.drawCircle(Offset(rng.nextDouble() * w, rng.nextDouble() * h), 0.8 + rng.nextDouble() * 1.8, Paint()..color = Colors.white.withValues(alpha: 0.35 + rng.nextDouble() * 0.5));
      }
    } else if (region.sunken) {
      for (var k = 0; k < 6; k++) {
        canvas.drawCircle(Offset(rng.nextDouble() * w, rng.nextDouble() * h), 2 + rng.nextDouble() * 5, foam..strokeWidth = 1.8);
      }
    } else {
      for (var k = 0; k < 4; k++) {
        final x = rng.nextDouble() * w, y = 8 + rng.nextDouble() * (h - 16), l = 14 + rng.nextDouble() * 18;
        canvas.drawPath(Path()..moveTo(x, y)..quadraticBezierTo(x + l / 4, y - 5, x + l / 2, y)..quadraticBezierTo(x + l * 0.75, y + 5, x + l, y), foam);
      }
    }
    _shores(canvas, size, rng);
    if (!path) return;
    final line = Paint()
      ..color = reached ? const Color(0xFFFFE9A8) : const Color(0x66FFFFFF)
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    const n = 6;
    for (var k = 0; k < n; k++) {
      final a = (k + 0.2) / n, b = (k + 0.62) / n;
      canvas.drawLine(Offset(_channelX(w, i + a), h * (1 - a)), Offset(_channelX(w, i + b), h * (1 - b)), line);
    }
  }

  /// Un bout de rive de temps en temps : sable et palmier, rochers, fougères, lave ou planète.
  void _shores(Canvas canvas, Size size, Random rng) {
    if (rng.nextInt(region.sunken ? 2 : 3) != 0) return;
    final onLeft = i.isEven;
    final x = onLeft ? 0.0 : size.width, y = size.height * (0.35 + 0.3 * rng.nextDouble());
    final dir = onLeft ? 1.0 : -1.0;
    void blob(Color c, double r, [double dy = 0]) => canvas.drawOval(Rect.fromCenter(center: Offset(x, y + dy), width: r * 2, height: r * 1.1), Paint()..color = c);
    // Les îles et les astres dessinés, posés sur la rive ; le code reste là tant qu'ils ne sont pas chargés.
    final names = switch (region) {
      RoadRegion.crique => const ['ile_palmier', 'recif', 'ile_epave'],
      RoadRegion.large => const ['ile_phare', 'bouee', 'recif'],
      RoadRegion.volcans => const ['monde_volcan'],
      RoadRegion.astral => const ['monde_astral'],
      _ => const <String>[],
    };
    final img = names.isEmpty ? null : Sprites.icons[names[rng.nextInt(names.length)]];
    if (img != null) {
      final k = 84 / max(img.width, img.height);
      final dw = img.width * k, dh = img.height * k;
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(onLeft ? 2 : size.width - dw - 2, y - dh * 0.6, dw, dh),
          Paint()..filterQuality = FilterQuality.medium);
      return;
    }
    switch (region) {
      case RoadRegion.crique:
      case RoadRegion.large:
        blob(const Color(0x55FFFFFF), 62);
        blob(const Color(0xFFF4DDA6), 52);
        blob(region == RoadRegion.crique ? const Color(0xFF7CC46A) : const Color(0xFF8E9AA3), 34, -5);
        final trunk = Paint()
          ..color = const Color(0xFF9A6B3F)
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round;
        if (region == RoadRegion.crique) {
          final top = Offset(x + dir * 30, y - 44);
          canvas.drawLine(Offset(x + dir * 20, y - 8), top, trunk);
          for (var k = 0; k < 6; k++) {
            final a = k * pi / 3 + 0.3;
            final tip = top + Offset(cos(a) * 24, sin(a) * 11 + 6);
            canvas.drawPath(Path()..moveTo(top.dx, top.dy)..quadraticBezierTo(top.dx + cos(a) * 14, top.dy + sin(a) * 6 - 10, tip.dx, tip.dy),
                Paint()
                  ..color = const Color(0xFF3E9B54)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 6
                  ..strokeCap = StrokeCap.round);
          }
        }
      case RoadRegion.prehistoire:
        blob(const Color(0xFF1D6E5D), 54);
        for (var k = 0; k < 5; k++) {
          final base = Offset(x + dir * (6 + k * 8), y - 4);
          canvas.drawPath(
              Path()..moveTo(base.dx, base.dy)..quadraticBezierTo(base.dx + dir * 4, base.dy - 30, base.dx + dir * (14 + k * 2), base.dy - 34 + k * 5),
              Paint()
                ..color = const Color(0xFF8BD18C)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 5
                ..strokeCap = StrokeCap.round);
        }
      case RoadRegion.volcans:
        final cx = x + dir * 26;
        canvas.drawPath(Path()..moveTo(cx - 52, y + 22)..lineTo(cx - 12, y - 34)..lineTo(cx + 12, y - 34)..lineTo(cx + 52, y + 22)..close(), Paint()..color = const Color(0xFF4A211B));
        canvas.drawPath(Path()..moveTo(cx - 12, y - 34)..lineTo(cx + 12, y - 34)..lineTo(cx + 5, y - 8)..lineTo(cx - 2, y - 20)..lineTo(cx - 7, y - 4)..close(), Paint()..color = const Color(0xFFFFA63D));
      case RoadRegion.astral:
        final c = Offset(x + dir * 30, y);
        canvas.drawCircle(c, 22, Paint()..color = const Color(0xFFB388FF));
        canvas.drawCircle(c - const Offset(6, 6), 9, Paint()..color = const Color(0x55FFFFFF));
        canvas.drawOval(
            Rect.fromCenter(center: c, width: 74, height: 16),
            Paint()
              ..color = const Color(0xFFFFE0A3)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4);
      case RoadRegion.englouti1:
      case RoadRegion.englouti2:
      case RoadRegion.englouti3:
      case RoadRegion.englouti4:
        blob(Color.lerp(low, Colors.black, 0.35)!, 66, 24);
        canvas.save();
        canvas.translate(x, y + 30);
        canvas.scale(dir, 1);
        drawRuins(canvas, region.world, rng.nextInt(2));
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_WaterPainter old) => old.low != low || old.high != high || old.reached != reached || old.i != i;
}

/// Ruines d'un monde englouti, posées sur (0, 0) et tournées vers la droite : temple brisé, squelette géant,
/// forge noire ou cristaux.
void drawRuins(Canvas canvas, int world, int shape) {
  final ink = Paint()
    ..color = const Color(0xFF0A1B2B)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  void part(Path p, Color c) {
    canvas.drawPath(p, Paint()..color = c);
    canvas.drawPath(p, ink);
  }

  void column(double x, double h, Color c, {bool broken = false}) {
    final shaft = Path()..moveTo(x - 7, 0)..lineTo(x - 6, -h);
    broken ? (shaft..lineTo(x - 1, -h - 7)..lineTo(x + 2, -h + 1)..lineTo(x + 6, -h - 4)) : shaft.lineTo(x + 6, -h);
    part(shaft..lineTo(x + 7, 0)..close(), c);
    canvas.drawLine(Offset(x - 1.5, -5), Offset(x - 1.5, -h + 5), Paint()..color = const Color(0x40102838)..strokeWidth = 2);
    canvas.drawLine(Offset(x + 2.5, -5), Offset(x + 2.5, -h + 5), Paint()..color = const Color(0x40102838)..strokeWidth = 2);
    part(Path()..addRRect(RRect.fromLTRBR(x - 10, -5, x + 10, 2, const Radius.circular(2))), c);
    if (!broken) part(Path()..addRRect(RRect.fromLTRBR(x - 10, -h - 5, x + 10, -h + 1, const Radius.circular(2))), c);
  }

  switch (world) {
    case 1:
      // Cage thoracique échouée.
      const bone = Color(0xFFD9D3B4);
      for (var k = 0; k < 4; k++) {
        final x = 8.0 + k * 15, h = 52.0 - (k - 1).abs() * 8;
        part(Path()..moveTo(x - 4, 0)..quadraticBezierTo(x - 6, -h * 0.8, x + 14, -h)..quadraticBezierTo(x + 3, -h * 0.6, x + 5, 0)..close(), bone);
      }
      part(Path()..addRRect(RRect.fromLTRBR(-4, -5, 66, 3, const Radius.circular(4))), bone);
    case 3:
      for (final (x, h, l, c) in const [(8.0, 40.0, -6.0, Color(0xFF8E6BE8)), (40.0, 34.0, 8.0, Color(0xFF6FC7F2)), (24.0, 62.0, 2.0, Color(0xFFB79CFF))]) {
        part(Path()..moveTo(x - 9, 0)..lineTo(x - 8 + l, -h * 0.72)..lineTo(x + l, -h)..lineTo(x + 8 + l, -h * 0.72)..lineTo(x + 9, 0)..close(), c);
        canvas.drawPath(Path()..moveTo(x, 0)..lineTo(x + l, -h + 3)..lineTo(x + 7 + l, -h * 0.72)..lineTo(x + 8, 0)..close(), Paint()..color = const Color(0x33FFFFFF));
      }
    default:
      final lava = world == 2;
      final stone = lava ? const Color(0xFF6B4A4C) : const Color(0xFFA9C3C4);
      if (shape == 0) {
        column(10, 44, stone);
        column(38, 44, stone);
        part(Path()..moveTo(-4, -49)..lineTo(24, -64)..lineTo(52, -49)..close(), stone);
        column(60, 18, stone, broken: true);
      } else {
        column(8, 54, stone);
        column(32, 34, stone, broken: true);
        column(54, 14, stone, broken: true);
      }
      if (lava) {
        final glow = Paint()
          ..color = const Color(0xFFFF9A3D)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        for (final x in [8.0, 34.0]) {
          canvas.drawPath(Path()..moveTo(x - 2, -28)..lineTo(x + 2, -20)..lineTo(x - 1, -14)..lineTo(x + 3, -7), glow);
        }
      } else {
        final weed = Paint()
          ..color = const Color(0xFF3FA37C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
        for (final x in [22.0, 28.0]) {
          canvas.drawPath(Path()..moveTo(x, 2)..quadraticBezierTo(x - 6, -8, x, -15)..quadraticBezierTo(x + 5, -21, x, -28), weed);
        }
      }
  }
}

/// Le fond du panneau d'un monde englouti : ses ruines dans l'eau sombre.
class _SunkenBanner extends CustomPainter {
  const _SunkenBanner(this.world);
  final int world;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width * 0.56, size.height + 1);
    canvas.saveLayer(null, Paint()..color = const Color(0x73FFFFFF));
    drawRuins(canvas, world, 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SunkenBanner old) => old.world != world;
}

const _sunkenColors = [
  [Color(0xFF1A6C9C), Color(0xFF082B4C)],
  [Color(0xFF1B7A6C), Color(0xFF07302D)],
  [Color(0xFF8E3230), Color(0xFF300D14)],
  [Color(0xFF4A3AA6), Color(0xFF150F3E)],
];

class _RegionBanner extends StatelessWidget {
  const _RegionBanner({required this.player, required this.region});
  final Player player;
  final RoadRegion region;

  @override
  Widget build(BuildContext context) {
    final w = region.world;
    final sunken = region.sunken;
    final open = sunken ? player.abyssUnlockedOf(w) : w == 0 || player.worldUnlocked(w);
    // Un monde englouti montre son dernier boss.
    final fish = sunken ? bossLadderOf(w).last : allSpecies.where((s) => s.world == w && s.boss).elementAtOrNull(region == RoadRegion.large ? 3 : 1);
    final (got, all) = player.bossStarsOf(w, sunken: sunken);
    final asc = sunken ? bathyscapheMinAsc[w] : Player.worldAscensions[w];
    final ink = sunken ? Colors.white : Sea.ink;
    final text = sunken
        ? (player.ascensions < asc ? tr('À débloquer : $asc ascensions', 'To unlock: $asc ascensions') : tr('À débloquer : bathyscaphe niveau ${w + 1}', 'To unlock: bathyscaphe level ${w + 1}'))
        : player.ascensions < asc
            ? tr('À débloquer : niveau ${region.from} et $asc ascensions', 'To unlock: level ${region.from} and $asc ascensions')
            : tr('À débloquer : niveau ${region.from}', 'To unlock: level ${region.from}');
    return Center(
      child: GestureDetector(
        onTap: open
            ? () {
                Feel.play(Sfx.clic);
                showBossBook(context, player, world: w, sunken: sunken);
              }
            : null,
        child: Container(
        height: 104,
        margin: const EdgeInsets.symmetric(horizontal: 18),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: sunken ? null : Sea.cream,
          gradient: sunken ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _sunkenColors[w]) : null,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: sunken ? const Color(0xFFBFE4E2) : Colors.white, width: 4),
          boxShadow: const [BoxShadow(color: Color(0x44003250), blurRadius: 12, offset: Offset(0, 6))],
        ),
        child: CustomPaint(
          painter: sunken ? _SunkenBanner(w) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
            child: Row(children: [
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text(region.label, style: Sea.titleStyle.copyWith(fontSize: 22, color: sunken ? Colors.white : null))),
              if (open && region != RoadRegion.crique) ...[
                const SizedBox(height: 6),
                BossStarCount(got, all),
              ],
              if (!open) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.lock_rounded, color: sunken ? Sea.gold : Sea.coralShadow, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(text, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 14, height: 1.15)),
                  ),
                ]),
              ],
            ]),
          ),
          if (fish != null) FishIcon(species: fish, size: 116, silhouette: !open),
        ]),
          ),
        ),
        ),
      ),
    );
  }
}

class _BoatRow extends StatelessWidget {
  const _BoatRow({required this.player, required this.pulse});
  final Player player;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final (cur, need) = player.levelProgress;
    return Stack(alignment: Alignment.center, children: [
      Positioned(
        top: 0,
        child: AnimatedBuilder(
          animation: pulse,
          builder: (_, child) => Transform.rotate(angle: sin(pulse.value * 2 * pi) * 0.04, child: child),
          child: const SizedBox(width: 150, height: 82, child: CustomPaint(painter: _BoatPainter())),
        ),
      ),
      Positioned(
        bottom: 4,
        child: Container(
          width: 178,
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 7),
          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.coral, width: 3)),
          child: Row(children: [
            Text(tr('Niv. ${player.level}', 'Lv. ${player.level}'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
            const SizedBox(width: 8),
            Expanded(child: ProgressLine(value: cur / need, color: Sea.coral, height: 9)),
          ]),
        ),
      ),
    ]);
  }
}

class _BoatPainter extends CustomPainter {
  const _BoatPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(Rect.fromCenter(center: Offset(size.width / 2, size.height - 8), width: 132, height: 16), Paint()..color = const Color(0x55FFFFFF));
    canvas.save();
    canvas.translate(size.width / 2, size.height - 12);
    canvas.scale(0.5);
    drawBoat(canvas, Offset.zero);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoatPainter old) => false;
}

enum _State { ahead, ready, done }

class _LevelRow extends StatelessWidget {
  const _LevelRow(
      {required this.player, required this.level, required this.left, required this.pulse, required this.onCollect, required this.onOpen, required this.onMilestone});
  final Player player;
  final int level;
  final bool left;
  final Animation<double> pulse;
  final ValueChanged<BuildContext> onCollect;
  final VoidCallback onOpen, onMilestone;

  @override
  Widget build(BuildContext context) {
    _State part(bool opens) => player.roadTaken(level, opens: opens) ? _State.done : (level <= player.bestLevelEver ? _State.ready : _State.ahead);
    final rewards = roadRewardsAt(level);
    final milestone = cardMilestones.contains(level);
    final tiles = <Widget>[
      for (final r in rewards)
        _Tile(
          state: part(r.gift.opens),
          pulse: pulse,
          big: r.gift == RoadGift.chest,
          icon: RoadGiftIcon(r, size: r.gift == RoadGift.chest ? 46 : 36),
          label: roadLabel(player, r),
          onTap: r.gift.opens ? (_) => onOpen() : onCollect,
        ),
      if (milestone)
        _Tile(
          // Revient à chaque ascension : son état suit le niveau du moment.
          state: player.level < level ? _State.ahead : (player.milestoneDone(level) || player.pendingCardPicks <= 0 ? _State.done : _State.ready),
          pulse: pulse,
          icon: const GameIcon('card', size: 40),
          label: tr('Carte', 'Card'),
          onTap: (_) => onMilestone(),
        ),
    ];
    final side = Expanded(
      child: Align(
        alignment: left ? Alignment.centerRight : Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [for (final t in left ? tiles.reversed : tiles) Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: t)]),
        ),
      ),
    );
    final reached = level <= player.bestLevelEver;
    final badge = Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: reached ? Sea.rare : const Color(0xFF0C5E73),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: FittedBox(child: Text('$level', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: left ? [side, badge, const Spacer()] : [const Spacer(), badge, side]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.state, required this.pulse, required this.icon, required this.label, required this.onTap, this.big = false});
  final _State state;
  final Animation<double> pulse;
  final Widget icon;
  final String label;
  final bool big;
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final ready = state == _State.ready, done = state == _State.done;
    final body = Container(
      width: big ? 84 : 66,
      height: big ? 86 : 74,
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
      decoration: BoxDecoration(
        color: done ? const Color(0xB3DCEFF0) : (big ? const Color(0xFFFFF0C4) : Sea.cream),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ready ? Sea.coral : (big ? Sea.rare : (done ? const Color(0x66FFFFFF) : Sea.border)), width: ready ? 4 : 2.5),
      ),
      child: Stack(alignment: Alignment.center, children: [
        Opacity(
          opacity: done ? 0.35 : 1,
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Expanded(child: Center(child: icon)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13))),
          ]),
        ),
        if (done) const Icon(Icons.check_circle_rounded, color: Color(0xFF11998D), size: 34),
      ]),
    );
    if (!ready) return body;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(context),
        child: AnimatedBuilder(
          animation: pulse,
          builder: (_, child) {
            final v = (sin(pulse.value * 2 * pi) + 1) / 2;
            return Transform.scale(
              scale: 1 + 0.05 * v,
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Sea.gold.withValues(alpha: 0.5 + 0.4 * v), blurRadius: 14 + 8 * v)]),
                child: child,
              ),
            );
          },
          child: body,
        ),
      ),
    );
  }
}

/// Un coffre reçu (cadeau, message, équipage, route, bestiaire…) : voir [ChestShow]. [fly] : les compteurs montent
/// quand les pièces y arrivent (faux quand l'appelant les fait voler lui-même). [more] : ce qui n'est pas une monnaie.
Future<void> showChestOpening(BuildContext context, String title, Map<String, int> gains,
    {bool big = false, bool card = false, bool sunken = false, List<String> notes = const [], bool fly = true, List<ChestItem> more = const []}) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => Material(
      type: MaterialType.transparency,
      child: ChestShow(
        title: title,
        gains: gains,
        big: big,
        chest: sunken ? const SunkenChest(size: 190) : null,
        notes: notes,
        fly: fly,
        items: [
          for (final e in gains.entries) (GameIcon(e.key, size: 40), '+${shortNumber(e.value)}'),
          if (card) (const CardLogo(Color(0xFFBA68C8), size: 40), tr('Une carte', 'A card')),
          ...more,
        ],
      ),
    ),
    transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
  ));
}

/// L'ouverture d'un vrai coffre pêché : il tremble, éclate de lumière et montre ce qu'il contient.
Future<void> _showDiveChest(BuildContext context, String title, Map<String, int> gains, {bool big = false, bool card = false}) {
  Feel.play(Sfx.coffre);
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => Material(type: MaterialType.transparency, child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'serif'), child: _ChestOpening(title: title, gains: gains, big: big, card: card))),
    transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
  ));
}

class _ChestOpening extends StatefulWidget {
  const _ChestOpening({required this.title, required this.gains, required this.big, required this.card});
  final String title;
  final Map<String, int> gains;
  final bool big, card;

  @override
  State<_ChestOpening> createState() => _ChestOpeningState();
}

class _ChestOpeningState extends State<_ChestOpening> with SingleTickerProviderStateMixin {
  static const _openAt = 0.7, _length = 6.0;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..forward();
  bool _burst = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_burst || _c.value * _length < _openAt) return;
      _burst = true;
      Feel.heavy();
      Feel.play(widget.big ? Sfx.legendaire : Sfx.pieces);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Un toucher ouvre tout de suite, le suivant passe à la suite.
        onTap: () {
          if (_burst) {
            Navigator.pop(context);
          } else {
            _c.forward(from: _openAt / _length);
          }
        },
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final t = _c.value * _length;
            final open = ((t - _openAt) / 0.35).clamp(0.0, 1.0);
            final shake = t < _openAt ? sin(t * 46) * 0.07 * (0.4 + t) : 0.0;
            final size = widget.big ? 170.0 : 130.0;
            return Container(
              color: const Color(0xCC04222E),
              alignment: Alignment.center,
              child: Stack(alignment: Alignment.center, children: [
                if (open > 0)
                  Positioned.fill(child: Opacity(opacity: open, child: CustomPaint(painter: SunburstPainter(t * 0.2, widget.big ? Sea.gold : const Color(0xFFFFE9B0), center: const Alignment(0, -0.16))))),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 18),
                  Transform.rotate(
                    angle: shake,
                    child: Transform.scale(scale: 1 + 0.25 * sin(open * pi), child: GameIcon('chest', size: size)),
                  ),
                  const SizedBox(height: 18),
                  Opacity(
                    opacity: open,
                    child: Transform.translate(
                      offset: Offset(0, 24 * (1 - open)),
                      child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                        for (final e in widget.gains.entries)
                          Container(
                            padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
                            decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.rare, width: 3)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              GameIcon(e.key, size: 32),
                              const SizedBox(width: 6),
                              Text('+${shortNumber(e.value)}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20)),
                            ]),
                          ),
                        if (widget.card)
                          Container(
                            padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                            decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.rare, width: 3)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const CardLogo(Color(0xFFBA68C8), size: 32),
                              const SizedBox(width: 8),
                              Text(tr('Une carte', 'A card'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
                            ]),
                          ),
                      ]),
                    ),
                  ),
                ]),
              ]),
            );
          },
        ),
      );
}

/// Les vrais coffres d'une plongée s'ouvrent un par un, avant le butin.
Future<void> openDiveChests(BuildContext context, List<ChestReward> rewards) async {
  for (final r in rewards.where((r) => !r.tier.small)) {
    if (!context.mounted) return;
    await _showDiveChest(context, r.tier.label, {'coin': r.gold, 'scale': r.scales}, big: r.tier == ChestTier.grosCoffre, card: r.card);
  }
}
