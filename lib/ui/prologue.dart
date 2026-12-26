import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/boat_painter.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../game/fish_painter.dart';
import '../game/hook_painter.dart';
import '../game/scenery.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/player.dart';
import 'app_layer.dart';
import 'theme.dart';

/// Le monstre du prologue : on le retrouvera bien plus tard, à 1450 m.
const _monster = 'boss_leviathan';

enum _Step { film, fight, snap }

/// Prologue de la toute première partie : une courte cinématique vers le fond, un combat d'aperçu contre un monstre,
/// puis la ligne casse. Rien n'est gagné ni enregistré, à part le fait de l'avoir vu. « Passer » est toujours là.
class PrologueScreen extends StatefulWidget {
  const PrologueScreen({super.key, required this.player, required this.onDone});

  final Player player;
  final VoidCallback onDone;

  @override
  State<PrologueScreen> createState() => _PrologueScreenState();
}

class _PrologueScreenState extends State<PrologueScreen> with SingleTickerProviderStateMixin {
  /// Fin de chaque plan de la cinématique, en secondes.
  static const _surface = 4.0, _descent = 9.0, _film = 13.0;

  _Step _step = _Step.film;
  double _t = 0;
  Duration _last = Duration.zero;
  late final Ticker _ticker = createTicker(_tick);
  DiveGame? _game;
  bool _done = false;
  int _beat = 0;

  /// La ligne a lâché : le combat joue la fuite du monstre avant le texte.
  bool _breaking = false;

  @override
  void initState() {
    super.initState();
    // Revu depuis les réglages, le joueur peut être dans un autre monde : le prologue se passe toujours en mer.
    Sprites.focus(0);
    Feel.ambience(Ambience.fond);
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    // Aussi après le bouton retour du téléphone.
    Feel.scene(boss: false, deep: false);
    Feel.ambience(Ambience.surface, world: widget.player.world);
    Sprites.focus(widget.player.world);
    super.dispose();
  }

  void _tick(Duration now) {
    // Appli mise de côté : la scène reprend où elle en était.
    final dt = min((now - _last).inMicroseconds / 1e6, 0.05);
    _last = now;
    // Pendant le combat, le jeu se redessine tout seul.
    if (_step == _Step.fight) {
      if (_breaking && (_t += dt) >= DiveGame.prologueSnapTime) _showEnding();
      return;
    }
    setState(() => _t += dt);
    if (_step == _Step.film) {
      if (_beat == 0 && _t > _surface) {
        _beat = 1;
        Feel.play(Sfx.plouf);
      } else if (_beat == 1 && _t > _descent + 0.6) {
        _beat = 2;
        Feel.scene(boss: true, deep: true);
        Feel.play(Sfx.coeur);
      } else if (_beat == 2 && _t > _film - 0.45) {
        _beat = 3;
        Feel.heavy();
        Feel.play(Sfx.accroche);
      }
      if (_t >= _film) setState(_startFight);
    }
  }

  void _startFight() {
    // La canne d'une partie neuve, sans carte : le combat est le même pour tous et ne touche à rien.
    final stats = DiveStats.fromLevels(const {});
    stats.cards
      ..bosses = false
      ..bossTutorial = false
      ..harpoonTutorial = false;
    final game = DiveGame(stats: stats, prologueEnd: _snap, onEnd: (_) => _snap());
    _game = game;
    _step = _Step.fight;
    _t = 0;
    // Le jeu connaît sa taille une fois affiché.
    WidgetsBinding.instance.addPostFrameCallback((_) => game.loaded.then((_) {
          if (mounted) game.startBossTrial(speciesById(_monster));
        }));
  }

  void _snap() {
    if (!mounted || _step != _Step.fight || _breaking) return;
    Feel.scene(boss: false, deep: false);
    setState(() {
      _breaking = true;
      _t = 0;
    });
  }

  void _showEnding() {
    _game?.pauseEngine();
    setState(() {
      _step = _Step.snap;
      _t = 0;
    });
  }

  void _leave() {
    if (_done) return;
    _done = true;
    _ticker.stop();
    widget.player.markPrologue();
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Quiet(child: _body(context));

  Widget _body(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final game = _game;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_step == _Step.film) CustomPaint(painter: _FilmPainter(_t)),
          if (game != null)
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => game.pointerDown(e.localPosition, e.pointer),
              onPointerMove: (e) => game.pointerMove(e.localPosition, e.pointer),
              onPointerUp: (e) => game.pointerUp(e.pointer),
              onPointerCancel: (e) => game.pointerUp(e.pointer),
              child: GameWidget(game: game),
            ),
          if (_step == _Step.film) ...[
            _caption(tr('On raconte qu\'un monstre dort tout au fond…', 'They say a monster sleeps at the very bottom…'), 0.5, _surface, pad),
            _caption(tr('Ce soir, ta ligne descend plus loin que toutes les autres.', 'Tonight, your line goes deeper than any other.'), _surface + 0.5, _descent, pad),
            _caption(tr('…Quelque chose te regarde.', '…Something is watching you.'), _descent + 0.5, _film - 0.6, pad),
          ],
          if (_step == _Step.fight && !_breaking)
            Positioned(
              left: 24,
              right: 24,
              bottom: pad.bottom + 22,
              child: IgnorePointer(
                child: Parchment(
                  child: Text(tr('Touche le cercle quand il devient doré !', 'Tap the circle when it turns gold!'),
                      textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                ),
              ),
            ),
          if (_step == _Step.snap) _ending(pad),
          Positioned(
            right: 12,
            top: pad.top + 10,
            child: GestureDetector(
              onTap: () {
                if (_last.inMilliseconds >= rareSkipAfter * 1000) _leave();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(color: const Color(0xCCFFFDF7), borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('Passer', 'Skip'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
                  const SizedBox(width: 4),
                  const Icon(Icons.fast_forward_rounded, size: 18, color: Sea.ink),
                ]),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Texte d'un plan, en fondu entre [from] et [to].
  Widget _caption(String text, double from, double to, EdgeInsets pad) {
    final a = min((_t - from) / 0.6, (to - _t) / 0.5).clamp(0.0, 1.0);
    return Positioned(
      left: 24,
      right: 24,
      bottom: pad.bottom + 60,
      child: IgnorePointer(
        child: Opacity(opacity: a, child: Parchment(child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 17, height: 1.3)))),
      ),
    );
  }

  /// Le noir, puis le retour à la petite canne.
  Widget _ending(EdgeInsets pad) {
    final dark = (_t / 0.6).clamp(0.0, 1.0);
    final story = ((_t - 0.6) / 0.6).clamp(0.0, 1.0);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: const Color(0xFF020A12).withValues(alpha: 0.9 * dark)),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Opacity(
              opacity: story,
              child: IgnorePointer(
                ignoring: story < 0.6,
                child: WoodPanel(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(tr('CLAC ! La ligne casse.', 'SNAP! The line breaks.'),
                        textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB4532A), fontWeight: FontWeight.w900, fontSize: 21)),
                    const SizedBox(height: 10),
                    Text(
                        tr('Le monstre retourne au fond. Reprends ta petite canne : un jour, tu seras assez fort pour aller le chercher.',
                            'The monster sinks back into the dark. Take your little rod again: one day you will be strong enough to go and get it.'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Sea.ink, fontSize: 15, height: 1.35)),
                    const SizedBox(height: 18),
                    RopeButton.fish(label: tr('Pêcher', 'Fish'), onTap: _leave),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// La cinématique : le bateau le soir, la descente à toute vitesse, puis le monstre qui sort du noir.
class _FilmPainter extends CustomPainter {
  _FilmPainter(this.t);
  final double t;

  static const _surface = _PrologueScreenState._surface, _descent = _PrologueScreenState._descent, _film = _PrologueScreenState._film;

  /// Poissons croisés en descendant : espèce, moment de passage, place en largeur, sens.
  static const _passing = [
    ('sardine', 4.3, 0.22, 1.0),
    ('maquereau', 4.8, 0.78, -1.0),
    ('dorade', 5.4, 0.3, -1.0),
    ('thon', 5.9, 0.72, 1.0),
    ('raie_manta', 6.5, 0.28, 1.0),
    ('baudroie', 7.2, 0.76, -1.0),
    ('dragon_abysses', 7.8, 0.25, 1.0),
    ('grenadier', 8.4, 0.7, -1.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // La caméra reste en surface, puis suit l'hameçon : la mer remonte et sort de l'écran.
    final dive = Curves.easeInOut.transform(((t - _surface) / (_descent - _surface)).clamp(0.0, 1.0));
    final horizon = h * 0.36 - Curves.easeIn.transform(((t - _surface + 0.3) / 1.4).clamp(0.0, 1.0)) * h * 0.9;
    final water = Rect.fromLTRB(0, max(0, horizon), w, h);
    canvas.drawRect(
      water,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
          Color.lerp(const Color(0xFF12708A), const Color(0xFF03101C), dive)!,
          Color.lerp(const Color(0xFF07374C), const Color(0xFF01060C), dive)!,
        ]).createShader(water),
    );
    final bob = sin(t * 1.6) * 2;
    final boatAt = Offset(w / 2 - 50, horizon + bob);
    if (horizon > -h * 0.3) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, 0, w, max(0, horizon)));
      drawSky(canvas, w, horizon, t);
      // Le soir tombe.
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x88101B45));
      canvas.restore();
    }
    // Dessiné même une fois sorti de l'écran : le fil garde ainsi son point de départ, et l'hameçon ne saute pas.
    final rod = drawBoat(canvas, boatAt, tilt: sin(t * 1.1) * 0.03);
    final tip = Offset(rod.dx, max(-20, rod.dy));

    // L'hameçon file vers le milieu de l'écran.
    final sink = Curves.easeInOut.transform(((t - 2.6) / 2.6).clamp(0.0, 1.0));
    var hook = Offset(tip.dx + (w / 2 - tip.dx) * dive + sin(t * 2.3) * 6 * dive, tip.dy + 46 + (h * 0.36 - tip.dy - 46) * sink);

    // Les poissons croisés, de plus en plus vite.
    for (final (id, at, x, dir) in _passing) {
      final k = (t - at) / 1.5 + 0.5;
      if (k < 0 || k > 1) continue;
      final s = speciesById(id);
      drawFish(canvas, s, Offset(w * x + dir * (k - 0.5) * 60, h * (1.15 - 1.3 * k)), length: min(s.length * 0.9, w * 0.34), dir: dir, wobble: t * 8);
    }
    // Bulles qui filent vers le haut.
    if (t > _surface && t < _descent) {
      final bubble = Paint()..color = const Color(0x55E6F6FF);
      for (var i = 0; i < 24; i++) {
        final y = h - ((t * (320 + i * 23) + i * 197) % (h + 40));
        canvas.drawCircle(Offset((i * 83.0) % w, y), 1.5 + i % 3, bubble);
      }
    }

    // Le monstre : une ombre qui approche, puis se jette sur l'hameçon.
    if (t > _descent - 0.2) {
      final s = speciesById(_monster);
      final creep = Curves.easeOut.transform(((t - _descent) / 2.4).clamp(0.0, 1.0));
      final rush = Curves.easeInCubic.transform(((t - (_film - 1.1)) / 1.0).clamp(0.0, 1.0));
      // Il finit exactement là où le combat commence (même taille, même place) : aucun saut entre les deux.
      final len = lerpDouble(w * (0.8 + 0.35 * creep), min(w * 0.8, 300.0), rush)!;
      final far = Offset(-w * 0.4, h * 0.8), near = Offset(w * 0.02, h * 0.6);
      final lurking = Offset.lerp(far, near, creep)!;
      final at = Offset.lerp(lurking, Offset(w / 2, h * 0.61), rush)!;
      // Il happe l'hameçon au passage et l'emporte dans sa gueule.
      hook = Offset.lerp(hook, at + fishMouthOffset(s, len), rush)!;
      canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: ((t - _descent + 0.2) / 0.8).clamp(0.0, 1.0)));
      drawFish(canvas, s, at, length: len, wobble: t * 3);
      // Il n'apparaît vraiment qu'en entrant dans la lumière.
      drawFish(canvas, s, at, length: len, wobble: t * 3, silhouette: true, silhouetteColor: Color.fromRGBO(1, 6, 12, 0.92 * (1 - rush)));
      canvas.restore();
    }

    // La ligne, l'hameçon et sa lumière.
    canvas.drawLine(tip, hook + hookEye, Paint()..color = const Color(0xAAFFFFFF)..strokeWidth = 1.4);
    if (dive > 0) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(colors: [Colors.transparent, const Color(0xFF01060C).withValues(alpha: 0.82 * dive)], stops: const [0.25, 1])
              .createShader(Rect.fromCircle(center: hook, radius: w * 0.75)),
      );
    }
    drawHook(canvas, hook);

    // La profondeur défile.
    if (t > _surface && t < _film - 1.1) {
      final text = TextPainter(
        text: TextSpan(text: '${(1450 * dive).round()} m', style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 26, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(18, 54));
    }

    // Éclair au moment où il mord.
    final bite = ((t - (_film - 0.2)) / 0.2).clamp(0.0, 1.0);
    if (bite > 0) canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: bite));
  }

  @override
  bool shouldRepaint(_FilmPainter old) => old.t != t;
}
