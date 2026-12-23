import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/online.dart';
import 'portrait.dart' show gameText;
import 'road.dart' show showChestOpening;
import 'theme.dart';

/// Un message du développeur : le capitaine le dit. Il ne s'affiche qu'une fois. Avec un cadeau, un coffre posé sur
/// la bulle, et « Récupérer » l'ouvre.
Future<void> showGift(BuildContext context, Gift gift) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0xB3052338),
    useSafeArea: false,
    builder: (d) => _CaptainSays(gift: gift, onDone: () => Navigator.pop(d)),
  );
  if (!gift.hasResources || !context.mounted) return;
  // Le cadeau est déjà dans la partie : le coffre ne fait que le montrer.
  await showChestOpening(context, tr('Ton cadeau', 'Your present'), {
    for (final (icon, n) in [('coin', gift.gold), ('scale', gift.scales), ('pearl', gift.pearls), ('black_nacre', gift.nacre)])
      if (n > 0) icon: n,
  }, big: true);
}

class _CaptainSays extends StatelessWidget {
  const _CaptainSays({required this.gift, required this.onDone});
  final Gift gift;
  final VoidCallback onDone;

  /// La part du capitaine cachée derrière la bulle.
  static const _overlap = 40.0, _captain = 250.0;

  @override
  Widget build(BuildContext context) {
    final present = gift.hasResources;
    final message = gift.message.isNotEmpty ? gift.message : tr('Un cadeau pour toi !', 'A present for you!');
    return Material(
      type: MaterialType.transparency,
      child: PopScope(
        canPop: false,
        child: SafeArea(
          child: LayoutBuilder(
            // En bas de l'écran ; réduit d'un bloc s'il est trop petit.
            builder: (_, box) => Align(
              alignment: Alignment.bottomCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  width: box.maxWidth.clamp(0.0, 420.0),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned(left: -14, top: 0, child: Image.asset('assets/sprites/sailors/marin_capitaine.webp', height: _captain, filterQuality: FilterQuality.medium)),
                      Padding(
                        padding: const EdgeInsets.only(top: _captain - _overlap),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(22, 36, 22, 18),
                          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(22), border: Border.all(color: Sea.border, width: 4)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 96, maxHeight: 250),
                              child: SingleChildScrollView(child: Text(message, textAlign: TextAlign.center, style: gameText(21, Sea.ink, height: 1.45))),
                            ),
                            const SizedBox(height: 16),
                            RopeButton(
                                label: present ? tr('Récupérer', 'Collect') : tr('Compris', 'Got it'),
                                serif: true,
                                width: double.infinity,
                                height: 58,
                                fontSize: 22,
                                onTap: () {
                                  Feel.play(Sfx.clic);
                                  onDone();
                                }),
                          ]),
                        ),
                      ),
                      // Qui parle.
                      Positioned(
                        left: 16,
                        top: _captain - _overlap - 18,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(color: Sea.teal, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Sea.tealShadow, offset: Offset(0, 4))]),
                          child: Text('Snibaw', style: gameText(16, Colors.white)),
                        ),
                      ),
                      if (present)
                        Positioned(
                          right: -10,
                          top: _captain - _overlap - 100,
                          child: IgnorePointer(
                            child: Container(
                              width: 170,
                              height: 170,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0xFFFFE9A0), Color(0x00FFE9A0)], stops: [0.3, 1])),
                              child: Transform.rotate(angle: 0.1, child: const GameIcon('chest', size: 120)),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
