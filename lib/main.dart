import 'dart:async' show Completer;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/species.dart';
import 'lang.dart';
import 'game/feel.dart';
import 'game/notifier.dart';
import 'game/sprites.dart';
import 'state/boat_places.dart';
import 'state/crash_report.dart';
import 'state/online.dart';
import 'state/push.dart';
import 'state/updates.dart';
import 'state/player.dart';
import 'ui/app_layer.dart';
import 'ui/home_screen.dart';
import 'ui/intro.dart';
import 'ui/prologue.dart';
import 'ui/theme.dart';
import 'ui/web_intro.dart';
import 'ui/web_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Le son de l'intro se prépare tout de suite, pour partir avec elle. Sur le site, c'est la page qui le joue.
  if (!kIsWeb) Feel.loadIntro().ignore();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Plein écran : barres du système cachées (un glissement depuis le bord les rappelle).
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // Son coupé quand l'appli passe en arrière-plan.
  AppLifecycleListener(onStateChange: (s) {
    Feel.setPaused(s != AppLifecycleState.resumed);
    CrashReport.event('jeu ${s.name}');
    // « hidden » : le seul signal donné par un navigateur quand on change d'onglet ou d'appli.
    if (s == AppLifecycleState.hidden) Online.instance.flush();
    if (s == AppLifecycleState.resumed) Online.instance.sync();
  });
  WidgetsBinding.instance.platformDispatcher.onLocaleChanged = Lang.onDeviceChange;
  await Lang.init();
  if (kIsWeb) await loadWebFonts();
  runApp(const FishingEvolvedApp());
}

/// Tout ce qui doit être prêt avant l'accueil.
Future<Player> _boot() async {
  // Nouvelle version ? La question part tout de suite, la réponse attend l'accueil.
  Updates.start();
  // Sons, notifications, images et partie en ligne se préparent en même temps : l'accueil arrive plus vite.
  final sounds = Feel.init()..ignore();
  final notifier = Future.wait([Notifier.init(), Push.init()]).then((_) {})..ignore();
  final player = Player();
  await player.load();
  Species.crabNear = () => player.crabHunted;
  final sprites = Sprites.load(world: player.world);
  // La partie jouée sur un autre appareil arrive avant l'accueil.
  await Future.wait([Online.instance.start(player), sprites]);
  // Les places des personnages sur les bateaux : la dernière liste connue, puis celle du serveur.
  await BoatPlaces.instance.start();
  // Le jeu s'est arrêté brutalement la dernière fois ? Le rapport part sans faire attendre.
  CrashReport.send().ignore();
  await Sprites.focus(player.world); // Elle peut être dans un autre monde.
  await sounds.timeout(const Duration(seconds: 4), onTimeout: () {});
  await notifier.timeout(const Duration(seconds: 3), onTimeout: () {});
  return player;
}

class FishingEvolvedApp extends StatelessWidget {
  const FishingEvolvedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fishing Evolved',
      debugShowCheckedModeBanner: false,
      theme: Sea.materialTheme(),
      navigatorKey: appNavigator,
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          ?child,
          const AppLayer(),
          const _FpsBadge(),
        ],
      ),
      home: const SplashScreen(),
    );
  }
}

/// Compteur de FPS discret en haut à droite.
class _FpsBadge extends StatelessWidget {
  const _FpsBadge();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Feel.currentFps,
      builder: (context, _) {
        if (!Feel.showFps) return const SizedBox.shrink();
        return IgnorePointer(
          child: SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, right: 6),
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      tr('${Feel.currentFps.value} images/s', '${Feel.currentFps.value} fps'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Écran de démarrage : l'intro Snibaw, qui reste affichée tant que le chargement n'est pas fini.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.boot});

  /// Remplaçable dans les tests.
  final Future<Player> Function()? boot;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final _introDone = Completer<void>();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final results = await Future.wait<Object?>([
      (widget.boot ?? _boot)().then((player) {
        _loaded = true;
        webIntroReady();
        return player;
      }),
      _introDone.future,
    ]);
    if (!mounted) return;
    final player = results.first as Player;
    // La musique attend la fin de l'intro, qui a son propre son.
    Feel.ambience(Ambience.surface);
    Navigator.of(context).pushReplacement(_fadeTo(player.needsPrologue
        // Toute première partie : le prologue, puis l'accueil.
        ? Builder(builder: (c) => PrologueScreen(player: player, onDone: () => Navigator.of(c).pushReplacement(_fadeTo(HomeScreen(player: player)))))
        : HomeScreen(player: player)));
  }

  static Route<void> _fadeTo(Widget page) => PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      );

  @override
  Widget build(BuildContext context) => SnibawIntro(onDone: _introDone.complete, loaded: () => _loaded);
}
