import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/boat_painter.dart' show sailorBodies;
import 'theme.dart';

/// Le portrait rond, le même partout (équipage, coop, attente, scores) : visage et col sans les mains, nom qui
/// chevauche le bas, casquette du chef penchée en haut à droite.

/// Texte des écrans d'équipage et de coop : la police des titres, jamais la police de base.
TextStyle gameText(double size, Color color, {double height = 1.15}) =>
    TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, fontSize: size, color: color, height: height);

/// Le cadrage de chaque marin de skin : milieu de la tête (compté depuis le coin du corps) et côté du carré montré,
/// en points de son image. Après un changement, relancer tool/notif_art.py (notifications). Les têtes ont ainsi toutes la même taille et sont toutes au milieu.
const _faces = <String, (double, double, double)>{
  'ado': (55, 49, 112),
  'astral': (80, 56, 134),
  'astronaute': (61, 50, 112),
  'banquise': (74, 48, 108),
  'classique': (66, 40, 96),
  'manchot': (66, 50, 118),
  'loutre': (102, 46, 112),
  'grenouille': (74, 47, 128),
  'chevalier': (86, 54, 122),
  'ninja': (70, 54, 122),
  'bucheronne': (79, 48, 112),
  'surfeur': (57, 48, 110),
  'fillette': (62, 43, 118),
  'apneiste': (68, 50, 116),
  'championne': (75, 50, 116),
  'cire': (68, 46, 112),
  'chat': (92, 46, 112),
  'robot': (48, 54, 112),
  'cuisinier': (58, 50, 118),
  'forbanne': (64, 47, 114),
  'grandMere': (58, 44, 108),
  'pirate': (72, 44, 110),
  'scaphandrier': (58, 46, 112),
  'squelette': (62, 48, 112),
  'viking': (80, 54, 118),
  'volcan': (80, 46, 108),
  'sirene': (112, 58, 116),
  'chasseuse': (92, 52, 112),
  'gardienne': (96, 62, 120),
  'visiteur': (84, 52, 108),
  'atlante': (80, 54, 112),
  'roi': (104, 58, 120),
  'samourai': (110, 56, 126),
  'maudit': (116, 60, 122),
  'glace': (130, 62, 120),
  'guerrier': (122, 56, 116),
  'beta': (68, 46, 112),
  'numeroUn': (80, 62, 132),
};

class Portrait extends StatelessWidget {
  const Portrait({super.key, required this.face, this.size = 72, this.label, this.chief = false, this.online = false, this.off = false, this.leave = false, this.locked = false, this.asleep = false, this.ring});

  /// Le marin montré. Null : la place est libre (silhouette grise et « + »).
  final String? face;
  final double size;
  final String? label;

  /// [off] : hors ligne ou pas là, en gris.
  final bool chief, online, off, leave, locked;

  /// Téléphone en veille ou autre application : visage assombri et « Zzz » qui monte.
  final bool asleep;

  /// La couleur du tour ; turquoise sans elle.
  final Color? ring;

  static const _grey = ColorFilter.matrix([0.33, 0.45, 0.22, 0, 6, 0.33, 0.45, 0.22, 0, 6, 0.33, 0.45, 0.22, 0, 6, 0, 0, 0, 1, 0]);
  static const _silhouette = ColorFilter.mode(Color(0xFFADADAD), BlendMode.srcIn);

  /// La hauteur prise, nom compris.
  static double heightFor(double size) => size + _font(size) * 0.7;
  static double _font(double size) => size * 0.15 < 11 ? 11 : size * 0.15;

  Widget _picture(double d) {
    final id = face ?? 'classique';
    final body = sailorBodies[id];
    Widget image;
    if (body == null) {
      // Un marin du port, sans image de skin.
      image = Image.asset('assets/sprites/sailors/$id.webp', width: d, height: d, fit: BoxFit.cover, alignment: Alignment.topCenter, filterQuality: FilterQuality.medium);
    } else {
      final (rect, full) = body;
      final (x, y, side) = _faces[id] ?? (60.0, 48.0, 114.0);
      final k = d / side;
      image = Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned(
          left: d / 2 - (rect.left + x) * k,
          top: d / 2 - (rect.top + y) * k,
          width: full.width * k,
          height: full.height * k,
          child: Image.asset('assets/sprites/persos/$id.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
        ),
      ]);
    }
    if (face == null) return ColorFiltered(colorFilter: _silhouette, child: image);
    if (off) return ColorFiltered(colorFilter: _grey, child: image);
    return image;
  }

  Widget _badge(double side, Color color, Widget? child) => Container(
        width: side,
        height: side,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final empty = face == null, ring = (size * 0.055).clamp(3.0, 9.0), font = _font(size), rim = this.ring ?? Sea.teal;
    final inner = size - ring * 3.2;
    final pale = off && !empty;
    return SizedBox(
      width: size,
      height: heightFor(size),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(ring),
          decoration: BoxDecoration(
              color: empty ? const Color(0xFFC5D5D9) : rim,
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 3))]),
          child: Container(
            padding: EdgeInsets.all(ring * 0.6),
            decoration: const BoxDecoration(color: Sea.cream, shape: BoxShape.circle),
            child: ClipOval(
              child: DecoratedBox(
                decoration: empty
                    ? const BoxDecoration(color: Color(0xFFE8EEF0))
                    : const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFD9F6FB), Color(0xFF7FCBE0)])),
                child: SizedBox(width: inner, height: inner, child: _picture(inner)),
              ),
            ),
          ),
        ),
        if (asleep && !empty) ...[
          Positioned(
            left: ring,
            top: ring,
            child: IgnorePointer(child: Container(width: size - ring * 2, height: size - ring * 2, decoration: const BoxDecoration(color: Color(0x66052338), shape: BoxShape.circle))),
          ),
          Positioned(left: -size * 0.1, top: -size * 0.24, child: IgnorePointer(child: _Zzz(size * 0.6))),
        ],
        if (empty)
          Positioned(
            left: size * 0.31,
            top: size * 0.31,
            child: _badge(size * 0.38, Sea.teal, Icon(locked ? Icons.lock_rounded : Icons.add_rounded, color: Colors.white, size: size * 0.26)),
          ),
        if (online) Positioned(left: size * 0.03, top: size * 0.07, child: _badge(size * 0.2, const Color(0xFF5CCB6B), null)),
        if (chief) Positioned(left: size * 0.6, top: -size * 0.22, child: IgnorePointer(child: Transform.rotate(angle: 0.38, child: GameIcon('casquette', size: size * 0.5)))),
        if (leave) Positioned(left: -3, top: -3, child: _badge(size * 0.28, Sea.coral, Icon(Icons.close_rounded, color: Colors.white, size: size * 0.18))),
        if (label case final name?)
          Positioned(
            left: -11,
            right: -11,
            top: size - font * 1.15,
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: font * 0.6, vertical: 1),
                decoration: BoxDecoration(
                    color: pale ? Sea.cream : Sea.teal, borderRadius: BorderRadius.circular(20), border: Border.all(color: pale ? Sea.teal : Colors.white, width: 2)),
                child: Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: gameText(font, pale ? Sea.ink : Colors.white)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Trois « z » de plus en plus grands, qui s'élèvent l'un après l'autre.
class _Zzz extends StatefulWidget {
  const _Zzz(this.size);
  final double size;

  @override
  State<_Zzz> createState() => _ZzzState();
}

class _ZzzState extends State<_Zzz> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Widget _letter(int i) {
    final side = widget.size, font = side * (0.26 + i * 0.1);
    // Chacun monte et s'efface un peu à son tour, sans jamais disparaître tout à fait.
    final k = (_time.value - i * 0.18) % 1.0;
    final style = gameText(font, Colors.white, height: 1);
    return Positioned(
      left: side * i * 0.27,
      bottom: side * (i * 0.22 + 0.1 * sin(k * 2 * pi)),
      child: Opacity(
        opacity: 0.75 + 0.25 * sin(k * 2 * pi),
        child: Stack(children: [
          Text(i == 0 ? 'z' : 'Z', style: TextStyle(fontFamily: style.fontFamily, fontWeight: style.fontWeight, fontSize: font, height: 1, foreground: Paint()..style = PaintingStyle.stroke..strokeWidth = font * 0.22..color = Sea.tealShadow)),
          Text(i == 0 ? 'z' : 'Z', style: style),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(animation: _time, builder: (_, _) => Stack(clipBehavior: Clip.none, children: [for (var i = 0; i < 3; i++) _letter(i)])),
      );
}
