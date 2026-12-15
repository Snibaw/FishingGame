import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../game/dive_game.dart';
import '../state/player.dart';
import 'dive_screen.dart';
import 'sheets.dart';

const String buildNumber = String.fromEnvironment('BUILD', defaultValue: 'dev');

/// La surface : le bateau, l'or, le niveau, et le bouton pour plonger.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.player});

  final Player player;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _waves =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  final _rng = Random();
  String? _lastMessage;

  Player get player => widget.player;

  @override
  void dispose() {
    _waves.dispose();
    super.dispose();
  }

  Future<void> _dive() async {
    final outcome = await Navigator.of(context).push<DiveOutcome>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => DiveScreen(stats: player.stats),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
    if (!mounted) return;
    player.registerDive();
    if (outcome == null) {
      setState(() => _lastMessage = 'Plongée abandonnée.');
      return;
    }
    final daily = Player.dailySpecies(DateTime.now());
    final stats = player.stats;
    final before = player.level;
    final results = [
      for (final h in outcome.catches)
        player.registerCatch(Catch.roll(
          h.species,
          _rng,
          stats.sellMultiplier,
          variant: h.variant,
          mutation: h.mutation,
          isDaily: h.species.id == daily.id,
          xpMult: stats.cards.xpMult,
          scaleMult: stats.cards.scaleMult,
        )),
    ];
    final rewards = player.openChests([for (final c in outcome.chests) (c.tier, c.depth)]);
    setState(() {
      if (results.isEmpty) {
        _lastMessage = 'Rien cette fois… (${outcome.maxDepth.round()} m)';
      } else {
        final gold = results.fold<int>(0, (a, c) => a + c.value);
        _lastMessage = '${results.map((c) => c.species.name).join(', ')} : +$gold or';
      }
      if (outcome.chestsLost > 0) {
        _lastMessage = '${_lastMessage!}\nÉchec : ${outcome.chestsLost > 1 ? '${outcome.chestsLost} coffres perdus' : 'coffre perdu'}, aucun poisson ferré.';
      }
    });
    for (var i = 0; i < results.length; i++) {
      if (!mounted) return;
      final last = i == results.length - 1;
      await showCatchDialog(context, results[i], before, last ? player.level : before);
    }
    if (rewards.isNotEmpty && mounted) await showChestDialog(context, rewards);
    await _pickPendingCards();
  }

  Future<void> _pickPendingCards() async {
    while (player.pendingCardPicks > 0 && mounted) {
      final card = await showCardPickDialog(context, player, _rng);
      player.pickCard(card);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final (cur, need) = player.levelProgress;
          return Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _waves,
                  builder: (_, _) => CustomPaint(painter: _SeaPainter(_waves.value * 2 * pi)),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _Pill(icon: Icons.monetization_on, text: '${player.gold}', color: const Color(0xFFFFD54F)),
                          const SizedBox(width: 8),
                          _Pill(icon: Icons.hexagon, text: '${player.scales}', color: const Color(0xFF9CE6C9)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _Pill(
                              icon: Icons.star,
                              text: 'Niv. ${player.level}',
                              color: const Color(0xFF8BE9FD),
                              progress: cur / need,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _DailyFish(species: Player.dailySpecies(DateTime.now()), known: player.bestiary.containsKey(Player.dailySpecies(DateTime.now()).id)),
                      const Spacer(),
                      if (player.pendingCardPicks > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFBA68C8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                              ),
                              onPressed: _pickPendingCards,
                              icon: const Icon(Icons.style),
                              label: Text('Choisir une carte (${player.pendingCardPicks})',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ),
                      if (_lastMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(_lastMessage!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 16, shadows: [
                                Shadow(color: Colors.black54, blurRadius: 6),
                              ])),
                        ),
                      SizedBox(
                        width: double.infinity,
                        height: 64,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFF8A50),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                          onPressed: _dive,
                          icon: const Icon(Icons.arrow_downward, size: 28),
                          label: const Text('Lancer la ligne', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _MenuButton(
                              icon: Icons.build,
                              label: 'Canne',
                              onTap: () => showUpgradesSheet(context, player),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MenuButton(
                              icon: Icons.style,
                              label: 'Cartes ${player.cards.length}',
                              onTap: () => showCardsSheet(context, player),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MenuButton(
                              icon: Icons.menu_book,
                              label: '${player.bestiary.length}/${allSpecies.length}',
                              onTap: () => showBestiarySheet(context, player),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onLongPress: _confirmReset,
                        child: Text('build $buildNumber · ${player.dives} plongées',
                            style: const TextStyle(color: Colors.white38, fontSize: 11)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Appui long sur le numéro de build : remise à zéro de la sauvegarde (pratique pour tester).
  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Effacer la sauvegarde ?'),
        content: const Text('Or, écailles, niveau, améliorations, cartes et bestiaire repartent de zéro.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Effacer')),
        ],
      ),
    );
    if (ok == true) {
      await player.reset();
      setState(() => _lastMessage = null);
    }
  }
}

/// Le poisson du jour : valeur ×3 et écailles ×2 s'il est pêché avant minuit.
class _DailyFish extends StatelessWidget {
  const _DailyFish({required this.species, required this.known});

  final Species species;
  final bool known;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x99062033),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x66FF8A50)),
      ),
      child: Row(
        children: [
          FishIcon(species: species, size: 56, silhouette: !known),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Poisson du jour', style: TextStyle(color: Color(0xFFFF8A50), fontWeight: FontWeight.bold)),
                Text(
                  known
                      ? '${species.name} : valeur ×3 jusqu\'à minuit'
                      : 'Espèce inconnue, ${species.minDepth.round()}–${species.maxDepth.round()} m : valeur ×3',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.color, this.progress});

  final IconData icon;
  final String text;
  final Color color;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: const Color(0x99062033), borderRadius: BorderRadius.circular(30)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
          if (progress != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  color: color,
                  backgroundColor: Colors.white12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xCC0D2740),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}

/// Décor de la surface : ciel, soleil, mer et barque qui tangue.
class _SeaPainter extends CustomPainter {
  _SeaPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final horizon = h * 0.42;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF7EC8E3), Color(0xFFFFD9B0)],
        ).createShader(Rect.fromLTWH(0, 0, w, horizon)),
    );
    canvas.drawCircle(Offset(w * 0.78, horizon * 0.45), 34, Paint()..color = const Color(0xFFFFF1C1));
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, w, h - horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3FA7D6), Color(0xFF0E4A73), Color(0xFF07263F)],
        ).createShader(Rect.fromLTWH(0, horizon, w, h - horizon)),
    );
    // Vagues.
    for (var i = 0; i < 6; i++) {
      final y = horizon + 18 + i * 34.0;
      final path = Path()..moveTo(0, y);
      for (double x = 0; x <= w; x += 10) {
        path.lineTo(x, y + sin(x / 30 + t + i) * 3);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.18 - i * 0.025),
      );
    }
    // Barque.
    final c = Offset(w / 2, horizon + 6 + sin(t) * 3);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(sin(t) * 0.04);
    final hull = Path()
      ..moveTo(-70, -20)
      ..lineTo(70, -20)
      ..quadraticBezierTo(58, 10, 36, 10)
      ..lineTo(-40, 10)
      ..quadraticBezierTo(-60, 8, -70, -20)
      ..close();
    canvas.drawPath(hull, Paint()..color = const Color(0xFF8D5A3B));
    canvas.drawRect(const Rect.fromLTWH(-70, -25, 140, 6), Paint()..color = const Color(0xFFB07A52));
    final rod = Paint()
      ..color = const Color(0xFF5D4037)
      ..strokeWidth = 3;
    canvas.drawLine(const Offset(10, -25), const Offset(40, -85), rod);
    canvas.drawLine(
      const Offset(40, -85),
      Offset(58, 30 + sin(t * 2) * 4),
      Paint()
        ..color = Colors.white54
        ..strokeWidth = 1,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SeaPainter old) => old.t != t;
}
