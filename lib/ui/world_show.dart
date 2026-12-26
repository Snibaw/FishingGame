import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';

/// Le changement de monde : le bateau prend de la vitesse, des filets d'eau filent vers la gauche, la nouvelle mer
/// balaie l'ancienne, puis son nom s'écrase. Un toucher passe. [sea] peint la mer d'un monde à l'instant [t], le bateau
/// avancé de [surge] (0 à 1).
Future<void> showWorldShow(BuildContext context,
        {required int from, required int to, required String name, required CustomPainter Function(int world, double t, double surge) sea}) =>
    Navigator.of(context, rootNavigator: true).push<void>(PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 150),
      reverseTransitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, _, _) => _WorldShow(from: from, to: to, name: name, sea: sea),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ));

class _WorldShow extends StatefulWidget {
  const _WorldShow({required this.from, required this.to, required this.name, required this.sea});

  final int from, to;
  final String name;
  final CustomPainter Function(int world, double t, double surge) sea;

  @override
  State<_WorldShow> createState() => _WorldShowState();
}

class _WorldShowState extends State<_WorldShow> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _t = 0;
  bool _closed = false;

  static const _end = 4.6;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      final before = _t;
      setState(() => _t = now.inMicroseconds / 1e6);
      bool passes(double at) => before < at && _t >= at;
      if (passes(.5)) Feel.play(Sfx.plouf, volume: .7);
      if (passes(1.1)) Feel.play(Sfx.combo, rate: .7);
      if (passes(3.35)) {
        Feel.play(Sfx.legendaire, rate: .9);
        Feel.heavy();
      }
      if (_t >= _end) _close();
    })..start();
  }

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    _ticker.stop();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), w = size.width, h = size.height, t = _t;
    final wipe = Curves.easeInOut.transform(((t - 1.1) / 1.5).clamp(0.0, 1.0));
    final front = w + 60 - (w + 120) * wipe;
    final speed = ((t - .4) / .7).clamp(0.0, 1.0) * (1 - ((t - 2.8) / .6).clamp(0.0, 1.0));
    final slam = Curves.easeInCubic.transform(((t - 3.15) / .2).clamp(0.0, 1.0));
    final named = ((t - 3) / .4).clamp(0.0, 1.0);
    // La mer garde la même horloge que l'accueil derrière, à peu près : seuls les poissons et les vagues bougent.
    final clock = t * 2 * pi / 6;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_t >= rareSkipAfter) _close();
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: widget.sea(widget.from, clock, speed)),
          if (wipe > 0) ClipPath(clipper: _Front(front, t), child: CustomPaint(painter: widget.sea(widget.to, clock, speed))),
          CustomPaint(painter: _Streams(t, speed, front, wipe)),
          if (t > 3) ...[
            ColoredBox(color: const Color(0xFF03111F).withValues(alpha: .3 * named)),
            Positioned(
              left: 16,
              right: 16,
              top: h * .6,
              child: Column(children: [
                Opacity(
                  opacity: named,
                  child: Text(tr('Nouveau monde', 'New world'),
                      style: const TextStyle(
                          color: Color(0xFFBDF3E6), fontSize: 17, fontWeight: FontWeight.w900, shadows: [Shadow(color: Color(0xFF07261F), blurRadius: 6)])),
                ),
                const SizedBox(height: 8),
                Opacity(
                  opacity: slam,
                  child: Transform.scale(
                    scale: 3 - 2 * slam,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(widget.name,
                          style: const TextStyle(
                              fontFamily: 'serif',
                              color: Color(0xFFFFD166),
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              shadows: [Shadow(color: Color(0xFF07261F), blurRadius: 8, offset: Offset(0, 3))])),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Le bord ondulé de la nouvelle mer, qui avance vers la gauche.
class _Front extends CustomClipper<Path> {
  _Front(this.x, this.t);
  final double x, t;

  @override
  Path getClip(Size size) {
    final p = Path()..moveTo(x, 0);
    for (var y = 0.0; y <= size.height + 20; y += 20) {
      p.lineTo(x + sin(y / 34 + t * 9) * 16, y);
    }
    return p
      ..lineTo(size.width, size.height)
      ..lineTo(size.width, 0)
      ..close();
  }

  @override
  bool shouldReclip(_Front o) => o.x != x || o.t != t;
}

/// Les filets d'eau : derrière le bateau qui file, et sur le bord de la nouvelle mer.
class _Streams extends CustomPainter {
  _Streams(this.t, this.speed, this.front, this.wipe);
  final double t, speed, front, wipe;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    void stream(double x, double y, double long, double alpha) {
      if (alpha <= 0) return;
      paint.shader = LinearGradient(colors: [const Color(0xFFEBFAFF).withValues(alpha: alpha), const Color(0x00EBFAFF)])
          .createShader(Rect.fromLTWH(x, y - 3, long, 6));
      final path = Path()..moveTo(x, y + sin(x / 26) * 2.6);
      for (var d = 6.0; d <= long; d += 6) {
        path.lineTo(x + d, y + sin((x + d) / 26) * 2.6);
      }
      canvas.drawPath(path, paint);
    }

    // Chaque filet vit une demi-seconde, à une place tirée de son numéro.
    final boat = Offset(size.width / 2 - 50, size.height * .36);
    for (var i = 0; i < 14; i++) {
      final age = (t * 2 + i / 14) % 1, seed = i * 137 % 89 / 89;
      stream(boat.dx - 40 - seed * 90 - age * 260, boat.dy + 2 + i * 37 % 32, 45 + seed * 65, .9 * sin(age * pi) * speed);
    }
    if (wipe <= 0 || wipe >= 1) return;
    for (var i = 0; i < 40; i++) {
      final age = (t * 2 + i / 40) % 1, seed = i * 211 % 97 / 97;
      stream(front - 20 + i * 13 % 50 - age * 170, 10 + seed * (size.height - 20), 50 + i * 29 % 80, .9 * sin(age * pi));
    }
  }

  @override
  bool shouldRepaint(_Streams o) => true;
}
