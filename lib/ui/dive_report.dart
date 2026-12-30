import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'bubble_line.dart';
import '../data/boss_stars.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/player.dart';
import 'boss_book.dart';
import 'fx.dart';
import 'sheets.dart';
import 'depth_help.dart';
import 'dive_share.dart';
import 'theme.dart';

/// Le bilan réduit (réglage) : les prises défilent, le niveau et les gains restent visibles.
class DiveReport {
  const DiveReport({
    required this.depth,
    required this.catches,
    required this.chests,
    required this.mult,
    this.wanderer = false,
    this.wandererGold = 0,
    this.bubble = -1,
    required this.levelBefore,
    this.pearls = 0,
    this.fight,
    this.stars = const [],
    this.records = const [],
    this.hull,
    this.onHull,
    this.notes = const [],
    this.goal,
    this.again = true,
    this.together = false,
    this.quit,
    this.askHelp,
  });

  final double depth;
  final List<Catch> catches;
  final List<ChestReward> chests;

  /// Multiplicateur d'esquives de la plongée.
  final double mult;

  /// Un boss errant (Requin squelette) a été battu : bonus ×50 affiché à part.
  final bool wanderer;

  /// Or en plus du boss errant, déjà versé : il compte dans le total affiché.
  final double wandererGold;

  /// Rang de la bulle de boss (-1 : pas de bulle).
  final int bubble;
  final int levelBefore;

  /// Perles du boss errant.
  final int pearls;
  final BossResult? fight;

  /// Étoiles de boss gagnées à cette plongée.
  final List<BossStar> stars;
  final List<(String, String, String)> records;

  /// Ce qui a empêché de descendre plus bas.
  final String? hull;

  /// La ligne « Trop profond » a été touchée : le bilan se ferme, puis les étapes s'ouvrent.
  final VoidCallback? onHull;
  final List<String> notes;

  /// Le prochain but.
  final String? goal;

  /// Propose de replonger (pas après la plongée d'un ami).
  final bool again;

  /// Pêche à plusieurs : pas de « Replonger », la suite se joue sur l'écran coop.
  final bool together;

  /// Pêche à plusieurs, invité : quitter le groupe.
  final VoidCallback? quit;

  /// Boss raté avec un équipage : l'appeler à l'aide.
  final VoidCallback? askHelp;
}

/// Ouvre le bilan réduit. Renvoie true si le joueur veut replonger tout de suite.
Future<bool> showDiveReport(BuildContext context, Player player, DiveReport r) async {
  final gold = r.wandererGold + r.catches.fold<double>(0, (a, c) => a + c.value) + r.chests.fold<double>(0, (a, x) => a + x.gold);
  final scales = r.catches.fold<int>(0, (a, c) => a + c.scales) + r.chests.fold<int>(0, (a, x) => a + x.scales);
  final nacre = r.catches.fold<int>(0, (a, c) => a + c.blackNacre);
  final xp = r.catches.fold<int>(0, (a, c) => a + c.xp);
  final starPearls = r.stars.fold<int>(0, (a, s) => a + s.pearls);
  // Les compteurs attendent la sortie du bilan : les pièces y volent à ce moment-là.
  final gains = {'coin': gold, 'scale': scales, 'xp': xp, if (nacre > 0) 'black_nacre': nacre, if (r.pearls + starPearls > 0) 'pearl': r.pearls + starPearls};
  Wallet.hold(gains);
  final again = await Navigator.of(context).push<bool>(PageRouteBuilder(
    opaque: false,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => Material(color: const Color(0xCC03111F), child: _Report(player, r, gains)),
    transitionsBuilder: (_, anim, _, c) => FadeTransition(opacity: anim, child: c),
  ));
  if (!context.mounted) {
    Wallet.release(gains);
    return false;
  }
  Feel.play(Sfx.pieces);
  final size = MediaQuery.sizeOf(context);
  Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
  return again ?? false;
}

class _Report extends StatelessWidget {
  const _Report(this.player, this.r, this.gains);
  final Player player;
  final DiveReport r;
  final Map<String, num> gains;

  /// Les prises dans l'ordre d'affichage : les boss, puis les nouveautés, puis les plus précieuses.
  List<Catch> get _sorted {
    int rank(Catch c) => c.species.boss ? 3 : (c.isNew ? 2 : (c.isNewVariant ? 1 : 0));
    return [...r.catches]..sort((a, b) => rank(a) != rank(b) ? rank(b) - rank(a) : b.value.compareTo(a.value));
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sorted;
    final best = sorted.firstOrNull;
    final unlocks = player.level > r.levelBefore ? levelUnlocks(player, r.levelBefore, player.level) : const <String>[];
    final big = r.chests.where((c) => !c.tier.small).toList();
    final small = <ChestTier, List<ChestReward>>{};
    for (final c in r.chests.where((c) => c.tier.small)) {
      (small[c.tier] ??= []).add(c);
    }

    // Chaque bloc arrive l'un après l'autre, avec son son pour les grands moments.
    var delay = 0;
    final blocks = <Widget>[];
    void add(Widget child, {Sfx? sound, bool buzz = false}) {
      blocks.add(Padding(padding: const EdgeInsets.only(top: 8), child: _Pop(delay: delay, sound: sound, buzz: buzz, child: child)));
      delay += sound == null ? 110 : 320;
    }

    if (best != null) add(_Hero(best, player), sound: best.isNew || best.isNewVariant || best.species.boss ? Sfx.rarete : null, buzz: best.worthReveal);
    for (final (i, c) in sorted.skip(1).indexed) {
      add(_CatchRow(c, player, i));
    }
    if (r.fight != null && r.stars.isNotEmpty) {
      add(_box(Column(children: [BossStarsRow(player: player, result: r.fight!, won: r.stars, size: 40)])), sound: Sfx.carteRare);
    }
    if (r.records.isNotEmpty) {
      add(
          _box(
              Column(children: [
                for (final (icon, label, value) in r.records)
                  _iconLine(GameIcon(icon, size: 26), tr('Record ! $label', 'Record! $label'), value),
              ]),
              rare: true),
          sound: Sfx.combo);
    }
    for (final c in big) {
      add(_box(_chest(c, c.tier.label)), sound: Sfx.coffre, buzz: true);
    }
    if (small.isNotEmpty) {
      add(_box(Column(children: [
        for (final MapEntry(key: tier, value: list) in small.entries)
          _chest(
              ChestReward(tier, list.fold(0, (a, c) => a + c.gold), list.fold(0, (a, c) => a + c.scales), list.any((c) => c.card)),
              list.length > 1 ? '${tier.label} ×${list.length}' : tier.label),
      ])));
    }
    for (final n in r.notes) {
      add(_line(Icons.info_outline_rounded, n, Sea.inkSoft));
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Center(
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Butin de plongée', 'Dive loot'), style: Sea.titleStyle)),
              if (r.depth > 0)
                Text(tr('REMONTÉ DE ${r.depth.round()} M', 'BACK FROM ${r.depth.round()} M'),
                    style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w800, letterSpacing: 1.5, fontSize: 12)),
              if (r.hull case final h?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: DepthLine(
                      text: h,
                      onTap: () {
                        r.onHull?.call();
                        Navigator.pop(context, false);
                      }),
                ),
              // Seules les prises défilent : le niveau et les gains restent sous les yeux.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks),
                ),
              ),
              if (player.level > r.levelBefore)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _Pop(delay: 0, sound: Sfx.niveau, buzz: true, child: _level(unlocks)),
                ),
              Padding(padding: const EdgeInsets.only(top: 8), child: _totals()),
              const SizedBox(height: 8),
              if (r.goal case final g?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.flag_rounded, color: Sea.tealShadow, size: 18),
                    const SizedBox(width: 6),
                    Flexible(child: Text(g, textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 13.5))),
                  ]),
                ),
              if (r.askHelp case final call?) ...[
                RopeButton(
                    label: tr('Appeler à l\'aide', 'Call for help'),
                    icon: 'flare',
                    width: 240,
                    height: 58,
                    fontSize: 21,
                    onTap: () {
                      call();
                      Navigator.pop(context, false);
                    }),
                const SizedBox(height: 10),
              ],
              if (r.again && !r.together)
                Row(children: [
                  Expanded(child: RopeButton(label: 'OK', height: 56, fontSize: 20, onTap: () => Navigator.pop(context, false))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: RopeButton(
                      label: tr('Replonger', 'Dive again'),
                      height: 56,
                      fontSize: 18,
                      color: Sea.teal,
                      shadow: Sea.tealShadow,
                      onTap: () => Navigator.pop(context, true),
                    ),
                  ),
                ])
              else
                RopeButton(label: 'OK', width: 240, height: 58, fontSize: 22, onTap: () => Navigator.pop(context, false)),
              TextButton.icon(
                onPressed: () => showDiveShareCard(
                  context,
                  depth: r.depth,
                  catches: r.catches,
                  gains: gains,
                  mult: r.mult,
                  wanderer: r.wanderer,
                  bubble: r.bubble,
                ),
                icon: const Icon(Icons.share_rounded, size: 17, color: Sea.tealShadow),
                label: Text(tr('Partager', 'Share'), style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              if (r.quit case final quit?)
                TextButton(
                  onPressed: () {
                    quit();
                    Navigator.pop(context, false);
                  },
                  child: Text(tr('Quitter la coop', 'Leave co-op'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _level(List<String> unlocks) => _box(
      Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.star_rounded, color: Sea.rare, size: 30),
          const SizedBox(width: 6),
          Text(tr('Niveau ${player.level} !', 'Level ${player.level}!'), style: const TextStyle(color: Sea.title, fontSize: 22, fontWeight: FontWeight.w900)),
        ]),
        if (unlocks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(unlocks.join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
      ]),
      rare: true);

  Widget _totals() => _box(Column(children: [
        Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 6, children: [
          for (final MapEntry(key: k, value: v) in gains.entries)
            if (v > 0 || k == 'coin')
              Row(mainAxisSize: MainAxisSize.min, children: [
                GameIcon(k, size: 24),
                const SizedBox(width: 5),
                Text('+${shortNumber(v)}', style: const TextStyle(color: Sea.ink, fontSize: 19, fontWeight: FontWeight.w900)),
              ]),
        ]),
        if (r.bubble >= 0) BubbleLine(r.bubble, r.catches.fold<double>(0, (a, c) => a + c.value)),
        if (r.mult > 1.001)
          Text(tr('Dont esquives ×${r.mult.toStringAsFixed(1).dec}', 'Including dodges ×${r.mult.toStringAsFixed(1)}'),
              style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 13)),
        if (r.wanderer)
          Text(tr('Boss errant ×50', 'Roaming boss ×50'),
              style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 13)),
      ]));

  static Widget _chest(ChestReward c, String label) => _iconLine(
        GameIcon(c.tier == ChestTier.bouteille ? 'bottle' : (c.tier == ChestTier.perleFeu ? 'pearl' : (c.tier == ChestTier.piece ? 'coin' : 'chest')), size: 30),
        c.card ? tr('$label : une carte !', '$label: a card!') : label,
        null,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          const GameIcon('coin', size: 18),
          Text(' ${shortNumber(c.gold)}  ', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
          const GameIcon('scale', size: 18),
          Text(' ${shortNumber(c.scales)}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
        ]),
      );

  static Widget _iconLine(Widget icon, String label, String? value, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          icon,
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14))),
          if (value != null) Text(value, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
          ?trailing,
        ]),
      );

  static Widget _line(IconData icon, String text, Color color) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 6),
        Flexible(child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13))),
      ]);

  static Widget _box(Widget child, {bool rare = false}) =>
      Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), decoration: Sea.row(0, rare: rare), child: child);
}

/// Les pastilles d'une prise : ce qu'elle a de nouveau.
List<(String, Color)> _tags(Catch c) => [
      if (c.species.boss) (tr('Boss vaincu !', 'Boss beaten!'), const Color(0xFFE0573A)),
      if (c.isNew) (tr('Nouvelle espèce !', 'New species!'), const Color(0xFFC27C00)),
      if (c.isNewVariant) (tr('Nouvelle variante', 'New variant'), deepTint(c.variant.color)),
      if (c.isDaily) (tr('Poisson du jour ×3', 'Fish of the day ×3'), const Color(0xFFD0601A)),
      if (c.isRecord) (tr('Record de taille', 'Size record'), const Color(0xFF1E8E4E)),
    ];

Widget _tag(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: color, width: 1.5)),
      child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 11.5)),
    );

String _sizeText(double cm) =>
    cm >= 100 ? '${(cm / 100).toStringAsFixed(2).dec} m' : '${cm.round()} cm';

/// La maîtrise de l'espèce. Rien pour un boss.
class _Mastery extends StatelessWidget {
  const _Mastery(this.c, this.player);
  final Catch c;
  final Player player;

  @override
  Widget build(BuildContext context) => c.species.boss
      ? const SizedBox.shrink()
      : MasteryBadge(species: c.species, count: player.bestiary[c.species.id]?.count ?? 0, up: c.masteryUp);
}

/// La prise mise en avant. Un toucher montre sa fiche en grand, avec la taille comparée.
class _Hero extends StatelessWidget {
  const _Hero(this.c, this.player);
  final Catch c;
  final Player player;

  @override
  Widget build(BuildContext context) {
    final color = c.variant != Variant.normal ? c.variant.color : c.species.rarity.color;
    final fish = FishIcon(species: c.species, size: 150, variant: c.variant, mutation: c.mutation);
    return GestureDetector(
      onTap: () => showCatchReveal(context, c),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        decoration: Sea.row(0, rare: c.worthReveal),
        child: Column(children: [
          SizedBox(
            height: 92,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(child: ClipRect(child: CustomPaint(painter: SunburstPainter(0.3, color, rays: 14)))),
              // Nouvelle espèce : la silhouette d'abord, puis la couleur.
              if (c.isNew)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1400),
                  curve: const Interval(0.45, 1),
                  builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
                    Opacity(opacity: v, child: fish),
                    if (v < 1) Opacity(opacity: 1 - v, child: FishIcon(species: c.species, size: 150, silhouette: true)),
                  ]),
                )
              else
                fish,
            ]),
          ),
          Text(c.fullName, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 19, fontWeight: FontWeight.w900)),
          Text('${c.species.rarity.label} · ${_sizeText(c.sizeCm)} · +${shortNumber(c.value)}',
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
          if (_tags(c).isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [for (final (t, col) in _tags(c)) _tag(t, col)]),
          ],
          if (!c.species.boss) ...[const SizedBox(height: 5), _Mastery(c, player)],
        ]),
      ),
    );
  }
}

/// Les autres prises, une par ligne.
class _CatchRow extends StatelessWidget {
  const _CatchRow(this.c, this.player, this.index);
  final Catch c;
  final Player player;
  final int index;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => showCatchReveal(context, c),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: Sea.row(index + 1, rare: c.isNew || c.isNewVariant),
          child: Row(children: [
            FishIcon(species: c.species, size: 56, variant: c.variant, mutation: c.mutation),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.fullName, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
                Text('${_sizeText(c.sizeCm)} · +${shortNumber(c.value)}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
                if (_tags(c).isNotEmpty) Wrap(spacing: 4, runSpacing: 2, children: [for (final (t, col) in _tags(c)) _tag(t, col)]),
              ]),
            ),
            SizedBox(width: 92, child: _Mastery(c, player)),
          ]),
        ),
      );
}

/// Un bloc du bilan : il attend son tour, puis surgit (avec un son pour les grands moments).
class _Pop extends StatefulWidget {
  const _Pop({required this.child, required this.delay, this.sound, this.buzz = false});
  final Widget child;
  final int delay;
  final Sfx? sound;
  final bool buzz;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.delay + 260));

  @override
  void initState() {
    super.initState();
    var rang = false;
    _c.addListener(() {
      if (rang || _c.value * (widget.delay + 260) < widget.delay) return;
      rang = true;
      if (widget.sound case final s?) Feel.play(s);
      if (widget.buzz) Feel.medium();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final k = ((_c.value * (widget.delay + 260) - widget.delay) / 260).clamp(0.0, 1.0);
          return Opacity(opacity: min(1.0, k * 1.5), child: Transform.scale(scale: 0.85 + 0.15 * Curves.easeOutBack.transform(k), child: child));
        },
      );
}
