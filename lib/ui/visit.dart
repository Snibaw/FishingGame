import 'package:material_ui/material_ui.dart';

import '../data/species.dart';
import '../data/titles.dart';
import '../data/town.dart';
import '../data/variants.dart';
import '../game/feel.dart';
import '../game/boat_painter.dart' show BoatArt;
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../state/visit.dart';
import 'account_sheet.dart';
import 'port.dart' show BoatPicture;
import 'profile_sheet.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';
import 'town.dart';
import 'town_painter.dart';

/// Entre dans le port d'un autre joueur.
Future<void> showVisit(BuildContext context, String name) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => VisitScreen(name: name, load: Sprites.loadTown().then((_) => Online.instance.visit(name))),
    transitionsBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

class VisitScreen extends StatefulWidget {
  const VisitScreen({super.key, required this.name, required this.load});
  final String name;
  final Future<TownView> load;

  @override
  State<VisitScreen> createState() => _VisitScreenState();
}

class _VisitScreenState extends State<VisitScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _life = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF2FB9C9),
        body: GestureDetector(
          onHorizontalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 350) Navigator.maybePop(context);
          },
          child: FutureBuilder<TownView>(
            future: widget.load,
            builder: (context, snap) => Stack(children: [
              if (snap.data case final v?) ..._town(v) else Center(child: snap.hasError ? _closed(snap.error!) : const CircularProgressIndicator(color: Colors.white)),
              Positioned(left: 8, top: 10 + MediaQuery.paddingOf(context).top, child: const BackArrow()),
              if (snap.data case final v?)
                Positioned(
                  right: 12,
                  bottom: 14 + MediaQuery.paddingOf(context).bottom,
                  child: _BoostButton(name: widget.name, view: v),
                ),
            ]),
          ),
        ),
      );

  Widget _closed(Object e) => Padding(
        padding: const EdgeInsets.all(28),
        child: WoodPanel(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.name, style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Text(e is OnlineError ? e.message : tr('Ce port ne s\'ouvre pas.', 'This port won\'t open.'), textAlign: TextAlign.center, style: _soft),
          ]),
        ),
      );

  List<Widget> _town(TownView v) {
    final pad = MediaQuery.paddingOf(context);
    return [
      Positioned.fill(
        child: TownMap(
          life: _life,
          top: pad.top + 130,
          bottom: 96 + pad.bottom,
          has: (x) => x.works ? v.levels.containsKey(x) : (x == Place.quai ? v.boats.isNotEmpty : true),
          spot: (s) => _spot(v, s),
          bathyscaphe: v.ascensions >= TownSpot.bathyscaphe.ascensions,
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Container(
          padding: EdgeInsets.fromLTRB(8 + BackArrow.size + 8, pad.top + 10, 12, 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0.8, 1], colors: [Color(0xE60C5E73), Color(0x000C5E73)]),
          ),
          child: GestureDetector(onTap: () => showProfile(context, widget.name), child: _Showcase(name: widget.name, view: v)),
        ),
      ),
    ];
  }

  Widget _spot(TownView v, TownSpot s) {
    final x = s.place;
    final built = x == null || (x.works ? v.levels.containsKey(x) : (x != Place.quai || v.boats.isNotEmpty));
    final w = MediaQuery.sizeOf(context).width * islandShare;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: switch (s) {
        TownSpot.aquarium when v.aquarium.isNotEmpty => () => _showTanks(context, v),
        TownSpot.trophees when v.trophies.isNotEmpty => () => _showTrophies(context, v),
        _ => null,
      },
      child: SizedBox(
        height: w * 1.02 + 26,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: w * 1.02,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: SpotPainter(s,
                    flag: x != null && x.works ? TownFlag.of(v.total(x)) : null,
                    state: x == null && v.ascensions < s.ascensions ? SpotState.closed : (built ? SpotState.open : SpotState.toBuild),
                    trophies: s == TownSpot.trophees ? v.trophies.take(3).toList() : const []),
              ),
            ),
          ),
          if (s == TownSpot.quai && v.boats.isNotEmpty)
            Positioned(right: -4, top: w * 0.60, child: BoatPicture(type: v.boats.reduce((a, b) => a.index > b.index ? a : b), width: 86)),
          if (built && s != TownSpot.voyage)
            Positioned(
              top: w * 0.9,
              child: s == TownSpot.trophees
                  ? TownTag(text: '${v.starTotal}', star: true)
                  : TownTag(text: x != null && x.works ? tr('${x.label} niv. ${v.total(x)}', '${x.label} lv. ${v.total(x)}') : s.label),
            ),
        ]),
      ),
    );
  }
}

/// Chez un équipier : une caisse ou un lieu à avancer, une fois par jour.
class _BoostButton extends StatelessWidget {
  const _BoostButton({required this.name, required this.view});
  final String name;
  final TownView view;

  @override
  Widget build(BuildContext context) {
    final crew = Crew.instance;
    return ListenableBuilder(
      listenable: crew,
      builder: (context, _) {
        if (!crew.others.any((m) => m.name == name)) return const SizedBox.shrink();
        return RopeButton(
          label: crew.boosted ? tr('Coup de pouce donné', 'Hand lent') : tr('Coup de pouce', 'Lend a hand'),
          width: 220,
          height: 54,
          fontSize: 17,
          onTap: crew.boosted ? null : () => _choose(context, crew),
        );
      },
    );
  }

  Future<void> _choose(BuildContext context, Crew crew) async {
    Feel.play(Sfx.clic);
    final places = [for (final x in Place.values) if (x.works && x != Place.criee && view.levels.containsKey(x)) x];
    final what = await showPanel<String>(context, (d) => [
          Text(tr('Un coup de pouce pour $name', 'A hand for $name'), textAlign: TextAlign.center, style: panelTitle),
          const SizedBox(height: 8),
          Text(tr('Une fois par jour. Tu y gagnes aussi.', 'Once a day. You gain from it too.'), textAlign: TextAlign.center, style: panelText),
          const SizedBox(height: 14),
          RopeButton(label: tr('Laisser une caisse', 'Leave a crate'), width: 240, height: 54, fontSize: 18, onTap: () => Navigator.pop(d, 'caisse')),
          if (places.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(tr('ou faire avancer un lieu', 'or speed up a place'), style: panelText),
            for (final x in places) ...[
              const SizedBox(height: 8),
              RopeButton(label: x.label, width: 240, height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => Navigator.pop(d, x.name)),
            ],
          ],
          TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Annuler', 'Cancel'), style: panelText)),
        ]);
    if (what == null || !context.mounted) return;
    Map<String, num>? thanks;
    if (!await tryOnline(context, () async => thanks = await crew.boost(name, what)) || !context.mounted) return;
    Feel.play(Sfx.carteRare);
    await tell(context, tr('Merci !', 'Thank you!'), tr('Tu gagnes ${boostGains(thanks!)}.', 'You get ${boostGains(thanks!)}.'));
  }
}

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 15, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);

/// La carte d'un joueur : son titre, son bateau et son poisson préféré.
class _Showcase extends StatelessWidget {
  const _Showcase({required this.name, required this.view});
  final String name;
  final TownView view;

  @override
  Widget build(BuildContext context) {
    final v = view;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 3)),
      child: Row(children: [
        SizedBox(width: 78, height: 62, child: BoatArt(v.skin.name, char: v.sailor.name, rod: v.rod)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19))),
            Text(v.title.label, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 14)),
            Text(
                v.ascensions == 0
                    ? tr('Niveau ${v.level}', 'Level ${v.level}')
                    : tr('Niveau ${v.level}, ${v.ascensions} ascension${v.ascensions > 1 ? 's' : ''}', 'Level ${v.level}, ${v.ascensions} ascension${v.ascensions > 1 ? 's' : ''}'),
                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
        if (v.fish case final f?)
          Column(mainAxisSize: MainAxisSize.min, children: [
            FishIcon(species: f, size: 74),
            Text(_size(v.fishCm), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
          ]),
      ]),
    );
  }
}

String _size(double cm) => cm >= 100 ? '${(cm / 100).toStringAsFixed(1).dec} m' : '${cm.round()} cm';

/// Une grille de poissons (ou de personnages) dans un grand menu.
Future<void> fishGrid(BuildContext context, String title, List<Widget> tiles) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (_, scroll) => CustomScrollView(controller: scroll, slivers: [
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 12), child: SheetTitle(title))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          sliver: SliverGrid.builder(
            itemCount: tiles.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: 0.86),
            itemBuilder: (_, i) => tiles[i],
          ),
        ),
      ]),
    ),
  );
}

Widget fishTile(int i, Species s, {Variant variant = Variant.normal, Mutation mutation = Mutation.aucune, Widget? below, bool chosen = false}) => Container(
      padding: const EdgeInsets.all(6),
      decoration: Sea.row(i, rare: chosen),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Expanded(child: FittedBox(child: FishIcon(species: s, size: 88, variant: variant, mutation: mutation))),
        Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 12, height: 1.1)),
        ?below,
      ]),
    );

Future<void> _showTanks(BuildContext context, TownView v) =>
    fishGrid(context, Place.aquarium.label, [for (final (i, (s, x, m)) in v.aquarium.indexed) fishTile(i, s, variant: x, mutation: m)]);

Future<void> _showTrophies(BuildContext context, TownView v) => fishGrid(context, tr('Boss vaincus', 'Bosses beaten'), [
      for (final (i, id) in v.trophies.indexed)
        fishTile(
          i,
          speciesById(id),
          below: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var k = 0; k < 3; k++) Icon(Icons.star_rounded, size: 18, color: k < starCount(v.stars[id]!) ? Sea.rare : const Color(0x33003250)),
          ]),
        ),
    ]);

/// L'île des visites : ta vitrine, et les ports où aller.
Future<void> showTravel(BuildContext context, Player p) {
  final o = Online.instance;
  o.openBoards('ascension');
  return showWoodSheet(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (_) => TallSheet(
      builder: (_, scroll) => ListenableBuilder(
        listenable: Listenable.merge([p, o]),
        builder: (context, _) {
          // Tous les joueurs des classements, du plus grand nombre d'ascensions au plus petit.
          final names = <String>{
            for (final b in ['ascension', ...o.boardRows.keys])
              for (final r in o.boardRows[b] ?? const [])
                if (!r.me) r.name,
          };
          return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(14, 10, 14, 24), children: [
            Text(tr('Les visites', 'Visits'), style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            GestureDetector(onTap: () => showMyProfile(context, p), child: _Showcase(name: o.playerName ?? tr('Toi', 'You'), view: TownView.preview(p))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: RopeButton(label: tr('Mon poisson', 'My fish'), height: 48, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: p.town.favourite == null ? null : () => pickFish(context, p)),
              ),
              const SizedBox(width: 10),
              Expanded(child: RopeButton(label: tr('Mon titre', 'My title'), height: 48, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => pickTitle(context, p))),
            ]),
            const SizedBox(height: 16),
            if (!o.signedIn) ...[
              Text(tr('Crée ton compte pour que les autres puissent visiter ton port.', 'Create your account so others can visit your port.'), textAlign: TextAlign.center, style: _soft),
              const SizedBox(height: 10),
              RopeButton(label: tr('Mon compte', 'My account'), height: 50, fontSize: 17, onTap: () => showAccountSheet(context, p)),
            ] else
              Row(children: [
                Expanded(child: Text(tr('Port ouvert aux visites', 'Port open to visitors'), style: _strong)),
                Switch(
                  value: !p.town.closed,
                  activeTrackColor: Sea.teal,
                  onChanged: (v) {
                    Feel.play(Sfx.clic);
                    p.town.show(closed: !v);
                  },
                ),
              ]),
            const SizedBox(height: 14),
            if (Crew.instance.joined && Crew.instance.others.isNotEmpty) ...[
              Text(tr('Mon équipage (Coup de pouce)', 'My crew (Boost)'), style: _strong.copyWith(color: Sea.tealShadow)),
              const SizedBox(height: 6),
              for (final (i, m) in Crew.instance.others.indexed)
                GestureDetector(
                  onTap: () => showVisit(context, m.name),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                    decoration: Sea.row(i, rare: true),
                    child: Row(children: [
                      Expanded(child: Text(m.name, style: _strong)),
                      const Icon(Icons.chevron_right_rounded, color: Sea.title, size: 28),
                    ]),
                  ),
                ),
              const SizedBox(height: 10),
              Text(tr('Autres ports', 'Other ports'), style: _strong.copyWith(color: Sea.inkSoft)),
              const SizedBox(height: 6),
            ],
            if (names.isEmpty)
              Text(o.boardLoading('ascension') ? tr('Recherche des ports…', 'Looking for ports…') : tr('Aucun port à visiter pour l\'instant.', 'No port to visit for now.'), textAlign: TextAlign.center, style: _soft),
            for (final (i, n) in names.indexed)
              GestureDetector(
                onTap: () => showVisit(context, n),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                  decoration: Sea.row(i),
                  child: Row(children: [
                    Expanded(child: Text(n, style: _strong)),
                    const Icon(Icons.chevron_right_rounded, color: Sea.title, size: 28),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ),
  );
}

Future<void> pickFish(BuildContext context, Player p) {
  final all = [for (final s in [...allSpecies, skeletonBoss]) if ((p.bestiary[s.id]?.count ?? 0) > 0) s]..sort((a, b) => p.bestiary[b.id]!.bestSize.compareTo(p.bestiary[a.id]!.bestSize));
  return fishGrid(context, tr('Mon poisson', 'My fish'), [
    for (final (i, s) in all.indexed)
      Builder(
        builder: (c) => GestureDetector(
          onTap: () {
            Feel.medium();
            p.town.show(fish: s);
            Navigator.pop(c);
          },
          child: fishTile(i, s, chosen: s == p.town.favourite, below: Text(_size(p.bestiary[s.id]!.bestSize), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12))),
        ),
      ),
  ]);
}

Future<void> pickTitle(BuildContext context, Player p) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (c, scroll) => ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(14, 10, 14, 24), children: [
        Text(tr('Mon titre', 'My title'), style: Sea.titleStyle, textAlign: TextAlign.center),
        const SizedBox(height: 10),
        for (final (i, t) in TownTitle.values.indexed)
          GestureDetector(
            onTap: t.earned(p)
                ? () {
                    Feel.medium();
                    p.town.show(title: t);
                    Navigator.pop(c);
                  }
                : null,
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              decoration: Sea.row(i, rare: t == p.town.shownTitle),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.label, style: _strong.copyWith(color: t.earned(p) ? Sea.ink : Sea.inkSoft)),
                    Text(t.how, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                  ]),
                ),
                Icon(t == p.town.shownTitle ? Icons.check_circle_rounded : (t.earned(p) ? Icons.radio_button_unchecked_rounded : Icons.lock_rounded), color: t.earned(p) ? Sea.teal : Sea.inkSoft, size: 24),
              ]),
            ),
          ),
      ]),
    ),
  );
}
