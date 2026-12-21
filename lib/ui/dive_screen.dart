import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/upgrades.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import 'sheets.dart' show SettingsButton, showSettingsSheet;

/// Écran de plongée : affiche le jeu Flame et lui transmet le doigt.
/// Se ferme tout seul en renvoyant un [DiveOutcome].
class DiveScreen extends StatefulWidget {
  const DiveScreen({super.key, required this.stats, this.tutorial = false, this.reelTutorial = false, this.intro = const [], this.seed});

  /// Même mer pour tout le monde (plongée de la semaine).
  final int? seed;

  final DiveStats stats;
  final List<IntroFish> intro;
  final bool tutorial;
  final bool reelTutorial;

  @override
  State<DiveScreen> createState() => _DiveScreenState();
}

class _DiveScreenState extends State<DiveScreen> with WidgetsBindingObserver {
  late final DiveGame game = DiveGame(
    stats: widget.stats,
    tutorial: widget.tutorial,
    reelTutorial: widget.reelTutorial,
    intro: widget.intro,
    seed: widget.seed,
    onEnd: (outcome) {
      if (mounted) Navigator.of(context).pop(outcome);
    },
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: ValueListenableBuilder<bool>(
        valueListenable: Feel.hideUi,
        builder: (context, hidden, _) => Stack(
          children: [
            // Le doigt n'est transmis au jeu que sur la zone de jeu (pas sur le bouton réglages).
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onDoubleTap: hidden ? () => Feel.setHideUi(false) : null,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => game.pointerDown(e.localPosition, e.pointer),
                  onPointerMove: (e) => game.pointerMove(e.localPosition, e.pointer),
                  onPointerUp: (e) => game.pointerUp(e.pointer),
                  onPointerCancel: (e) => game.pointerUp(e.pointer),
                  child: GameWidget(game: game),
                ),
              ),
            ),
            // Même roue des réglages que sur l'accueil : met en pause (masquée en mode captures).
            if (!hidden)
              Positioned(
                right: 4,
                top: MediaQuery.paddingOf(context).top + 30,
                child: SettingsButton(onTap: _pause),
              ),
          ],
        ),
      ),
    );
  }

  bool _paused = false;

  Future<void> _pause() async {
    if (_paused) return;
    _paused = true;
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
