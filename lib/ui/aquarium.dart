import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../data/variants.dart';
import '../game/fish_painter.dart';
import '../game/scenery.dart';
import '../state/player.dart';
import 'theme.dart';

/// Un poisson de l'aquarium : l'espèce, sa plus belle variante et sa plus grande taille.
class _TankFish {
  _TankFish(this.s, this.variant, this.sizeCm, this.seed);
  final Species s;
  final Variant variant;
  final double sizeCm;
  final int seed;
}

/// L'aquarium : les plus belles prises du joueur nagent dans un bac, chacune dans sa plus belle robe.
Future<void> showAquarium(BuildContext context, Player player) {
  final fish = <_TankFish>[];
  final entries = player.bestiary.entries.where((e) => !speciesById(e.key).boss).toList()
    ..sort((a, b) => b.value.bestSize.compareTo(a.value.bestSize));
  for (final (i, e) in entries.take(14).indexed) {
    var v = Variant.normal;
    for (final x in Variant.values) {
      if (e.value.variants.contains(x.name)) v = x;
    }
    fish.add(_TankFish(speciesById(e.key), v, e.value.bestSize, i));
  }
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Aquarium', style: Sea.titleStyle),
          const SizedBox(height: 4),
          if (fish.isEmpty) const Text('Ton aquarium est vide : va pêcher !', style: TextStyle(color: Sea.inkSoft)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: MediaQuery.sizeOf(ctx).height * 0.55,
              // Bordure par-dessus le bac : rien ne déborde.
              foregroundDecoration: BoxDecoration(
                border: Border.all(color: Sea.border, width: 4),
                borderRadius: BorderRadius.circular(18),
              ),
              child: _Tank(fish: fish),
            ),
          ),
        ]),
      ),
    ),
  );
}

class _Tank extends StatefulWidget {
  const _Tank({required this.fish});
  final List<_TankFish> fish;

  @override
  State<_Tank> createState() => _TankState();
}

class _TankState extends State<_Tank> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => CustomPaint(size: Size.infinite, painter: _TankPainter(widget.fish, _c.value * 600)),
      );
}

class _TankPainter extends CustomPainter {
  _TankPainter(this.fish, this.t);
  final List<_TankFish> fish;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), const [Color(0xFF3FC1D6), Color(0xFF1886A8), Color(0xFF0C5478)], const [0, 0.5, 1]),
    );
    drawLightRays(canvas, rect, t, 1);
    drawSeabed(canvas, Rect.fromLTWH(0, h - 90, w, 90), t);

    // Bulles qui montent.
    final bubble = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0x99FFFFFF);
    for (var i = 0; i < 14; i++) {
      final speed = 30.0 + (i * 37) % 40;
      final y = h - ((t * speed + i * 97) % (h + 20));
      final x = (i * 71.0) % w + sin(t * 2 + i) * 6;
      canvas.drawCircle(Offset(x, y), 2.0 + i % 3, bubble);
    }

    if (fish.isEmpty) return;
    final maxCm = fish.map((f) => f.sizeCm).fold<double>(1, max);
    for (final f in fish) {
      final rng = Random(f.seed * 31 + 7);
      final len = (40 + 90 * sqrt(f.sizeCm / maxCm)).clamp(40.0, 130.0);
      final speed = 18.0 + rng.nextDouble() * 26;
      // Aller-retour entre les deux vitres : le poisson fait demi-tour avant le bord.
      final minX = len * 0.62 + 10, maxX = w - len * 0.62 - 10;
      final span = max(1.0, maxX - minX);
      final p = (t * speed + rng.nextDouble() * span * 2) % (span * 2);
      final goingRight = p < span;
      final x = minX + (goingRight ? p : span * 2 - p);
      final band = 0.12 + rng.nextDouble() * 0.6;
      final y = (h * band + sin(t * 0.6 + f.seed) * 12).clamp(len * 0.4 + 10, h - 100.0);
      drawFish(canvas, f.s, Offset(x, y),
          length: len, dir: goingRight ? 1 : -1, wobble: t * 6 + f.seed, variant: f.variant, showMouth: false);
    }
  }

  @override
  bool shouldRepaint(_TankPainter old) => old.t != t;
}
