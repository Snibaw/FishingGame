import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'theme.dart';

/// Tutoriel « au doigt » : l'écran s'assombrit, seul l'élément visé reste éclairé et touchable,
/// un doigt le montre et un texte explique en haut.
///
/// Si [onDismiss] est donné (élément qui n'est pas un bouton), toucher n'importe où ferme le tuto.
/// Sinon, seul l'élément éclairé répond : c'est en le touchant qu'on termine le tuto.
class CoachMark extends StatefulWidget {
  const CoachMark({
    super.key,
    required this.target,
    required this.title,
    required this.text,
    this.onDismiss,
    this.framed = false,
  });

  final GlobalKey target;
  final String title;
  final String text;
  final VoidCallback? onDismiss;

  /// Avec [onDismiss] : un cadre autour d'un grand élément, le texte tout en bas, sans doigt.
  /// L'appui est ignoré la première seconde, le temps de voir.
  final bool framed;

  @override
  State<CoachMark> createState() => _CoachMarkState();
}

class _CoachMarkState extends State<CoachMark> with TickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  late final AnimationController _fade =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 350))..forward();
  Rect? _rect;
  final _shown = Stopwatch()..start();

  @override
  void dispose() {
    _anim.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _measure() {
    if (!mounted) return;
    final target = widget.target.currentContext?.findRenderObject() as RenderBox?;
    final me = context.findRenderObject() as RenderBox?;
    Rect? r;
    if (target != null && me != null && target.attached && target.hasSize) {
      final topLeft = me.globalToLocal(target.localToGlobal(Offset.zero));
      r = (topLeft & target.size).inflate(8);
    }
    if (r != _rect) setState(() => _rect = r);
  }

  @override
  Widget build(BuildContext context) {
    // L'élément peut bouger (mise en page, animation) : on le remesure à chaque image.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final r = _rect;
    final framed = widget.framed && widget.onDismiss != null;
    void block() {
      if (framed && _shown.elapsedMilliseconds < rareSkipAfter * 1000) return;
      widget.onDismiss?.call();
    }
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (r == null) {
          return const SizedBox.expand();
        }
        // Le doigt se place du côté où il y a de la place (au-dessus si l'élément est en bas).
        final above = r.center.dy > size.height * 0.5;
        if (widget.onDismiss != null && !framed) return _spotlight(r, size, block);
        return FadeTransition(
          opacity: _fade,
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, _) => CustomPaint(painter: _HolePainter(r, _anim.value)),
                  ),
                ),
              ),
              // Quatre bandes qui bloquent tout, sauf le trou.
              Positioned(left: 0, right: 0, top: 0, height: max(0, r.top), child: _Blocker(block)),
              Positioned(left: 0, right: 0, top: r.bottom, bottom: 0, child: _Blocker(block)),
              Positioned(left: 0, width: max(0, r.left), top: r.top, height: r.height, child: _Blocker(block)),
              Positioned(left: r.right, right: 0, top: r.top, height: r.height, child: _Blocker(block)),
              if (widget.onDismiss != null)
                Positioned.fromRect(rect: r, child: _Blocker(block)),
              // Le texte en haut.
              Positioned(
                left: 18,
                right: 18,
                top: framed ? null : MediaQuery.paddingOf(context).top + (above ? 90 : size.height * 0.62),
                bottom: framed ? MediaQuery.paddingOf(context).bottom + 14 : null,
                child: IgnorePointer(
                  child: Parchment(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(widget.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFFB4532A), fontWeight: FontWeight.w900, fontSize: 19)),
                        const SizedBox(height: 6),
                        Text(widget.text,
                            textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 15, height: 1.3)),
                        const SizedBox(height: 8),
                        Text(widget.onDismiss != null ? tr('Touche l\'écran pour continuer', 'Tap the screen to continue') : tr('Touche l\'élément éclairé', 'Tap the highlighted item'),
                            style: const TextStyle(color: Color(0x99000000), fontSize: 12, fontStyle: FontStyle.italic)),
                      ],
                    ),
                  ),
                ),
              ),
              // Le doigt qui tapote.
              if (!framed) AnimatedBuilder(
                animation: _anim,
                builder: (_, _) {
                  final t = _anim.value;
                  // Approche, petit appui, recul.
                  final press = t < 0.45 ? Curves.easeIn.transform(t / 0.45) : t < 0.6 ? 1.0 : 1 - Curves.easeOut.transform((t - 0.6) / 0.4);
                  const s = 64.0;
                  final cx = r.center.dx + 6;
                  final dy = (1 - press) * 26;
                  final y = above ? r.top - s - 4 - dy + 14 : r.bottom - 14 + dy;
                  return Positioned(
                    left: cx - s * 0.42,
                    top: y,
                    child: IgnorePointer(
                      child: Transform.scale(
                        scale: 1 - 0.08 * press,
                        child: Transform.rotate(
                          angle: above ? pi : 0,
                          child: const Icon(Icons.touch_app_rounded, size: s, color: Colors.white, shadows: [
                            Shadow(color: Colors.black87, blurRadius: 10),
                          ]),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

extension on _CoachMarkState {
  /// Élément qui n'est pas un bouton : un cercle de lumière, un petit texte, et « Touche l'écran » au milieu.
  Widget _spotlight(Rect r, Size size, VoidCallback onTap) {
    final c = r.center;
    final radius = max(r.width, r.height) / 2 + 6;
    final below = c.dy < size.height * 0.5;
    return FadeTransition(
      opacity: _fade,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _anim,
                builder: (_, _) => CustomPaint(painter: _HolePainter(Rect.fromCircle(center: c, radius: radius), _anim.value, circle: true)),
              ),
            ),
            Positioned(
              left: 30,
              right: 30,
              top: below ? c.dy + radius + 14 : null,
              bottom: below ? null : size.height - (c.dy - radius - 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(widget.text,
                      textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3)),
                ],
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: AnimatedBuilder(
                animation: _anim,
                builder: (_, _) => Opacity(
                  opacity: 0.55 + 0.45 * (sin(_anim.value * 2 * pi) + 1) / 2,
                  child: Text(tr('Touche l\'écran', 'Tap the screen'),
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, shadows: [
                        Shadow(color: Colors.black87, blurRadius: 8),
                      ])),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Blocker extends StatelessWidget {
  const _Blocker(this.onTap);
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: const SizedBox.expand());
}

/// Voile sombre percé d'un trou arrondi autour de l'élément, avec un halo qui respire.
class _HolePainter extends CustomPainter {
  _HolePainter(this.hole, this.t, {this.circle = false});
  final Rect hole;
  final double t;
  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(hole, Radius.circular(circle ? hole.width / 2 : 18));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rr);
    canvas.drawPath(path, Paint()..color = const Color(0xC8000814));
    final glow = (sin(t * 2 * pi) + 1) / 2;
    canvas.drawRRect(
        rr.inflate(2 + 3 * glow),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Sea.gold.withValues(alpha: 0.5 + 0.5 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 4));
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.hole != hole || old.t != t;
}
