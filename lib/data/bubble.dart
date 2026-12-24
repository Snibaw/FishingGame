import 'dart:math';
import 'dart:ui';

import '../lang.dart';

/// La bulle d'un boss : une rareté qui multiplie toute la pêche.
///
/// Le joueur voit [shown] ; le jeu applique [real] avec les chances [chance] (sur 100). « 1 sur [odds] » est la vraie
/// chance d'atteindre ce rang ou mieux, garantie comprise (Romain, 24/12).
/// Réglage : la moyenne tombe à ×1,19 par rapport au gain sans bulle, garantie comprise.
class BubbleTier {
  const BubbleTier(this.name, this.shown, this.real, this.chance, this.odds, this.color);
  final Tr name;
  final int shown;
  final double real, chance;

  /// « 1 chance sur N » d'obtenir ce rang ou mieux (0 : rien à afficher).
  final int odds;
  final Color color;
}

const bubbleTiers = [
  BubbleTier(Tr('Commun', 'Common'), 2, 0.2, 46, 0, Color(0xFFB8D4DA)),
  BubbleTier(Tr('Peu commun', 'Uncommon'), 5, 0.5, 28, 2, Color(0xFF7CDB8A)),
  BubbleTier(Tr('Rare', 'Rare'), 10, 1, 16.5, 3, Color(0xFF4FC3F7)),
  BubbleTier(Tr('Épique', 'Epic'), 20, 2, 6.4, 7, Color(0xFFB388FF)),
  BubbleTier(Tr('Légendaire', 'Legendary'), 50, 5, 2.2, 21, Color(0xFFFFC043)),
  BubbleTier(Tr('Mythique', 'Mythic'), 150, 15, 0.7, 74, Color(0xFFFF6B6B)),
  BubbleTier(Tr('Abyssal', 'Abyssal'), 1000, 100, 0.2, 330, Color(0xFF39FFD4)),
];

/// Premier rang « gros coup » : après [bubblePityMax] bulles en dessous, la suivante l'atteint d'office.
const bubbleEpic = 3, bubblePityMax = 10;

/// L'XP suit la bulle en entier, sans plafond (Romain, 24/12), mais ne descend jamais sous le gain normal.
double bubbleXp(int tier) => max(1.0, bubbleTiers[tier].real);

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

// Le temps de la bulle (Romain, 24/12) : chaque coque casse de la même façon quel que soit le rang qu'on aura, et la
// suivante se fait attendre plus longtemps. Plus le rang est haut, plus la remontée dure.

/// Secondes d'attente avant que casse la coque qui mène au rang 1, 2… 6. Les sons `bulle_monte_i` durent autant.
const bubbleStep = [1.0, 1.2, 1.45, 1.75, 2.1, 2.5];

/// Les trois « toum » d'une attente, en part de sa durée.
const bubbleBeats = [0.42, 0.66, 0.86];

/// Instant où l'on atteint le rang [tier].
double bubbleAt(int tier) {
  var t = 0.0;
  for (var i = 0; i < tier; i++) {
    t += bubbleStep[i];
  }
  return t;
}

/// Instant de l'explosion : après une dernière coque qui tient bon (ou, à l'Abyssal, une dernière charge).
double bubbleReveal(int tier) => bubbleAt(tier) + (tier < bubbleStep.length ? bubbleStep[tier] + 0.5 : 1.2);

/// Durée de la remontée avec la bulle, explosion comprise.
double bubbleTotal(int tier) => bubbleReveal(tier) + 1.6 + tier * 0.3;
