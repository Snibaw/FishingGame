import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/town.dart';
import '../game/feel.dart';
import '../lang.dart';
import 'anims.dart';
import 'theme.dart';
import 'town_painter.dart';

/// Un lieu du port sort de terre : le terrain tremble, des coups de marteau, puis le bâtiment jaillit.
/// Un toucher passe à la fin, le suivant ferme ; sinon l'écran s'en va tout seul.
Future<void> showBuildShow(BuildContext context, TownSpot spot) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => Material(type: MaterialType.transparency, child: _BuildShow(spot: spot)),
      transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    ));

class _BuildShow extends StatefulWidget {
  const _BuildShow({required this.spot});
  final TownSpot spot;

  @override
  State<_BuildShow> createState() => _BuildShowState();
}

class _BuildShowState extends State<_BuildShow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 30))..addListener(_tick);
  final _sparks = Sparks();
  final _rng = Random();
  double _t = 0, _last = 0, _shake = 0;
  int _hits = 0;
  bool _done = false, _closed = false;

  static const _knocks = [.15, .45, .75, 1.0];
  static const _reveal = 1.3, _end = 3.4;

  @override
  void initState() {
    super.initState();
    _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Le milieu de l'île, dans la scène de 390 × 560.
  static const _center = Offset(195, 260);

  void _tick() {
    final elapsed = (_c.lastElapsedDuration?.inMicroseconds ?? 0) / 1e6;
    final dt = (elapsed - _last).clamp(0.0, .05);
    _last = elapsed;
    _t += dt;
    _sparks.step(dt);
    _shake = max(0, _shake - dt * 30);
    if (_hits < _knocks.length && _t >= _knocks[_hits] && _t < _reveal) {
      Feel.play(Sfx.rebond, rate: 1 + _hits * .12);
      Feel.light();
      _shake = 3.0 + _hits;
      _sparks.dust(_center + Offset(_rng.nextDouble() * 160 - 80, 40), 7);
      _sparks.sparks(_center + Offset(_rng.nextDouble() * 140 - 70, -_rng.nextDouble() * 70), 9);
      _hits++;
    }
    if (!_done && _t >= _reveal) {
      _done = true;
      Feel.play(Sfx.niveau);
      Feel.heavy();
      _shake = 8;
      _sparks.dust(_center + const Offset(0, 60), 26, 30);
      _sparks.confetti(_center - const Offset(0, 30), 40);
    }
    if (_t >= _end) _close();
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    Navigator.pop(context);
  }

  void _tap() {
    if (_t < rareSkipAfter) return;
    if (_t < _reveal) {
      _t = _reveal;
    } else if (_t > _reveal + .3) {
      _close();
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: ColoredBox(
          color: const Color(0xEA0C5E73),
          child: SafeArea(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(width: 390, height: 560, child: AnimatedBuilder(animation: _c, builder: (_, _) => _scene())),
              ),
            ),
          ),
        ),
      );

  Widget _scene() {
    final k = _t - _reveal;
    final squash = _done ? 0.0 : seg(_t, 1.05, _reveal);
    final quiet = Feel.calmEffects ? 0.0 : _shake;
    final s = _done ? wob(k, 15, 4.5) * .22 : 0.0;
    final grow = _done ? .6 + .4 * backOut(seg(k, 0, .28)) : 1.0;
    final ribbon = backOut(seg(k, .35, .7));
    return Transform.translate(
      offset: Offset((_rng.nextDouble() - .5) * quiet, (_rng.nextDouble() - .5) * quiet),
      child: Stack(clipBehavior: Clip.none, children: [
        if (_done)
          Positioned.fill(child: CustomPaint(painter: _Glow(_t, .55 * (1 - seg(k, .6, 1.8)) + .15))),
        Positioned(
          left: 60 + (!_done && _t > .15 ? sin(_t * 62) * 3 * _t : 0),
          top: _center.dy - 135,
          width: 270,
          height: 250,
          child: Transform(
            alignment: Alignment.bottomCenter,
            transform: Matrix4.diagonal3Values(_done ? (1 + s) * grow : 1 + squash * .14, _done ? (1 - s) * grow : 1 - squash * .2, 1),
            child: CustomPaint(painter: SpotPainter(widget.spot, state: _done ? SpotState.open : SpotState.toBuild)),
          ),
        ),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: SparksPainter(_sparks)))),
        if (ribbon > 0 && _done)
          Positioned(
            left: 35,
            right: 35,
            top: 420,
            child: Transform.scale(scale: ribbon, child: _Ribbon(small: tr('Construit', 'Built'), big: widget.spot.label)),
          ),
      ]),
    );
  }
}

/// Le bandeau de fin.
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.small, required this.big});
  final String small, big;

  @override
  Widget build(BuildContext context) => WoodPanel(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(small, style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, fontSize: 13)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(big, style: Sea.titleStyle.copyWith(fontSize: 22))),
        ]),
      );
}

class _Glow extends CustomPainter {
  _Glow(this.t, this.strength);
  final double t, strength;

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(195, 240);
    final rect = Rect.fromCircle(center: c, radius: 260);
    final p = Paint()
      ..shader = RadialGradient(colors: [const Color(0xFFFFE696).withValues(alpha: strength), const Color(0x00FFE696)]).createShader(rect);
    for (var i = 0; i < 14; i++) {
      canvas.drawArc(rect, t * .25 + i * 2 * pi / 14, pi / 14 * .9, true, p);
    }
  }

  @override
  bool shouldRepaint(_Glow old) => true;
}

/// Une amélioration : le lieu jaillit en haut de l'écran et prend son étoile. Il ne prend aucun toucher : les achats
/// en rafale continuent dessous, et la même île ressaute à chaque niveau.
class UpgradePop {
  static final _data = ValueNotifier<(TownSpot, TownFlag?, String, int)?>(null);
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void show(BuildContext context, TownSpot spot, TownFlag? flag, String label) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _data.value = (spot, flag, label, (_data.value?.$4 ?? 0) + 1);
    if (_entry == null) {
      _entry = OverlayEntry(builder: (_) => const _UpgradeView());
      overlay.insert(_entry!);
    }
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1400), _remove);
  }

  static void _remove() {
    _timer?.cancel();
    _entry?.remove();
    _entry = null;
  }
}

class _UpgradeView extends StatelessWidget {
  const _UpgradeView();

  @override
  Widget build(BuildContext context) => Positioned(
        top: MediaQuery.paddingOf(context).top + 46,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: UpgradePop._data,
            builder: (_, data, _) {
              if (data == null) return const SizedBox.shrink();
              final (spot, flag, label, round) = data;
              return TweenAnimationBuilder<double>(
                key: ValueKey(round),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 600),
                builder: (_, v, _) {
                  final s = wob(v * .6, 15, 5) * .2;
                  return Material(
                    type: MaterialType.transparency,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                        width: 160,
                        height: 150,
                        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                          Positioned.fill(
                            child: Transform(
                              alignment: Alignment.bottomCenter,
                              transform: Matrix4.diagonal3Values(1 - s, 1 + s, 1),
                              child: CustomPaint(painter: SpotPainter(spot, state: SpotState.open, flag: flag)),
                            ),
                          ),
                          Positioned(bottom: -6, child: Transform.scale(scale: backOut(seg(v, .25, .8)), child: const GameIcon('star', size: 38))),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(18), border: Border.all(color: Sea.border, width: 2.5)),
                        child: Text(label, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 15)),
                      ),
                    ]),
                  );
                },
              );
            },
          ),
        ),
      );
}
