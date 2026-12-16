import 'package:material_ui/material_ui.dart';

/// Thème « bord de mer », assorti au bateau du papy : bois, corde, parchemin.
/// Images dans assets/ui (rendues par le fil des maquettes, maquettes-3d/ui.js).
class Sea {
  /// Encre brune pour écrire sur le bois clair et le parchemin.
  static const ink = Color(0xFF4A2E17);
  static const inkSoft = Color(0xFF7A5634);
  static const gold = Color(0xFFFFD166);
}

/// Icône dessinée (pièce, écaille, carte, livre, canne, coffre, étoile).
class GameIcon extends StatelessWidget {
  const GameIcon(this.name, {super.key, this.size = 24});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/ui/icons/$name.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

/// Panneau en planches avec un cadre de bois et des clous (9-slice).
/// [dark] teinte le bois pour y écrire en blanc.
class WoodPanel extends StatelessWidget {
  const WoodPanel({super.key, required this.child, this.padding = const EdgeInsets.all(22), this.dark = false});
  final Widget child;
  final EdgeInsets padding;
  final bool dark;

  static const decoration = BoxDecoration(
    image: DecorationImage(
      image: AssetImage('assets/ui/panel.png'),
      centerSlice: Rect.fromLTRB(64, 64, 448, 448),
      scale: 2.6,
    ),
  );

  static const darkDecoration = BoxDecoration(
    image: DecorationImage(
      image: AssetImage('assets/ui/panel.png'),
      centerSlice: Rect.fromLTRB(64, 64, 448, 448),
      scale: 2.6,
      colorFilter: ColorFilter.mode(Color(0xFF5A4A40), BlendMode.multiply),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: dark ? darkDecoration : decoration, child: Padding(padding: padding, child: child));
}

/// Étiquette en parchemin aux bords brûlés.
class Parchment extends StatelessWidget {
  const Parchment({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 10)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: const BoxDecoration(
          image: DecorationImage(image: AssetImage('assets/ui/label.png'), fit: BoxFit.fill),
        ),
        child: DefaultTextStyle.merge(style: const TextStyle(color: Sea.ink), child: child),
      );
}

/// Planche de bois entourée de corde : le bouton principal.
class RopeButton extends StatelessWidget {
  const RopeButton({super.key, required this.label, required this.onTap, this.icon, this.height = 64, this.fontSize = 20});
  final String label;
  final String? icon;
  final VoidCallback onTap;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height * 0.55),
          decoration: BoxDecoration(
            // La planche garde ses proportions en hauteur ; seul le milieu s'étire en largeur.
            image: DecorationImage(
              image: const AssetImage('assets/ui/button.png'),
              centerSlice: const Rect.fromLTRB(70, 70, 530, 110),
              scale: 180 / height,
            ),
            boxShadow: [BoxShadow(color: const Color(0x55000000), blurRadius: 10, offset: Offset(0, height * 0.08))],
            borderRadius: BorderRadius.circular(height * 0.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[GameIcon(icon!, size: height * 0.5), const SizedBox(width: 8)],
              Text(label,
                  style: TextStyle(color: Sea.ink, fontSize: fontSize, fontWeight: FontWeight.w900, letterSpacing: 0.3)),
            ],
          ),
        ),
      );
}

/// Feuille du bas dans un panneau de bois teinté (canne, bestiaire, cartes, réglages).
Future<T?> showWoodSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  Color? backgroundColor,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    builder: (ctx) => WoodPanel(
      dark: true,
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
      child: builder(ctx),
    ),
  );
}
