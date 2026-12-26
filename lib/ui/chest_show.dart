import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'anims.dart';
import 'theme.dart';

/// Une récompense qui sort du coffre : son dessin et son intitulé.
typedef ChestItem = (Widget icon, String label);

/// L'ouverture d'un coffre reçu (cadeau, message, équipage, route, bestiaire…). Il attend qu'on le touche, tremble,
/// éclate, et ce qu'il contient en jaillit. Les vrais coffres pêchés en plongée gardent leur ouverture.
class ChestShow extends StatefulWidget {
  const ChestShow({
    super.key,
    required this.title,
    required this.gains,
    required this.items,
    required this.big,
    required this.chest,
    this.notes = const [],
    this.fly = true,
  });

  final String title;

  /// Monnaies gagnées (déjà dans la partie).
  final Map<String, int> gains;
  final List<ChestItem> items;
  final bool big;

  /// Dessin d'un coffre particulier (englouti) ; null : le coffre de bois, ou le gros coffre.
  final Widget? chest;
  final List<String> notes;

  /// Vrai : les compteurs montent quand les pièces arrivent. Faux : l'appelant s'en charge.
  final bool fly;

  @override
  State<ChestShow> createState() => _ChestShowState();
}

class _ChestShowState extends State<ChestShow> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 30))..addListener(_tick);
  final _sparks = Sparks();
  final _chestKey = GlobalKey();
  double _now = 0, _last = 0;

  /// Moment du toucher et de l'éclatement (null : pas encore).
  double? _opened;
  bool _burst = false;
  int _thuds = 0;

  /// Les monnaies qui voleront vers les compteurs, gardées de côté jusque-là.
  late final Map<String, int> _flying = {
    if (widget.fly)
      for (final g in widget.gains.entries)
        if (g.value > 0 && Wallet.targets.containsKey(g.key)) g.key: g.value
  };
  bool _held = false, _flown = false;

  double get _shaking => widget.big ? .95 : .45;

  @override
  void initState() {
    super.initState();
    _c.repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Wallet.hold(_flying);
      _held = true;
    });
  }

  @override
  void dispose() {
    _c.dispose();
    if (_held && !_flown) {
      final left = Map<String, int>.of(_flying);
      WidgetsBinding.instance.addPostFrameCallback((_) => Wallet.release(left));
    }
    super.dispose();
  }

  void _tick() {
    final elapsed = (_c.lastElapsedDuration?.inMicroseconds ?? 0) / 1e6;
    final dt = (elapsed - _last).clamp(0.0, .05);
    _last = elapsed;
    _now += dt;
    _sparks.step(dt);
    final at = _opened;
    if (at == null) return;
    final k = _now - at;
    // Les grands jours, il se fait désirer : trois coups de plus en plus aigus.
    if (widget.big && _thuds < 3 && k >= .25 + _thuds * .22) {
      Feel.play(Sfx.rebond, rate: 1 + _thuds * .25);
      Feel.light();
      _thuds++;
    }
    if (!_burst && k >= _shaking) _open();
  }

  void _open() {
    _burst = true;
    Feel.play(widget.big ? Sfx.legendaire : Sfx.coffre);
    Feel.heavy();
    final rb = _chestKey.currentContext?.findRenderObject() as RenderBox?;
    final own = context.findRenderObject() as RenderBox?;
    if (rb == null || own == null || !rb.hasSize) return;
    final global = rb.localToGlobal(rb.size.center(Offset.zero));
    final c = own.globalToLocal(global);
    _sparks.burst(c, Bit.spark, widget.big ? 70 : 24, v: widget.big ? 380 : 220, size: widget.big ? 10 : 7, grav: 260);
    if (widget.big) _sparks.confetti(c, 110);
    if (_flying.isNotEmpty) {
      _flown = true;
      Wallet.fly(context, global, _flying);
    }
  }

  void _tap() {
    final at = _opened;
    if (at == null) {
      Feel.play(Sfx.rebond, rate: .8);
      Feel.medium();
      _opened = _now;
    } else if (!_burst) {
      // Un deuxième toucher n'attend pas la fin du tremblement.
      _open();
      _opened = _now - _shaking;
    } else if (_now - at - _shaking > .25) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: AnimatedBuilder(animation: _c, builder: (context, _) => _frame(context)),
      );

  Widget _frame(BuildContext context) {
    final big = widget.big;
    final k = _opened == null ? -1.0 : _now - _opened!;
    final d = _shaking;
    final out = _burst ? max(0.0, k - d) : 0.0;
    var rot = 0.0, sx = 1.0, sy = 1.0, dy = 0.0;
    if (k < 0) {
      // Fermé, il appelle : un petit frétillement et un saut.
      final c = _now % 1.4;
      rot = c < .5 ? sin(c * 38) * .07 * (1 - c * 2) : 0;
      dy = -max(0.0, sin(c / 1.4 * 2 * pi)) * 8;
    } else if (!_burst) {
      final q = (k / d).clamp(0.0, 1.0);
      rot = sin(k * 45) * (.05 + q * .13);
      sx = 1 + q * .18;
      sy = 1 - q * .22;
    } else {
      final s = wob(out, 17, 5) * .3;
      sx = 1 - s;
      sy = 1 + s;
    }
    final size = big ? 210.0 : 160.0;
    final glow = k < 0 ? (big ? .5 : 0.0) : (_burst ? 1.0 : seg(k, 0, d));
    return Material(
      color: Color.fromRGBO(2, 26, 51, big ? .86 : .78),
      child: Stack(children: [
        if (glow > 0)
          Positioned.fill(
            child: CustomPaint(painter: _Rays(_now, big ? Sea.gold : const Color(0xFFFFE9B0), glow)),
          ),
        Positioned.fill(
          child: SafeArea(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 390,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(widget.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'serif', color: big ? Sea.gold : Colors.white, fontSize: big ? 27 : 24, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(height: 16),
                    // La place des récompenses est gardée dès le début : le coffre ne bouge pas.
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 130),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(alignment: WrapAlignment.center, runAlignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
                          for (final (i, item) in widget.items.indexed) _item(item, _burst ? seg(out, .08 + i * .14, .45 + i * .14) : 0),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: size * 1.1,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Transform.translate(
                          offset: Offset(0, dy),
                          child: Transform.rotate(
                            angle: rot,
                            alignment: Alignment.bottomCenter,
                            child: Transform(
                              alignment: Alignment.bottomCenter,
                              transform: Matrix4.diagonal3Values(sx, sy, 1),
                              child: SizedBox(
                                key: _chestKey,
                                width: size,
                                child: widget.chest ??
                                    Image.asset('assets/sprites/decor/5_${big ? 'groscoffre' : 'coffre'}.webp', width: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (k < 0)
                      Text(tr('Touche le coffre', 'Tap the chest'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                    for (final n in widget.notes)
                      Opacity(
                        opacity: seg(out, .1, .4),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 3, 20, 3),
                          child: Text(n, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const WalletLayer(),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: SparksPainter(_sparks)))),
        if (_burst && out < .25 && !Feel.calmEffects)
          Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Colors.white.withValues(alpha: 1 - out / .25)))),
      ]),
    );
  }

  Widget _item(ChestItem item, double q) {
    final grow = q <= 0 ? 0.0 : backOut(q);
    return Transform.translate(
      offset: Offset(0, 90 * (1 - grow)),
      child: Transform.scale(
        scale: grow,
        child: Container(
          constraints: const BoxConstraints(minWidth: 92, maxWidth: 170),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(16), border: Border.all(color: Sea.border, width: 3)),
          child: IntrinsicWidth(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              item.$1,
              const SizedBox(height: 4),
              Text(item.$2, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15, height: 1.15)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Les rayons qui tournent derrière le coffre.
class _Rays extends CustomPainter {
  _Rays(this.t, this.color, this.strength);
  final double t, strength;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * .55), r = size.width * .85;
    final p = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: .7 * strength), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r));
    const n = 12;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), t * .3 + i * 2 * pi / n, pi / n * .9, true, p);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => true;
}
