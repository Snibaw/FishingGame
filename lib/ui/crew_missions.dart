import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'account_sheet.dart';
import 'portrait.dart';
import 'theme.dart';

/// Les missions de l'équipage : une case par mission, avec son anneau qui se remplit.
/// Toucher une case dit la mission en entier, et pour les missions à plusieurs la part de chacun.
List<Widget> crewMissions(BuildContext context, Player player, Crew crew) {
  final all = player.crew.missions();
  final me = crew.mates.where((m) => m.me).firstOrNull?.name;
  // Le géant a sa page à lui.
  final shared = [for (final q in crew.shared) if (q.kind != giantKind) q];

  _Cell own((String, CrewMission, int) x, int points) {
    final (_, m, n) = x;
    final (icon, noun) = _look(m.kind);
    return _Cell(icon: icon, noun: noun, n: n, goal: m.goal, points: points, title: m.label);
  }

  _Cell together(SharedQuest q) {
    final (icon, noun) = switch (q.kind) {
      'prises' => _look(MissionKind.prises),
      'boss' => _look(MissionKind.boss),
      'coffres' => _look(MissionKind.coffres),
      'coop' => ('monde_coop', tr('niveaux de coop', 'co-op levels')),
      _ => ('crew', tr('mission', 'quest')),
    };
    return _Cell(
        icon: icon,
        noun: noun,
        n: q.n,
        goal: q.goal,
        points: q.points,
        title: sharedLabel(q.kind, q.goal),
        by: [for (final (name, n) in q.by) '${name == me ? tr('Toi', 'You') : name} : $n'].join('\n'));
  }

  Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 8), child: Text(s, style: gameText(17, Sea.title)));
  Widget grid(List<_Cell> cells, int columns, double ring) => LayoutBuilder(
        builder: (_, box) {
          final width = (box.maxWidth - 8 * (columns - 1)) / columns;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in cells) SizedBox(width: width, child: _Ring(cell: c, size: min(ring, width - 16))),
          ]);
        },
      );
  return [
    if (shared.isNotEmpty) ...[title(tr('Ensemble', 'Together')), grid([for (final q in shared) together(q)], 2, 96)],
    title(tr('Aujourd\'hui', 'Today')),
    grid([own(all.first, dailyMissionPoints)], 3, 86),
    title(tr('Cette semaine', 'This week')),
    grid([for (final x in all.skip(1)) own(x, weeklyMissionPoints)], 3, 86),
  ];
}

/// Le dessin et le nom court d'une mission.
(String, String) _look(MissionKind kind) => switch (kind) {
      MissionKind.prises => ('banc', tr('poissons', 'fish')),
      MissionKind.coffres => ('chest', tr('coffres', 'chests')),
      MissionKind.plongees => ('rank_dive', tr('plongées', 'dives')),
      MissionKind.rares => ('banc_or', tr('poissons rares', 'rare fish')),
      MissionKind.boss => ('rank_boss', tr('boss', 'bosses')),
      MissionKind.profondeur => ('profondeur', tr('près du record', 'near record')),
      MissionKind.variantes => ('variante', tr('variantes', 'variants')),
    };

class _Cell {
  const _Cell({required this.icon, required this.noun, required this.n, required this.goal, required this.points, required this.title, this.by = ''});
  final String icon, noun, title, by;
  final int n, goal, points;
}

class _Ring extends StatelessWidget {
  const _Ring({required this.cell, required this.size});
  final _Cell cell;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = cell;
    final done = c.n >= c.goal;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Feel.play(Sfx.clic);
        tell(context, c.title, c.by);
      },
      child: Container(
        decoration: BoxDecoration(
          color: done ? const Color(0xFFFFF4D6) : Sea.rowA,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: done ? const Color(0xFFF2C230) : Sea.border, width: 3),
        ),
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: CustomPaint(
                  painter: _RingPainter(min(1, c.n / c.goal), done ? const Color(0xFFF2C230) : Sea.teal),
                  child: SizedBox.square(dimension: size, child: Center(child: GameIcon(c.icon, size: size * 0.55))),
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(fit: BoxFit.scaleDown, child: Text('${min(c.n, c.goal)} / ${c.goal}', style: gameText(17, Sea.ink))),
              FittedBox(fit: BoxFit.scaleDown, child: Text(c.noun, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5))),
            ]),
          ),
          Positioned(
            right: 5,
            top: 5,
            child: done
                ? Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(color: Color(0xFFF2C230), shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(12)),
                    child: Text('+${c.points}', style: gameText(13, Colors.white)),
                  ),
          ),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 6;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, Paint()..color = Colors.white);
    canvas.drawCircle(c, r, pen..color = Sea.barBack);
    if (value > 0) canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2, 2 * pi * value, false, pen..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}
