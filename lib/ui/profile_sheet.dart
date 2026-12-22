import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/endgame.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../game/hook_painter.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../state/profile.dart';
import 'crew_sheet.dart' show CharacterPicture;
import 'sheets.dart' show FishIcon;
import 'skins_sheet.dart';
import 'theme.dart';
import 'visit.dart';

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);

String _cm(num cm) => cm >= 100 ? '${(cm / 100).toStringAsFixed(1).dec} m' : '${cm.round()} cm';

/// Le profil d'un autre joueur.
Future<void> showProfile(BuildContext context, String name) {
  Feel.play(Sfx.clic);
  final load = Online.instance.page(name);
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (ctx, scroll) => FutureBuilder<PlayerPage>(
        future: load,
        builder: (ctx, snap) {
          if (snap.data case final page?) return _Page(page: page, scroll: scroll);
          return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 60, 20, 20), children: [
            if (snap.hasError) ...[
              Text(name, style: Sea.titleStyle, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              Text(snap.error is OnlineError ? '${snap.error}' : tr('Ce profil ne s\'ouvre pas.', 'This profile won\'t open.'), textAlign: TextAlign.center, style: _soft),
            ] else
              const Center(child: CircularProgressIndicator(color: Sea.teal)),
          ]);
        },
      ),
    ),
  );
}

/// Mon profil, tel que les autres le voient, avec de quoi le changer.
Future<void> showMyProfile(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  final crew = Crew.instance;
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (_, scroll) => ListenableBuilder(
        listenable: Listenable.merge([player, crew]),
        builder: (_, _) => _Page(
          page: PlayerPage(Online.instance.playerName ?? tr('Toi', 'You'), Profile.preview(player), crew: crew.name, crewLevel: crew.level, crewFlag: crew.flag),
          scroll: scroll,
          mine: player,
        ),
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.page, required this.scroll, this.mine});
  final PlayerPage page;
  final ScrollController scroll;

  /// Le joueur lui-même : il peut changer ce qu'il montre.
  final Player? mine;

  @override
  Widget build(BuildContext context) {
    final p = page.profile, me = mine, s = p.stats;
    final boat = p.boat == BoatSkin.classique ? Sprites.boat : Sprites.boats['skin_${p.boat.name}'];
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
      // Le personnage et son bateau, sur l'eau.
      Container(
        height: 176,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Sea.border, width: 3),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, 0.79, 0.79, 1], colors: [Color(0xFFBFEAF4), Color(0xFF8FD8EC), Color(0xFF2A9BBE), Color(0xFF15789C)]),
        ),
        child: Stack(children: [
          Positioned(right: 8, bottom: 22, width: 196, height: 126, child: RawImage(image: boat ?? Sprites.boat, fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
          Positioned(left: 8, bottom: 0, child: CharacterPicture(p.character, size: 148)),
          Positioned(right: 12, top: 8, child: CustomPaint(size: const Size(26, 44), painter: _Hook(p.hook.name))),
        ]),
      ),
      const SizedBox(height: 10),
      FittedBox(fit: BoxFit.scaleDown, child: Text(page.name, style: Sea.titleStyle.copyWith(fontSize: 30))),
      Text(p.title.label, textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
      Text(
          p.ascensions == 0
              ? tr('Niveau ${p.level}', 'Level ${p.level}')
              : tr('Niveau ${p.level}, ${p.ascensions} ascension${p.ascensions > 1 ? 's' : ''}', 'Level ${p.level}, ${p.ascensions} ascension${p.ascensions > 1 ? 's' : ''}'),
          textAlign: TextAlign.center,
          style: _soft),
      if (page.crew case final crew?) ...[
        const SizedBox(height: 8),
        Center(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (page.crewFlag != null) FlagPicture(cleanFlag(page.crewFlag), width: 42) else const GameIcon('crew', size: 34),
            const SizedBox(width: 8),
            Flexible(child: Text(tr('$crew, niveau ${page.crewLevel}', '$crew, level ${page.crewLevel}'), style: _strong)),
          ]),
        ),
      ],
      if (me != null) ...[
        const SizedBox(height: 12),
        for (final row in [
          [
            (tr('Personnage', 'Character'), () => _pickCharacter(context, me)),
            (tr('Titre', 'Title'), () => pickTitle(context, me)),
          ],
          [
            (tr('Poisson préféré', 'Favorite fish'), me.town.favourite == null ? null : () => pickFish(context, me)),
            ('Skins', () => showSkinsSheet(context, me)),
          ],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (final (i, (label, tap)) in row.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: RopeButton(label: label, height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: tap)),
              ],
            ]),
          ),
      ],
      const SizedBox(height: 10),
      if (p.fish case final f?)
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: Sea.row(0, rare: true),
          child: Row(children: [
            FishIcon(species: f, size: 92),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(me != null ? tr('Mon poisson préféré', 'My favorite fish') : tr('Son poisson préféré', 'Favorite fish'), style: _soft),
                Text(f.name, style: _strong.copyWith(fontSize: 18)),
                Text(_cm(p.fishCm), style: _soft),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
            child: RopeButton(
                label: tr('Bestiaire (${p.bestiary.length})', 'Bestiary (${p.bestiary.length})'), icon: 'book', height: 50, fontSize: 16, onTap: p.bestiary.isEmpty ? null : () => _showBestiary(context, page))),
        if (me == null && page.port) ...[
          const SizedBox(width: 8),
          Expanded(child: RopeButton(label: tr('Son port', 'Their port'), icon: 'port', height: 50, fontSize: 16, onTap: () => showVisit(context, page.name))),
        ],
      ]),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (_, box) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (i, (icon, label, value)) in [
            for (final (w, world) in Player.worldNames.indexed)
              if (s['m$w']! > 0) ('rank_depth', world, '${s['m$w']} m'),
            ('rank_boss', tr('Boss vaincus', 'Bosses beaten'), shortNumber(s['boss']!)),
            ('star', tr('Étoiles de boss', 'Boss stars'), shortNumber(s['etoiles']!)),
            ('book', tr('Poissons pêchés', 'Fish caught'), shortNumber(s['prises']!)),
            ('rank_species', tr('Variantes', 'Variants'), shortNumber(s['variantes']!)),
            ('rank_dive', tr('Meilleure plongée', 'Best dive'), shortNumber(s['plongee']!)),
            ('rank_gold', tr('Or gagné', 'Gold earned'), shortNumber(s['or']!)),
            ('rank_size', tr('Plus gros poisson', 'Biggest fish'), _cm(s['taille']!)),
            ('rank_combo', tr('Meilleur combo', 'Best combo'), '×${s['combo']}'),
            ('chest', tr('Coffres remontés', 'Chests brought up'), shortNumber(s['coffres']!)),
            ('rod', tr('Plongées', 'Dives'), shortNumber(s['plongees']!)),
          ].indexed)
            Container(
              width: (box.maxWidth - 8) / 2,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              decoration: Sea.row(i ~/ 2),
              child: Row(children: [
                GameIcon(icon, size: 32),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: _strong.copyWith(fontSize: 17))),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _soft.copyWith(fontSize: 12.5)),
                  ]),
                ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

class _Hook extends CustomPainter {
  const _Hook(this.skin);
  final String skin;

  @override
  void paint(Canvas canvas, Size size) => drawHook(canvas, Offset(size.width / 2 + 2, size.height - 10), skin: skin);

  @override
  bool shouldRepaint(_Hook old) => old.skin != skin;
}

Future<void> _pickCharacter(BuildContext context, Player p) => fishGrid(context, tr('Mon personnage', 'My character'), [
      for (final (i, id) in CrewSave.characters.indexed)
        Builder(
          builder: (c) => GestureDetector(
            onTap: p.crew.hasCharacter(id)
                ? () {
                    Feel.medium();
                    p.crew.character = id;
                    Navigator.pop(c);
                  }
                : null,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: Sea.row(i, rare: id == p.crew.character),
              child: Column(children: [
                Expanded(child: LayoutBuilder(builder: (_, b) => CharacterPicture(id, size: b.biggest.shortestSide, asleep: false))),
                const SizedBox(height: 3),
                Text(p.crew.hasCharacter(id) ? cardById(id)!.name : tr('Carte à trouver', 'Card to find'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.crew.hasCharacter(id) ? Sea.ink : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12)),
              ]),
            ),
          ),
        ),
    ]);

/// Son bestiaire : les espèces pêchées, les plus rares d'abord, avec leurs variantes.
Future<void> _showBestiary(BuildContext context, PlayerPage page) {
  final all = page.profile.bestiary.entries.toList()
    ..sort((a, b) {
      if (a.key.boss != b.key.boss) return a.key.boss ? 1 : -1;
      final d = b.key.rarity.index - a.key.rarity.index;
      return d != 0 ? d : b.value.$2 - a.value.$2;
    });
  final variants = Variant.values.length - 1;
  return fishGrid(context, tr('Bestiaire de ${page.name}', '${page.name}\'s bestiary'), [
    for (final (i, MapEntry(key: s, value: (_, cm, v))) in all.indexed)
      fishTile(i, s,
          chosen: v >= variants,
          below: Text(v == 0 ? _cm(cm) : tr('${_cm(cm)}, $v variante${v > 1 ? 's' : ''}', '${_cm(cm)}, $v variant${v > 1 ? 's' : ''}'),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 11.5))),
  ]);
}
