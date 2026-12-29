import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/daily.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/player.dart';
import 'aquarium.dart';
import 'fx.dart' show SizeCompare, drawPendingCards;
import 'mastery_sheet.dart';
import 'road.dart' show showChestOpening;
import 'boss_book.dart';
import 'coach.dart';
import 'firsts.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

/// Le bestiaire et la fiche d'un poisson : deux pages plein écran, avec la flèche de retour en haut à gauche.

/// Le bestiaire : les régions d'un monde les unes sous les autres, un monde par page.
/// [bossTour] : le doigt montre la carte des boss (tuto d'après le crabe géant).
Future<void> showBestiarySheet(BuildContext context, Player player, {bool bossTour = false}) =>
    _open(context, _BestiaryPage(player: player, bossTour: bossTour));

/// Fiche d'une espèce déjà attrapée : ses étoiles, ses variantes, sa taille, et le bouton « Rechercher ».
Future<void> showSpeciesSheet(BuildContext context, Player player, Species s) => _open(context, _SpeciesPages(player: player, first: s));

// La page glisse depuis la droite, comme le port, à l'aller comme au retour.
Future<void> _open(BuildContext context, Widget page) => Navigator.of(context).push<void>(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => Material(color: const Color(0xFF072A47), child: page),
      transitionsBuilder: (_, a, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ));

const _sea = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF8FD3EC), Color(0xFF3B93BD), Color(0xFF1B6C98)],
  stops: [0, 0.5, 1],
);

const _shadow = [Shadow(color: Color(0x99052338), offset: Offset(0, 2), blurRadius: 3)];

/// Titres et chiffres : la police des titres du jeu, jamais la police de base.
TextStyle _serif(double size, [Color color = Colors.white]) =>
    TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, fontSize: size, color: color, shadows: color == Sea.ink ? null : _shadow);

/// « 7 / 8 » sur fond clair, sans ombre : orange, et vert quand il ne manque rien.
Widget _count(int got, int total, double size) => Text('$got / $total',
    style: _serif(size, got >= total ? const Color(0xFF12823F) : const Color(0xFFD1441F)).copyWith(shadows: const []));

/// Espèces d'une région, les boss à la fin. Les grands fonds restent cachés tant qu'ils sont fermés, sauf ce qu'on y a
/// déjà attrapé (chez un ami, par exemple) : sinon la pastille de l'accueil n'aurait rien à montrer.
List<Species> _speciesIn(Player player, Zone z) {
  final list = allSpecies.where((s) => s.world == z.world && Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world) == z).toList()
    ..sort((a, b) => a.boss != b.boss ? (a.boss ? 1 : -1) : a.minDepth.compareTo(b.minDepth));
  return [
    for (final s in list)
      if (s.minDepth < abyssDepth || player.abyssUnlockedOf(z.world) || player.bestiary.containsKey(s.id)) s
  ];
}

List<Zone> _zonesOf(Player player, int world) =>
    [for (final z in Zone.of(world)) if (z.top < abyssDepth || player.abyssUnlockedOf(world) || _speciesIn(player, z).isNotEmpty) z];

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
  const _BestiaryPage({required this.player, required this.bossTour});
  final Player player;
  final bool bossTour;

  @override
  State<_BestiaryPage> createState() => _BestiaryPageState();
}

class _BestiaryPageState extends State<_BestiaryPage> {
  Player get player => widget.player;

  late final List<int> _worlds = [
    for (var w = 0; w < Player.playableWorlds; w++)
      if (w == 0 || player.ascensions >= Player.worldAscensions[w] || player.bestiary.keys.any((id) => speciesById(id).world == w)) w,
  ];
  // On s'ouvre sur le monde où le joueur se trouve ; la carte des boss reprend celui qu'on regarde.
  late int _world = _worlds.contains(player.world) ? player.world : 0;
  late final PageController _pages = PageController(initialPage: _worlds.indexOf(_world));
  final _spot = _Spot();
  final _mapKey = GlobalKey();
  late bool _tour = widget.bossTour;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Il y a quelque chose à voir ou à ramasser dans ce monde : une espèce à révéler ou un coffre de région.
  bool _hasNews(int w) =>
      player.bestiary.entries.any((e) => !e.value.claimed && speciesById(e.key).world == w) ||
      _zonesOf(player, w).any(player.zoneCollectionClaimable);

  Widget _tabs() {
    if (_worlds.length < 2) return const SizedBox.shrink();
    final names = [tr('La mer', 'The Sea'), tr('Préhistoire', 'Prehistory'), tr('Volcan', 'Volcano'), tr('Astral', 'Astral')];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Row(children: [
        for (final w in _worlds)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Feel.select();
                _pages.animateToPage(_worlds.indexOf(w), duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
              },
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
                if (_hasNews(w)) const Positioned(right: 1, top: -3, child: _redDot),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _tool(String icon, String label, VoidCallback onTap, {Key? key}) => Semantics(
        key: key,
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

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: _content()),
        if (_tour)
          Positioned.fill(
            child: CoachMark(
              target: _mapKey,
              title: tr('La carte des boss', 'The boss map'),
              text: tr('Touche le globe : ton crabe y est, et les suivants aussi.', 'Tap the globe: your crab is there, and so are the next ones.'),
            ),
          ),
      ]);

  Widget _content() => DecoratedBox(
        decoration: const BoxDecoration(gradient: _sea),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: player,
            builder: (context, _) => Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                child: Row(children: [
                  const SizedBox(width: 92, child: Align(alignment: Alignment.centerLeft, child: BackArrow())),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Bestiaire', 'Bestiary'), style: _serif(27)))),
                  SizedBox(
                    width: 92,
                    child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      _tool('globe', tr('Carte des boss', 'Boss map'), () {
                        final tour = _tour;
                        if (tour) setState(() => _tour = false);
                        showBossBook(context, player, world: tour ? 0 : _world, tour: tour);
                      }, key: _mapKey),
                      _tool('aquarium', tr('Exemple d\'espèce et de variante', 'Species and variant example'), () => showAquarium(context, player)),
                    ]),
                  ),
                ]),
              ),
              _tabs(),
              // Glisser sur le côté change de monde : la page suit le doigt.
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (i) => setState(() => _world = _worlds[i]),
                  children: [for (final w in _worlds) _Regions(key: ValueKey(w), player: player, world: w, spot: _spot)],
                ),
              ),
              if (player.unclaimedSpecies > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: RopeButton(
                    label: tr('Tout découvrir (${player.unclaimedSpecies})', 'Reveal all (${player.unclaimedSpecies})'),
                    height: 38,
                    fontSize: 15,
                    onTap: () {
                      player.claimAllSpecies();
                      Feel.play(Sfx.pieces);
                      Feel.medium();
                    },
                  ),
                ),
            ]),
          ),
        ),
      );
}

const _tileH = 122.0, _headH = 32.0, _gap = 10.0, _sideW = 68.0;

/// La profondeur regardée, commune à tous les mondes : la région, et de combien on est descendu dedans.
class _Spot {
  int zone = 0;
  double delta = 0;
}

/// Les régions d'un monde les unes sous les autres, et à droite ce monde en petit pour sauter d'une région à l'autre.
class _Regions extends StatefulWidget {
  const _Regions({super.key, required this.player, required this.world, required this.spot});

  final Player player;
  final int world;
  final _Spot spot;

  @override
  State<_Regions> createState() => _RegionsState();
}

class _RegionsState extends State<_Regions> {
  ScrollController? _scroll;
  late int _current = widget.spot.zone;

  /// Où commence chaque région dans la liste.
  List<double> _offsets = const [];
  double _view = 0;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  /// La région qui commence avant [at].
  int _regionAt(double at) {
    var i = 0;
    while (i + 1 < _offsets.length && _offsets[i + 1] <= at) {
      i++;
    }
    return i;
  }

  /// Entoure à droite la région qu'on regarde.
  void _highlight() {
    if (!mounted || !(_scroll?.hasClients ?? false)) return;
    final i = _regionAt(_scroll!.offset + _view * 0.4);
    if (i != _current) setState(() => _current = i);
  }

  /// Le doigt a fait défiler : on retient la profondeur pour les autres mondes.
  void _follow() {
    final at = max(0.0, _scroll!.offset);
    final i = _regionAt(at + 1);
    widget.spot
      ..zone = i
      ..delta = max(0.0, at - _offsets[i]);
    _highlight();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final zones = _zonesOf(player, widget.world);
    final lists = [for (final z in zones) _speciesIn(player, z)];
    final heights = [for (final l in lists) _headH + ((l.length + 1) ~/ 2) * _tileH + _gap];
    // Sous la dernière région : le boss errant, à part et hors du compte, car presque personne ne l'a au début.
    const errantH = _headH + _tileH + _gap;
    var top = 0.0;
    _offsets = [
      for (final h in heights) (top += h) - h,
    ];
    _current = _current.clamp(0, zones.length - 1);
    final zone = zones[_current];
    final all = lists.expand((l) => l).toList();
    final got = all.where((s) => player.bestiary.containsKey(s.id)).length;

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(tr('$got espèces sur ${all.length}', '$got species of ${all.length}'), style: _serif(15)),
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                _view = box.maxHeight;
                if (_scroll == null) {
                  // Même profondeur que dans le monde d'avant, ou la plus proche s'il ne descend pas jusque-là.
                  final spot = widget.spot;
                  final i = min(spot.zone, zones.length - 1);
                  final at = _offsets[i] + (i == spot.zone ? min(spot.delta, heights[i] - 1) : 0);
                  final end = max(_offsets.last, _offsets.last + heights.last + errantH - box.maxHeight);
                  _scroll = ScrollController(initialScrollOffset: min(at, end), keepScrollOffset: false)..addListener(_follow);
                  WidgetsBinding.instance.addPostFrameCallback((_) => _highlight());
                }
                final tileW = (box.maxWidth / 2).floorToDouble();
                return ListView.builder(
                  controller: _scroll,
                  // La dernière région peut, elle aussi, monter jusqu'en haut.
                  padding: EdgeInsets.only(bottom: max(0.0, box.maxHeight - heights.last - errantH)),
                  itemCount: zones.length + 1,
                  itemExtentBuilder: (i, _) => i < heights.length ? heights[i] : (i == heights.length ? errantH : null),
                  itemBuilder: (context, i) {
                    if (i == zones.length) {
                      return Column(children: [
                        SizedBox(
                          height: _headH,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(tr('Boss errant', 'Wandering boss'), style: _serif(14, const Color(0xFFFFF3C9))),
                            ),
                          ),
                        ),
                        SizedBox(width: tileW, height: _tileH, child: _Tile(player: player, species: skeletonBoss)),
                      ]);
                    }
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
                // Le boss errant vient d'être pris : une pastille y mène, tout en bas.
                if (_fresh(player, skeletonBoss))
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Feel.select();
                      _scroll?.animateTo(_scroll!.position.maxScrollExtent, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
                    },
                    child: const SizedBox(
                      height: 40,
                      child: Stack(alignment: Alignment.center, children: [
                        FishIcon(species: skeletonBoss, size: 44, silhouette: true),
                        Positioned(right: 4, top: 0, child: _redDot),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
      Padding(padding: const EdgeInsets.only(bottom: 8), child: _chest(player, zone)),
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
            color: current ? Sea.cream : const Color(0xFFE4F5F8),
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
                _count(caught.length, list.length, 15),
                RepaintBoundary(
                  child: Wrap(children: [
                    for (final s in shown)
                      SizedBox(
                        width: 30,
                        height: 19,
                        child: Stack(alignment: Alignment.center, children: [
                          FishIcon(species: s, size: 30, silhouette: !has(s)),
                          if (!has(s)) Text('?', style: _serif(13).copyWith(shadows: const [])),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        if (list.any((s) => _fresh(player, s))) const Positioned(left: -3, top: -3, child: _redDot),
        // Un coffre à ouvrir se voit comme tel, avec sa pastille.
        if (player.zoneCollectionClaimable(z))
          const Positioned(
            right: -3,
            top: -4,
            child: Stack(clipBehavior: Clip.none, children: [GameIcon('chest', size: 24), Positioned(right: -3, top: -2, child: _redDot)]),
          ),
      ]),
    );
  }

  /// Le coffre de la région : toutes ses espèces (sans les boss) attrapées = écailles et un tirage de carte.
  /// Si un coffre attend dans une autre région du monde, c'est lui que le bouton propose, avec le nom de sa région :
  /// la pastille mène ainsi toujours jusqu'à quelque chose à toucher.
  Widget _chest(Player player, Zone shown) {
    final z = player.zoneCollectionClaimable(shown)
        ? shown
        : _zonesOf(player, shown.world).where(player.zoneCollectionClaimable).firstOrNull ?? shown;
    final list = Player.speciesOfZone(z);
    final got = list.where((s) => player.bestiary[s.id]?.claimed ?? false).length;
    final done = player.zoneCollections.contains(z.name);
    final ready = player.zoneCollectionClaimable(z);
    Future<void> tap() async {
      if (!player.zoneCollectionClaimable(z)) return;
      final scales = player.scales, picks = player.pendingCardPicks;
      player.claimZoneCollection(z);
      final card = player.pendingCardPicks > picks;
      await showChestOpening(context, tr('Coffre : ${z.label}', 'Chest: ${z.label}'), {'scale': player.scales - scales}, big: true, card: card);
      // La carte promise par le coffre se choisit tout de suite.
      if (card && mounted) await drawPendingCards(context, player, Random(), one: true);
    }

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: ready ? tap : null,
        child: Stack(clipBehavior: Clip.none, children: [Container(
          height: 36,
          padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
          decoration: BoxDecoration(
            color: ready ? Sea.coral : Sea.cream,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ready ? Colors.white : Sea.border, width: 2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const GameIcon('chest', size: 28),
            const SizedBox(width: 6),
            Text(
                done
                    ? tr('Ramassé', 'Collected')
                    : (ready ? (z == shown ? tr('Ouvrir', 'Open') : '${tr('Ouvrir', 'Open')} · ${z.label}') : '$got / ${list.length}'),
                style: _serif(15, ready ? Colors.white : Sea.ink).copyWith(shadows: const [])),
          ]),
        ), if (ready) const Positioned(right: -2, top: -4, child: _redDot)]),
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
  double _gained = 0;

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
                for (var i = 0; i < masteryStepsOf(s).length; i++) GameIcon(i < masteryStars(s, e.count) ? 'coop_etoile' : 'coop_etoile_vide', size: 17),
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

/// Les fiches des espèces du même monde déjà découvertes : glisser à gauche ou à droite passe à la voisine.
class _SpeciesPages extends StatefulWidget {
  const _SpeciesPages({required this.player, required this.first});

  final Player player;
  final Species first;

  @override
  State<_SpeciesPages> createState() => _SpeciesPagesState();
}

class _SpeciesPagesState extends State<_SpeciesPages> {
  late final List<Species> _list = () {
    final player = widget.player;
    final list = [
      for (final z in _zonesOf(player, widget.first.world))
        for (final s in _speciesIn(player, z))
          if (s.id == widget.first.id || player.bestiary[s.id]?.claimed == true) s,
      // Le boss errant vient après toutes les régions.
      if (widget.first.id == skeletonId || player.bestiary[skeletonId]?.claimed == true) skeletonBoss
    ];
    return list.any((s) => s.id == widget.first.id) ? list : [widget.first];
  }();
  late final PageController _pages = PageController(initialPage: _list.indexWhere((s) => s.id == widget.first.id));

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
        controller: _pages,
        itemCount: _list.length,
        itemBuilder: (context, i) => _SpeciesPage(key: ValueKey(_list[i].id), player: widget.player, species: _list[i]),
      );
}

/// La fiche : le poisson dans son eau, ses chiffres en dessous.
class _SpeciesPage extends StatefulWidget {
  const _SpeciesPage({super.key, required this.player, required this.species});

  final Player player;
  final Species species;

  @override
  State<_SpeciesPage> createState() => _SpeciesPageState();
}

class _SpeciesPageState extends State<_SpeciesPage> {
  Variant _variant = Variant.normal;
  Mutation _mutation = Mutation.aucune;

  Player get player => widget.player;
  Species get species => widget.species;

  @override
  Widget build(BuildContext context) {
    final s = species;
    final zone = Zone.at(s.boss ? s.minDepth - 1 : s.minDepth, s.world);
    return _Sea(
      color: zone.color,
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
              if (!s.boss)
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
    final stars = masteryStars(s, e.count);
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
        child: Stack(alignment: Alignment.center, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: FishIcon(species: s, size: 330, variant: _variant, mutation: _mutation),
            ),
          ),
          if (_variant != Variant.normal || _mutation != Mutation.aucune)
            Positioned(
              right: 12,
              bottom: 6,
              child: GestureDetector(
                onTap: () {
                  Feel.select();
                  setState(() {
                    _variant = Variant.normal;
                    _mutation = Mutation.aucune;
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Sea.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Sea.border, width: 2),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.refresh_rounded, size: 15, color: Sea.ink),
                    const SizedBox(width: 4),
                    Text(tr('Base', 'Base'), style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
            ),
        ]),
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
            for (var i = 0; i < masteryStepsOf(s).length; i++) GameIcon(i < stars ? 'coop_etoile' : 'coop_etoile_vide', size: 32),
          ]),
        ),
      ),
      const SizedBox(height: 40),
    ]);
  }

  Widget _panel(BestiaryEntry e) {
    final s = species;
    final mutations = Mutation.values.skip(1).where((m) => e.mutations.contains(m.name)).length;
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
          fact('coin', tr('Prix moyen', 'Average price'), shortNumber(max(1, (ownGold(s) * goldCurve(s)).round()))),
        ]),
        if (s.id != skeletonId) FirstLine(species: s),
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
                  child: GestureDetector(
                    onTap: !e.variants.contains(v.name)
                        ? null
                        : () {
                            Feel.select();
                            setState(() => _variant = _variant == v ? Variant.normal : v);
                          },
                    child: Column(children: [
                      Container(
                        height: 40,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _variant == v ? const Color(0xFFFFF3C9) : Sea.rowA,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _variant == v ? Sea.coral : (e.variants.contains(v.name) ? deepTint(v.color) : Sea.rowABorder),
                            width: _variant == v ? 3 : 2,
                          ),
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
              ),
          ]),
          const SizedBox(height: 10),
          Text(tr('Mutations : $mutations sur ${Mutation.values.length - 1}', 'Mutations: $mutations of ${Mutation.values.length - 1}'),
              style: _serif(14, Sea.title).copyWith(shadows: const [])),
          const SizedBox(height: 4),
          Row(children: [
            for (final m in Mutation.values.skip(1))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: !e.mutations.contains(m.name)
                        ? null
                        : () {
                            Feel.select();
                            setState(() => _mutation = _mutation == m ? Mutation.aucune : m);
                          },
                    child: Column(children: [
                      Container(
                        height: 40,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _mutation == m ? const Color(0xFFFFF3C9) : Sea.rowA,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _mutation == m ? Sea.coral : (e.mutations.contains(m.name) ? Sea.teal : Sea.rowABorder),
                            width: _mutation == m ? 3 : 2,
                          ),
                        ),
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: FishIcon(species: s, size: 56, mutation: m, grey: !e.mutations.contains(m.name))),
                      ),
                      // Le nom reste lisible même manquante : on sait quoi chercher.
                      FitText(m.label,
                          align: TextAlign.center,
                          style: TextStyle(color: e.mutations.contains(m.name) ? Sea.ink : Sea.inkSoft, fontSize: 11, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 10),
        // Le poisson debout le long de sa règle, et le pêcheur qui le regarde.
        SizeCompare(species: s, sizeCm: s.sizeCm, color: Sea.ink),
      ]),
    );
  }
}

/// L'eau d'une région derrière la fiche : sa couleur, des rais de lumière qui oscillent et des bulles qui montent.
class _Sea extends StatefulWidget {
  const _Sea({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<_Sea> createState() => _SeaState();
}

class _SeaState extends State<_Sea> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(widget.color, Colors.white, 0.25)!, Color.lerp(widget.color, Colors.black, 0.25)!],
          ),
        ),
        child: Stack(children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _SeaPainter(_anim)))),
          Positioned.fill(child: widget.child),
        ]),
      );
}

class _SeaPainter extends CustomPainter {
  _SeaPainter(this.anim) : super(repaint: anim);
  final Animation<double> anim;

  @override
  void paint(Canvas canvas, Size size) {
    final t = anim.value, w = size.width, h = size.height;
    final ray = Paint()
      ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)])
          .createShader(Rect.fromLTWH(0, 0, w, h * 0.7));
    for (var i = 0; i < 3; i++) {
      final x = w * (0.2 + 0.3 * i) + sin(2 * pi * t + i * 2.1) * 18;
      canvas.drawPath(
          Path()
            ..moveTo(x - 14, 0)
            ..lineTo(x + 14, 0)
            ..lineTo(x - 30, h * 0.7)
            ..lineTo(x - 100, h * 0.7)
            ..close(),
          ray);
    }
    final bubble = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x55FFFFFF);
    for (var i = 0; i < 12; i++) {
      // Chaque bulle fait un nombre entier de montées par boucle : pas de saut quand elle recommence.
      final up = (t * (1 + i % 3) + i * 0.618) % 1;
      final x = w * ((i * 0.381 + 0.07) % 1) + sin(2 * pi * (up * 2 + i * 0.3)) * 7;
      canvas.drawCircle(Offset(x, h * (1.04 - up * 1.1)), 2.5 + (i % 4) * 1.6, bubble);
    }
  }

  @override
  bool shouldRepaint(_SeaPainter old) => false;
}
