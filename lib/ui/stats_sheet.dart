import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/bubble.dart';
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
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, set) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          children: [
            Text(tr('Statistiques', 'Statistics'), style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            Tabs(labels: [tr('Bonus', 'Bonuses'), tr('Parcours', 'Journey'), tr('Plongées', 'Dives')], selected: t, onTap: (i) => set(() => t = i)),
            const SizedBox(height: 12),
            ...switch (t) { 0 => _bonuses(player), 1 => _journey(player), _ => _dives(player) },
          ],
        ),
      ),
    ),
  );
}

String _x(double m) => '×${m >= 100 ? shortNumber(m) : m.toStringAsFixed(2).dec}';
String _pct(double p) => '+${p.round()}$pct';
String _sec(double s) => '${s.toStringAsFixed(s % 1 == 0 ? 0 : 1).dec} s';
String _prob(double p) {
  final v = p * 100;
  return '${v.toStringAsFixed(v >= 10 ? 1 : 2).dec}$pct';
}

List<Widget> _bonuses(Player p) {
  final st = p.prepareDive();
  final fx = st.cards;
  final cb = p.constellationBonuses;
  final asc = p.ascensionGoldMult;
  final starts = cb.startDepths.toList()..sort();
  return [
    Row(children: [
      _Total('coin', tr('Or', 'Gold'), _x(st.sellMultiplier * asc)),
      const SizedBox(width: 8),
      _Total('xp', 'XP', _x(fx.xpMult * asc)),
    ]),
    const SizedBox(height: 8),
    Row(children: [
      _Total('scale', tr('Écailles', 'Scales'), _x(fx.scaleMult * p.ascensionScaleMult)),
      const SizedBox(width: 8),
      _Total('pearl', tr('Perles', 'Pearls'), _x(p.pearlGainMult)),
    ]),
    const SizedBox(height: 12),
    _Block(tr('D\'où vient ton or', 'Where your gold comes from'), [
      (tr('Canne, cartes et bonus', 'Rod, cards and bonuses'), _x(st.sellMultiplier)),
      ('${p.ascensions} ascension${p.ascensions > 1 ? 's' : ''}', _x(1 + 0.5 * p.ascensions)),
      (tr('Boss vaincus avant une ascension', 'Bosses beaten before an ascension'), _pct(p.ascensionBossBonus * 100)),
      if (p.aquariumGoldMult > 1) ('Aquarium', _x(p.aquariumGoldMult)),
      if (cb.goldPct > 0) ('Constellations', _pct(cb.goldPct)),
      if (cb.fleetPct > 0) (tr('Flotte (constellations)', 'Fleet (constellations)'), _pct(cb.fleetPct)),
    ]),
    _Block(tr('D\'où viennent tes perles', 'Where your pearls come from'), [
      (tr('Coffres de nacre des bateaux', 'Boats\' nacre chests'), _pct(BoatUpgrade.nacrePearlPct.toDouble() * p.fleetLevel(BoatUpgrade.nacre))),
      if (p.monumentLevel(Monument.phareOr) > 0) (tr('Phare d\'or', 'Golden Lighthouse'), _x(1.15 + 0.05 * (p.monumentLevel(Monument.phareOr) - 1))),
      if (cb.pearlPct > 0) ('Constellations', _pct(cb.pearlPct)),
      if (cb.nacrePct > 0) (tr('Nacre noire (constellations)', 'Black nacre (constellations)'), _pct(cb.nacrePct)),
    ]),
    _Block(tr('En plongée', 'When diving'), [
      (tr('Temps sous l\'eau', 'Time underwater'), _sec(st.diveTime)),
      (tr('Vitesse de descente', 'Descent speed'), '${st.descentSpeed.toStringAsFixed(1).dec} m/s'),
      (tr('Poissons accrochés à la fois', 'Fish hooked at once'), '${1 + fx.hooks}'),
      if (fx.freeHits > 0) (tr('Chocs gratuits', 'Free hits'), '${fx.freeHits}'),
      if (fx.secondChances > 0) (tr('Secondes chances', 'Second chances'), '${fx.secondChances}'),
      if (fx.extraPowerUses > 0) (tr('Pouvoirs en plus', 'Extra powers'), '+${fx.extraPowerUses}'),
      if (starts.isNotEmpty) (tr('Départs en profondeur', 'Deep starts'), starts.map((d) => '${d.round()} m').join(', ')),
    ]),
    _Block(tr('Chance et butin', 'Luck and loot'), [
      (tr('Variantes', 'Variants'), _x(fx.variantLuck)),
      ('Mutations', _x(fx.mutationLuck)),
      (tr('Coffres', 'Chests'), _x(fx.chestChance)),
      (tr('Or et écailles des boss', 'Boss gold and scales'), _x(fx.bossLoot)),
      if (cb.bossPearls > 0) (tr('Perles par boss', 'Pearls per boss'), '+${cb.bossPearls}'),
      (tr('Choix par tirage', 'Choices per draw'), '${3 + fx.extraChoices + cb.extraChoices}'),
    ]),
    _BubbleBlock(
      tr('Probabilités des bulles', 'Bubble odds'),
      [
        for (final (i, tier) in bubbleTiers.indexed)
          (
            tier.color,
            tier.name.text,
            '${_prob(bubbleProb(i, boost: fx.epicBoost, pityMax: fx.pityMax))} (1/${bubbleOdds(i, boost: fx.epicBoost, pityMax: fx.pityMax)})',
          ),
        if (fx.epicBoost > 1) (null, Mascot.ophthalmosaure.label, tr('Épique+ ${_x(fx.epicBoost)}', 'Epic+ ${_x(fx.epicBoost)}')),
        (
          null,
          tr('Épique+ garanti après', 'Guaranteed Epic+ after'),
          tr('${fx.pityMax} bulles (${p.bubblePity}/${fx.pityMax})', '${fx.pityMax} bubbles (${p.bubblePity}/${fx.pityMax})'),
        ),
      ],
    ),
    if (fx.twinBoost > 0)
      _BubbleBlock(
        tr('Avec Ligne jumelle (quitte ou double)', 'With Twin Line (double or nothing)'),
        [
          for (final (i, tier) in bubbleTiers.indexed)
            (
              tier.color,
              tier.name.text,
              '${_prob(bubbleProb(i, boost: fx.epicBoost * fx.twinBoost, pityMax: fx.pityMax))} (1/${bubbleOdds(i, boost: fx.epicBoost * fx.twinBoost, pityMax: fx.pityMax)})',
            ),
        ],
      ),
  ];
}

String _playDuration(int seconds) {
  if (seconds < 60) return tr('< 1 min', '< 1 min');
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h > 0) return tr('$h h ${m.toString().padLeft(2, '0')} min', '${h}h ${m.toString().padLeft(2, '0')}m');
  return '$m min';
}

List<Widget> _journey(Player p) => [
      _Block(tr('Pêche', 'Fishing'), [
        (tr('Temps de jeu', 'Play time'), _playDuration(p.playSeconds)),
        (tr('Plongées', 'Dives'), shortNumber(p.dives)),
        (tr('Poissons pêchés', 'Fish caught'), shortNumber(p.totalCatches)),
        (tr('Espèces découvertes', 'Species discovered'), '${p.bestiary.length}'),
        (tr('Coffres ouverts', 'Chests opened'), shortNumber(p.totalChests)),
        (tr('Or gagné en tout', 'Gold earned in total'), shortNumber(p.totalGoldEarned)),
      ]),
      _Block(tr('Boss', 'Bosses'), [
        (tr('Victoires', 'Wins'), shortNumber(p.bossWins)),
        if (p.wanderersBeaten > 0) (tr('Boss errants', 'Roaming bosses'), '${p.wanderersBeaten}'),
      ]),
      _BubbleBlock(
        tr('Bulles de boss obtenues', 'Boss bubbles obtained'),
        [
          for (final (i, tier) in bubbleTiers.indexed)
            (tier.color, tier.name.text, shortNumber(p.bubbleCounts[i])),
          (null, tr('Total', 'Total'), shortNumber(p.totalBubbles)),
        ],
      ),
      _Block(tr('Progression', 'Progress'), [
        ('Ascensions', '${p.ascensions}'),
        (tr('Meilleur niveau d\'ascension', 'Highest ascension level'), p.bestAscensionLevel > 0 ? '${p.bestAscensionLevel}' : tr('Aucune', 'None')),
        (tr('Emplacements de cartes', 'Card slots'), '${p.cardSlots}'),
        if (p.ascensions >= 3)
          (
            tr('Étoiles de constellation', 'Constellation stars'),
            p.bonusConstellationStars > 0
                ? tr('${p.ascStarsTotal} (${p.constellationStars} + ${p.bonusConstellationStars} bonus)', '${p.ascStarsTotal} (${p.constellationStars} + ${p.bonusConstellationStars} bonus)')
                : tr('${p.constellationStars} sur ${Player.maxConstellationStars}', '${p.constellationStars} of ${Player.maxConstellationStars}'),
          ),
        if (p.ascensions >= 10) ('Bathyscaphe', tr('${p.bathyscapheStage} sur 6', '${p.bathyscapheStage} of 6')),
      ]),
      if (p.oathCycles > 0 || p.oathLegacy.isNotEmpty)
        _Block(tr('Défis d\'ascension', 'Ascension challenges'), [
          for (final o in Oath.values)
            (o.label, tr('${p.oathRankOf(o) == 0 ? 'Aucun rang' : 'Rang ${Oath.rankNames[p.oathRankOf(o) - 1]}'}${p.oathBonus(o) > 0 ? ', +${p.oathBonus(o)}${o.unit} ${o.gain}' : ''}', '${p.oathRankOf(o) == 0 ? 'No rank' : 'Rank ${Oath.rankNames[p.oathRankOf(o) - 1]}'}${p.oathBonus(o) > 0 ? ', +${p.oathBonus(o)}${o.unit} ${o.gain}' : ''}')),
        ]),
    ];

List<Widget> _dives(Player p) {
  String when(DateTime t) {
    final now = DateTime.now();
    final hm = '${t.hour}h${t.minute.toString().padLeft(2, '0')}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) return tr('Aujourd\'hui, $hm', 'Today, $hm');
    final y = DateTime(now.year, now.month, now.day - 1);
    if (t.year == y.year && t.month == y.month && t.day == y.day) return tr('Hier, $hm', 'Yesterday, $hm');
    return '${t.day}/${t.month}, $hm';
  }

  if (p.history.isEmpty) {
    return [
      Padding(
        padding: EdgeInsets.all(24),
        child: Text(tr('Aucune plongée pour l\'instant.', 'No dive yet.'), textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft)),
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
          Text(h.fish.isEmpty ? (h.note.isEmpty ? tr('Rien cette fois', 'Nothing this time') : h.note) : h.fish.join(', '),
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
  Widget build(BuildContext context) => _BubbleBlock(title, [for (final (l, v) in rows) (null, l, v)]);
}

class _BubbleBlock extends StatelessWidget {
  const _BubbleBlock(this.title, this.rows);
  final String title;
  final List<(Color?, String, String)> rows;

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
              for (final (i, (dot, label, v)) in rows.indexed)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                      border: i == rows.length - 1 ? null : const Border(bottom: BorderSide(color: Sea.rowABorder, width: 1.5))),
                  child: Row(children: [
                    if (dot != null) ...[
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: dot,
                          shape: BoxShape.circle,
                          border: Border.all(color: Sea.ink.withValues(alpha: 0.3), width: 1.2),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14))),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 185),
                      child: Text(v, textAlign: TextAlign.right, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 14.5)),
                    ),
                  ]),
                ),
            ]),
          ),
        ]),
      );
}
