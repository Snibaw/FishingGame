import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/daily.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import '../game/feel.dart';
import '../game/fish_painter.dart';
import '../lang.dart';
import '../state/player.dart';
import 'aquarium.dart';
import 'mastery_sheet.dart';
import 'sheets.dart' show FishIcon, showRegionMap;
import 'theme.dart';

/// Le bestiaire et la fiche d'un poisson : deux pages plein écran, avec la flèche de retour en haut à gauche.

/// Le bestiaire s'ouvre sur toute la mer (une bande par région) ; toucher une région y descend.
Future<void> showBestiarySheet(BuildContext context, Player player) => _open(context, _BestiaryPage(player: player));

/// Fiche d'une espèce déjà attrapée : ses étoiles, ses variantes, sa taille, et le bouton « Rechercher ».
Future<void> showSpeciesSheet(BuildContext context, Player player, Species s) => _open(context, _SpeciesPage(player: player, species: s));

Future<void> _open(BuildContext context, Widget page) => Navigator.of(context).push<void>(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => Material(color: const Color(0xFF072A47), child: page),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));

const _sea = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF8FD3EC), Color(0xFF3B93BD), Color(0xFF13557F), Color(0xFF072A47)],
  stops: [0, 0.4, 0.75, 1],
);

const _shadow = [Shadow(color: Color(0x99052338), offset: Offset(0, 2), blurRadius: 3)];

/// Titres et chiffres : la police des titres du jeu, jamais la police de base.
TextStyle _serif(double size, [Color color = Colors.white]) =>
    TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, fontSize: size, color: color, shadows: color == Sea.ink ? null : _shadow);

/// « 7 / 8 » : doré quand il ne manque rien.
Widget _count(int got, int total, double size, {Color color = Colors.white}) =>
    Text('$got / $total', style: _serif(size, got >= total && color == Colors.white ? Sea.gold : color));

/// Espèces d'une région, les boss à la fin. Les grands fonds restent cachés tant qu'ils sont fermés.
List<Species> _speciesIn(Player player, Zone z) {
  final list = allSpecies.where((s) => s.world == z.world && Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world) == z).toList()
    ..sort((a, b) => a.boss != b.boss ? (a.boss ? 1 : -1) : a.minDepth.compareTo(b.minDepth));
  // Le boss errant n'a pas de région : il est rangé avec la première.
  if (z == Zone.lagon) list.add(skeletonBoss);
  return [
    for (final s in list)
      if (s.minDepth < abyssDepth || player.abyssUnlockedOf(z.world)) s
  ];
}

List<Zone> _zonesOf(Player player, int world) =>
    [for (final z in Zone.of(world)) if (z.top < abyssDepth || player.abyssUnlockedOf(world)) z];

/// Le nom d'une région n'est connu qu'une fois qu'on l'a atteinte.
bool _reached(Player player, Zone z) => player.reachOf(z.world) >= z.top;

String _zoneName(Player player, Zone z) => _reached(player, z) ? z.label : tr('Zone inconnue', 'Unknown area');

bool _fresh(Player player, Species s) => player.bestiary[s.id]?.claimed == false;

/// Pastille rouge : une nouvelle espèce attend qu'on la touche.
const _redDot = SizedBox.square(
  dimension: 13,
  child: DecoratedBox(
    decoration: BoxDecoration(
      color: Color(0xFFE53935),
      shape: BoxShape.circle,
      border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 2)),
    ),
  ),
);

class _BestiaryPage extends StatefulWidget {
  const _BestiaryPage({required this.player});
  final Player player;

  @override
  State<_BestiaryPage> createState() => _BestiaryPageState();
}

class _BestiaryPageState extends State<_BestiaryPage> {
  Player get player => widget.player;

  late final List<int> _worlds = [
    for (var w = 0; w < Player.playableWorlds; w++)
      if (w == 0 || player.ascensions >= Player.worldAscensions[w] || player.bestiary.keys.any((id) => speciesById(id).world == w)) w,
  ];
  late int _world = _worlds.contains(player.world) ? player.world : 0;

  /// Région ouverte ; null : la vue d'ensemble.
  int? _region;
  double _overviewAt = 0;

  void _setWorld(int w) {
    if (w == _world) return;
    Feel.select();
    setState(() {
      _world = w;
      _overviewAt = 0;
      if (_region != null) _region = 0;
    });
  }

  /// Glisser vers la droite ou la gauche change de monde.
  void _swipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 250) return;
    final i = _worlds.indexOf(_world) + (v < 0 ? 1 : -1);
    if (i >= 0 && i < _worlds.length) _setWorld(_worlds[i]);
  }

  bool _hasFresh(int w) => player.bestiary.entries.any((e) {
        if (e.value.claimed) return false;
        final s = speciesById(e.key);
        return s.world == w && (s.minDepth < abyssDepth || player.abyssUnlockedOf(w));
      });

  Widget _tabs() {
    if (_worlds.length < 2) return const SizedBox.shrink();
    final names = [tr('La mer', 'The Sea'), tr('Préhistoire', 'Prehistory'), tr('Volcan', 'Volcano'), tr('Astral', 'Astral')];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(children: [
        for (final w in _worlds)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _setWorld(w),
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                  decoration: BoxDecoration(
                    color: w == _world ? Sea.teal : Sea.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Sea.border, width: 2),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(names[w],
                        style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, fontSize: 13, color: w == _world ? Colors.white : Sea.title)),
                  ),
                ),
                if (_hasFresh(w)) const Positioned(right: 1, top: -3, child: _redDot),
              ]),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // Depuis une région, le retour du téléphone ramène à la vue d'ensemble, pas à l'accueil.
        canPop: _region == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) setState(() => _region = null);
        },
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: _sea),
          child: SafeArea(
            child: GestureDetector(
              onHorizontalDragEnd: _swipe,
              child: ListenableBuilder(
                listenable: player,
                builder: (context, _) => _region == null
                    ? _Overview(
                        key: ValueKey(_world),
                        player: player,
                        world: _world,
                        tabs: _tabs(),
                        offset: _overviewAt,
                        onScroll: (o) => _overviewAt = o,
                        onOpen: (i) {
                          Feel.play(Sfx.clic);
                          setState(() => _region = i);
                        },
                      )
                    : _Regions(
                        key: ValueKey(_world),
                        player: player,
                        world: _world,
                        tabs: _tabs(),
                        initial: _region!,
                        onBack: () => setState(() => _region = null),
                      ),
              ),
            ),
          ),
        ),
      );
}

/// Toute la mer : une bande par région avec ses poissons en petit, ses étoiles et ses variétés.
class _Overview extends StatefulWidget {
  const _Overview(
      {super.key, required this.player, required this.world, required this.tabs, required this.offset, required this.onScroll, required this.onOpen});

  final Player player;
  final int world;
  final Widget tabs;
  final double offset;
  final ValueChanged<double> onScroll;
  final ValueChanged<int> onOpen;

  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  late final ScrollController _scroll = ScrollController(initialScrollOffset: widget.offset)
    ..addListener(() => widget.onScroll(_scroll.offset));

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final zones = _zonesOf(player, widget.world);
    Widget tool(String icon, String label, VoidCallback onTap) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Feel.play(Sfx.clic);
              onTap();
            },
            child: Container(
              width: 40,
              height: 40,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.border, width: 2)),
              alignment: Alignment.center,
              child: GameIcon(icon, size: 28),
            ),
          ),
        );
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
        child: Row(children: [
          const SizedBox(width: 92, child: Align(alignment: Alignment.centerLeft, child: BackArrow())),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Bestiaire', 'Bestiary'), style: _serif(27)))),
          SizedBox(
            width: 92,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              tool('globe', tr('Carte des régions', 'Map of the regions'), () => showRegionMap(context, player)),
              tool('aquarium', tr('Exemple d\'espèce et de variante', 'Species and variant example'), () => showAquarium(context, player)),
            ]),
          ),
        ]),
      ),
      widget.tabs,
      Expanded(
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          itemCount: zones.length,
          itemBuilder: (context, i) => _card(player, zones[i], i),
        ),
      ),
      if (player.unclaimedSpecies > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: RopeButton(
            label: tr('Tout découvrir (${player.unclaimedSpecies})', 'Reveal all (${player.unclaimedSpecies})'),
            height: 50,
            fontSize: 18,
            onTap: () {
              player.claimAllSpecies();
              Feel.play(Sfx.pieces);
              Feel.medium();
            },
          ),
        ),
    ]);
  }

  Widget _card(Player player, Zone z, int i) {
    final list = _speciesIn(player, z);
    var got = 0, stars = 0, variants = 0, varied = 0;
    for (final s in list) {
      final e = player.bestiary[s.id];
      if (s.hasVariants) varied++;
      if (e == null) continue;
      got++;
      stars += masteryStars(e.count);
      variants += Variant.values.skip(1).where((v) => e.variants.contains(v.name)).length;
    }
    Widget gauge(String icon, int value, int max, Color color) => Expanded(
          child: Row(children: [
            GameIcon(icon, size: 21),
            const SizedBox(width: 6),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                    value: max == 0 ? 0 : value / max, minHeight: 9, color: color, backgroundColor: const Color(0x33FFFFFF)),
              ),
            ),
          ]),
        );
    return GestureDetector(
      onTap: () => widget.onOpen(i),
      child: RepaintBoundary(
        child: Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: const Color(0x55052338),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x998FDCD3), width: 2),
          ),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(_zoneName(player, z), style: _serif(16))),
                ),
              ),
              if (list.any((s) => _fresh(player, s))) const Padding(padding: EdgeInsets.only(right: 8), child: _redDot),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text('${z.top.round()} m', style: _serif(12, const Color(0xFFCDEFF7))),
              ),
              _count(got, list.length, 16),
            ]),
            const SizedBox(height: 4),
            LayoutBuilder(builder: (context, box) {
              final w = (box.maxWidth / 4).floorToDouble();
              return Wrap(children: [
                for (final s in list)
                  SizedBox(
                    width: w,
                    height: 44,
                    child: Stack(alignment: Alignment.center, children: [
                      FishIcon(species: s, size: min(w, 70.0), silhouette: !player.bestiary.containsKey(s.id) || _fresh(player, s)),
                      if (!player.bestiary.containsKey(s.id)) Text('?', style: _serif(22)),
                    ]),
                  ),
              ]);
            }),
            const SizedBox(height: 4),
            Row(children: [
              gauge('coop_etoile', stars, list.length * masterySteps.length, Sea.gold),
              const SizedBox(width: 18),
              gauge('variante', variants, varied * (Variant.values.length - 1), const Color(0xFFFF6BD6)),
            ]),
          ]),
        ),
      ),
    );
  }
}

const _tileH = 122.0, _headH = 32.0, _gap = 10.0, _sideW = 68.0;

/// Les régions d'un monde les unes sous les autres, et à droite la mer en petit pour sauter d'une région à l'autre.
class _Regions extends StatefulWidget {
  const _Regions({super.key, required this.player, required this.world, required this.tabs, required this.initial, required this.onBack});

  final Player player;
  final int world, initial;
  final Widget tabs;
  final VoidCallback onBack;

  @override
  State<_Regions> createState() => _RegionsState();
}

class _RegionsState extends State<_Regions> {
  ScrollController? _scroll;
  late int _current = widget.initial;

  /// Où commence chaque région dans la liste.
  List<double> _offsets = const [];
  double _view = 0;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _follow() {
    final at = _scroll!.offset + _view * 0.4;
    var i = 0;
    while (i + 1 < _offsets.length && _offsets[i + 1] <= at) {
      i++;
    }
    if (i != _current) setState(() => _current = i);
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final zones = _zonesOf(player, widget.world);
    final lists = [for (final z in zones) _speciesIn(player, z)];
    final heights = [for (final l in lists) _headH + ((l.length + 1) ~/ 2) * _tileH + _gap];
    var top = 0.0;
    _offsets = [
      for (final h in heights) (top += h) - h,
    ];
    _current = _current.clamp(0, zones.length - 1);
    final zone = zones[_current];
    final all = lists.expand((l) => l);
    final back = [
      tr('Toute la mer', 'Whole sea'),
      tr('Toute la préhistoire', 'All prehistory'),
      tr('Tout le volcan', 'Whole volcano'),
      tr('Tout l\'astral', 'All astral'),
    ][widget.world];

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
        child: Row(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              Feel.play(Sfx.clic);
              widget.onBack();
            },
            child: Container(
              height: 46,
              constraints: const BoxConstraints(maxWidth: 175),
              padding: const EdgeInsets.only(left: 5, right: 12),
              decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(23), border: Border.all(color: Sea.teal, width: 3)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const GameIcon('retour', size: 32),
                const SizedBox(width: 6),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(back, style: _serif(13.5, Sea.title).copyWith(shadows: const [])))),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_zoneName(player, zone), style: _serif(23)))),
        ]),
      ),
      widget.tabs,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          tr('${all.where((s) => player.bestiary.containsKey(s.id)).length} espèces sur ${all.length}',
              '${all.where((s) => player.bestiary.containsKey(s.id)).length} species of ${all.length}'),
          style: _serif(14),
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                _view = box.maxHeight;
                _scroll ??= ScrollController(initialScrollOffset: _offsets[_current])..addListener(_follow);
                final tileW = (box.maxWidth / 2).floorToDouble();
                return ListView.builder(
                  controller: _scroll,
                  // La dernière région peut, elle aussi, monter jusqu'en haut.
                  padding: EdgeInsets.only(bottom: max(0.0, box.maxHeight - heights.last)),
                  itemCount: zones.length,
                  itemExtentBuilder: (i, _) => i < heights.length ? heights[i] : null,
                  itemBuilder: (context, i) {
                    final z = zones[i];
                    return Column(children: [
                      SizedBox(
                        height: _headH,
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('${_zoneName(player, z)} · ${z.top.round()} m', style: _serif(14, const Color(0xFFFFF3C9))),
                          ),
                        ),
                      ),
                      Wrap(children: [
                        for (final s in lists[i]) SizedBox(width: tileW, height: _tileH, child: _Tile(player: player, species: s)),
                      ]),
                    ]);
                  },
                );
              }),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: _sideW,
              child: Column(children: [
                for (var i = 0; i < zones.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Feel.select();
                        _scroll?.animateTo(_offsets[i], duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
                      },
                      child: _mini(player, zones[i], lists[i], i == _current),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      _chest(context, player, zone),
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(10, 2, 10, 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFF052338), borderRadius: BorderRadius.circular(12)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(children: [
            for (final r in Rarity.values)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: r.color, shape: BoxShape.circle)),
                  const SizedBox(width: 3),
                  Text(r.label, style: _serif(11)),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }

  /// Une région en petit : sa profondeur, ce qu'on a, et quelques poissons dont les ombres de ceux qui manquent.
  Widget _mini(Player player, Zone z, List<Species> list, bool current) {
    bool has(Species s) => player.bestiary.containsKey(s.id) && !_fresh(player, s);
    final missing = [for (final s in list) if (!has(s)) s];
    final caught = [for (final s in list) if (has(s)) s];
    // Quatre poissons au plus, en gardant de la place pour deux ombres s'il en manque.
    final shownMissing = missing.take(max(2, 4 - caught.length)).toList();
    final shown = [...caught.take(4 - shownMissing.length), ...shownMissing];
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: _sideW,
          constraints: const BoxConstraints(maxHeight: 96),
          decoration: BoxDecoration(
            color: current ? Sea.cream : const Color(0xC9D8F1F6),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: current ? Sea.coral : Sea.border, width: current ? 3 : 2),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 60,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${z.top.round()} m', style: _serif(12.5, Sea.ink)),
                _count(caught.length, list.length, 11.5, color: Sea.title),
                if (_reached(player, z))
                  RepaintBoundary(
                    child: Wrap(children: [
                      for (final s in shown) FishIcon(species: s, size: 30, silhouette: !has(s)),
                    ]),
                  )
                else
                  const GameIcon('lock', size: 28),
              ]),
            ),
          ),
        ),
        if (list.any((s) => _fresh(player, s))) const Positioned(left: -3, top: -3, child: _redDot),
      ]),
    );
  }

  /// Le coffre de la région : toutes ses espèces (sans les boss) attrapées = écailles et un tirage de carte.
  Widget _chest(BuildContext context, Player player, Zone z) {
    final list = Player.speciesOfZone(z);
    final got = list.where((s) => player.bestiary[s.id]?.claimed ?? false).length;
    final done = player.zoneCollections.contains(z.name);
    final ready = player.zoneCollectionClaimable(z);
    final scales = Player.zoneCollectionScales(z);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
      child: RopeButton(
        label: done
            ? tr('Coffre ramassé', 'Chest collected')
            : ready
                ? tr('Ouvrir le coffre · $scales écailles', 'Open the chest · $scales scales')
                : tr('Coffre de la région · $got / ${list.length}', 'Area chest · $got / ${list.length}'),
        icon: 'chest',
        height: 52,
        fontSize: 17,
        serif: true,
        width: double.infinity,
        color: done ? Sea.teal : Sea.coral,
        shadow: done ? Sea.tealShadow : Sea.coralShadow,
        onTap: () {
          if (ready) {
            Feel.play(Sfx.coffre);
            Feel.medium();
            player.claimZoneCollection(z);
            return;
          }
          Feel.play(Sfx.clic);
          showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              content: Text(
                done
                    ? tr('Tu as déjà ramassé ce coffre.', 'You have already collected this chest.')
                    : tr('Attrape tous les poissons de la région (sans les boss) pour l\'ouvrir : $scales écailles et une carte.',
                        'Catch every fish of the area (bosses aside) to open it: $scales scales and a card.'),
                textAlign: TextAlign.center,
                style: _serif(16, Sea.ink),
              ),
              actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
            ),
          );
        },
      ),
    );
  }
}

/// Un poisson d'une région : halo de sa rareté, étoiles et variétés. Une espèce tout juste découverte reste en ombre :
/// la toucher la révèle et rapporte de l'or.
class _Tile extends StatefulWidget {
  const _Tile({required this.player, required this.species});

  final Player player;
  final Species species;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  int _gained = 0;

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _claim() {
    final g = widget.player.claimSpecies(widget.species.id);
    if (g == 0) return;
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
    final shown = known && !fresh;
    final c = s.rarity.color;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: fresh ? _claim : (known ? () => showSpeciesSheet(context, widget.player, s) : null),
      child: RepaintBoundary(
        child: Stack(alignment: Alignment.topCenter, children: [
          if (shown)
            Positioned(
              left: 4,
              right: 4,
              top: 0,
              height: 88,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.square(
                  dimension: 90,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(colors: [c, c, c.withValues(alpha: 0.7), c.withValues(alpha: 0)], stops: const [0, 0.25, 0.62, 1]),
                    ),
                  ),
                ),
              ),
            ),
          Column(children: [
            SizedBox(
              height: 82,
              child: Stack(alignment: Alignment.center, children: [
                FittedBox(fit: BoxFit.scaleDown, child: FishIcon(species: s, size: 128, silhouette: !shown)),
                if (!known) Text('?', style: _serif(34)),
                if (fresh)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white, width: 2)),
                    child: Text(tr('Nouveau !', 'New!'), style: _serif(14)),
                  ),
              ]),
            ),
            if (shown) ...[
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < masterySteps.length; i++) GameIcon(i < masteryStars(e.count) ? 'coop_etoile' : 'coop_etoile_vide', size: 17),
              ]),
              if (s.hasVariants) ...[
                const SizedBox(height: 3),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (final v in Variant.values.skip(1))
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: e.variants.contains(v.name) ? v.color : const Color(0x66052338),
                        border: Border.all(color: e.variants.contains(v.name) ? Colors.white : const Color(0x66FFFFFF), width: 2),
                      ),
                    ),
                ]),
              ],
            ],
          ]),
          if (widget.player.wanted == s.id) const Positioned(left: 4, top: 0, child: GameIcon('wanted', size: 24)),
          Positioned(
            left: 0,
            right: 0,
            top: 20,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _anim,
                builder: (context, _) {
                  final t = _anim.value;
                  if (t == 0 || t == 1) return const SizedBox.shrink();
                  return Transform.translate(
                    offset: Offset(0, -t * 30),
                    child: Opacity(
                      opacity: 1 - t,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const GameIcon('coin', size: 26),
                        Text(' +${shortNumber(_gained)}', style: _serif(24, Sea.gold)),
                      ]),
                    ),
                  );
                },
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// La fiche : le poisson dans son eau, ses chiffres en dessous.
class _SpeciesPage extends StatelessWidget {
  const _SpeciesPage({required this.player, required this.species});

  final Player player;
  final Species species;

  @override
  Widget build(BuildContext context) {
    final s = species;
    final zone = Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world);
    final top = Color.lerp(zone.color, const Color(0xFF8FD3EC), 0.8)!;
    final bottom = Color.lerp(zone.color, const Color(0xFF3B93BD), 0.6)!;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom])),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: player,
          builder: (context, _) {
            final e = player.bestiary[s.id]!;
            final wanted = player.wanted == s.id;
            return Column(children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        _water(context, e),
                        _panel(e),
                      ]),
                    ),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                color: Sea.cream,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                child: RopeButton(
                  label: wanted ? tr('Recherché · ×1,5', 'Wanted · ×1.5') : tr('Rechercher ce poisson', 'Set as wanted'),
                  icon: 'wanted',
                  color: wanted ? Sea.teal : Sea.coral,
                  shadow: wanted ? Sea.tealShadow : Sea.coralShadow,
                  width: double.infinity,
                  height: 54,
                  fontSize: 18,
                  onTap: () {
                    Feel.select();
                    player.toggleWanted(s.id);
                  },
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _water(BuildContext context, BestiaryEntry e) {
    final s = species;
    final stars = masteryStars(e.count);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const BackArrow(),
          Expanded(
            child: Column(children: [
              SizedBox(height: 42, child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.name, style: _serif(27)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                decoration: BoxDecoration(
                  color: deepTint(s.rarity.color),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(s.boss ? tr('Boss ${s.rarity.label.toLowerCase()}', '${s.rarity.label} boss') : s.rarity.label, style: _serif(13)),
              ),
            ]),
          ),
          const SizedBox(width: BackArrow.size),
        ]),
      ),
      SizedBox(
        height: 190,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: FittedBox(fit: BoxFit.scaleDown, child: FishIcon(species: s, size: 330)),
        ),
      ),
      // Les étoiles s'expliquent d'un toucher.
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Feel.select();
          showMasterySheet(context, s, e.count);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < masterySteps.length; i++) GameIcon(i < stars ? 'coop_etoile' : 'coop_etoile_vide', size: 32),
          ]),
        ),
      ),
      Image.asset('assets/sprites/seabed.webp', width: double.infinity, height: 46, fit: BoxFit.cover, alignment: Alignment.topCenter),
    ]);
  }

  Widget _panel(BestiaryEntry e) {
    final s = species;
    final zone = Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world);
    Widget fact(String icon, String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: Sea.row(0),
            child: Column(children: [
              GameIcon(icon, size: 30),
              FitText(label, align: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 12, fontWeight: FontWeight.w800)),
              FitText(value, align: TextAlign.center, style: _serif(17, Sea.ink)),
            ]),
          ),
        );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: const BoxDecoration(
        color: Sea.cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Sea.border, width: 3)),
      ),
      child: Column(children: [
        Row(children: [
          fact('rank_species', tr('Attrapés', 'Caught'), '${e.count}'),
          const SizedBox(width: 8),
          fact('rank_size', tr('Ton record', 'Your record'), '${e.bestSize.round()} cm'),
          const SizedBox(width: 8),
          fact('coin', tr('Prix moyen', 'Average price'), shortNumber(s.value)),
        ]),
        const SizedBox(height: 10),
        Text(
          s.id == skeletonId
              ? tr('Tous les mondes · 1000 m et plus', 'All worlds · 1000 m and more')
              : tr('${zone.label} · de ${s.minDepth.round()} à ${s.maxDepth.round()} m', '${zone.label} · ${s.minDepth.round()} to ${s.maxDepth.round()} m'),
          textAlign: TextAlign.center,
          style: _serif(14, Sea.title).copyWith(shadows: const []),
        ),
        if (s.id == skeletonId)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('Très rare : une plongée sur cent qui descend à plus de 1000 m, avec le bathyscaphe.',
                  'Very rare: one dive in a hundred that goes past 1000 m, with the bathyscaphe.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        if (s.hasVariants) ...[
          const SizedBox(height: 10),
          Row(children: [
            for (final v in Variant.values.skip(1))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(children: [
                    Container(
                      height: 40,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Sea.rowA,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: e.variants.contains(v.name) ? deepTint(v.color) : Sea.rowABorder, width: 2),
                      ),
                      // Variante manquante : ombre grise (le noir est réservé aux espèces jamais attrapées).
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: FishIcon(species: s, size: 56, variant: v, grey: !e.variants.contains(v.name))),
                    ),
                    FitText(e.variants.contains(v.name) ? v.label : '???',
                        align: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 11, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 10),
        _Compare(species: s),
      ]),
    );
  }
}

/// Le pêcheur et le poisson, à la même échelle.
class _Compare extends StatelessWidget {
  const _Compare({required this.species});
  final Species species;

  static const _humanCm = 175.0;

  static String _size(double cm) => cm >= 100
      ? '${(cm / 100).toStringAsFixed(cm < 1000 ? 2 : 1).dec} m'
      : '${cm.toStringAsFixed(cm < 20 ? 1 : 0).replaceAll('.0', '').dec} cm';

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cm = species.sizeCm.toDouble();
        final ratio = fishHeightRatio(species);
        // Un poisson dessiné debout (hippocampe) se mesure en hauteur.
        final upright = ratio > 1.2;
        var human = 92.0;
        var length = human * cm / _humanCm / (upright ? ratio : 1);
        // Un géant rapetisse tout le monde, le pêcheur compris.
        final k = min(1.0, min((box.maxWidth - 100) / length, 96 / (length * ratio)));
        human = max(14.0, human * k);
        length = max(8.0, length * k);
        Widget labelled(Widget child, String text) => Column(mainAxisSize: MainAxisSize.min, children: [
              child,
              Text(text, style: _serif(13, Sea.ink)),
            ]);
        return Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          labelled(Image.asset('assets/ui/icons/pecheur.webp', height: human, filterQuality: FilterQuality.medium), _size(_humanCm)),
          const SizedBox(width: 14),
          labelled(
            CustomPaint(size: Size(length, length * ratio), painter: _ScaledFish(species, length)),
            _size(cm),
          ),
        ]);
      });
}

class _ScaledFish extends CustomPainter {
  _ScaledFish(this.species, this.length);
  final Species species;
  final double length;

  @override
  void paint(Canvas canvas, Size size) => drawFish(canvas, species, size.center(Offset.zero), length: length, showMouth: false, wobble: 2);

  @override
  bool shouldRepaint(_ScaledFish old) => old.length != length || old.species != species;
}
