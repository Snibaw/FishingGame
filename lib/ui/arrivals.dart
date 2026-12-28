import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'anims.dart';
import 'theme.dart';

/// Un nouveau bateau qui arrive à quai et un nouveau compagnon qui apparaît, là où on les achète.
/// L'achat est déjà fait : rien n'attend la fin de la scène.

/// Le tampon qui tombe entre les instants [at] et [at] + 0,17 s, puis s'efface avant [out].
class _Stamp extends StatelessWidget {
  const _Stamp({required this.t, required this.at, required this.out, required this.text, this.angle = -.16});

  final double t, at, out, angle;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (t < at || t > out) return const SizedBox.shrink();
    final q = Curves.easeInCubic.transform(seg(t, at, at + .17));
    return IgnorePointer(
      child: Opacity(
        opacity: q * (1 - seg(t, out - .3, out)),
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: 2.4 - 1.4 * q + wob(t - at - .17, 28, 10) * .12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                  color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(9), border: Border.all(color: Sea.coral, width: 3.5)),
              child: Text(text, style: const TextStyle(color: Sea.coral, fontWeight: FontWeight.w900, fontSize: 20, height: 1.1)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Des éclats au centre de [context].
void _burstAt(BuildContext context, void Function(Sparks s, Offset p) add) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return;
  Fx.at(context, box.localToGlobal(box.size.center(Offset.zero)), add);
}

/// La carte d'un bateau au quai : quand [owned] devient vrai, [builder] reçoit le temps écoulé (-1 : pas de scène).
class BoatArrival extends StatefulWidget {
  const BoatArrival({super.key, required this.owned, required this.builder});

  final bool owned;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<BoatArrival> createState() => _BoatArrivalState();
}

class _BoatArrivalState extends State<BoatArrival> with SingleTickerProviderStateMixin {
  static const _length = 2.6;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..addListener(_tick);
  double _last = 0;

  @override
  void didUpdateWidget(BoatArrival old) {
    super.didUpdateWidget(old);
    if (!old.owned && widget.owned) {
      _last = 0;
      _c.forward(from: 0);
    }
  }

  void _tick() {
    final t = _c.value * _length;
    bool passes(double at) => _last < at && t >= at;
    if (passes(.15)) Feel.play(Sfx.plouf, volume: .6, rate: .9);
    if (passes(.95)) {
      Feel.play(Sfx.niveau);
      Feel.heavy();
      _burstAt(context, (s, p) => s.burst(p, Bit.spark, 26, v: 280, grav: 260));
    }
    if (passes(1.15)) _burstAt(context, (s, p) => s.confetti(p, 45));
    _last = t;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.isAnimating ? _c.value * _length : -1.0;
          return Transform.scale(
            scale: 1 + wob(t - .95, 16, 6) * .04,
            child: Stack(fit: StackFit.passthrough, children: [
              widget.builder(context, t),
              Positioned(right: 18, top: 70, child: _Stamp(t: t, at: .95, out: _length, text: tr('À TOI !', 'YOURS!'))),
            ]),
          );
        },
      );
}

/// Le bateau qui glisse jusqu'à sa place et se balance.
Widget boatSlide(double t, Widget boat) {
  if (t < 0) return boat;
  final q = Curves.easeOutCubic.transform(seg(t, .1, .95));
  return Transform.translate(
    offset: Offset((1 - q) * 300, wob(t - .95, 9, 3) * 7),
    child: Transform.rotate(angle: .09 * (1 - q) - wob(t - .95, 8, 2.6) * .12, child: boat),
  );
}

/// La brume qui se lève, les filets d'eau derrière le bateau et l'éclat blanc de son arrivée.
class ArrivalPainter extends CustomPainter {
  const ArrivalPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t < 0) return;
    final q = Curves.easeOutCubic.transform(seg(t, .1, .95));
    if (t > .1 && q < .95) {
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 5; i++) {
        final x = size.width - 60 + (1 - q) * 300 + (t * 160 + i * 23) % 50, y = size.height - 30 + i * 5.0;
        final long = 30.0 + i * 9;
        line.shader = LinearGradient(colors: [const Color(0xFFEBFAFF).withValues(alpha: .9 * (1 - q)), const Color(0x00EBFAFF)])
            .createShader(Rect.fromLTWH(x, y - 3, long, 6));
        final path = Path()..moveTo(x, y);
        for (var d = 4.0; d <= long; d += 4) {
          path.lineTo(x + d, y + sin((x + d) / 26) * 2.6);
        }
        canvas.drawPath(path, line);
      }
    }
    final mist = 1 - seg(t, 0, .7);
    if (mist > 0) {
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: .7 * mist)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
      for (var i = 0; i < 7; i++) {
        canvas.drawCircle(Offset(i * size.width / 6 - (1 - mist) * 160, 30 + (i % 3) * 22.0), 36, paint);
      }
    }
    if (t > .9) {
      final a = .6 * (1 - seg(t, .9, 1.15));
      if (a > 0) canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(ArrivalPainter o) => o.t != t;
}

/// Le compagnon qu'on adopte : son ombre s'agite, il surgit en pirouette, fait son numéro, et on tamponne.
/// [anim] dure [length] secondes ; arrêtée, on ne voit que [child].
class AdoptShow extends StatelessWidget {
  const AdoptShow({super.key, required this.anim, required this.kind, required this.child});

  static const length = 3.4;
  final Animation<double> anim;

  /// Son numéro : 0 il se dandine, 1 il court de côté, 2 il sautille.
  final int kind;
  final Widget child;

  /// Les bruits de la scène, entre les instants [before] et [t].
  static void sounds(BuildContext context, double before, double t) {
    bool passes(double at) => before < at && t >= at;
    for (var i = 0; i < 3; i++) {
      if (passes(.01 + i * .18)) Feel.play(Sfx.rebond, rate: .9 + i * .25, volume: .7);
    }
    if (passes(.55)) {
      Feel.play(Sfx.carteRare);
      Feel.heavy();
    }
    if (passes(1.25)) {
      Feel.play(Sfx.rebond, rate: 1.3);
      Feel.medium();
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: anim,
        builder: (context, _) {
          final t = anim.isAnimating ? anim.value * length : -1.0;
          final hidden = t >= 0 && t < .55;
          var move = Offset.zero;
          var turn = 0.0, sx = 1.0, sy = 1.0;
          if (hidden) {
            final q = seg(t, 0, .55);
            turn = sin(t * 46) * (.04 + q * .12);
            sx = 1 + q * .1;
            sy = 1 - q * .14;
          } else if (t >= 0) {
            final q = seg(t, .55, 1.25), n = t - 1.45;
            move = Offset(0, -sin(q * pi) * 120);
            turn = Curves.easeInOut.transform(q) * 2 * pi;
            final s = wob(t - 1.25, 17, 6) * .3;
            sx += s;
            sy -= s;
            if (n > 0 && n < 1.6) {
              final hop = sin(n * 9.8).abs();
              switch (kind) {
                case 0:
                  turn = sin(n * 9.8) * .16;
                case 1:
                  move = Offset(sin(n * 4.9) * 42, -hop * 16);
                  turn = cos(n * 9.8) * .2;
                default:
                  move = Offset(0, -hop * 36);
                  sy = 1 + hop * .12;
                  sx = 1 - hop * .07;
              }
            }
          }
          final rays = t < .55 ? 0.0 : (.35 + .55 * (1 - seg(t, 1.2, 2.4))) * (1 - seg(t, length - .5, length));
          final flash = t < .55 ? 0.0 : .8 * (1 - seg(t, .55, .8));
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            if (rays > 0) Positioned.fill(child: CustomPaint(painter: _GoldRays(t, rays))),
            Transform.translate(
              offset: move,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: Transform.rotate(
                  angle: turn,
                  child: ColorFiltered(
                    colorFilter: hidden
                        ? const ColorFilter.mode(Color(0xCC1C2B33), BlendMode.srcATop)
                        : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                    child: child,
                  ),
                ),
              ),
            ),
            if (flash > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: RadialGradient(colors: [Colors.white.withValues(alpha: flash), Colors.white.withValues(alpha: 0)])),
                  ),
                ),
              ),
            Positioned(right: -10, top: 6, child: _Stamp(t: t, at: 1.25, out: length, text: tr('ADOPTÉ !', 'ADOPTED!'), angle: .17)),
          ]);
        },
      );
}

class _GoldRays extends CustomPainter {
  _GoldRays(this.t, this.alpha);
  final double t, alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final circle = Rect.fromCircle(center: c, radius: size.width * .75);
    final paint = Paint()
      ..shader = RadialGradient(colors: [const Color(0xFFFFE696).withValues(alpha: alpha), const Color(0x00FFE696)]).createShader(circle);
    final path = Path();
    for (var i = 0; i < 12; i++) {
      path
        ..moveTo(c.dx, c.dy)
        ..arcTo(circle, t + i * pi / 6, pi / 12, false)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GoldRays o) => o.t != t;
}
