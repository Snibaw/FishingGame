import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/upgrades.dart';
import '../game/dive_game.dart';

/// Écran de plongée : affiche le jeu Flame et lui transmet le doigt.
/// Se ferme tout seul en renvoyant un [DiveOutcome].
class DiveScreen extends StatefulWidget {
  const DiveScreen({super.key, required this.stats, this.tutorial = false, this.reelTutorial = false});

  final DiveStats stats;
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

  /// Pause automatique quand on quitte l'appli (appel, notification…).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      game.pointerUp();
      game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => game.pointerDown(e.localPosition),
        onPointerMove: (e) => game.pointerMove(e.localPosition),
        onPointerUp: (_) => game.pointerUp(),
        onPointerCancel: (_) => game.pointerUp(),
        child: GameWidget(game: game),
      ),
    );
  }
}
