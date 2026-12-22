import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../state/online.dart';
import 'theme.dart';

/// Un message du développeur, en grand, avec ce qu'il offre. Il ne s'affiche qu'une fois et se ferme à la croix.
Future<void> showGift(BuildContext context, Gift gift) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        // Le contour vient du panneau : celui des fenêtres ferait un deuxième cadre.
        shape: const RoundedRectangleBorder(),
        child: ClosablePanel(
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(gift.hasResources ? tr('Un cadeau pour toi !', 'A present for you!') : tr('Message', 'Message'),
                    textAlign: TextAlign.center, style: Sea.titleStyle),
                if (gift.message.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(gift.message, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 26, fontWeight: FontWeight.w900)),
                ],
                if (gift.hasResources) ...[
                  const SizedBox(height: 18),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    for (final (icon, n) in [('coin', gift.gold), ('scale', gift.scales), ('pearl', gift.pearls), ('black_nacre', gift.nacre)])
                      if (n > 0) CurrencyPill(icon: icon, text: '+${shortNumber(n)}'),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
