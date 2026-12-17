import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import '../data/upgrades.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import 'theme.dart';

/// Écran de plongée : affiche le jeu Flame et lui transmet le doigt.
/// Se ferme tout seul en renvoyant un [DiveOutcome].
class DiveScreen extends StatefulWidget {
  const DiveScreen({super.key, required this.stats, this.tutorial = false, this.reelTutorial = false, this.intro = const []});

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
        child: Stack(
          children: [
            GameWidget(game: game),
            // Bouton pause : reprendre, régler le son, ou remonter au bateau.
            Positioned(
              right: 10,
              top: MediaQuery.paddingOf(context).top + 34,
              child: GestureDetector(
                onTap: _pause,
                child: const GameIcon('pause', size: 46),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pause() async {
    game.pointerUp();
    game.pauseEngine();
    final quit = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Pause', textAlign: TextAlign.center, style: Sea.titleStyle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Son'),
                value: Feel.soundOn,
                onChanged: (v) => setD(() => Feel.setSound(v)),
              ),
              SwitchListTile(
                title: const Text('Vibrations'),
                value: Feel.hapticsOn,
                onChanged: (v) => setD(() => Feel.setHaptics(v)),
              ),
              const SizedBox(height: 8),
              RopeButton(label: 'Reprendre', color: Sea.teal, shadow: Sea.tealShadow, onTap: () => Navigator.pop(ctx, false)),
              const SizedBox(height: 10),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Abandonner et remonter')),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (quit == true) {
      Navigator.of(context).pop();
    } else {
      game.resumeEngine();
    }
  }
}
