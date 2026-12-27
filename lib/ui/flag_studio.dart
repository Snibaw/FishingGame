import 'package:material_ui/material_ui.dart';

import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../lang.dart';
import '../state/crew.dart';
import 'account_sheet.dart';
import 'theme.dart';

/// Le fanion en grand. S'il est dessiné à la main, on peut le signaler, comme un message du chat.
/// [owner] : le joueur dont on regarde le profil ; absent, c'est le fanion de mon équipage.
Future<void> showFlag(BuildContext context, CrewFlag flag, {String? owner}) async {
  Feel.light();
  final report = await showPanel<bool>(
      context,
      (d) => [
            FlagPicture(flag, width: 250),
            const SizedBox(height: 14),
            if (flag.drawing != null) ...[
              RopeButton(label: tr('Signaler ce fanion', 'Report this pennant'), width: 250, height: 50, fontSize: 17, onTap: () => Navigator.pop(d, true)),
              const SizedBox(height: 4),
            ],
            TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Fermer', 'Close'), style: panelText)),
          ]);
  if (report != true || !context.mounted) return;
  if (await tryOnline(context, () => Crew.instance.reportFlag(owner)) && context.mounted) {
    await tell(context, tr('Fanion signalé', 'Pennant reported'), tr('Merci, il sera regardé.', 'Thanks, it will be reviewed.'));
  }
}

/// L'atelier où le chef dessine le fanion au doigt.
Future<void> designFlag(BuildContext context, Crew crew) async {
  Feel.play(Sfx.clic);
  if (!await acceptRules(context) || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _Studio(crew)));
}

class _Studio extends StatefulWidget {
  const _Studio(this.crew);
  final Crew crew;

  @override
  State<_Studio> createState() => _StudioState();
}

class _StudioState extends State<_Studio> {
  /// Le dessin en cours repart de celui qui flotte ; un ancien fanion à logo reste en place tant qu'on n'a rien hissé.
  late final List<FlagStroke> _strokes = switch (widget.crew.flag?.drawing) { final d? => decodeFlag(d), null => [] };

  /// Ce que « Annuler » défait : un trait posé, ou tout un « Tout effacer ».
  final List<List<FlagStroke>> _undo = [];
  final _painted = ValueNotifier(0);
  int _ink = 1, _brush = 1;
  bool _eraser = false, _dirty = false, _sending = false, _full = false;

  /// Le doigt qui dessine : les autres sont ignorés.
  int? _finger;
  late int _used = _strokes.fold(0, (n, s) => n + s.bytes);

  @override
  void dispose() {
    _painted.dispose();
    super.dispose();
  }

  List<int> _point(Offset at, Size size) => [
        (at.dx * flagDrawWidth / size.width).round().clamp(0, flagDrawWidth),
        (at.dy * flagDrawHeight / size.height).round().clamp(0, flagDrawHeight),
      ];

  void _down(PointerDownEvent e, Size size) {
    if (_finger != null) return;
    final stroke = FlagStroke(_eraser ? 0 : _ink, _brush, _point(e.localPosition, size));
    if (_used + stroke.bytes > flagMaxBytes) {
      setState(() => _full = true);
      return;
    }
    _finger = e.pointer;
    _undo.add([..._strokes]);
    _strokes.add(stroke);
    _used += stroke.bytes;
    _painted.value++;
    setState(() => _dirty = true);
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _finger) return;
    final p = _strokes.last.points;
    final [x, y] = _point(e.localPosition, size);
    final dx = x - p[p.length - 2], dy = y - p.last;
    // Les points trop proches n'ajoutent rien au trait, seulement du poids.
    if (dx * dx + dy * dy < 9) return;
    if (_used + 2 > flagMaxBytes) {
      if (!_full) setState(() => _full = true);
      return;
    }
    p..add(x)..add(y);
    _used += 2;
    _painted.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer == _finger) _finger = null;
  }

  void _replace(List<FlagStroke> strokes) {
    Feel.light();
    setState(() {
      _strokes
        ..clear()
        ..addAll(strokes);
      _used = _strokes.fold(0, (n, s) => n + s.bytes);
      _full = false;
      _dirty = true;
      _finger = null;
    });
    _painted.value++;
  }

  Future<void> _raise() async {
    setState(() => _sending = true);
    final ok = await tryOnline(context, () => widget.crew.design(CrewFlag.drawn(encodeFlag(_strokes))));
    if (!mounted) return;
    setState(() => _sending = false);
    if (!ok) return;
    Feel.play(Sfx.carteRare);
    _dirty = false;
    // Après le prochain dessin de l'écran, quand PopScope sait qu'il n'y a plus rien à perdre.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
    setState(() {});
  }

  Future<void> _leave() async {
    final sure = await askSure(context, tr('Quitter l\'atelier ?', 'Leave the workshop?'),
        tr('Ton dessin n\'est pas hissé, il sera perdu.', 'Your drawing isn\'t raised yet, it will be lost.'), tr('Quitter', 'Leave'));
    if (!sure || !mounted) return;
    setState(() => _dirty = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  /// Un rond à toucher : couleur, pinceau ou outil.
  Widget _tool(Widget child, {required VoidCallback? onTap, required String label, bool on = false, Color color = Sea.rowA}) => Semantics(
        button: true,
        selected: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: on ? Sea.ink : Sea.border, width: on ? 4 : 2)),
            child: child,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _leave();
        },
        child: Scaffold(
          backgroundColor: const Color(0xFF15789C),
          body: SafeArea(
            child: ClosablePanel(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
              child: WoodPanel(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                child: Column(children: [
                  Text(tr('Votre fanion', 'Your pennant'), style: Sea.titleStyle),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: flagDrawWidth / flagDrawHeight,
                        child: Container(
                          foregroundDecoration: BoxDecoration(border: Border.all(color: Sea.ink, width: 2)),
                          child: LayoutBuilder(builder: (_, box) {
                            final size = box.biggest;
                            return Listener(
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (e) => _down(e, size),
                              onPointerMove: (e) => _move(e, size),
                              onPointerUp: _up,
                              onPointerCancel: _up,
                              child: ClipRect(child: CustomPaint(size: size, painter: _Sheet(_strokes, _painted))),
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_full ? tr('Plus de place : annule un trait ou efface tout.', 'No room left: undo a stroke or clear it all.') : tr('Dessine avec le doigt.', 'Draw with your finger.'),
                      textAlign: TextAlign.center, style: TextStyle(color: _full ? Sea.coralShadow : Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(alignment: WrapAlignment.center, spacing: 5, runSpacing: 6, children: [
                    for (final (i, c) in flagInks.indexed)
                      _tool(const SizedBox(), color: c, label: tr('Couleur ${i + 1}', 'Color ${i + 1}'), on: !_eraser && _ink == i, onTap: () => setState(() {
                            _ink = i;
                            _eraser = false;
                          })),
                  ]),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(children: [
                      for (final (i, width) in flagBrushes.indexed) ...[
                        _tool(Container(width: 5 + width * 0.8, height: 5 + width * 0.8, decoration: const BoxDecoration(color: Sea.ink, shape: BoxShape.circle)),
                            label: tr('Pinceau ${i + 1}', 'Brush ${i + 1}'), on: _brush == i, onTap: () => setState(() => _brush = i)),
                        const SizedBox(width: 5),
                      ],
                      const SizedBox(width: 10),
                      _tool(const Icon(Icons.auto_fix_normal_rounded, color: Sea.ink), label: tr('Gomme', 'Eraser'), on: _eraser, onTap: () => setState(() => _eraser = !_eraser)),
                      const SizedBox(width: 5),
                      _tool(Icon(Icons.undo_rounded, color: _undo.isEmpty ? Sea.inkFaint : Sea.ink), label: tr('Annuler', 'Undo'), onTap: _undo.isEmpty ? null : () => _replace(_undo.removeLast())),
                      const SizedBox(width: 5),
                      _tool(Icon(Icons.delete_rounded, color: _strokes.isEmpty ? Sea.inkFaint : Sea.coralShadow), label: tr('Tout effacer', 'Clear all'), onTap: _strokes.isEmpty
                          ? null
                          : () {
                              _undo.add([..._strokes]);
                              _replace(const []);
                            }),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  RopeButton(label: tr('Hisser le fanion', 'Raise the pennant'), height: 54, fontSize: 18, onTap: _sending || _strokes.isEmpty ? null : _raise),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Sheet extends CustomPainter {
  _Sheet(this.strokes, Listenable changed) : super(repaint: changed);
  final List<FlagStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = flagInks.first);
    canvas.scale(size.width / flagDrawWidth, size.height / flagDrawHeight);
    paintStrokes(canvas, strokes);
  }

  @override
  bool shouldRepaint(_Sheet old) => true;
}
