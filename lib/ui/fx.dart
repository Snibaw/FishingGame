import 'dart:math';

import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/features.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../state/player.dart';
import 'sheets.dart';

/// Écrans animés : révélation d'une prise, nouveau niveau, tirage de cartes.

Future<T?> _overlay<T>(BuildContext context, Widget child) {
  return Navigator.of(context).push<T>(
    PageRouteBuilder(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, _, _) => child,
      transitionsBuilder: (_, anim, _, c) => FadeTransition(opacity: anim, child: c),
    ),
  );
}

/// Rayons de lumière qui tournent derrière un objet important.
class SunburstPainter extends CustomPainter {
  SunburstPainter(this.t, this.color, {this.rays = 14});

  final double t;
  final Color color;
  final int rays;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.longestSide * 0.75;
    final p = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.32), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < rays; i++) {
      final a = t * 0.6 + i * 2 * pi / rays;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a - 0.09) * r, c.dy + sin(a - 0.09) * r)
        ..lineTo(c.dx + cos(a + 0.09) * r, c.dy + sin(a + 0.09) * r)
        ..close();
      canvas.drawPath(path, p);
    }
    canvas.drawCircle(
      c,
      size.shortestSide * 0.32,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: size.shortestSide * 0.32)),
    );
  }

  @override
  bool shouldRepaint(covariant SunburstPainter old) => true;
}

/// Confettis / étincelles qui jaillissent du centre.
class BurstPainter extends CustomPainter {
  BurstPainter(this.t, this.colors, {this.count = 40, this.seed = 1});

  final double t;
  final List<Color> colors;
  final int count;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final rng = Random(seed);
    final c = size.center(Offset.zero);
    for (var i = 0; i < count; i++) {
      final a = rng.nextDouble() * 2 * pi;
      final v = size.shortestSide * (0.3 + rng.nextDouble() * 0.5);
      final d = v * Curves.easeOut.transform(t);
      final p = c + Offset(cos(a) * d, sin(a) * d + 120 * t * t);
      canvas.drawCircle(p, 3 + rng.nextDouble() * 3, Paint()..color = colors[i % colors.length].withValues(alpha: 1 - t));
    }
  }

  @override
  bool shouldRepaint(covariant BurstPainter old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Révélation d'une prise

Future<void> showCatchReveal(BuildContext context, Catch c) => _overlay(context, _CatchReveal(c));

class _CatchReveal extends StatefulWidget {
  const _CatchReveal(this.c);
  final Catch c;

  @override
  State<_CatchReveal> createState() => _CatchRevealState();
}

class _CatchRevealState extends State<_CatchReveal> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void initState() {
    super.initState();
    Feel.medium();
    Feel.play(Sfx.pieces);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  Color get _color => widget.c.variant != Variant.normal ? widget.c.variant.color : widget.c.species.rarity.color;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.6).clamp(0.0, 1.0));
            final jump = Curves.easeOutCubic.transform((t / 0.45).clamp(0.0, 1.0));
            final textT = ((t - 0.4) / 0.4).clamp(0.0, 1.0);
            final count = Curves.easeOut.transform(((t - 0.5) / 0.5).clamp(0.0, 1.0));
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 8, _color))),
                Positioned.fill(child: CustomPaint(painter: BurstPainter(t * 1.4, [_color, Colors.white, const Color(0xFF9CE6C9)]))),
                SafeArea(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: textT,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            alignment: WrapAlignment.center,
                            children: [
                              if (c.species.boss) const _Chip('Boss vaincu !', Color(0xFFFF7043)),
                              if (c.isNew) const _Chip('Nouvelle espèce !', Color(0xFFFFD166)),
                              if (c.isNewVariant) _Chip('Nouvelle variante : ${c.variant.label}', c.variant.color),
                              if (c.isDaily) const _Chip('Poisson du jour ×3', Color(0xFFFF8A50)),
                              if (c.isRecord) const _Chip('Record de taille !', Color(0xFF7CFC9A)),
                              if (c.masteryUp) const _Chip('Maîtrise : une étoile de plus, +10 % de valeur', Color(0xFFFFD54F)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Transform.translate(
                          offset: Offset(0, 220 * (1 - jump)),
                          child: Transform.rotate(
                            angle: (1 - pop) * 0.6,
                            child: Transform.scale(
                              scale: 0.3 + 0.7 * pop,
                              child: FishIcon(species: c.species, size: 260, variant: c.variant, mutation: c.mutation),
                            ),
                          ),
                        ),
                        Opacity(
                          opacity: textT,
                          child: Column(
                            children: [
                              Text(c.species.name,
                                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white)),
                              Text(
                                [
                                  c.species.rarity.label,
                                  if (c.variant != Variant.normal) c.variant.label,
                                  if (c.mutation != Mutation.aucune) c.mutation.label,
                                ].join('  ·  '),
                                style: TextStyle(color: _color, fontWeight: FontWeight.w700, fontSize: 16),
                              ),
                              const SizedBox(height: 6),
                              Text('${c.sizeCm.toStringAsFixed(1)} cm', style: const TextStyle(fontSize: 18, color: Colors.white70)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        Opacity(
                          opacity: count > 0 ? 1 : 0,
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            runSpacing: 6,
                            children: [
                              _Gain(Icons.monetization_on_rounded, '+${(c.value * count).round()}', const Color(0xFFFFD166)),
                              _Gain(Icons.star_rounded, '+${(c.xp * count).round()} XP', const Color(0xFF8BE9FD)),
                              _Gain(Icons.hexagon_rounded, '+${(c.scales * count).round()}', const Color(0xFF9CE6C9)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 30),
                        Opacity(
                          opacity: count,
                          child: const Text('Touche pour continuer', style: TextStyle(color: Colors.white54)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color),
        ),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
      );
}

class _Gain extends StatelessWidget {
  const _Gain(this.icon, this.text, this.color);
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w800)),
        ]),
      );
}

// ---------------------------------------------------------------------------
// Nouveau niveau

Future<void> showLevelUp(BuildContext context, Player player, int before, int after) {
  final unlocks = <String>[
    for (final f in Feature.values)
      if (f.level > before && f.level <= after) '${f.title} ${f.title.startsWith('Les ') ? 'sont disponibles' : 'est disponible'} !',
    for (final u in Upgrade.values)
      if (u.unlockLevel > before && u.unlockLevel <= after && u.unlockLevel > Feature.canne.level)
        'Nouvelle amélioration : ${u.label}',
    for (final m in cardMilestones)
      if (m > before && m <= after && m != cardMilestones.first) 'Une nouvelle carte à choisir',
  ];
  return _overlay(context, _LevelUp(after, unlocks));
}

class _LevelUp extends StatefulWidget {
  const _LevelUp(this.level, this.unlocks);
  final int level;
  final List<String> unlocks;

  @override
  State<_LevelUp> createState() => _LevelUpState();
}

class _LevelUpState extends State<_LevelUp> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  @override
  void initState() {
    super.initState();
    Feel.heavy();
    Feel.play(Sfx.niveau);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFFFD166);
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      child: Material(
        color: const Color(0xDD03111F),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _spin]),
          builder: (context, _) {
            final t = _in.value;
            final pop = Curves.elasticOut.transform((t / 0.55).clamp(0.0, 1.0));
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 6, gold, rays: 18))),
                Positioned.fill(child: CustomPaint(painter: BurstPainter(t * 1.3, const [gold, Colors.white, Color(0xFF8BE9FD)], count: 60, seed: 3))),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Transform.scale(
                        scale: pop,
                        child: Column(children: [
                          const Icon(Icons.star_rounded, color: gold, size: 90),
                          const Text('NIVEAU', style: TextStyle(color: Colors.white70, fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.w700)),
                          Text('${widget.level}',
                              style: const TextStyle(color: gold, fontSize: 80, fontWeight: FontWeight.w900, height: 1)),
                        ]),
                      ),
                      const SizedBox(height: 20),
                      for (var i = 0; i < widget.unlocks.length; i++)
                        Builder(builder: (_) {
                          final k = ((t - 0.45 - i * 0.12) / 0.25).clamp(0.0, 1.0);
                          return Opacity(
                            opacity: k,
                            child: Transform.translate(
                              offset: Offset(0, 20 * (1 - k)),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                decoration: BoxDecoration(
                                  color: const Color(0x33FFD166),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0x88FFD166)),
                                ),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.lock_open_rounded, color: gold, size: 20),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(widget.unlocks[i], style: const TextStyle(color: Colors.white, fontSize: 16))),
                                ]),
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 26),
                      Opacity(opacity: (t - 0.7).clamp(0.0, 0.3) / 0.3, child: const Text('Touche pour continuer', style: TextStyle(color: Colors.white54))),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tirage de cartes

/// Les cartes sortent du bas de l'écran, face cachée, puis se retournent une à une.
/// Plus elles sont rares, plus la révélation est spectaculaire. Renvoie la carte choisie.
Future<CardDef?> showCardDraw(BuildContext context, Player player, Random rng) =>
    _overlay<CardDef?>(context, _CardDraw(player, rng));

class _CardDraw extends StatefulWidget {
  const _CardDraw(this.player, this.rng);
  final Player player;
  final Random rng;

  @override
  State<_CardDraw> createState() => _CardDrawState();
}

class _CardDrawState extends State<_CardDraw> with TickerProviderStateMixin {
  late List<CardDef> choices;
  late AnimationController _deal;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();
  bool rerolled = false;
  int? picked;
  late final bool starter = widget.player.nextPickIsStarter;

  /// Rareté la plus haute du tirage : elle donne le ton de l'animation.
  CardRarity get best => choices.map((c) => c.rarity).fold(CardRarity.depart, (a, b) => b.index > a.index ? b : a);

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    choices = widget.player.drawCardChoice(widget.rng);
    _deal = AnimationController(vsync: this, duration: Duration(milliseconds: 1200 + 700 * choices.length))
      ..addListener(_haptics)
      ..forward();
  }

  final Set<int> _buzzed = {};
  void _haptics() {
    for (var i = 0; i < choices.length; i++) {
      if (_flipT(i) > 0.5 && _buzzed.add(i)) {
        final r = choices[i].rarity;
        r.index >= CardRarity.legendaire.index ? Feel.heavy() : Feel.select();
        Feel.play(r.index >= CardRarity.legendaire.index
            ? Sfx.legendaire
            : (r.index >= CardRarity.rare.index || r == CardRarity.depart ? Sfx.carteRare : Sfx.carte));
      }
    }
  }

  @override
  void dispose() {
    _deal.dispose();
    _spin.dispose();
    super.dispose();
  }

  double get _ms => _deal.value * _deal.duration!.inMilliseconds;
  double _slideT(int i) => ((_ms - i * 180) / 550).clamp(0.0, 1.0);
  double _flipT(int i) => ((_ms - 900 - i * 700) / 450).clamp(0.0, 1.0);

  Future<void> _pick(int i) async {
    if (_deal.value < 1 || picked != null) return;
    setState(() => picked = i);
    Feel.medium();
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) Navigator.pop(context, choices[i]);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final n = choices.length;
    final cardW = min(150.0, (size.width - 24) / max(1, n) - 10);
    final cardH = cardW * 1.6;
    return Material(
      color: const Color(0xEE03111F),
      child: AnimatedBuilder(
        animation: Listenable.merge([_deal, _spin]),
        builder: (context, _) {
          final allFlipped = n == 0 || _flipT(n - 1) >= 1;
          final fx = (best.index >= CardRarity.epique.index || starter) && allFlipped;
          return Stack(
            children: [
              if (fx) Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 6, starter ? CardRarity.depart.color : best.color, rays: 20))),
              for (var i = 0; i < n; i++)
                if (choices[i].rarity.index >= CardRarity.legendaire.index)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: BurstPainter(((_flipT(i) - 0.5) * 1.2).clamp(0.0, 1.0),
                          [choices[i].rarity.color, Colors.white], count: 70, seed: i + 7),
                    ),
                  ),
              SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 40),
                    Text(starter ? 'Choisis ta première carte' : 'Nouvelle carte !',
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text(
                      starter ? 'Elle se garde pour toujours. Les deux autres restent trouvables plus tard.' : 'Une carte se garde pour toujours.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                    const Spacer(),
                    if (n == 0)
                      const Text('Tu as déjà toutes les cartes ! +50 écailles à la place.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 18)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < n; i++) _card(i, cardW, cardH, size.height),
                      ],
                    ),
                    const Spacer(),
                    if (allFlipped && picked == null && n > 0)
                      const Text('Touche une carte pour la choisir', style: TextStyle(color: Colors.white70, fontSize: 16)),
                    if (allFlipped && widget.player.stats.cards.reroll && !rerolled && !starter && n > 0 && picked == null)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          rerolled = true;
                          _deal.dispose();
                          _buzzed.clear();
                          _start();
                        }),
                        icon: const Icon(Icons.casino),
                        label: const Text('Relancer'),
                      ),
                    if (n == 0) TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _card(int i, double w, double h, double screenH) {
    final c = choices[i];
    final slide = Curves.easeOutBack.transform(_slideT(i));
    final flip = _flipT(i);
    final faceUp = flip > 0.5;
    final angle = flip * pi;
    final chosen = picked == i;
    final dismissed = picked != null && !chosen;
    final pulse = (sin(_spin.value * 2 * pi * 10) + 1) / 2;
    final glow = c.rarity.color;
    final big = c.rarity.index >= CardRarity.epique.index;
    // Face cachée, la rareté se devine : le dos luit (rare), tremble (épique), rayonne (légendaire).
    final hint = switch (c.rarity) {
      CardRarity.rare => 0.45,
      CardRarity.epique => 0.6,
      CardRarity.legendaire || CardRarity.mythique => 0.6 + 0.35 * pulse,
      _ => 0.0,
    };
    final shake = !faceUp && big && slide >= 1 ? sin(_spin.value * 2 * pi * 140) * (c.rarity.index >= CardRarity.legendaire.index ? 3 : 2) : 0.0;
    return Transform.translate(
      offset: Offset(shake, (1 - slide) * screenH * 0.7 + (dismissed ? screenH : 0)),
      child: Transform.scale(
        scale: chosen ? 1.18 : 1,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle),
          child: GestureDetector(
            onTap: () => _pick(i),
            child: Container(
              width: w,
              height: h,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: glow.withValues(alpha: faceUp ? (big ? 0.55 + 0.35 * pulse : 0.4) : hint),
                    blurRadius: big ? 26 + 16 * pulse : 14,
                    spreadRadius: big ? 2 : 0,
                  ),
                ],
              ),
              child: faceUp
                  ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(pi), child: _face(c, w))
                  : _back(w),
            ),
          ),
        ),
      ),
    );
  }

  Widget _back(double w) => ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset('assets/ui/cardback.png', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
      );

  Widget _face(CardDef c, double w) {
    final col = c.rarity.color;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          colors: [Color.lerp(col, Colors.black, 0.25)!, const Color(0xFF0D2740)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(color: col, width: 3),
      ),
      child: Column(
        children: [
          Text(c.rarity.label.toUpperCase(),
              style: TextStyle(color: col, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
          if (widget.player.cards.contains(c.id))
            Text('Doublon : niveau ${widget.player.cardLevel(c.id) + 1} !',
                style: const TextStyle(color: Color(0xFFFFD166), fontSize: 11, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Icon(
            switch (c.family) {
              CardFamily.gameplay => Icons.sports_esports_rounded,
              CardFamily.bonus => Icons.trending_up_rounded,
              CardFamily.meta => Icons.auto_awesome_rounded,
            },
            color: Colors.white,
            size: w * 0.28,
          ),
          const SizedBox(height: 4),
          Text(c.name,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Expanded(
            child: Text(c.description,
                textAlign: TextAlign.center,
                overflow: TextOverflow.fade,
                style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
          ),
        ],
      ),
    );
  }
}
