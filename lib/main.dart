import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game/feel.dart';
import 'game/notifier.dart';
import 'game/sprites.dart';
import 'state/play_games.dart';
import 'state/updates.dart';
import 'state/player.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Plein écran : barres du système cachées (un glissement depuis le bord les rappelle).
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  // Son coupé quand l'appli passe en arrière-plan.
  AppLifecycleListener(onStateChange: (s) {
    Feel.setPaused(s != AppLifecycleState.resumed);
    if (s == AppLifecycleState.paused) PlayGames.instance.onPause();
  });
  runApp(const FishingEvolvedApp());
}

/// Tout ce qui doit être prêt avant l'accueil.
Future<Player> _boot() async {
  // Nouvelle version ? La question part tout de suite, la réponse attend l'accueil.
  Updates.start();
  await Sprites.load();
  await Feel.init().timeout(const Duration(seconds: 4), onTimeout: () {});
  Feel.ambience(Ambience.surface);
  await Notifier.init().timeout(const Duration(seconds: 3), onTimeout: () {});
  final player = Player();
  await player.load();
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
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          ?child,
          const _FpsBadge(),
        ],
      ),
      home: const SplashScreen(),
    );
  }
}

/// Compteur de FPS discret en haut à droite (masqué en mode capture d'écran).
class _FpsBadge extends StatefulWidget {
  const _FpsBadge();

  @override
  State<_FpsBadge> createState() => _FpsBadgeState();
}

class _FpsBadgeState extends State<_FpsBadge> {
  final ValueNotifier<int> _fps = ValueNotifier<int>(60);
  int _frames = 0;
  DateTime _windowStart = DateTime.now();

  void _onTimings(List<FrameTiming> timings) {
    _frames += timings.length;
    final now = DateTime.now();
    final ms = now.difference(_windowStart).inMilliseconds;
    if (ms >= 500) {
      final val = (_frames * 1000 / ms).round().clamp(1, 240);
      if (mounted && _fps.value != val) _fps.value = val;
      _frames = 0;
      _windowStart = now;
    }
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _fps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Feel.hideUi,
      builder: (context, hidden, _) {
        if (hidden) return const SizedBox.shrink();
        return IgnorePointer(
          child: SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, right: 6),
                child: ValueListenableBuilder<int>(
                  valueListenable: _fps,
                  builder: (_, v, _) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$v FPS',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        decoration: TextDecoration.none,
                      ),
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

/// Écran de démarrage : logo et titre pendant le chargement, puis fondu vers l'accueil.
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

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final results = await Future.wait<Object?>([
      (widget.boot ?? _boot)(),
      Future<void>.delayed(const Duration(milliseconds: 1300)),
    ]);
    if (!mounted) return;
    final player = results.first as Player;
    Navigator.of(context).pushReplacement(PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 500),
      pageBuilder: (_, _, _) => HomeScreen(player: player),
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                          child: Image.asset('assets/ui/logo.png', fit: BoxFit.cover),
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
