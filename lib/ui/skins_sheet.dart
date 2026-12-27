import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/boat_painter.dart' show BoatArt, RodArt, SailorArt, paintBoatAfloat;
import '../game/feel.dart';
import '../game/hook_painter.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../state/boat_places.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'places_screen.dart';
import 'portrait.dart' show gameText;
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// Un habillage n'est proposé que si son dessin existe.
bool _drawn(BoatSkin s) => s == BoatSkin.classique || (Sprites.boats['skin_${s.name}'] != null && Sprites.boatMarks[s.name] != null);

bool _charDrawn(CharSkin s) => s != CharSkin.marin && Sprites.persos[s.name] != null;

bool _hookDrawn(HookSkin s) => s == HookSkin.classique || Sprites.hooks[s.name] != null;

bool _rodDrawn(RodSkin s) => Sprites.rods[s.name] != null;

/// Nombre d'habillages gagnés et proposés (bateaux, personnages, cannes, hameçons et traînées), sans compter ceux de départ.
(int, int) skinCount(Player p) {
  bool shown(Enum s) => !p.skinHidden(s.name);
  final boats = BoatSkin.values.skip(1).where(_drawn).where(shown), hooks = HookSkin.values.skip(1).where(_hookDrawn).where(shown);
  final trails = TrailSkin.values.where((s) => s != TrailSkin.classique && s != TrailSkin.aucune).where(shown);
  final sailors = CharSkin.values.skip(2).where(_charDrawn).where(shown), rods = RodSkin.values.skip(1).where(_rodDrawn).where(shown);
  return (
    sailors.where(p.charUnlocked).length + rods.where(p.rodUnlocked).length +
    boats.where(p.skinUnlocked).length + hooks.where(p.hookUnlocked).length + trails.where(p.trailUnlocked).length,
    sailors.length + rods.length + boats.length + hooks.length + trails.length,
  );
}

/// Tous les skins au même endroit, bateau ([tab] 0), personnage (1), canne (2), hameçon (3) et traînée (4).
/// La cabine d'essayage : ce qu'on touche se voit en jeu en haut, « Porter » le garde.
Future<void> showSkinsSheet(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  const kinds = ['boat', 'char', 'rod', 'hook', 'trail'];
  // S'il y a un cadenas à ouvrir, on arrive sur son onglet.
  final fresh = player.newSkins;
  if (!fresh.any((s) => s.startsWith('${kinds[tab]}_'))) {
    final i = kinds.indexWhere((k) => fresh.any((s) => s.startsWith('${k}_')));
    if (i >= 0) tab = i;
  }
  return Navigator.of(context).push<void>(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
    pageBuilder: (_, _, _) => _SkinsPage(player: player, tab: tab),
  ));
}

/// Un habillage dans la liste d'un onglet.
class _Skin {
  const _Skin({
    required this.kind,
    required this.name,
    required this.label,
    required this.how,
    required this.progress,
    required this.goal,
    required this.worn,
    required this.wear,
    required this.picture,
  });
  final String kind, name, label, how;
  final int progress, goal;
  final bool worn;
  final VoidCallback wear;
  final Widget Function() picture;

  String get key => '${kind}_$name';
  bool get earned => progress >= goal;
}

class _SkinsPage extends StatefulWidget {
  const _SkinsPage({required this.player, required this.tab});
  final Player player;
  final int tab;

  @override
  State<_SkinsPage> createState() => _SkinsPageState();
}

class _SkinsPageState extends State<_SkinsPage> {
  @override
  void initState() {
    super.initState();
    // Qui peut déplacer les personnages se demande au serveur.
    if (Online.instance.signedIn) BoatPlaces.instance.refresh().ignore();
  }

  late int _tab = widget.tab;

  /// Ce qu'on essaie dans chaque onglet ; sans essai, ce qu'on porte.
  final _tried = <int, String>{};

  /// Le dernier cadenas ouvert : sa case le montre qui saute.
  String? _opened;

  Player get p => widget.player;

  List<_Skin> _skins(int tab) => switch (tab) {
        0 => [
            for (final s in skinsInOrder(BoatSkin.values, boatSkinOrder))
              if (_drawn(s) && !p.skinHidden(s.name))
                _Skin(
                    kind: 'boat',
                    name: s.name,
                    label: s.label,
                    how: s.how,
                    progress: p.skinProgress(s),
                    goal: p.skinGoal(s),
                    worn: p.boatSkin == s,
                    wear: () => p.wearSkin(s),
                    picture: () => BoatArt(s.name, char: p.charSkin.name, rod: p.rodSkin.name)),
          ],
        1 => [
            for (final s in skinsInOrder(CharSkin.values, charSkinOrder))
              if (_charDrawn(s) && !p.skinHidden(s.name))
                _Skin(
                    kind: 'char',
                    name: s.name,
                    label: s.label,
                    how: s.how,
                    progress: p.charProgress(s),
                    goal: p.charGoal(s),
                    worn: p.charSkin == s,
                    wear: () => p.wearChar(s),
                    picture: () => SailorArt(s.name, rod: p.rodSkin.name)),
          ],
        2 => [
            for (final s in RodSkin.values)
              if (_rodDrawn(s) && !p.skinHidden(s.name))
                _Skin(
                    kind: 'rod',
                    name: s.name,
                    label: s.label,
                    how: s.how,
                    progress: p.rodProgress(s),
                    goal: p.rodGoal(s),
                    worn: p.rodSkin == s,
                    wear: () => p.wearRod(s),
                    picture: () => RodArt(s.name)),
          ],
        3 => [
            for (final s in skinsInOrder(HookSkin.values, hookSkinOrder))
              if (_hookDrawn(s) && !p.skinHidden(s.name))
                _Skin(
                    kind: 'hook',
                    name: s.name,
                    label: s.label,
                    how: s.how,
                    progress: p.hookProgress(s),
                    goal: p.hookGoal(s),
                    worn: p.hookSkin == s,
                    wear: () => p.wearHook(s),
                    picture: () => CustomPaint(size: Size.infinite, painter: HookPicture(s.name))),
          ],
        _ => [
            for (final s in skinsInOrder(TrailSkin.values, trailSkinOrder))
              if (!p.skinHidden(s.name))
              _Skin(
                  kind: 'trail',
                  name: s.name,
                  label: s.label,
                  how: s.how,
                  progress: p.trailProgress(s),
                  goal: p.trailGoal(s),
                  worn: p.trailSkin == s,
                  wear: () => p.wearTrail(s),
                  picture: () => CustomPaint(size: Size.infinite, painter: TrailPicture(s.name, p.hookSkin.name))),
          ],
      };

  /// Toucher une case : l'essayer, et ouvrir son cadenas s'il vient d'être gagné.
  void _try(_Skin s) {
    final isNew = p.newSkins.contains(s.key);
    Feel.play(isNew ? Sfx.carte : Sfx.clic);
    setState(() {
      _tried[_tab] = s.name;
      if (isNew) _opened = s.key;
    });
    if (isNew) p.openSkin(s.key);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Sea.cream,
        // Jamais la police de base sur cet écran.
        body: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'serif', color: Sea.ink),
          child: SafeArea(
            child: ListenableBuilder(listenable: Listenable.merge([p, BoatPlaces.instance]), builder: (context, _) => _page(context)),
          ),
        ),
      );

  Widget _page(BuildContext context) {
    final skins = _skins(_tab);
    final tried = _tried[_tab];
    final shown = skins.where((s) => tried == null ? s.worn : s.name == tried).firstOrNull;
    final fresh = p.newSkins;
    // En essai : ce que porterait le joueur avec la case touchée.
    String of(int tab, String worn) => tab == _tab ? (shown?.name ?? worn) : worn;
    final height = (MediaQuery.sizeOf(context).height * 0.31).clamp(170.0, 290.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const BackArrow(onDark: false),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Skins', style: gameText(26, Sea.title)))),
          const SizedBox(width: BackArrow.size),
        ]),
        const SizedBox(height: 4),
        SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(fit: StackFit.expand, children: [
              SkinStage(
                underwater: _tab >= 3,
                boat: of(0, p.boatSkin.name),
                char: of(1, p.charSkin.name),
                rod: of(2, p.rodSkin.name),
                hook: of(3, p.hookSkin.name),
                trail: of(4, p.trailSkin.name),
              ),
              if (shown != null)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 2)),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(shown.label, style: gameText(15, Sea.ink))),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Tabs(
          labels: [tr('Bateau', 'Boat'), tr('Marin', 'Sailor'), tr('Canne', 'Rod'), tr('Hameçon', 'Hook'), tr('Traînée', 'Trail')],
          selected: _tab,
          icons: const ['port', 'crew', 'rod', 'skins', 'tide'],
          badges: [for (final k in const ['boat', 'char', 'rod', 'hook', 'trail']) fresh.any((s) => s.startsWith('${k}_'))],
          onTap: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            key: ValueKey('grid_$_tab'),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 7, crossAxisSpacing: 7, childAspectRatio: 1.08),
            itemCount: skins.length,
            itemBuilder: (_, i) {
              final s = skins[i];
              return _SkinCell(
                key: ValueKey(s.key),
                skin: s,
                chosen: shown?.name == s.name,
                isNew: fresh.contains(s.key),
                opening: _opened == s.key,
                onTap: () => _try(s),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        _condition(shown),
        const SizedBox(height: 8),
        RopeButton(
          label: shown == null
              ? tr('Porter', 'Wear')
              : shown.worn
                  ? tr('Déjà porté', 'Wearing it')
                  : shown.earned
                      ? tr('Porter', 'Wear')
                      : tr('Pas encore gagné', 'Not earned yet'),
          height: 52,
          fontSize: 20,
          onTap: shown == null || shown.worn || !shown.earned
              ? null
              : () {
                  Feel.play(Sfx.carte);
                  if (fresh.contains(shown.key)) p.openSkin(shown.key);
                  shown.wear();
                },
        ),
        // L'administrateur seul : le serveur le dit, et le revérifie à chaque envoi.
        if (BoatPlaces.instance.editor) ...[
          const SizedBox(height: 6),
          RopeButton(
            label: tr('Déplacer les personnages', 'Move the crew'),
            height: 40,
            fontSize: 15,
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => PlacesScreen(boat: of(0, p.boatSkin.name), char: of(1, p.charSkin.name)))),
          ),
        ],
      ]),
    );
  }

  /// Comment on gagne ce qu'on essaie, et où l'on en est.
  Widget _condition(_Skin? s) => Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: Sea.row(0),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(s == null ? tr('Touche un skin pour l\'essayer', 'Tap a skin to try it on') : s.how,
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: gameText(13, Sea.ink)),
          if (s != null && !s.earned) ...[
            const SizedBox(height: 5),
            Row(children: [
              Expanded(child: ProgressLine(value: s.progress / s.goal, color: Sea.coral)),
              const SizedBox(width: 8),
              Text('${shortNumber(s.progress)} / ${shortNumber(s.goal)}', style: gameText(12, Sea.inkSoft)),
            ]),
          ],
        ]),
      );
}

/// Une case de la grille. Grisée sous cadenas tant que le skin n'est pas gagné, dorée quand il reste à ouvrir.
class _SkinCell extends StatelessWidget {
  const _SkinCell({super.key, required this.skin, required this.chosen, required this.isNew, required this.opening, required this.onTap});
  final _Skin skin;
  final bool chosen, isNew, opening;
  final VoidCallback onTap;

  static const _grey = ColorFilter.matrix(<double>[
    0.13, 0.43, 0.04, 0, 20, //
    0.13, 0.43, 0.04, 0, 20,
    0.13, 0.43, 0.04, 0, 20,
    0, 0, 0, 0.7, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    var picture = skin.picture();
    if (!skin.earned) picture = ColorFiltered(colorFilter: _grey, child: picture);
    // Gagné mais pas ouvert : une silhouette, les couleurs viennent avec le toucher.
    if (isNew) picture = ColorFiltered(colorFilter: const ColorFilter.mode(Sea.ink, BlendMode.srcATop), child: picture);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isNew
                  ? const [Color(0xFFFFF1C2), Color(0xFFFFD873)]
                  : skin.earned
                      ? const [Color(0xFFE6FBFD), Color(0xFFA9E4EE)]
                      : const [Color(0xFFEEF4F5), Color(0xFFE2ECEE)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: chosen ? Sea.coral : (isNew ? Sea.rare : Sea.border), width: chosen ? 4 : 2),
        ),
        child: Stack(children: [
          Positioned.fill(child: Padding(padding: const EdgeInsets.all(7), child: picture)),
          if (isNew)
            Center(child: _padlock(Icons.lock_rounded))
          else if (!skin.earned)
            const Center(child: GameIcon('lock', size: 30))
          else if (opening)
            // Le cadenas saute, s'ouvre puis s'efface.
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                builder: (_, t, child) => Opacity(
                  opacity: (1 - (t - 0.6) / 0.4).clamp(0.0, 1.0),
                  child: Transform.scale(scale: 1 + 0.6 * sin(pi * min(1.0, t / 0.6)), child: child),
                ),
                child: _padlock(Icons.lock_open_rounded),
              ),
            ),
          if (skin.worn) const Positioned(right: 3, bottom: 3, child: Icon(Icons.check_circle_rounded, color: Sea.tealShadow, size: 22)),
        ]),
      ),
    );
  }

  Widget _padlock(IconData icon) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.rare, width: 3)),
        child: Icon(icon, color: Sea.rareShadow, size: 24),
      );
}

/// L'aperçu en jeu : le bateau à flot avec son marin, sa canne et sa ligne ; ou, sous l'eau, l'hameçon qui descend
/// en laissant sa traînée.
class SkinStage extends StatefulWidget {
  const SkinStage({super.key, required this.underwater, required this.boat, required this.char, required this.rod, required this.hook, required this.trail});
  final bool underwater;
  final String boat, char, rod, hook, trail;

  @override
  State<SkinStage> createState() => _SkinStageState();
}

class _SkinStageState extends State<SkinStage> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _time = ValueNotifier(0.0);
  HookTrail? _trail;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final t = elapsed.inMicroseconds / 1e6, dt = min(0.05, t - _time.value);
      if (widget.underwater && !_size.isEmpty) {
        if (_trail?.skin != widget.trail) _trail = HookTrail(widget.trail);
        _trail!.update(dt, _StagePainter.hookAt(_size, t), emit: true);
      }
      _time.value = t;
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        _size = box.biggest;
        return RepaintBoundary(child: CustomPaint(size: _size, painter: _StagePainter(this)));
      });
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.state) : super(repaint: state._time);
  final _SkinStageState state;

  /// Sous l'eau, tout est dessiné deux fois plus grand qu'en plongée.
  static const _zoom = 1.7;

  /// Le point de l'hameçon sous l'eau, dans le repère agrandi : il va et vient en bas de l'aperçu.
  static Offset hookAt(Size size, double t) => Offset(size.width / _zoom * (0.5 + 0.22 * sin(t * 1.3)), size.height / _zoom * 0.68);

  @override
  void paint(Canvas canvas, Size size) {
    final w = state.widget, t = state._time.value;
    if (w.underwater) {
      _water(canvas, Offset.zero & size);
      canvas.save();
      canvas.scale(_zoom);
      final hook = hookAt(size, t);
      canvas.drawLine(Offset(size.width / _zoom / 2, -10), hook + const Offset(0, -14), _line);
      // Les bulles de toujours sont dessinées par la plongée elle-même : la traînée de l'aperçu les imite.
      state._trail?.paint(canvas);
      drawHook(canvas, hook, skin: w.hook);
      canvas.restore();
      return;
    }
    final sea = size.height * 0.68;
    final sky = Sprites.bgSurface;
    if (sky != null) {
      paintImage(canvas: canvas, rect: Rect.fromLTWH(0, 0, size.width, sea + 4), image: sky, fit: BoxFit.cover, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium);
    } else {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF8FD3EC));
    }
    _water(canvas, Rect.fromLTRB(0, sea, size.width, size.height));
    final tip = paintBoatAfloat(canvas, w.boat, w.char, Offset(size.width / 2, sea + sin(t * 1.6) * 2), min(size.width * 0.82, size.height * 1.2),
        tilt: sin(t * 1.1) * 0.015, wind: t, rod: w.rod);
    if (tip == null) return;
    final hook = Offset(tip.dx, size.height - 22 + sin(t * 1.6) * 3);
    canvas.drawLine(tip, hook + const Offset(0, -14), _line);
    drawHook(canvas, hook, skin: w.hook);
  }

  static final _line = Paint()
    ..color = const Color(0xCCFFFFFF)
    ..strokeWidth = 1.2;

  static void _water(Canvas canvas, Rect rect) => canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2C8FBB), Color(0xFF0B3F66)])
            .createShader(rect));

  @override
  bool shouldRepaint(_StagePainter old) => true;
}

/// L'hameçon tel qu'en plongée, en deux fois plus grand.
class HookPicture extends CustomPainter {
  const HookPicture(this.skin);
  final String skin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    // L'hameçon fait 46 points de haut : à la taille de sa case, sans jamais en sortir.
    canvas.scale(min(1.8, min(size.height / 52, size.width / 40)));
    drawHook(canvas, const Offset(0, 8), skin: skin);
  }

  @override
  bool shouldRepaint(HookPicture old) => old.skin != skin;
}

/// La traînée derrière l'hameçon porté, sur un fond d'eau pour que les teintes claires se voient.
class TrailPicture extends CustomPainter {
  const TrailPicture(this.skin, this.hook);
  final String skin, hook;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.clipRRect(box);
    canvas.drawRRect(
        box,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1C7FA8), Color(0xFF0B3F66)])
              .createShader(box.outerRect));
    final p = Offset(size.width / 2 - 3, size.height - 20);
    if (skin == 'classique') {
      for (final (x, y, r) in const [(2.0, 30.0, 2.0), (-5.0, 40.0, 2.6), (7.0, 48.0, 3.0), (0.0, 58.0, 3.6)]) {
        canvas.drawCircle(
            p + Offset(x, -y),
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2
              ..color = const Color(0xCCFFFFFF));
      }
    } else if (skin != 'aucune') {
      HookTrail.preview(canvas, skin, p);
    }
    drawHook(canvas, p, skin: hook);
  }

  @override
  bool shouldRepaint(TrailPicture old) => old.skin != skin || old.hook != hook;
}
