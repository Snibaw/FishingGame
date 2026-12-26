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
import 'ui/web_fonts.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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

/// Écran de démarrage : l'intro Snibaw, puis le logo et le titre tant que le chargement n'est pas fini.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.boot});

  /// Remplaçable dans les tests.
  final Future<Player> Function()? boot;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..forward();

  final _snibawDone = Completer<void>();
  bool _showSnibaw = true;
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
        return player;
      }),
      _snibawDone.future,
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

  void _endSnibaw() {
    setState(() => _showSnibaw = false);
    _snibawDone.complete();
  }

  static Route<void> _fadeTo(Widget page) => PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      );

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final splash = Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Sea.title, Color(0xFF0B5F73), Sea.ink],
          ),
        ),
        child: SizedBox.expand(
          child: AnimatedBuilder(
            animation: _intro,
            builder: (context, _) {
              final t = Curves.easeOutBack.transform(_intro.value.clamp(0.0, 1.0));
              final fade = Curves.easeOut.transform((_intro.value * 1.6).clamp(0.0, 1.0));
              final titleT = Curves.easeOut.transform(((_intro.value - 0.35) / 0.65).clamp(0.0, 1.0));
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Opacity(
                    opacity: fade,
                    child: Transform.scale(
                      scale: 0.6 + 0.4 * t,
                      child: Container(
                        width: 190,
                        height: 190,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(44),
                          border: Border.all(color: Sea.cream, width: 5),
                          boxShadow: const [
                            BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 10)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(39),
                          child: Image.asset('assets/ui/logo.webp', fit: BoxFit.cover),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Opacity(
                    opacity: titleT,
                    child: Transform.translate(
                      offset: Offset(0, 16 * (1 - titleT)),
                      child: const _SplashTitle(),
                    ),
                  ),
                  const SizedBox(height: 40),
                  Opacity(
                    opacity: titleT,
                    child: const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Sea.gold),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        splash,
        if (_showSnibaw) SnibawIntro(onDone: _endSnibaw, canSkip: () => _loaded),
      ],
    );
  }
}

/// « Fishing Evolved » en lettres crème bordées d'encre, « Evolved » en or.
class _SplashTitle extends StatelessWidget {
  const _SplashTitle();

  Widget _word(String text, Color fill, double size) {
    final base = TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontFamily: 'serif',
      letterSpacing: 1.5,
      height: 1.0,
      decoration: TextDecoration.none,
    );
    return Stack(children: [
      Text(text,
          style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 7
                ..strokeJoin = StrokeJoin.round
                ..color = Sea.ink)),
      Text(text, style: base.copyWith(color: fill)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      _word('FISHING', Sea.cream, 44),
      const SizedBox(height: 4),
      _word('EVOLVED', Sea.gold, 38),
    ]);
  }
}
