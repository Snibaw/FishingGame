import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/player.dart';
import 'fx.dart';
import 'theme.dart';

/// Le choix de la voie, en plein écran. Avec [pearls], c'est le moment de l'ascension ; sans, le cycle a
/// commencé sans voie. Renvoie null si le joueur referme : rien ne change.
Future<Voie?> showVoieScreen(BuildContext context, Player player, {int? pearls}) => showGeneralDialog<Voie>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 250),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      pageBuilder: (_, _, _) => _VoieScreen(player: player, pearls: pearls),
    );

/// Un cycle commencé sans voie en prend une.
Future<void> chooseCyclePath(BuildContext context, Player player) async {
  final v = await showVoieScreen(context, player);
  if (v != null) player.chooseVoie(v);
}

const _gainInk = Color(0xFF1E7A41);

/// Le marin d'une voie ; sans voie, un simple signe.
Widget voiePortrait(Voie v, double size) => v.image == null
    ? SizedBox(width: size, height: size, child: Icon(Icons.do_not_disturb_alt_rounded, color: const Color(0xFF8CA4A9), size: size * 0.6))
    : Image.asset(v.image!, width: size, height: size, filterQuality: FilterQuality.medium);

class _VoieScreen extends StatefulWidget {
  const _VoieScreen({required this.player, this.pearls});
  final Player player;
  final int? pearls;

  @override
  State<_VoieScreen> createState() => _VoieScreenState();
}

class _VoieScreenState extends State<_VoieScreen> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 20))..repeat();

  /// La voie confirmée grandit, les deux autres s'en vont.
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late Voie? _picked = widget.player.nextVoie;

  @override
  void initState() {
    super.initState();
    Feel.play(Sfx.carte);
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    _out.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_out.isAnimating || _out.isCompleted) return;
    Feel.heavy();
    Feel.play(Sfx.niveau);
    await _out.forward();
    if (mounted) Navigator.pop(context, _picked);
  }

  @override
  Widget build(BuildContext context) {
    final ascending = widget.pearls != null;
    final oaths = Oath.values.where(widget.player.nextOaths.contains).map((o) => o.label).join(', ');
    return Material(
      color: const Color(0xF5061A30),
      child: AnimatedBuilder(
        animation: Listenable.merge([_in, _spin, _out]),
        builder: (context, _) {
          final out = Curves.easeInOut.transform(_out.value);
          return Stack(children: [
            Positioned.fill(child: CustomPaint(painter: SunburstPainter(_spin.value * 2 * pi * 4, const Color(0xFF3FA7C4), rays: 14))),
            Positioned.fill(
              child: SafeArea(
                child: ClosablePanel(
                  onDark: true,
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Column(children: [
                    const SizedBox(height: 40),
                    Text(tr('Choisis ta voie', 'Choose your path'),
                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                    Text(tr('Jusqu\'à la prochaine ascension', 'Until your next ascension'),
                        textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 14.5, fontWeight: FontWeight.w700)),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            for (final (i, v) in Voie.values.indexed) _card(i, v, out),
                          ]),
                        ),
                      ),
                    ),
                    Opacity(
                      opacity: 1 - out,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (ascending) ...[
                          Text(
                              tr('Tu gagnes ${shortNumber(widget.pearls!)} perles. Niveau, or et canne repartent de zéro.',
                                  'You earn ${shortNumber(widget.pearls!)} pearls. Level, gold and rod start from scratch.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
                          if (oaths.isNotEmpty)
                            Text(tr('Défis du cycle : $oaths', 'Challenges this cycle: $oaths'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Color(0xFFD9C2FF), fontSize: 13.5, fontWeight: FontWeight.w800)),
                        ],
                        const SizedBox(height: 8),
                        RopeButton(
                          label: ascending ? tr('Ascension !', 'Ascend!') : tr('Suivre cette voie', 'Follow this path'),
                          width: 280,
                          height: 56,
                          fontSize: 19,
                          color: _picked == null ? const Color(0xFFAFC3C7) : Sea.coral,
                          shadow: _picked == null ? const Color(0xFF8CA4A9) : Sea.coralShadow,
                          onTap: _picked == null ? null : _confirm,
                        ),
                        if (!ascending)
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(tr('Plus tard', 'Later'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700))),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
            if (out > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: BurstPainter(_out.value, const [Color(0xFFFFD166), Colors.white, Color(0xFF7FE0F0)], count: 70, seed: 3)),
                ),
              ),
          ]);
        },
      ),
    );
  }

  /// Une voie : elle arrive par le côté, l'une après l'autre. Décalage et durée tiennent dans l'animation
  /// pour chaque carte (0,15 × 3 + 0,5 ≤ 1), sinon la dernière s'arrête à côté de sa place.
  Widget _card(int i, Voie v, double out) {
    final enter = Curves.easeOutBack.transform(((_in.value - 0.15 * i) / 0.5).clamp(0.0, 1.0));
    final on = _picked == v;
    final gone = on ? 0.0 : out;
    final side = i.isEven ? -1.0 : 1.0;
    return Opacity(
      opacity: ((_in.value - 0.15 * i) / 0.3).clamp(0.0, 1.0) * (1 - gone),
      child: Transform.translate(
        offset: Offset(side * 420 * (1 - enter + gone), 0),
        child: Transform.scale(
          scale: on ? 1 + 0.06 * out : 1,
          child: GestureDetector(
            onTap: () {
              if (_out.value > 0) return;
              Feel.select();
              setState(() => _picked = v);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(vertical: 5),
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFF6DC) : Sea.cream,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? const Color(0xFFF2C24E) : Colors.white, width: on ? 4 : 2),
                boxShadow: [if (on) const BoxShadow(color: Color(0x99FFD166), blurRadius: 18)],
              ),
              child: Row(children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  scale: on ? 1.12 : 1,
                  child: voiePortrait(v, 84),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 19)),
                    const SizedBox(height: 3),
                    if (v == Voie.aucune)
                      Text(v.gain, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13.5))
                    else ...[
                      _line(Icons.add_circle_rounded, v.gain, _gainInk),
                      const SizedBox(height: 3),
                      _line(Icons.remove_circle_rounded, v.cost, Sea.coralShadow),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text, Color color) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, color: color, size: 16)),
        const SizedBox(width: 5),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13.5, height: 1.15))),
      ]);
}
