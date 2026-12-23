import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/boss_voices.dart';
import '../data/crew.dart';
import '../data/species.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'account_sheet.dart';
import 'portrait.dart';
import 'road.dart' show showChestOpening;
import 'sheets.dart' show FishIcon;
import 'theme.dart';

/// La pêche au gros : un poisson géant que tout l'équipage fatigue, chacun pendant ses plongées.
/// Elle a son onglet dans l'équipage.

/// La part de force qu'il reste au géant.
double _left(SharedQuest q) => max(0, 1 - q.n / q.goal);

List<Widget> giantTab(BuildContext context, Player player, Crew crew) {
  final q = crew.giant, due = crew.giantDue;
  final fish = speciesById(giantOf(missionWeek(missionDay())));
  // Jours jusqu'à lundi.
  final days = 7 - (missionDay() + 3) % 7;
  return [
    if (q == null && due == null)
      Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Text(tr('Le géant arrive avec internet.', 'The giant needs an internet connection.'), textAlign: TextAlign.center, style: gameText(16, Sea.inkSoft)),
      ),
    if (q != null) ...[
      // Le médaillon : l'anneau se vide à mesure que l'équipage tire.
      Center(
        child: LayoutBuilder(builder: (_, box) {
          final d = min(300.0, box.maxWidth - 24);
          return SizedBox(
            width: box.maxWidth,
            height: d + 20,
            child: Stack(alignment: Alignment.topCenter, children: [
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 2.5)),
                  child: Text(tr('⏳ $days j', '⏳ $days d'), style: gameText(14, Sea.ink)),
                ),
              ),
              CustomPaint(
                size: Size.square(d),
                painter: _ForcePainter(_left(q)),
              ),
              Positioned(
                top: 32,
                child: GestureDetector(
                  onTap: () => Feel.cry(bossCry(fish)),
                  child: Container(
                    width: d - 64,
                    height: d - 64,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(center: Alignment(0, -0.4), radius: 0.8, colors: [Color(0xFF3FA9CF), Color(0xFF062A4F)]),
                    ),
                    child: FishIcon(species: fish, size: d - 74),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 5),
                  decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white, width: 3)),
                  child: Text(q.done ? tr('Dans le filet !', 'In the net!') : '${(_left(q) * 100).ceil()}$pct', style: gameText(22, Colors.white)),
                ),
              ),
            ]),
          );
        }),
      ),
      const SizedBox(height: 8),
      Text(fish.name, textAlign: TextAlign.center, style: gameText(27, Sea.ink)),
      const SizedBox(height: 14),
      _crew(crew, q),
    ],
    const SizedBox(height: 14),
    if (due != null)
      RopeButton(
        label: tr('Prendre ma part du butin', 'Take my share of the haul'),
        icon: 'chest',
        height: 56,
        fontSize: 17,
        onTap: () {
          final gains = player.crew.openGiant(due);
          if (gains.isNotEmpty) showChestOpening(context, tr('La pêche au gros', 'The big catch'), gains, big: true);
        },
      )
    else if (q != null)
      // Le butin à venir : le toucher explique la règle.
      Center(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            Feel.play(Sfx.clic);
            tell(
                context,
                tr('La pêche au gros', 'The big catch'),
                q.done
                    ? tr('Un nouveau géant arrive lundi.', 'A new giant shows up on Monday.')
                    : tr('Chaque plongée avec un poisson le fatigue : plus tu approches ton record, plus tu tires fort. Encore ${shortNumber(q.goal - q.n)} de force à lui prendre avant lundi.',
                        'Every dive with a catch wears it out: the closer you get to your record, the harder you pull. ${shortNumber(q.goal - q.n)} strength left to drain before Monday.'));
          },
          child: const GameIcon('chest', size: 62),
        ),
      ),
  ];
}

/// Ceux qui ont tiré, et de combien.
Widget _crew(Crew crew, SharedQuest q) => LayoutBuilder(builder: (_, box) {
      final width = box.maxWidth / 4, size = min(66.0, width - 16);
      return Wrap(alignment: WrapAlignment.center, runSpacing: 12, children: [
        for (final (name, n) in q.by)
          SizedBox(
            width: width,
            child: Column(children: [
              () {
                final m = crew.mates.where((x) => x.name == name).firstOrNull;
                // Parti de l'équipage depuis : le marin de départ.
                return Portrait(face: m?.character ?? 'classique', size: size, label: (m?.me ?? false) ? tr('Toi', 'You') : name);
              }(),
              const SizedBox(height: 4),
              Text('$n', style: gameText(17, Sea.coralShadow)),
            ]),
          ),
      ]);
    });

class _ForcePainter extends CustomPainter {
  const _ForcePainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 14;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, pen..color = const Color(0xFFFFE1D8));
    if (value > 0) canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2, 2 * pi * value, false, pen..color = Sea.coral);
  }

  @override
  bool shouldRepaint(_ForcePainter old) => old.value != value;
}
