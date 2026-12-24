import 'dart:math';
import 'dart:ui';

import '../lang.dart';

/// La bulle d'un boss : une rareté qui multiplie toute la pêche.
///
/// Le joueur voit [shown] et « 1 sur [odds] » ; le jeu applique [real] avec les chances [chance] (sur 100). Les chances
/// affichées sont volontairement plus rares que les vraies, à la demande de Romain : aucune bulle n'est à vendre.
/// Réglage : la moyenne tombe à ×1,19 par rapport au gain sans bulle, garantie comprise.
class BubbleTier {
  const BubbleTier(this.name, this.shown, this.real, this.chance, this.odds, this.color);
  final Tr name;
  final int shown;
  final double real, chance;

  /// Chance affichée d'obtenir ce rang ou mieux (0 : aucune).
  final int odds;
  final Color color;
}

const bubbleTiers = [
  BubbleTier(Tr('Commun', 'Common'), 2, 0.2, 46, 0, Color(0xFFB8D4DA)),
  BubbleTier(Tr('Peu commun', 'Uncommon'), 5, 0.5, 28, 3, Color(0xFF7CDB8A)),
  BubbleTier(Tr('Rare', 'Rare'), 10, 1, 16.5, 10, Color(0xFF4FC3F7)),
  BubbleTier(Tr('Épique', 'Epic'), 20, 2, 6.4, 30, Color(0xFFB388FF)),
  BubbleTier(Tr('Légendaire', 'Legendary'), 50, 5, 2.2, 100, Color(0xFFFFC043)),
  BubbleTier(Tr('Mythique', 'Mythic'), 150, 15, 0.7, 500, Color(0xFFFF6B6B)),
  BubbleTier(Tr('Abyssal', 'Abyssal'), 1000, 100, 0.2, 5000, Color(0xFF39FFD4)),
];

/// Premier rang « gros coup » : après [bubblePityMax] bulles en dessous, la suivante l'atteint d'office.
const bubbleEpic = 3, bubblePityMax = 10;

/// L'XP suit la bulle sans jamais descendre sous le gain normal ni dépasser ce plafond.
const bubbleXpMin = 1.0, bubbleXpMax = 5.0;

double bubbleXp(int tier) => bubbleTiers[tier].real.clamp(bubbleXpMin, bubbleXpMax).toDouble();

/// Tire un rang. [pity] : bulles d'affilée sous Épique. [boost] : Épique et mieux plus fréquents (quitte ou double).
int rollBubble(Random rng, {int pity = 0, double boost = 1}) {
  final first = pity >= bubblePityMax ? bubbleEpic : 0;
  double weight(int i) => bubbleTiers[i].chance * (i >= bubbleEpic ? boost : 1);
  var total = 0.0;
  for (var i = first; i < bubbleTiers.length; i++) {
    total += weight(i);
  }
  var r = rng.nextDouble() * total;
  for (var i = first; i < bubbleTiers.length; i++) {
    r -= weight(i);
    if (r <= 0) return i;
  }
  return first;
}
