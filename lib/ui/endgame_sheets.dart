import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../data/species.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../game/fish_painter.dart';
import '../state/player.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

String _fmt(num n) {
  if (n >= 1e9) return '${(n / 1e9).toStringAsFixed(1).replaceAll('.', ',')}Md';
  if (n >= 1e6) return '${(n / 1e6).toStringAsFixed(1).replaceAll('.', ',')}M';
  if (n >= 1e3) return '${(n / 1e3).toStringAsFixed(1).replaceAll('.', ',')}k';
  return n.round().toString();
}

/// Ouvre la carte interactive de l'Île du Port (remplace l'ancien menu texte « Atelier »).
Future<void> showAtelierSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push<void>(
    PageRouteBuilder(
      pageBuilder: (_, _, _) => _VillageScreen(player: player),
      transitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

void _pushScreen(BuildContext context, Widget screen) {
  Feel.play(Sfx.clic);
  Navigator.of(context).push<void>(
    PageRouteBuilder(
      pageBuilder: (_, _, _) => screen,
      transitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

Widget _topBar(BuildContext context, String title, {Widget? trailing, bool dark = false}) {
  return SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(children: [
        GestureDetector(
          onTap: () {
            Feel.play(Sfx.clic);
            Navigator.of(context).pop();
          },
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: dark ? const Color(0x88111936) : const Color(0xCCFFF8EC),
              shape: BoxShape.circle,
              border: Border.all(color: dark ? Colors.white30 : Sea.border, width: 2),
            ),
            child: Icon(Icons.arrow_back_rounded, color: dark ? Colors.white : Sea.ink),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: dark ? Colors.white : Sea.ink,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              shadows: dark ? const [Shadow(color: Colors.black54, blurRadius: 6)] : null,
            ),
          ),
        ),
        ?trailing,
      ]),
    ),
  );
}

// ---------------------------------------------------------------------------
// 1. CARTE INTERACTIVE : L'ÎLE DU PORT
// ---------------------------------------------------------------------------
class _VillageScreen extends StatefulWidget {
  const _VillageScreen({required this.player});
  final Player player;

  @override
  State<_VillageScreen> createState() => _VillageScreenState();
}

class _VillageScreenState extends State<_VillageScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final size = MediaQuery.sizeOf(context);
          final w = size.width;
          final h = size.height;
          return Stack(children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _anim,
                builder: (_, _) => CustomPaint(
                  painter: _IslandPainter(_anim.value * 2 * pi, p.monuments),
                ),
              ),
            ),
            // Hotspots des 5 lieux cliquables
            _landmark(
              left: w * 0.12,
              top: h * 0.28,
              icon: Icons.auto_awesome_rounded,
              color: const Color(0xFF5C6BC0),
              title: 'Observatoire',
              badge: p.ascStarsFree > 0 ? '${p.ascStarsFree} ★' : null,
              onTap: () => _pushScreen(context, _ConstellationTreeScreen(player: p)),
            ),
            _landmark(
              left: w * 0.56,
              top: h * 0.29,
              icon: Icons.whatshot_rounded,
              color: const Color(0xFF7B1FA2),
              title: 'Autel des Abysses',
              badge: p.activeCurses.isNotEmpty ? '${p.activeCurses.length}' : null,
              onTap: () => _pushScreen(context, _AltarScreen(player: p)),
            ),
            _landmark(
              left: w * 0.34,
              top: h * 0.45,
              icon: Icons.water_rounded,
              color: const Color(0xFF0097A7),
              title: 'Aquarium',
              badge: '${p.aquariumLevels.where((l) => l > 0).length}/6',
              onTap: () => _pushScreen(context, _AquariumScreen(player: p)),
            ),
            _landmark(
              left: w * 0.08,
              top: h * 0.61,
              icon: Icons.storefront_rounded,
              color: const Color(0xFFE65100),
              title: 'Marchand',
              onTap: () => _pushScreen(context, _MerchantScreen(player: p)),
            ),
            _landmark(
              left: w * 0.56,
              top: h * 0.63,
              icon: Icons.pets_rounded,
              color: const Color(0xFF2E7D32),
              title: 'Compagnons',
              badge: p.activeMascot != null ? 'ON' : null,
              onTap: () => _pushScreen(context, _CompanionsScreen(player: p)),
            ),
            // Barre supérieure + bourse centrée dessous
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _topBar(context, 'L\'Île du Port', dark: true),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x990B2B36),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white30, width: 1.2),
                  ),
                  child: const FittedBox(fit: BoxFit.scaleDown, child: WalletRow()),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _landmark({
    required double left,
    required double top,
    required IconData icon,
    required Color color,
    required String title,
    String? badge,
    required VoidCallback onTap,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(clipBehavior: Clip.none, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color, Color.lerp(color, Colors.black, 0.35)!],
                ),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFF3D1), width: 3.5),
                boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 10, offset: Offset(0, 5))],
              ),
              child: Icon(icon, color: Colors.white, size: 38),
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xEE5D3A1E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFD6A86E), width: 1.5),
              ),
              child: Text(
                title,
                style: const TextStyle(color: Color(0xFFFFF8E7), fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ]),
          if (badge != null)
            Positioned(
              right: -2,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Sea.coral,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(badge, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _IslandPainter extends CustomPainter {
  _IslandPainter(this.t, this.monuments);
  final double t;
  final Set<Monument> monuments;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Ciel et mer turquoise autour de l'île.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1565A0), Color(0xFF1E9BB8), Color(0xFF0E6C8C)],
        ).createShader(Offset.zero & size),
    );
    // Vagues douces.
    final waveP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0x33FFFFFF);
    for (var i = 0; i < 10; i++) {
      final y = h * (0.08 + i * 0.095);
      final x = (i * 97.0 + sin(t + i) * 18) % w;
      canvas.drawArc(Rect.fromCenter(center: Offset(x, y), width: 70, height: 14), 0.2, pi - 0.4, false, waveP);
    }
    // Écume et plage.
    final islandRect = Rect.fromCenter(center: Offset(w * 0.5, h * 0.50), width: w * 0.90, height: h * 0.64);
    canvas.drawOval(islandRect.inflate(14 + sin(t) * 3), Paint()..color = const Color(0x44FFFFFF));
    canvas.drawOval(islandRect, Paint()..color = const Color(0xFFEBD29B));
    // Herbe centrale.
    canvas.drawOval(islandRect.deflate(22), Paint()..color = const Color(0xFF5FB04F));
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.48, h * 0.41), width: w * 0.68, height: h * 0.36),
        Paint()..color = const Color(0xFF75C45F));
    // Chemins reliant les lieux.
    final pathP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFD9B87A);
    final c = Offset(w * 0.46, h * 0.50);
    canvas.drawLine(Offset(w * 0.23, h * 0.34), c, pathP);
    canvas.drawLine(Offset(w * 0.69, h * 0.35), c, pathP);
    canvas.drawLine(Offset(w * 0.20, h * 0.65), c, pathP);
    canvas.drawLine(Offset(w * 0.68, h * 0.67), c, pathP);
    // Ponton en bois en bas.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w * 0.5, h * 0.85), width: 64, height: 110), const Radius.circular(6)),
      Paint()..color = const Color(0xFF8C5A32),
    );
    // Monuments construits visibles sur l'île !
    if (monuments.contains(Monument.phareOr)) {
      canvas.drawCircle(Offset(w * 0.82, h * 0.48), 16, Paint()..color = const Color(0xFFFFD54F));
      canvas.drawCircle(Offset(w * 0.82, h * 0.48), 28 + sin(t * 2) * 5, Paint()..color = const Color(0x33FFD54F));
    }
    if (monuments.contains(Monument.statueKraken)) {
      canvas.drawCircle(Offset(w * 0.16, h * 0.47), 14, Paint()..color = const Color(0xFFBA68C8));
    }
  }

  @override
  bool shouldRepaint(covariant _IslandPainter old) => old.t != t || old.monuments.length != monuments.length;
}

// ---------------------------------------------------------------------------
// 2. AQUARIUM VIVANT (Grand bassin animé avec tes poissons qui nagent)
// ---------------------------------------------------------------------------
class _AquariumScreen extends StatefulWidget {
  const _AquariumScreen({required this.player});
  final Player player;

  @override
  State<_AquariumScreen> createState() => _AquariumScreenState();
}

class _AquariumScreenState extends State<_AquariumScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      backgroundColor: Sea.cream,
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final bonusGold = ((p.aquariumGoldMult - 1) * 100).round();
          final bonusVar = ((p.aquariumVariantMult - 1) * 100).round();
          return Column(children: [
            // Grand bassin vitré animé
            Expanded(
              flex: 52,
              child: Stack(children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _anim,
                    builder: (_, _) => CustomPaint(
                      painter: _LiveTankPainter(_anim.value * 12, p),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _topBar(context, 'Aquarium Vivant', dark: true),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0x9906283D),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0x6680DEEA), width: 1.2),
                      ),
                      child: const FittedBox(fit: BoxFit.scaleDown, child: WalletRow()),
                    ),
                  ]),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xCC06283D),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x8880DEEA), width: 1.5),
                    ),
                    child: Text(
                      'Bonus permanents : +$bonusGold % or  ·  +$bonusVar % variantes',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ),
                ),
              ]),
            ),
            // Dock bois en bas : gestion des 6 bassins
            Expanded(
              flex: 48,
              child: Container(
                decoration: const BoxDecoration(
                  color: Sea.cream,
                  border: Border(top: BorderSide(color: Sea.border, width: 4)),
                ),
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.25,
                  ),
                  itemCount: 6,
                  itemBuilder: (ctx, i) {
                    final lv = p.aquariumLevels[i];
                    final fishId = p.aquariumFish[i];
                    final sp = fishId == null ? null : speciesById(fishId);
                    return Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: lv > 0 ? const Color(0xFFE0F7FA) : const Color(0xFFEFECE6),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: lv > 0 ? Sea.teal : Colors.black26, width: 2),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(lv > 0 ? 'Bassin ${i + 1} · niv. $lv/5' : 'Bassin ${i + 1}',
                              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                          Expanded(
                            child: GestureDetector(
                              onTap: lv > 0 ? () => _pickAquariumFish(ctx, p, i) : null,
                              child: Center(
                                child: sp != null
                                    ? FishIcon(species: sp, size: 46)
                                    : Icon(lv > 0 ? Icons.add_circle_outline_rounded : Icons.lock_rounded,
                                        color: Sea.inkSoft, size: 32),
                              ),
                            ),
                          ),
                          if (lv == 0)
                            SizedBox(
                              height: 28,
                              width: double.infinity,
                              child: FilledButton(
                                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                                onPressed: p.gold >= aquariumUnlockCosts[i]
                                    ? () {
                                        Feel.play(Sfx.pieces);
                                        p.unlockTank(i);
                                      }
                                    : null,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const GameIcon('coin', size: 15),
                                    const SizedBox(width: 4),
                                    Text(_fmt(aquariumUnlockCosts[i]), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                                  ]),
                                ),
                              ),
                            )
                          else if (lv < 5)
                            SizedBox(
                              height: 28,
                              width: double.infinity,
                              child: FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 6)),
                                onPressed: p.gold >= aquariumUpgradeCost(i, lv)
                                    ? () {
                                        Feel.play(Sfx.pieces);
                                        p.upgradeTank(i);
                                      }
                                    : null,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const GameIcon('coin', size: 15),
                                    const SizedBox(width: 4),
                                    Text('Améliorer ${_fmt(aquariumUpgradeCost(i, lv))}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                                  ]),
                                ),
                              ),
                            )
                          else
                            const Text('Max', style: TextStyle(color: Sea.teal, fontWeight: FontWeight.w900, fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _LiveTankPainter extends CustomPainter {
  _LiveTankPainter(this.t, this.player);
  final double t;
  final Player player;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0FA3B1), Color(0xFF0B5F7A), Color(0xFF042B42)],
        ).createShader(Offset.zero & size),
    );
    // Sable et algues.
    canvas.drawRect(Rect.fromLTWH(0, h - 42, w, 42), Paint()..color = const Color(0xFFCBB07A));
    final weed = Paint()
      ..color = const Color(0xFF2E9E5B)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 6; i++) {
      final x = w * (0.08 + i * 0.17);
      final ht = 55.0 + (i % 3) * 24;
      canvas.drawPath(
        Path()
          ..moveTo(x, h - 38)
          ..quadraticBezierTo(x + sin(t + i) * 14, h - 38 - ht * 0.5, x + sin(t * 1.4 + i) * 10, h - 38 - ht),
        weed,
      );
    }
    // Poissons exposés qui nagent librement !
    for (var i = 0; i < 6; i++) {
      final id = player.aquariumFish[i];
      if (id == null || player.aquariumLevels[i] <= 0) continue;
      final sp = speciesById(id);
      final e = player.bestiary[id];
      final bestVar = (e == null || e.variants.isEmpty)
          ? Variant.normal
          : e.variants
              .map((n) => Variant.values.where((v) => v.name == n).firstOrNull ?? Variant.normal)
              .reduce((a, b) => a.index > b.index ? a : b);
      final speed = 0.08 + (i % 3) * 0.03;
      final dir = i.isEven ? 1.0 : -1.0;
      var prog = ((t * speed + i * 0.27) % 1.4) - 0.2;
      if (dir < 0) prog = 1 - prog;
      final x = prog * w;
      final y = h * (0.28 + (i % 3) * 0.16) + sin(t * 1.6 + i) * 10;
      drawFish(canvas, sp, Offset(x, y), length: (66 + sp.rarity.index * 10).toDouble(), dir: dir, wobble: t * 6 + i, variant: bestVar, showMouth: false);
    }
    // Bulles.
    for (var i = 0; i < 12; i++) {
      final bx = (i * 53.0) % w;
      final by = h - 40 - ((t * 36 + i * 31) % max(40.0, h - 60));
      canvas.drawCircle(Offset(bx, by), 2.5 + (i % 3) * 1.5, Paint()..color = const Color(0x55FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _LiveTankPainter old) => old.t != t;
}

Future<void> _pickAquariumFish(BuildContext ctx, Player player, int tankIdx) async {
  final owned = player.bestiary.keys.map(speciesById).toList()..sort((a, b) => b.value.compareTo(a.value));
  await showWoodSheet(
    context: ctx,
    backgroundColor: Sea.cream,
    isScrollControlled: true,
    builder: (d) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (d, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.all(14),
        children: [
          const Text('Choisir un poisson', style: Sea.titleStyle),
          const SizedBox(height: 8),
          for (final s in owned)
            ListTile(
              leading: FishIcon(species: s, size: 38),
              title: Text(s.name, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
              subtitle: Text('Rareté : ${s.rarity.label}', style: const TextStyle(color: Sea.inkSoft)),
              onTap: () {
                Feel.play(Sfx.clic);
                player.setTankFish(tankIdx, s.id);
                Navigator.pop(d);
              },
            ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// 3. OBSERVATOIRE : VRAI ARBRE DE COMPÉTENCES (4 colonnes étoilées)
// ---------------------------------------------------------------------------
// 3. ARBRE DES CONSTELLATIONS (toile radiale interactive style Path of Exile)
// ---------------------------------------------------------------------------
class _ConstellationTreeScreen extends StatefulWidget {
  const _ConstellationTreeScreen({required this.player});
  final Player player;

  @override
  State<_ConstellationTreeScreen> createState() => _ConstellationTreeScreenState();
}

class _ConstellationTreeScreenState extends State<_ConstellationTreeScreen> with SingleTickerProviderStateMixin {
  static const double _canvasSize = 1360;
  static const double _center = _canvasSize / 2;

  late final TransformationController _view = TransformationController();
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
  ConstellationNode _selected = constellationTree.first;
  bool _centered = false;

  @override
  void dispose() {
    _view.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _recenter(Size viewport) {
    final scale = (min(viewport.width, viewport.height) / 760).clamp(0.45, 0.95);
    final tx = viewport.width / 2 - _center * scale;
    final ty = viewport.height / 2 - _center * scale;
    _view.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _showBonusSummary(BuildContext context, Player p) {
    final b = p.constellationBonuses;
    final items = <(String, String, Color)>[
      if (b.goldPct > 0) ('Or de vente', '+${b.goldPct.round()} %', const Color(0xFFFFD54F)),
      if (b.xpPct > 0) ('XP de pêche', '+${b.xpPct.round()} %', const Color(0xFFFFE082)),
      if (b.airSec > 0) ('Air de plongée', '+${b.airSec.toStringAsFixed(b.airSec % 1 == 0 ? 0 : 1).replaceAll('.', ',')} s', const Color(0xFF4FC3F7)),
      if (b.descentPct > 0) ('Vitesse de descente', '+${b.descentPct.round()} %', const Color(0xFF81D4FA)),
      if (b.freeHits > 0) ('Chocs ignorés', '+${b.freeHits}', const Color(0xFF4FC3F7)),
      if (b.bossLootPct > 0) ('Butin des boss', '+${b.bossLootPct.round()} %', const Color(0xFFFF7043)),
      if (b.bossPearls > 0) ('Perles par boss', '+${b.bossPearls}', const Color(0xFFFFAB91)),
      if (b.extraPowerUses > 0) ('Utilisations pouvoir', '+${b.extraPowerUses}', const Color(0xFFFF8A65)),
      if (b.fleetPct > 0) ('Or de la flotte', '+${b.fleetPct.round()} %', const Color(0xFF66BB6A)),
      if (b.interWorldFleet) ('Flotte inter-mondes', 'Actif', const Color(0xFF81C784)),
      if (b.scalePct > 0) ('Écailles gagnées', '+${b.scalePct.round()} %', const Color(0xFFFFCA28)),
      if (b.pearlPct > 0) ('Perles gagnées', '+${b.pearlPct.round()} %', const Color(0xFFFFE082)),
      if (b.doubleBait) ('Double appât', 'Actif', const Color(0xFFFFCA28)),
      if (b.variantPct > 0) ('Chance de variante', '+${b.variantPct.round()} %', const Color(0xFFBA68C8)),
      if (b.mutationPct > 0) ('Chance de mutation', '+${b.mutationPct.round()} %', const Color(0xFFCE93D8)),
      if (b.cardSlots > 0) ('Emplacements carte', '+${b.cardSlots}', const Color(0xFFE1BEE7)),
      if (b.extraChoices > 0) ('Choix de carte', '+${b.extraChoices}', const Color(0xFFE1BEE7)),
      if (b.startDepths.isNotEmpty) ('Départs différés', b.startDepths.map((d) => '${d.round()}\u00A0m').join(', '), const Color(0xFF4FC3F7)),
    ];
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF141134),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0x88FFD54F), width: 2)),
        title: const Text('Bonus des Constellations', style: TextStyle(color: Color(0xFFFFE082), fontWeight: FontWeight.w900)),
        content: items.isEmpty
            ? const Text('Aucun nœud actif pour le moment.\nChoisis une première étoile autour du centre !', style: TextStyle(color: Colors.white70))
            : SizedBox(
                width: 300,
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(color: Colors.white12, height: 10),
                  itemBuilder: (_, i) {
                    final (k, v, col) = items[i];
                    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(k, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      Text(v, style: TextStyle(color: col, fontWeight: FontWeight.w900, fontSize: 14)),
                    ]);
                  },
                ),
              ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Fermer', style: TextStyle(color: Colors.white))),
        ],
      ),
    );
  }

  static IconData _sectorIcon(ConstellationSector s) => switch (s) {
        ConstellationSector.fortune => Icons.monetization_on_rounded,
        ConstellationSector.plongee => Icons.scuba_diving_rounded,
        ConstellationSector.chasse => Icons.whatshot_rounded,
        ConstellationSector.flotte => Icons.sailing_rounded,
        ConstellationSector.tresors => Icons.diamond_rounded,
        ConstellationSector.collection => Icons.auto_awesome_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.05),
            radius: 1.05,
            colors: [Color(0xFF1A164A), Color(0xFF0D0B2B), Color(0xFF060618)],
          ),
        ),
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) {
            final unlocked = p.constellationNodes;
            final sel = _selected;
            final selOwned = unlocked.contains(sel.id);
            final selAdjacent = sel.neighbors.any(unlocked.contains);
            final selCanBuy = p.canBuyConstellationNode(sel.id);
            final selColor = sel.isCore ? const Color(0xFFFFD54F) : Color(sel.sector.colorValue);
            final activeCount = max(0, unlocked.length - 1);
            final totalCount = constellationTree.length - 1;
            return Column(children: [
              _topBar(
                context,
                'Constellations',
                dark: true,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                    onPressed: activeCount > 0 ? () => p.resetConstellations() : null,
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 36)),
                    child: const Text('Reset', style: TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xAA1C184A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0x88FFD54F), width: 1.5),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Icon(Icons.star_rounded, color: Color(0xFFFFD54F), size: 18),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${p.ascStarsFree} libres  ·  $activeCount/$totalCount',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFFFE082), fontWeight: FontWeight.w900, fontSize: 13),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Feel.play(Sfx.clic);
                      _showBonusSummary(context, p);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xAA253066),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white30, width: 1.5),
                      ),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.bar_chart_rounded, color: Colors.white, size: 16),
                        SizedBox(width: 4),
                        Text('Bonus', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                      ]),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 6),
              // Toile radiale interactive (zoom / déplacement au doigt)
              Expanded(
                child: LayoutBuilder(builder: (context, constraints) {
                  final vp = Size(constraints.maxWidth, constraints.maxHeight);
                  if (!_centered && vp.width > 0 && vp.height > 0) {
                    _centered = true;
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _recenter(vp);
                    });
                  }
                  return Stack(children: [
                    InteractiveViewer(
                      transformationController: _view,
                      constrained: false,
                      boundaryMargin: const EdgeInsets.all(240),
                      minScale: 0.34,
                      maxScale: 2.2,
                      child: SizedBox(
                        width: _canvasSize,
                        height: _canvasSize,
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (_, _) => Stack(clipBehavior: Clip.none, children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _ConstellationEdgesPainter(
                                  unlocked: unlocked,
                                  pulse: _pulse.value,
                                  center: _center,
                                ),
                              ),
                            ),
                            for (final node in constellationTree)
                              _buildNodeWidget(node, unlocked, p.ascStarsFree),
                          ]),
                        ),
                      ),
                    ),
                    // Bouton de recentrage
                    Positioned(
                      right: 12,
                      bottom: 10,
                      child: GestureDetector(
                        onTap: () {
                          Feel.play(Sfx.clic);
                          _recenter(vp);
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xCC16143A),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white30, width: 1.5),
                          ),
                          child: const Icon(Icons.my_location_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                    // Astuce navigation
                    Positioned(
                      left: 12,
                      bottom: 14,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0x990D0B28),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Text('Glisse & pince pour explorer',
                              style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ]);
                }),
              ),
              // Panneau de détail du nœud sélectionné
              SafeArea(
                top: false,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xE616133D),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: selColor.withValues(alpha: selOwned ? 0.9 : 0.45), width: 2),
                    boxShadow: [BoxShadow(color: selColor.withValues(alpha: 0.22), blurRadius: 16)],
                  ),
                  child: Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selColor.withValues(alpha: selOwned ? 0.35 : 0.16),
                        border: Border.all(color: selColor, width: 2),
                      ),
                      child: Icon(sel.isCore ? Icons.wb_sunny_rounded : _sectorIcon(sel.sector), color: selOwned ? Colors.white : selColor, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: selColor.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              switch (sel.tier) {
                                ConstellationTier.core => 'ORIGINE',
                                ConstellationTier.minor => 'PASSIF',
                                ConstellationTier.notable => 'NOTABLE',
                                ConstellationTier.keystone => 'CLÉ DE VOÛTE',
                              },
                              style: TextStyle(color: selColor, fontWeight: FontWeight.w900, fontSize: 9, letterSpacing: 0.5),
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (!sel.isCore)
                            Flexible(
                              child: Text(sel.sector.label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w700)),
                            ),
                        ]),
                        const SizedBox(height: 3),
                        Text(sel.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                        Text(sel.description, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        if (!selOwned && !selAdjacent)
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text('Relie d\'abord une étoile voisine', style: TextStyle(color: Color(0xFFFFAB91), fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    if (selOwned)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: selColor.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: selColor, width: 1.5),
                        ),
                        child: const Text('Actif ✓', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                      )
                    else
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFFFB300),
                          foregroundColor: Colors.black,
                          disabledBackgroundColor: Colors.white12,
                          disabledForegroundColor: Colors.white38,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                        onPressed: selCanBuy
                            ? () {
                                Feel.play(sel.isKeystone ? Sfx.legendaire : (sel.isNotable ? Sfx.coffre : Sfx.pieces));
                                p.buyConstellationNode(sel.id);
                              }
                            : null,
                        child: Text('Illuminer\n${sel.cost}\u00A0★', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12, height: 1.15)),
                      ),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _buildNodeWidget(ConstellationNode node, Set<String> unlocked, int freeStars) {
    final owned = unlocked.contains(node.id);
    final adjacent = !owned && node.neighbors.any(unlocked.contains);
    final affordable = adjacent && freeStars >= node.cost;
    final selected = _selected.id == node.id;
    final baseColor = node.isCore ? const Color(0xFFFFD54F) : Color(node.sector.colorValue);

    final size = switch (node.tier) {
      ConstellationTier.core => 60.0,
      ConstellationTier.keystone => 54.0,
      ConstellationTier.notable => 44.0,
      ConstellationTier.minor => 30.0,
    };
    final hitPad = node.tier == ConstellationTier.minor ? 8.0 : 4.0;
    final boxSize = size + hitPad * 2;
    final pulse = _pulse.value;

    return Positioned(
      left: _center + node.x - boxSize / 2,
      top: _center + node.y - boxSize / 2,
      width: boxSize,
      height: boxSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Feel.play(Sfx.clic);
          setState(() => _selected = node);
        },
        child: Center(
          child: Container(
            width: selected ? size + 4 : size,
            height: selected ? size + 4 : size,
            decoration: BoxDecoration(
              shape: node.isKeystone ? BoxShape.rectangle : BoxShape.circle,
              borderRadius: node.isKeystone ? BorderRadius.circular(14) : null,
              gradient: owned
                  ? RadialGradient(colors: [Colors.white.withValues(alpha: 0.9), baseColor, baseColor.withValues(alpha: 0.65)])
                  : RadialGradient(colors: [
                      adjacent ? baseColor.withValues(alpha: affordable ? 0.35 : 0.18) : const Color(0xFF1F234A),
                      const Color(0xFF0E1028),
                    ]),
              border: Border.all(
                color: selected
                    ? Colors.white
                    : owned
                        ? const Color(0xFFFFF5CC)
                        : affordable
                            ? baseColor.withValues(alpha: 0.65 + pulse * 0.35)
                            : adjacent
                                ? baseColor.withValues(alpha: 0.45)
                                : Colors.white24,
                width: selected ? 3.5 : (node.isCore || node.isKeystone ? 2.8 : (node.isNotable ? 2.4 : 1.7)),
              ),
              boxShadow: owned
                  ? [BoxShadow(color: baseColor.withValues(alpha: 0.78), blurRadius: node.isKeystone ? 20 : 12, spreadRadius: node.isCore ? 3 : 1)]
                  : (affordable
                      ? [BoxShadow(color: baseColor.withValues(alpha: 0.35 + pulse * 0.3), blurRadius: 10 + pulse * 6)]
                      : (selected ? [BoxShadow(color: Colors.white.withValues(alpha: 0.5), blurRadius: 12)] : null)),
            ),
            child: Center(
              child: node.isCore
                  ? const Icon(Icons.wb_sunny_rounded, color: Color(0xFF3E2723), size: 30)
                  : node.isKeystone
                      ? Icon(_sectorIcon(node.sector), color: owned ? const Color(0xFF1A1030) : baseColor, size: 28)
                      : node.isNotable
                          ? Icon(_sectorIcon(node.sector), color: owned ? const Color(0xFF1A1030) : baseColor.withValues(alpha: adjacent ? 0.95 : 0.7), size: 22)
                          : Container(
                              width: owned ? 10 : 7,
                              height: owned ? 10 : 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: owned ? Colors.white : (adjacent ? baseColor : Colors.white24),
                              ),
                            ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConstellationEdgesPainter extends CustomPainter {
  _ConstellationEdgesPainter({required this.unlocked, required this.pulse, required this.center});
  final Set<String> unlocked;
  final double pulse;
  final double center;

  static final List<(double, double, double, double)> _stars = _genStars();
  static List<(double, double, double, double)> _genStars() {
    final rng = Random(77);
    return [
      for (var i = 0; i < 160; i++) (rng.nextDouble() * 1360, rng.nextDouble() * 1360, 0.8 + rng.nextDouble() * 2.0, rng.nextDouble() * pi * 2),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(center, center);

    // Étoiles de fond
    final starP = Paint();
    for (final (sx, sy, sr, ph) in _stars) {
      final a = 0.25 + 0.45 * (0.5 + 0.5 * sin(ph + pulse * pi));
      starP.color = Color.fromRGBO(220, 230, 255, a);
      canvas.drawCircle(Offset(sx, sy), sr, starP);
    }

    // Cercles guides concentriques façon carte céleste
    final ringP = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withValues(alpha: 0.06);
    for (final r in const [95.0, 175.0, 260.0, 345.0, 430.0, 520.0]) {
      canvas.drawCircle(c, r, ringP);
    }

    // Halos très doux & rayons pour les 6 secteurs (tous les 60°)
    for (final s in ConstellationSector.values) {
      final rad = s.angleDeg * pi / 180.0;
      final sCol = Color(s.colorValue);
      canvas.drawLine(
        c,
        c + Offset(cos(rad) * 585, sin(rad) * 585),
        Paint()
          ..color = sCol.withValues(alpha: 0.09)
          ..strokeWidth = 2,
      );
      canvas.drawCircle(
        c + Offset(cos(rad) * 320, sin(rad) * 320),
        195,
        Paint()
          ..shader = RadialGradient(colors: [sCol.withValues(alpha: 0.09), Colors.transparent])
              .createShader(Rect.fromCircle(center: c + Offset(cos(rad) * 320, sin(rad) * 320), radius: 195)),
      );
      // Libellé du secteur en bordure extérieure
      final tp = TextPainter(
        text: TextSpan(
          text: s.label.toUpperCase(),
          style: TextStyle(color: sCol.withValues(alpha: 0.85), fontWeight: FontWeight.w900, fontSize: 15, letterSpacing: 1.4),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final lx = center + cos(rad) * 608 - tp.width / 2;
      final ly = center + sin(rad) * 608 - tp.height / 2;
      tp.paint(canvas, Offset(lx, ly));
    }

    // Liens entre nœuds (sans doublon)
    final drawn = <String>{};
    for (final a in constellationTree) {
      final aOwned = unlocked.contains(a.id);
      final pa = Offset(center + a.x, center + a.y);
      for (final bId in a.neighbors) {
        final key = a.id.compareTo(bId) < 0 ? '${a.id}|$bId' : '$bId|${a.id}';
        if (!drawn.add(key)) continue;
        final b = constellationNodeById(bId);
        if (b == null) continue;
        final bOwned = unlocked.contains(b.id);
        final pb = Offset(center + b.x, center + b.y);
        if (aOwned && bOwned) {
          final col = Color.lerp(Color(a.sector.colorValue), Color(b.sector.colorValue), 0.5)!;
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = col.withValues(alpha: 0.35)
              ..strokeWidth = 7
              ..strokeCap = StrokeCap.round,
          );
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = const Color(0xFFFFF3C4)
              ..strokeWidth = 2.6
              ..strokeCap = StrokeCap.round,
          );
        } else if (aOwned || bOwned) {
          final target = aOwned ? b : a;
          final col = Color(target.sector.colorValue);
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = col.withValues(alpha: 0.28 + pulse * 0.38)
              ..strokeWidth = 2.4
              ..strokeCap = StrokeCap.round,
          );
        } else {
          canvas.drawLine(
            pa,
            pb,
            Paint()
              ..color = Colors.white.withValues(alpha: 0.14)
              ..strokeWidth = 1.4,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationEdgesPainter old) => old.pulse != pulse || old.unlocked != unlocked;
}

// ---------------------------------------------------------------------------
// 4. CABANE DES COMPAGNONS (sprites détourés sur le pont en bois)
// ---------------------------------------------------------------------------
class _CompanionsScreen extends StatefulWidget {
  const _CompanionsScreen({required this.player});
  final Player player;

  @override
  State<_CompanionsScreen> createState() => _CompanionsScreenState();
}

class _CompanionsScreenState extends State<_CompanionsScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();
  Mascot _view = Mascot.mouette;

  @override
  void initState() {
    super.initState();
    _view = widget.player.activeMascot ?? Mascot.mouette;
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  static String _spritePath(Mascot m) => 'assets/sprites/mascots/${m.name}.png';

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      body: Stack(children: [
        // Ciel + coucher de soleil + pont en bois
        Positioned.fill(
          child: CustomPaint(painter: _CompanionStagePainter()),
        ),
        ListenableBuilder(
          listenable: p,
          builder: (context, _) {
            final lv = p.mascotLevel(_view);
            final unlocked = p.ascensions >= _view.ascensions;
            final active = p.activeMascot == _view;
            return Column(children: [
              _topBar(context, 'Compagnons', dark: true),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0x663E1408),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0x55FFE0B2), width: 1.2),
                ),
                child: const FittedBox(fit: BoxFit.scaleDown, child: WalletRow()),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: _anim,
                      builder: (_, child) {
                        final t = _anim.value * 2 * pi;
                        final bob = sin(t) * 7;
                        final tilt = sin(t * 0.5) * 0.03;
                        return Column(mainAxisSize: MainAxisSize.min, children: [
                          Transform.translate(
                            offset: Offset(0, bob),
                            child: Transform.rotate(angle: tilt, child: child),
                          ),
                          // Ombre douce sur le pont qui suit le rebond
                          Transform.scale(
                            scale: 1.0 - bob * 0.018,
                            child: Container(
                              width: 145,
                              height: 22,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(50),
                                color: const Color(0x45000000),
                              ),
                            ),
                          ),
                        ]);
                      },
                      child: Stack(alignment: Alignment.center, children: [
                        Container(
                          width: 210,
                          height: 210,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                active ? const Color(0x77FFE082) : const Color(0x55FFFFFF),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          height: 220,
                          child: ColorFiltered(
                            colorFilter: unlocked
                                ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                : const ColorFilter.mode(Color(0xBB1C2B33), BlendMode.srcATop),
                            child: Image.asset(_spritePath(_view), fit: BoxFit.contain),
                          ),
                        ),
                        if (!unlocked)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xCC0D1B2A),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white54, width: 2),
                            ),
                            child: const Icon(Icons.lock_rounded, color: Colors.white, size: 32),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 24),
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                      decoration: BoxDecoration(
                        color: const Color(0xF5FFF8EA),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: active ? Sea.gold : const Color(0xFF7D4E24), width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 5))],
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(_view.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 23)),
                          if (active) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(color: Sea.teal, borderRadius: BorderRadius.circular(8)),
                              child: const Text('ACTIF', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 10)),
                            ),
                          ],
                        ]),
                        const SizedBox(height: 4),
                        Text(
                          unlocked ? _view.description : 'Débloqué à l\'Ascension\u00A0${_view.ascensions}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          for (var i = 0; i < 5; i++)
                            Icon(Icons.star_rounded, color: i < lv ? Sea.gold : const Color(0x337D4E24), size: 26),
                        ]),
                        const SizedBox(height: 10),
                        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
                          if (lv > 0)
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: active ? Sea.teal : const Color(0xFF607D8B),
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () {
                                Feel.play(Sfx.clic);
                                p.selectMascot(active ? null : _view);
                              },
                              icon: Icon(active ? Icons.check_circle_rounded : Icons.sailing_rounded, size: 18),
                              label: Text(active ? 'Embarqué' : 'Embarquer', style: const TextStyle(fontWeight: FontWeight.w900)),
                            ),
                          if (lv < 5 && unlocked)
                            FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: Sea.coral, foregroundColor: Colors.white),
                              onPressed: p.gold >= _view.costAt(lv)
                                  ? () {
                                      Feel.play(Sfx.pieces);
                                      p.buyOrUpgradeMascot(_view);
                                    }
                                  : null,
                              icon: const GameIcon('coin', size: 18),
                              label: Text(
                                lv == 0 ? 'Adopter · ${_fmt(_view.costAt(lv))}' : 'Niv. ${lv + 1} · ${_fmt(_view.costAt(lv))}',
                                style: const TextStyle(fontWeight: FontWeight.w900),
                              ),
                            ),
                        ]),
                      ]),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  child: Row(children: [
                    for (final m in Mascot.values)
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            Feel.play(Sfx.clic);
                            setState(() => _view = m);
                          },
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                            decoration: BoxDecoration(
                              color: _view == m ? const Color(0xFFFFF8E1) : const Color(0xCC5D3A1E),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: p.activeMascot == m ? Sea.gold : (_view == m ? const Color(0xFF7D4E24) : Colors.white30),
                                width: p.activeMascot == m ? 3 : 2,
                              ),
                              boxShadow: _view == m ? const [BoxShadow(color: Color(0x55FFD54F), blurRadius: 8)] : null,
                            ),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              SizedBox(
                                width: 48,
                                height: 48,
                                child: ColorFiltered(
                                  colorFilter: p.ascensions >= m.ascensions
                                      ? const ColorFilter.mode(Colors.transparent, BlendMode.dst)
                                      : const ColorFilter.mode(Color(0xAA263238), BlendMode.srcATop),
                                  child: Image.asset(_spritePath(m), fit: BoxFit.contain),
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  m.label,
                                  style: TextStyle(color: _view == m ? Sea.ink : Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
                                ),
                              ),
                              Text(
                                p.ascensions >= m.ascensions ? 'niv. ${p.mascotLevel(m)}' : 'A${m.ascensions}',
                                style: TextStyle(color: _view == m ? Sea.inkSoft : Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
                              ),
                            ]),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ]),
    );
  }
}

class _CompanionStagePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Ciel chaleureux de fin d'après-midi
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B7FA3), Color(0xFF7EC8D9), Color(0xFFF6C68B), Color(0xFFE79E61)],
          stops: [0.0, 0.42, 0.66, 0.72],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    // Mer au loin
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.50, w, h * 0.14),
      Paint()..color = const Color(0xFF226F8E),
    );
    // Reflets dorés sur l'eau
    final reflP = Paint()..color = const Color(0x55FFF0B8);
    for (var i = 0; i < 6; i++) {
      final y = h * 0.52 + i * 10;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w * 0.5, y), width: 130 - i * 12.0, height: 3.5), const Radius.circular(3)), reflP);
    }
    // Pont en bois du port
    final deckTop = h * 0.59;
    canvas.drawRect(
      Rect.fromLTWH(0, deckTop, w, h - deckTop),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFB77B46), Color(0xFF8C5327), Color(0xFF633717)],
        ).createShader(Rect.fromLTWH(0, deckTop, w, h - deckTop)),
    );
    final plankP = Paint()
      ..color = const Color(0x443E200B)
      ..strokeWidth = 2;
    for (var i = 0; i < 12; i++) {
      final py = deckTop + i * ((h - deckTop) / 10);
      canvas.drawLine(Offset(0, py), Offset(w, py), plankP);
    }
    // Rambarde & cordage
    canvas.drawRect(Rect.fromLTWH(0, deckTop - 8, w, 10), Paint()..color = const Color(0xFF6E401C));
    canvas.drawLine(Offset(0, deckTop - 8), Offset(w, deckTop - 8), Paint()..color = const Color(0xFFCE9A66)..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// 5. PLACE DU MARCHAND & MONUMENTS (étal illustré + parchemins)
// ---------------------------------------------------------------------------
class _MerchantScreen extends StatefulWidget {
  const _MerchantScreen({required this.player});
  final Player player;

  @override
  State<_MerchantScreen> createState() => _MerchantScreenState();
}

class _MerchantScreenState extends State<_MerchantScreen> {
  final _rng = Random();
  String? _boxMsg;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final contracts = p.todayContracts();
    return Scaffold(
      backgroundColor: const Color(0xFFF9EFE0),
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) => Column(children: [
          // Bannière d'étal illustrée avec auvent rayé et titre centré sur une ligne
          _MerchantHeader(context: context),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                // Caisse mystère illustrée
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFFFFF8E1), Color(0xFFFFE7B3)],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFD08C34), width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x286B3E14), blurRadius: 10, offset: Offset(0, 4))],
                  ),
                  child: Row(children: [
                    const SizedBox(
                      width: 82,
                      height: 82,
                      child: CustomPaint(painter: _TreasureChestPainter()),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Flexible(
                            child: Text('Caisse mystère', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(8)),
                            child: const Text('LOOT', style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w900)),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        Text(
                          _boxMsg ?? 'Écailles, perles ou carte bonus.\nPrix ×2 à chaque achat.',
                          style: TextStyle(
                            color: _boxMsg != null ? const Color(0xFFBF360C) : Sea.inkSoft,
                            fontWeight: _boxMsg != null ? FontWeight.w800 : FontWeight.w600,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 36,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Sea.coral,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0x558D6E63),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: p.gold >= p.mysteryBoxCost
                                ? () {
                                    final r = p.buyMysteryBox(_rng);
                                    if (r != null) {
                                      Feel.play(Sfx.coffre);
                                      setState(() => _boxMsg = r);
                                    }
                                  }
                                : null,
                            icon: const GameIcon('coin', size: 18),
                            label: Text('Ouvrir · ${_fmt(p.mysteryBoxCost)}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 18),
                // Titre Monuments
                _sectionRibbon('Monuments du Port', Icons.account_balance_rounded, const Color(0xFF1565C0)),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.92,
                  children: [
                    for (final m in Monument.values)
                      _MonumentCard(player: p, monument: m),
                  ],
                ),
                const SizedBox(height: 18),
                // Titre Contrats
                _sectionRibbon(
                  p.ascensions >= 4 ? 'Contrats du jour' : 'Contrats du jour (A4+)',
                  Icons.history_edu_rounded,
                  const Color(0xFF9C3D18),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < contracts.length; i++)
                  _ContractCard(player: p, index: i, contract: contracts[i]),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _sectionRibbon(String title, IconData icon, Color color) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
      const SizedBox(width: 8),
      Text(title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
      const SizedBox(width: 8),
      const Expanded(child: Divider(color: Color(0x337D4E24), thickness: 2)),
    ]);
  }
}

class _MerchantHeader extends StatelessWidget {
  const _MerchantHeader({required this.context});
  final BuildContext context;

  @override
  Widget build(BuildContext _) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFC63B1A), Color(0xFFE05A2B)],
        ),
        boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                GestureDetector(
                  onTap: () {
                    Feel.play(Sfx.clic);
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0x553E1408),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xAAFFE0B2), width: 2),
                    ),
                    child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                  ),
                ),
                const Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          'Place du Marchand',
                          maxLines: 1,
                          style: TextStyle(
                            color: Color(0xFFFFF8E1),
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            shadows: [Shadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 2))],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 40),
              ]),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0x403E1408),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0x55FFE0B2), width: 1.2),
                ),
                child: const FittedBox(fit: BoxFit.scaleDown, child: WalletRow()),
              ),
            ]),
          ),
        ),
        const SizedBox(
          height: 18,
          width: double.infinity,
          child: CustomPaint(painter: _MarketAwningPainter()),
        ),
      ]),
    );
  }
}

class _MarketAwningPainter extends CustomPainter {
  const _MarketAwningPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const stripes = 10;
    final sw = size.width / stripes;
    for (var i = 0; i < stripes; i++) {
      final col = i.isEven ? const Color(0xFFFFF5E1) : const Color(0xFFB92E14);
      final rect = Rect.fromLTWH(i * sw, 0, sw + 0.5, size.height - 6);
      canvas.drawRect(rect, Paint()..color = col);
      canvas.drawCircle(Offset(i * sw + sw / 2, size.height - 6), sw / 2 + 0.3, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TreasureChestPainter extends CustomPainter {
  const _TreasureChestPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    // Halo lumineux
    canvas.drawCircle(
      c,
      size.width * 0.48,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0x99FFD54F), Color(0x00FFD54F)])
            .createShader(Rect.fromCircle(center: c, radius: size.width * 0.48)),
    );
    // Corps en bois
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 10), width: 62, height: 34), const Radius.circular(6));
    canvas.drawRRect(body, Paint()..color = const Color(0xFF8D4E21));
    canvas.drawRRect(body, Paint()..color = const Color(0xFF4A250C)..style = PaintingStyle.stroke..strokeWidth = 2.5);
    // Couvercle bombé
    final lid = RRect.fromRectAndCorners(
      Rect.fromCenter(center: c + const Offset(0, -10), width: 66, height: 22),
      topLeft: const Radius.circular(14),
      topRight: const Radius.circular(14),
      bottomLeft: const Radius.circular(3),
      bottomRight: const Radius.circular(3),
    );
    canvas.drawRRect(lid, Paint()..color = const Color(0xFFA95F28));
    canvas.drawRRect(lid, Paint()..color = const Color(0xFF4A250C)..style = PaintingStyle.stroke..strokeWidth = 2.5);
    // Bandes dorées
    final goldP = Paint()..color = const Color(0xFFFFC107);
    canvas.drawRect(Rect.fromCenter(center: c + const Offset(-18, 0), width: 7, height: 48), goldP);
    canvas.drawRect(Rect.fromCenter(center: c + const Offset(18, 0), width: 7, height: 48), goldP);
    // Serrure centrale
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 0), width: 16, height: 18), const Radius.circular(4)),
      Paint()..color = const Color(0xFFFFD54F),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 0), width: 16, height: 18), const Radius.circular(4)),
      Paint()..color = const Color(0xFF6D4C00)..style = PaintingStyle.stroke..strokeWidth = 2,
    );
    canvas.drawCircle(c + const Offset(0, -1), 3, Paint()..color = const Color(0xFF4A250C));
    // Petites étincelles
    final sp = Paint()..color = Colors.white;
    canvas.drawCircle(c + const Offset(-28, -24), 2.5, sp);
    canvas.drawCircle(c + const Offset(28, -20), 3, sp);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MonumentCard extends StatelessWidget {
  const _MonumentCard({required this.player, required this.monument});
  final Player player;
  final Monument monument;

  @override
  Widget build(BuildContext context) {
    final built = player.monuments.contains(monument);
    final canBuy = !built && player.gold >= monument.cost;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: built
              ? const [Color(0xFFFFF8D6), Color(0xFFFFE596)]
              : const [Color(0xFFFFFFFF), Color(0xFFEBF5F7)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: built ? Sea.gold : const Color(0xFFB3CFD4), width: built ? 3 : 2),
        boxShadow: const [BoxShadow(color: Color(0x1E0E3B4A), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SizedBox(
            width: 68,
            height: 62,
            child: CustomPaint(painter: _MonumentArtPainter(monument, built: built)),
          ),
          Text(
            monument.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13, height: 1.1),
          ),
          Text(
            monument.description,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(color: Sea.inkSoft, fontSize: 10.5, fontWeight: FontWeight.w600, height: 1.15),
          ),
          if (built)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Sea.teal,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('Construit ✓', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11)),
            )
          else
            SizedBox(
              height: 30,
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: canBuy ? const Color(0xFF1565C0) : const Color(0x5578909C),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: canBuy
                    ? () {
                        Feel.play(Sfx.legendaire);
                        player.buyMonument(monument);
                      }
                    : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const GameIcon('coin', size: 15),
                    const SizedBox(width: 4),
                    Text(_fmt(monument.cost), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MonumentArtPainter extends CustomPainter {
  const _MonumentArtPainter(this.m, {required this.built});
  final Monument m;
  final bool built;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h / 2);
    // Cercle de fond pastel
    final bg = switch (m) {
      Monument.phareOr => const Color(0xFFE3F2FD),
      Monument.statueKraken => const Color(0xFFF3E5F5),
      Monument.observatoire => const Color(0xFF263257),
      Monument.grandQuai => const Color(0xFFE0F7FA),
    };
    canvas.drawCircle(c, min(w, h) * 0.47, Paint()..color = bg);
    if (built) {
      canvas.drawCircle(c, min(w, h) * 0.47, Paint()..color = const Color(0x33FFD54F));
    }
    switch (m) {
      case Monument.phareOr:
        // Faisceau lumineux
        final beam = Path()
          ..moveTo(c.dx + 4, c.dy - 14)
          ..lineTo(c.dx + 28, c.dy - 24)
          ..lineTo(c.dx + 28, c.dy - 4)
          ..close();
        canvas.drawPath(beam, Paint()..color = const Color(0xAAFFD54F));
        // Tour rayée
        final tower = Path()
          ..moveTo(c.dx - 11, c.dy + 20)
          ..lineTo(c.dx - 7, c.dy - 12)
          ..lineTo(c.dx + 7, c.dy - 12)
          ..lineTo(c.dx + 11, c.dy + 20)
          ..close();
        canvas.drawPath(tower, Paint()..color = Colors.white);
        canvas.drawRect(Rect.fromLTWH(c.dx - 9, c.dy + 2, 18, 8), Paint()..color = const Color(0xFFD32F2F));
        canvas.drawRect(Rect.fromLTWH(c.dx - 7, c.dy - 10, 14, 6), Paint()..color = const Color(0xFFD32F2F));
        // Lanterne
        canvas.drawCircle(c + const Offset(0, -14), 5, Paint()..color = const Color(0xFFFFD54F));
        canvas.drawPath(Path()..moveTo(c.dx - 8, c.dy - 16)..lineTo(c.dx, c.dy - 24)..lineTo(c.dx + 8, c.dy - 16)..close(), Paint()..color = const Color(0xFFB71C1C));
      case Monument.statueKraken:
        // Socle pierre
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + const Offset(0, 16), width: 32, height: 12), const Radius.circular(3)), Paint()..color = const Color(0xFF90A4AE));
        // Tête kraken
        canvas.drawOval(Rect.fromCenter(center: c + const Offset(0, -4), width: 22, height: 26), Paint()..color = const Color(0xFF7B1FA2));
        // Tentacules
        final tp = Paint()..color = const Color(0xFF9C27B0)..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round;
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(-13, 8), width: 16, height: 14), 0.2, 2.5, false, tp);
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(13, 8), width: 16, height: 14), 0.4, 2.5, false, tp);
        // Yeux
        canvas.drawCircle(c + const Offset(-4, -3), 2.5, Paint()..color = const Color(0xFFFFEB3B));
        canvas.drawCircle(c + const Offset(4, -3), 2.5, Paint()..color = const Color(0xFFFFEB3B));
        // Couronne
        canvas.drawPath(Path()..moveTo(c.dx - 7, c.dy - 15)..lineTo(c.dx - 5, c.dy - 22)..lineTo(c.dx, c.dy - 17)..lineTo(c.dx + 5, c.dy - 22)..lineTo(c.dx + 7, c.dy - 15)..close(), Paint()..color = const Color(0xFFFFD54F));
      case Monument.observatoire:
        // Lune & étoiles
        canvas.drawCircle(c + const Offset(14, -14), 6, Paint()..color = const Color(0xFFFFE082));
        canvas.drawCircle(c + const Offset(-14, -14), 2, Paint()..color = Colors.white);
        // Dôme
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(0, 6), width: 38, height: 36), pi, pi, true, Paint()..color = const Color(0xFF90CAF9));
        canvas.drawRect(Rect.fromCenter(center: c + const Offset(0, 14), width: 40, height: 16), Paint()..color = const Color(0xFFCFD8DC));
        // Télescope
        canvas.drawLine(c + const Offset(2, -4), c + const Offset(16, -10), Paint()..color = const Color(0xFFFFB300)..strokeWidth = 5..strokeCap = StrokeCap.round);
      case Monument.grandQuai:
        // Mer
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(0, 14), width: 52, height: 22), 0, pi, true, Paint()..color = const Color(0xFF0288D1));
        // Planches & poteaux
        canvas.drawRect(Rect.fromCenter(center: c + const Offset(0, 6), width: 46, height: 7), Paint()..color = const Color(0xFF8D5524));
        for (final dx in const [-16.0, 0.0, 16.0]) {
          canvas.drawRect(Rect.fromCenter(center: c + Offset(dx, 12), width: 5, height: 16), Paint()..color = const Color(0xFF5D3A1A));
        }
        // Drapeaux
        canvas.drawLine(c + const Offset(-14, 2), c + const Offset(-14, -18), Paint()..color = const Color(0xFF5D3A1A)..strokeWidth = 2.5);
        canvas.drawPath(Path()..moveTo(c.dx - 13, c.dy - 18)..lineTo(c.dx + 2, c.dy - 13)..lineTo(c.dx - 13, c.dy - 8)..close(), Paint()..color = Sea.coral);
        canvas.drawCircle(c + const Offset(14, -2), 5, Paint()..color = const Color(0xFFFFD54F));
    }
  }

  @override
  bool shouldRepaint(covariant _MonumentArtPainter old) => old.m != m || old.built != built;
}

class _ContractCard extends StatelessWidget {
  const _ContractCard({required this.player, required this.index, required this.contract});
  final Player player;
  final int index;
  final MerchantContract contract;

  @override
  Widget build(BuildContext context) {
    final prog = index < player.contractProgress.length ? player.contractProgress[index] : 0;
    final claimed = index < player.contractClaimed.length && player.contractClaimed[index];
    final ready = !claimed && prog >= contract.goal && player.ascensions >= 4;
    final ratio = (prog / contract.goal).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: claimed ? const Color(0xFFF0EDE5) : const Color(0xFFFFF8EA),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ready ? Sea.gold : const Color(0xFFD7B892), width: ready ? 2.5 : 2),
        boxShadow: const [BoxShadow(color: Color(0x185D3A1E), blurRadius: 6, offset: Offset(0, 3))],
      ),
      child: Row(children: [
        // Sceau en cire
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: claimed ? Sea.teal : (ready ? const Color(0xFFFFB300) : const Color(0xFFB73A1D)),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))],
          ),
          child: Icon(
            claimed ? Icons.check_rounded : (ready ? Icons.card_giftcard_rounded : Icons.anchor_rounded),
            color: Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(contract.text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.2)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 7,
                backgroundColor: const Color(0x287D4E24),
                valueColor: AlwaysStoppedAnimation(claimed ? Sea.teal : (ready ? Sea.gold : Sea.coral)),
              ),
            ),
            const SizedBox(height: 5),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('$prog/${contract.goal}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 11.5)),
              _rewardMini('pearl', '${contract.pearls}', const Color(0xFF0288D1)),
              _rewardMini('scale', '${contract.scales}', const Color(0xFFE65100)),
            ]),
          ]),
        ),
        const SizedBox(width: 8),
        if (claimed)
          const Icon(Icons.verified_rounded, color: Sea.teal, size: 28)
        else
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ready ? Sea.teal : const Color(0x448D6E63),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: ready
                ? () {
                    Feel.play(Sfx.pieces);
                    player.claimContract(index);
                  }
                : null,
            child: const Text('Prendre', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
          ),
      ]),
    );
  }

  Widget _rewardMini(String icon, String value, Color color) => Row(mainAxisSize: MainAxisSize.min, children: [
        GameIcon(icon, size: 16),
        const SizedBox(width: 3),
        Text(value, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12)),
      ]);
}

// ---------------------------------------------------------------------------
// 6. AUTEL DES ABYSSES (Plongées maudites & Boss Apex)
// ---------------------------------------------------------------------------
class _AltarScreen extends StatelessWidget {
  const _AltarScreen({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final p = player;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF140B29), Color(0xFF2B124C), Color(0xFF0E061A)],
          ),
        ),
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) => Column(children: [
            _topBar(context, 'Autel des Abysses', dark: true),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(14), children: [
                Text(
                  p.ascensions >= 6 ? 'Active des sceaux maudits pour multiplier tes gains :' : 'Sceaux maudits débloqués à l\'Ascension 6.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.0,
                  children: [
                    for (final c in Curse.values)
                      Builder(builder: (_) {
                        final on = p.activeCurses.contains(c);
                        final ok = p.ascensions >= 6;
                        return GestureDetector(
                          onTap: ok
                              ? () {
                                  Feel.play(Sfx.clic);
                                  p.toggleCurse(c);
                                }
                              : null,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: on ? const Color(0xFF512DA8) : const Color(0xFF1E1338),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: on ? const Color(0xFFFFD54F) : Colors.white24, width: on ? 3 : 2),
                              boxShadow: on ? [const BoxShadow(color: Color(0x99BA68C8), blurRadius: 16)] : null,
                            ),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(on ? Icons.brightness_high_rounded : Icons.brightness_2_rounded,
                                  color: on ? const Color(0xFFFFD54F) : Colors.white54, size: 32),
                              const SizedBox(height: 6),
                              Text(c.label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 4),
                              Text(c.penalty, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 10)),
                              const SizedBox(height: 4),
                              Text(c.reward, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE082), fontWeight: FontWeight.w800, fontSize: 11)),
                            ]),
                          ),
                        );
                      }),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.apexMode ? const Color(0xFF6A1B9A) : const Color(0xFF1E1338),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: p.apexMode ? Sea.gold : Colors.white24, width: 2),
                  ),
                  child: SwitchListTile(
                    title: const Text('Mode Boss Apex (A7+)', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                    subtitle: Text(
                      p.apexUnlocked
                          ? 'Rejouer les boss renforcés pour des perles'
                          : 'Bats tous les boss du monde actuel à l\'Ascension 7+',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    value: p.apexMode,
                    onChanged: p.apexUnlocked ? (_) => p.toggleApex() : null,
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
