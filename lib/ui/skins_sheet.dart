import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../game/sprites.dart';
import '../state/player.dart';
import 'theme.dart';

/// Un habillage n'est proposé que si son dessin existe.
bool _drawn(BoatSkin s) => s == BoatSkin.classique || (Sprites.boats['skin_${s.name}'] != null && Sprites.skinMarks[s.name] != null);

/// Nombre d'habillages gagnés et proposés, sans compter le bateau de départ.
(int, int) skinCount(Player p) {
  final all = BoatSkin.values.skip(1).where(_drawn);
  return (all.where(p.skinUnlocked).length, all.length);
}

/// Choisir l'habillage du bateau : ceux qu'on a gagnés, et comment gagner les autres.
Future<void> showSkinsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), children: [
          Text(tr('Ton bateau', 'Your boat'), style: Sea.titleStyle, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          for (final s in BoatSkin.values)
            if (_drawn(s)) _SkinTile(player: player, skin: s),
        ]),
      ),
    ),
  );
}

class _SkinTile extends StatelessWidget {
  const _SkinTile({required this.player, required this.skin});
  final Player player;
  final BoatSkin skin;

  @override
  Widget build(BuildContext context) {
    final open = player.skinUnlocked(skin);
    final worn = player.boatSkin == skin;
    final img = skin == BoatSkin.classique ? Sprites.boat : Sprites.boats['skin_${skin.name}'];
    return GestureDetector(
      onTap: open && !worn
          ? () {
              Feel.play(Sfx.carte);
              player.wearSkin(skin);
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
            child: SizedBox(width: 132, height: 88, child: RawImage(image: img, fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(skin.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 3),
              if (open)
                Text(worn ? tr('En mer', 'At sea') : tr('Touche pour le prendre', 'Tap to take it'),
                    style: TextStyle(color: worn ? Sea.rareShadow : Sea.title, fontWeight: FontWeight.w800, fontSize: 14))
              else ...[
                Text(skin.how, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 7),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(5),
                      child: LinearProgressIndicator(
                          value: player.skinProgress(skin) / skin.goal, minHeight: 9, color: Sea.coral, backgroundColor: const Color(0x88FFFFFF)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${player.skinProgress(skin)} / ${skin.goal}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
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
