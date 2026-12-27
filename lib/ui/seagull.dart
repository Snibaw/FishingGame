import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/variants.dart';
import '../game/sprites.dart';

/// Mouette baladeuse : elle traverse le ciel de temps en temps. Un toucher et elle lâche une bouteille.
class Seagull extends StatefulWidget {
  const Seagull({super.key, required this.enabled, required this.onCaught, this.rate = 1});

  final bool enabled;
  final VoidCallback onCaught;

  /// Passages plus fréquents (carte Mouette apprivoisée).
  final double rate;

  @override
  State<Seagull> createState() => _SeagullState();
}

class _SeagullState extends State<Seagull> with SingleTickerProviderStateMixin {
  /// Ne tourne que pendant un passage : un ticker allumé en continu faisait redessiner tout l'écran à chaque image,
  /// même sur un menu immobile.
  late final Ticker _ticker;
  Timer? _timer;

  /// Faux quand une autre page couvre l'accueil (plongée, bestiaire) : l'attente ne s'écoule pas.
  bool _onStage = true;
  final _rng = Random();
  Duration _last = Duration.zero;
  double _wait = 0, _t = -1, _y = 0.15, _dir = 1, _flap = 0;
  static const _flight = 9.0;

  @override
  void initState() {
    super.initState();
    // Lancé ici : en `late final` paresseux, rien ne le lisait et la mouette ne passait jamais.
    _wait = _pause(gullFirstWait);
    _ticker = createTicker(_tick);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _countDown());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onStage = TickerMode.valuesOf(context).enabled;
  }

  void _countDown() {
    final awake = WidgetsBinding.instance.lifecycleState;
    if (_t >= 0 || !widget.enabled || !_onStage || (awake != null && awake != AppLifecycleState.resumed)) return;
    _wait -= 1;
    if (_wait > 0) return;
    setState(() {
      _t = 0;
      _y = 0.1 + _rng.nextDouble() * 0.16;
      _dir = _rng.nextBool() ? 1 : -1;
    });
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (!widget.enabled || dt > 0.5 || _t < 0) return;
    setState(() {
      _t += dt / _flight;
      _flap += dt * 7;
      if (_t > 1) _reset();
    });
  }

  void _reset() {
    _ticker.stop();
    _t = -1;
    _wait = _pause(gullWait);
  }

  double _pause((double, double) range) => (range.$1 + _rng.nextDouble() * (range.$2 - range.$1)) / widget.rate;

  @override
  void dispose() {
    _timer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_t < 0) return const SizedBox.shrink();
    final size = MediaQuery.of(context).size;
    final p = _dir > 0 ? _t : 1 - _t;
    final x = -60 + (size.width + 120) * p;
    final y = size.height * _y + sin(_t * 9) * 12;
    return Positioned(
      left: x - 35,
      top: y - 35,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(_reset);
          widget.onCaught();
        },
        child: SizedBox(width: 70, height: 70, child: CustomPaint(painter: _GullPainter(_flap, _dir))),
      ),
    );
  }
}

class _GullPainter extends CustomPainter {
  _GullPainter(this.flap, this.dir);
  final double flap, dir;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(dir, 1);
    final img = Sprites.hazards[sin(flap) > 0 ? 'mouette_haut' : 'mouette_bas'];
    if (img != null) {
      const wd = 62.0;
      final ht = wd * img.height / img.width;
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: wd, height: ht), Paint()..filterQuality = FilterQuality.medium);
      return;
    }
    final w = sin(flap) * 12;
    final wing = Paint()..color = const Color(0xFFF2F4F5);
    final tip = Paint()..color = const Color(0xFF3B4046);
    for (final side in [-1.0, 1.0]) {
      final path = Path()
        ..moveTo(-4, 0)
        ..quadraticBezierTo(-8, -10 - w, -26, -4 - w * 1.4)
        ..quadraticBezierTo(-14, -2, 4, 2);
      canvas.save();
      if (side > 0) canvas.scale(-0.85, 1);
      canvas.drawPath(path, wing);
      canvas.drawCircle(Offset(-24, -4 - w * 1.4), 3, tip);
      canvas.restore();
    }
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 26, height: 10), Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(11, -3), 5, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(13, -4), 1.2, Paint()..color = Colors.black);
    canvas.drawPath(
        Path()
          ..moveTo(15, -3)
          ..lineTo(21, -1.5)
          ..lineTo(15, -0.5),
        Paint()..color = const Color(0xFFF2A33A));
    canvas.drawPath(
        Path()
          ..moveTo(-12, 0)
          ..lineTo(-19, -2)
          ..lineTo(-19, 3),
        Paint()..color = const Color(0xFFDDE2E5));
  }

  @override
  bool shouldRepaint(covariant _GullPainter old) => true;
}
