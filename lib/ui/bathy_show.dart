import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'anims.dart';
import 'theme.dart';

/// Le bathyscaphe qui s'améliore : il quitte la cuve, prend tout l'écran, tourne de plus en plus vite, se transforme
/// au niveau [level] et redescend. [from] est sa place à l'écran. Un toucher passe.
Future<void> showBathyShow(BuildContext context, {required int level, required Offset from, required String world}) => showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierColor: Colors.transparent,
      barrierDismissible: false,
      transitionDuration: Duration.zero,
      pageBuilder: (_, _, _) => _BathyShow(level: level, from: from, world: world),
    );

const _aura = [Color(0xFF80DEEA), Color(0xFF64B5F6), Color(0xFFBA68FF), Color(0xFFFFCD50)];
const _grow = .6, _boom = 2.7, _back = 4.9, _end = 5.5;

class _BathyShow extends StatefulWidget {
  const _BathyShow({required this.level, required this.from, required this.world});

  final int level;
  final Offset from;
  final String world;

  @override
  State<_BathyShow> createState() => _BathyShowState();
}

class _BathyShowState extends State<_BathyShow> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _sparks = Sparks();
  final _rng = Random();
  Duration _last = Duration.zero;
  double _t = 0, _shake = 0;
  int _ticks = 0;
  Size _size = Size.zero;

  int get _v => widget.level - 1;
  Offset get _center => Offset(_size.width / 2, _size.height * .42);

  @override
  void initState() {
    super.initState();
    Feel.play(Sfx.clic);
    Feel.light();
    _ticker = createTicker((now) {
      final dt = min((now - _last).inMicroseconds / 1e6, 1 / 20);
      _last = now;
      final before = _t;
      setState(() => _t += dt);
      _sparks.step(dt);
      _shake = max(0, _shake - dt * 30);
      bool passes(double at) => before < at && _t >= at;
      if (passes(.05)) Feel.play(Sfx.plouf, volume: .6, rate: .8);
      // Cinq crans de plus en plus serrés pendant qu'il se charge.
      if (_ticks < 5) {
        var at = .9;
        for (var i = 0; i < _ticks; i++) {
          at += .42 - i * .045;
        }
        if (_t >= at && _t < _boom) {
          Feel.play(Sfx.combo, rate: .6 + _ticks * .18);
          _ticks < 3 ? Feel.light() : Feel.medium();
          _shake = 2 + _ticks * (1 + _v * .6);
          _sparks.burst(_center + Offset(_rng.nextDouble() * 220 - 110, _rng.nextDouble() * 220 - 110), Bit.spark, 10 + _ticks * 3 + _v * 4,
              grav: 0, color: const Color(0xFFFFF3C4));
          _ticks++;
        }
      }
      if (passes(_boom)) {
        Feel.play(Sfx.legendaire, rate: 1 - _v * .04);
        Feel.play(Sfx.plouf, rate: .5);
        Feel.heavy();
        _shake = 12 + _v * 3.0;
        _sparks.burst(_center, Bit.spark, 50 + _v * 25, v: 460, grav: 60, size: 11);
        _sparks.ring(_center, 220);
      }
      if (passes(_boom + .5)) {
        Feel.play(Sfx.niveau);
        _sparks.confetti(Offset(_size.width / 2, _size.height * .3), 60 + _v * 35);
      }
      if (_v == 3 && passes(_boom + 1)) _sparks.confetti(Offset(_size.width * .15, _size.height * .45));
      if (_v == 3 && passes(_boom + 1.3)) _sparks.confetti(Offset(_size.width * .85, _size.height * .45));
      if (_t >= _end) _close();
    })..start();
  }

  void _close() {
    _ticker.stop();
    if (mounted) Navigator.of(context).pop();
  }

  void _tap() {
    if (_t < rareSkipAfter) return;
    if (_t < _boom - .3) {
      setState(() {
        _t = _boom - .3;
        _ticks = 5;
      });
    } else if (_t > _boom + 1.2) {
      _close();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _size = MediaQuery.sizeOf(context);
    final w = _size.width, k = _t, boom = k - _boom;
    final open = Curves.easeInOut.transform(seg(k, 0, _grow)) * (1 - Curves.easeInOut.transform(seg(k, _back, _end)));
    final charge = seg(k, .7, _boom);
    final calm = Feel.calmEffects;
    final big = (boom < 0 ? .64 : .69 + _v * .056) * min(w, 500);
    final wide = 104 + (big - 104) * open;
    final jitter = boom < 0 && !calm ? Offset(_rng.nextDouble() * 12 - 6, _rng.nextDouble() * 12 - 6) * (charge * charge) : Offset.zero;
    final at = Offset.lerp(widget.from, _center + Offset(0, sin(k * 1.8) * 6) + jitter, open)!;
    // Il tourne sur lui-même de plus en plus vite avant de changer, puis rebondit.
    final spin = boom < 0 ? cos(pow(seg(k, 1.5, _boom), 2) * 2 * pi * 4) : 1.0;
    final squash = boom > 0 ? wob(boom, 13, 4) * .18 : 0.0;
    final level = boom < 0 ? max(1, widget.level - 1) : widget.level;
    final flash = calm ? 0.0 : seg(k, _boom - .12, _boom) * (1 - seg(k, _boom, _boom + .5));
    final slam = Curves.easeInCubic.transform(seg(boom, .25, .45));
    final fade = 1 - seg(k, _back, _back + .2);
    final shake = _shake > 0 && !calm ? Offset(_rng.nextDouble() - .5, _rng.nextDouble() - .5) * _shake : Offset.zero;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: Material(
        type: MaterialType.transparency,
        child: Transform.translate(
          offset: shake,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: CustomPaint(painter: _DeepPainter(k, open, charge, _v))),
            Positioned(
              left: at.dx - wide / 2,
              top: at.dy - wide / 2,
              width: wide,
              height: wide,
              child: Transform.rotate(
                angle: sin(k * 2) * .05,
                child: Transform.scale(
                  scaleX: (spin.abs() < .12 ? .12 : spin) * (1 - squash),
                  scaleY: 1 + squash,
                  child: Image.asset('assets/ui/bathy_${level.clamp(1, 4)}.webp', fit: BoxFit.contain, gaplessPlayback: true),
                ),
              ),
            ),
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: SparksPainter(_sparks)))),
            if (flash > 0) Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: flash))),
            if (boom > .25)
              Positioned(
                left: 16,
                right: 16,
                top: _size.height * .68,
                child: Opacity(
                  opacity: slam * fade,
                  child: Column(children: [
                    Transform.scale(
                      scale: 3 - 2 * slam + wob(boom - .45, 24, 8) * .12,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(tr('NIVEAU ${widget.level}', 'LEVEL ${widget.level}'),
                            style: const TextStyle(
                                fontFamily: 'serif',
                                fontSize: 44,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD166),
                                shadows: [Shadow(color: Color(0xFF123C4C), blurRadius: 8, offset: Offset(0, 3))])),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Opacity(
                      opacity: seg(boom, 1.1, 1.3),
                      child: Text(tr('${widget.world} : 2000 à 4000 m ouverts', '${widget.world}: 2000 to 4000 m open'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Color(0xFFBDF3E6),
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              shadows: [Shadow(color: Color(0xFF07261F), blurRadius: 6)])),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Le fond des grandes profondeurs, ses bulles et les rayons derrière l'engin.
class _DeepPainter extends CustomPainter {
  _DeepPainter(this.t, this.open, this.charge, this.v);

  final double t, open, charge;
  final int v;

  @override
  void paint(Canvas canvas, Size size) {
    if (open <= 0) return;
    final rect = (Offset.zero & size).inflate(24);
    canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            const Color(0xFF0A4A78).withValues(alpha: open),
            const Color(0xFF0D1440).withValues(alpha: open),
            const Color(0xFF03020C).withValues(alpha: open),
          ], stops: const [
            0,
            .6,
            1
          ]).createShader(rect));
    final boom = t - _boom;
    // Les bulles filent de plus en plus vite pendant la charge.
    final travel = boom < 0 ? t * 80 + charge * charge * charge * 500 : _boom * 80 + 500 + boom * 90;
    final bubble = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: .45 * open);
    for (var i = 0; i < 36; i++) {
      final speed = .6 + (i * 37 % 100) / 100;
      final y = size.height + 30 - (i * 211 % 997 / 997 * (size.height + 60) + travel * speed) % (size.height + 60);
      canvas.drawCircle(Offset(i * 137 % 1009 / 1009 * size.width, y), 3 + i * 7 % 9.0, bubble);
    }
    final c = Offset(size.width / 2, size.height * .42);
    void rays(double radius, Color color, double alpha, double turn, int n) {
      if (alpha <= 0) return;
      final paint = Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: radius));
      final path = Path();
      for (var i = 0; i < n; i++) {
        final a = turn + i * 2 * pi / n;
        path
          ..moveTo(c.dx, c.dy)
          ..arcTo(Rect.fromCircle(center: c, radius: radius), a, pi / n, false)
          ..close();
      }
      canvas.drawPath(path, paint);
    }

    if (boom < 0) {
      rays(80 + charge * 420, _aura[(v - 1).clamp(0, 3)], charge * charge * open, t * (1 + charge * 7), 12);
      if (charge > 0) {
        final r = 1 + 170 * charge * charge;
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: charge * charge * open), const Color(0x00A0F0FF)])
                  .createShader(Rect.fromCircle(center: c, radius: r)));
      }
    } else {
      rays(440, _aura[v], .8 * open, t * .7, 16);
      rays(270, Colors.white, .5 * open, -t * 1.1, 9);
      // Des étoiles tournent autour des deux derniers niveaux.
      if (v >= 2) {
        final star = Paint()
          ..color = Sea.gold.withValues(alpha: open)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 6; i++) {
          final a = t * 1.3 + i * pi / 3;
          final p = c + Offset(cos(a) * size.width * .42, sin(a) * size.width * .2);
          final s = v == 3 ? 11.0 : 8.0;
          canvas.drawLine(p - Offset(s, 0), p + Offset(s, 0), star);
          canvas.drawLine(p - Offset(0, s), p + Offset(0, s), star);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_DeepPainter o) => o.t != t || o.open != open;
}
