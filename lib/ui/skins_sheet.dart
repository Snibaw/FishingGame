import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/boat_painter.dart' show BoatArt, boatSailor;
import '../game/feel.dart';
import '../game/hook_painter.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../state/player.dart';
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// Un habillage n'est proposé que si son dessin existe.
bool _drawn(BoatSkin s) => s == BoatSkin.classique || (Sprites.boats['skin_${s.name}'] != null && Sprites.boatMarks[s.name] != null);

bool _charDrawn(CharSkin s) => s == CharSkin.marin || Sprites.persos[s.name] != null;

bool _hookDrawn(HookSkin s) => s == HookSkin.classique || Sprites.hooks[s.name] != null;

/// Nombre d'habillages gagnés et proposés (bateaux, personnages, hameçons et traînées), sans compter ceux de départ.
(int, int) skinCount(Player p) {
  final boats = BoatSkin.values.skip(1).where(_drawn), hooks = HookSkin.values.skip(1).where(_hookDrawn), trails = TrailSkin.values.skip(1);
  final sailors = CharSkin.values.skip(2).where(_charDrawn);
  return (
    sailors.where(p.charUnlocked).length +
    boats.where(p.skinUnlocked).length + hooks.where(p.hookUnlocked).length + trails.where(p.trailUnlocked).length,
    sailors.length + boats.length + hooks.length + trails.length,
  );
}

/// Tous les skins au même endroit, bateau ([tab] 0), personnage (1), hameçon (2) et traînée (3) : ceux qu'on a gagnés, et comment gagner les autres.
Future<void> showSkinsSheet(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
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
            Tabs(labels: [tr('Bateau', 'Boat'), tr('Marin', 'Sailor'), tr('Hameçon', 'Hook'), tr('Traînée', 'Trail')], selected: tab, onTap: (i) => setTab(() => tab = i)),
            const SizedBox(height: 12),
            if (tab == 0)
              for (final s in BoatSkin.values)
                if (_drawn(s))
                  _SkinTile(
                    picture: BoatArt(s.name, char: player.charSkin.name),
                    label: s.label,
                    how: s.how,
                    progress: player.skinProgress(s),
                    goal: s.goal,
                    worn: player.boatSkin == s,
                    onWear: () => player.wearSkin(s),
                  ),
            if (tab == 1)
              for (final s in CharSkin.values)
                if (_charDrawn(s))
                  _SkinTile(
                    picture: _SailorPicture(s == CharSkin.marin ? boatSailor(player.boatSkin.name, s.name) : s.name),
                    label: s.label,
                    how: s.how,
                    progress: player.charProgress(s),
                    goal: player.charGoal(s),
                    worn: player.charSkin == s,
                    onWear: () => player.wearChar(s),
                  ),
            if (tab == 2)
              for (final s in HookSkin.values)
                if (_hookDrawn(s))
                  _SkinTile(
                    picture: CustomPaint(painter: HookPicture(s.name)),
                    pictureWidth: 84,
                    label: s.label,
                    how: s.how,
                    progress: player.hookProgress(s),
                    goal: player.hookGoal(s),
                    worn: player.hookSkin == s,
                    onWear: () => player.wearHook(s),
                  ),
            if (tab == 3)
              for (final s in TrailSkin.values)
                _SkinTile(
                  picture: CustomPaint(painter: TrailPicture(s.name, player.hookSkin.name)),
                  pictureWidth: 84,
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

/// Le marin avec sa canne.
class _SailorPicture extends StatelessWidget {
  const _SailorPicture(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => RawImage(image: Sprites.persos[name]?.image, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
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
    } else {
      HookTrail.preview(canvas, skin, p);
    }
    drawHook(canvas, p, skin: hook);
  }

  @override
  bool shouldRepaint(TrailPicture old) => old.skin != skin || old.hook != hook;
}

class _SkinTile extends StatelessWidget {
  const _SkinTile(
      {required this.picture,
      this.pictureWidth = 132,
      required this.label,
      required this.how,
      required this.progress,
      required this.goal,
      required this.worn,
      required this.onWear});
  final Widget picture;
  final double pictureWidth;
  final String label, how;
  final int progress, goal;
  final bool worn;
  final VoidCallback onWear;

  @override
  Widget build(BuildContext context) {
    final open = progress >= goal;
    return GestureDetector(
      onTap: open && !worn
          ? () {
              Feel.play(Sfx.carte);
              onWear();
            }
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFDDF1FB), Color(0xFFA8DDEA)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: worn ? Sea.rare : Sea.border, width: worn ? 4 : 2),
        ),
        child: Row(children: [
          Opacity(
            opacity: open ? 1 : 0.45,
            child: SizedBox(width: pictureWidth, height: 88, child: picture),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 3),
              if (open)
                Text(worn ? tr('En mer', 'At sea') : tr('Touche pour l\'équiper', 'Tap to equip'),
                    style: TextStyle(color: worn ? Sea.rareShadow : Sea.title, fontWeight: FontWeight.w800, fontSize: 14))
              else ...[
                Text(how, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 7),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                          value: progress / goal, minHeight: 9, color: Sea.coral, backgroundColor: const Color(0x88FFFFFF)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${shortNumber(progress)} / ${shortNumber(goal)}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                ]),
              ],
            ]),
          ),
          if (worn) const Icon(Icons.check_circle_rounded, color: Sea.rare, size: 30),
        ]),
      ),
    );
  }
}
