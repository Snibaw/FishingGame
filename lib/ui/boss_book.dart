import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/boss_stars.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/zones.dart';
import '../game/dive_game.dart' show DiveOutcome;
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'coach.dart';
import 'dive_screen.dart';
import 'gauntlet.dart';
import 'sheets.dart' show FishIcon, Tabs;
import 'theme.dart';

/// L'écran des boss, ouvert par la carte du bestiaire et par le port : une grande carte par boss, de la surface
/// au fond. Chacune dit s'il reste à prendre depuis la dernière ascension, porte ses trois étoiles et son
/// entraînement (un boss déjà rencontré se refait quand on veut, sans récompense et sans rien changer à la partie).
/// [sunken] : seulement les boss engloutis, ou seulement les autres (null : tous).
/// [test] : tous les boss, en normal et en Apex (comptes que le serveur marque comme testeurs).
/// [tour] : tuto d'après le crabe géant, les premiers boss sont encadrés.
Future<void> showBossBook(BuildContext context, Player player, {int? world, bool? sunken, bool test = false, bool tour = false}) {
  Feel.play(Sfx.clic);
  if (!test) player.markBossMapSeen();
  return Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => _BossPage(player: player, world: world, sunken: sunken, test: test, tour: tour)));
}

class _BossPage extends StatefulWidget {
  const _BossPage({required this.player, required this.world, required this.sunken, required this.test, required this.tour});
  final Player player;
  final int? world;
  final bool? sunken;
  final bool test, tour;

  @override
  State<_BossPage> createState() => _BossPageState();
}

class _BossPageState extends State<_BossPage> {
  int? _world;
  late bool _tour = widget.tour;
  final _firstKey = GlobalKey();

  /// Les boss montrés pour un monde. Les engloutis n'apparaissent qu'une fois leur monde ouvert.
  List<Species> _bosses(int w) {
    final player = widget.player, sunken = widget.sunken;
    return [
      for (final b in bossLadderOf(w))
        if (sunken != null ? (b.minDepth >= abyssDepth) == sunken : widget.test || b.minDepth < abyssDepth || player.abyssUnlockedOf(w)) b,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player, test = widget.test;
    final page = Scaffold(
      backgroundColor: Sea.cream,
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'serif'),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: player,
            builder: (context, _) {
              final worlds = [
                for (var w = 0; w < 4; w++)
                  if (widget.sunken == true ? player.abyssUnlockedOf(w) : test || player.worldUnlocked(w) || player.bestDepthOf(w) > 0) w,
              ];
              final wanted = _world ?? widget.world ?? player.world;
              final w = worlds.contains(wanted) ? wanted : worlds.first;
              final all = [for (final w in worlds) ..._bosses(w)];
              final ever = player.everBeatenBosses, everApex = player.everBeatenApexBosses;
              final names = [tr('Mer', 'Sea'), tr('Préhist.', 'Prehist.'), tr('Volcans', 'Volcanoes'), 'Astral'];
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: Row(children: [
                    const BackArrow(onDark: false),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(test ? tr('Essayer un boss', 'Try a boss') : (widget.sunken == true ? tr('Boss engloutis', 'Sunken bosses') : Player.worldNames[w]), style: Sea.titleStyle),
                      ),
                    ),
                    // La même largeur que la flèche, pour que le nom reste au milieu.
                    const SizedBox(width: BackArrow.size),
                  ]),
                ),
                if (!test)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      _Count('palmares_vert', all.where((b) => ever.contains(b.id)).length, all.length),
                      // Les étoiles du monde affiché.
                      () {
                        final (got, max) = player.bossStarsOf(w, sunken: widget.sunken);
                        return BossStarCount(got, max);
                      }(),
                      _Count('palmares_rouge', all.where((b) => everApex.contains(b.id)).length, all.length),
                    ]),
                  ),
                if (worlds.length > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Tabs(labels: [for (final w in worlds) names[w]], selected: worlds.indexOf(w), onTap: (i) => setState(() => _world = worlds[i])),
                  ),
                const SizedBox(height: 4),
                Expanded(
                  child: ListView(
                    // Un monde, une liste : on repart du haut en changeant d'onglet.
                    key: ValueKey(w),
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                    children: [
                      // Le crabe et les deux suivants, d'un bloc : c'est ce que le tuto encadre.
                      Column(key: _firstKey, children: [for (final b in _bosses(w).take(3)) _BossCard(player: player, boss: b, test: test)]),
                      for (final b in _bosses(w).skip(3)) _BossCard(player: player, boss: b, test: test),
                      if (!test) ...[
                        const SizedBox(height: 10),
                        GauntletButton(player: player, world: w, onDone: () => setState(() {})),
                      ],
                    ],
                  ),
                ),
              ]);
            },
          ),
        ),
      ),
    );
    return Stack(children: [
      Positioned.fill(child: page),
      if (_tour)
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: CoachMark(
              target: _firstKey,
              framed: true,
              title: tr('Crabe géant : battu !', 'Giant crab: beaten!'),
              text: tr('La coche verte le dit. Plus bas, d\'autres boss t\'attendent : descends jusqu\'à leur profondeur pour les découvrir.',
                  'The green tick says so. Deeper down, more bosses are waiting: dive to their depth to discover them.'),
              onDismiss: () => setState(() => _tour = false),
            ),
          ),
        ),
    ]);
  }
}

/// « (sceau) 26/40 » : les boss battus depuis toujours. Un autre dessin que les coches des cartes, qui ne valent
/// que pour l'ascension en cours.
class _Count extends StatelessWidget {
  const _Count(this.icon, this.got, this.all);
  final String icon;
  final int got, all;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(5, 3, 12, 3),
        decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(22), border: Border.all(color: Sea.border, width: 2.5)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          GameIcon(icon, size: 30),
          const SizedBox(width: 6),
          Text('$got/$all', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
        ]),
      );
}

/// « ★ 12/48 »
class BossStarCount extends StatelessWidget {
  const BossStarCount(this.got, this.all, {super.key});
  final int got, all;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(7, 3, 11, 3),
        decoration: BoxDecoration(color: const Color(0xFFFFF3C9), borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.rare, width: 2)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, color: Sea.rare, size: 22),
          const SizedBox(width: 3),
          Text('$got/$all', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
        ]),
      );
}

String _starGoal(BossStar s, Species b, {bool short = false}) => switch (s) {
      BossStar.beaten => tr('Vaincu', 'Beaten'),
      BossStar.clean => tr('Sans erreur', 'No mistake'),
      BossStar.fast => short ? '${bossParOf(b.id)} s' : tr('En ${bossParOf(b.id)} s', 'In ${bossParOf(b.id)} s'),
    };

class _Star extends StatelessWidget {
  const _Star(this.star, this.boss, {required this.won, this.size = 26, this.card = false});
  final BossStar star;
  final Species boss;
  final bool won, card;
  final double size;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        GameIcon(won ? 'coop_etoile' : 'coop_etoile_vide', size: card ? 30 : size),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_starGoal(star, boss, short: card),
              textAlign: TextAlign.center,
              style: card
                  ? const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 10.5, shadows: [Shadow(color: Color(0x99000000), offset: Offset(0, 1), blurRadius: 2)])
                  : TextStyle(color: won ? Sea.ink : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: size > 30 ? 14 : 12)),
        ),
      ]);
}

/// Les trois étoiles d'un combat : les nouvelles ([won]) surgissent. Sans aucune (entraînement), celles du combat.
class BossStarsRow extends StatelessWidget {
  const BossStarsRow({super.key, required this.player, required this.result, this.won = const [], this.size = 58});
  final Player player;
  final BossResult result;
  final List<BossStar> won;
  final double size;

  @override
  Widget build(BuildContext context) {
    final boss = speciesById(result.id);
    return Row(children: [
      for (final s in BossStar.values)
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: won.contains(s) ? 0 : 1, end: 1),
            duration: Duration(milliseconds: 500 + 250 * s.index),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: _Star(s, boss, won: won.isEmpty ? result.stars & s.bit != 0 : player.hasBossStar(result.id, s), size: size),
          ),
        ),
    ]);
  }
}

/// Dans la pause d'un combat : les trois étoiles du boss, prises ou manquantes, comment les prendre et où en est ce
/// combat. [counts] est faux quand rien n'est gagné (entraînement, défi des boss, plongée de la semaine).
class BossStarsGuide extends StatelessWidget {
  const BossStarsGuide({super.key, required this.player, required this.fight, required this.counts});
  final Player player;
  final BossResult fight;
  final bool counts;

  @override
  Widget build(BuildContext context) {
    final boss = speciesById(fight.id);
    final par = bossParOf(fight.id);
    Widget row(BossStar s) {
      final owned = player.hasBossStar(fight.id, s);
      // Le boss vient d'être vaincu : l'étoile sera notée au retour à la surface.
      final got = owned || (counts && fight.won && fight.stars & s.bit != 0);
      final how = switch (s) {
        BossStar.beaten => tr('Remplis la barre de capture.', 'Fill the catch bar.'),
        BossStar.clean => tr('Aucun faux geste. Une Seconde chance compte comme une erreur.', 'No wrong move. A Second chance counts as a mistake.'),
        BossStar.fast => tr('Gagne avec $par s de combat au plus.', 'Win in $par s of fighting at most.'),
      };
      final (String, Color)? now = got || fight.won
          ? null
          : switch (s) {
              BossStar.beaten => null,
              BossStar.clean => fight.errors == 0
                  ? (tr('Encore possible', 'Still possible'), Sea.tealShadow)
                  : (tr('Ratée pour ce combat', 'Missed this fight'), Sea.coralShadow),
              BossStar.fast => fight.seconds <= par
                  ? (tr('${fight.seconds.ceil()} s sur $par', '${fight.seconds.ceil()} s of $par'), Sea.tealShadow)
                  : (tr('Trop tard pour ce combat', 'Too late this fight'), Sea.coralShadow),
            };
      return Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
        child: Row(children: [
          GameIcon(got ? 'coop_etoile' : 'coop_etoile_vide', size: 34),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_starGoal(s, boss), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
              Text(got ? tr('Obtenue', 'Earned') : how, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
              if (now case final now?) Text(now.$1, style: TextStyle(color: now.$2, fontWeight: FontWeight.w900, fontSize: 12)),
            ]),
          ),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(boss.name, textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
      ),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 3),
        decoration: Sea.row(0),
        child: Column(children: [for (final s in BossStar.values) row(s)]),
      ),
      if (!counts)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 5, 4, 0),
          child: Text(tr('Entraînement : aucune étoile à gagner ici.', 'Practice: no stars to earn here.'),
              textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
        ),
    ]);
  }
}

/// La carte d'un boss, comme celle d'une région : ses couleurs, sa tranche de profondeur, ses étoiles et son
/// entraînement. Les coches, à cheval sur le coin, valent jusqu'à la prochaine ascension : verte, battu ; rouge,
/// battu en Apex. Jamais rencontré : une ombre et un cadenas.
class _BossCard extends StatelessWidget {
  const _BossCard({required this.player, required this.boss, required this.test});
  final Player player;
  final Species boss;
  final bool test;

  /// La largeur pour laquelle la carte est dessinée : plus étroite, elle rétrécit d'un bloc.
  static const _width = 368.0;

  @override
  Widget build(BuildContext context) {
    final w = boss.world;
    final beaten = player.bossesBeaten.contains(boss.id), apex = player.apexBossesBeaten.contains(boss.id);
    final met = test || beaten || player.bossStars.containsKey(boss.id) || player.trophyBosses.contains(boss.id) || player.bestiary.containsKey(boss.id);
    final ladder = bossLadderOf(w);
    final i = ladder.indexOf(boss);
    final from = i <= 0 ? 0 : ladder[i - 1].minDepth.round() + 1;
    final zones = Zone.of(w);
    final zone = Zone.at(boss.minDepth - 1, w);
    final next = zones[min(zones.indexOf(zone) + 1, zones.length - 1)];
    final best = player.bestDepthOf(w).round();
    final here = best > 0 && best >= from && best <= boss.minDepth.round();
    const tagText = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13);
    Widget tag(Widget child) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20)),
          child: child,
        );
    final tags = Row(mainAxisSize: MainAxisSize.min, children: [
      tag(Text(tr('$from à ${boss.minDepth.round()} m', '$from to ${boss.minDepth.round()} m'), style: tagText)),
      // Le record du monde, sur la tranche où il est.
      if (here) ...[
        const SizedBox(width: 5),
        tag(Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.flag_rounded, color: Sea.coralShadow, size: 15),
          Text(' $best m', style: tagText),
        ])),
      ],
      if (zone == Zone.fosse && player.levelOf(Upgrade.coque) == 0) ...[
        const SizedBox(width: 5),
        tag(Row(mainAxisSize: MainAxisSize.min, children: [const GameIcon('lock', size: 15), Text(tr(' Coque', ' Hull'), style: tagText)])),
      ],
    ]);
    Widget picture = FishIcon(species: boss, size: met ? 148 : 138, silhouette: !met);
    // Inconnu : une ombre claire sur le fond sombre.
    if (!met) picture = ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x38FFFFFF), BlendMode.srcIn), child: picture);
    final card = Container(
      height: met ? 142 : 112,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [Color.lerp(zone.color, Colors.white, 0.07)!, next.color]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: beaten ? const Color(0xFFFFD54A) : Sea.border, width: 4),
      ),
      child: !met
          ? Stack(children: [
              Positioned(right: 4, top: 0, bottom: 0, child: Center(child: picture)),
              Positioned(left: 18, top: 0, bottom: 0, child: Row(children: [const GameIcon('lock', size: 44), const SizedBox(width: 16), tags])),
            ])
          : Stack(children: [
              Positioned(right: 6, top: 8, child: picture),
              Positioned(
                left: 12,
                top: 7,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 220,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(boss.name,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19, shadows: [Shadow(color: Color(0x77000000), offset: Offset(0, 2), blurRadius: 3)])),
                    ),
                  ),
                  const SizedBox(height: 4),
                  tags,
                ]),
              ),
              if (test)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Row(children: [
                    Expanded(child: RopeButton(label: 'Normal', height: 34, fontSize: 14, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _train(context, player, boss, world: w, test: true))),
                    const SizedBox(width: 10),
                    Expanded(child: RopeButton(label: 'Apex', icon: 'apex', height: 34, fontSize: 14, onTap: () => _train(context, player, boss, world: w, apex: true, test: true))),
                  ]),
                )
              else ...[
                Positioned(
                  left: 4,
                  bottom: 6,
                  width: 204,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final s in BossStar.values) Expanded(child: _Star(s, boss, won: player.hasBossStar(boss.id, s), card: true)),
                  ]),
                ),
                Positioned(
                  right: 14,
                  bottom: 10,
                  child: RopeButton(label: tr('S\'entraîner', 'Practice'), width: 116, height: 32, fontSize: 13, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _train(context, player, boss, world: w)),
                ),
              ],
            ]),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: LayoutBuilder(
        builder: (context, box) => FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: max(box.maxWidth, _width),
            child: Stack(clipBehavior: Clip.none, children: [
              card,
              if (!test && (beaten || apex))
                Positioned(
                  right: -7,
                  top: -11,
                  child: Row(children: [
                    if (beaten) const GameIcon('coche_verte', size: 34),
                    if (apex) const GameIcon('coche_rouge', size: 34),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

Future<void> _train(BuildContext context, Player player, Species boss, {required int world, bool apex = false, bool test = false}) async {
  Feel.play(Sfx.clic);
  await Sprites.focus(world);
  if (!context.mounted) return;
  Feel.ambience(Ambience.fond, world: world);
  final stats = player.trialDive(world, apex: apex);
  // En essai, l'explication du combat revient à chaque fois : c'est elle aussi qu'on vérifie.
  if (test) {
    stats.cards
      ..bossTutosSeen = {}
      ..bossTutorial = true
      ..harpoonTutorial = true;
  }
  final out = await Navigator.of(context).push(MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(player: player, stats: stats, boss: boss)));
  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
  final r = out?.boss;
  if (r != null && context.mounted) await showBossResult(context, player, r);
}

/// Le combat qui vient de finir : les étoiles, le temps et les erreurs. [won] : les étoiles nouvelles
/// (vide : un entraînement, rien n'est gagné).
Future<void> showBossResult(BuildContext context, Player player, BossResult r, {List<BossStar> won = const []}) {
  final boss = speciesById(r.id);
  final training = won.isEmpty;
  final pearls = won.fold(0, (n, s) => n + s.pearls);
  if (!training) Feel.play(Sfx.carteRare);
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(boss.name, textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          FishIcon(species: boss, size: 130),
          const SizedBox(height: 8),
          BossStarsRow(player: player, result: r, won: won),
          const SizedBox(height: 10),
          if (r.won)
            Text(
                switch (r.errors) {
                  0 => tr('${r.seconds.ceil()} secondes, sans erreur', '${r.seconds.ceil()} seconds, no mistake'),
                  1 => tr('${r.seconds.ceil()} secondes, 1 erreur', '${r.seconds.ceil()} seconds, 1 mistake'),
                  _ => tr('${r.seconds.ceil()} secondes, ${r.errors} erreurs', '${r.seconds.ceil()} seconds, ${r.errors} mistakes'),
                },
                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15))
          else
            Text(tr('Il s\'est échappé…', 'It got away…'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
          if (pearls > 0) ...[
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const GameIcon('pearl', size: 30),
              const SizedBox(width: 6),
              Text('+$pearls', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 24)),
            ]),
          ],
          const SizedBox(height: 14),
          RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
        ]),
      ),
    ),
  );
}
