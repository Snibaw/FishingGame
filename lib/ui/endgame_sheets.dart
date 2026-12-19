import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../data/species.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';

String _fmt(num n) {
  if (n >= 1e9) return '${(n / 1e9).toStringAsFixed(1).replaceAll('.', ',')}Md';
  if (n >= 1e6) return '${(n / 1e6).toStringAsFixed(1).replaceAll('.', ',')}M';
  if (n >= 1e3) return '${(n / 1e3).toStringAsFixed(1).replaceAll('.', ',')}k';
  return n.round().toString();
}

/// Fenêtre « Atelier » : Aquarium, Constellations, Marchand/Monuments, Mascottes & Défis Maudits/Apex.
Future<void> showAtelierSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  var tab = 0;
  final rng = Random();
  String? boxMsg;
  return showWoodSheet(
    context: context,
    backgroundColor: Sea.cream,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, setTab) => ListenableBuilder(
          listenable: player,
          builder: (ctx, _) => SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Text('Atelier', style: Sea.titleStyle, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final (i, label) in [
                        (0, 'Aquarium'),
                        (1, 'Constellations'),
                        (2, 'Marchand'),
                        (3, 'Défis & Mascottes'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                            selected: tab == i,
                            selectedColor: Sea.teal,
                            labelStyle: TextStyle(color: tab == i ? Colors.white : Sea.ink),
                            onSelected: (_) {
                              Feel.play(Sfx.clic);
                              setTab(() => tab = i);
                            },
                          ),
                        ),
                    ]),
                  ),
                ]),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  children: [
                    if (tab == 0) ..._aquariumTab(ctx, player),
                    if (tab == 1) ..._constellationsTab(player),
                    if (tab == 2) ..._merchantTab(player, rng, boxMsg, (m) => setTab(() => boxMsg = m)),
                    if (tab == 3) ..._challengesMascotsTab(player),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    ),
  );
}

List<Widget> _aquariumTab(BuildContext ctx, Player player) {
  final bonusGold = ((player.aquariumGoldMult - 1) * 100).round();
  final bonusVar = ((player.aquariumVariantMult - 1) * 100).round();
  return [
    Card(
      color: const Color(0xFFE6F7FA),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          'Bonus actifs : +$bonusGold % d\'or · +$bonusVar % de variantes\n(Conservés après ascension !)',
          style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800),
          textAlign: TextAlign.center,
        ),
      ),
    ),
    const SizedBox(height: 8),
    for (var i = 0; i < 6; i++)
      Builder(builder: (_) {
        final lv = player.aquariumLevels[i];
        final fishId = player.aquariumFish[i];
        final sp = fishId == null ? null : speciesById(fishId);
        return Card(
          color: const Color(0xFFF0FBFB),
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              SizedBox(
                width: 52,
                height: 44,
                child: sp != null
                    ? FishIcon(species: sp, size: 42)
                    : Icon(lv > 0 ? Icons.water_rounded : Icons.lock_rounded, color: Sea.inkSoft, size: 30),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(lv == 0 ? 'Bassin ${i + 1} (verrouillé)' : 'Bassin ${i + 1} · niv. $lv/5',
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
                  Text(
                    lv == 0
                        ? 'Expose un poisson pour un bonus permanent.'
                        : (sp == null ? 'Aucun poisson exposé' : sp.name),
                    style: const TextStyle(color: Sea.inkSoft, fontSize: 13),
                  ),
                ]),
              ),
              if (lv == 0)
                FilledButton(
                  onPressed: player.gold >= aquariumUnlockCosts[i]
                      ? () {
                          Feel.play(Sfx.pieces);
                          player.unlockTank(i);
                        }
                      : null,
                  child: Text(_fmt(aquariumUnlockCosts[i])),
                )
              else ...[
                IconButton(
                  icon: const Icon(Icons.swap_horiz_rounded, color: Sea.teal),
                  onPressed: () => _pickAquariumFish(ctx, player, i),
                ),
                if (lv < 5)
                  FilledButton(
                    onPressed: player.gold >= aquariumUpgradeCost(i, lv)
                        ? () {
                            Feel.play(Sfx.pieces);
                            player.upgradeTank(i);
                          }
                        : null,
                    child: Text(_fmt(aquariumUpgradeCost(i, lv))),
                  ),
              ],
            ]),
          ),
        );
      }),
  ];
}

Future<void> _pickAquariumFish(BuildContext ctx, Player player, int tankIdx) async {
  final owned = player.bestiary.keys.map(speciesById).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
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

List<Widget> _constellationsTab(Player player) => [
      Card(
        color: const Color(0xFFEDE7F6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: Text(
                'Étoiles d\'Ascension : ${player.ascStarsFree} libres / ${player.ascStarsTotal}',
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900),
              ),
            ),
            TextButton(
              onPressed: player.ascTree.isNotEmpty
                  ? () {
                      Feel.play(Sfx.clic);
                      player.resetAscTree();
                    }
                  : null,
              child: const Text('Réinitialiser'),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      for (final n in AscNode.values)
        Builder(builder: (_) {
          final lv = player.ascLevel(n);
          final maxed = lv >= n.maxLevel;
          return Card(
            color: const Color(0xFFF0FBFB),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text('${n.label}  ($lv/${n.maxLevel})', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
              subtitle: Text(n.description, style: const TextStyle(color: Sea.inkSoft)),
              trailing: FilledButton(
                onPressed: !maxed && player.ascStarsFree >= n.cost
                    ? () {
                        Feel.play(Sfx.coffre);
                        player.buyAscNode(n);
                      }
                    : null,
                child: Text(maxed ? 'Max' : '${n.cost} ★'),
              ),
            ),
          );
        }),
    ];

List<Widget> _merchantTab(Player player, Random rng, String? boxMsg, void Function(String) onBox) {
  final contracts = player.todayContracts();
  return [
    const Text('Caisse mystère (puits d\'or)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
    const SizedBox(height: 4),
    Card(
      color: const Color(0xFFFFF8E1),
      child: ListTile(
        leading: const Icon(Icons.inventory_2_rounded, color: Sea.coral, size: 32),
        title: const Text('Caisse mystère', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
        subtitle: Text(boxMsg ?? 'Écailles, perles ou tirage de carte. Prix doublé à chaque achat du cycle.',
            style: const TextStyle(color: Sea.inkSoft)),
        trailing: FilledButton(
          onPressed: player.gold >= player.mysteryBoxCost
              ? () {
                  final res = player.buyMysteryBox(rng);
                  if (res != null) {
                    Feel.play(Sfx.coffre);
                    onBox(res);
                  }
                }
              : null,
          child: Text(_fmt(player.mysteryBoxCost)),
        ),
      ),
    ),
    const SizedBox(height: 10),
    const Text('Monuments du Port (permanents)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
    const SizedBox(height: 4),
    for (final m in Monument.values)
      Card(
        color: const Color(0xFFF0FBFB),
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(player.monuments.contains(m) ? Icons.check_circle_rounded : Icons.account_balance_rounded,
              color: player.monuments.contains(m) ? Sea.teal : Sea.inkSoft),
          title: Text(m.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
          subtitle: Text(m.description, style: const TextStyle(color: Sea.inkSoft)),
          trailing: player.monuments.contains(m)
              ? const Text('Construit', style: TextStyle(color: Sea.teal, fontWeight: FontWeight.w900))
              : FilledButton(
                  onPressed: player.gold >= m.cost
                      ? () {
                          Feel.play(Sfx.legendaire);
                          player.buyMonument(m);
                        }
                      : null,
                  child: Text(_fmt(m.cost)),
                ),
        ),
      ),
    const SizedBox(height: 10),
    const Text('Contrats du jour (Ascension 4+)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
    const SizedBox(height: 4),
    for (var i = 0; i < contracts.length; i++)
      Builder(builder: (_) {
        final c = contracts[i];
        final prog = i < player.contractProgress.length ? player.contractProgress[i] : 0;
        final claimed = i < player.contractClaimed.length && player.contractClaimed[i];
        final ready = prog >= c.goal && !claimed && player.ascensions >= 4;
        return Card(
          color: const Color(0xFFF0FBFB),
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(c.text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
            subtitle: Text('$prog/${c.goal} · ${c.pearls} perles, ${c.scales} écailles',
                style: const TextStyle(color: Sea.inkSoft)),
            trailing: claimed
                ? const Icon(Icons.check_rounded, color: Sea.teal)
                : FilledButton(
                    onPressed: ready
                        ? () {
                            Feel.play(Sfx.pieces);
                            player.claimContract(i);
                          }
                        : null,
                    child: const Text('Prendre'),
                  ),
          ),
        );
      }),
  ];
}

List<Widget> _challengesMascotsTab(Player player) => [
      const Text('Plongées maudites (Ascension 6+)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
      for (final c in Curse.values)
        SwitchListTile(
          title: Text(c.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
          subtitle: Text('${c.penalty} → ${c.reward}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
          value: player.activeCurses.contains(c),
          onChanged: player.ascensions >= 6 ? (_) => player.toggleCurse(c) : null,
        ),
      const Divider(),
      SwitchListTile(
        title: const Text('Mode Boss Apex (Ascension 7+)', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900)),
        subtitle: Text(
          player.apexUnlocked ? 'Rejouer les boss en version renforcée pour des perles' : 'Bats tous les boss du monde actuel à l\'Ascension 7+',
          style: const TextStyle(color: Sea.inkSoft, fontSize: 12),
        ),
        value: player.apexMode,
        onChanged: player.apexUnlocked ? (_) => player.toggleApex() : null,
      ),
      const Divider(),
      const Text('Mascottes du bateau', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 6),
      for (final m in Mascot.values)
        Builder(builder: (_) {
          final lv = player.mascotLevel(m);
          final unlocked = player.ascensions >= m.ascensions;
          final active = player.activeMascot == m;
          return Card(
            color: active ? const Color(0xFFE0F2F1) : const Color(0xFFF0FBFB),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: lv > 0 ? () => player.selectMascot(m) : null,
              leading: Icon(active ? Icons.star_rounded : Icons.pets_rounded, color: active ? Sea.gold : Sea.inkSoft),
              title: Text('${m.label} ${lv > 0 ? '· niv. $lv/5' : ''}',
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
              subtitle: Text(unlocked ? m.description : 'Ascension ${m.ascensions} requise',
                  style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
              trailing: lv < 5 && unlocked
                  ? FilledButton(
                      onPressed: player.gold >= m.costAt(lv)
                          ? () {
                              Feel.play(Sfx.pieces);
                              player.buyOrUpgradeMascot(m);
                            }
                          : null,
                      child: Text(_fmt(m.costAt(lv))),
                    )
                  : (lv >= 5 ? const Text('Max', style: TextStyle(color: Sea.teal, fontWeight: FontWeight.w900)) : null),
            ),
          );
        }),
    ];
