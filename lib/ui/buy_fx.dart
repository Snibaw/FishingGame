import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import 'anims.dart';
import 'theme.dart';

/// La case d'une amélioration qui réagit à chaque achat : elle s'écrase, fait des étincelles et chauffe quand les
/// achats s'enchaînent. En arrivant à [stampAt], un tampon tombe dessus. L'achat lui-même n'attend rien.
class BuyFx extends StatefulWidget {
  const BuyFx(
      {super.key,
      required this.level,
      required this.stampAt,
      required this.stamp,
      required this.child,
      this.sound = true,
      this.soft = false,
      this.inset = const EdgeInsets.only(bottom: 12),
      this.radius = 18});

  final int level;

  /// Niveau où le tampon tombe (0 : jamais).
  final int stampAt;
  final String stamp;
  final Widget child;

  /// Faux quand l'achat a déjà son propre bruit.
  final bool sound;

  /// Version discrète, pour les autres améliorations : sans secousse ni confettis, tampon plus petit.
  final bool soft;

  /// La marge et l'arrondi de la case, pour que la lueur tombe juste.
  final EdgeInsets inset;
  final double radius;

  @override
  State<BuyFx> createState() => _BuyFxState();
}

class _BuyFxState extends State<BuyFx> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _rng = Random();

  /// Secondes depuis le dernier achat et depuis le tampon.
  double _hit = 9, _stamped = 9, _heat = 0;

  static const _stampIn = .12, _stampOut = 1.6;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((now) {
      final dt = min((now - _last).inMicroseconds / 1e6, 1 / 20);
      _last = now;
      setState(() {
        _hit += dt;
        _stamped += dt;
        // La case ne refroidit que lorsque les achats s'arrêtent.
        if (_hit > .2) _heat = max(0, _heat - dt * .7);
      });
      final slam = _stamped - dt < _stampIn && _stamped >= _stampIn;
      if (slam) _slam();
      if (_heat <= 0 && _hit > .6 && _stamped > _stampOut) _ticker.stop();
    });
  }

  @override
  void didUpdateWidget(BuyFx old) {
    super.didUpdateWidget(old);
    if (widget.level <= old.level) return;
    _hit = 0;
    _heat = min(1, _heat + .09);
    if (widget.stampAt > 0 && old.level < widget.stampAt && widget.level >= widget.stampAt) _stamped = 0;
    if (widget.sound) Feel.play(Sfx.clic, volume: .4, rate: 1 + _heat * .9);
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
    final heat = _shown;
    WidgetsBinding.instance.addPostFrameCallback((_) => _burst((s, size) => s.burst(
          Offset(size.width / 2, size.height - (widget.soft ? min(36, size.height / 3) : 36)),
          Bit.spark,
          (widget.soft ? 4 : 6) + (heat * 14).round(),
          v: (widget.soft ? 100 : 140) + heat * 180,
          grav: 260,
          color: heat > .6 ? Sea.coral : Sea.gold,
        )));
  }

  /// La chaleur qu'on voit : en version discrète, elle reste sous les seuils de secousse et de bord corail.
  double get _shown => widget.soft ? _heat * .45 : _heat;

  /// Des éclats placés par rapport à la case.
  void _burst(void Function(Sparks s, Size size) add) {
    if (!mounted) return;
    final rb = context.findRenderObject() as RenderBox?;
    if (rb == null || !rb.hasSize) return;
    Fx.at(context, rb.localToGlobal(Offset.zero), (s, origin) {
      final local = Sparks();
      add(local, rb.size);
      s.take(local, origin);
    });
  }

  void _slam() {
    Feel.play(Sfx.niveau);
    widget.soft ? Feel.medium() : Feel.heavy();
    _burst((s, size) {
      if (widget.soft) return s.burst(Offset(size.width / 2, size.height / 2), Bit.spark, 14, v: 200, grav: 260, color: Sea.gold);
      final c = Offset(size.width / 2, size.height / 2);
      s.confetti(c);
      s.ring(c, 90);
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final heat = _shown;
    final w = wob(_hit, 26, 9) * (widget.soft ? .04 : .07);
    final shake = heat > .75 && !Feel.calmEffects ? Offset(_rng.nextDouble() * 3 - 1.5, _rng.nextDouble() * 2 - 1) : Offset.zero;
    final drop = seg(_stamped, _stampIn, _stampIn + .16);
    final fade = 1 - seg(_stamped, _stampOut - .3, _stampOut);
    return Transform.translate(
      offset: shake,
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(1 + w, 1 / (1 + w), 1),
        transformHitTests: false,
        child: Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
          // La lueur derrière la case.
          Positioned.fill(
            left: widget.inset.left,
            right: widget.inset.right,
            bottom: widget.inset.bottom,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.radius),
                boxShadow: heat > 0 ? [BoxShadow(color: const Color(0xFFFF6E3C).withValues(alpha: heat), blurRadius: 30 * heat)] : null,
              ),
            ),
          ),
          widget.child,
          Positioned.fill(
            left: widget.inset.left,
            right: widget.inset.right,
            bottom: widget.inset.bottom,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(widget.radius),
                  color: const Color(0xFFFF7A2E).withValues(alpha: heat * .13),
                  border: heat > .5 ? Border.all(color: Sea.coral, width: 2.5 + heat * 1.5) : null,
                ),
              ),
            ),
          ),
          if (_stamped >= _stampIn && _stamped < _stampOut)
            Positioned.fill(
              left: widget.inset.left,
              right: widget.inset.right,
              bottom: widget.inset.bottom,
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: drop * fade,
                    child: Transform.rotate(
                      angle: -.2,
                      child: Transform.scale(
                        scale: 3.2 - 2.2 * Curves.easeInCubic.transform(drop),
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: widget.soft ? 12 : 18, vertical: widget.soft ? 3 : 6),
                          decoration: BoxDecoration(
                              color: const Color(0xF0FFFDF7), borderRadius: BorderRadius.circular(10), border: Border.all(color: Sea.coralShadow, width: widget.soft ? 3.5 : 5)),
                          child: Text(widget.stamp,
                              style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: widget.soft ? 24 : 34, height: 1.1)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
