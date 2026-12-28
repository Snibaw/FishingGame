import 'package:material_ui/material_ui.dart';

import '../data/bubble.dart';
import 'theme.dart';

/// Ce que la bulle a fait à la pêche : la valeur « de base » est celle qui, multipliée par le chiffre affiché,
/// donne exactement l'or reçu ([gold], poissons seulement).
class BubbleLine extends StatelessWidget {
  const BubbleLine(this.tier, this.gold, {super.key});
  final int tier;
  final num gold;

  @override
  Widget build(BuildContext context) {
    final t = bubbleTiers[tier];
    final base = (gold / t.shown).roundToDouble();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: t.color)),
        const SizedBox(width: 6),
        Flexible(
          child: Text('${t.name.text} : ${shortNumber(base)} × ${t.shown}',
              textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 15)),
        ),
      ]),
    );
  }
}
