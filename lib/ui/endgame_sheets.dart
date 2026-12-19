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
            // Barre supérieure
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: _topBar(
                context,
                'L\'Île du Port',
                dark: true,
                trailing: const WalletRow(),
              ),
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
                Positioned(left: 0, right: 0, top: 0, child: _topBar(context, 'Aquarium Vivant', dark: true)),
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
                                style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                                onPressed: p.gold >= aquariumUnlockCosts[i]
                                    ? () {
                                        Feel.play(Sfx.pieces);
                                        p.unlockTank(i);
                                      }
                                    : null,
                                child: Text(_fmt(aquariumUnlockCosts[i]), style: const TextStyle(fontSize: 12)),
                              ),
                            )
                          else if (lv < 5)
                            SizedBox(
                              height: 28,
                              width: double.infinity,
                              child: FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: EdgeInsets.zero),
                                onPressed: p.gold >= aquariumUpgradeCost(i, lv)
                                    ? () {
                                        Feel.play(Sfx.pieces);
                                        p.upgradeTank(i);
                                      }
                                    : null,
                                child: Text('Améliorer ${_fmt(aquariumUpgradeCost(i, lv))}', style: const TextStyle(fontSize: 11)),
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
class _ConstellationTreeScreen extends StatefulWidget {
  const _ConstellationTreeScreen({required this.player});
  final Player player;

  @override
  State<_ConstellationTreeScreen> createState() => _ConstellationTreeScreenState();
}

class _ConstellationTreeScreenState extends State<_ConstellationTreeScreen> {
  AscNode _selected = AscNode.descenteRapide;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    const branches = [
      (AscBranch.plongeur, 'Plongeur', Color(0xFF4FC3F7), Icons.scuba_diving_rounded),
      (AscBranch.chasseur, 'Chasseur', Color(0xFFFF8A65), Icons.whatshot_rounded),
      (AscBranch.armateur, 'Armateur', Color(0xFF81C784), Icons.sailing_rounded),
      (AscBranch.collectionneur, 'Collect.', Color(0xFFFFD54F), Icons.auto_awesome_rounded),
    ];
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF090821), Color(0xFF1A1547), Color(0xFF0C102E)],
          ),
        ),
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) {
            final selLv = p.ascLevel(_selected);
            final selMax = selLv >= _selected.maxLevel;
            return Column(children: [
              _topBar(
                context,
                'Constellations',
                dark: true,
                trailing: TextButton(
                  onPressed: p.ascTree.isNotEmpty ? () => p.resetAscTree() : null,
                  child: const Text('Reset', style: TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.w800)),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0x552E2866),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x88FFD54F), width: 1.5),
                ),
                child: Text(
                  'Étoiles libres : ${p.ascStarsFree} ★  (Total : ${p.ascStarsTotal})',
                  style: const TextStyle(color: Color(0xFFFFE082), fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(height: 16),
              // 4 colonnes de l'arbre de compétences reliées par des lignes dorées
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (br, label, col, ic) in branches)
                        Expanded(
                          child: Column(children: [
                            Text(label, style: TextStyle(color: col, fontWeight: FontWeight.w900, fontSize: 12)),
                            const SizedBox(height: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  for (var idx = 0; idx < AscNode.values.where((n) => n.branch == br).length; idx++) ...[
                                    if (idx > 0) Container(width: 3, height: 26, color: col.withValues(alpha: 0.45)),
                                    Builder(builder: (_) {
                                      final node = AscNode.values.where((n) => n.branch == br).toList()[idx];
                                      final lv = p.ascLevel(node);
                                      final sel = _selected == node;
                                      return GestureDetector(
                                        onTap: () {
                                          Feel.play(Sfx.clic);
                                          setState(() => _selected = node);
                                        },
                                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                                          Container(
                                            width: 58,
                                            height: 58,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: lv > 0 ? col.withValues(alpha: 0.35) : const Color(0xFF141436),
                                              border: Border.all(
                                                color: sel ? Colors.white : (lv > 0 ? col : Colors.white24),
                                                width: sel ? 3.5 : 2,
                                              ),
                                              boxShadow: lv > 0 || sel
                                                  ? [BoxShadow(color: col.withValues(alpha: 0.6), blurRadius: 14)]
                                                  : null,
                                            ),
                                            child: Icon(ic, color: lv > 0 ? Colors.white : col.withValues(alpha: 0.7), size: 26),
                                          ),
                                          const SizedBox(height: 4),
                                          Text('$lv/${node.maxLevel}',
                                              style: TextStyle(color: lv > 0 ? Colors.white : Colors.white60, fontSize: 11, fontWeight: FontWeight.w800)),
                                        ]),
                                      );
                                    }),
                                  ],
                                ],
                              ),
                            ),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
              // Panneau de détail de l'étoile sélectionnée
              SafeArea(
                top: false,
                child: Container(
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xDD1A1845),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white24, width: 2),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(_selected.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                        const SizedBox(height: 3),
                        Text(_selected.description, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFB300), foregroundColor: Colors.black),
                      onPressed: !selMax && p.ascStarsFree >= _selected.cost
                          ? () {
                              Feel.play(Sfx.coffre);
                              p.buyAscNode(_selected);
                            }
                          : null,
                      child: Text(selMax ? 'Max' : '${_selected.cost} ★', style: const TextStyle(fontWeight: FontWeight.w900)),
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
}

// ---------------------------------------------------------------------------
// 4. CABANE DES COMPAGNONS (écran dédié avec illustration animée)
// ---------------------------------------------------------------------------
class _CompanionsScreen extends StatefulWidget {
  const _CompanionsScreen({required this.player});
  final Player player;

  @override
  State<_CompanionsScreen> createState() => _CompanionsScreenState();
}

class _CompanionsScreenState extends State<_CompanionsScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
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

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF4A90A4), Color(0xFFF3B778), Color(0xFF8C5A32)],
          ),
        ),
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) {
            final lv = p.mascotLevel(_view);
            final unlocked = p.ascensions >= _view.ascensions;
            final active = p.activeMascot == _view;
            return Column(children: [
              _topBar(context, 'Compagnons', dark: true),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 190,
                      height: 190,
                      child: AnimatedBuilder(
                        animation: _anim,
                        builder: (_, _) => CustomPaint(painter: _MascotPainter(_view, _anim.value * 2 * pi)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(_view.label,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26, shadows: [Shadow(color: Colors.black38, blurRadius: 6)])),
                    Text(unlocked ? _view.description : 'Débloqué à l\'Ascension ${_view.ascensions}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFFFF8E1), fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 0; i < 5; i++)
                        Icon(Icons.star_rounded, color: i < lv ? Sea.gold : Colors.white30, size: 26),
                    ]),
                    const SizedBox(height: 12),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (lv > 0)
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: active ? Sea.teal : Colors.white24),
                          onPressed: () {
                            Feel.play(Sfx.clic);
                            p.selectMascot(active ? null : _view);
                          },
                          child: Text(active ? 'Embarqué ✓' : 'Embarquer'),
                        ),
                      if (lv > 0 && lv < 5) const SizedBox(width: 10),
                      if (lv < 5 && unlocked)
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Sea.coral),
                          onPressed: p.gold >= _view.costAt(lv)
                              ? () {
                                  Feel.play(Sfx.pieces);
                                  p.buyOrUpgradeMascot(_view);
                                }
                              : null,
                          child: Text(lv == 0 ? 'Adopter (${_fmt(_view.costAt(lv))})' : 'Améliorer (${_fmt(_view.costAt(lv))})'),
                        ),
                    ]),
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
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _view == m ? const Color(0xFFFFF8E1) : const Color(0x885D3A1E),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: p.activeMascot == m ? Sea.gold : Colors.white30, width: 2.5),
                            ),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Text(m.label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: _view == m ? Sea.ink : Colors.white, fontWeight: FontWeight.w900, fontSize: 11)),
                              Text('niv. ${p.mascotLevel(m)}',
                                  style: TextStyle(color: _view == m ? Sea.inkSoft : Colors.white70, fontSize: 10)),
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
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.m, this.t);
  final Mascot m;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + sin(t) * 8);
    // Socle doré.
    canvas.drawCircle(c, 74, Paint()..color = const Color(0x44FFFFFF));
    switch (m) {
      case Mascot.mouette:
        canvas.drawOval(Rect.fromCenter(center: c, width: 96, height: 62), Paint()..color = Colors.white);
        canvas.drawArc(Rect.fromCenter(center: c + const Offset(-26, -12), width: 60, height: 34), pi, pi, false,
            Paint()..color = const Color(0xFF607D8B)..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round);
        canvas.drawCircle(c + const Offset(28, -14), 22, Paint()..color = Colors.white);
        canvas.drawCircle(c + const Offset(36, -16), 4, Paint()..color = Colors.black);
        canvas.drawPath(Path()..moveTo(c.dx + 46, c.dy - 14)..lineTo(c.dx + 68, c.dy - 9)..lineTo(c.dx + 46, c.dy - 4)..close(),
            Paint()..color = const Color(0xFFFFB300));
      case Mascot.phoque:
        canvas.drawOval(Rect.fromCenter(center: c, width: 106, height: 70), Paint()..color = const Color(0xFF90A4AE));
        canvas.drawCircle(c + const Offset(30, -18), 28, Paint()..color = const Color(0xFFB0BEC5));
        canvas.drawCircle(c + const Offset(38, -22), 5, Paint()..color = Colors.black);
        canvas.drawCircle(c + const Offset(50, -14), 6, Paint()..color = const Color(0xFF263238));
      case Mascot.crabe:
        canvas.drawOval(Rect.fromCenter(center: c + const Offset(0, 6), width: 92, height: 60), Paint()..color = const Color(0xFFFFB300));
        canvas.drawCircle(c + const Offset(-42, -16), 18, Paint()..color = const Color(0xFFFF8F00));
        canvas.drawCircle(c + const Offset(42, -16), 18, Paint()..color = const Color(0xFFFF8F00));
        canvas.drawCircle(c + const Offset(-16, -24), 7, Paint()..color = Colors.black);
        canvas.drawCircle(c + const Offset(16, -24), 7, Paint()..color = Colors.black);
      case Mascot.dragonnet:
        canvas.drawOval(Rect.fromCenter(center: c, width: 88, height: 68), Paint()..color = const Color(0xFFE64A19));
        canvas.drawCircle(c + const Offset(28, -22), 24, Paint()..color = const Color(0xFFFF7043));
        canvas.drawCircle(c + const Offset(36, -26), 5, Paint()..color = const Color(0xFFFFEB3B));
        canvas.drawCircle(c + Offset(-38, -24 + sin(t * 2) * 4), 16, Paint()..color = const Color(0xFFFFB300));
    }
  }

  @override
  bool shouldRepaint(covariant _MascotPainter old) => old.t != t || old.m != m;
}

// ---------------------------------------------------------------------------
// 5. PLACE DU MARCHAND & MONUMENTS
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
      backgroundColor: Sea.cream,
      body: ListenableBuilder(
        listenable: p,
        builder: (context, _) => Column(children: [
          Container(
            color: const Color(0xFFD84315),
            child: _topBar(context, 'Place du Marchand', dark: true, trailing: const WalletRow()),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              Card(
                color: const Color(0xFFFFF8E1),
                child: ListTile(
                  leading: const Icon(Icons.inventory_2_rounded, color: Sea.coral, size: 36),
                  title: const Text('Caisse mystère', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
                  subtitle: Text(_boxMsg ?? 'Écailles, perles ou tirage de carte. Prix ×2 par achat.'),
                  trailing: FilledButton(
                    onPressed: p.gold >= p.mysteryBoxCost
                        ? () {
                            final r = p.buyMysteryBox(_rng);
                            if (r != null) {
                              Feel.play(Sfx.coffre);
                              setState(() => _boxMsg = r);
                            }
                          }
                        : null,
                    child: Text(_fmt(p.mysteryBoxCost)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Monuments du Port (permanents)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.25,
                children: [
                  for (final m in Monument.values)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: p.monuments.contains(m) ? const Color(0xFFFFF3C4) : const Color(0xFFF0FBFB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: p.monuments.contains(m) ? Sea.gold : Sea.border, width: 2),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Text(m.label, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                        Text(m.description, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 11)),
                        if (p.monuments.contains(m))
                          const Text('Construit ✓', style: TextStyle(color: Sea.teal, fontWeight: FontWeight.w900, fontSize: 12))
                        else
                          SizedBox(
                            height: 28,
                            child: FilledButton(
                              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10)),
                              onPressed: p.gold >= m.cost
                                  ? () {
                                      Feel.play(Sfx.legendaire);
                                      p.buyMonument(m);
                                    }
                                  : null,
                              child: Text(_fmt(m.cost), style: const TextStyle(fontSize: 12)),
                            ),
                          ),
                      ]),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text('Contrats du jour (Ascension 4+)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 6),
              for (var i = 0; i < contracts.length; i++)
                Builder(builder: (_) {
                  final c = contracts[i];
                  final prog = i < p.contractProgress.length ? p.contractProgress[i] : 0;
                  final claimed = i < p.contractClaimed.length && p.contractClaimed[i];
                  return Card(
                    color: const Color(0xFFFFF8EC),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(c.text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
                      subtitle: Text('$prog/${c.goal} · ${c.pearls} perles, ${c.scales} écailles'),
                      trailing: claimed
                          ? const Icon(Icons.check_rounded, color: Sea.teal)
                          : FilledButton(
                              onPressed: prog >= c.goal && p.ascensions >= 4
                                  ? () {
                                      Feel.play(Sfx.pieces);
                                      p.claimContract(i);
                                    }
                                  : null,
                              child: const Text('Prendre'),
                            ),
                    ),
                  );
                }),
            ]),
          ),
        ]),
      ),
    );
  }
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
