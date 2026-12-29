import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/player.dart';
import 'theme.dart';

/// La Forge des Reliques de canne (Ascension 20+, 100 % offensif & casino).
Future<void> showForgeSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  final rng = Random();
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) {
          final p = player;
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const GameIcon('jeton_forge', size: 32),
                const SizedBox(width: 8),
                Text(tr('Forge des Reliques', 'Relic Forge'), style: Sea.titleStyle),
                const SizedBox(width: 6),
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    Feel.play(Sfx.clic);
                    _showForgeInfo(ctx, p);
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.info_outline_rounded, color: Sea.title, size: 22),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              Text(
                tr('Forge 3 pièces permanentes sur ta canne', 'Forge 3 permanent parts on your rod'),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: Sea.row(0, rare: true),
                child: Row(children: [
                  const GameIcon('jeton_forge', size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        tr('Jetons de Forge : ${p.forgeTokens}', 'Forge Tokens: ${p.forgeTokens}'),
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                      Text(
                        tr('Fragments (cartes en trop) : ${p.forgeShards}/10', 'Fragments (surplus cards): ${p.forgeShards}/10'),
                        style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ]),
                  ),
                  Text(
                    tr('Épique+ garanti', 'Epic+ guaranteed'),
                    style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 12.5),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: Sea.row(1),
                child: Column(children: [
                  Text(
                    tr('Coût relance :', 'Reroll cost:'),
                    style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _CostPill('scale', shortNumber(p.forgeCostScales)),
                      _CostPill('pearl', shortNumber(p.forgeCostPearls)),
                      _CostPill('black_nacre', shortNumber(p.forgeCostNacre)),
                    ],
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              for (final (i, slot) in RodRelicSlot.values.indexed) _RelicCard(index: i, player: p, slot: slot, rng: rng),
            ],
          );
        },
      ),
    ),
  );
}

Future<void> _showForgeInfo(BuildContext context, Player p) => showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const GameIcon('jeton_forge', size: 30),
              const SizedBox(width: 8),
              Text(tr('Jetons de Forge', 'Forge Tokens'), style: const TextStyle(color: Sea.title, fontSize: 19, fontWeight: FontWeight.w900)),
            ]),
            const SizedBox(height: 10),
            Text(
              tr('Un Jeton de Forge relance une pièce avec une rareté Épique ou mieux garantie.\n\nOù en gagner :',
                  'A Forge Token rerolls a part with guaranteed Epic rarity or higher.\n\nWhere to earn them:'),
              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.3),
            ),
            const SizedBox(height: 8),
            Text(
              tr('• Coffre 3/3 des quêtes du jour (+1)\n• Médaille d\'or de la Plongée de la semaine (+1)\n• La fosse infinie (tous les 3 paliers + relique Jackpot)\n• 10 cartes tirées quand tout est au max (+1 fragment par carte, actuellement ${p.forgeShards}/10)',
                  '• 3/3 Daily Quests chest (+1)\n• Weekly Dive Gold medal (+1)\n• The Endless Pit (every 3 stages + Jackpot relic)\n• 10 surplus cards when all cards are maxed (+1 fragment per card, currently ${p.forgeShards}/10)'),
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            RopeButton(label: 'OK', height: 44, fontSize: 16, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );

class _CostPill extends StatelessWidget {
  const _CostPill(this.icon, this.label);
  final String icon, label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        GameIcon(icon, size: 16),
        const SizedBox(width: 3),
        Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12.5)),
      ]);
}

class _RelicCard extends StatelessWidget {
  const _RelicCard({required this.index, required this.player, required this.slot, required this.rng});
  final int index;
  final Player player;
  final RodRelicSlot slot;
  final Random rng;

  void _roll(bool useToken) {
    final got = player.rerollRelic(slot, useToken: useToken, rng: rng);
    if (got == null) return;
    if (got.rarity.index >= RelicRarity.epique.index) {
      Feel.play(Sfx.carteRare);
      Feel.heavy();
    } else {
      Feel.play(Sfx.pieces);
      Feel.medium();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = player.rodRelics[slot];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: Sea.row(index, rare: r != null && r.rarity.index >= RelicRarity.legendaire.index),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          GameIcon(slot.icon, size: 46),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(slot.label, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 17)),
                const SizedBox(width: 8),
                if (r != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Color(r.rarity.colorValue), borderRadius: BorderRadius.circular(10)),
                    child: Text(r.rarity.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11.5)),
                  ),
              ]),
              const SizedBox(height: 3),
              if (r == null)
                Text(tr('Aucune relique forgée', 'No relic forged yet'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5))
              else ...[
                Text(r.effect.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14.5)),
                Text(r.desc, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
              ],
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: RopeButton(
              label: r == null ? tr('Forger', 'Forge') : tr('Relancer', 'Reroll'),
              height: 44,
              fontSize: 14,
              color: player.canForgeWithResources ? Sea.coral : const Color(0xFFB9CDD0),
              shadow: player.canForgeWithResources ? Sea.coralShadow : const Color(0xFF93ABAF),
              onTap: player.canForgeWithResources ? () => _roll(false) : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: RopeButton(
              label: tr('Jeton (Épique+)', 'Token (Epic+)'),
              icon: 'jeton_forge',
              height: 44,
              fontSize: 13.5,
              color: player.canForgeWithToken ? Sea.teal : const Color(0xFFB9CDD0),
              shadow: player.canForgeWithToken ? Sea.tealShadow : const Color(0xFF93ABAF),
              onTap: player.canForgeWithToken ? () => _roll(true) : null,
            ),
          ),
        ]),
      ]),
    );
  }
}
