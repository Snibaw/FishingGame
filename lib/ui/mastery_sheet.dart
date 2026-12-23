import 'package:material_ui/material_ui.dart';

import '../data/daily.dart';
import '../data/species.dart';
import '../lang.dart';
import 'fx.dart' show CardStars;
import 'theme.dart';

/// L'explication des étoiles d'une espèce : chaque palier, ce qu'il donne, et où en est ce poisson.
Future<void> showMasterySheet(BuildContext context, Species s, int count) {
  final stars = masteryStars(count);
  final pct = (perfectReelBonus * 100).round();
  // Les boss n'ont ni prise éclair ni variantes.
  final gains = [
    tr('+10 % d\'or', '+10% gold'),
    tr('+10 % d\'or de plus (+20 % en tout)', '+10% more gold (+20% total)'),
    s.boss
        ? tr('+10 % d\'or de plus (+30 % en tout)', '+10% more gold (+30% total)')
        : tr('+10 % d\'or de plus (+30 % en tout) et prise éclair : un seul geste', '+10% more gold (+30% total) and flash catch: a single gesture'),
    s.boss
        ? tr('+15 % d\'écailles', '+15% scales')
        : tr('+15 % d\'écailles, et la prise éclair est toujours parfaite (+$pct % d\'or)', '+15% scales, and every flash catch is perfect (+$pct% gold)'),
    s.hasVariants ? tr('Deux fois plus de chances de le croiser en variante', 'Twice the chance to meet it as a variant') : tr('Maîtrise complète', 'Full mastery'),
  ];
  return showWoodSheet(
    context: context,
    wallet: false,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Les étoiles', 'The stars'), style: Sea.titleStyle)),
        ),
        Text(tr('${s.name} : $count attrapé${count > 1 ? 's' : ''}', '${s.name}: $count caught'),
            textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 10),
        for (final (i, need) in masterySteps.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: Sea.row(i, rare: i < stars),
            child: Row(children: [
              SizedBox(
                width: 84,
                child: Column(children: [
                  CardStars(level: i + 1, max: masterySteps.length, size: 16),
                  const SizedBox(height: 2),
                  Text(tr('$need prises', '$need catches'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(gains[i], style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13.5)),
                  // Le palier suivant montre ce qu'il reste à faire.
                  if (i == stars) ...[
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                          minHeight: 6,
                          value: (count - (i == 0 ? 0 : masterySteps[i - 1])) / (need - (i == 0 ? 0 : masterySteps[i - 1])),
                          color: Sea.rare,
                          backgroundColor: const Color(0x22004050)),
                    ),
                    Text(tr('Encore ${need - count}', '${need - count} to go'),
                        style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 12)),
                  ],
                ]),
              ),
              const SizedBox(width: 6),
              Icon(i < stars ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
                  color: i < stars ? const Color(0xFF1E8E4E) : Sea.inkFaint, size: 20),
            ]),
          ),
        if (!s.boss)
          Text(
              tr('Avec plusieurs poissons accrochés, c\'est le plus coriace qui décide de la prise éclair.',
                  'With several fish hooked, the toughest one decides the flash catch.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5)),
      ]),
    ),
  );
}
