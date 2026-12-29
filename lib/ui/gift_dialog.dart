import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../game/feel.dart';
import '../lang.dart';
import '../state/online.dart';
import '../state/updates.dart';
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
    builder: (d) => CaptainSays(
      message: gift.message.isNotEmpty ? gift.message : tr('Un cadeau pour toi !', 'A present for you!'),
      present: gift.hasResources,
      button: gift.hasResources ? tr('Récupérer', 'Collect') : tr('Compris', 'Got it'),
      onDone: () => Navigator.pop(d),
    ),
  );
  if (!gift.hasResources || !context.mounted) return;
  // Le cadeau est déjà dans la partie : le coffre ne fait que le montrer.
  await showChestOpening(context, tr('Ton cadeau', 'Your present'), {
    for (final (icon, n) in [('coin', gift.gold), ('scale', gift.scales), ('pearl', gift.pearls), ('black_nacre', gift.nacre)])
      if (n > 0) icon: n,
  }, big: true);
}

/// Le capitaine demande une note : même arrivée qu'un message. « Donner une note » ouvre la fiche du Play Store.
/// Renvoie true si le joueur a touché « Donner une note ».
Future<bool> showCaptainRating(BuildContext context) async {
  final rate = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0xB3052338),
    useSafeArea: false,
    builder: (d) => CaptainSays(
      message: tr('Peux-tu m\'aider et soutenir le jeu en donnant ton avis sur Google Play ?', 'Can you help me and support the game by leaving your review on Google Play?'),
      button: tr('Donner une note', 'Rate the game'),
      onDone: () => Navigator.pop(d, true),
      refuse: tr('Non merci', 'No thanks'),
      onRefuse: () => Navigator.pop(d, false),
    ),
  );
  if (rate != true) return false;
  if (!await Updates.requestReview()) {
    await launchUrl(Uri.parse(storeUrl), mode: LaunchMode.externalApplication);
  }
  return true;
}

/// Le capitaine en bas de l'écran, avec sa bulle. [body] se place entre le message et le bouton.
class CaptainSays extends StatelessWidget {
  const CaptainSays({super.key, required this.message, required this.button, required this.onDone, this.present = false, this.body, this.refuse, this.onRefuse});
  final String message, button;
  final String? refuse;
  final bool present;
  final Widget? body;
  final VoidCallback onDone;
  final VoidCallback? onRefuse;

  /// La part du capitaine cachée derrière la bulle.
  static const _overlap = 40.0, _captain = 250.0;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: PopScope(
        // Une demande se refuse aussi avec le retour ; un message se lit.
        canPop: onRefuse != null,
        // Toucher à côté refuse aussi la demande. Sans refus possible (un message), ça ne fait rien.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onRefuse,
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
                      Positioned(left: -14, top: 0, child: _keep(Image.asset('assets/sprites/sailors/marin_capitaine.webp', height: _captain, filterQuality: FilterQuality.medium))),
                      Padding(
                        padding: const EdgeInsets.only(top: _captain - _overlap),
                        child: _keep(Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(22, 36, 22, 18),
                          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(22), border: Border.all(color: Sea.border, width: 4)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(minHeight: body == null ? 96 : 0, maxHeight: 250),
                              child: SingleChildScrollView(child: Text(message, textAlign: TextAlign.center, style: gameText(21, Sea.ink, height: 1.45))),
                            ),
                            ?body,
                            const SizedBox(height: 16),
                            RopeButton(
                                label: button,
                                serif: true,
                                width: double.infinity,
                                height: 58,
                                fontSize: 22,
                                onTap: () {
                                  Feel.play(Sfx.clic);
                                  onDone();
                                }),
                            if (refuse case final no?)
                              TextButton(onPressed: onRefuse, child: Text(no, style: gameText(16, Sea.inkSoft))),
                          ]),
                        )),
                      ),
                      // Qui parle.
                      Positioned(
                        left: 16,
                        top: _captain - _overlap - 18,
                        child: _keep(Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          decoration: BoxDecoration(color: Sea.teal, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Sea.tealShadow, offset: Offset(0, 4))]),
                          child: Text('Snibaw', style: gameText(16, Colors.white)),
                        )),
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
      ),
    );
  }

  /// Un appui sur le capitaine ou sa bulle ne ferme rien.
  static Widget _keep(Widget child) => GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, child: child);
}
