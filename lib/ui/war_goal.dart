import 'package:material_ui/material_ui.dart';

import '../data/abordage.dart';
import '../lang.dart';
import 'portrait.dart' show gameText;
import 'theme.dart';

/// La carte d'avant la plongée : une image et une phrase disent le but du défi. Rend vrai pour plonger.
Future<bool> showWarGoal(BuildContext context, WarChallenge c) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(c.label, style: gameText(25, Sea.title))),
            const SizedBox(height: 10),
            _Scene(c),
            const SizedBox(height: 10),
            Text(c.how, textAlign: TextAlign.center, style: gameText(20, Sea.ink, height: 1.25)),
            const SizedBox(height: 12),
            RopeButton(label: tr('C\'est parti', 'Let\'s go'), height: 56, fontSize: 21, onTap: () => Navigator.pop(d, true)),
          ]),
        ),
      ),
    ) ??
    false;

/// Le dessin du défi, avec les images du jeu, sur un cadre de 300 × 260.
class _Scene extends StatelessWidget {
  const _Scene(this.c);
  final WarChallenge c;

  static Widget _at(double x, double y, double width, Widget child) => Positioned(left: x, top: y, width: width, child: child);
  static Widget _sprite(double x, double y, double width, String path) =>
      _at(x, y, width, Image.asset('assets/sprites/$path.webp', filterQuality: FilterQuality.medium));
  static Widget _hook(double x, double y) => _sprite(x, y, 44, 'hooks/or');

  static Widget _no(double x, double y) => _at(
      x,
      y,
      34,
      Container(
        height: 34,
        decoration: BoxDecoration(color: Sea.coralShadow, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
        child: const Icon(Icons.close_rounded, size: 20, color: Colors.white),
      ));

  /// Un hameçon au bout de son fil (le fil arrive sur l'anneau, aux trois quarts de l'image), les poissons à éviter.
  List<Widget> _depth() => [
        const Positioned(left: 150, top: 0, width: 3, height: 85, child: ColoredBox(color: Sea.cream)),
        _hook(118, 82),
        const Positioned(left: 208, top: 40, width: 40, height: 190, child: CustomPaint(painter: _Arrow())),
        _sprite(30, 110, 70, 'fish/sardine'),
        _no(82, 92),
        _sprite(52, 196, 80, 'fish/dorade'),
        _no(116, 182),
      ];

  List<Widget> _scene() => switch (c.goal) {
        WarGoal.depth => [
            ..._depth(),
            if (c.sinker > 1)
              _at(
                  16,
                  14,
                  70,
                  Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Sea.gold, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white, width: 3)),
                    child: Text('×2', style: gameText(28, Sea.rareShadow)),
                  )),
          ],
        WarGoal.catches => [
            for (var i = 0; i <= c.hooks; i++)
              c.air < 1 ? _hook(60.0 + (i % 3) * 84, 24.0 + (i ~/ 3) * 92) : _hook(34.0 + (i % 4) * 72, 40.0 + (i ~/ 4) * 92),
            if (c.air < 1) ...[
              _at(34, 208, 40, Image.asset('assets/ui/icons/poumons.webp')),
              Positioned(
                left: 86,
                top: 219,
                width: 200,
                height: 20,
                child: Container(
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(color: Sea.barBack, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 2)),
                  child: FractionallySizedBox(
                      widthFactor: 0.35,
                      heightFactor: 1,
                      child: DecoratedBox(decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(10)))),
                ),
              ),
            ] else ...[
              _sprite(24, 82, 62, 'fish/sardine'),
              _sprite(100, 80, 62, 'fish/dorade'),
              _sprite(172, 82, 56, 'fish/poisson_clown'),
              _sprite(232, 176, 62, 'fish/thon'),
            ],
          ],
        WarGoal.rare => [
            _sprite(14, 60, 140, 'fish/coelacanthe'),
            _sprite(170, 40, 120, 'fish/raie_manta'),
            _sprite(105, 140, 90, 'fish/poisson_lune'),
            _at(40, 180, 40, Image.asset('assets/ui/icons/star.webp')),
            _at(238, 165, 40, Image.asset('assets/ui/icons/star.webp')),
          ],
        WarGoal.boss => [
            _sprite(50, 30, 200, 'fish/${c.boss}'),
            _at(114, 158, 72, const Icon(Icons.timer_rounded, size: 72, color: Sea.gold)),
          ],
      };

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 300,
            height: 260,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: c.light < 1 ? const [Color(0xFF123A55), Color(0xFF02080F)] : const [Color(0xFF7FCBE0), Color(0xFF0D4A6B)],
              ),
            ),
            child: Stack(children: _scene()),
          ),
        ),
      );
}

class _Arrow extends CustomPainter {
  const _Arrow();

  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(14, 2)
      ..lineTo(26, 2)
      ..lineTo(26, s.height - 28)
      ..lineTo(38, s.height - 28)
      ..lineTo(20, s.height - 2)
      ..lineTo(2, s.height - 28)
      ..lineTo(14, s.height - 28)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = Sea.gold)
      ..drawPath(
          path,
          Paint()
            ..color = Sea.rareShadow
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Arrow old) => false;
}
