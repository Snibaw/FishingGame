import 'package:material_ui/material_ui.dart';

import '../data/town.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/player.dart';
import 'theme.dart';

/// La fiche des ressources : à quoi sert chacune et où la trouver. S'ouvre en touchant une monnaie de l'accueil.
Future<void> showResourceSheet(BuildContext context, Player player, String first) {
  Feel.play(Sfx.clic);
  var selected = first;
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) {
          final list = _resources(player);
          final r = list.firstWhere((r) => r.icon == selected, orElse: () => list.first);
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 30), child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                for (final x in list)
                  GestureDetector(
                    onTap: () {
                      Feel.select();
                      set(() => selected = x.icon);
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: x.icon == r.icon ? const Color(0xFFFFEBC4) : Sea.rowA,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: x.icon == r.icon ? Sea.rare : Sea.border, width: 2.5),
                      ),
                      child: GameIcon(x.icon, size: 30),
                    ),
                  ),
              ])),
              const SizedBox(height: 12),
              Text(r.name, style: Sea.titleStyle, textAlign: TextAlign.center),
              Text(tr('Tu en as ${shortNumber(r.amount)}', 'You have ${shortNumber(r.amount)}'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 12),
              for (final (i, (title, text)) in [(tr('À quoi ça sert', 'What it\'s for'), r.use), (tr('Où en trouver', 'Where to find it'), r.from)].indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: Sea.row(i),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 15)),
                    const SizedBox(height: 4),
                    Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.3)),
                  ]),
                ),
            ]),
          );
        },
      ),
    ),
  );
}

typedef _Resource = ({String icon, String name, int amount, String use, String from});

/// Les trois monnaies, puis ce que le joueur a déjà rencontré.
List<_Resource> _resources(Player p) => [
      (
        icon: 'coin',
        name: tr('Or', 'Gold'),
        amount: p.gold,
        use: tr('La canne, les bateaux, les bâtiments du port. Il repart à zéro à chaque ascension.', 'Rod, boats and port buildings. It goes back to zero at each ascension.'),
        from: tr('Vendre tes poissons, les coffres, les bateaux et le port.', 'Selling your fish, chests, boats and the port.'),
      ),
      (
        icon: 'scale',
        name: tr('Écailles', 'Scales'),
        amount: p.scales,
        use: tr('Les paquets de cartes et les appâts à l\'échoppe, des améliorations. Gardées à l\'ascension.', 'Card packs and bait at the shop, some upgrades. Kept at ascension.'),
        from: tr('Pêcher à la main, les coffres, les quêtes, les casiers du port.', 'Fishing by hand, chests, quests, the port\'s crab pots.'),
      ),
      (
        icon: 'pearl',
        name: tr('Perles', 'Pearls'),
        amount: p.pearls,
        use: tr('Améliorer les cartes, et les gros paliers des bateaux et du port. Gardées à l\'ascension.', 'Upgrading cards, and the big steps of boats and the port. Kept at ascension.'),
        from: tr('L\'ascension surtout, puis les étoiles de boss, la route des récompenses et le parc à huîtres.', 'Mostly ascension, then boss stars, the reward road and the oyster beds.'),
      ),
      if (p.maxBlackNacreHeld > 0)
        (
          icon: 'black_nacre',
          name: tr('Nacre noire', 'Black nacre'),
          amount: p.blackNacre,
          use: tr('Le bathyscaphe, les monuments et les plus hauts niveaux.', 'The bathyscaphe, monuments and the highest levels.'),
          from: tr('Sous 2000 m : les boss, les légendaires, et la cale abyssale du port.', 'Below 2000 m: bosses, legendary fish, and the port\'s abyssal dock.'),
        ),
      if (p.town.has(Place.atelier) || p.town.shards > 0)
        (
          icon: 'card',
          name: tr('Fragments de carte', 'Card shards'),
          amount: p.town.shards,
          use: tr('$shardsPerCopy fragments font le doublon de ton choix, à l\'atelier.', '$shardsPerCopy shards make the duplicate of your choice, at the workshop.'),
          from: tr('L\'atelier de cartes du port.', 'The port\'s card workshop.'),
        ),
      if (p.ascensions >= 3)
        (
          icon: 'constellation',
          name: tr('Étoiles', 'Stars'),
          amount: p.ascStarsFree,
          use: tr('Allumer des constellations au port, pour des bonus permanents.', 'Lighting constellations at the port, for permanent bonuses.'),
          from: tr('Tes ascensions.', 'Your ascensions.'),
        ),
    ];
