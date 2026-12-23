import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/coop.dart';
import '../game/feel.dart';
import '../game/scenery.dart';
import '../state/player.dart';
import 'portrait.dart' show gameText;
import 'theme.dart';

/// La carte des niveaux de coop : des îles à porte qui montent en diagonale. Le chemin est gris tant qu'il est fermé.
class CoopMap extends StatefulWidget {
  const CoopMap({super.key, required this.player, required this.top, required this.chosen, required this.gifts, this.onPick});
  final Player player;

  /// Le plus haut niveau ouvert, et celui qui est choisi.
  final int top, chosen;

  /// Les niveaux où quelqu'un du groupe a encore sa première victoire à gagner.
  final Set<int> gifts;

  /// Null : je ne suis pas le chef.
  final void Function(int level)? onPick;

  @override
  State<CoopMap> createState() => _CoopMapState();
}

class _CoopMapState extends State<CoopMap> {
  /// La place de chaque île, en part de la largeur : une montée en diagonale, puis l'autre.
  static const _lanes = [0.22, 0.41, 0.59, 0.78, 0.59, 0.41];
  // Sous l'île 1, la place du groupe posé en bas de l'écran.
  static const _step = 138.0, _foot = 160.0;
  static const _island = Size(124, 132);

  static const _bridge = 84.0;

  final _scroll = ScrollController();
  double _view = 0;

  /// La caméra monte jusqu'à l'île la plus haute atteinte.
  void _climb() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final to = (_foot + (widget.top - 1) * _step - _view * 0.5).clamp(0.0, _scroll.position.maxScrollExtent);
        unawaited(_scroll.animateTo(to, duration: const Duration(milliseconds: 1400), curve: Curves.easeInOutCubic));
      });

  @override
  void initState() {
    super.initState();
    _climb();
  }

  @override
  void didUpdateWidget(CoopMap old) {
    super.didUpdateWidget(old);
    if (old.top != widget.top) _climb();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          _view = box.maxHeight;
          final w = box.maxWidth, height = _foot * 2 + (coopLevels.length - 1) * _step + 20;
          Offset at(int i) => Offset(w * _lanes[i % _lanes.length], height - _foot - i * _step);
          final open = min(widget.top, coopLevels.length);
          return SingleChildScrollView(
            controller: _scroll,
            // Le niveau 1 est en bas.
            reverse: true,
            child: SizedBox(
              width: w,
              height: height,
              child: Stack(clipBehavior: Clip.none, children: [
                // De la porte d'une île à la suivante : une passerelle, retournée quand le chemin repart vers la gauche.
                for (var i = 0; i + 1 < coopLevels.length; i++)
                  Positioned(
                    left: (at(i).dx + at(i + 1).dx) / 2 - _bridge / 2,
                    top: (at(i).dy + at(i + 1).dy) / 2 - _bridge * 0.41 + 24,
                    width: _bridge,
                    child: _Greyed(
                      grey: i + 2 > open,
                      child: Transform.flip(flipX: at(i + 1).dx < at(i).dx, child: Image.asset('assets/sprites/coop/passerelle.webp', filterQuality: FilterQuality.medium)),
                    ),
                  ),
                for (var i = 0; i < coopLevels.length; i++)
                  Positioned(
                    left: at(i).dx - _island.width / 2,
                    top: at(i).dy - _island.height / 2,
                    width: _island.width,
                    height: _island.height,
                    child: _tile(coopLevels[i], coopLevels[i].number <= open),
                  ),
                if (widget.chosen >= 1 && widget.chosen <= coopLevels.length)
                  () {
                    final i = widget.chosen - 1, p = at(i), onLeft = p.dx < w / 2;
                    return Positioned(
                      left: onLeft ? p.dx + _island.width / 2 : 6,
                      right: onLeft ? 6 : w - p.dx + _island.width / 2,
                      top: max(0.0, p.dy - 50),
                      // Pas plus large qu'il ne faut, du côté de sa porte.
                      child: IgnorePointer(
                        child: Align(
                          alignment: onLeft ? Alignment.centerLeft : Alignment.centerRight,
                          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 184), child: _about(coopLevels[i])),
                        ),
                      ),
                    );
                  }(),
              ]),
            ),
          );
        },
      );

  Widget _tile(CoopLevel l, bool open) {
    final stars = widget.player.coop.starsOf(l.number), chosen = l.number == widget.chosen;
    return GestureDetector(
      onTap: open && widget.onPick != null
          ? () {
              Feel.light();
              widget.onPick!(l.number);
            }
          : null,
      child: Column(children: [
        // Porte fermée : le cadenas devant, pas d'étoiles au-dessus (la place reste, l'île ne bouge pas).
        Visibility(visible: open, maintainSize: true, maintainAnimation: true, maintainState: true, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < 3; k++)
            Padding(
              padding: EdgeInsets.only(bottom: k == 1 ? 4 : 0),
              child: GameIcon(k < stars ? 'coop_etoile' : 'coop_etoile_vide', size: 23),
            ),
        ])),
        Expanded(
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned.fill(child: CoopIsland(level: l.number, world: l.world, open: open, chosen: chosen)),
            Positioned(
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
                decoration: BoxDecoration(color: chosen ? Sea.coral : Sea.cream, borderRadius: BorderRadius.circular(10), border: Border.all(color: Sea.border, width: 2)),
                child: Text('${l.number}', style: TextStyle(color: chosen ? Colors.white : Sea.title, fontWeight: FontWeight.w900, fontSize: 15)),
              ),
            ),
            // Le cadenas posé sur la porte (elle est un peu à droite du milieu de l'île).
            if (!open) Transform.translate(offset: const Offset(5, 0), child: const GameIcon('coop_cadenas', size: 44)),
            if (open && widget.gifts.contains(l.number)) const Positioned(right: 6, top: 0, child: Icon(Icons.redeem_rounded, color: Sea.gold, size: 24, shadows: [Shadow(color: Color(0xCC000000), blurRadius: 4)])),
          ]),
        ),
      ]),
    );
  }

  /// Le nom et les trois défis du niveau choisi, à côté de sa porte.
  Widget _about(CoopLevel l) {
    final bits = widget.player.coop.starBits(l.number);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.border, width: 2.5)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(color: Sea.teal, padding: const EdgeInsets.fromLTRB(6, 4, 6, 4), child: Text(l.name, textAlign: TextAlign.center, style: gameText(13.5, Colors.white))),
        const SizedBox(height: 3),
        for (final (k, goal) in l.starTexts.indexed)
          Padding(
            padding: const EdgeInsets.fromLTRB(5, 1, 5, 1),
            child: Row(children: [
              GameIcon(bits & (1 << k) != 0 ? 'coop_etoile' : 'coop_etoile_vide', size: 15),
              const SizedBox(width: 3),
              Expanded(child: Text(goal, style: gameText(10.5, Sea.ink))),
            ]),
          ),
        const SizedBox(height: 4),
      ]),
    );
  }
}

/// En gris tant que le niveau est fermé.
class _Greyed extends StatelessWidget {
  const _Greyed({required this.grey, required this.child});
  final bool grey;
  final Widget child;

  static const _filter = ColorFilter.matrix([0.33, 0.33, 0.33, 0, 10, 0.33, 0.33, 0.33, 0, 14, 0.33, 0.33, 0.33, 0, 18, 0, 0, 0, 1, 0]);

  @override
  Widget build(BuildContext context) => grey ? ColorFiltered(colorFilter: _filter, child: child) : child;
}

/// Une île et sa porte : deux sortes par monde, et la porte du boss tous les cinq niveaux. La choisie grossit.
class CoopIsland extends StatelessWidget {
  const CoopIsland({super.key, required this.level, required this.world, required this.open, this.chosen = false});
  final int level, world;
  final bool open, chosen;

  static const _doors = [
    ['corail', 'epave'],
    ['os', 'ammonite'],
    ['lave', 'temple'],
    ['cristaux', 'etoiles'],
  ];

  @override
  Widget build(BuildContext context) {
    final door = level % 5 == 0 ? 'boss' : _doors[world.clamp(0, 3)][level % 2];
    return AnimatedScale(
      scale: chosen ? 1.14 : 1,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: _Greyed(grey: !open, child: Image.asset('assets/sprites/coop/porte_$door.webp', filterQuality: FilterQuality.medium)),
    );
  }
}

/// Le fond du mode coop : un aquarium, avec le sable du menu principal et un décor différent de chaque côté.
class CoopBackground extends StatelessWidget {
  const CoopBackground({super.key});

  /// Image, côté (true : à gauche), hauteur en part de l'écran, largeur.
  static const _decor = [
    ('1_banc', false, 0.13, 110.0),
    ('1_monts', true, 0.27, 150.0),
    ('1_arche', false, 0.46, 130.0),
    ('1_carcasse', true, 0.60, 140.0),
    ('2_arche', true, 0.79, 120.0),
    ('5_grotte', false, 0.77, 130.0),
  ];

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3FA9C9), Color(0xFF0B3F66)])),
          child: LayoutBuilder(
            builder: (context, box) => Stack(fit: StackFit.expand, clipBehavior: Clip.hardEdge, children: [
              const CustomPaint(painter: _SeaPainter()),
              for (final (image, left, height, width) in _decor)
                Positioned(
                  left: left ? -width * 0.35 : null,
                  right: left ? null : -width * 0.35,
                  top: box.maxHeight * height,
                  width: width,
                  child: Opacity(opacity: 0.75, child: Image.asset('assets/sprites/decor/$image.webp', filterQuality: FilterQuality.medium)),
                ),
            ]),
          ),
        ),
      );
}

class _SeaPainter extends CustomPainter {
  const _SeaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    drawLightRays(canvas, Offset.zero & size, 0, 1);
    drawSeabed(canvas, Rect.fromLTWH(0, size.height - 220, size.width, 220), 0);
  }

  @override
  bool shouldRepaint(_SeaPainter old) => false;
}
