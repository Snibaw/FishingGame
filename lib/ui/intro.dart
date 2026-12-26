import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import 'web_intro.dart';

/// Intro au lancement : le logo Snibaw s'assemble, l'étoile tinte, les lettres sautent, puis « snibaw.com ».
/// Le jeu charge pendant ce temps ; s'il n'a pas fini à la fin, un rond tourne entre le nom et le lien.
/// Vue à chaque lancement. Un appui la passe, mais seulement une fois le jeu chargé.
/// Sur le site, elle a déjà été jouée pendant le téléchargement (web/intro.js) : le jeu reprend sur son image finale.
class SnibawIntro extends StatefulWidget {
  const SnibawIntro({super.key, required this.onDone, required this.loaded});

  final VoidCallback onDone;

  /// Faux tant que le jeu charge : l'appui est alors ignoré.
  final bool Function() loaded;

  @override
  State<SnibawIntro> createState() => _SnibawIntroState();
}

/// Durée de l'animation, en secondes (le son est calé dessus).
const _end = 3.2;

/// Hauteur du rond de chargement sur l'écran de 720 × 1280 du dessin, entre « Snibaw » et « snibaw.com ».
const _spinnerY = 900.0;

const _cream = Color(0xFFFDFBF8), _ink = Color(0xFF24112F), _pink = Color(0xFFCE3AA1);

/// Place de chaque morceau dans le dessin d'origine du logo (assets/ui/intro).
const _layers = <String, Rect>{
  'top': Rect.fromLTWH(470, 416, 281, 220),
  'bot': Rect.fromLTWH(522, 517, 274, 222),
  'swoosh': Rect.fromLTWH(392, 652, 191, 87),
  'star': Rect.fromLTWH(743, 381, 149, 153),
  's': Rect.fromLTWH(340, 771, 112, 112),
  'n': Rect.fromLTWH(454, 796, 95, 86),
  'i': Rect.fromLTWH(551, 768, 33, 115),
  'b': Rect.fromLTWH(586, 772, 99, 111),
  'a': Rect.fromLTWH(683, 797, 94, 86),
  'w': Rect.fromLTWH(771, 796, 148, 87),
};
const _letters = ['s', 'n', 'i', 'b', 'a', 'w'];

class _SnibawIntroState extends State<SnibawIntro> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_end * 1000).round()),
    // Le son garde sa durée même si le téléphone a coupé les animations : l'image reste calée dessus.
    animationBehavior: AnimationBehavior.preserve,
  );
  final _images = <String, ui.Image>{};
  bool _done = false;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    if (webIntro) {
      webIntroEnd().then((_) => _finish());
    } else {
      _clock.addStatusListener((s) {
        if (s == AnimationStatus.completed) _finish();
      });
    }
    _prepare();
  }

  /// Les images et le son d'abord, puis les deux partent ensemble. Au démarrage à froid, le son peut demander plus
  /// d'une demi-seconde : on l'attend (l'écran est encore vide), sans dépasser deux secondes.
  Future<void> _prepare() async {
    final sound = webIntro
        ? Future.value(false)
        : Feel.loadIntro().timeout(const Duration(seconds: 2), onTimeout: () => false);
    try {
      for (final name in _layers.keys) {
        final data = await rootBundle.load('assets/ui/intro/$name.webp');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        if (!mounted) return image.dispose();
        _images[name] = image;
      }
    } catch (_) {
      return webIntro ? webIntroShown() : _finish();
    }
    if (webIntro) {
      _clock.value = 1;
      // Le calque du site s'en va une fois cette image à l'écran.
      WidgetsBinding.instance.addPostFrameCallback((_) => webIntroShown());
      return;
    }
    final ready = await sound;
    if (!mounted || _done) return;
    if (ready) Feel.playIntro();
    _clock.forward();
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    if (!widget.loaded()) setState(() => _waiting = true);
    widget.onDone();
  }

  void _skip() {
    if (_done || !widget.loaded()) return;
    Feel.stopIntro();
    // L'accueil arrive en fondu par-dessus le logo complet, pas sur un logo à moitié assemblé.
    _clock.value = 1;
    _finish();
  }

  @override
  void dispose() {
    _clock.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _skip(),
      child: LayoutBuilder(builder: (context, box) {
        // Même cadrage que le dessin (_IntroPainter).
        final fit = math.min(box.maxWidth / 720, box.maxHeight / 1280);
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _IntroPainter(_clock, _images)),
            if (_waiting)
              Positioned(
                left: box.maxWidth / 2 - 13,
                top: (box.maxHeight - 1280 * fit) / 2 + _spinnerY * fit - 13,
                width: 26,
                height: 26,
                child: const CircularProgressIndicator(strokeWidth: 3, color: _pink),
              ),
          ],
        );
      }),
    );
  }
}

double _part(double t, double from, double duration) => ((t - from) / duration).clamp(0.0, 1.0);
double _out(double x) => 1 - math.pow(1 - x, 3).toDouble();
double _back(double x) => 1 + 2.7 * math.pow(x - 1, 3) + 1.7 * math.pow(x - 1, 2);

class _IntroPainter extends CustomPainter {
  _IntroPainter(this.clock, this.images) : super(repaint: clock);

  final Animation<double> clock;
  final Map<String, ui.Image> images;

  /// Le dessin est pensé sur un écran de 720 × 1280 ; le logo y est réduit et centré.
  static const _scale = 0.86, _dx = 360 - 642 * _scale, _dy = 560 - 632 * _scale;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value * _end;
    canvas.drawRect(Offset.zero & size, Paint()..color = _cream);
    if (images.length == _layers.length) {
      final fit = math.min(size.width / 720, size.height / 1280);
      canvas.translate((size.width - 720 * fit) / 2, (size.height - 1280 * fit) / 2);
      canvas.scale(fit);
      canvas.save();
      canvas.translate(_dx, _dy);
      canvas.scale(_scale);
      _logo(canvas, t);
      canvas.restore();
      _sparks(canvas, t, .55, const Offset(360, 540), 10, 300);
      _sparks(canvas, t, .95, const Offset(_dx + 817 * _scale, _dy + 457 * _scale), 9, 150);
      _site(canvas, t, 1.95);
    }
  }

  void _logo(Canvas canvas, double t) {
    // Les deux moitiés du S arrivent chacune de leur côté.
    final u = _back(_part(t, .05, .6)), v = _back(_part(t, .15, .6));
    _layer(canvas, 'top', dx: 520 * (1 - u), dy: -260 * (1 - u), turn: .5 * (1 - u), alpha: _part(t, .05, .2));
    _layer(canvas, 'bot', dx: -520 * (1 - v), dy: 260 * (1 - v), turn: .5 * (1 - v), alpha: _part(t, .15, .2));
    final w = _out(_part(t, .48, .4));
    _layer(canvas, 'swoosh',
        dx: -190 * (1 - w), dy: 130 * (1 - w), sx: .3 + .7 * w, alpha: w, anchor: const Offset(0, 1));
    final e = _part(t, .9, .55);
    final beat = 1 + .12 * math.sin(_part(t, 2.2, .6) * math.pi);
    _layer(canvas, 'star',
        sx: (e > 0 ? _back(e) : 0) * beat, turn: -3.14 * (1 - _out(e)), alpha: _part(t, .9, .1));
    for (var i = 0; i < _letters.length; i++) {
      final q = _part(t, 1.18 + i * .09, .38);
      _layer(canvas, _letters[i],
          dy: 40 * (1 - _out(q)), sx: q > 0 ? .4 + .6 * _back(q) : 0, alpha: q * 3, anchor: const Offset(.5, 1));
    }
  }

  /// Un morceau du logo, décalé, agrandi et tourné autour de son point d'ancrage.
  void _layer(Canvas canvas, String name,
      {double dx = 0,
      double dy = 0,
      double sx = 1,
      double turn = 0,
      double alpha = 1,
      Offset anchor = const Offset(.5, .5)}) {
    if (alpha <= 0 || sx <= 0) return;
    final place = _layers[name]!;
    final px = place.left + place.width * anchor.dx, py = place.top + place.height * anchor.dy;
    canvas.save();
    canvas.translate(px + dx, py + dy);
    canvas.rotate(turn);
    canvas.scale(sx);
    canvas.drawImage(
        images[name]!,
        Offset(place.left - px, place.top - py),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)));
    canvas.restore();
  }

  /// Gerbe de petites étoiles à quatre branches.
  void _sparks(Canvas canvas, double t, double from, Offset center, int count, double reach) {
    final u = _part(t, from, .7);
    if (u <= 0 || u >= 1) return;
    final paint = Paint()..color = _pink;
    for (var i = 0; i < count; i++) {
      final angle = i / count * 6.283 + i * 1.7;
      final r = _out(u) * reach * (.6 + (i * 37 % 10) / 22);
      final s = (1 - u) * (9 + (i % 3) * 4);
      canvas.save();
      canvas.translate(center.dx + math.cos(angle) * r, center.dy + math.sin(angle) * r);
      canvas.rotate(angle);
      final path = Path()..moveTo(0, -s);
      for (var k = 1; k <= 4; k++) {
        final a = k * math.pi / 2, mid = a - math.pi / 4;
        path.quadraticBezierTo(math.sin(mid) * s * .18, -math.cos(mid) * s * .18, math.sin(a) * s, -math.cos(a) * s);
      }
      canvas.drawPath(path, paint);
      canvas.restore();
    }
  }

  void _site(Canvas canvas, double t, double from) {
    final u = _out(_part(t, from, .5));
    if (u <= 0) return;
    final text = TextPainter(
      text: TextSpan(
        text: 'snibaw.com',
        style: TextStyle(
          color: _ink.withValues(alpha: u * .85),
          fontSize: 38,
          fontWeight: FontWeight.w600,
          letterSpacing: 3 + 10 * (1 - u),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // 1050 : la ligne de base du texte.
    final baseline = text.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    text.paint(canvas, Offset(360 - text.width / 2, 1050 + 18 * (1 - u) - baseline));
    text.dispose();
    final w = 90 * _out(_part(t, from + .15, .5));
    canvas.drawRect(Rect.fromLTWH(360 - w / 2, 1072, w, 4), Paint()..color = _pink.withValues(alpha: u * .85));
  }

  @override
  bool shouldRepaint(_IntroPainter old) => false;
}
