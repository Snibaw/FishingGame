import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game/sprites.dart';
import 'state/player.dart';
import 'ui/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Sprites.load();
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F78A8), brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: HomeScreen(player: player),
    );
  }
}
