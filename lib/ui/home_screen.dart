import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/features.dart';
import '../data/species.dart';
import '../game/boat_painter.dart';
import '../game/fish_painter.dart';
import '../game/scenery.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'dive_screen.dart';
import 'fx.dart';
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
    Feel.ambience(Ambience.fond);
    final outcome = await Navigator.of(context).push<DiveOutcome>(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => DiveScreen(
          stats: player.stats..cards.variantLuck *= player.debugLuck,
          tutorial: player.dives < 2,
        ),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
    Feel.ambience(Ambience.surface);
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
          isDaily: player.dailyActive && h.species.id == daily.id,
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
    for (final c in results) {
      if (!mounted) return;
      await showCatchReveal(context, c);
    }
    if (rewards.isNotEmpty && mounted) await showChestDialog(context, rewards);
    if (player.level > before && mounted) await showLevelUp(context, player, before, player.level);
    await _pickPendingCards();
  }

  Future<void> _pickPendingCards() async {
    while (player.pendingCardPicks > 0 && mounted) {
      final card = await showCardDraw(context, player, _rng);
      player.pickCard(card);
    }
  }

  /// Tap sur un bouton : on note que l'élément a été vu, puis on ouvre l'écran.
  void _open(Feature f, VoidCallback open) {
    Feel.play(Sfx.clic);
    player.markSeen(f);
    open();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final (cur, need) = player.levelProgress;
          final started = player.dives > 0;
          final newFeature = Feature.values.where(player.isNew).firstOrNull;
          final daily = Player.dailySpecies(DateTime.now());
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
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      if (started)
                        Row(
                          children: [
                            _Pill(icon: Icons.monetization_on_rounded, text: '${player.gold}', color: const Color(0xFFFFD166)),
                            if (player.scales > 0) ...[
                              const SizedBox(width: 8),
                              _Pill(icon: Icons.hexagon_rounded, text: '${player.scales}', color: const Color(0xFF9CE6C9)),
                            ],
                            const SizedBox(width: 8),
                            Expanded(
                              child: _Pill(
                                icon: Icons.star_rounded,
                                text: 'Niv. ${player.level}',
                                color: const Color(0xFF8BE9FD),
                                progress: cur / need,
                              ),
                            ),
                            IconButton(
                              onPressed: _settings,
                              icon: const Icon(Icons.settings_rounded, color: Colors.white70),
                              tooltip: 'Réglages',
                            ),
                          ],
                        ),
                      if (player.unlocked(Feature.poissonDuJour)) ...[
                        const SizedBox(height: 10),
                        _DailyFish(species: daily, known: player.bestiary.containsKey(daily.id)),
                      ],
                      const Spacer(),
                      if (newFeature != null)
                        _TipBubble(feature: newFeature, onOk: () => player.markSeen(newFeature))
                      else if (_lastMessage != null)
                        _Glass(
                          child: Text(_lastMessage!,
                              textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
                        ),
                      const SizedBox(height: 14),
                      if (player.pendingCardPicks > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _RoundAction(
                            icon: Icons.style_rounded,
                            label: player.nextPickIsStarter ? 'Carte offerte !' : 'Choisir une carte (${player.pendingCardPicks})',
                            color: const Color(0xFFBA68C8),
                            onTap: () => _open(Feature.cartes, _pickPendingCards),
                            pulse: _waves,
                          ),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: player.unlocked(Feature.canne)
                                ? _FeatureButton(
                                    icon: Icons.phishing_rounded,
                                    label: 'Canne',
                                    highlight: player.isNew(Feature.canne),
                                    badge: player.newUpgrades.isNotEmpty,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.canne, () async {
                                      await showUpgradesSheet(context, player);
                                      player.markUpgradesSeen();
                                    }),
                                  )
                                : const SizedBox(),
                          ),
                          _CastButton(onTap: _dive, pulse: _waves, firstTime: !started),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (player.unlocked(Feature.bestiaire))
                                  _FeatureButton(
                                    icon: Icons.menu_book_rounded,
                                    label: 'Bestiaire',
                                    highlight: player.isNew(Feature.bestiaire),
                                    badge: player.unclaimedSpecies > 0,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.bestiaire, () => showBestiarySheet(context, player)),
                                  ),
                                if (player.unlocked(Feature.bestiaire) && player.unlocked(Feature.cartes))
                                  const SizedBox(height: 10),
                                if (player.unlocked(Feature.cartes))
                                  _FeatureButton(
                                    icon: Icons.style_rounded,
                                    label: 'Cartes',
                                    highlight: player.isNew(Feature.cartes) && player.pendingCardPicks == 0,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.cartes, () => showCardsSheet(context, player)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: _debugMenu,
                        onLongPress: _confirmReset,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text('build $buildNumber · ${player.dives} plongées · outils de test',
                              style: const TextStyle(color: Colors.white38, fontSize: 11)),
                        ),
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

  /// Réglages : son et vibrations.
  Future<void> _settings() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0D2740),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Réglages', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                SwitchListTile(
                  title: const Text('Son', style: TextStyle(color: Colors.white)),
                  value: Feel.soundOn,
                  onChanged: (v) => setSheet(() => Feel.setSound(v)),
                ),
                SwitchListTile(
                  title: const Text('Vibrations', style: TextStyle(color: Colors.white)),
                  value: Feel.hapticsOn,
                  onChanged: (v) => setSheet(() => Feel.setHaptics(v)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Menu de test (touche le numéro de build en bas de l'écran).
  Future<void> _debugMenu() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0D2740),
      builder: (ctx) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Text('Outils de test · niveau ${player.level}',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(width: double.infinity),
                FilledButton(onPressed: player.debugLevelUp, child: const Text('+1 niveau')),
                FilledButton(
                  onPressed: () {
                    for (var i = 0; i < 5; i++) {
                      player.debugLevelUp();
                    }
                  },
                  child: const Text('+5 niveaux'),
                ),
                FilledButton(onPressed: () => player.debugAdd(gold: 1000), child: const Text('+1000 or')),
                FilledButton(onPressed: () => player.debugAdd(scales: 100), child: const Text('+100 écailles')),
                FilledButton(
                  onPressed: () => setState(() => player.debugLuck = player.debugLuck > 1 ? 1 : 50),
                  child: Text(player.debugLuck > 1 ? 'Raretés ×50 : ON' : 'Raretés ×50 : OFF'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _pickPendingCards();
                  },
                  child: const Text('Tirer les cartes en attente'),
                ),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _confirmReset();
                  },
                  child: const Text('Effacer la sauvegarde'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    setState(() {});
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
    return _Glass(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          FishIcon(species: species, size: 52, silhouette: !known),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Poisson du jour', style: TextStyle(color: Color(0xFFFFB37A), fontWeight: FontWeight.bold)),
                Text(
                  known
                      ? '${species.name} : valeur ×3 jusqu\'à minuit'
                      : 'Espèce inconnue, ${species.minDepth.round()}–${species.maxDepth.round()} m',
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

/// Panneau translucide aux coins arrondis.
class _Glass extends StatelessWidget {
  const _Glass({required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0x66072238),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
      child: child,
    );
  }
}

/// Bulle d'explication quand un nouvel élément apparaît.
class _TipBubble extends StatelessWidget {
  const _TipBubble({required this.feature, required this.onOk});

  final Feature feature;
  final VoidCallback onOk;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
      decoration: BoxDecoration(
        color: const Color(0xF2FFF6E8),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nouveau : ${feature.title}',
              style: const TextStyle(color: Color(0xFFE76F51), fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          Text(feature.tip, style: const TextStyle(color: Color(0xFF264653), fontSize: 14)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onOk, child: const Text('Compris', style: TextStyle(color: Color(0xFFE76F51)))),
          ),
        ],
      ),
    );
  }
}

/// Le gros bouton rond pour plonger.
class _CastButton extends StatelessWidget {
  const _CastButton({required this.onTap, required this.pulse, required this.firstTime});

  final VoidCallback onTap;
  final Animation<double> pulse;
  final bool firstTime;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: pulse,
          builder: (_, child) {
            final p = (sin(pulse.value * 2 * pi * 3) + 1) / 2;
            return Container(
              width: 128,
              height: 128,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.15 + 0.25 * p), width: 3 + 3 * p),
              ),
              child: child,
            );
          },
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 108,
              height: 108,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFFB37A), Color(0xFFE76F51)],
                ),
                boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))],
              ),
              child: const Icon(Icons.phishing_rounded, color: Colors.white, size: 52),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(firstTime ? 'Touche pour lancer la ligne' : 'Lancer',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16, shadows: [
              Shadow(color: Colors.black54, blurRadius: 6),
            ])),
      ],
    );
  }
}

/// Bouton rond d'un écran (canne, cartes, bestiaire). Il pulse tant qu'il est nouveau.
class _FeatureButton extends StatelessWidget {
  const _FeatureButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.pulse,
    this.highlight = false,
    this.badge = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Animation<double> pulse;
  final bool highlight;

  /// Point jaune : quelque chose de nouveau à voir à l'intérieur.
  final bool badge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulse,
            builder: (_, _) {
              final p = highlight ? (sin(pulse.value * 2 * pi * 4) + 1) / 2 : 0.0;
              return Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xCC0B3C5D),
                  border: Border.all(
                    color: highlight ? Color.lerp(const Color(0xFFFFD166), Colors.white, p)! : const Color(0x33FFFFFF),
                    width: highlight ? 3 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: highlight ? const Color(0xFFFFD166).withValues(alpha: 0.5 * p) : const Color(0x44000000),
                      blurRadius: 12 + 10 * p,
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Center(child: Icon(icon, color: Colors.white, size: 28)),
                    if (badge)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFD166),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF0B3C5D), width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Bouton large pour une action importante (choisir une carte).
class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.icon, required this.label, required this.color, required this.onTap, required this.pulse});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, _) {
        final p = (sin(pulse.value * 2 * pi * 4) + 1) / 2;
        return GestureDetector(
          onTap: onTap,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [BoxShadow(color: color.withValues(alpha: 0.4 + 0.3 * p), blurRadius: 12 + 10 * p)],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        );
      },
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x66072238),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0x22FFFFFF)),
      ),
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
                  minHeight: 7,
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

/// Décor de la surface (style réaliste) : ciel, montagnes, barque, et la mer vue en coupe
/// avec ses rayons de lumière, quelques poissons et le fond.
class _SeaPainter extends CustomPainter {
  _SeaPainter(this.t);

  final double t;

  static final _ambient = [
    for (final id in ['sardine', 'maquereau', 'poisson_clown', 'rouget', 'dorade', 'sardine', 'bar'])
      allSpecies.firstWhere((s) => s.id == id),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final horizon = h * 0.34;

    drawSky(canvas, w, horizon, t);

    // Mer en coupe : surface sombre puis profondeur.
    final sea = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
      sea,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, h), const [
          Color(0xFF1E8FB5),
          Color(0xFF0E5C8C),
          Color(0xFF06345C),
          Color(0xFF021A33),
        ], const [0, 0.3, 0.7, 1]),
    );
    drawLightRays(canvas, sea, t, 1);

    // Quelques poissons qui passent, à des profondeurs différentes.
    for (var i = 0; i < _ambient.length; i++) {
      final s = _ambient[i];
      final dir = i.isEven ? 1.0 : -1.0;
      final speed = 0.03 + (i % 3) * 0.015;
      var p = (t / (2 * pi) * speed * 6 + i * 0.37) % 1.4 - 0.2;
      if (dir < 0) p = 1 - p;
      final y = horizon + (h - horizon) * (0.12 + (i * 0.113) % 0.6);
      drawFish(canvas, s, Offset(p * w, y), length: s.length * 0.4, dir: dir, wobble: t * 6 + i);
    }

    drawSeabed(canvas, Rect.fromLTWH(0, h - 220, w, 220), t);

    // Ligne de flottaison et petites vagues.
    final wave = Path()..moveTo(0, horizon);
    for (double x = 0; x <= w; x += 8) {
      wave.lineTo(x, horizon + sin(x / 30 + t * 2) * 2.5);
    }
    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x88E6F6FF),
    );

    // Barque, et le fil qui descend jusqu'à l'hameçon.
    final boatC = Offset(w * 0.42, horizon + 4 + sin(t) * 2);
    final tip = drawBoat(canvas, boatC, tilt: sin(t) * 0.02);
    final hookP = Offset(tip.dx + 6 + sin(t * 0.8) * 6, horizon + (h - horizon) * 0.42);
    canvas.drawLine(tip, hookP, Paint()..color = const Color(0xBBFFFFFF)..strokeWidth = 1.1);
    final hook = Path()
      ..moveTo(hookP.dx, hookP.dy)
      ..lineTo(hookP.dx, hookP.dy + 11)
      ..arcToPoint(Offset(hookP.dx - 8, hookP.dy + 8), radius: const Radius.circular(5));
    canvas.drawPath(
      hook,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFD6DEE6),
    );
    canvas.drawCircle(hookP, 3.5, Paint()..color = const Color(0xFFE05A47));
  }

  @override
  bool shouldRepaint(covariant _SeaPainter old) => old.t != t;
}
