import 'package:material_ui/material_ui.dart';

import '../data/crew.dart' show MateDoing;
import '../data/endgame.dart';
import '../game/feel.dart';
import '../game/boat_painter.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/boat_places.dart';
import '../state/online.dart';
import 'account_sheet.dart' show askSure;
import 'app_layer.dart';
import 'portrait.dart' show gameText;
import 'sheets.dart' show Tabs;
import 'theme.dart';

/// « Déplacer les personnages » : réservé à l'administrateur. On choisit qui bouger, on le fait glisser, on
/// enregistre : la place vaut pour tous les joueurs.
class PlacesScreen extends StatefulWidget {
  const PlacesScreen({super.key, required this.boat, required this.char});

  /// Le bateau montré à l'ouverture, et mon marin.
  final String boat, char;

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  /// Trois équipiers d'exemple, de tailles différentes.
  static const _mates = [
    (character: 'chevalier', doing: MateDoing.idle),
    (character: 'grandMere', doing: MateDoing.idle),
    (character: 'loutre', doing: MateDoing.idle),
  ];

  final _boats = [for (final s in skinsInOrder(BoatSkin.values, boatSkinOrder)) if (boatImage(s.name) != null) s];
  late int _index = _boats.indexWhere((s) => s.name == widget.boat).clamp(0, _boats.length - 1);
  late List<Offset?> _seats = _read();
  int _slot = 0;
  bool _changed = false, _sending = false;

  String get _boat => _boats[_index].name;

  List<Offset?> _read() => [for (var i = 0; i < 4; i++) boatPlaces[_boat]?.elementAtOrNull(i)];

  Offset _at(int slot) => _seats[slot] ?? defaultPlace(_boat, slot);

  Future<bool> _drop() async =>
      !_changed || await askSure(context, tr('Abandonner ?', 'Discard?'), tr('Ces places ne sont pas enregistrées.', 'These spots are not saved.'), tr('Abandonner', 'Discard'));

  Future<void> _turn(int step) async {
    if (!await _drop() || !mounted) return;
    Feel.play(Sfx.clic);
    setState(() {
      _index = (_index + step) % _boats.length;
      _seats = _read();
      _changed = false;
    });
  }

  Future<void> _save() async {
    setState(() => _sending = true);
    final boat = _boat;
    try {
      await BoatPlaces.instance.save(boat, _seats);
      showAppNote(tr('Enregistré pour tout le monde', 'Saved for everyone'));
      _changed = false;
    } on OnlineError catch (e) {
      showAppNote(e.message);
    }
    if (mounted) setState(() => _sending = false);
  }

  /// Toucher un personnage le choisit ; ailleurs, le doigt déplace celui qui est choisi sans le cacher.
  void _pick(Offset point) {
    for (var i = 0; i < 4; i++) {
      if (Rect.fromLTRB(-60, -170, 60, 30).shift(_at(i)).contains(point)) {
        setState(() => _slot = i);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_changed,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop || !await _drop() || !context.mounted) return;
          setState(() => _changed = false);
          Navigator.pop(context);
        },
        child: Scaffold(
          backgroundColor: Sea.cream,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  BackArrow(onDark: false, onTap: () => Navigator.maybePop(context)),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Déplacer les personnages', 'Move the crew'), style: gameText(22, Sea.title)))),
                  const SizedBox(width: BackArrow.size),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  IconButton(onPressed: () => _turn(-1), icon: const Icon(Icons.chevron_left_rounded, size: 34, color: Sea.ink)),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(_boats[_index].label, style: gameText(18, Sea.ink)))),
                  IconButton(onPressed: () => _turn(1), icon: const Icon(Icons.chevron_right_rounded, size: 34, color: Sea.ink)),
                ]),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: ColoredBox(
                      color: const Color(0xFF58AAD6),
                      child: LayoutBuilder(builder: (_, box) {
                        final img = boatImage(_boat)!;
                        // Une marge autour du bateau, pour les personnages qui dépassent.
                        final k = (box.maxWidth / 960).clamp(0.0, box.maxHeight / (img.height + 120));
                        final origin = Offset((box.maxWidth - img.width * k) / 2, (box.maxHeight - img.height * k) / 2);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => _pick((d.localPosition - origin) / k),
                          onPanStart: (d) => _pick((d.localPosition - origin) / k),
                          onPanUpdate: (d) => setState(() {
                            final to = _at(_slot) + d.delta / k;
                            _seats[_slot] = Offset(to.dx.clamp(0, img.width.toDouble()), to.dy.clamp(0, img.height.toDouble()));
                            _changed = true;
                          }),
                          child: CustomPaint(size: Size.infinite, painter: _PlacesPainter(_boat, widget.char, [for (var i = 0; i < 4; i++) _seats[i]], _mates, origin, k, _at(_slot))),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Tabs(
                  labels: [tr('Moi', 'Me'), tr('Équipier 1', 'Mate 1'), tr('Équipier 2', 'Mate 2'), tr('Équipier 3', 'Mate 3')],
                  selected: _slot,
                  onTap: (i) => setState(() => _slot = i),
                ),
                const SizedBox(height: 8),
                RopeButton(
                  label: tr('Remettre comme à l\'origine', 'Back to default'),
                  height: 44,
                  fontSize: 16,
                  onTap: _seats.every((s) => s == null)
                      ? null
                      : () => setState(() {
                            _seats = [null, null, null, null];
                            _changed = true;
                          }),
                ),
                const SizedBox(height: 8),
                RopeButton(label: tr('Enregistrer pour tous', 'Save for everyone'), height: 52, fontSize: 19, onTap: _changed && !_sending ? _save : null),
              ]),
            ),
          ),
        ),
      );
}

class _PlacesPainter extends CustomPainter {
  const _PlacesPainter(this.boat, this.char, this.seats, this.mates, this.origin, this.scale, this.chosen);
  final String boat, char;
  final List<Offset?> seats;
  final List<({String character, MateDoing doing})> mates;
  final Offset origin, chosen;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (Sprites.boatMarks[boat] == null) return;
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    paintCrewedBoat(canvas, boat, char, seats, mates);
    // Un repère au-dessus de la tête de celui qu'on déplace.
    final top = chosen - const Offset(0, 215);
    canvas.drawPath(
        Path()
          ..moveTo(top.dx - 22, top.dy - 30)
          ..lineTo(top.dx + 22, top.dy - 30)
          ..lineTo(top.dx, top.dy)
          ..close(),
        Paint()..color = Sea.coral);
  }

  @override
  bool shouldRepaint(_PlacesPainter old) => true;
}
