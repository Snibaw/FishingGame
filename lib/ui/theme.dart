import 'package:material_ui/material_ui.dart';

/// Thème « lagon » : formes douces de « Sable et corail », couleurs de « Lagon clair »
/// (maquettes-ui/style-final/LISEZMOI.md). Panneaux crème bordés de turquoise, boutons corail.
class Sea {
  /// Texte courant, bleu-vert très sombre.
  static const ink = Color(0xFF123C4C);
  static const inkSoft = Color(0xFF4F7380);
  static const inkFaint = Color(0x66123C4C);
  static const gold = Color(0xFFFFD166);

  static const cream = Color(0xFFFFFDF7);
  static const border = Color(0xFF8FDCD3);
  static const title = Color(0xFF0F8EA0);
  static const subtitle = Color(0xFF4AA8B4);
  static const rowA = Color(0xFFF0FBFB), rowABorder = Color(0xFFD4F1EE);
  static const rowB = Color(0xFFFFF6EF), rowBBorder = Color(0xFFFFE0D2);
  static const coral = Color(0xFFFF7A59), coralShadow = Color(0xFFE0573A);
  static const teal = Color(0xFF20C3B5), tealShadow = Color(0xFF11998D);
  static const rare = Color(0xFFF2A81D), rareShadow = Color(0xFFCF8806);
  static const barBack = Color(0xFFD7EEF0);

  /// Titre serif des panneaux.
  static const titleStyle = TextStyle(color: title, fontSize: 26, fontWeight: FontWeight.w900, fontFamily: 'serif');

  /// Thème Material de l'appli : boutons corail, cartes en lignes claires, dialogues crème.
  static ThemeData materialTheme({String? fontFamily}) => ThemeData(
        useMaterial3: true,
        fontFamily: fontFamily,
        colorScheme: ColorScheme.fromSeed(seedColor: teal, brightness: Brightness.light, primary: title, surface: cream),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: coral,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE3D9D2),
            disabledForegroundColor: inkSoft,
            textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: title)),
        cardTheme: CardThemeData(
          color: rowA,
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: rowABorder, width: 2)),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: cream,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: border, width: 3)),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : inkSoft),
          trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? teal : barBack),
        ),
      );

  /// Ligne de liste (alternance turquoise pâle / pêche pâle).
  static BoxDecoration row(int i, {bool rare = false}) => BoxDecoration(
        color: rare ? null : (i.isEven ? rowA : rowB),
        gradient: rare ? const LinearGradient(colors: [Color(0xFFFFF3C9), Color(0xFFFFE7D6)]) : null,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: rare ? const Color(0xFFF2C24E) : (i.isEven ? rowABorder : rowBBorder), width: 2),
      );
}

/// Icône dessinée (pièce, écaille, carte, livre, canne, coffre, étoile).
class GameIcon extends StatelessWidget {
  const GameIcon(this.name, {super.key, this.size = 24});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset('assets/ui/icons/$name.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      // Icône pas encore dessinée : une icône Material de secours.
      errorBuilder: (_, _, _) => Icon(_fallback[name] ?? Icons.circle, size: size * 0.85, color: Sea.title));

  static const _fallback = {
    'trophy': Icons.emoji_events_rounded,
    'rank_gold': Icons.savings_rounded,
    'rank_depth': Icons.vertical_align_bottom_rounded,
    'rank_dive': Icons.bolt_rounded,
    'rank_species': Icons.menu_book_rounded,
    'rank_size': Icons.straighten_rounded,
    'rank_combo': Icons.whatshot_rounded,
  };
}

/// Panneau crème au liseré blanc et au contour turquoise.
class WoodPanel extends StatelessWidget {
  const WoodPanel({super.key, required this.child, this.padding = const EdgeInsets.all(22), this.dark = false});
  final Widget child;
  final EdgeInsets padding;

  /// Gardé pour compatibilité : le panneau est toujours clair.
  final bool dark;

  static final decoration = BoxDecoration(
    color: Sea.cream,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: Sea.border, width: 3),
    boxShadow: const [BoxShadow(color: Color(0x47003250), blurRadius: 24, offset: Offset(0, 12))],
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: decoration,
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(style: const TextStyle(color: Sea.ink), child: child),
          ),
        ),
      );
}

/// Pastille crème bordée de turquoise (monnaies, bulles d'info).
class Parchment extends StatelessWidget {
  const Parchment({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 10)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: Sea.cream,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Sea.border, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x33003250), blurRadius: 10, offset: Offset(0, 4))],
        ),
        child: DefaultTextStyle.merge(style: const TextStyle(color: Sea.ink), child: child),
      );
}

/// Bouton plat corail (ou turquoise pour « Pêcher ») avec une ombre pleine dessous.
class RopeButton extends StatelessWidget {
  const RopeButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 64,
    this.fontSize = 20,
    this.color = Sea.coral,
    this.shadow = Sea.coralShadow,
    this.serif = false,
    this.width,
    this.trailing,
  }) : labelLift = 0;
  final String label;
  final String? icon;

  /// Élément après le texte (par exemple un prix).
  final Widget? trailing;

  /// Null : bouton inactif.
  final VoidCallback? onTap;
  final double height;
  final double fontSize;
  final Color color, shadow;
  final bool serif;
  final double? width;

  /// Remonte le texte (place pour une barre incrustée en bas du bouton).
  final double labelLift;

  /// Variante turquoise du gros bouton « Pêcher ».
  const RopeButton.fish({super.key, required this.label, required this.onTap, this.height = 76, this.fontSize = 34, this.width = 172, this.labelLift = 0})
      : icon = null,
        trailing = null,
        color = Sea.teal,
        shadow = Sea.tealShadow,
        serif = true;

  @override
  Widget build(BuildContext context) {
    final r = height * 0.3;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: height + height * 0.08,
        width: width,
        decoration: BoxDecoration(color: shadow, borderRadius: BorderRadius.circular(r)),
        alignment: Alignment.topCenter,
        child: Container(
          height: height,
          width: width,
          padding: EdgeInsets.fromLTRB(height * 0.4, 0, height * 0.4, labelLift),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(r)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[GameIcon(icon!, size: height * 0.5), const SizedBox(width: 8)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: fontSize,
                        fontWeight: FontWeight.w900,
                        letterSpacing: serif ? 1.5 : 0.3,
                        fontFamily: serif ? 'serif' : null,
                      )),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Feuille du bas dans un panneau de bois teinté (canne, bestiaire, cartes, réglages).
Future<T?> showWoodSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  Color? backgroundColor,
  bool isDismissible = true,
  bool enableDrag = true,
  bool wallet = true,
}) {
  final shown = wallet && Wallet.read != null;
  final route = showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    // Le haut de l'écran reste libre pour les monnaies.
    constraints: shown
        ? BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).top - 62)
        : null,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
        child: builder(ctx),
      ),
    ),
  );
  return shown ? withWallet(context, route) : route;
}

/// Les trois monnaies du joueur, branchées une fois par l'accueil (le thème ne connaît pas le joueur).
class Wallet {
  static Listenable? listenable;
  static (int gold, int scales, int pearls) Function()? read;
}

/// Affiche les trois monnaies en haut de l'écran, par-dessus un menu, tant que [route] est ouvert.
Future<T> withWallet<T>(BuildContext context, Future<T> route) {
  if (Wallet.read == null) return route;
  final entry = OverlayEntry(builder: (_) => const _WalletOverlay());
  Overlay.of(context).insert(entry);
  return route.whenComplete(entry.remove);
}

class _WalletOverlay extends StatelessWidget {
  const _WalletOverlay();

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      top: MediaQuery.paddingOf(context).top + 12,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        builder: (_, a, child) => Opacity(opacity: a, child: child),
        child: Material(type: MaterialType.transparency, child: WalletRow()),
      ),
    );
  }
}

/// Or, écailles et perles, toujours à la même taille.
class WalletRow extends StatelessWidget {
  const WalletRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l = Wallet.listenable;
    Widget row() {
      final (g, sc, p) = Wallet.read!();
      return Row(mainAxisSize: MainAxisSize.min, children: [
        CurrencyPill(icon: 'coin', text: shortNumber(g)),
        const SizedBox(width: 6),
        CurrencyPill(icon: 'scale', text: shortNumber(sc)),
        const SizedBox(width: 6),
        CurrencyPill(icon: 'pearl', text: shortNumber(p)),
      ]);
    }

    return l == null ? row() : ListenableBuilder(listenable: l, builder: (_, _) => row());
  }
}

/// Compteur sur une étiquette en parchemin (or, écailles, perles).
class CurrencyPill extends StatelessWidget {
  const CurrencyPill({super.key, required this.icon, required this.text});

  final String icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Parchment(
      padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIcon(icon, size: 24),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
        ],
      ),
    );
  }
}

/// Nombre court pour les compteurs : 950, 12,4k, 3,2M.
String shortNumber(int n) {
  String f(double v, String u) {
    final t = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
    return '${t.replaceAll('.', ',')}$u';
  }

  if (n >= 1000000) return f(n / 1000000, 'M');
  if (n >= 10000) return f(n / 1000, 'k');
  return '$n';
}
