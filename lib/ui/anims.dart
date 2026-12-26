import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'theme.dart';

/// Les petites animations des menus : éclats, boutons qui s'enfoncent, tampons.
/// Rien n'attend la fin d'une animation et rien ne prend les touchers.

/// Secousse amortie : 0 avant le choc, puis des allers-retours de plus en plus petits.
double wob(double t, [double f = 30, double d = 7]) => t < 0 ? 0 : sin(t * f) * exp(-t * d);

/// Avancée de [t] entre [a] et [b], de 0 à 1.
double seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Arrive en dépassant un peu, puis revient.
double backOut(double k) => Curves.easeOutBack.transform(k.clamp(0.0, 1.0));

enum Bit { spark, confetti, dust, ring }

class _Part {
  _Part(this.kind, this.x, this.y, this.vx, this.vy, this.grav, this.size, this.life, this.rot, this.vr, this.color);
  final Bit kind;
  double x, y, vx, vy, rot, t = 0;
  final double grav, size, life, vr;
  final Color color;
}

/// Des éclats qui volent, retombent et s'effacent.
class Sparks {
  static const _confetti = [Color(0xFFFF7A59), Color(0xFF20C3B5), Color(0xFFFFD166), Color(0xFFB388FF), Color(0xFF7CDB8A)];

  /// Au-delà, les nouveaux sont ignorés : le jeu reste fluide pendant une rafale.
  static const _most = 320;
  final _rng = Random();
  final _parts = <_Part>[];

  bool get isEmpty => _parts.isEmpty;

  void burst(Offset at, Bit kind, int n,
      {double v = 220, double up = 0, double grav = 500, double size = 6, double life = .7, Color color = Sea.gold}) {
    if (Feel.calmEffects) n = (n / 3).ceil();
    for (var i = 0; i < n && _parts.length < _most; i++) {
      final a = _rng.nextDouble() * 2 * pi, s = (.35 + .65 * _rng.nextDouble()) * v;
      _parts.add(_Part(kind, at.dx, at.dy, cos(a) * s, sin(a) * s - up, grav, size * (.6 + .8 * _rng.nextDouble()),
          life * (.7 + .6 * _rng.nextDouble()), _rng.nextDouble() * 2 * pi, _rng.nextDouble() * 16 - 8,
          kind == Bit.confetti ? _confetti[_rng.nextInt(_confetti.length)] : color));
    }
  }

  void sparks(Offset at, [int n = 14, Color color = Sea.gold]) => burst(at, Bit.spark, n, grav: 260, color: color);
  void confetti(Offset at, [int n = 60]) => burst(at, Bit.confetti, n, v: 330, up: 170, grav: 420, size: 8, life: 1.8);
  void dust(Offset at, [int n = 8, double size = 16]) =>
      burst(at, Bit.dust, n, v: 90, up: 30, grav: -20, size: size, life: .9, color: const Color(0xFFD9CBB0));
  void ring(Offset at, double radius) => burst(at, Bit.ring, 1, v: 0, grav: 0, size: radius, life: .35, color: Colors.white);

  /// Reprend les éclats de [other], décalés de [by].
  void take(Sparks other, Offset by) {
    for (final p in other._parts) {
      if (_parts.length >= _most) return;
      _parts.add(p
        ..x += by.dx
        ..y += by.dy);
    }
  }

  void step(double dt) {
    for (final p in _parts) {
      p.t += dt;
      p.vy += p.grav * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.vr * dt;
    }
    _parts.removeWhere((p) => p.t >= p.life);
  }

  void paint(Canvas canvas) {
    final paint = Paint();
    for (final p in _parts) {
      final k = p.t / p.life, a = (1 - k * k).clamp(0.0, 1.0);
      paint
        ..style = PaintingStyle.fill
        ..color = p.color.withValues(alpha: p.kind == Bit.dust ? a * .6 : a);
      canvas.save();
      canvas.translate(p.x, p.y);
      switch (p.kind) {
        case Bit.spark:
          canvas.rotate(p.rot);
          final star = Path();
          for (var i = 0; i < 8; i++) {
            final r = i.isOdd ? p.size * .35 : p.size;
            final o = Offset(cos(i * pi / 4) * r, sin(i * pi / 4) * r);
            i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
          }
          canvas.drawPath(star..close(), paint);
        case Bit.confetti:
          canvas.rotate(p.rot);
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size / 2), paint);
        case Bit.dust:
          canvas.drawCircle(Offset.zero, p.size * (.5 + .8 * k), paint);
        case Bit.ring:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3;
          final o = Curves.easeOutCubic.transform(k);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: p.size * (.6 + 4 * o), height: p.size * (.2 + o)), paint);
      }
      canvas.restore();
    }
  }
}

class SparksPainter extends CustomPainter {
  SparksPainter(this.sparks, {super.repaint});
  final Sparks sparks;

  @override
  void paint(Canvas canvas, Size size) => sparks.paint(canvas);

  @override
  bool shouldRepaint(SparksPainter old) => true;
}

/// Les éclats posés par-dessus tout l'écran : une seule couche, qui s'en va quand il n'y en a plus.
class Fx {
  static final sparks = Sparks();
  static OverlayEntry? _entry;

  /// Ajoute des éclats au point [global] de l'écran. Jamais pendant la construction d'un écran.
  static void at(BuildContext context, Offset global, void Function(Sparks s, Offset p) add) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final box = overlay.context.findRenderObject() as RenderBox?;
    add(sparks, box == null ? global : box.globalToLocal(global));
    var entry = _entry;
    if (entry == null) {
      entry = _entry = OverlayEntry(builder: (_) => const _FxView());
    } else {
      // Au-dessus de ce qui s'est ouvert depuis.
      entry.remove();
    }
    overlay.insert(entry);
  }
}

class _FxView extends StatefulWidget {
  const _FxView();

  @override
  State<_FxView> createState() => _FxViewState();
}

class _FxViewState extends State<_FxView> with SingleTickerProviderStateMixin {
  final _frame = ValueNotifier(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      final dt = min((now - _last).inMicroseconds / 1e6, 1 / 20);
      _last = now;
      Fx.sparks.step(dt);
      _frame.value++;
      if (Fx.sparks.isEmpty) {
        _ticker.stop();
        final e = Fx._entry;
        Fx._entry = null;
        e?.remove();
      }
    })..start();
  }

  @override
  void dispose() {
    // L'écran entier s'en va : la prochaine fois, une couche neuve.
    Fx._entry = null;
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: SparksPainter(Fx.sparks, repaint: _frame))));
}

/// Le bouton s'écrase sous le doigt, puis rebondit. Ne gêne ni le toucher ni l'achat en rafale.
class Squish extends StatefulWidget {
  const Squish({super.key, required Widget this.child, this.enabled = true, this.ring = false}) : builder = null;

  /// [builder] reçoit vrai tant que le doigt appuie, pour enfoncer le dessus du bouton.
  const Squish.pressed({super.key, required Widget Function(bool down) this.builder, this.enabled = true, this.ring = false}) : child = null;

  final Widget? child;
  final Widget Function(bool down)? builder;
  final bool enabled;

  /// Un rond qui s'élargit au relâchement (les gros boutons).
  final bool ring;

  @override
  State<Squish> createState() => _SquishState();
}

class _SquishState extends State<Squish> with SingleTickerProviderStateMixin {
  static const _bounce = .42;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  bool _down = false;
  Offset _from = Offset.zero;

  void _press(PointerDownEvent e) {
    if (!widget.enabled) return;
    _from = e.position;
    setState(() => _down = true);
    _c.value = 0;
    _c.animateTo(1, duration: const Duration(milliseconds: 60), curve: Curves.easeOut);
  }

  void _release({bool bounce = true}) {
    if (!_down) return;
    setState(() => _down = false);
    _c.duration = const Duration(milliseconds: 420);
    bounce ? _c.forward(from: 0) : _c.value = 1;
    final rb = context.findRenderObject() as RenderBox?;
    if (bounce && widget.ring && rb != null && rb.hasSize) {
      Fx.at(context, rb.localToGlobal(rb.size.center(Offset.zero)), (s, p) => s.ring(p, rb.size.width / 2));
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inner = widget.builder?.call(_down) ?? widget.child!;
    return Listener(
      onPointerDown: _press,
      // Le doigt glisse : il fait défiler, le bouton se relève.
      onPointerMove: (e) => _down && (e.position - _from).distance > 18 ? _release(bounce: false) : null,
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(bounce: false),
      child: AnimatedBuilder(
        animation: _c,
        child: inner,
        builder: (_, child) {
          var sx = 1.0, sy = 1.0;
          if (_down) {
            sx = 1 + .06 * _c.value;
            sy = 1 - .1 * _c.value;
          } else if (_c.value < 1) {
            final w = wob(_c.value * _bounce, 24, 7) * .2;
            sx = 1 - w * .7;
            sy = 1 + w;
          }
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(sx, sy, 1),
            transformHitTests: false,
            child: child,
          );
        },
      ),
    );
  }
}

/// Un [FilledButton] qui s'enfonce.
class PopButton extends StatelessWidget {
  const PopButton({super.key, required this.onPressed, required Widget this.child, this.style})
      : icon = null,
        label = null;
  const PopButton.icon({super.key, required this.onPressed, required Widget this.icon, required Widget this.label, this.style}) : child = null;

  final VoidCallback? onPressed;
  final Widget? child, icon, label;
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) => Squish(
        enabled: onPressed != null,
        child: child != null
            ? FilledButton(onPressed: onPressed, style: style, child: child)
            : FilledButton.icon(onPressed: onPressed, style: style, icon: icon, label: label!),
      );
}

/// Le tampon « FAIT » qui claque sur la ligne [from], avec un éclair et des étincelles. La ligne peut disparaître
/// ou changer dessous : on peut enchaîner aussi vite qu'on veut.
void stampDone(BuildContext from) {
  final overlay = Overlay.maybeOf(from, rootOverlay: true);
  final rb = from.findRenderObject() as RenderBox?;
  final ob = overlay?.context.findRenderObject() as RenderBox?;
  if (overlay == null || ob == null || rb == null || !rb.hasSize) return;
  final rect = ob.globalToLocal(rb.localToGlobal(Offset.zero)) & rb.size;
  // Plusieurs à la suite : le bruit monte à chaque fois.
  final now = DateTime.now();
  _streak = now.difference(_lastStamp) < const Duration(seconds: 2) ? min(_streak + 1, 6) : 0;
  _lastStamp = now;
  Feel.play(Sfx.clic, volume: .7, rate: .8);
  Feel.play(Sfx.rebond, volume: .7, rate: 1.5 + _streak * .1);
  Feel.medium();
  final spot = Offset(rect.right - 64, rect.center.dy);
  Fx.at(from, rb.localToGlobal(Offset(rb.size.width - 64, rb.size.height / 2)), (s, p) => s.sparks(p, 10));
  late final OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          onEnd: () => e.remove(),
          builder: (_, v, _) {
            final t = v * .9;
            final k = Curves.easeInCubic.transform(seg(t, 0, .09));
            final out = 1 - seg(t, .65, .9);
            final white = t > .09 ? 1 - seg(t, .09, .29) : 0.0;
            return Stack(children: [
              if (white > 0)
                Positioned.fromRect(
                  rect: rect,
                  child: DecoratedBox(decoration: BoxDecoration(color: Colors.white.withValues(alpha: white * .8), borderRadius: BorderRadius.circular(16))),
                ),
              Positioned(
                left: spot.dx - 60,
                top: spot.dy - 24,
                width: 120,
                height: 48,
                child: Opacity(
                  opacity: k * out,
                  child: Transform.rotate(
                    angle: -.18,
                    child: Transform.scale(scale: 2.6 - 1.6 * k + wob(t - .09, 30, 10) * .18, child: const Center(child: _DoneStamp())),
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    ),
  );
  overlay.insert(e);
}

int _streak = 0;
DateTime _lastStamp = DateTime.fromMillisecondsSinceEpoch(0);

class _DoneStamp extends StatelessWidget {
  const _DoneStamp();

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: Container(
          padding: const EdgeInsets.fromLTRB(7, 4, 10, 4),
          decoration: BoxDecoration(
              color: const Color(0xEBFFFDF7), borderRadius: BorderRadius.circular(8), border: Border.all(color: Sea.tealShadow, width: 3)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const GameIcon('coche_verte', size: 22),
            const SizedBox(width: 4),
            Text(tr('FAIT', 'DONE'), style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 17)),
          ]),
        ),
      );
}

/// La ligne sursaute quand [trigger] passe à vrai.
class Jolt extends StatefulWidget {
  const Jolt({super.key, required this.trigger, required this.child});
  final bool trigger;
  final Widget child;

  @override
  State<Jolt> createState() => _JoltState();
}

class _JoltState extends State<Jolt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 450), value: 1);

  @override
  void didUpdateWidget(Jolt old) {
    super.didUpdateWidget(old);
    if (widget.trigger && !old.trigger) _c.forward(from: 0);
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
        builder: (_, child) => Transform.translate(offset: Offset(wob(_c.value * .45 - .09, 50, 14) * 7, 0), child: child),
      );
}
