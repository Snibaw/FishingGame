import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../game/hook_painter.dart';
import '../game/sprites.dart';
import '../state/player.dart';
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// Un habillage n'est proposé que si son dessin existe.
bool _drawn(BoatSkin s) => s == BoatSkin.classique || (Sprites.boats['skin_${s.name}'] != null && Sprites.skinMarks[s.name] != null);

bool _hookDrawn(HookSkin s) => s == HookSkin.classique || Sprites.hooks[s.name] != null;

/// Nombre d'habillages gagnés et proposés (bateaux et hameçons), sans compter ceux de départ.
(int, int) skinCount(Player p) {
  final boats = BoatSkin.values.skip(1).where(_drawn), hooks = HookSkin.values.skip(1).where(_hookDrawn);
  return (boats.where(p.skinUnlocked).length + hooks.where(p.hookUnlocked).length, boats.length + hooks.length);
}

/// Choisir l'habillage du bateau ([tab] 0) ou de l'hameçon (1) : ceux qu'on a gagnés, et comment gagner les autres.
Future<void> showSkinsSheet(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setTab) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), children: [
            Text(tab == 0 ? tr('Ton bateau', 'Your boat') : tr('Ton hameçon', 'Your hook'), style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Tabs(labels: [tr('Bateau', 'Boat'), tr('Hameçon', 'Hook')], selected: tab, onTap: (i) => setTab(() => tab = i)),
            const SizedBox(height: 12),
            if (tab == 0)
              for (final s in BoatSkin.values)
                if (_drawn(s))
                  _SkinTile(
                    picture: RawImage(
                        image: s == BoatSkin.classique ? Sprites.boat : Sprites.boats['skin_${s.name}'], fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                    label: s.label,
                    how: s.how,
                    progress: player.skinProgress(s),
                    goal: s.goal,
                    worn: player.boatSkin == s,
                    onWear: () => player.wearSkin(s),
                  ),
            if (tab == 1)
              for (final s in HookSkin.values)
                if (_hookDrawn(s))
                  _SkinTile(
                    picture: CustomPaint(painter: _HookPicture(s.name)),
                    pictureWidth: 84,
                    label: s.label,
                    how: s.how,
                    progress: player.hookProgress(s),
                    goal: player.hookGoal(s),
                    worn: player.hookSkin == s,
                    onWear: () => player.wearHook(s),
                  ),
          ]),
        ),
      ),
    ),
  );
}

/// L'hameçon tel qu'en plongée, en deux fois plus grand.
class _HookPicture extends CustomPainter {
  const _HookPicture(this.skin);
  final String skin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(1.8);
    drawHook(canvas, const Offset(0, 8), skin: skin);
  }

  @override
  bool shouldRepaint(_HookPicture old) => old.skin != skin;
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
                Text(worn ? tr('En mer', 'At sea') : tr('Touche pour le prendre', 'Tap to take it'),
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
