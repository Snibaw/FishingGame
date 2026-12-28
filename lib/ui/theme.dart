import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../lang.dart';
import 'anims.dart';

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
  /// Le corail foncé d'un bouton au niveau maximum.
  static const coralMax = Color(0xFFC9604A), coralMaxShadow = Color(0xFFA2452F);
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
            // La police est redite ici : le style d'un bouton remplace celui du thème.
            textStyle: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, fontFamily: fontFamily),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            // Même ombre pleine que les gros boutons.
            backgroundBuilder: (_, states, child) => states.contains(WidgetState.disabled)
                ? child!
                : CustomPaint(painter: const _ButtonEdge(), child: child),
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
/// Bord sombre au bas des boutons, qui suit leurs coins arrondis.
class _ButtonEdge extends CustomPainter {
  const _ButtonEdge();

  @override
  void paint(Canvas canvas, Size size) {
    const r = Radius.circular(14);
    final all = RRect.fromRectAndRadius(Offset.zero & size, r);
    final top = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, size.height - 4), r);
    canvas.save();
    canvas.clipRRect(all);
    canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(top),
        Paint()..color = const Color(0x2E5A1400));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ButtonEdge old) => false;
}

/// Teinte sombre d'une couleur, pour les bords et les bandeaux (le jaune tourne à l'ambre, pas au kaki).
Color deepTint(Color c) {
  final h = HSLColor.fromColor(c);
  return h.withHue(h.hue > 40 && h.hue < 60 ? 30 : h.hue).withLightness(0.29).withSaturation(min(h.saturation, 0.7)).toColor();
}

/// Petite carte à jouer de la couleur d'une rareté : remplace « Commune », « Rare »… là où la place manque.
class CardLogo extends StatelessWidget {
  const CardLogo(this.color, {super.key, this.size = 18, this.symbol = Icons.star_rounded});
  final Color color;
  final double size;

  /// Dessin au centre : étoile par défaut, ancre pour les marins, couronne pour les légendaires.
  final IconData symbol;

  @override
  Widget build(BuildContext context) => Container(
        width: size * 0.74,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * 0.16),
          border: Border.all(color: const Color(0xFF0B2B36), width: max(1.2, size * 0.08)),
        ),
        alignment: Alignment.center,
        child: Icon(symbol, size: size * 0.5, color: const Color(0xEEFFFFFF)),
      );
}

class GameIcon extends StatelessWidget {
  const GameIcon(this.name, {super.key, this.size = 24});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset('assets/ui/icons/$name.webp',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      // Icône pas encore dessinée : une icône Material de secours.
      errorBuilder: (_, _, _) => Icon(_fallback[name] ?? Icons.circle, size: size * 0.85, color: Sea.title));

  static const _fallback = {
    'globe': Icons.public_rounded,
    'exchange': Icons.currency_exchange_rounded,
    'constellation': Icons.auto_awesome_rounded,
    'monument': Icons.account_balance_rounded,
    'aquarium': Icons.water_rounded,
    'paw': Icons.pets_rounded,
    'target': Icons.track_changes_rounded,
    'menu': Icons.menu_rounded,
    'settings': Icons.settings_rounded,
    'lock': Icons.lock_rounded,
    'music': Icons.music_note_rounded,
    'trophy': Icons.emoji_events_rounded,
    'rank_gold': Icons.savings_rounded,
    'rank_depth': Icons.vertical_align_bottom_rounded,
    'rank_dive': Icons.bolt_rounded,
    'rank_species': Icons.menu_book_rounded,
    'rank_size': Icons.straighten_rounded,
    'rank_combo': Icons.whatshot_rounded,
    'rank_level': Icons.trending_up_rounded,
    'rank_boss': Icons.shield_rounded,
    'rank_gauntlet': Icons.local_fire_department_rounded,
    'rank_worlds': Icons.public_rounded,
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

/// Barre de progression arrondie, la même dans tous les menus.
class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.value, this.color = Sea.teal, this.height = 9});
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0).toDouble(),
          minHeight: height,
          color: color,
          backgroundColor: Sea.barBack,
          borderRadius: BorderRadius.circular(height / 2),
        ),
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
    this.textColor = Colors.white,
    this.off = const Color(0xFFAFC3C7),
    this.offShadow = const Color(0xFF8CA4A9),
  }) : labelLift = 0;

  /// Couleurs du bouton inactif.
  final Color off, offShadow;
  final String label;
  final String? icon;

  /// Élément après le texte (par exemple un prix).
  final Widget? trailing;

  /// Null : bouton inactif.
  final VoidCallback? onTap;
  final double height;
  final double fontSize;
  final Color color, shadow, textColor;
  final bool serif;
  final double? width;

  /// Remonte le texte (place pour une barre incrustée en bas du bouton).
  final double labelLift;

  /// Variante turquoise du gros bouton « Pêcher ».
  const RopeButton.fish({super.key, required this.label, required this.onTap, this.height = 76, this.fontSize = 34, this.width = 172, this.labelLift = 0})
      : icon = null,
        trailing = null,
        textColor = Colors.white,
        color = Sea.teal,
        shadow = Sea.tealShadow,
        off = const Color(0xFFAFC3C7),
        offShadow = const Color(0xFF8CA4A9),
        serif = true;

  @override
  Widget build(BuildContext context) {
    final r = height * 0.3;
    // Inactif : gris, comme tous les boutons qu'on ne peut pas toucher.
    final color = onTap == null ? off : this.color;
    final shadow = onTap == null ? offShadow : this.shadow;
    final lift = height * 0.08;
    return Squish.pressed(
      enabled: onTap != null,
      ring: true,
      builder: (down) => GestureDetector(
      onTap: onTap,
      // L'ombre épouse le bouton (sans largeur imposée, il prend la taille de son texte).
      // Appuyé, le dessus descend sur son ombre.
      child: Padding(
        padding: EdgeInsets.only(top: down ? lift : 0),
        child: Container(
        width: width,
        padding: EdgeInsets.only(bottom: down ? 0 : lift),
        decoration: BoxDecoration(color: shadow, borderRadius: BorderRadius.circular(r)),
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
                        color: onTap == null ? Colors.white : textColor,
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
      ),
      ),
    );
  }
}

/// Le bouton d'achat quand il n'y a plus rien à acheter : il reste en place, corail foncé, et ne se touche plus.
class MaxButton extends StatelessWidget {
  const MaxButton({super.key, this.height = 48, this.width = double.infinity, this.label});
  final double height, width;

  /// Par défaut « Niveau max ».
  final String? label;

  @override
  Widget build(BuildContext context) => RopeButton(
        label: label ?? tr('Niveau max', 'Max level'),
        width: width,
        height: height,
        fontSize: (height * 0.36).clamp(14.0, 20.0),
        off: Sea.coralMax,
        offShadow: Sea.coralMaxShadow,
        onTap: null,
      );
}

/// Feuille du bas dans un panneau de bois teinté (canne, bestiaire, cartes, réglages).
/// [wallet] : les monnaies passent devant le voile noir, seulement dans un menu où l'on en dépense ou en gagne.
/// Sinon elles restent à leur place, assombries comme le reste de l'écran.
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
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  final theme = Theme.of(context);
  return navigator.push(_WoodSheetRoute<T>(
    wallet: shown,
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierLabel: localizations.scrimLabel,
    barrierOnTapHint: localizations.scrimOnTapHint(localizations.bottomSheetLabel),
    modalBarrierColor: theme.bottomSheetTheme.modalBarrierColor ?? theme.colorScheme.scrim.withValues(alpha: 0.32),
    // Toujours limité à l'écran : un petit menu trop haut (petit téléphone) défile au lieu de déborder.
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    // Le haut de l'écran reste libre pour les monnaies.
    constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height - MediaQuery.paddingOf(context).top - (shown ? 46 : 0)),
    // Le bord transparent autour du panneau ferme aussi, comme le reste de l'écran.
    builder: (ctx) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: isDismissible ? () => Navigator.maybePop(ctx) : null,
      child: ClosablePanel(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
          child: isScrollControlled ? builder(ctx) : SingleChildScrollView(child: builder(ctx)),
        ),
      ),
    ),
  ));
}

/// Feuille du bas qui, avec [wallet], pose les monnaies juste au-dessus de son voile noir : un menu ouvert
/// ensuite les recouvre avec le sien.
class _WoodSheetRoute<T> extends ModalBottomSheetRoute<T> {
  _WoodSheetRoute({
    required this.wallet,
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.modalBarrierColor,
    super.isDismissible,
    super.enableDrag,
    super.backgroundColor,
    super.constraints,
  });

  final bool wallet;

  @override
  Widget buildModalBarrier() {
    final barrier = super.buildModalBarrier();
    return wallet ? Stack(fit: StackFit.expand, children: [barrier, const WalletLayer()]) : barrier;
  }
}

/// Flèche de retour des pages plein écran : toujours en haut à gauche, comme la croix des fenêtres.
/// Un petit trait dans un rond très léger ; la zone à toucher reste bien plus grande que le dessin.
class BackArrow extends StatelessWidget {
  const BackArrow({super.key, this.onTap, this.onDark = true});

  /// Par défaut : fermer la page.
  final VoidCallback? onTap;

  /// Sur un décor ou sur la mer (blanc), sinon sur un fond crème (turquoise).
  final bool onDark;

  static const size = 48.0;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('Retour', 'Back'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Feel.play(Sfx.clic);
            onTap == null ? Navigator.pop(context) : onTap!();
          },
          child: SizedBox.square(dimension: size, child: Center(child: _SoftRound(arrow: true, onDark: onDark))),
        ),
      );
}

/// La petite croix des fenêtres (le dessin seul).
class CrossDot extends StatelessWidget {
  const CrossDot({super.key, this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) => _SoftRound(arrow: false, onDark: onDark);
}

/// Le rond très léger de la flèche et de la croix.
class _SoftRound extends StatelessWidget {
  const _SoftRound({required this.arrow, required this.onDark});
  final bool arrow, onDark;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // Sur le crème, la teinte est mélangée au fond : ce qui défile dessous ne traverse pas.
          color: onDark ? const Color(0x4D052338) : Color.alphaBlend(Sea.title.withValues(alpha: 0.12), Sea.cream),
        ),
        child: CustomPaint(painter: _Glyph(arrow: arrow, color: onDark ? Colors.white : Sea.title)),
      );
}

class _Glyph extends CustomPainter {
  const _Glyph({required this.arrow, required this.color});
  final bool arrow;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = arrow ? 3.4 : 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (arrow) {
      canvas.drawPath(
          Path()
            ..moveTo(c.dx + 2.5, c.dy - 6)
            ..lineTo(c.dx - 3.5, c.dy)
            ..lineTo(c.dx + 2.5, c.dy + 6),
          pen);
    } else {
      canvas.drawLine(c + const Offset(-5, -5), c + const Offset(5, 5), pen);
      canvas.drawLine(c + const Offset(5, -5), c + const Offset(-5, 5), pen);
    }
  }

  @override
  bool shouldRepaint(_Glyph old) => old.arrow != arrow || old.color != color;
}

/// Titre d'une fenêtre : centré, avec la place de la croix de chaque côté. Un titre long rétrécit au lieu de
/// passer dessous.
class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key, this.style = Sea.titleStyle});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: style)),
      );
}

/// Un panneau et sa croix, dans le coin en haut à gauche.
class ClosablePanel extends StatelessWidget {
  const ClosablePanel({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(8, 16, 8, 0), this.onDark = false});
  final Widget child;

  /// Place autour du panneau.
  final EdgeInsets padding;

  /// Le contenu est sombre : la croix est blanche.
  final bool onDark;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Padding(
          padding: padding,
          // Un toucher dans le panneau, même entre deux boutons, ne le ferme pas.
          child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: () {}, child: child),
        ),
        Positioned(
          left: padding.left + 2,
          top: padding.top + 2,
          child: Semantics(
            button: true,
            label: tr('Fermer', 'Close'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Feel.play(Sfx.clic);
                Navigator.maybePop(context);
              },
              child: SizedBox.square(dimension: 46, child: Center(child: CrossDot(onDark: onDark))),
            ),
          ),
        ),
      ]);
}

/// Bouton d'achat qui achète en rafale tant que le doigt reste posé.
class HoldToRepeat extends StatefulWidget {
  const HoldToRepeat({super.key, required this.can, required this.act, required this.builder, this.stage, this.tap});

  /// Encore possible maintenant ? Relu avant chaque achat.
  final bool Function() can;
  final VoidCallback act;

  /// Ce que fait un toucher simple, s'il diffère d'un achat de la rafale (par défaut [act]).
  final VoidCallback? tap;

  /// Palier en cours (la canne : avant ou dans la surcharge). La rafale s'arrête quand il change ; un nouvel appui
  /// long repart de ce palier.
  final Object Function()? stage;

  /// Dessine le bouton avec l'action à lui donner (null : bouton grisé).
  final Widget Function(VoidCallback? onTap) builder;

  @override
  State<HoldToRepeat> createState() => _HoldToRepeatState();
}

class _HoldToRepeatState extends State<HoldToRepeat> {
  Timer? _timer;
  Offset _from = Offset.zero;

  /// La rafale a déjà acheté : le relâchement ne doit pas acheter une fois de plus.
  bool _held = false;

  /// Le palier au moment où le doigt s'est posé.
  Object? _stage;

  bool get _more => widget.can() && widget.stage?.call() == _stage;

  void _down(PointerDownEvent e) {
    _stop();
    _held = false;
    _from = e.position;
    _stage = widget.stage?.call();
    if (!_more) return;
    _timer = Timer(const Duration(milliseconds: 350), () {
      _held = true;
      _again();
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _again());
    });
  }

  void _again() => _more ? widget.act() : _stop();

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _tap() {
    if (!_held && widget.can()) (widget.tap ?? widget.act)();
    _held = false;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: _down,
        // Le doigt glisse : il fait défiler le menu, il n'achète pas.
        onPointerMove: (e) => (e.position - _from).distance > 18 ? _stop() : null,
        onPointerUp: (_) => _stop(),
        onPointerCancel: (_) => _stop(),
        child: widget.builder(widget.can() ? _tap : null),
      );
}

/// Texte dans une case de taille fixe : s'il est trop long, il rapetisse au lieu de passer à la ligne et de faire
/// grandir la case (un bouton ne doit jamais bouger sous le doigt). La hauteur est toujours celle de [lines] lignes.
class FitText extends StatelessWidget {
  const FitText(this.text, {super.key, this.style, this.lines = 1, this.align = TextAlign.start})
      : span = null;
  const FitText.rich(InlineSpan this.span, {super.key, this.style, this.lines = 1, this.align = TextAlign.start})
      : text = null;
  final String? text;
  final InlineSpan? span;
  final TextStyle? style;
  final int lines;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final size = base.fontSize ?? 14;
    final content = span ?? TextSpan(text: text);
    final height = (scaler.scale(size) * (base.height ?? 1.25) * lines).ceilToDouble();
    final side = align == TextAlign.center ? Alignment.center : Alignment.centerLeft;
    return SizedBox(
      height: height,
      child: lines == 1
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: side,
              child: Text.rich(content, style: style, textAlign: align, maxLines: 1, softWrap: false),
            )
          // Plusieurs lignes : la police diminue jusqu'à ce que tout tienne.
          : LayoutBuilder(builder: (context, box) {
              var f = 1.0;
              while (f > 0.6) {
                final painter = TextPainter(
                  text: TextSpan(style: base, children: [content]),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.linear(scaler.scale(size) / size * f),
                  maxLines: lines,
                )..layout(maxWidth: box.maxWidth);
                final fits = !painter.didExceedMaxLines && painter.height <= height;
                painter.dispose();
                if (fits) break;
                f -= 0.05;
              }
              return Align(
                alignment: side,
                child: Text.rich(content,
                    style: style,
                    textAlign: align,
                    maxLines: lines,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.linear(scaler.scale(size) / size * f)),
              );
            }),
    );
  }
}

/// Contenu défilant d'un grand menu. Il s'ouvre à sa taille finale : faire défiler ne le redimensionne jamais
/// (sinon tout est recalculé à chaque image). Tirer vers le bas le referme.
class TallSheet extends StatelessWidget {
  const TallSheet({super.key, required this.builder});
  final ScrollableWidgetBuilder builder;

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 1,
        maxChildSize: 1,
        minChildSize: 0.5,
        snap: true,
        builder: builder,
      );
}

/// Les trois monnaies du joueur, branchées une fois par l'accueil (le thème ne connaît pas le joueur).
class Wallet {
  static Listenable? listenable;
  static (num gold, int scales, int pearls) Function()? read;
  static int Function()? readNacre;

  /// La place des monnaies sur l'accueil : les menus posent les leurs exactement là.
  static final slot = GlobalKey();

  /// Gains en vol, pas encore arrivés dans les compteurs (ils montent quand les pièces arrivent).
  static final pending = ValueNotifier<Map<String, num>>(const {});

  /// Compteurs de l'accueil (or, écailles, perles, nacre noir) et barre d'XP : les cibles des pièces qui volent.
  static final Map<String, GlobalKey> targets = {
    'coin': GlobalKey(),
    'scale': GlobalKey(),
    'pearl': GlobalKey(),
    'black_nacre': GlobalKey(),
    'xp': GlobalKey(),
  };

  static void hold(Map<String, num> gains) {
    final m = {...pending.value};
    gains.forEach((k, v) {
      if (v > 0) m[k] = (m[k] ?? 0) + v;
    });
    pending.value = m;
  }

  static void _land(String k, num v) {
    final m = {...pending.value};
    m[k] = max(0, (m[k] ?? 0) - v);
    pending.value = m;
  }

  /// Fait voler les gains de [from] (un point de l'écran) vers leurs compteurs, avec « +X ».
  /// Les montants doivent avoir été mis de côté avec [hold] (sinon les compteurs sont déjà à jour).
  /// Gains gardés en attente qui arrivent sans animation (écran déjà fermé).
  static void release(Map<String, num> gains) => gains.forEach(_land);

  static void fly(BuildContext context, Offset from, Map<String, num> gains) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      gains.forEach(_land);
      return;
    }
    final box = overlay.context.findRenderObject() as RenderBox?;
    final targets = <String, Offset>{};
    for (final k in gains.keys) {
      final rb = Wallet.targets[k]?.currentContext?.findRenderObject() as RenderBox?;
      if (rb != null && rb.hasSize && box != null) {
        targets[k] = box.globalToLocal(rb.localToGlobal(Offset(k == 'xp' ? rb.size.width * 0.5 : 14, rb.size.height / 2)));
      }
    }
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _GainFlight(
        from: box == null ? from : box.globalToLocal(from),
        gains: {for (final e in gains.entries) if (e.value > 0) e.key: e.value},
        targets: targets,
        onDone: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }
}

class _GainFlight extends StatefulWidget {
  const _GainFlight({required this.from, required this.gains, required this.targets, required this.onDone});
  final Offset from;
  final Map<String, num> gains;
  final Map<String, Offset> targets;
  final VoidCallback onDone;

  @override
  State<_GainFlight> createState() => _GainFlightState();
}

class _GainFlightState extends State<_GainFlight> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))..forward();
  final _rng = Random();
  late final List<(String, double, Offset)> _bits = [
    // Une pièce = (monnaie, retard, écart de départ).
    for (final e in widget.gains.entries)
      for (var i = 0; i < min(10, max(3, (log(e.value + 1) * 2).round())); i++)
        (e.key, i * 0.04 + widget.gains.keys.toList().indexOf(e.key) * 0.08,
            Offset(_rng.nextDouble() * 60 - 30, _rng.nextDouble() * 40 - 20)),
  ];
  final Map<String, int> _landed = {};

  @override
  void initState() {
    super.initState();
    _c.addListener(_tick);
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        // Ce qui reste arrive d'un coup.
        widget.gains.forEach((k, v) => Wallet._land(k, v - (_landed[k] ?? 0)));
        widget.onDone();
      }
    });
  }

  void _tick() {
    final t = _c.value * 1.9;
    for (final k in widget.gains.keys) {
      final mine = _bits.where((b) => b.$1 == k).toList();
      final arrived = mine.where((b) => t >= b.$2 + 0.75).length;
      final should = (widget.gains[k]! * arrived / mine.length).round();
      final done = _landed[k] ?? 0;
      if (should > done) {
        Wallet._land(k, should - done);
        _landed[k] = should;
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * 1.9;
          final children = <Widget>[];
          for (final (k, delay, spread) in _bits) {
            final to = widget.targets[k];
            if (to == null) continue;
            final u = ((t - delay) / 0.75).clamp(0.0, 1.0);
            if (u <= 0 || u >= 1) continue;
            final e = Curves.easeInCubic.transform(u);
            final start = widget.from + spread * Curves.easeOut.transform((u * 4).clamp(0.0, 1.0));
            // Petite courbe : elles montent d'abord un peu, puis filent vers le compteur.
            final mid = Offset((start.dx + to.dx) / 2 + 40, min(start.dy, to.dy) - 40);
            final p = Offset.lerp(Offset.lerp(start, mid, e)!, Offset.lerp(mid, to, e)!, e)!;
            children.add(Positioned(left: p.dx - 13, top: p.dy - 13, child: GameIcon(k, size: 26)));
          }
          // « +X » près de chaque compteur, quand les premières pièces arrivent.
          for (final e in widget.gains.entries) {
            final to = widget.targets[e.key];
            if (to == null) continue;
            final first = _bits.firstWhere((b) => b.$1 == e.key).$2 + 0.75;
            final a = ((t - first) / 0.2).clamp(0.0, 1.0) * (1 - ((t - 1.6) / 0.3).clamp(0.0, 1.0));
            if (a <= 0) continue;
            // Pastille de la couleur de la monnaie, avec son icône : bien lisible par-dessus tout.
            final (fill, edge) = switch (e.key) {
              'coin' => (const Color(0xFFFFC93C), const Color(0xFFC98A00)),
              'scale' => (const Color(0xFF2EC9C0), const Color(0xFF0E8C84)),
              'pearl' => (const Color(0xFFB98CF0), const Color(0xFF7A4DB8)),
              _ => (const Color(0xFF5BC0F8), const Color(0xFF1F7FC0)),
            };
            children.add(Positioned(
              left: to.dx - 12,
              top: to.dy + 20 + 8 * (1 - a),
              child: Opacity(
                opacity: a,
                child: Transform.scale(
                  scale: 0.8 + 0.2 * Curves.easeOutBack.transform(a),
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(3, 2, 8, 2),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [BoxShadow(color: edge, offset: const Offset(0, 3)), const BoxShadow(color: Color(0x44000000), blurRadius: 6, offset: Offset(0, 3))],
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      GameIcon(e.key, size: 17),
                      const SizedBox(width: 3),
                      Text(
                        e.key == 'xp' ? '+${shortNumber(e.value)} XP' : '+${shortNumber(e.value)}',
                        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                          color: Colors.white,
                          decoration: TextDecoration.none,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                          shadows: [Shadow(color: edge, offset: const Offset(0, 1.5)), Shadow(color: edge, blurRadius: 2)],
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ));
          }
          return Stack(children: children);
        },
      ),
    );
  }
}

/// Les monnaies d'un menu où l'on peut les utiliser : posées exactement sur celles de l'accueil, à la même
/// taille quel que soit l'écran. À mettre dans un [Stack] qui couvre tout l'écran.
class WalletLayer extends StatelessWidget {
  const WalletLayer({super.key});

  @override
  Widget build(BuildContext context) {
    if (Wallet.read == null) return const SizedBox.shrink();
    // La place des monnaies de l'accueil, et la taille qu'elle prend à l'écran : sur un petit téléphone,
    // l'accueil est réduit.
    var place = Rect.fromLTWH(16, MediaQuery.paddingOf(context).top + 12, MediaQuery.sizeOf(context).width - 32, 34);
    var size = place.size;
    final rb = Wallet.slot.currentContext?.findRenderObject() as RenderBox?;
    final ob = Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (rb != null && rb.attached && rb.hasSize && ob != null) {
      Offset at(Offset p) => ob.globalToLocal(rb.localToGlobal(p));
      place = Rect.fromPoints(at(Offset.zero), at(rb.size.bottomRight(Offset.zero)));
      size = rb.size;
    }
    return Positioned.fromRect(
      rect: place,
      // Toucher les monnaies, c'est toucher à côté du menu : elles laissent passer le doigt.
      child: IgnorePointer(
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox.fromSize(
            size: size,
            child: const Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: Material(type: MaterialType.transparency, child: WalletRow())),
            ),
          ),
        ),
      ),
    );
  }
}

/// Les monnaies de l'accueil.
class HomeWallet extends StatelessWidget {
  const HomeWallet({super.key, this.onTap});

  /// Toucher une monnaie ouvre sa fiche.
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) => Align(
        key: Wallet.slot,
        alignment: Alignment.centerLeft,
        child: FittedBox(fit: BoxFit.scaleDown, child: WalletRow(targets: true, onTap: onTap)),
      );
}

/// Or, écailles et perles, toujours à la même taille.
class WalletRow extends StatelessWidget {
  const WalletRow({super.key, this.targets = false, this.onTap});

  final ValueChanged<String>? onTap;

  /// La rangée de l'accueil : c'est vers elle que volent les pièces gagnées.
  final bool targets;

  @override
  Widget build(BuildContext context) {
    final l = Listenable.merge([?Wallet.listenable, Wallet.pending]);
    return ListenableBuilder(
      listenable: l,
      builder: (_, _) {
        final (g, sc, p) = Wallet.read!();
        final nacre = Wallet.readNacre?.call() ?? 0;
        final pend = Wallet.pending.value;
        final showNacre = nacre > 0;
        Widget pill(String icon, num v) {
          final Widget coin = CurrencyPill(
              key: targets ? Wallet.targets[icon] : null,
              icon: icon,
              text: shortNumber(max(0, v - (pend[icon] ?? 0))),
              compact: showNacre);
          return onTap == null ? coin : GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onTap!(icon), child: coin);
        }

        return Row(mainAxisSize: MainAxisSize.min, children: [
          pill('coin', g),
          SizedBox(width: showNacre ? 4 : 6),
          pill('scale', sc),
          SizedBox(width: showNacre ? 4 : 6),
          pill('pearl', p),
          if (showNacre) ...[
            const SizedBox(width: 4),
            pill('black_nacre', nacre),
          ],
        ]);
      },
    );
  }
}

/// Compteur sur une étiquette en parchemin (or, écailles, perles, nacre noir).
class CurrencyPill extends StatelessWidget {
  const CurrencyPill({super.key, required this.icon, required this.text, this.compact = false});

  final String icon;
  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Parchment(
      padding: EdgeInsets.fromLTRB(compact ? 4 : 5, 4, compact ? 7 : 10, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIcon(icon, size: compact ? 20 : 24),
          SizedBox(width: compact ? 3 : 4),
          Text(text, style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: compact ? 13 : 15)),
        ],
      ),
    );
  }
}

/// Nombre court pour les compteurs : 950, 12,4k, 3,2M, 4,5Md, 1,2T, 8Qa, 3Qi, Sx, Sp, Oc, No, Dc, puis 1,2e36.
String shortNumber(num n) {
  String f(double v, String u) {
    final t = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
    return '${t.dec}$u';
  }

  final abs = n.abs().toDouble();
  final sign = n < 0 ? '-' : '';
  if (!abs.isFinite) return '${sign}∞';
  if (abs >= 1e36) return '$sign${abs.toStringAsExponential(1).replaceAll('+', '').dec}';
  if (abs >= 1e33) return '$sign${f(abs / 1e33, 'Dc')}';
  if (abs >= 1e30) return '$sign${f(abs / 1e30, 'No')}';
  if (abs >= 1e27) return '$sign${f(abs / 1e27, 'Oc')}';
  if (abs >= 1e24) return '$sign${f(abs / 1e24, 'Sp')}';
  if (abs >= 1e21) return '$sign${f(abs / 1e21, 'Sx')}';
  if (abs >= 1e18) return '$sign${f(abs / 1e18, 'Qi')}';
  if (abs >= 1e15) return '$sign${f(abs / 1e15, 'Qa')}';
  if (abs >= 1e12) return '$sign${f(abs / 1e12, 'T')}';
  if (abs >= 1e9) return tr('$sign${f(abs / 1e9, 'Md')}', '$sign${f(abs / 1e9, 'B')}');
  if (abs >= 1e6) return '$sign${f(abs / 1e6, 'M')}';
  if (abs >= 10000) return '$sign${f(abs / 1000, 'k')}';
  return '${n.round()}';
}
