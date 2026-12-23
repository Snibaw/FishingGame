import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/coop.dart';
import '../game/feel.dart';
import '../game/scenery.dart';
import '../state/player.dart';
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
  static const _step = 124.0, _foot = 76.0;
  static const _island = Size(108, 112);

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
                Positioned.fill(child: CustomPaint(painter: _PathPainter([for (var i = 0; i < coopLevels.length; i++) at(i)], open))),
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
                      top: max(0.0, p.dy - 62),
                      child: IgnorePointer(child: _about(coopLevels[i])),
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
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < 3; k++)
            Padding(
              padding: EdgeInsets.only(bottom: k == 1 ? 4 : 0),
              child: Icon(k < stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 21, color: k < stars ? Sea.gold : const Color(0xCCFFFFFF), shadows: const [Shadow(color: Color(0x99052338), blurRadius: 4)]),
            ),
        ]),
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
            if (!open) const Icon(Icons.lock_rounded, color: Colors.white, size: 26, shadows: [Shadow(color: Color(0xCC000000), blurRadius: 4)]),
            if (open && widget.gifts.contains(l.number)) const Positioned(right: 6, top: 0, child: Icon(Icons.redeem_rounded, color: Sea.gold, size: 24, shadows: [Shadow(color: Color(0xCC000000), blurRadius: 4)])),
          ]),
        ),
      ]),
    );
  }

  /// Le texte du niveau choisi, à côté de sa porte.
  Widget _about(CoopLevel l) {
    final bits = widget.player.coop.starBits(l.number);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 6, 9, 7),
      decoration: BoxDecoration(color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.border, width: 2.5)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l.name, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.15)),
        const SizedBox(height: 2),
        Text(l.how, maxLines: 6, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11.5, height: 1.2)),
        for (var k = 1; k < 3; k++)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(bits & (1 << k) != 0 ? Icons.star_rounded : Icons.star_outline_rounded, size: 14, color: bits & (1 << k) != 0 ? Sea.gold : Sea.inkSoft),
            const SizedBox(width: 3),
            Expanded(child: Text(l.starTexts[k], style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 11.5, height: 1.2))),
          ]),
      ]),
    );
  }
}

/// Le chemin d'une île à l'autre : des planches.
class _PathPainter extends CustomPainter {
  const _PathPainter(this.points, this.open);
  final List<Offset> points;
  final int open;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i] + const Offset(0, 24), b = points[i + 1] + const Offset(0, 24);
      final way = b - a, angle = atan2(way.dy, way.dx);
      final paint = Paint()..color = i + 2 <= open ? const Color(0xFFC89A62) : const Color(0xFF7F8E94);
      final planks = way.distance ~/ 15;
      for (var k = 1; k < planks; k++) {
        final c = a + way * (k / planks);
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..rotate(angle)
          ..drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 10, height: 24), const Radius.circular(3)), paint)
          ..restore();
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.open != open || old.points.first != points.first || old.points.last != points.last;
}

/// Une île et sa porte. Dessin provisoire : les images de Romain prendront sa place.
class CoopIsland extends StatelessWidget {
  const CoopIsland({super.key, required this.level, required this.world, required this.open, this.chosen = false});
  final int level, world;
  final bool open, chosen;

  static const _grey = ColorFilter.matrix([0.33, 0.33, 0.33, 0, 10, 0.33, 0.33, 0.33, 0, 14, 0.33, 0.33, 0.33, 0, 18, 0, 0, 0, 1, 0]);

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(size: Size.infinite, painter: _IslandPainter(level, world, chosen));
    return open ? art : ColorFiltered(colorFilter: _grey, child: art);
  }
}

class _IslandPainter extends CustomPainter {
  const _IslandPainter(this.level, this.world, this.chosen);
  final int level, world;
  final bool chosen;

  /// Par monde : le dessus de l'île, le rocher, le cadre de la porte, et ce qu'on voit derrière.
  static const _palettes = [
    (Color(0xFFE9D08F), Color(0xFF8A6A4A), Color(0xFFB57A45), Color(0xFF1D5E86)),
    (Color(0xFF8CC56A), Color(0xFF6B6F52), Color(0xFFA9A48B), Color(0xFF1F5B4A)),
    (Color(0xFF8C5A4C), Color(0xFF453236), Color(0xFF5B4750), Color(0xFFE2622B)),
    (Color(0xFF9C8AE0), Color(0xFF4A3F7A), Color(0xFFD9D2F5), Color(0xFF241B52)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final (top, rock, frame, beyond) = _palettes[world.clamp(0, 3)];
    final w = size.width, h = size.height, ground = h * 0.7;
    final boss = level % 5 == 0;
    canvas.drawPath(
        Path()
          ..moveTo(4, ground)
          ..quadraticBezierTo(w * 0.14, h * 0.98, w * 0.42, h)
          ..quadraticBezierTo(w * 0.9, h * 0.95, w - 4, ground)
          ..close(),
        Paint()..color = rock);
    final land = Rect.fromCenter(center: Offset(w / 2, ground), width: w - 6, height: h * 0.24);
    canvas.drawOval(land, Paint()..color = top);
    if (chosen) {
      canvas.drawOval(
          land.inflate(3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..color = Colors.white);
    }
    // La porte : ronde, droite ou pointue selon le niveau ; plus grande devant un boss.
    final dw = w * (boss ? 0.48 : 0.4), dh = h * (boss ? 0.68 : 0.58);
    final door = Rect.fromLTWH((w - dw) / 2, ground - dh, dw, dh);
    Path arch(Rect r) => switch (level % 3) {
          0 => Path()..addRRect(RRect.fromRectAndCorners(r, topLeft: const Radius.circular(5), topRight: const Radius.circular(5))),
          1 => Path()..addRRect(RRect.fromRectAndCorners(r, topLeft: Radius.circular(r.width / 2), topRight: Radius.circular(r.width / 2))),
          _ => Path()
            ..moveTo(r.left, r.bottom)
            ..lineTo(r.left, r.top + r.height * 0.34)
            ..quadraticBezierTo(r.left + r.width * 0.12, r.top + r.height * 0.1, r.center.dx, r.top)
            ..quadraticBezierTo(r.right - r.width * 0.12, r.top + r.height * 0.1, r.right, r.top + r.height * 0.34)
            ..lineTo(r.right, r.bottom)
            ..close(),
        };
    canvas.drawPath(arch(door), Paint()..color = boss ? const Color(0xFF8E2F3A) : frame);
    canvas.drawPath(arch(Rect.fromLTRB(door.left + 6, door.top + 7, door.right - 6, door.bottom)), Paint()..color = beyond);
    canvas.drawPath(
        arch(door),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF2A2A33));
    if (boss) {
      for (final dx in [-0.16, 0.16]) {
        canvas.drawCircle(Offset(w / 2 + dw * dx, door.center.dy - 4), 3.5, Paint()..color = const Color(0xFFFFD23F));
      }
    }
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.level != level || old.world != world || old.chosen != chosen;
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
