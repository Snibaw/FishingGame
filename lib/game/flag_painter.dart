import 'dart:math';

import 'package:material_ui/material_ui.dart';

/// Le fanion d'un équipage : une forme, un symbole et deux couleurs, chacun un numéro de ces tables.
/// Ne jamais retirer ni déplacer une entrée : les fanions déjà dessinés sont gardés par le serveur.
const flagSymbols = <IconData>[
  Icons.anchor_rounded,
  Icons.phishing_rounded,
  Icons.set_meal_rounded,
  Icons.sailing_rounded,
  Icons.star_rounded,
  Icons.favorite_rounded,
  Icons.bolt_rounded,
  Icons.local_fire_department_rounded,
  Icons.waves_rounded,
  Icons.diamond_rounded,
  Icons.pets_rounded,
  Icons.dark_mode_rounded,
];

const flagColors = <Color>[
  Color(0xFFFF7A59),
  Color(0xFF20C3B5),
  Color(0xFFFFD166),
  Color(0xFF2F7BF0),
  Color(0xFF7B4FC9),
  Color(0xFFE84A8A),
  Color(0xFF3DAA5C),
  Color(0xFF26323F),
  Color(0xFFFFFDF7),
  Color(0xFFD33A2F),
];

const flagShapes = 4;
const defaultFlag = [0, 0, 1, 8];

/// Un fanion reçu du serveur, ramené à ce que cette version du jeu connaît.
List<int> cleanFlag(Object? raw) {
  if (raw is! List || raw.length != 4 || raw.any((n) => n is! num)) return defaultFlag;
  final f = raw.cast<num>();
  return [f[0].toInt() % flagShapes, f[1].toInt() % flagSymbols.length, f[2].toInt() % flagColors.length, f[3].toInt() % flagColors.length];
}

/// Le fanion de l'équipage du joueur : porté au mât des bateaux, et par la traînée du même nom.
List<int> crewFlag = defaultFlag;

/// L'équipage a dessiné son fanion : il flotte alors sur le bateau de chaque membre, quel que soit son skin.
bool crewFlying = false;
(Color, Color) get crewColors => (flagColors[crewFlag[2]], flagColors[crewFlag[3]]);

/// Le symbole ne change qu'avec le fanion : son texte est préparé une fois.
final _glyphs = <int, TextPainter>{};
TextPainter _glyph(int symbol, int color) => _glyphs[symbol * 100 + color] ??= () {
      final icon = flagSymbols[symbol];
      return TextPainter(
        text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, fontSize: 40, color: flagColors[color])),
        textDirection: TextDirection.ltr,
      )..layout();
    }();

/// Fanion accroché par la gauche au point [at]. [wind] : le temps, pour le faire flotter.
void drawFlag(Canvas canvas, Offset at, Size size, List<int> flag, {double? wind}) {
  final [shape, symbol, back, front] = flag;
  final w = size.width, h = size.height;
  double sway(double x) => wind == null ? 0 : sin(wind * 3 - x * 3.2) * h * 0.09 * x;
  final path = Path()..moveTo(0, 0);
  void edge(double y, {bool backwards = false, double to = 1}) {
    for (var i = 1; i <= 6; i++) {
      final x = (backwards ? 1 - i / 6 : i / 6) * to;
      path.lineTo(x * w, y * h + sway(x));
    }
  }

  switch (shape) {
    case 0: // Triangle.
      path
        ..lineTo(w, h * 0.5 + sway(1))
        ..lineTo(0, h);
    case 1: // Queue d'aronde.
      edge(0);
      path
        ..lineTo(w * 0.74, h * 0.5 + sway(0.74))
        ..lineTo(w, h + sway(1));
      edge(1, backwards: true);
    case 2: // Pavillon.
      edge(0);
      path.lineTo(w, h + sway(1));
      edge(1, backwards: true);
    default: // Flamme : large au mât, étroite au bout.
      path
        ..lineTo(w, h * 0.28 + sway(1))
        ..lineTo(w, h * 0.72 + sway(1))
        ..lineTo(0, h);
  }
  path.close();
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.drawPath(path, Paint()..color = flagColors[back]);
  // Une bande à la seconde couleur le long du mât, puis le symbole.
  canvas.save();
  canvas.clipPath(path);
  canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.1, h), Paint()..color = flagColors[front]);
  canvas.restore();
  canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF26323F)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = max(1, h * 0.045));
  final g = _glyph(symbol, front), cx = switch (shape) { 0 => 0.36, 1 => 0.45, 2 => 0.54, _ => 0.42 };
  final k = h * (shape == 0 ? 0.46 : 0.58) / g.height;
  canvas.translate(w * cx, h * 0.5 + sway(cx));
  canvas.scale(k);
  g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
  canvas.restore();
}

class FlagPicture extends StatelessWidget {
  const FlagPicture(this.flag, {super.key, this.width = 72});
  final List<int> flag;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, width * 0.72), painter: _FlagPainter(flag));
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.flag);
  final List<int> flag;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(Offset(3, 1), Offset(3, size.height), Paint()
      ..color = const Color(0xFF6B5344)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round);
    drawFlag(canvas, const Offset(5, 3), Size(size.width - 8, size.height * 0.82), flag);
  }

  @override
  bool shouldRepaint(_FlagPainter old) => old.flag != flag;
}
