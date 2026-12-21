import 'package:material_ui/material_ui.dart';

import '../data/fleet.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// Statistiques : les bonus de la vraie plongée, le parcours du joueur et ses dernières plongées.
Future<void> showStatsSheet(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  var t = tab;
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, set) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          children: [
            const Text('Statistiques', style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Tabs(labels: const ['Bonus', 'Parcours', 'Plongées'], selected: t, onTap: (i) => set(() => t = i)),
            const SizedBox(height: 12),
            ...switch (t) { 0 => _bonuses(player), 1 => _journey(player), _ => _dives(player) },
          ],
        ),
      ),
    ),
  );
}

String _x(double m) => '×${m >= 100 ? shortNumber(m.round()) : m.toStringAsFixed(2).replaceAll('.', ',')}';
String _pct(double p) => '+${p.round()} %';
String _sec(double s) => '${s.toStringAsFixed(s % 1 == 0 ? 0 : 1).replaceAll('.', ',')} s';

List<Widget> _bonuses(Player p) {
  final st = p.prepareDive();
  final fx = st.cards;
  final cb = p.constellationBonuses;
  final asc = p.ascensionGoldMult;
  final starts = cb.startDepths.toList()..sort();
  return [
    Row(children: [
      _Total('coin', 'Or', _x(st.sellMultiplier * asc)),
      const SizedBox(width: 8),
      _Total('xp', 'XP', _x(fx.xpMult * asc)),
    ]),
    const SizedBox(height: 8),
    Row(children: [
      _Total('scale', 'Écailles', _x(fx.scaleMult * p.ascensionScaleMult)),
      const SizedBox(width: 8),
      _Total('pearl', 'Perles', _x(p.pearlGainMult)),
    ]),
    const SizedBox(height: 12),
    _Block('D\'où vient ton or', [
      ('Canne, cartes et bonus', _x(st.sellMultiplier)),
      ('${p.ascensions} ascension${p.ascensions > 1 ? 's' : ''}', _x(1 + 0.5 * p.ascensions)),
      ('Boss vaincus avant une ascension', _pct(p.ascensionBossBonus * 100)),
      if (p.aquariumGoldMult > 1) ('Aquarium', _x(p.aquariumGoldMult)),
      if (cb.goldPct > 0) ('Constellations', _pct(cb.goldPct)),
      if (cb.fleetPct > 0) ('Flotte (constellations)', _pct(cb.fleetPct)),
    ]),
    _Block('D\'où viennent tes perles', [
      ('Coffres de nacre des bateaux', _pct(BoatUpgrade.nacrePearlPct.toDouble() * p.fleetLevel(BoatUpgrade.nacre))),
      if (p.monumentLevel(Monument.phareOr) > 0) ('Phare d\'or', _x(1.15 + 0.05 * (p.monumentLevel(Monument.phareOr) - 1))),
      if (cb.pearlPct > 0) ('Constellations', _pct(cb.pearlPct)),
      if (cb.nacrePct > 0) ('Nacre noire (constellations)', _pct(cb.nacrePct)),
    ]),
    _Block('En plongée', [
      ('Temps sous l\'eau', _sec(st.diveTime)),
      ('Vitesse de descente', '${st.descentSpeed.toStringAsFixed(1).replaceAll('.', ',')} m/s'),
      ('Poissons accrochés à la fois', '${1 + fx.hooks}'),
      if (fx.freeHits > 0) ('Chocs gratuits', '${fx.freeHits}'),
      if (fx.secondChances > 0) ('Secondes chances', '${fx.secondChances}'),
      if (fx.extraPowerUses > 0) ('Pouvoirs en plus', '+${fx.extraPowerUses}'),
      if (starts.isNotEmpty) ('Départs en profondeur', starts.map((d) => '${d.round()} m').join(', ')),
    ]),
    _Block('Chance et butin', [
      ('Variantes', _x(fx.variantLuck)),
      ('Mutations', _x(fx.mutationLuck)),
      ('Coffres', _x(fx.chestChance)),
      ('Butin des boss', _x(fx.bossLoot)),
      if (cb.bossPearls > 0) ('Perles par boss', '+${cb.bossPearls}'),
      ('Choix par tirage', '${3 + fx.extraChoices + cb.extraChoices}'),
    ]),
  ];
}

List<Widget> _journey(Player p) => [
      _Block('Pêche', [
        ('Plongées', shortNumber(p.dives)),
        ('Poissons pêchés', shortNumber(p.totalCatches)),
        ('Espèces découvertes', '${p.bestiary.length}'),
        ('Coffres ouverts', shortNumber(p.totalChests)),
        ('Or gagné en tout', shortNumber(p.totalGoldEarned)),
      ]),
      _Block('Boss', [
        ('Victoires', shortNumber(p.bossWins)),
        if (p.wanderersBeaten > 0) ('Boss errants', '${p.wanderersBeaten}'),
      ]),
      _Block('Progression', [
        ('Ascensions', '${p.ascensions}'),
        ('Meilleur niveau d\'ascension', p.bestAscensionLevel > 0 ? '${p.bestAscensionLevel}' : 'Aucune'),
        ('Emplacements de cartes', '${p.cardSlots}'),
        if (p.ascensions >= 3) ('Étoiles de constellation', '${p.constellationStars} sur ${Player.maxConstellationStars}'),
        if (p.ascensions >= 10) ('Bathyscaphe', '${p.bathyscapheStage} sur 4'),
      ]),
      if (p.oathCycles > 0 || p.oathLegacy.isNotEmpty)
        _Block('Défis d\'ascension', [
          for (final o in Oath.values)
            (o.label, '${p.oathRankOf(o) == 0 ? 'Aucun rang' : 'Rang ${Oath.rankNames[p.oathRankOf(o) - 1]}'}${p.oathBonus(o) > 0 ? ', +${p.oathBonus(o)}${o.unit} ${o.gain}' : ''}'),
        ]),
    ];

List<Widget> _dives(Player p) {
  String when(DateTime t) {
    final now = DateTime.now();
    final hm = '${t.hour}h${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return 'Aujourd\'hui, $hm';
    final y = DateTime(now.year, now.month, now.day - 1);
    if (t.year == y.year && t.month == y.month && t.day == y.day) return 'Hier, $hm';
    return '${t.day}/${t.month}, $hm';
  }

  if (p.history.isEmpty) {
    return const [
      Padding(
        padding: EdgeInsets.all(24),
        child: Text('Aucune plongée pour l\'instant.', textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft)),
      ),
    ];
  }
  return [
    for (final h in p.history)
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: Sea.row(0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(when(h.time), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13))),
            if (h.depth > 0) ...[
              const GameIcon('rank_depth', size: 18),
              const SizedBox(width: 3),
              Text('${h.depth.round()} m', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
              const SizedBox(width: 12),
            ],
            if (h.gold > 0) ...[
              const GameIcon('coin', size: 18),
              const SizedBox(width: 3),
              Text('+${shortNumber(h.gold)}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
            ],
          ]),
          const SizedBox(height: 4),
          Text(h.fish.isEmpty ? (h.note.isEmpty ? 'Rien cette fois' : h.note) : h.fish.join(', '),
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14.5)),
          if (h.fish.isNotEmpty && h.note.isNotEmpty)
            Text(h.note, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w700, fontSize: 13)),
        ]),
      ),
  ];
}

class _Total extends StatelessWidget {
  const _Total(this.icon, this.label, this.value);
  final String icon, label, value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: Sea.row(0, rare: true),
          child: Row(children: [
            GameIcon(icon, size: 34),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20, height: 1.1)),
                ),
              ]),
            ),
          ]),
        ),
      );
}

class _Block extends StatelessWidget {
  const _Block(this.title, this.rows);
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: Sea.row(0),
            child: Column(children: [
              for (final (i, (label, v)) in rows.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                      border: i == rows.length - 1 ? null : const Border(bottom: BorderSide(color: Sea.rowABorder, width: 1.5))),
                  child: Row(children: [
                    Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14))),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(v, textAlign: TextAlign.right, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 14.5)),
                    ),
                  ]),
                ),
            ]),
          ),
        ]),
      );
}
