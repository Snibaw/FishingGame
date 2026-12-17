import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game/feel.dart';
import 'game/sprites.dart';
import 'state/player.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Plein écran : barres du système cachées (un glissement depuis le bord les rappelle).
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await Sprites.load();
  await Feel.init().timeout(const Duration(seconds: 4), onTimeout: () {});
  Feel.ambience(Ambience.surface);
  // Son coupé quand l'appli passe en arrière-plan.
  AppLifecycleListener(onStateChange: (s) => Feel.setPaused(s != AppLifecycleState.resumed));
  final player = Player();
  await player.load();
  runApp(FishingEvolvedApp(player: player));
}

class FishingEvolvedApp extends StatelessWidget {
  const FishingEvolvedApp({super.key, required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fishing Evolved',
      debugShowCheckedModeBanner: false,
      theme: Sea.materialTheme(),
      home: HomeScreen(player: player),
    );
  }
}
