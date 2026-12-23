import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../state/crash_report.dart';
import '../state/crew.dart';
import '../state/live.dart';
import '../lang.dart';
import 'sheets.dart' show SettingsButton, showSettingsSheet;
import 'theme.dart';

/// Écran de plongée : affiche le jeu Flame et lui transmet le doigt.
/// Se ferme tout seul en renvoyant un [DiveOutcome].
class DiveScreen extends StatefulWidget {
  const DiveScreen({super.key, required this.stats, this.tutorial = false, this.reelTutorial = false, this.intro = const [], this.seed, this.boss});

  /// Essai d'un boss : le combat commence tout de suite.
  final Species? boss;

  /// Même mer pour tout le monde (plongée de la semaine).
  final int? seed;

  final DiveStats stats;
  final List<IntroFish> intro;
  final bool tutorial;
  final bool reelTutorial;

  @override
  State<DiveScreen> createState() => _DiveScreenState();
}

class _DiveScreenState extends State<DiveScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final DiveGame game = DiveGame(
    stats: widget.stats,
    tutorial: widget.tutorial,
    reelTutorial: widget.reelTutorial,
    intro: widget.intro,
    seed: widget.seed,
    // Pas de rencontres pendant les premières plongées ni à l'entraînement contre un boss.
    lively: !widget.tutorial && widget.boss == null,
    onEnd: (outcome) {
      if (mounted) Navigator.of(context).pop(outcome);
    },
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    CrashReport.event('debut de plongee');
    // Les équipiers voient où en est la plongée.
    _tell();
    _report = Timer.periodic(const Duration(seconds: 3), (t) {
      _tell();
      CrashReport.now(game.crashState);
      // Un équipier connecté peut vouloir regarder : un signe de vie plus fréquent le découvre vite.
      if (t.tick.isEven && Crew.instance.aboard.isNotEmpty) Crew.instance.beat();
    });
    HardwareKeyboard.instance.addHandler(_onKey);
    if (widget.boss case final b?) {
      // Le jeu connaît sa taille une fois affiché.
      WidgetsBinding.instance.addPostFrameCallback((_) => game.loaded.then((_) => game.startBossTrial(b)));
    }
  }

  late final Timer _report;
  late final LiveCast _cast = LiveCast(frame: () => game.liveFrame(), pace: liveFramePace, onCheer: _cheered);

  /// Le dernier encouragement reçu, affiché un instant à côté de « te regarde ».
  final ValueNotifier<String?> _cheer = ValueNotifier(null);
  Timer? _cheerTimer;
  void _cheered(String from, bool air) {
    final text = mounted ? game.receiveCheer(from, air: air) : null;
    if (text == null) return;
    Feel.light();
    _cheer.value = text;
    _cheerTimer?.cancel();
    _cheerTimer = Timer(const Duration(seconds: 3), () => _cheer.value = null);
  }
  void _tell() {
    final (:depth, :boss) = game.report;
    Crew.instance.doing(boss == null ? MateDoing.dive : MateDoing.boss, what: boss ?? '', depth: depth);
  }

  @override
  void dispose() {
    CrashReport.event('retour de plongee');
    CrashReport.now('Hors plongee');
    _report.cancel();
    _cast.dispose();
    _cheerTimer?.cancel();
    _cheer.dispose();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _steer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Le doigt n'est transmis au jeu que sur la zone de jeu (pas sur le bouton réglages).
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => game.pointerDown(e.localPosition, e.pointer),
              onPointerMove: (e) => game.pointerMove(e.localPosition, e.pointer),
              onPointerUp: (e) => game.pointerUp(e.pointer),
              onPointerCancel: (e) => game.pointerUp(e.pointer),
              child: GameWidget(game: game),
            ),
          ),
          // Qui me regarde en ce moment, et ses encouragements.
          Positioned(
            left: 12,
            bottom: MediaQuery.paddingOf(context).bottom + 10,
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: Listenable.merge([_cast.viewers, _cheer]),
                builder: (_, _) {
                  final names = _cast.viewers.value;
                  return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (_cheer.value case final text?) _tag(Icons.favorite_rounded, Sea.coral, text),
                    if (names.isNotEmpty)
                      _tag(Icons.visibility_rounded, Sea.tealShadow,
                          names.length == 1 ? tr('${names.first} te regarde', '${names.first} is watching') : tr('${names.length} te regardent', '${names.length} watching')),
                  ]);
                },
              ),
            ),
          ),
          // Même roue des réglages que sur l'accueil : met en pause.
          Positioned(
            right: 4,
            top: MediaQuery.paddingOf(context).top + 30,
            child: SettingsButton(onTap: _pause),
          ),
        ],
      ),
    );
  }

  static Widget _tag(IconData icon, Color color, String text) => Container(
        margin: const EdgeInsets.only(top: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xCCFFFDF7), borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12.5)),
        ]),
      );

  // --- Clavier (ordinateur) : les flèches guident comme un doigt posé, Espace touche, Échap met en pause. ---

  static const _keyFinger = -1;
  static final _left = {LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyQ};
  static final _right = {LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD};

  late final Ticker _steer = createTicker(_steerTick);
  Duration _steerLast = Duration.zero;
  double _keyX = 0;

  /// Assez haut pour ne jamais tomber sur un bouton de pouvoir.
  Offset get _keyPoint => Offset(_keyX, game.size.y * 0.3);

  int get _keyDirection {
    final held = HardwareKeyboard.instance.logicalKeysPressed;
    return (held.any(_right.contains) ? 1 : 0) - (held.any(_left.contains) ? 1 : 0);
  }

  bool _onKey(KeyEvent e) {
    if (!mounted || _paused || ModalRoute.of(context)?.isCurrent != true || e is KeyRepeatEvent) return false;
    final key = e.logicalKey, down = e is KeyDownEvent;
    if (_left.contains(key) || _right.contains(key)) {
      if (down && !_steer.isActive) {
        _keyX = game.targetX;
        _steerLast = Duration.zero;
        game.pointerDown(_keyPoint, _keyFinger);
        _steer.start();
      } else if (_keyDirection == 0) {
        _releaseKeys();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.space) {
      if (down) {
        final ready = game.phase == DivePhase.descending ? game.slots.indexWhere((s) => s.ready) : -1;
        if (!_steer.isActive) _keyX = game.targetX;
        game.pointerDown(ready >= 0 ? game.powerButtonOf(ready) : _keyPoint, _keyFinger - 1);
      } else {
        game.pointerUp(_keyFinger - 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.escape && down) {
      _pause();
      return true;
    }
    return false;
  }

  void _steerTick(Duration t) {
    final dt = (t - _steerLast).inMicroseconds / 1e6;
    _steerLast = t;
    _keyX = (_keyX + _keyDirection * dt * game.size.x * 1.3).clamp(14.0, game.size.x - 14.0);
    game.pointerMove(_keyPoint, _keyFinger);
  }

  void _releaseKeys() {
    if (!_steer.isActive) return;
    _steer.stop();
    game.pointerUp(_keyFinger);
  }

  bool _paused = false;

  Future<void> _pause() async {
    if (_paused) return;
    _paused = true;
    _releaseKeys();
    game.pointerUp();
    game.pauseEngine();
    final quit = await showSettingsSheet(context, inDive: true);
    _paused = false;
    if (!mounted) return;
    if (quit) {
      Navigator.of(context).pop();
    } else {
      game.pointerUp();
      game.resumeEngine();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      game.pointerUp();
      // La pause reste active tant que le menu est ouvert.
      if (!_paused) game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }
}
