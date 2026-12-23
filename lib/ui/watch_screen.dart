import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../data/species.dart';
import '../game/boat_painter.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../game/hook_painter.dart';
import '../game/scenery.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/live.dart';
import '../state/online.dart';
import 'theme.dart';

/// Regarder en direct la pêche d'un équipier. On reste là d'une plongée à l'autre.
Future<void> showWatch(BuildContext context, String name, {LiveOpen? open}) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchScreen(name: name, open: open)));
}

class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key, required this.name, this.open, this.token});
  final String name;
  final LiveOpen? open;

  /// Pour les essais : sinon, celui du compte connecté.
  final String? token;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  final crew = Crew.instance;
  LiveLink? _link;
  DiveGame? _game;
  Object? _dive;
  Size _screen = Size.zero;

  /// Les prises accrochées à la dernière photo, rappelées quand la plongée est finie.
  List<String> _catches = const [];
  List<String>? _last;
  String? _refused;
  late final Timer _clock;

  /// Encouragements : le jeu de l'ami sait-il les recevoir, ce que j'ai déjà envoyé pendant cette plongée,
  /// et si la bulle d'air peut servir en ce moment (pendant la descente, hors combat, et pas déjà donnée).
  bool _canCheer = false, _clapped = false, _blown = false, _airUseful = false;

  void _cheer(int kind) {
    Feel.play(Sfx.clic);
    _link?.send({'a': 'cheer', 'k': kind});
    setState(() => kind == 1 ? _blown = true : _clapped = true);
  }

  /// Secondes passées à attendre une image alors que l'ami plonge.
  int _waited = 0;

  // Le bateau, le marin et l'hameçon de l'ami prennent la place des miens le temps de regarder.
  late final _mine = (boatSkinName, charSkinName, hookSkinName, trailSkinName, boatMates, crewFlag);

  Mate? get _mate => crew.others.where((m) => m.name == widget.name).firstOrNull;
  bool get _diving {
    final m = _mate;
    return m != null && m.online && (m.doing == MateDoing.dive || m.doing == MateDoing.boss);
  }


  @override
  void initState() {
    super.initState();
    _mine;
    boatMates = const [];
    final token = widget.token ?? Online.instance.token;
    if (token != null) _link = LiveLink(token: token, host: widget.name, hear: _hear, open: widget.open);
    crew.addListener(_news);
    _clock = Timer.periodic(const Duration(seconds: 3), (_) {
      _tell();
      if (_game == null && _diving) setState(() => _waited += 3);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _tell());
  }

  /// L'ami apprend que je regarde par mon signe de vie : c'est ce qui le fait envoyer sa plongée.
  void _tell() {
    if (mounted) crew.doing(MateDoing.watch, what: widget.name);
  }

  void _news() {
    if (mounted) setState(() {});
  }

  void _hear(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['a']) {
      case 'f':
        try {
          final s = m['s'] as List;
          final screen = Size((s[0] as num).toDouble(), (s[1] as num).toDouble());
          final catches = [for (final id in m['q'] as List) for (final f in (m['f'] as List).cast<List<dynamic>>()) if (f[0] == id) f[1] as String];
          var rebuild = catches.length != _catches.length;
          _catches = catches;
          if (m['i'] != _dive) _clapped = _blown = false;
          final canCheer = m['v'] != null, airUseful = canCheer && m['x'] == null && m['p'] == DivePhase.descending.index && m['b'] == null;
          if (canCheer != _canCheer || airUseful != _airUseful) rebuild = true;
          _canCheer = canCheer;
          _airUseful = airUseful;
          if (_game == null || m['i'] != _dive || screen != _screen) {
            _dive = m['i'];
            _screen = screen;
            Sprites.focus((m['r'] as num).toInt());
            _game = watchedDive(m);
            _last = null;
            _waited = 0;
            rebuild = true;
          } else {
            _game!.watch(m);
          }
          if (rebuild) setState(() {});
        } catch (_) {
          // Photo d'une version trop différente : on attend la suivante.
        }
      case 'gone':
        if (_game == null) return;
        setState(() {
          _last = _catches;
          _game = null;
          _catches = const [];
        });
      case 'no':
        setState(() {
          _refused = m['text'] as String;
          _game = null;
        });
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    crew.removeListener(_news);
    _link?.close();
    // Sans attendre : l'ami peut arrêter d'envoyer.
    crew.doing(MateDoing.home);
    final (boat, sailor, hook, trail, mates, flag) = _mine;
    boatSkinName = boat;
    charSkinName = sailor;
    hookSkinName = hook;
    trailSkinName = trail;
    boatMates = mates;
    crewFlag = flag;
    super.dispose();
  }

  static String _names(List<String> ids) {
    final count = <String, int>{};
    for (final id in ids) {
      final name = speciesById(id).name;
      count[name] = (count[name] ?? 0) + 1;
    }
    return [for (final e in count.entries) e.value > 1 ? '${e.key} ×${e.value}' : e.key].join(', ');
  }

  String get _waiting {
    final name = widget.name, mate = _mate;
    if (_refused != null) return _refused!;
    if (crew.hidden) return tr('Tu es en mode invisible : $name ne peut pas savoir que tu regardes. Désactive-le dans ton équipage.', 'You\'re invisible, so $name can\'t know you\'re watching. Turn it off in your crew.');
    if (mate == null || !mate.online) return tr('$name n\'est plus là.', '$name has left.');
    if (_diving) {
      return _waited < 15
          ? tr('$name plonge, l\'image arrive…', '$name is diving, the picture is coming…')
          : tr('Rien n\'arrive. $name doit peut-être mettre son jeu à jour.', 'Nothing is coming. $name may need to update the game.');
    }
    return tr('$name n\'est pas en plongée. Reste ici : la prochaine s\'affichera toute seule.', '$name isn\'t diving. Stay here: the next dive will show up on its own.');
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      backgroundColor: const Color(0xFF06283D),
      body: Stack(children: [
        // En attendant l'image : l'ami sur son bateau, à la surface.
        if (game == null) Positioned.fill(child: _Waiting(boat: _mate?.boat ?? 'classique', sailor: _mate?.character ?? 'classique')),
        if (game != null)
          // La scène est dessinée à la taille de l'écran de l'ami, puis ajustée au mien.
          Positioned.fill(
            child: FittedBox(
              child: SizedBox.fromSize(size: _screen, child: GameWidget(key: ValueKey(game), game: game)),
            ),
          )
        else
          Positioned(
            left: 28,
            right: 28,
            // Sous la coque et l'hameçon.
            top: MediaQuery.sizeOf(context).height * _Waiting.waterline + 104,
            child: Parchment(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_last case final last?) ...[
                  Text(
                      last.isEmpty ? tr('Plongée terminée, sans prise.', 'Dive over, nothing caught.') : tr('Plongée terminée : ${_names(last)}', 'Dive over: ${_names(last)}'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 8),
                ],
                Text(_waiting, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (game != null && _catches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _Pill(tr('Accroché : ${_names(_catches)}', 'Hooked: ${_names(_catches)}')),
              ),
            if (game != null && _canCheer)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: RopeButton(label: _clapped ? tr('Bravo envoyé', 'Cheer sent') : tr('Bravo !', 'Well done!'), height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: _clapped ? null : () => _cheer(0))),
                  const SizedBox(width: 10),
                  Expanded(child: RopeButton(label: _blown ? tr('Bulle envoyée', 'Bubble sent') : tr('Bulle d\'air', 'Air bubble'), height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: _blown || !_airUseful ? null : () => _cheer(1))),
                ]),
              ),
            Row(children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: _Pill(tr('En direct : ${widget.name}', 'Live: ${widget.name}'), dot: game != null))),
              const SizedBox(width: 10),
              RopeButton(label: tr('Quitter', 'Leave'), height: 46, fontSize: 16, onTap: () => Navigator.pop(context)),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// La surface de la mer avec le bateau de l'ami, son marin et sa ligne, qui se balancent doucement.
class _Waiting extends StatefulWidget {
  const _Waiting({required this.boat, required this.sailor});
  final String boat, sailor;

  /// Hauteur de la ligne d'eau, en part de l'écran.
  static const waterline = 0.42;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((e) => _time.value = e.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _WaitingPainter(widget.boat, widget.sailor, _time));
}

class _WaitingPainter extends CustomPainter {
  _WaitingPainter(this.boat, this.sailor, this.time) : super(repaint: time);
  final String boat, sailor;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, horizon = h * _Waiting.waterline;
    // La même allure que l'accueil : une vague toutes les six secondes.
    final t = time.value * pi / 3;
    drawSky(canvas, w, horizon, t);
    final sea = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
        sea,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, h),
              const [Color(0xFF1E8FB5), Color(0xFF0E5C8C), Color(0xFF06345C), Color(0xFF021A33)], const [0, 0.3, 0.7, 1]));
    drawLightRays(canvas, sea, t, 1);
    drawSeabed(canvas, Rect.fromLTWH(0, h - 220, w, 220), t);

    final wave = Path()..moveTo(0, horizon);
    for (double x = 0; x <= w; x += 8) {
      wave.lineTo(x, horizon + sin(x / 30 + t * 2) * 2.5);
    }
    canvas.drawPath(
        wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x88E6F6FF));

    final tip = paintBoatAfloat(canvas, boat, sailor, Offset(w / 2, horizon + sin(t * 1.6) * 2), w * 0.92, tilt: sin(t) * 0.02, wind: t);
    if (tip == null) return;
    final hook = Offset(tip.dx + sin(t * 0.8) * 4, horizon + 70);
    canvas.drawLine(tip, hook, Paint()..color = const Color(0xBBFFFFFF)..strokeWidth = 1.1);
    drawHook(canvas, hook - hookEye, skin: 'classique');
  }

  @override
  bool shouldRepaint(_WaitingPainter old) => old.boat != boat || old.sailor != sailor;
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.dot = false});
  final String text;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 2.5)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) const Padding(padding: EdgeInsets.only(right: 7), child: Icon(Icons.circle, size: 10, color: Sea.coral)),
          Flexible(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14))),
        ]),
      );
}
