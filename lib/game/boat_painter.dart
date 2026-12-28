import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart' show BuildContext, CustomPaint, CustomPainter, StatelessWidget, Widget;

import '../data/crew.dart';
import '../data/endgame.dart' show RodSkin;
import 'flag_painter.dart' show crewFlag, crewFlying, drawFlag;
import 'sprites.dart';

/// Largeur à l'écran du bateau dessiné à partir de l'image.
const double boatSpriteWidth = 270;

/// Les bateaux au dessin plus massif que les autres, ramenés à la même allure sur l'eau.
const _boatSizes = <String, double>{'ramen': .78, 'requin': .9, 'chat': .92, 'loutre': .92, 'capybara': .92};

double _boatWidth(String boat) => boatSpriteWidth * (_boatSizes[boat] ?? 1);

/// Habillage porté par le bateau (nom de BoatSkin). Sans image, le bateau garde son dessin habituel.
String boatSkinName = 'classique';

/// Équipiers connectés, assis sur le bateau : leur personnage et ce qu'ils font. Trois au plus.
List<({String character, MateDoing doing})> boatMates = const [];

/// Marin porté (nom de CharSkin) ; « marin » garde celui du bateau.
String charSkinName = 'marin';

/// Canne portée (nom de RodSkin).
String rodSkinName = 'classique';

/// Places choisies dans « Déplacer les personnages », par bateau : moi puis les trois équipiers, en pixels de l'image
/// du bateau (le dessus de leur caisse). Une place absente ou vide reste celle d'origine.
Map<String, List<Offset?>> boatPlaces = {};

Offset? _placed(String boat, int slot, List<Offset?>? places) => (places ?? boatPlaces[boat])?.elementAtOrNull(slot);

/// La place d'origine sur [boat] : [slot] 0, c'est moi ; 1 à 3, les équipiers.
Offset defaultPlace(String boat, int slot) {
  if (slot > 0) return _defaultMateSeat(boat, slot - 1);
  final mark = Sprites.boatMarks[boat]!;
  // Les caisses dessinées sur certains bateaux sont un peu décalées par rapport à leur repère.
  return mark.seat + Offset(mark.shift, 0);
}

/// De combien le bout de la canne plie (pixels de l'écran), le temps de la scène où la prise arrive.
double rodBend = 0;

/// Dessine la canne [rod] derrière un marin dont le poing est en [grip] et le bout de canne en [tip].
void drawRod(Canvas canvas, String rod, Offset grip, Offset tip) {
  final r = Sprites.rods[rod] ?? Sprites.rods['classique'];
  if (r == null) return;
  final from = r.tip - r.grip, to = tip - grip;
  canvas.save();
  canvas.translate(grip.dx, grip.dy);
  canvas.rotate(to.direction);
  final k = to.distance / from.distance;
  canvas.scale(k);
  final paint = Paint()..filterQuality = FilterQuality.medium;
  if (rodBend == 0) {
    canvas.rotate(-from.direction);
    canvas.drawImage(r.image, -r.grip, paint);
  } else {
    // La canne en tranches, chacune un peu plus basse vers le bout.
    const n = 26;
    final length = from.distance, sag = rodBend / (_boatWidth(_wornName) / (boatImage(_wornName)?.width ?? boatSpriteWidth)) / k;
    for (var i = -3; i < n; i++) {
      final a = i / n * length, q = (i / n).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(0, sag * q * q);
      canvas.clipRect(Rect.fromLTWH(a, -length, length / n + 1.5, length * 2));
      canvas.rotate(-from.direction);
      canvas.drawImage(r.image, -r.grip, paint);
      canvas.restore();
    }
  }
  canvas.restore();
}

/// Les marins d'origine, assis sur une caisse.
const _oldSailors = ['classique', 'pirate', 'banquise', 'volcan', 'astral'];

/// Qui est assis sur [boat] quand le joueur a choisi [char].
String boatSailor(String boat, String char) => char != 'marin' ? char : (_oldSailors.contains(boat) ? boat : 'classique');

/// Les marins des skins en buste : la place du corps dans leur image (assets/sprites/persos), et la taille
/// de celle-ci. C'est ainsi qu'un équipier se montre, sur le bateau comme dans les menus.
const sailorBodies = <String, (Rect, Size)>{
  'ado': (Rect.fromLTRB(1, 142, 146, 352), Size(418, 352)),
  'astral': (Rect.fromLTRB(3, 120, 180, 381), Size(405, 384)),
  'astronaute': (Rect.fromLTRB(0, 134, 163, 353), Size(417, 353)),
  'banquise': (Rect.fromLTRB(2, 147, 161, 384), Size(399, 386)),
  'classique': (Rect.fromLTRB(1, 152, 132, 351), Size(371, 353)),
  'manchot': (Rect.fromLTRB(1, 147, 141, 352), Size(418, 353)),
  'loutre': (Rect.fromLTRB(1, 152, 179, 352), Size(418, 353)),
  'grenouille': (Rect.fromLTRB(1, 152, 148, 352), Size(418, 353)),
  'chevalier': (Rect.fromLTRB(1, 120, 188, 352), Size(418, 353)),
  'ninja': (Rect.fromLTRB(1, 127, 167, 352), Size(418, 353)),
  'bucheronne': (Rect.fromLTRB(1, 130, 174, 352), Size(418, 353)),
  'surfeur': (Rect.fromLTRB(1, 140, 141, 352), Size(418, 353)),
  'fillette': (Rect.fromLTRB(1, 157, 181, 352), Size(418, 353)),
  'apneiste': (Rect.fromLTRB(1, 132, 164, 352), Size(418, 353)),
  'championne': (Rect.fromLTRB(1, 120, 171, 352), Size(418, 353)),
  'cire': (Rect.fromLTRB(1, 137, 159, 352), Size(418, 353)),
  'chat': (Rect.fromLTRB(1, 144, 178, 352), Size(418, 353)),
  'robot': (Rect.fromLTRB(1, 130, 136, 352), Size(418, 353)),
  'cuisinier': (Rect.fromLTRB(1, 123, 152, 352), Size(417, 353)),
  'forbanne': (Rect.fromLTRB(5, 146, 150, 351), Size(417, 352)),
  'grandMere': (Rect.fromLTRB(1, 153, 146, 352), Size(416, 352)),
  'pirate': (Rect.fromLTRB(4, 144, 159, 374), Size(406, 376)),
  'scaphandrier': (Rect.fromLTRB(1, 134, 163, 353), Size(418, 353)),
  'squelette': (Rect.fromLTRB(3, 133, 152, 351), Size(419, 354)),
  'viking': (Rect.fromLTRB(3, 135, 179, 351), Size(417, 351)),
  'volcan': (Rect.fromLTRB(6, 140, 174, 378), Size(398, 381)),
  'sirene': (Rect.fromLTRB(1, 130, 170, 352), Size(418, 353)),
  'chasseuse': (Rect.fromLTRB(1, 132, 175, 352), Size(418, 353)),
  'gardienne': (Rect.fromLTRB(1, 113, 193, 352), Size(418, 353)),
  'visiteur': (Rect.fromLTRB(1, 129, 161, 352), Size(418, 353)),
  'atlante': (Rect.fromLTRB(1, 122, 170, 352), Size(418, 353)),
  'roi': (Rect.fromLTRB(1, 111, 209, 352), Size(418, 353)),
  'maudit': (Rect.fromLTRB(1, 116, 228, 352), Size(418, 353)),
  'guerrier': (Rect.fromLTRB(1, 132, 219, 352), Size(418, 353)),
  'samourai': (Rect.fromLTRB(1, 139, 197, 352), Size(418, 353)),
  'glace': (Rect.fromLTRB(1, 124, 246, 352), Size(418, 353)),
  'beta': (Rect.fromLTRB(1, 127, 166, 352), Size(418, 353)),
  'numeroUn': (Rect.fromLTRB(1, 102, 197, 352), Size(418, 353)),
};

/// Le marin qu'on voit chez un joueur, d'après son bateau et son marin (noms de skins reçus du serveur).
String wornSailor(Object? boat, Object? char) {
  final name = char is String && char != 'marin' && sailorBodies.containsKey(char) ? char : boatSailor(boat is String ? boat : 'classique', 'marin');
  return sailorBodies.containsKey(name) ? name : 'classique';
}

/// La canne qu'on voit chez un joueur (noms reçus du serveur). Un jeu pas encore à jour n'en envoie pas : chaque vieux
/// marin tenait alors la sienne.
String wornRod(Object? rod, Object? boat, Object? char) {
  if (rod is String && RodSkin.values.any((s) => s.name == rod)) return rod;
  final sailor = wornSailor(boat, char);
  return RodSkin.values.any((s) => s.name == sailor) ? sailor : 'classique';
}

Image? boatImage(String boat) => boat == 'classique' ? Sprites.boat : Sprites.boats['skin_$boat'];

/// Place du bateau et de son marin dans le repère de l'image du bateau, canne comprise.
Rect boatArtBounds(String boat, String char) {
  final img = boatImage(boat), mark = Sprites.boatMarks[boat], p = Sprites.persos[boatSailor(boat, char)];
  if (img == null) return Rect.zero;
  final hull = Offset.zero & Size(img.width.toDouble(), img.height.toDouble());
  if (mark == null || p == null) return hull;
  return hull.expandToInclude(_sailorAt(boat, boatSailor(boat, char)) & Size(p.image.width.toDouble(), p.image.height.toDouble()));
}

/// Coin du dessin du marin dans le repère du bateau : son dessous de fesses tombe sur la caisse.
Offset _sailorAt(String boat, String name, [List<Offset?>? places]) =>
    (_placed(boat, 0, places) ?? defaultPlace(boat, 0)) - Sprites.persos[name]!.seat;

/// Le marin seul (et sa caisse s'il en faut une), dans le repère de l'image du bateau.
void _drawSailor(Canvas canvas, String boat, String char, String rod, [List<Offset?>? places]) {
  final mark = Sprites.boatMarks[boat], name = boatSailor(boat, char), p = Sprites.persos[name];
  if (mark == null || p == null) return;
  final paint = Paint()..filterQuality = FilterQuality.medium;
  // Déplacé, il quitte la caisse dessinée sur le bateau : il lui faut la sienne.
  final moved = _placed(boat, 0, places);
  if ((!mark.crate || moved != null) && Sprites.crate != null) {
    canvas.drawImage(Sprites.crate!, (moved ?? mark.seat) + const Offset(-42, -2), paint);
  }
  final at = _sailorAt(boat, name, places);
  drawRod(canvas, rod, at + p.grip, at + p.tip);
  canvas.drawImage(p.image, at, paint);
}

/// Le devant du bateau, redessiné par-dessus ceux qui sont à bord : ils sont dans le bateau, pas devant.
void _drawFront(Canvas canvas, String boat) {
  final img = boatImage(boat), front = Sprites.boatMarks[boat]?.front;
  if (img == null || front == null) return;
  canvas.save();
  canvas.clipPath(front);
  canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
}

/// Le Souverain scintille : trois éclats brefs, l'un après l'autre, sur ses ors (repère de l'image du bateau).
void _drawGleams(Canvas canvas, String boat, double time) {
  if (boat != 'souverain') return;
  const spots = [Offset(452, 34), Offset(82, 236), Offset(452, 250)];
  for (var i = 0; i < spots.length; i++) {
    final t = (time * 0.4 + i / spots.length) % 1;
    if (t > 0.25) continue;
    final k = sin(t / 0.25 * pi), r = 30 * k;
    final star = Path()..moveTo(0, -r);
    for (var j = 1; j <= 4; j++) {
      final a = j * pi / 2;
      star.quadraticBezierTo(0, 0, sin(a) * r, -cos(a) * r);
    }
    canvas.drawPath(star.shift(spots[i]), Paint()..color = Color.fromRGBO(255, 246, 204, k));
  }
}

/// Bateau et marin, dans le repère de l'image du bateau.
void paintBoatArt(Canvas canvas, String boat, String char, {String? rod}) {
  final img = boatImage(boat);
  if (img == null) return;
  canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  _drawSailor(canvas, boat, char, rod ?? rodSkinName);
  _drawFront(canvas, boat);
}

/// Le bateau avec ses quatre personnages aux places [places], pour la page qui les déplace.
void paintCrewedBoat(Canvas canvas, String boat, String char, List<Offset?> places, List<({String character, MateDoing doing})> mates) {
  final img = boatImage(boat);
  if (img == null) return;
  canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  _drawMates(canvas, boat, mates, 0, places);
  _drawSailor(canvas, boat, char, rodSkinName, places);
  _drawFront(canvas, boat);
}

/// Les navires d'équipage gardent un fanion au mât même après avoir quitté l'équipage ; les autres, seulement dedans.
Offset? _mastOf(String boat) => crewFlying || boat == 'equipage' || boat == 'amiral' ? Sprites.flagMarks[boat] : null;

/// Le bateau d'un joueur à flot, entier : coque, fanion, marin et sa canne. [c] est le centre de l'image à la ligne
/// de flottaison ; le tout tient dans [maxWidth]. Renvoie le bout de la canne, d'où part le fil (null sans image).
Offset? paintBoatAfloat(Canvas canvas, String boat, String char, Offset c, double maxWidth, {double tilt = 0, double? wind, String? rod}) {
  final shown = boatImage(boat) == null ? 'classique' : boat;
  final img = boatImage(shown), mark = Sprites.boatMarks[shown], p = Sprites.persos[boatSailor(shown, char)];
  if (img == null || mark == null) return null;
  final box = boatArtBounds(shown, char);
  final k = min(_boatWidth(shown) * 1.2 / img.width, maxWidth / box.width);
  // Centré sur tout le dessin, pour que la canne ne sorte pas de l'écran.
  final origin = Offset(box.center.dx, mark.waterline);
  final tip = ((p == null ? mark.seat : _sailorAt(shown, boatSailor(shown, char)) + p.tip) - origin) * k;
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(tilt);
  canvas.scale(k);
  canvas.translate(-origin.dx, -origin.dy);
  canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  final mast = _mastOf(shown);
  if (mast != null) drawFlag(canvas, mast, const Size(118, 78), crewFlag, wind: wind ?? 1);
  _drawSailor(canvas, shown, char, rod ?? rodSkinName);
  _drawFront(canvas, shown);
  if (wind != null) _drawGleams(canvas, shown, wind);
  canvas.restore();
  return c + Offset(tip.dx * cos(tilt) - tip.dy * sin(tilt), tip.dx * sin(tilt) + tip.dy * cos(tilt));
}

/// Le marin seul, entier, assis sur sa caisse, pour les menus.
class SailorArt extends StatelessWidget {
  SailorArt(this.name, {super.key, String? rod}) : rod = rod ?? rodSkinName;
  final String name, rod;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _SailorArtPainter(name, rod));
}

class _SailorArtPainter extends CustomPainter {
  const _SailorArtPainter(this.name, this.rod);
  final String name, rod;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Sprites.persos[name], crate = Sprites.crate;
    if (p == null) return;
    final body = Offset.zero & Size(p.image.width.toDouble(), p.image.height.toDouble());
    // La caisse est à la même place que sur un bateau.
    final at = crate == null ? Rect.zero : (p.seat + const Offset(-42, -2)) & Size(crate.width.toDouble(), crate.height.toDouble());
    final box = crate == null ? body : body.expandToInclude(at);
    final k = min(size.width / box.width, size.height / box.height);
    canvas.translate((size.width - box.width * k) / 2, (size.height - box.height * k) / 2);
    canvas.scale(k);
    canvas.translate(-box.left, -box.top);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (crate != null) canvas.drawImageRect(crate, Offset.zero & Size(crate.width.toDouble(), crate.height.toDouble()), at, paint);
    drawRod(canvas, rod, p.grip, p.tip);
    canvas.drawImage(p.image, Offset.zero, paint);
  }

  @override
  bool shouldRepaint(_SailorArtPainter old) => old.name != name || old.rod != rod;
}

/// Une canne seule, pour les menus.
class RodArt extends StatelessWidget {
  const RodArt(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _RodArtPainter(name));
}

class _RodArtPainter extends CustomPainter {
  const _RodArtPainter(this.name);
  final String name;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Sprites.rods[name];
    if (r == null) return;
    final w = r.image.width.toDouble(), h = r.image.height.toDouble();
    final k = min(size.width / w, size.height / h);
    canvas.translate((size.width - w * k) / 2, (size.height - h * k) / 2);
    canvas.scale(k);
    canvas.drawImage(r.image, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_RodArtPainter old) => true;
}

/// Vignette d'un bateau et de son marin, pour les menus.
class BoatArt extends StatelessWidget {
  const BoatArt(this.boat, {super.key, this.char = 'marin', this.rod});
  final String boat, char;

  /// Sa canne ; sans elle, la mienne.
  final String? rod;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _BoatArtPainter(boat, char, rod ?? rodSkinName));
}

class _BoatArtPainter extends CustomPainter {
  const _BoatArtPainter(this.boat, this.char, this.rod);
  final String boat, char, rod;

  @override
  void paint(Canvas canvas, Size size) {
    // Un skin pas encore chargé laisse voir le chalutier.
    final shown = boatImage(boat) == null ? 'classique' : boat;
    final box = boatArtBounds(shown, char);
    if (box.isEmpty) return;
    final k = min(size.width / box.width, size.height / box.height);
    canvas.translate((size.width - box.width * k) / 2, (size.height - box.height * k) / 2);
    canvas.scale(k);
    canvas.translate(-box.left, -box.top);
    paintBoatArt(canvas, shown, char, rod: rod);
  }

  @override
  bool shouldRepaint(_BoatArtPainter old) => true;
}

/// Places à bord : deux à la poupe, une à la proue. L'abscisse des fesses, puis le bout de la canne, dans un bateau de
/// 900 de large ; les hauteurs viennent du bord du bateau porté.
const _seats = [
  (192.0, Offset(-34, 262)),
  (792.0, Offset(985, 300)),
  (74.0, Offset(4, 300)),
];
const _bustHeight = 185.0;

/// Bateaux dont le bord (à la poupe, à la proue) ne se déduit pas de leur repère.
const _gunwales = <String, (double, double)>{'sousmarin': (345, 355), 'viking': (344, 336), 'arene': (528, 510)};

/// Hauteur du bord de [boat], à la poupe et à la proue.
(double, double) _gunwale(String boat) {
  final fixed = _gunwales[boat];
  if (fixed != null) return fixed;
  final mark = Sprites.boatMarks[boat];
  if (mark != null && mark.rim.isNotEmpty) return (mark.rim.first.dy, mark.rim.first.dy - 40);
  final shift = (mark?.deck ?? 368) - 368;
  return (418 + shift, 378 + shift);
}

/// Dessus de la caisse de l'équipier numéro [i] : un peu au-dessus du bord, pour que le bas de la caisse passe derrière.
Offset _defaultMateSeat(String boat, int i) => _mateSpots[boat]?[i] ?? _plainMateSeat(boat, i);

/// Bateaux à la forme à part (mâchoire, koï…) : le dessus des trois caisses des équipiers, posées à la main.
const _mateSpots = <String, List<Offset>>{
  'beta': [Offset(225, 544), Offset(345, 552), Offset(105, 518)],
  'abordage': [Offset(215, 462), Offset(330, 462), Offset(100, 462)],
  'compagnons': [Offset(190, 368), Offset(765, 366), Offset(80, 364)],
  'machoire': [Offset(215, 372), Offset(340, 406), Offset(95, 322)],
  'ivoire': [Offset(200, 346), Offset(400, 386), Offset(95, 300)],
  'portFlottant': [Offset(200, 390), Offset(440, 402), Offset(80, 386)],
  'koi': [Offset(268, 256), Offset(372, 273), Offset(178, 214)],
  'souverain': [Offset(285, 420), Offset(400, 430), Offset(172, 374)],
  'maudit': [Offset(230, 478), Offset(345, 505), Offset(110, 440)],
  'guerrier': [Offset(265, 495), Offset(375, 505), Offset(140, 480)],
  'samourai': [Offset(270, 480), Offset(375, 495), Offset(130, 465)],
  'glace': [Offset(230, 470), Offset(310, 478), Offset(110, 440)],
  'chat': [Offset(230, 262), Offset(480, 392), Offset(105, 440)],
  'loutre': [Offset(220, 225), Offset(320, 232), Offset(105, 300)],
  'capybara': [Offset(200, 335), Offset(305, 345), Offset(95, 310)],
  'requin': [Offset(300, 405), Offset(190, 392), Offset(105, 420)],
  'ramen': [Offset(230, 540), Offset(690, 525), Offset(110, 505)],
};

Offset _plainMateSeat(String boat, int i) {
  final (stern, bow) = _gunwale(boat);
  // Le sous-marin n'a que son hélice tout à l'arrière : on s'y serre vers la tourelle.
  final x = boat == 'sousmarin' && i != 1 ? (i == 0 ? 268.0 : 150.0) : _seats[i].$1;
  return Offset(x, i == 1 ? bow - 24 : stern - 26);
}

Offset _mateSeat(String boat, int i, [List<Offset?>? places]) => _placed(boat, i + 1, places) ?? _defaultMateSeat(boat, i);

/// Milieu du visage de l'équipier numéro [i], par rapport au centre du bateau à la ligne de flottaison.
Offset mateFace(int i) => (_mateSeat(_wornName, i) - Offset(450, 80 + (_worn?.$2 ?? 525))) * (_boatWidth(_wornName) / 900);

/// Dessine les équipiers [mates], chacun sur sa caisse, dans le repère de l'image du bateau.
void _drawMates(Canvas canvas, String name, List<({String character, MateDoing doing})> mates, double time, [List<Offset?>? places]) {
  final (stern, _) = _gunwale(name);
  final dy = stern - 418, paint = Paint()..filterQuality = FilterQuality.medium;
  for (var i = 0; i < mates.length && i < _seats.length; i++) {
    final m = mates[i], p = Sprites.persos[m.character], body = sailorBodies[m.character]?.$1;
    if (p == null || body == null) continue;
    // La ligne suit l'équipier qu'on déplace, sans changer de côté.
    // Aux places à part, tout le monde pêche par la poupe : la proue est prise.
    final side = _mateSpots.containsKey(name) ? 0 : i;
    final seat = _mateSeat(name, i, places), tip = seat + (_seats[side].$2.translate(0, dy) - _plainMateSeat(name, side));
    final left = tip.dx < seat.dx, fishing = m.doing == MateDoing.dive || m.doing == MateDoing.boss;
    final k = _bustHeight / body.height, w = body.width * k;
    // Le buste dans le repère des fesses, et un point de l'image du marin qu'on y reporte.
    final dest = Rect.fromLTWH(-w / 2, -(p.seat.dy - body.top) * k, w, _bustHeight);
    Offset at(Offset q) => dest.topLeft + (q - body.topLeft) * k;
    if (fishing) {
      final fight = m.doing == MateDoing.boss;
      // Face à un boss, la canne plie et tremble.
      final end = tip + (fight ? Offset(left ? 26 : -26, 66 + sin(time * 21 + i) * 9) : Offset(0, sin(time * 1.7 + i * 2) * 4));
      final grip = at(p.grip);
      final hand = seat + Offset(left ? -grip.dx : grip.dx, grip.dy);
      final rod = Path()
        ..moveTo(hand.dx, hand.dy)
        ..quadraticBezierTo((hand.dx * 0.35 + end.dx * 0.65), min(hand.dy, end.dy) - (fight ? 96 : 34), end.dx, end.dy);
      canvas.drawPath(
          rod,
          Paint()
            ..color = const Color(0xFF5B3A26)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 7);
      canvas.drawLine(end, Offset(end.dx + (fight ? sin(time * 13 + i) * 12 : 0), 700 + dy), Paint()
        ..color = const Color(0xBBFFFFFF)
        ..strokeWidth = 3.4);
    }
    canvas.save();
    canvas.translate(seat.dx, seat.dy);
    // Les portraits regardent à droite : à la poupe, on se tourne vers sa ligne.
    if (left) canvas.scale(-1, 1);
    // La caisse est sous les fesses, à la même place que sous le joueur.
    final crate = Sprites.crate;
    if (crate != null) {
      final size = Size(crate.width.toDouble(), crate.height.toDouble());
      canvas.drawImageRect(crate, Offset.zero & size, at(p.seat + const Offset(-42, -2)) & size * k, paint);
    }
    canvas.drawImageRect(p.image, body, dest, paint);
    canvas.restore();
  }
}

/// Le skin porté, ou le chalutier tant que son image n'est pas là.
String get _wornName => boatImage(boatSkinName) != null && Sprites.boatMarks[boatSkinName] != null ? boatSkinName : 'classique';

/// Image à dessiner avec ses repères : bout de la canne et ligne de flottaison.
(Image, double, Offset)? get _worn {
  final name = _wornName, img = boatImage(name), mark = Sprites.boatMarks[name], p = Sprites.persos[boatSailor(name, charSkinName)];
  if (img == null || mark == null) return null;
  return (img, mark.waterline, p == null ? mark.seat : _sailorAt(name, boatSailor(name, charSkinName)) + p.tip);
}

/// Bout de la canne par rapport au centre de la ligne de flottaison du bateau.
Offset get boatRodTip {
  final worn = _worn;
  if (worn == null) return const Offset(78, -66);
  final (img, water, tip) = worn;
  final k = _boatWidth(_wornName) / img.width;
  return Offset((tip.dx - img.width / 2) * k, (tip.dy - water) * k);
}

/// Petite barque de pêche, dessinée en formes plates. [c] est le centre à la ligne de flottaison.
/// Renvoie la position du bout de la canne, d'où part le fil.
/// [time] : l'horloge de la scène, pour le fanion et les équipiers ; sans elle, le bateau est seul.
Offset drawBoat(Canvas canvas, Offset c, {double tilt = 0, double? time}) {
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.rotate(tilt);
  if (_worn case (final img, final water, _)) {
    final width = _boatWidth(_wornName), k = width / img.width;
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(-width / 2, -water * k, width, img.height * k),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final mast = _mastOf(_wornName);
    canvas.scale(k);
    canvas.translate(-img.width / 2, -water);
    if (mast != null) drawFlag(canvas, mast, const Size(118, 78), crewFlag, wind: time ?? 1);
    if (time != null && boatMates.isNotEmpty) _drawMates(canvas, _wornName, boatMates, time);
    _drawSailor(canvas, _wornName, charSkinName, rodSkinName);
    _drawFront(canvas, _wornName);
    if (time != null) _drawGleams(canvas, _wornName, time);
    canvas.restore();
    final t = boatRodTip;
    return c + Offset(t.dx * cos(tilt) - t.dy * sin(tilt), t.dx * sin(tilt) + t.dy * cos(tilt));
  }

  // Ombre douce sous la coque.
  canvas.drawOval(
    const Rect.fromLTWH(-66, 2, 132, 12),
    Paint()
      ..color = const Color(0x33000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );

  // Coque : bordé foncé, liseré clair, fond rouge.
  final hull = Path()
    ..moveTo(-68, -16)
    ..lineTo(68, -16)
    ..quadraticBezierTo(60, 10, 34, 12)
    ..lineTo(-36, 12)
    ..quadraticBezierTo(-58, 10, -68, -16)
    ..close();
  canvas.drawPath(
    hull,
    Paint()
      ..shader = Gradient.linear(const Offset(0, -16), const Offset(0, 12), [const Color(0xFFE76F51), const Color(0xFFB5483A)]),
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(-70, -21, 140, 7), const Radius.circular(3.5)),
    Paint()..color = const Color(0xFFF4E9D8),
  );
  canvas.drawLine(const Offset(-60, -4), const Offset(58, -4), Paint()..color = const Color(0x33FFFFFF)..strokeWidth = 2);

  // Pêcheur stylisé (corps arrondi, bonnet) assis à l'arrière.
  canvas.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(4, -46, 20, 27), const Radius.circular(9)),
    Paint()..color = const Color(0xFFF4A261),
  );
  canvas.drawCircle(const Offset(14, -53), 8, Paint()..color = const Color(0xFFFFDDB8));
  canvas.drawPath(
    Path()
      ..moveTo(5, -54)
      ..quadraticBezierTo(14, -68, 23, -54)
      ..close(),
    Paint()..color = const Color(0xFF264653),
  );

  // Canne : légèrement courbée, du pêcheur jusqu'au bout.
  final rod = Path()
    ..moveTo(18, -34)
    ..quadraticBezierTo(52, -58, boatRodTip.dx, boatRodTip.dy);
  canvas.drawPath(
    rod,
    Paint()
      ..color = const Color(0xFF3D2B1F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round,
  );
  canvas.restore();

  // Position du bout de la canne en tenant compte de l'inclinaison.
  return c + Offset(boatRodTip.dx * cos(tilt) - boatRodTip.dy * sin(tilt), boatRodTip.dx * sin(tilt) + boatRodTip.dy * cos(tilt));
}
