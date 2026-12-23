import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Le fanion d'un équipage : dessiné au doigt, ou (les plus anciens) une forme, un symbole et deux couleurs, chacun
/// un numéro de ces tables. Ne jamais retirer ni déplacer une entrée : les fanions déjà faits sont gardés par le serveur.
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

// --- Le dessin ---

/// Couleurs du dessin ; la première est le tissu, celle que pose la gomme. Mêmes valeurs dans server/src/flag.js,
/// où le dessin est gardé : ne rien retirer ni déplacer.
const flagInks = <Color>[
  Color(0xFFFFFDF7),
  Color(0xFF26323F),
  Color(0xFF9AA5AD),
  Color(0xFFD33A2F),
  Color(0xFFFF7A59),
  Color(0xFFFFD166),
  Color(0xFF3DAA5C),
  Color(0xFF20C3B5),
  Color(0xFF2F7BF0),
  Color(0xFF1C3A70),
  Color(0xFF7B4FC9),
  Color(0xFFE84A8A),
  Color(0xFFF4C7A1),
  Color(0xFF8B5A34),
];

/// Largeurs des pinceaux, dans le repère du dessin ([flagDrawWidth] sur [flagDrawHeight]).
const flagBrushes = <double>[3, 7, 14, 30];
const flagDrawWidth = 240, flagDrawHeight = 160;

/// Taille maximale d'un dessin envoyé (même valeur dans server/src/flag.js) : il voyage avec l'équipage.
const flagMaxBytes = 6000;

/// Un trait de pinceau : sa couleur, sa largeur, et ses points (x puis y).
class FlagStroke {
  FlagStroke(this.ink, this.brush, this.points);
  final int ink, brush;
  final List<int> points;

  /// Place qu'il prend dans le dessin envoyé.
  int get bytes => 4 + points.length;
}

/// Un dessin, en texte court : pour chaque trait, couleur, pinceau, nombre de points (2 octets) puis les points.
String encodeFlag(List<FlagStroke> strokes) => base64Encode([
      for (final s in strokes) ...[s.ink, s.brush, (s.points.length ~/ 2) & 255, (s.points.length ~/ 2) >> 8, ...s.points],
    ]);

List<FlagStroke> decodeFlag(String drawing) {
  final Uint8List b;
  try {
    b = base64Decode(drawing);
  } on FormatException {
    return [];
  }
  final strokes = <FlagStroke>[];
  for (var i = 0; i + 4 <= b.length;) {
    final end = i + 4 + 2 * (b[i + 2] + (b[i + 3] << 8));
    if (end > b.length) break;
    strokes.add(FlagStroke(b[i] % flagInks.length, b[i + 1] % flagBrushes.length, b.sublist(i + 4, end)));
    i = end;
  }
  return strokes;
}

/// Les traits, dans le repère du dessin.
void paintStrokes(Canvas canvas, List<FlagStroke> strokes) {
  for (final s in strokes) {
    final p = s.points;
    if (p.length < 2) continue;
    final paint = Paint()
      ..color = flagInks[s.ink]
      ..strokeWidth = flagBrushes[s.brush]
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (p.length == 2) {
      canvas.drawCircle(Offset(p[0].toDouble(), p[1].toDouble()), flagBrushes[s.brush] / 2, paint..style = PaintingStyle.fill);
      continue;
    }
    // Courbes passant par le milieu de chaque segment : le trait reste rond avec peu de points.
    final path = Path()..moveTo(p[0].toDouble(), p[1].toDouble());
    for (var i = 2; i + 3 < p.length; i += 2) {
      path.quadraticBezierTo(p[i].toDouble(), p[i + 1].toDouble(), (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2);
    }
    path.lineTo(p[p.length - 2].toDouble(), p.last.toDouble());
    canvas.drawPath(path, paint);
  }
}

/// Un fanion : un dessin, ou l'ancien assemblage [forme, symbole, fond, devant].
class CrewFlag {
  const CrewFlag.logo(List<int> this.logo) : drawing = null;
  const CrewFlag.drawn(String this.drawing) : logo = null;
  final List<int>? logo;
  final String? drawing;

  /// Ce qui part au serveur.
  Object get wire => drawing ?? logo!;

  @override
  bool operator ==(Object other) => other is CrewFlag && other.drawing == drawing && '${other.logo}' == '$logo';
  @override
  int get hashCode => Object.hash(drawing, '$logo');
}

const defaultFlag = CrewFlag.logo([0, 0, 1, 8]);

/// Un fanion reçu du serveur, ramené à ce que cette version du jeu connaît.
CrewFlag cleanFlag(Object? raw) {
  if (raw is String) return CrewFlag.drawn(raw);
  if (raw is! List || raw.length != 4 || raw.any((n) => n is! num)) return defaultFlag;
  final f = raw.cast<num>();
  return CrewFlag.logo([f[0].toInt() % flagShapes, f[1].toInt() % flagSymbols.length, f[2].toInt() % flagColors.length, f[3].toInt() % flagColors.length]);
}

/// Le fanion de l'équipage du joueur : porté au mât des bateaux, et par la traînée du même nom.
CrewFlag crewFlag = defaultFlag;

/// L'équipage a dessiné son fanion : il flotte alors sur le bateau de chaque membre, quel que soit son skin.
bool crewFlying = false;

(Color, Color) get crewColors => switch (crewFlag.logo) {
      final f? => (flagColors[f[2]], flagColors[f[3]]),
      null => _art(crewFlag.drawing!).colors,
    };

/// Un dessin prêt à afficher : peint une seule fois dans une image, et ses deux couleurs principales.
typedef _Art = ({ui.Image image, ui.ImageShader shader, (Color, Color) colors});

const _sharp = 1.5;
final _arts = <String, _Art>{};
_Art _art(String drawing) => _arts[drawing] ??= () {
      // Peu de fanions différents à l'écran : les plus anciens sont jetés.
      while (_arts.length >= 8) {
        final old = _arts.remove(_arts.keys.first)!;
        old.shader.dispose();
        old.image.dispose();
      }
      final strokes = decodeFlag(drawing);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(_sharp);
      canvas.drawColor(flagInks.first, BlendMode.src);
      paintStrokes(canvas, strokes);
      final picture = recorder.endRecording();
      final image = picture.toImageSync((flagDrawWidth * _sharp).round(), (flagDrawHeight * _sharp).round());
      picture.dispose();
      final used = <int, double>{};
      for (final s in strokes) {
        if (s.ink > 0) used[s.ink] = (used[s.ink] ?? 0) + s.points.length * flagBrushes[s.brush];
      }
      final top = used.keys.toList()..sort((a, b) => used[b]!.compareTo(used[a]!));
      final first = top.isEmpty ? flagColors[1] : flagInks[top[0]];
      final shader = ui.ImageShader(image, TileMode.clamp, TileMode.clamp, Float64List.fromList(const [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
          filterQuality: FilterQuality.medium);
      return (image: image, shader: shader, colors: (first, top.length < 2 ? flagInks.first : flagInks[top[1]]));
    }();

/// Un fanion dessiné est un rectangle, qui ondule par colonnes quand il y a du vent.
void _drawDrawing(Canvas canvas, Size size, String drawing, double Function(double x) sway) {
  final art = _art(drawing), w = size.width, h = size.height;
  const columns = 8;
  final iw = art.image.width.toDouble(), ih = art.image.height.toDouble();
  final points = <Offset>[], texture = <Offset>[];
  for (var i = 0; i <= columns; i++) {
    final x = i / columns;
    points..add(Offset(x * w, sway(x)))..add(Offset(x * w, h + sway(x)));
    texture..add(Offset(x * iw, 0))..add(Offset(x * iw, ih));
  }
  canvas.drawVertices(ui.Vertices(ui.VertexMode.triangleStrip, points, textureCoordinates: texture), BlendMode.srcOver, Paint()..shader = art.shader);
  final edge = Path()..moveTo(0, 0);
  for (var i = 1; i <= columns; i++) {
    edge.lineTo(i / columns * w, sway(i / columns));
  }
  for (var i = columns; i >= 0; i--) {
    edge.lineTo(i / columns * w, h + sway(i / columns));
  }
  canvas.drawPath(edge..close(), _outline(h));
}

Paint _outline(double h) => Paint()
  ..color = const Color(0xFF26323F)
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = max(1, h * 0.045);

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
void drawFlag(Canvas canvas, Offset at, Size size, CrewFlag flag, {double? wind}) {
  final w = size.width, h = size.height;
  double sway(double x) => wind == null ? 0 : sin(wind * 3 - x * 3.2) * h * 0.09 * x;
  if (flag.drawing case final drawing?) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    _drawDrawing(canvas, size, drawing, sway);
    canvas.restore();
    return;
  }
  final [shape, symbol, back, front] = flag.logo!;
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
  canvas.drawPath(path, _outline(h));
  final g = _glyph(symbol, front), cx = switch (shape) { 0 => 0.36, 1 => 0.45, 2 => 0.54, _ => 0.42 };
  final k = h * (shape == 0 ? 0.46 : 0.58) / g.height;
  canvas.translate(w * cx, h * 0.5 + sway(cx));
  canvas.scale(k);
  g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
  canvas.restore();
}

class FlagPicture extends StatelessWidget {
  const FlagPicture(this.flag, {super.key, this.width = 72});
  final CrewFlag flag;
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, width * 0.72), painter: _FlagPainter(flag));
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.flag);
  final CrewFlag flag;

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
