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
                const GameIcon('jeton_forge', size: 34),
                const SizedBox(width: 8),
                Text(tr('Forge des Reliques', 'Relic Forge'), style: Sea.titleStyle),
              ]),
              const SizedBox(height: 6),
              Text(
                tr('Forge et relance 3 pièces permanentes de ta canne pour décrocher des effets casino et offensifs !',
                    'Forge and reroll 3 permanent rod parts to hunt for offensive and jackpot effects!'),
                textAlign: TextAlign.center,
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
                    child: Text(
                      tr('Jetons de Forge : ${p.forgeTokens}', 'Forge Tokens: ${p.forgeTokens}'),
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                  Text(
                    tr('Épique+ garanti', 'Epic+ guaranteed'),
                    style: const TextStyle(color: Color(0xFF8E24AA), fontWeight: FontWeight.w800, fontSize: 12.5),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: Sea.row(1),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(tr('Coût relance (5 % stock) :', 'Reroll cost (5% stock):'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5)),
                    _CostPill('scale', shortNumber(p.forgeCostScales)),
                    _CostPill('pearl', shortNumber(p.forgeCostPearls)),
                    _CostPill('black_nacre', shortNumber(p.forgeCostNacre)),
                  ],
                ),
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
              label: r == null ? tr('Forger (5 %)', 'Forge (5%)') : tr('Relancer (5 %)', 'Reroll (5%)'),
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
              color: player.canForgeWithToken ? const Color(0xFF8E24AA) : const Color(0xFFB9CDD0),
              shadow: player.canForgeWithToken ? const Color(0xFF5C1070) : const Color(0xFF93ABAF),
              onTap: player.canForgeWithToken ? () => _roll(true) : null,
            ),
          ),
        ]),
      ]),
    );
  }
}
