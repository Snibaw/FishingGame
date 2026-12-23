import 'package:material_ui/material_ui.dart';

import '../data/daily.dart';
import '../data/species.dart';
import '../lang.dart';
import 'fx.dart' show CardStars;
import 'theme.dart';

/// Ce que donne l'étoile [n] d'une espèce (de 1 à 5, ou de 1 à 3 pour un boss).
String masteryGainLabel(Species s, int n) {
  final gold = (masteryGoldBonus * 100).round(), muta = (masteryMutationBonus * 100).round();
  final perfect = (perfectReelBonus * 100).round(), top = (bossMaxGoldBonus * 100).round();
  return switch (n) {
    1 => tr('+$gold % d\'or', '+$gold% gold'),
    2 => tr('+$muta % de chances de mutation', '+$muta% mutation chance'),
    3 => s.boss
        ? tr('Maîtrise complète : +$top % d\'or de plus', 'Full mastery: +$top% more gold')
        : tr('Prise éclair : un seul geste', 'Flash catch: a single gesture'),
    4 => tr('Prise éclair toujours parfaite (+$perfect % d\'or)', 'Every flash catch is perfect (+$perfect% gold)'),
    _ => tr('+100 % de variantes', '+100% variants'),
  };
}

/// L'explication des étoiles d'une espèce : chaque palier, ce qu'il donne, et où en est ce poisson.
Future<void> showMasterySheet(BuildContext context, Species s, int count) {
  final steps = masteryStepsOf(s);
  final stars = masteryStars(s, count);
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
        for (final (i, need) in steps.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: Sea.row(i, rare: i < stars),
            child: Row(children: [
              SizedBox(
                width: 84,
                child: Column(children: [
                  CardStars(level: i + 1, max: steps.length, size: 16),
                  const SizedBox(height: 2),
                  Text(tr('$need prises', '$need catches'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(masteryGainLabel(s, i + 1), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13.5)),
                  // Le palier suivant montre ce qu'il reste à faire.
                  if (i == stars) ...[
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                          minHeight: 6,
                          value: (count - (i == 0 ? 0 : steps[i - 1])) / (need - (i == 0 ? 0 : steps[i - 1])),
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
