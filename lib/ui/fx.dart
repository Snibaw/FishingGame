import 'dart:math';

import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/cards.dart';
import '../data/daily.dart';
import '../data/endgame.dart' show Oath;
import '../data/features.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../state/player.dart';
import 'sheets.dart';
import 'card_icons.dart';
import 'cards_sheet.dart' show CardToken, showCardDetail;
import 'mastery_sheet.dart' show masteryGainLabel;
import '../game/fish_painter.dart';
import 'theme.dart';

/// Écrans animés : révélation d'une prise, nouveau niveau, tirage de cartes.

Future<T?> _overlay<T>(BuildContext context, Widget child) {
  return Navigator.of(context).push<T>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, _, _) => Material(type: MaterialType.transparency, child: child),
      transitionsBuilder: (_, anim, _, c) => FadeTransition(opacity: anim, child: c),
    ),
  );
}

/// Rayons de lumière qui tournent derrière un objet important.
class SunburstPainter extends CustomPainter {
  SunburstPainter(this.t, this.color, {this.rays = 14, this.center = Alignment.center});

  final double t;

  /// Centre des rayons, pour les aligner sur l'objet mis en valeur.
  final Alignment center;
  final Color color;
  final int rays;

  @override
  void paint(Canvas canvas, Size size) {
    final c = center.alongSize(size);
    final r = size.longestSide * 0.75;
    final p = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < rays; i++) {
      final a = t * 0.6 + i * 2 * pi / rays;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.09) * r, c.dy + sin(a - 0.09) * r)
        ..lineTo(c.dx + cos(a + 0.09) * r, c.dy + sin(a + 0.09) * r)
        ..close();
      canvas.drawPath(path, p);
    }
    canvas.drawCircle(
      c,
      size.shortestSide * 0.32,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: size.shortestSide * 0.32)),
    );
  }

  @override
  bool shouldRepaint(covariant SunburstPainter old) => true;
}

/// Confettis / étincelles qui jaillissent du centre.
class BurstPainter extends CustomPainter {
  BurstPainter(this.t, this.colors, {this.count = 40, this.seed = 1});

  final double t;
  final List<Color> colors;
  final int count;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final rng = Random(seed);
    final c = size.center(Offset.zero);
    for (var i = 0; i < count; i++) {
      final a = rng.nextDouble() * 2 * pi;
      final v = size.shortestSide * (0.3 + rng.nextDouble() * 0.5);
      final d = v * Curves.easeOut.transform(t);
      final p = c + Offset(cos(a) * d, sin(a) * d + 120 * t * t);
      canvas.drawCircle(p, 3 + rng.nextDouble() * 3, Paint()..color = colors[i % colors.length].withValues(alpha: 1 - t));
    }
  }

  @override
  bool shouldRepaint(covariant BurstPainter old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Révélation d'une prise

/// [landed] : le poisson vient de grandir au milieu de l'écran de plongée, il ne ressaute pas.
Future<void> showCatchReveal(BuildContext context, Catch c, {bool landed = false}) => _overlay(context, _CatchReveal(c, landed: landed));

class _CatchReveal extends StatefulWidget {
  const _CatchReveal(this.c, {this.landed = false});
  final Catch c;
  final bool landed;

  @override
  State<_CatchReveal> createState() => _CatchRevealState();
}

class _CatchRevealState extends State<_CatchReveal> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward(from: widget.landed ? .45 : 0);
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  /// Nouvelle espèce : d'abord une silhouette noire, puis elle se révèle en couleur.
  late final AnimationController _reveal =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300), value: widget.c.isNew && !widget.landed ? 0 : 1);

  @override
  void initState() {
    super.initState();
    Feel.medium();
    Feel.play(Sfx.pieces);
    if (widget.c.isNew && widget.landed) {
      Feel.play(Sfx.rarete);
    } else if (widget.c.isNew) {
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        _reveal.forward();
        Feel.heavy();
        Feel.play(Sfx.rarete);
      });
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    _reveal.dispose();
    super.dispose();
  }

  Color get _color => widget.c.variant != Variant.normal ? widget.c.variant.color : widget.c.species.rarity.color;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin, _reveal]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.6).clamp(0.0, 1.0));
            final jump = Curves.easeOutCubic.transform((t / 0.45).clamp(0.0, 1.0));
            final textT = ((t - 0.4) / 0.4).clamp(0.0, 1.0);
            final count = Curves.easeOut.transform(((t - 0.5) / 0.5).clamp(0.0, 1.0));
            final size = MediaQuery.of(context).size;
            // Le poisson, les rayons et les étincelles partagent le même centre.
            const fishY = 0.33;
            final fishCenter = Offset(size.width / 2, size.height * fishY);
            final fishW = min(280.0, size.width * 0.7);
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                      painter: SunburstPainter(_spin.value * 2 * pi * 8, _color, center: const Alignment(0, fishY * 2 - 1))),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: fishCenter.dy - size.height / 2,
                  height: size.height,
                  child: CustomPaint(painter: BurstPainter(t * 1.4, [_color, Colors.white, const Color(0xFF9CE6C9)])),
                ),
                Positioned(
                  left: fishCenter.dx - fishW / 2,
                  top: fishCenter.dy - fishW * 0.3 + 220 * (1 - jump),
                  child: Transform.rotate(
                    angle: (1 - pop) * 0.6,
                    child: Transform.scale(
                      scale: 0.3 + 0.7 * pop,
                      child: Stack(
                        children: [
                          // La couleur apparaît sous la silhouette, avec un éclat blanc au moment de la révélation.
                          Opacity(
                            opacity: Curves.easeIn.transform(_reveal.value),
                            child: FishIcon(species: c.species, size: fishW, variant: c.variant, mutation: c.mutation),
                          ),
                          if (_reveal.value < 1)
                            Opacity(
                              opacity: 1 - Curves.easeOut.transform(_reveal.value),
                              child: FishIcon(species: c.species, size: fishW, silhouette: true),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: MediaQuery.of(context).padding.top + 24,
                  child: Opacity(
                    opacity: textT,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        if (c.species.boss) _Chip(tr('Boss vaincu !', 'Boss beaten!'), Color(0xFFFF7043)),
                        if (c.isNew) _Chip(tr('Nouvelle espèce !', 'New species!'), Color(0xFFFFD166)),
                        if (c.isNewVariant) _Chip(tr('Nouvelle variante : ${c.variant.label}', 'New variant: ${c.variant.label}'), c.variant.color),
                        if (c.isDaily) _Chip(tr('Poisson du jour ×3', 'Fish of the day ×3'), Color(0xFFFF8A50)),
                        if (c.isRecord) _Chip(tr('Record de taille !', 'Size record!'), Color(0xFF7CFC9A)),
                        if (c.masteryUp) _Chip(_masteryGain(c.species, c.speciesCount), Color(0xFFFFD54F)),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  top: fishCenter.dy + fishW * 0.36,
                  child: Column(
                    children: [
                      Opacity(
                        opacity: textT,
                        child: Column(
                          children: [
                            Text(c.species.name,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white)),
                            Text(
                              [
                                c.species.rarity.label,
                                if (c.variant != Variant.normal) c.variant.label,
                                if (c.mutation != Mutation.aucune) c.mutation.label,
                              ].join(', '),
                              style: TextStyle(color: _color, fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            const SizedBox(height: 10),
                            SizeCompare(species: c.species, sizeCm: c.sizeCm, t: count),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Opacity(
                        opacity: count > 0 ? 1 : 0,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _Gain('coin', '+${shortNumber(c.value * count)}', const Color(0xFFFFD166)),
                                  _Gain('scale', '+${shortNumber((c.scales * count).round())}', const Color(0xFF9CE6C9)),
                                  if (c.blackNacre > 0)
                                    _Gain('black_nacre', '+${shortNumber((c.blackNacre * count).round())}', const Color(0xFFB39DDB)),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            _Gain('xp', '+${shortNumber((c.xp * count).round())} XP', const Color(0xFF8BE9FD)),
                            if (!c.species.boss && c.speciesCount > 0) ...[
                              const SizedBox(height: 8),
                              MasteryBadge(species: c.species, count: c.speciesCount, up: c.masteryUp, size: 18, color: Colors.white),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Opacity(
                        opacity: count,
                        child: Text(tr('Touche pour continuer', 'Tap to continue'), style: TextStyle(color: Colors.white54)),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Taille du poisson comparée à un repère connu (une main, un humain, un bus), avec une petite animation.
/// Taille comparée : un humain debout (1,75 m), puis la taille du poisson écrite à la verticale,
/// une règle verticale à la taille du poisson, et le poisson dressé à la même hauteur.
class SizeCompare extends StatelessWidget {
  const SizeCompare({super.key, required this.species, required this.sizeCm, this.t = 1, this.color = Colors.white70});
  final Color color;
  final Species species;
  final double sizeCm;
  final double t;

  static const humanCm = 175.0;

  @override
  Widget build(BuildContext context) {
    const maxH = 130.0;
    // L'humain garde sa hauteur, sauf si le poisson est plus grand que lui.
    final k = maxH / max(humanCm, sizeCm);
    final humanH = humanCm * k;
    final grow = Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
    final fishH = max(6.0, sizeCm * k * grow);
    final ratio = sizeCm / humanCm;
    final ratioText = ratio >= 1
        ? tr('${ratio.toStringAsFixed(ratio < 10 ? 1 : 0).dec} fois un humain', '${ratio.toStringAsFixed(ratio < 10 ? 1 : 0)} times a human')
        : tr("${(ratio * 100).round()} % d'un humain", '${(ratio * 100).round()}% of a human');
    final cm = sizeCm >= 100
        ? '${(sizeCm / 100).toStringAsFixed(sizeCm < 1000 ? 2 : 1).dec} m'
        : '${sizeCm.toStringAsFixed(sizeCm < 20 ? 1 : 0).replaceAll('.0', '').dec} cm';
    final label = Text(cm, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w800));
    return Column(
      children: [
        SizedBox(
          height: max(humanH, fishH) + 2,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Dans l'ordre : la taille, la règle, le poisson, puis l'humain à droite pour comparer.
              fishH > 48 ? SizedBox(height: fishH, child: Center(child: RotatedBox(quarterTurns: 3, child: label))) : label,
              const SizedBox(width: 4),
              CustomPaint(size: Size(12, fishH), painter: _Ruler(color)),
              const SizedBox(width: 8),
              // Le poisson dressé, tête en haut : sa longueur est exactement celle de la règle.
              CustomPaint(
                size: Size(max(8.0, fishH * fishHeightRatio(species)), fishH),
                painter: _StandingFish(species, fishH),
              ),
              const SizedBox(width: 14),
              Image.asset('assets/ui/icons/pecheur.webp', height: humanH, filterQuality: FilterQuality.medium),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(ratioText, style: TextStyle(fontSize: 15, color: color)),
      ],
    );
  }
}

class _StandingFish extends CustomPainter {
  _StandingFish(this.s, this.length);
  final Species s;
  final double length;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-pi / 2);
    drawFish(canvas, s, Offset.zero, length: length, showMouth: false);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StandingFish old) => old.length != length || old.s != s;
}

/// Règle verticale : trait en bas, trait vertical, trait en haut.
class _Ruler extends CustomPainter {
  _Ruler(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height, x = size.width / 2;
    final line = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, 1), Offset(x, h - 1), line);
    canvas.drawLine(Offset(x - 6, 1), Offset(x + 6, 1), line);
    canvas.drawLine(Offset(x - 6, h - 1), Offset(x + 6, h - 1), line);
  }

  @override
  bool shouldRepaint(_Ruler old) => old.color != color;
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      );
}

class _Gain extends StatelessWidget {
  const _Gain(this.icon, this.text, this.color);
  final String icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GameIcon(icon, size: 24),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
        ]),
      );
}

// ---------------------------------------------------------------------------
// Nouveau niveau

Future<void> showLevelUp(BuildContext context, Player player, int before, int after) =>
    _overlay(context, _LevelUp(after, levelUnlocks(player, before, after)));

/// Ce que les niveaux gagnés (de [before], exclu, à [after]) viennent d'ouvrir.
List<String> levelUnlocks(Player player, int before, int after) {
  final unlocks = <String>[
    for (final f in Feature.values)
      if (f.level > before && f.level <= after && player.ascensions == 0) tr('${f.title} ${f.title.startsWith('Les ') ? 'sont disponibles' : 'est disponible'} !', 'Unlocked: ${f.title}!'),
    for (final u in Upgrade.values)
      if (u.unlockLevel > before && u.unlockLevel <= after && u.unlockLevel > Feature.canne.level && player.upgradeVisible(u) && player.upgradeOpen(u))
        tr('Nouvelle amélioration : ${u.label}', 'New upgrade: ${u.label}'),
    for (final m in cardMilestones)
      if (m > before && m <= after && (m != cardMilestones.first || player.ascensions > 0)) tr('Une nouvelle carte à choisir', 'A new card to choose'),
  ];
  return unlocks;
}

class _LevelUp extends StatefulWidget {
  const _LevelUp(this.level, this.unlocks);
  final int level;
  final List<String> unlocks;

  @override
  State<_LevelUp> createState() => _LevelUpState();
}

class _LevelUpState extends State<_LevelUp> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void initState() {
    super.initState();
    Feel.heavy();
    Feel.play(Sfx.niveau);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFFFD166);
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 6, gold, rays: 18))),
                Positioned.fill(child: CustomPaint(painter: BurstPainter(t * 1.3, const [gold, Colors.white, Color(0xFF8BE9FD)], count: 60, seed: 3))),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.scale(
                        scale: pop,
                        child: Column(children: [
                          const Icon(Icons.star_rounded, color: gold, size: 90),
                          Text(tr('NIVEAU', 'LEVEL'), style: TextStyle(color: Colors.white70, fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.w700)),
                          Text('${widget.level}',
                              style: const TextStyle(color: gold, fontSize: 80, fontWeight: FontWeight.w900, height: 1)),
                        ]),
                      ),
                      const SizedBox(height: 20),
                      for (var i = 0; i < widget.unlocks.length; i++)
                        Builder(builder: (_) {
                          final k = ((t - 0.45 - i * 0.12) / 0.25).clamp(0.0, 1.0);
                          return Opacity(
                            opacity: k,
                            child: Transform.translate(
                              offset: Offset(0, 20 * (1 - k)),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0x33FFD166),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0x88FFD166)),
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.lock_open_rounded, color: gold, size: 20),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(widget.unlocks[i], style: const TextStyle(color: Colors.white, fontSize: 16))),
                                ]),
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 26),
                      Opacity(opacity: (t - 0.7).clamp(0.0, 0.3) / 0.3, child: Text(tr('Touche pour continuer', 'Tap to continue'), style: TextStyle(color: Colors.white54))),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tirage de cartes

/// Les cartes sortent du bas de l'écran, face cachée, puis se retournent une à une.
/// Plus elles sont rares, plus la révélation est spectaculaire. Renvoie la carte choisie.
/// Pas de retour arrière : il faut choisir une carte.
/// [onOpenAll] : le joueur a demandé « Tout ouvrir aléatoirement » (le résultat est alors null).
/// [pack] et [packs] : le numéro du paquet parmi ceux achetés en lot, pour les enchaîner plus vite.
Future<CardDef?> showCardDraw(BuildContext context, Player player, Random rng, {VoidCallback? onOpenAll, int pack = 1, int packs = 1}) =>
    _overlay<CardDef?>(context, PopScope(canPop: false, child: _CardDraw(player, rng, onOpenAll: onOpenAll, pack: pack, packs: packs)));

/// Ouvre au hasard tout ce qui attend, puis montre ce qui a été gagné.
Future<void> openAllCards(BuildContext context, Player player, Random rng) async {
  final won = player.openAllCards(rng);
  Feel.heavy();
  Feel.play(Sfx.legendaire);
  await _overlay<void>(
    context,
    _AllOpened(player, won.got, won.fresh, scales: won.scales, pearls: won.pearls, forgeShards: won.forgeShards, forgeTokens: won.forgeTokens),
  );
}

/// Achat de [n] paquets : on choisit sa carte paquet après paquet. Chacun est payé juste avant d'être ouvert, donc
/// fermer le jeu au milieu ne fait rien perdre. « Tirer le reste au hasard » termine d'un coup.
Future<void> drawBoughtPacks(BuildContext context, Player player, CardPack pack, int n, Random rng) async {
  player.markSeen(Feature.cartes);
  final bundle = n > 1 ? player.packBundlePrice(pack, n) : 0;
  var paid = 0;
  for (var i = 0; i < n && context.mounted; i++) {
    final step = n > 1 ? (bundle * (i + 1) / n).round() - paid : null;
    if (!player.buyCardPack(pack, true, step)) {
      if (context.mounted) {
        noCardNote(context, tr('Plus de carte à gagner : les paquets restants ne sont pas payés.', 'No card left to win: the remaining packs were not charged.'));
      }
      return;
    }
    paid += step ?? 0;
    var rest = false;
    final card = await showCardDraw(context, player, rng, onOpenAll: () => rest = true, pack: i + 1, packs: n);
    if (rest) {
      final won = player.buyCardPacks(pack, n - i, rng, pending: true, budgetOverride: n > 1 ? bundle - paid : null);
      Feel.heavy();
      Feel.play(Sfx.legendaire);
      if (context.mounted) {
        await _overlay<void>(
          context,
          _AllOpened(player, won.got, won.fresh, scales: won.scales, pearls: won.pearls, forgeShards: won.forgeShards, forgeTokens: won.forgeTokens),
        );
      }
      return;
    }
    player.pickCard(card, rng);
    if (player.lastPickBonusCopy && context.mounted) _bonusCopyNote(context, card);
  }
}

void _bonusCopyNote(BuildContext context, CardDef? card) {
  Feel.play(Sfx.carteRare);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(tr('Doublon ! Un exemplaire de plus de ${card?.name ?? 'cette carte'}.', 'Duplicate! One more copy of ${card?.name ?? 'this card'}.'))));
}

/// Tire toutes les cartes en attente par-dessus l'écran courant (Échoppe, Port…), qui reste ouvert ensuite.
/// [one] : un seul tirage (bouton carte de l'accueil, quand les tirages sont gardés pour plus tard).
Future<void> drawPendingCards(BuildContext context, Player player, Random rng, {bool one = false}) async {
  player.markSeen(Feature.cartes);
  // Sans [one], les tirages mis de côté restent au chaud.
  var left = one ? 1 : 1 << 30;
  var empty = 0;
  final shardsBefore = player.forgeShards;
  final tokensBefore = player.forgeTokens;
  while ((one ? player.pendingCardPicks : player.pendingCardPicks - player.cardsAside) > 0 && context.mounted && left-- > 0) {
    // Plus aucune carte à proposer : converti en écailles (+ 1/10 fragment de Forge dès l'Ascension 20).
    if (player.drawCardChoice(rng).isEmpty) {
      player.pickCard(null);
      empty++;
      continue;
    }
    var all = false;
    final card = await showCardDraw(context, player, rng, onOpenAll: () => all = true);
    if (all) {
      if (context.mounted) await openAllCards(context, player, rng);
      return;
    }
    player.pickCard(card, rng);
    if (player.lastPickBonusCopy && context.mounted) _bonusCopyNote(context, card);
  }
  if (empty > 0 && context.mounted) {
    if (player.forgeUnlocked) {
      final tokensGain = player.forgeTokens - tokensBefore;
      final shardsGain = tokensGain * 10 + (player.forgeShards - shardsBefore);
      await _overlay<void>(
        context,
        _ForgeShardPop(
          shardsGain: shardsGain,
          tokensGain: tokensGain,
          currentShards: player.forgeShards,
          scalesGain: 50 * empty,
        ),
      );
    } else {
      noCardNote(context, tr('Plus aucune carte à obtenir pour l\'instant : +${50 * empty} écailles à la place.', 'No more cards to get for now: +${50 * empty} scales instead.'));
    }
  }
}

/// Le petit mot en bas quand il n'y a plus de carte à proposer.
void noCardNote(BuildContext context, String text) => ScaffoldMessenger.maybeOf(context)
  ?..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Doublon au choix : 3 cartes du joueur, celle qu'il prend reçoit un exemplaire. Null s'il n'y en a aucune.
Future<CardDef?> pickDuplicate(BuildContext context, Player player, Random rng, {VoidCallback? onOpenAll}) async {
  final targets = [...player.doublonTargets]..shuffle(rng);
  if (targets.isEmpty) {
    noCardNote(context, tr('Plus aucune carte à doubler.', 'No card left to duplicate.'));
    return null;
  }
  final c = await showCardUpgradePick(context, player, targets.take(3).toList(),
      title: tr('Doublon au choix', 'Duplicate of your choice'),
      subtitle: tr('Celle que tu choisis reçoit un exemplaire.', 'The one you choose gets one more copy.'),
      copies: true,
      onOpenAll: onOpenAll);
  if (c != null) Feel.play(Sfx.carteRare);
  return c;
}

/// Choisir une carte à améliorer, avec le même écran que le tirage.
Future<CardDef?> showCardUpgradePick(BuildContext context, Player player, List<CardDef> choices,
        {String? title, String? subtitle, bool copies = false, bool canCancel = false, VoidCallback? onOpenAll}) =>
    _overlay<CardDef?>(
        context,
        PopScope(
            canPop: canCancel,
            child: _CardDraw(player, Random(), 
                preset: choices,
                title: title ?? tr('Carte à améliorer', 'Card to upgrade'),
                subtitle: subtitle ?? tr('Celle que tu choisis gagne un niveau.', 'The one you choose gains a level.'),
                showCopies: copies, canCancel: canCancel, onOpenAll: onOpenAll)));

class _CardDraw extends StatefulWidget {
  const _CardDraw(this.player, this.rng,
      {this.preset, this.title, this.subtitle, this.showCopies = false, this.canCancel = false, this.onOpenAll, this.pack = 1, this.packs = 1});
  final int pack, packs;
  final VoidCallback? onOpenAll;
  final Player player;
  final Random rng;
  final String? title, subtitle;
  final bool showCopies, canCancel;

  /// Cartes imposées (amélioration) : pas de tirage ni de relance.
  final List<CardDef>? preset;
  bool get upgrade => preset != null;

  @override
  State<_CardDraw> createState() => _CardDrawState();
}

class _CardDrawState extends State<_CardDraw> with TickerProviderStateMixin {
  late List<CardDef> choices;
  late AnimationController _deal;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  /// Carrousel : carte de face (continu pendant un glissement), animée vers un entier au lâcher.
  double _pos = 0;
  late final AnimationController _snap = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
    ..addListener(() => setState(() => _pos = _snapFrom + (_snapTo - _snapFrom) * Curves.easeOutCubic.transform(_snap.value)));
  double _snapFrom = 0, _snapTo = 0;
  bool _dragging = false;

  /// Filet de sécurité : jamais arrêté entre deux cartes.
  void _settle() {
    if (!mounted || _dragging || _snap.isAnimating) return;
    if ((_pos - _pos.roundToDouble()).abs() > 0.001) _goTo(_pos.roundToDouble());
  }
  int rerolls = 0;
  int? picked;
  late final bool starter = !widget.upgrade && widget.player.nextPickIsStarter;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    choices = widget.preset ?? widget.player.drawCardChoice(widget.rng);
    _pos = 0;
    _buzzed.clear();
    _deal = AnimationController(vsync: this, duration: Duration(milliseconds: (_fanEnd + 600) ~/ (_bulk ? 2 : 1)))
      ..addListener(_haptics)
      ..forward();
  }

  // Étapes : les trois cartes sont distribuées face visible, puis s'écartent tout de suite en grand carrousel.
  // Beaucoup de cartes (doublon au choix) : seules les 7 premières sont distribuées une à une.
  int get _fanEnd => 450 + 140 * min(choices.length, _fanMax);
  static const _fanMax = 7;
  double get _ms => _deal.value * (_fanEnd + 600);
  double _riseT(int i) => ((_ms - min(i, _fanMax - 1) * 140) / 480).clamp(0.0, 1.0);

  /// Angle d'une carte sur le carrousel. Au-delà de 12 cartes, l'écart reste fixe et on ne dessine
  /// que les voisines de la carte de face (sinon 60 cartes animées font tomber l'image à 2 par seconde).
  double _angle(int k) => _rel(k) * max(2 * pi / max(1, choices.length), 0.5);
  bool _shown(int k) => choices.length <= 12 || _rel(k).abs() <= 3.5;
  double _flipT(int i) => 1.0;
  double get _spreadT => Curves.easeInOutCubic.transform(((_ms - _fanEnd) / 550).clamp(0.0, 1.0));
  bool get _ready => _deal.value >= 1;

  final Set<int> _buzzed = {};
  void _haptics() {
    for (var i = 0; i < min(choices.length, _fanMax); i++) {
      if (_riseT(i) > 0.6 && _buzzed.add(i)) {
        final r = choices[i].rarity;
        r.index >= CardRarity.legendaire.index ? Feel.heavy() : Feel.select();
        Feel.play(r.index >= CardRarity.legendaire.index
            ? Sfx.legendaire
            : (r.index >= CardRarity.rare.index || r == CardRarity.depart ? Sfx.carteRare : Sfx.carte));
      }
    }
  }

  @override
  void dispose() {
    _deal.dispose();
    _spin.dispose();
    _snap.dispose();
    super.dispose();
  }

  int get _front => choices.isEmpty ? 0 : _pos.round() % choices.length;

  /// Relance seulement la carte de face : les autres restent.
  void _rerollFront() {
    if (choices.isEmpty) return;
    final i = _front;
    final taken = {for (final c in choices) c.id};
    for (var t = 0; t < 30; t++) {
      final c = widget.player.drawCardChoice(widget.rng).where((c) => !taken.contains(c.id)).firstOrNull;
      if (c != null) {
        Feel.medium();
        Feel.play(c.rarity.index >= CardRarity.rare.index ? Sfx.carteRare : Sfx.carte);
        setState(() {
          rerolls++;
          choices = [...choices]..[i] = c;
        });
        return;
      }
    }
    // Plus rien d'autre à proposer : la relance reste disponible.
    Feel.light();
  }

  void _goTo(double target) {
    _snapFrom = _pos;
    _snapTo = target;
    _snap.forward(from: 0);
    Feel.select();
    Feel.play(Sfx.carte, volume: 0.5);
  }

  /// Bouton discret : absent au premier choix, et quand il n'y a qu'une carte à ouvrir.
  bool get _bulk => widget.packs > 1;
  bool get _canOpenAll => widget.onOpenAll != null && !starter && (_bulk ? widget.pack < widget.packs : widget.player.waitingCards > 1);
  String get _openAllLabel => _bulk ? tr('Tirer le reste au hasard', 'Draw the rest at random') : tr('Tout ouvrir aléatoirement', 'Open all at random');

  Future<void> _confirmOpenAll() async {
    Feel.select();
    final count = _bulk ? widget.packs - widget.pack + 1 : widget.player.waitingCards;
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('$_openAllLabel ?', '$_openAllLabel?'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(
                _bulk
                    ? tr('Le hasard choisit à ta place pour les $count paquets restants.', 'Chance picks for you for the $count remaining packs.')
                    : tr('Le hasard choisit à ta place pour les $count cartes en attente.', 'Chance picks for you for all $count waiting cards.'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            RopeButton(label: tr('Tout ouvrir', 'Open all'), width: 240, height: 48, fontSize: 18, onTap: () => Navigator.pop(d, true)),
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: Text(tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800))),
          ]),
        ),
      ),
    );
    if (yes != true || !mounted) return;
    widget.onOpenAll!();
    Navigator.pop(context);
  }

  Future<void> _pick() async {
    if (!_ready || picked != null || choices.isEmpty) return;
    setState(() => picked = _front);
    Feel.medium();
    await Future<void>.delayed(Duration(milliseconds: _bulk ? 300 : 650));
    if (mounted) Navigator.pop(context, choices[picked!]);
  }

  /// Écart (dans ]-n/2, n/2]) entre la carte [k] et la carte de face.
  double _rel(int k) {
    final n = choices.length;
    var r = (k - _pos) % n;
    if (r > n / 2) r -= n;
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final n = choices.length;
    final bigW = min(320.0, size.width * 0.74);
    final smallW = min(150.0, (size.width - 40) / max(1, min(n, _fanMax)) * 0.95);
    return Material(
      color: const Color(0xEE03111F),
      child: AnimatedBuilder(
        animation: Listenable.merge([_deal, _spin]),
        builder: (context, _) {
          final front = n == 0 ? null : choices[_front];
          final glow = front != null && _ready && (front.rarity.index >= CardRarity.epique.index || front.rarity == CardRarity.depart);
          final center = Offset(size.width / 2, size.height * 0.5);
          // Ordre d'affichage : les cartes de derrière d'abord.
          final order = [for (var k = 0; k < n; k++) if (_shown(k)) k]..sort((a, b) => cos(_angle(b)).compareTo(cos(_angle(a))) * -1);
          WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
          return Stack(
            children: [
              // Les rayons tournent sans s'arrêter, derrière la carte de face, dès qu'une carte rare est retournée.
              if (glow || (n > 0 && !_ready && choices.any((c) => c.rarity.index >= CardRarity.epique.index) && _riseT(n - 1) > 0))
                Positioned.fill(
                  child: CustomPaint(
                    painter: SunburstPainter(_spin.value * 2 * pi * 6, (front ?? choices.first).rarity.color,
                        rays: 20, center: const Alignment(0, 0)),
                  ),
                ),
              for (var i = 0; i < min(n, _fanMax); i++)
                if (choices[i].rarity.index >= CardRarity.legendaire.index)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: BurstPainter(((_ms - 140 * i - 300) / 900).clamp(0.0, 1.0), [choices[i].rarity.color, Colors.white],
                          count: 70, seed: i + 7),
                    ),
                  ),
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Les gestes restent branchés en permanence (sinon un glissement coupé en plein vol laisse la carte entre deux).
                  onHorizontalDragStart: (_) {
                    if (!(_ready && picked == null && n > 1)) return;
                    _dragging = true;
                    _snap.stop();
                  },
                  onHorizontalDragUpdate: (d) {
                    if (!_dragging) return;
                    setState(() => _pos -= d.delta.dx / (size.width * 0.55));
                  },
                  onHorizontalDragEnd: (d) {
                    if (!_dragging) return;
                    _dragging = false;
                    final v = -(d.primaryVelocity ?? 0) / 1500;
                    _goTo((_pos + v.clamp(-1.0, 1.0)).roundToDouble());
                  },
                  // Glissement interrompu : on se recale quand même sur la carte la plus proche.
                  onHorizontalDragCancel: () {
                    _dragging = false;
                    _settle();
                  },
                  child: Stack(
                    children: [for (final k in order) _card(k, center, smallW, bigW, size)],
                  ),
                ),
              ),
              SafeArea(
                child: IgnorePointer(
                  ignoring: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 24),
                      Text(widget.title ?? (starter ? tr('Choisis ta première carte', 'Choose your first card') : tr('Nouvelle carte !', 'New card!')),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                      if (widget.subtitle != null || _bulk)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(widget.subtitle ?? tr('Paquet ${widget.pack} sur ${widget.packs}', 'Pack ${widget.pack} of ${widget.packs}'),
                              textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFD166), fontSize: 16, fontWeight: FontWeight.w800)),
                        ),
                      const SizedBox(height: 4),
                      if (_ready && n > 1)
                        Text('${_front + 1} / $n', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFD166), fontSize: 20, fontWeight: FontWeight.w900))
                      else
                        const SizedBox(height: 24),
                      if (_ready && n > 1)
                        Text(tr('Glisse à gauche ou à droite pour voir les autres', 'Swipe left or right to see the others'), textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)),
                      const Spacer(),
                      if (n == 0)
                        Text(widget.upgrade ? tr('Toutes tes cartes sont au maximum : +100 perles à la place.', 'All your cards are at max level: +100 pearls instead.') : tr('Plus aucune carte à tirer pour l\'instant : +50 écailles à la place.', 'No card left to draw for now: +50 scales instead.'),
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 18)),
                      if (_ready && picked == null && n > 0) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (n > 1)
                              IconButton(
                                onPressed: () => _goTo(_pos.roundToDouble() - 1),
                                icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 40),
                              ),
                            const SizedBox(width: 8),
                            RopeButton(label: tr('Choisir', 'Choose'), onTap: _pick, height: 60, fontSize: 22),
                            const SizedBox(width: 8),
                            if (n > 1)
                              IconButton(
                                onPressed: () => _goTo(_pos.roundToDouble() + 1),
                                icon: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 40),
                              ),
                          ],
                        ),
                        if (widget.player.stats.cards.rerolls > rerolls && !starter && !widget.upgrade)
                          TextButton.icon(
                            onPressed: _rerollFront,
                            icon: const Icon(Icons.casino, color: Sea.gold),
                            label: Text(tr('Relancer cette carte (${widget.player.stats.cards.rerolls - rerolls})', 'Reroll this card (${widget.player.stats.cards.rerolls - rerolls})'),
                                style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w800)),
                          ),
                      ],
                      if (n == 0) TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
                      if (widget.canCancel && n > 0 && picked == null)
                        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annuler', 'Cancel'), style: TextStyle(color: Colors.white70))),
                      if (_canOpenAll && picked == null && (_ready || n == 0))
                        TextButton(
                          onPressed: _confirmOpenAll,
                          child: Text(_openAllLabel,
                              // En lot, le bouton se voit bien : sans lui, il faudrait faire cent choix.
                              style: TextStyle(color: _bulk ? Sea.gold : Colors.white38, fontSize: _bulk ? 15 : 12.5, fontWeight: FontWeight.w700)),
                        )
                      else
                        const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Une carte : d'abord dans l'éventail (comme tenue en main), puis sur le carrousel.
  Widget _card(int k, Offset center, double smallW, double bigW, Size screen) {
    final n = choices.length;
    final c = choices[k];
    final fanN = min(n, _fanMax);
    final mid = (fanN - 1) / 2;
    final fk = min(k, fanN - 1).toDouble();

    // Position dans l'éventail : un peu inclinées, en arc, qui montent du bas.
    final rise = Curves.easeOutBack.transform(_riseT(k));
    final fanAngle = (fk - mid) * 0.2;
    final fanPos = center + Offset((fk - mid) * smallW * 0.62, (fk - mid).abs() * 14 + (1 - rise) * screen.height * 0.8);

    // Position sur le carrousel (un cercle invisible devant nous).
    final a = _angle(k);
    final z = (cos(a) + 1) / 2; // 1 devant, 0 derrière.
    final carPos = center + Offset(sin(a) * screen.width * 0.42, -20 * z);
    final carScale = 0.55 + 0.45 * z;

    final t = _spreadT;
    final pos = Offset.lerp(fanPos, carPos, t)!;
    final w = smallW + (bigW - smallW) * t;
    final scale = 1 + (carScale - 1) * t;
    final tilt = fanAngle * (1 - t);
    final flip = _flipT(k);
    final faceUp = flip > 0.5;
    final chosen = picked == k;
    final dismissed = picked != null && !chosen;
    final h = w * 1.45;
    final pulse = (sin(_spin.value * 2 * pi * 10) + 1) / 2;
    // Face cachée, la rareté se devine : le dos luit (rare), tremble (épique), rayonne (légendaire).
    final hint = switch (c.rarity) {
      CardRarity.rare => 0.45,
      CardRarity.epique => 0.6,
      CardRarity.legendaire || CardRarity.mythique => 0.6 + 0.35 * pulse,
      _ => 0.0,
    };
    final big = c.rarity.index >= CardRarity.epique.index;
    final shake = !faceUp && big && rise >= 1 ? sin(_spin.value * 2 * pi * 140) * 2.5 : 0.0;
    return Positioned(
      left: pos.dx - w / 2 + shake,
      top: pos.dy - h / 2 + (dismissed ? screen.height : 0),
      child: Opacity(
        opacity: (0.35 + 0.65 * z) * t + (1 - t),
        child: Transform.scale(
          scale: scale * (chosen ? 1.08 : 1),
          child: Transform.rotate(
            angle: tilt,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(flip * pi - a * 0.35 * t),
              child: GestureDetector(
                onTap: () {
                  if (!_ready || picked != null) return;
                  final r = _rel(k);
                  if (r.abs() < 0.3) {
                    _pick();
                  } else {
                    _goTo((_pos + r).roundToDouble());
                  }
                },
                child: Container(
                  width: w,
                  height: h,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: c.rarity.color.withValues(alpha: faceUp ? (big ? 0.55 + 0.35 * pulse : 0.4) : hint),
                        blurRadius: big ? 26 + 16 * pulse : 14,
                        spreadRadius: big ? 2 : 0,
                      ),
                    ],
                  ),
                  child: faceUp
                      ? Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.rotationY(pi),
                          child: CardFace(card: c, width: w, level: widget.player.cardLevel(c.id), copies: widget.upgrade && !widget.showCopies ? null : _copies(c), copyGain: !widget.upgrade || widget.showCopies),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset('assets/ui/cardback.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Doublon : la jauge montre les doublons déjà en réserve (le « +1 » vert dit ce que ce choix ajoute).
  (int, int?)? _copies(CardDef c) {
    final p = widget.player;
    if (!p.cards.contains(c.id)) return null;
    return p.copiesShown(c.id);
  }
}

/// Animation quand une carte en trop se transforme en fragment(s) ou Jeton(s) de Forge.
class _ForgeShardPop extends StatefulWidget {
  const _ForgeShardPop({required this.shardsGain, required this.tokensGain, required this.currentShards, required this.scalesGain});
  final int shardsGain, tokensGain, currentShards, scalesGain;

  @override
  State<_ForgeShardPop> createState() => _ForgeShardPopState();
}

class _ForgeShardPopState extends State<_ForgeShardPop> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();

  @override
  void initState() {
    super.initState();
    if (widget.tokensGain > 0) {
      Feel.heavy();
      Feel.play(Sfx.legendaire);
    } else {
      Feel.medium();
      Feel.play(Sfx.carteRare);
    }
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final forged = widget.tokensGain > 0;
    const gold = Color(0xFFFFD166);
    const coral = Sea.coral;
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.6).clamp(0.0, 1.0));
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 4, forged ? gold : coral, rays: forged ? 18 : 12))),
                if (forged)
                  Positioned.fill(child: CustomPaint(painter: BurstPainter(t * 1.2, const [gold, coral, Colors.white], count: 65, seed: 11))),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: pop,
                          child: const GameIcon('jeton_forge', size: 96),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          forged
                              ? tr('+${widget.tokensGain} Jeton${widget.tokensGain > 1 ? 's' : ''} de Forge !', '+${widget.tokensGain} Forge Token${widget.tokensGain > 1 ? 's' : ''}!')
                              : tr('+${widget.shardsGain} fragment${widget.shardsGain > 1 ? 's' : ''} de Forge', '+${widget.shardsGain} Forge fragment${widget.shardsGain > 1 ? 's' : ''}'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: forged ? gold : Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr('Toutes tes cartes sont au max !', 'All your cards are maxed out!'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: 220,
                          child: Column(children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: LinearProgressIndicator(
                                value: widget.currentShards / 10,
                                minHeight: 14,
                                backgroundColor: const Color(0x44FFFFFF),
                                valueColor: const AlwaysStoppedAnimation(gold),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              tr('Prochain jeton : ${widget.currentShards} / 10', 'Next token: ${widget.currentShards} / 10'),
                              style: const TextStyle(color: gold, fontSize: 15, fontWeight: FontWeight.w900),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tr('+${widget.scalesGain} écailles', '+${widget.scalesGain} scales'),
                          style: const TextStyle(color: Colors.white70, fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 22),
                        Opacity(
                          opacity: (t - 0.5).clamp(0.0, 0.5) / 0.5,
                          child: Text(tr('Touche pour continuer', 'Tap to continue'), style: const TextStyle(color: Colors.white54)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Ce que « Tout ouvrir aléatoirement » a donné : une pastille par carte, les nouvelles puis les plus rares d'abord.
class _AllOpened extends StatelessWidget {
  const _AllOpened(this.player, this.got, this.fresh, {required this.scales, required this.pearls, this.forgeShards = 0, this.forgeTokens = 0});
  final Player player;
  final Map<String, int> got;
  final Set<String> fresh;
  final int scales, pearls, forgeShards, forgeTokens;

  @override
  Widget build(BuildContext context) {
    final list = got.keys.map(cardById).whereType<CardDef>().toList()
      ..sort((a, b) {
        final n = (fresh.contains(b.id) ? 1 : 0) - (fresh.contains(a.id) ? 1 : 0);
        return n != 0 ? n : b.rarity.index - a.rarity.index;
      });
    final total = got.values.fold(0, (a, b) => a + b);
    return Material(
      color: const Color(0xF503111F),
      child: SafeArea(
        child: Column(children: [
          const SizedBox(height: 24),
          Text(tr('Tout est ouvert !', 'All opened!'), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(
              tr('Cartes reçues : $total · Nouvelles : ${fresh.length}', 'Cards received: $total · New: ${fresh.length}'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFFD166), fontSize: 16, fontWeight: FontWeight.w800)),
          if (scales > 0 || pearls > 0 || forgeShards > 0 || forgeTokens > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Text(
                  [
                    if (scales > 0) tr('+$scales écailles', '+$scales scales'),
                    if (pearls > 0) tr('+$pearls perles', '+$pearls pearls'),
                    if (forgeTokens > 0) tr('+$forgeTokens Jeton${forgeTokens > 1 ? 's' : ''} de Forge', '+$forgeTokens Forge Token${forgeTokens > 1 ? 's' : ''}'),
                    if (forgeShards > 0) tr('+$forgeShards fragment${forgeShards > 1 ? 's' : ''} (${player.forgeShards}/10)', '+$forgeShards fragment${forgeShards > 1 ? 's' : ''} (${player.forgeShards}/10)'),
                  ].join(' · '),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 14, children: [
                  for (final c in list)
                    SizedBox(
                      width: 80,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => showCardDetail(context, player, c, among: list),
                        child: Column(children: [
                          CardToken(card: c, size: 58),
                          const SizedBox(height: 3),
                          Text(c.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 11.5, height: 1.15, fontWeight: FontWeight.w800)),
                          Text('×${got[c.id]}', style: const TextStyle(color: Color(0xFFFFD166), fontSize: 14, fontWeight: FontWeight.w900)),
                          if (fresh.contains(c.id))
                            Text(tr('Nouvelle', 'New'), style: const TextStyle(color: Color(0xFF6EE7A0), fontSize: 11.5, fontWeight: FontWeight.w900)),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: RopeButton(label: tr('Continuer', 'Continue'), height: 54, fontSize: 20, onTap: () => Navigator.pop(context)),
          ),
        ]),
      ),
    );
  }
}

/// Face d'une carte : une illustration sur la couleur de sa rareté, son nom sur un bandeau, son effet sur fond crème.
/// Les textes grandissent avec la carte. [compact] : version de la collection (sans la description). [level] : étoiles.
/// [copies] : jauge de doublons façon Clash Royale (possédés / nécessaires), sans texte.
class CardFace extends StatelessWidget {
  const CardFace(
      {super.key, required this.card, required this.width, this.level = 0, this.copies, this.compact = false, this.equipped = false, this.copyGain = false});

  /// Tirage : la jauge montre les doublons actuels et une pastille « +1 » (ce que la carte donnerait).
  final bool copyGain;
  final CardDef card;
  final double width;
  final int level;
  final (int, int?)? copies;
  final bool compact;
  final bool equipped;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final col = c.rarity.color;
    final deep = cardDeep(c.rarity);
    final k = (width / 150).clamp(0.7, 2.2);
    final h = width * 1.45;
    final art = h * (compact ? 0.48 : 0.36);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: width,
          height: h,
          decoration: BoxDecoration(
            color: Sea.cream,
            borderRadius: BorderRadius.circular(14 * k),
            border: Border.all(color: equipped ? Sea.gold : deep, width: 2 + k),
            // En petit (collection), une ombre nette : les ombres floues de vingt cartes faisaient ramer le défilement.
            boxShadow: [BoxShadow(color: const Color(0x33003250), blurRadius: compact ? 0 : 6 * k, offset: Offset(0, 3 * k))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11 * k),
            child: Column(
              children: [
                SizedBox(
                  height: art,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _CardArtPainter(col),
                    child: Column(children: [
                      if (!compact) ...[
                        SizedBox(height: 5 * k),
                        Text(c.rarity.label.toUpperCase(),
                            maxLines: 1,
                            style: TextStyle(color: deep, fontSize: 9.5 * k, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                      ],
                      Expanded(
                        child: CardPicture(c, margin: EdgeInsets.only(top: 4 * k), iconSize: art * (compact ? 0.68 : 0.6), shadows: [
                          Shadow(color: deep, offset: Offset(0, 2 * k)),
                          if (!compact) Shadow(color: deep, blurRadius: 5 * k),
                        ]),
                      ),
                    ]),
                  ),
                ),
                Container(
                  width: double.infinity,
                  constraints: BoxConstraints(minHeight: compact ? h * 0.24 : 30 * k),
                  color: deep,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: 6 * k, vertical: 3 * k),
                  child: Text(c.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: compact ? max(12, width * 0.115) : 13.5 * k, fontWeight: FontWeight.w900, height: 1.08)),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(7 * k, 5 * k, 7 * k, 5 * k),
                    child: Column(children: [
                      if (!compact) ...[
                        Expanded(
                          child: Center(
                            child: LayoutBuilder(
                              // Un effet long rétrécit un peu plutôt que d'être coupé.
                              builder: (_, box) => FittedBox(
                                fit: BoxFit.scaleDown,
                                child: SizedBox(
                                  width: box.maxWidth,
                                  child: Text(c.describe(level < 1 ? 1 : level, stats: false),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: Sea.ink, fontSize: 11 * k, fontWeight: FontWeight.w600, height: 1.2)),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Pouvoir : utilisations et recharge en icônes.
                        if (c.isPower)
                          Padding(
                            padding: EdgeInsets.only(bottom: 2 * k),
                            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(Icons.bolt_rounded, color: Sea.rare, size: 15 * k),
                              Text('×${c.usesAt(level < 1 ? 1 : level)}',
                                  style: TextStyle(color: Sea.ink, fontSize: 12 * k, fontWeight: FontWeight.w900)),
                              if (c.delay > 0) ...[
                                SizedBox(width: 10 * k),
                                Icon(Icons.hourglass_bottom_rounded, color: Sea.title, size: 14 * k),
                                Text('${CardDef.fmt(c.delay)} s',
                                    style: TextStyle(color: Sea.ink, fontSize: 12 * k, fontWeight: FontWeight.w900)),
                              ],
                            ]),
                          ),
                      ] else
                        const Spacer(),
                      if (level > 0 && c.maxLevel > 1) CardStars(level: level, max: c.maxLevel, size: compact ? width * 0.13 : 14 * k),
                      if (copies != null) ...[
                        SizedBox(height: 3 * k),
                        CopiesBar(have: copies!.$1, need: copies!.$2, height: compact ? width * 0.135 : 14 * k, gain: copyGain),
                      ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Pastille Pouvoir (bouton en plongée) : les autres cartes sont toujours actives.
        if (c.isPower)
          Positioned(
            left: -5 * k,
            top: -5 * k,
            child: Container(
              padding: EdgeInsets.all(2 * k),
              decoration: BoxDecoration(
                color: Sea.cream,
                shape: BoxShape.circle,
                border: Border.all(color: Sea.coral, width: 2),
              ),
              child: GameIcon('power', size: 18 * k),
            ),
          ),
      ],
    );
  }
}

/// Teinte sombre d'une rareté, pour les bords et les bandeaux (le jaune tourne à l'ambre, pas au kaki).
Color cardDeep(CardRarity r) => deepTint(r.color);

/// Niveau d'une carte : étoiles pleines puis étoiles éteintes.
class CardStars extends StatelessWidget {
  const CardStars({super.key, required this.level, required this.max, this.size = 14});
  final int level, max;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        // Un seul texte pour toutes les étoiles : la collection en montre des dizaines à la fois.
        child: Text.rich(
          TextSpan(
            style: TextStyle(inherit: false, fontFamily: Icons.star_rounded.fontFamily, fontSize: size, height: 1),
            children: [
              TextSpan(text: String.fromCharCode(Icons.star_rounded.codePoint) * min(level, max), style: const TextStyle(color: Sea.rare)),
              TextSpan(
                  text: String.fromCharCode(Icons.star_rounded.codePoint) * (max - min(level, max)),
                  style: const TextStyle(color: Color(0xFFCFE0E2))),
            ],
          ),
          maxLines: 1,
          textScaler: TextScaler.noScaling,
          semanticsLabel: '$level / $max',
        ),
      );
}

/// La maîtrise d'une espèce : ses étoiles et le chemin vers la suivante.
class MasteryBadge extends StatelessWidget {
  const MasteryBadge({super.key, required this.species, required this.count, this.up = false, this.size = 15, this.color = Sea.inkSoft});
  final Species species;
  final int count;

  /// Une étoile vient d'être gagnée.
  final bool up;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final steps = masteryStepsOf(species);
    final stars = masteryStars(species, count);
    final maxed = stars >= steps.length;
    final from = stars == 0 ? 0 : steps[stars - 1];
    final to = maxed ? from : steps[stars];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      CardStars(level: stars, max: steps.length, size: size),
      const SizedBox(height: 2),
      SizedBox(
        width: size * 5.4,
        height: 5,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
              value: maxed ? 1 : (count - from) / (to - from), color: Sea.rare, backgroundColor: color.withValues(alpha: 0.2)),
        ),
      ),
      Text(
          up ? tr('Une étoile de plus !', 'One more star!') : (maxed ? tr('Maîtrisé', 'Mastered') : '$count / $to'),
          style: TextStyle(color: up ? const Color(0xFFFF7A5C) : color, fontWeight: FontWeight.w900, fontSize: size * 0.75)),
    ]);
  }
}

/// Ce que donne l'étoile qu'on vient de gagner.
String _masteryGain(Species s, int count) {
  final n = masteryStars(s, count);
  return tr('Maîtrise ★$n : ', 'Mastery ★$n: ') + masteryGainLabel(s, n);
}

/// Fond d'une illustration de carte : la couleur de la rareté, des rayons doux et quelques bulles.
class _CardArtPainter extends CustomPainter {
  const _CardArtPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.1),
            radius: 0.95,
            colors: [Color.lerp(color, Colors.white, 0.45)!, color, Color.lerp(color, const Color(0xFF0B2B3B), 0.35)!],
            stops: const [0, 0.55, 1],
          ).createShader(r));
    canvas.save();
    canvas.clipRect(r);
    final c = Offset(size.width / 2, size.height * 0.52);
    // Rayons et bulles : un seul tracé chacun, bien plus léger à dessiner.
    final rays = Path();
    for (var i = 0; i < 10; i++) {
      final a = i * pi / 5;
      rays
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.12) * size.width, c.dy + sin(a - 0.12) * size.width)
        ..lineTo(c.dx + cos(a + 0.12) * size.width, c.dy + sin(a + 0.12) * size.width)
        ..close();
    }
    canvas.drawPath(rays, Paint()..color = const Color(0x22FFFFFF));
    final bubble = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.012
      ..color = const Color(0x77FFFFFF);
    final bubbles = Path();
    for (final (x, y, q) in const [(0.12, 0.72, 0.045), (0.2, 0.4, 0.025), (0.86, 0.34, 0.04), (0.8, 0.78, 0.028), (0.92, 0.6, 0.018)]) {
      bubbles.addOval(Rect.fromCircle(center: Offset(size.width * x, size.height * y), radius: size.width * q));
    }
    canvas.drawPath(bubbles, bubble);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CardArtPainter old) => old.color != color;
}

/// Jauge de doublons : bleue en cours, verte avec une flèche quand on peut améliorer, « MAX » au niveau maximum.
class CopiesBar extends StatelessWidget {
  const CopiesBar({super.key, required this.have, required this.need, this.height = 16, this.gain = false});
  final int have;
  final bool gain;
  final int? need;
  final double height;

  @override
  Widget build(BuildContext context) {
    final n = need;
    final ready = n != null && have >= n;
    final ratio = n == null ? 1.0 : (have / n).clamp(0.0, 1.0);
    final fill = n == null ? Sea.rare : (ready ? const Color(0xFF3BC46B) : const Color(0xFF3C8FE0));
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF0B1E28),
                borderRadius: BorderRadius.circular(height / 2),
                border: Border.all(color: const Color(0xFF071219), width: 1.5),
              ),
            ),
          ),
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: ratio,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [Color.lerp(fill, Colors.white, 0.25)!, fill],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter),
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ),
          Center(
            child: Text(n == null ? 'MAX' : '$have/$n',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: height * 0.72,
                    fontWeight: FontWeight.w900,
                    height: 1,
                    shadows: const [Shadow(color: Colors.black, offset: Offset(0, 1.2))])),
          ),
          if (gain && n != null)
            Positioned(
              right: -height * 0.5,
              top: -height * 0.25,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: height * 0.3),
                height: height * 1.5,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFF3BC46B),
                  borderRadius: BorderRadius.circular(height),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text('+1', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: height * 0.8, height: 1)),
              ),
            ),
          if (ready)
            Positioned(
              left: -height * 0.4,
              top: -height * 0.15,
              child: Container(
                width: height * 1.3,
                height: height * 1.3,
                decoration: const BoxDecoration(color: Color(0xFF3BC46B), shape: BoxShape.circle),
                child: Icon(Icons.arrow_upward_rounded, color: Colors.white, size: height),
              ),
            ),
        ],
      ),
    );
  }
}

/// « Nouveau record ! » : panneau qui rebondit, avec chaque record battu (icône, intitulé, valeur).
Future<void> showNewRecords(BuildContext context, List<(String, String, String)> records) =>
    _overlay(context, _NewRecords(records));

class _NewRecords extends StatefulWidget {
  const _NewRecords(this.records);
  final List<(String, String, String)> records;

  @override
  State<_NewRecords> createState() => _NewRecordsState();
}

class _NewRecordsState extends State<_NewRecords> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void initState() {
    super.initState();
    Feel.heavy();
    Feel.play(Sfx.rarete);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xB303111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.8).clamp(0.0, 1.0));
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 8, Sea.rare))),
                Center(
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * pop,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: WoodPanel(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const GameIcon('trophy', size: 64),
                            const SizedBox(height: 6),
                            Text(widget.records.length > 1 ? tr('Nouveaux records !', 'New records!') : tr('Nouveau record !', 'New record!'),
                                style: Sea.titleStyle.copyWith(color: Sea.coralShadow)),
                            const SizedBox(height: 12),
                            for (var i = 0; i < widget.records.length; i++)
                              Opacity(
                                opacity: ((t - 0.3 - 0.12 * i) / 0.3).clamp(0.0, 1.0),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  decoration: Sea.row(i, rare: true),
                                  child: Row(
                                    children: [
                                      GameIcon(widget.records[i].$1, size: 34),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(widget.records[i].$2,
                                            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15)),
                                      ),
                                      Text(widget.records[i].$3,
                                          style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 18)),
                                    ],
                                  ),
                                ),
                              ),
                            const SizedBox(height: 4),
                            Text(tr('Touche pour continuer', 'Tap to continue'), style: TextStyle(color: Sea.inkFaint, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Carte « vivante » : elle flotte doucement et un reflet la traverse de temps en temps.
/// Plus la carte est rare, plus le reflet est vif et fréquent.
class LivelyCard extends StatefulWidget {
  const LivelyCard({super.key, required this.child, required this.rarity, this.seed = 0, this.float = true});
  final Widget child;
  final CardRarity rarity;
  final int seed;
  final bool float;

  @override
  State<LivelyCard> createState() => _LivelyCardState();
}

class _LivelyCardState extends State<LivelyCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rare = widget.rarity.index >= CardRarity.epique.index;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = (_c.value + widget.seed * 0.137) % 1.0;
        final bob = widget.float ? sin(t * 2 * pi) * 3 : 0.0;
        final tilt = widget.float ? sin(t * 2 * pi + 1) * 0.012 : 0.0;
        // Le reflet passe pendant une partie du cycle seulement.
        // Il apparaît et s'efface en fondu (enveloppe en sinus) : aucun à-coup.
        final sweep = ((t - 0.5) / 0.4).clamp(0.0, 1.0);
        final fade = sin(pi * sweep);
        final shineOn = fade > 0.01;
        final c = -1.8 + 3.6 * Curves.easeInOut.transform(sweep);
        return Transform.translate(
          offset: Offset(0, bob),
          child: Transform.rotate(
            angle: tilt,
            child: Stack(
              children: [
                child!,
                if (shineOn)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(c - 0.55, -0.25),
                              end: Alignment(c + 0.55, 0.25),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: (rare ? 0.38 : 0.22) * fade),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Ascension : l'écran blanchit, un rayon de lumière monte, l'icône s'élève, puis le nouveau
/// compteur et les bonus apparaissent.
/// [oaths] : défis tenus pendant le cycle, avec leur rang avant et après.
Future<void> showAscensionFx(BuildContext context, int ascensions, double mult, double scaleMult,
        {List<(Oath, int, int)> oaths = const [], int Function(Oath, int)? bonusAt}) =>
    _overlay(context, _AscensionFx(ascensions, mult, scaleMult, oaths, bonusAt ?? (o, rank) => o.bonusAt(rank)));

class _AscensionFx extends StatefulWidget {
  const _AscensionFx(this.count, this.mult, this.scaleMult, this.oaths, this.bonusAt);
  final List<(Oath, int, int)> oaths;
  final int Function(Oath, int) bonusAt;
  final int count;
  final double mult, scaleMult;

  @override
  State<_AscensionFx> createState() => _AscensionFxState();
}

class _AscensionFxState extends State<_AscensionFx> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void initState() {
    super.initState();
    Feel.heavy();
    Feel.play(Sfx.legendaire);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const violet = Color(0xFFB388FF);
    const gold = Color(0xFFFFD166);
    return GestureDetector(
      onTap: () {
        if (_in.value > 0.75) Navigator.pop(context);
      },
      child: Material(
        color: const Color(0xEE0B0620),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final size = MediaQuery.sizeOf(context);
            // 0–0,15 : éclair blanc. 0,1–0,55 : rayon qui monte et icône qui s'élève. Ensuite : textes.
            final flash = t < 0.15 ? 1 - t / 0.15 : 0.0;
            final beam = Curves.easeOut.transform(((t - 0.08) / 0.35).clamp(0.0, 1.0));
            final rise = Curves.easeOutBack.transform(((t - 0.15) / 0.4).clamp(0.0, 1.0));
            final texts = ((t - 0.55) / 0.2).clamp(0.0, 1.0);
            final bonus = ((t - 0.7) / 0.2).clamp(0.0, 1.0);
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 4, violet.withValues(alpha: 0.6 * rise), rays: 16))),
                // Rayon de lumière vertical.
                Positioned(
                  left: size.width / 2 - 60,
                  width: 120,
                  bottom: 0,
                  height: size.height * beam,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [violet.withValues(alpha: 0.0), Colors.white.withValues(alpha: 0.55), violet.withValues(alpha: 0.0)],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(child: CustomPaint(painter: BurstPainter(((t - 0.45) * 1.6).clamp(0.0, 1.0), const [gold, Colors.white, violet], count: 70, seed: 7))),
                Positioned(
                  left: 0,
                  right: 0,
                  top: size.height * (0.75 - 0.45 * rise),
                  child: Column(children: [
                    Transform.scale(scale: 0.6 + 0.6 * rise, child: const GameIcon('ascension', size: 110)),
                    const SizedBox(height: 12),
                    Opacity(
                      opacity: texts,
                      child: Column(children: [
                        const Text('ASCENSION', style: TextStyle(color: Colors.white70, fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.w800)),
                        Text('${widget.count}', style: const TextStyle(color: gold, fontSize: 78, fontWeight: FontWeight.w900, height: 1)),
                      ]),
                    ),
                    const SizedBox(height: 18),
                    Opacity(
                      opacity: bonus,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - bonus)),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          decoration: BoxDecoration(
                            color: Sea.cream,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: violet, width: 3),
                          ),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('Or et XP ×${widget.mult.toStringAsFixed(2).dec}', 'Gold and XP ×${widget.mult.toStringAsFixed(2)}'),
                                style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.w900)),
                            Text(tr('Écailles et perles ×${widget.scaleMult.toStringAsFixed(2).dec}', 'Scales and pearls ×${widget.scaleMult.toStringAsFixed(2)}'),
                                style: const TextStyle(color: Sea.ink, fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            const Row(mainAxisSize: MainAxisSize.min, children: [
                              GameIcon('coin', size: 26),
                              SizedBox(width: 6),
                              GameIcon('xp', size: 26),
                              SizedBox(width: 6),
                              GameIcon('scale', size: 26),
                              SizedBox(width: 6),
                              GameIcon('pearl', size: 26),
                            ]),
                            for (final (o, before, after) in widget.oaths) ...[
                              const SizedBox(height: 8),
                              Text(
                                  widget.bonusAt(o, after) > widget.bonusAt(o, before)
                                      ? tr('${o.label} : rang ${Oath.rankNames[after - 1]}, +${widget.bonusAt(o, after) - widget.bonusAt(o, before)}${o.unit} ${o.gain}', '${o.label}: rank ${Oath.rankNames[after - 1]}, +${widget.bonusAt(o, after) - widget.bonusAt(o, before)}${o.unit} ${o.gain}')
                                      : after == Oath.maxRank
                                          ? tr('${o.label} : rang V déjà gagné. Ton bonus est bien actif.', '${o.label}: rank V already earned. Your bonus is active.')
                                          : tr('${o.label} tenu, sans nouveau rang', '${o.label} held, no new rank'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFF7A4DB8), fontSize: 15, fontWeight: FontWeight.w900)),
                            ],
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (t > 0.85)
                      Text(tr('Touche pour continuer', 'Tap to continue'),
                          style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                ),
                if (flash > 0) Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: flash))),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// « Améliorer » et son prix en perles, grisé quand ce n'est pas possible.
class CardUpgradeButton extends StatelessWidget {
  const CardUpgradeButton({super.key, required this.player, required this.card, required this.onTap});
  final Player player;
  final CardDef card;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cost = player.cardUpgradeCost(card.id);
    final can = player.canUpgradeCard(card.id);
    if (cost == null) return const MaxButton(height: 58, width: 240);
    return RopeButton(
      label: tr('Améliorer', 'Upgrade'),
      width: 240,
      height: 58,
      // Gris mais touchable : un toucher passe encore l'animation.
      color: can ? Sea.coral : const Color(0xFFAFC3C7),
      shadow: can ? Sea.coralShadow : const Color(0xFF8CA4A9),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 10),
        const GameIcon('pearl', size: 24),
        const SizedBox(width: 3),
        Text('${cost.$2}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
      ]),
      onTap: onTap,
    );
  }
}

/// Amélioration d'une carte : elle arrive, se retourne en brillant, puis montre son nouveau niveau.
/// Avec [player] et [button] (la place du bouton « Améliorer » à l'écran), ce bouton reste là pendant l'animation :
/// chaque tape dessus la passe et lance l'amélioration suivante.
Future<void> showCardUpgradeFx(BuildContext context, CardDef card, int before, int after, {Player? player, Rect? button}) =>
    _overlay(context, _CardUpgradeFx(card, before, after, player, button));

class _CardUpgradeFx extends StatefulWidget {
  const _CardUpgradeFx(this.card, this.before, this.after, this.player, this.button);
  final CardDef card;
  final int before, after;
  final Player? player;
  final Rect? button;

  @override
  State<_CardUpgradeFx> createState() => _CardUpgradeFxState();
}

class _CardUpgradeFxState extends State<_CardUpgradeFx> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();
  bool _flipped = false;
  late int _before = widget.before, _after = widget.after;

  /// Tape sur le bouton. Quand la série est finie, elle ne fait rien (et ne ferme pas l'écran).
  /// [quick] : appui long, la carte montre son nouveau niveau sans se retourner.
  void _next({bool quick = false}) {
    final p = widget.player!, id = widget.card.id;
    if (!p.canUpgradeCard(id)) return;
    setState(() {
      _before = p.cardLevel(id);
      p.upgradeCard(id);
      _after = p.cardLevel(id);
    });
    _flipped = quick;
    Feel.medium();
    Feel.play(Sfx.clic);
    // La carte est déjà là : elle se retourne tout de suite.
    _in.forward(from: quick ? 0.95 : 0.3);
  }

  @override
  void initState() {
    super.initState();
    Feel.medium();
    _in.addListener(() {
      if (!_flipped && _in.value > 0.45) {
        _flipped = true;
        Feel.heavy();
        Feel.play(Sfx.niveau);
      }
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.card.rarity.color;
    final w = min(MediaQuery.sizeOf(context).width * 0.62, 260.0);
    return GestureDetector(
      onTap: () {
        if (_in.value > 0.7) Navigator.pop(context);
      },
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final enter = Curves.easeOutBack.transform((t / 0.25).clamp(0.0, 1.0));
            // Demi-tour entre 0,3 et 0,6 : on voit l'ancien niveau, puis le nouveau.
            final flip = ((t - 0.3) / 0.3).clamp(0.0, 1.0);
            final angle = pi * Curves.easeInOut.transform(flip);
            final showNew = flip >= 0.5;
            final glow = showNew ? (1 - ((t - 0.45) / 0.4).clamp(0.0, 1.0)) : 0.0;
            final text = ((t - 0.6) / 0.2).clamp(0.0, 1.0);
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 5, color.withValues(alpha: 0.5 * enter), rays: 16))),
                Positioned.fill(child: CustomPaint(painter: BurstPainter(((t - 0.45) * 1.8).clamp(0.0, 1.0), [color, Colors.white, const Color(0xFFFFD166)], count: 50, seed: 11))),
                // Au-dessus du bouton, sans jamais le recouvrir.
                Positioned(
                  left: 0,
                  right: 0,
                  top: widget.button == null ? 0 : MediaQuery.paddingOf(context).top,
                  bottom: widget.button == null ? 0 : null,
                  height: widget.button == null ? null : max(0.0, widget.button!.top - MediaQuery.paddingOf(context).top - 8),
                  child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Transform.scale(
                      scale: 0.5 + 0.5 * enter,
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0015)
                          ..rotateY(showNew ? angle - pi : angle),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [BoxShadow(color: Colors.white.withValues(alpha: 0.8 * glow), blurRadius: 40, spreadRadius: 6)],
                          ),
                          child: CardFace(card: widget.card, width: w, level: showNew ? _after : _before),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Opacity(
                      opacity: text,
                      child: Column(children: [
                        Text(tr('CARTE AMÉLIORÉE', 'CARD UPGRADED'), style: TextStyle(color: Colors.white70, fontSize: 16, letterSpacing: 4, fontWeight: FontWeight.w800)),
                        Text(tr('Niveau $_after', 'Level $_after'), style: const TextStyle(color: Color(0xFFFFD166), fontSize: 40, fontWeight: FontWeight.w900)),
                      ]),
                    ),
                  ]))),
                ),
                if (widget.button case final r?)
                  Positioned.fromRect(
                    rect: r,
                    // Toucher le bouton ne ferme jamais l'écran, même grisé ou au maximum.
                    child: GestureDetector(
                      onTap: () {},
                      child: HoldToRepeat(
                        can: () => widget.player!.canUpgradeCard(widget.card.id),
                        tap: _next,
                        act: () => _next(quick: true),
                        builder: (onTap) => CardUpgradeButton(player: widget.player!, card: widget.card, onTap: onTap ?? () {}),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
