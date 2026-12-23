import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/boat_painter.dart' show BoatArt, RodArt, SailorArt;
import '../game/feel.dart';
import '../game/hook_painter.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../state/player.dart';
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// Un habillage n'est proposé que si son dessin existe.
bool _drawn(BoatSkin s) => s == BoatSkin.classique || (Sprites.boats['skin_${s.name}'] != null && Sprites.boatMarks[s.name] != null);

bool _charDrawn(CharSkin s) => s != CharSkin.marin && Sprites.persos[s.name] != null;

bool _hookDrawn(HookSkin s) => s == HookSkin.classique || Sprites.hooks[s.name] != null;

bool _rodDrawn(RodSkin s) => Sprites.rods[s.name] != null;

/// Nombre d'habillages gagnés et proposés (bateaux, personnages, cannes, hameçons et traînées), sans compter ceux de départ.
(int, int) skinCount(Player p) {
  final boats = BoatSkin.values.skip(1).where(_drawn), hooks = HookSkin.values.skip(1).where(_hookDrawn), trails = TrailSkin.values.where((s) => s != TrailSkin.classique && s != TrailSkin.aucune);
  final sailors = CharSkin.values.skip(2).where(_charDrawn), rods = RodSkin.values.skip(1).where(_rodDrawn);
  return (
    sailors.where(p.charUnlocked).length + rods.where(p.rodUnlocked).length +
    boats.where(p.skinUnlocked).length + hooks.where(p.hookUnlocked).length + trails.where(p.trailUnlocked).length,
    sailors.length + rods.length + boats.length + hooks.length + trails.length,
  );
}

/// Tous les skins au même endroit, bateau ([tab] 0), personnage (1), canne (2), hameçon (3) et traînée (4) : ceux qu'on a gagnés, et comment gagner les autres.
Future<void> showSkinsSheet(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  const kinds = ['boat', 'char', 'rod', 'hook', 'trail'];
  // S'il y a un cadenas à ouvrir, on arrive sur son onglet.
  final fresh = player.newSkins;
  if (!fresh.any((s) => s.startsWith('${kinds[tab]}_'))) {
    final i = kinds.indexWhere((k) => fresh.any((s) => s.startsWith('${k}_')));
    if (i >= 0) tab = i;
  }
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setTab) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), children: [
            Text('Skins', style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Tabs(labels: [tr('Bateau', 'Boat'), tr('Marin', 'Sailor'), tr('Canne', 'Rod'), tr('Hameçon', 'Hook'), tr('Traînée', 'Trail')], selected: tab, icons: const ['port', 'crew', 'rod', 'skins', 'tide'], badges: [
              for (final k in kinds) player.newSkins.any((s) => s.startsWith('${k}_')),
            ], onTap: (i) => setTab(() => tab = i)),
            const SizedBox(height: 12),
            if (tab == 0)
              for (final s in skinsInOrder(BoatSkin.values, boatSkinOrder))
                if (_drawn(s))
                  _SkinTile(
                    picture: BoatArt(s.name, char: player.charSkin.name, rod: player.rodSkin.name),
                    key: ValueKey('boat_${s.name}'),
                    isNew: player.newSkins.contains('boat_${s.name}'),
                    onOpen: () => player.openSkin('boat_${s.name}'),
                    label: s.label,
                    how: s.how,
                    progress: player.skinProgress(s),
                    goal: s.goal,
                    worn: player.boatSkin == s,
                    onWear: () => player.wearSkin(s),
                  ),
            if (tab == 1)
              for (final s in skinsInOrder(CharSkin.values, charSkinOrder))
                if (_charDrawn(s))
                  _SkinTile(
                    picture: SailorArt(s.name, rod: player.rodSkin.name),
                    key: ValueKey('char_${s.name}'),
                    isNew: player.newSkins.contains('char_${s.name}'),
                    onOpen: () => player.openSkin('char_${s.name}'),
                    label: s.label,
                    how: s.how,
                    progress: player.charProgress(s),
                    goal: player.charGoal(s),
                    worn: player.charSkin == s,
                    onWear: () => player.wearChar(s),
                  ),
            if (tab == 2)
              for (final s in RodSkin.values)
                if (_rodDrawn(s))
                  _SkinTile(
                    picture: RodArt(s.name),
                    pictureWidth: 100,
                    key: ValueKey('rod_${s.name}'),
                    isNew: player.newSkins.contains('rod_${s.name}'),
                    onOpen: () => player.openSkin('rod_${s.name}'),
                    label: s.label,
                    how: s.how,
                    progress: player.rodProgress(s),
                    goal: player.rodGoal(s),
                    worn: player.rodSkin == s,
                    onWear: () => player.wearRod(s),
                  ),
            if (tab == 3)
              for (final s in skinsInOrder(HookSkin.values, hookSkinOrder))
                if (_hookDrawn(s))
                  _SkinTile(
                    picture: CustomPaint(painter: HookPicture(s.name)),
                    pictureWidth: 84,
                    key: ValueKey('hook_${s.name}'),
                    isNew: player.newSkins.contains('hook_${s.name}'),
                    onOpen: () => player.openSkin('hook_${s.name}'),
                    label: s.label,
                    how: s.how,
                    progress: player.hookProgress(s),
                    goal: player.hookGoal(s),
                    worn: player.hookSkin == s,
                    onWear: () => player.wearHook(s),
                  ),
            if (tab == 4)
              for (final s in skinsInOrder(TrailSkin.values, trailSkinOrder))
                _SkinTile(
                  picture: CustomPaint(painter: TrailPicture(s.name, player.hookSkin.name)),
                  pictureWidth: 84,
                  key: ValueKey('trail_${s.name}'),
                  isNew: player.newSkins.contains('trail_${s.name}'),
                  onOpen: () => player.openSkin('trail_${s.name}'),
                  label: s.label,
                  how: s.how,
                  progress: player.trailProgress(s),
                  goal: player.trailGoal(s),
                  worn: player.trailSkin == s,
                  onWear: () => player.wearTrail(s),
                ),
          ]),
        ),
      ),
    ),
  );
}

/// L'hameçon tel qu'en plongée, en deux fois plus grand.
class HookPicture extends CustomPainter {
  const HookPicture(this.skin);
  final String skin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(1.8);
    drawHook(canvas, const Offset(0, 8), skin: skin);
  }

  @override
  bool shouldRepaint(HookPicture old) => old.skin != skin;
}

/// La traînée derrière l'hameçon porté, sur un fond d'eau pour que les teintes claires se voient.
class TrailPicture extends CustomPainter {
  const TrailPicture(this.skin, this.hook);
  final String skin, hook;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.clipRRect(box);
    canvas.drawRRect(
        box,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1C7FA8), Color(0xFF0B3F66)])
              .createShader(box.outerRect));
    final p = Offset(size.width / 2 - 3, size.height - 20);
    if (skin == 'classique') {
      for (final (x, y, r) in const [(2.0, 30.0, 2.0), (-5.0, 40.0, 2.6), (7.0, 48.0, 3.0), (0.0, 58.0, 3.6)]) {
        canvas.drawCircle(
            p + Offset(x, -y),
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = const Color(0xCCFFFFFF));
      }
    } else if (skin != 'aucune') {
      HookTrail.preview(canvas, skin, p);
    }
    drawHook(canvas, p, skin: hook);
  }

  @override
  bool shouldRepaint(TrailPicture old) => old.skin != skin || old.hook != hook;
}

class _SkinTile extends StatefulWidget {
  const _SkinTile(
      {super.key,
      required this.picture,
      this.pictureWidth = 132,
      required this.label,
      required this.how,
      required this.progress,
      required this.goal,
      required this.worn,
      required this.onWear,
      required this.isNew,
      required this.onOpen});
  final Widget picture;
  final double pictureWidth;
  final String label, how;
  final int progress, goal;
  final bool worn;

  /// Gagné, mais encore sous cadenas.
  final bool isNew;
  final VoidCallback onWear, onOpen;

  @override
  State<_SkinTile> createState() => _SkinTileState();
}

class _SkinTileState extends State<_SkinTile> with SingleTickerProviderStateMixin {
  /// Le « i » est ouvert : on rappelle la condition d'un skin déjà débloqué.
  bool _showHow = false;

  /// Ouverture du cadenas : 1 quand il n'y a rien à montrer.
  late final _opening = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  void _tap() {
    if (widget.isNew) {
      Feel.play(Sfx.carte);
      _opening.forward(from: 0);
      widget.onOpen();
    } else if (widget.progress >= widget.goal && !widget.worn) {
      Feel.play(Sfx.carte);
      widget.onWear();
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: AnimatedBuilder(animation: _opening, builder: (context, _) => _tile()),
      );

  Widget _tile() {
    final earned = widget.progress >= widget.goal, locked = widget.isNew, t = _opening.value;
    // Le dessin passe de la silhouette noire aux couleurs pendant que le cadenas s'ouvre.
    final reveal = locked ? 0.0 : Curves.easeIn.transform(((t - 0.35) / 0.65).clamp(0.0, 1.0));
    var picture = widget.picture;
    if (reveal < 1) {
      picture = ColorFiltered(colorFilter: ColorFilter.mode(Sea.ink.withValues(alpha: 1 - reveal), BlendMode.srcATop), child: picture);
    }
    final card = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // Fond doré : gagné, à ouvrir.
            colors: locked ? const [Color(0xFFFFF1C2), Color(0xFFFFD873)] : const [Color(0xFFDDF1FB), Color(0xFFA8DDEA)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: widget.worn || locked ? Sea.rare : Sea.border, width: widget.worn || locked ? 4 : 2),
      ),
      child: Row(children: [
        SizedBox(
          width: widget.pictureWidth,
          height: 88,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            Positioned.fill(child: Opacity(opacity: earned ? 1 : 0.45, child: picture)),
            if (!earned)
              const Icon(Icons.lock_rounded, color: Sea.title, size: 30)
            else if (locked)
              _padlock(Icons.lock_rounded, 46)
            else if (t < 1)
              // Le cadenas saute, s'ouvre puis s'efface.
              Opacity(
                opacity: (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0),
                child: Transform.scale(scale: 1 + 0.6 * sin(pi * min(1.0, t / 0.6)), child: _padlock(Icons.lock_open_rounded, 46)),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 3),
            if (earned && !locked && _showHow)
              Text(widget.how, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w600, fontSize: 13.5))
            else if (earned)
              Text(
                  locked
                      ? tr('Gagné ! Touche pour ouvrir', 'Unlocked! Tap to open')
                      : widget.worn
                          ? tr('En mer', 'At sea')
                          : tr('Touche pour l\'équiper', 'Tap to equip'),
                  style: TextStyle(color: locked ? Sea.ink : widget.worn ? Sea.rareShadow : Sea.title, fontWeight: FontWeight.w800, fontSize: 14))
            else ...[
              Text(widget.how, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w600, fontSize: 13.5)),
              const SizedBox(height: 7),
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: LinearProgressIndicator(
                        value: widget.progress / widget.goal, minHeight: 9, color: Sea.coral, backgroundColor: const Color(0x88FFFFFF)),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${shortNumber(widget.progress)} / ${shortNumber(widget.goal)}',
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
              ]),
            ],
          ]),
        ),
        if (earned && !locked)
          SizedBox(
            width: 34,
            height: 88,
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              // Le « i » a sa propre zone : le toucher n'équipe pas le skin.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Feel.play(Sfx.clic);
                  setState(() => _showHow = !_showHow);
                },
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 10),
                  child: Icon(_showHow ? Icons.info_rounded : Icons.info_outline_rounded, color: Sea.title, size: 26),
                ),
              ),
              if (widget.worn) const Icon(Icons.check_circle_rounded, color: Sea.rare, size: 30),
            ]),
          ),
      ]),
    );
    if (!locked) return card;
    // La pastille est posée sur le coin de la case : elle ne prend rien au nom.
    return Stack(children: [
      card,
      Positioned(
        top: 8,
        right: 8,
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(color: Sea.coral, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
        ),
      ),
    ]);
  }

  Widget _padlock(IconData icon, double size) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.rare, width: 3)),
        child: Icon(icon, color: Sea.rareShadow, size: size * 0.6),
      );
}
