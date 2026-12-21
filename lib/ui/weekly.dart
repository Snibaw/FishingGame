import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'theme.dart';

const _medalColors = [Color(0xFFC98249), Color(0xFFAEBFC8), Color(0xFFF2B632)];
List<String> get _medalNames => ['Bronze', tr('Argent', 'Silver'), tr('Or', 'Gold')];

/// Médaille dessinée en code : ruban et pièce, grisée tant qu'elle n'est pas gagnée.
class Medal extends StatelessWidget {
  const Medal({super.key, required this.rank, required this.won, this.size = 40});
  final int rank;
  final bool won;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size * 1.2,
        child: CustomPaint(painter: _MedalPainter(won ? _medalColors[rank] : const Color(0xFFD3E2E4), won)),
      );
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter(this.color, this.won);
  final Color color;
  final bool won;

  @override
  void paint(Canvas canvas, Size s) {
    final dark = Color.lerp(color, const Color(0xFF0B2B3B), 0.45)!;
    final ribbon = Paint()..color = won ? Sea.coral : const Color(0xFFBFD2D5);
    final w = s.width;
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.18, 0)
          ..lineTo(w * 0.42, 0)
          ..lineTo(w * 0.62, w * 0.5)
          ..lineTo(w * 0.4, w * 0.58)
          ..close(),
        ribbon);
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.82, 0)
          ..lineTo(w * 0.58, 0)
          ..lineTo(w * 0.38, w * 0.5)
          ..lineTo(w * 0.6, w * 0.58)
          ..close(),
        Paint()..color = won ? Sea.coralShadow : const Color(0xFFA9C0C4));
    final c = Offset(w / 2, s.height - w * 0.37);
    canvas.drawCircle(c, w * 0.37, Paint()..color = dark);
    canvas.drawCircle(c, w * 0.32, Paint()..color = color);
    canvas.drawCircle(c, w * 0.22, Paint()..color = Color.lerp(color, Colors.white, 0.4)!);
  }

  @override
  bool shouldRepaint(covariant _MedalPainter old) => old.color != color || old.won != won;
}

/// La plongée de la semaine, en tête des quêtes : canne prêtée, trois médailles à prendre.
class WeeklyCard extends StatelessWidget {
  const WeeklyCard({super.key, required this.player, required this.onDive});
  final Player player;
  final VoidCallback onDive;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final medals = p.weeklyMedals;
    final left = Player.weekStart(DateTime.now()).add(const Duration(days: 7, hours: 2)).difference(DateTime.now()).inDays;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF17A2AE), Color(0xFF1C4F86)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(tr('Plongée de la semaine', 'Dive of the week'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            ),
          ),
          const SizedBox(width: 8),
          Text(left <= 0 ? tr('Dernier jour', 'Last day') : tr('Encore $left j', '$left days left'), style: const TextStyle(color: Color(0xDDFFFFFF), fontWeight: FontWeight.w800, fontSize: 13)),
        ]),
        const SizedBox(height: 2),
        Text(tr('${Player.worldNames[p.weeklyWorld()]}, avec une canne prêtée et sans tes cartes', '${Player.worldNames[p.weeklyWorld()]}, with a borrowed rod and without your cards'),
            style: const TextStyle(color: Color(0xEEFFFFFF), fontWeight: FontWeight.w600, fontSize: 13.5)),
        const SizedBox(height: 12),
        Row(children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: Container(
                margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                  color: i < medals ? const Color(0x55FFFFFF) : const Color(0x22FFFFFF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  Medal(rank: i, won: i < medals, size: 34),
                  const SizedBox(height: 4),
                  Text('${weeklyMedalPoints[i]} pts', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
                  const SizedBox(height: 3),
                  if (i < medals)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFFB8F5C9), size: 20)
                  else
                    _Reward(p.weeklyReward(i), card: i == 2),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Text(p.weeklyBest > 0 ? tr('Ton record : ${p.weeklyBest} pts', 'Your record: ${p.weeklyBest} pts') : tr('Pas encore tentée', 'Not tried yet'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
          RopeButton(label: p.weeklyBest > 0 ? tr('Rejouer', 'Play again') : tr('Plonger', 'Dive'), height: 44, fontSize: 17, onTap: onDive),
        ]),
      ]),
    );
  }
}

class _Reward extends StatelessWidget {
  const _Reward(this.r, {this.card = false});
  final (int, int) r;
  final bool card;

  @override
  Widget build(BuildContext context) {
    Widget bit(int n, String icon) => Row(mainAxisSize: MainAxisSize.min, children: [
          Text(shortNumber(n), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(width: 3),
          GameIcon(icon, size: 16),
        ]);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        bit(r.$1, 'scale'),
        const SizedBox(width: 5),
        bit(r.$2, 'pearl'),
        if (card) ...[const SizedBox(width: 5), const GameIcon('card', size: 18)],
      ]),
    );
  }
}

/// Résultat de la plongée de la semaine : le score, le record et les médailles qui tombent.
Future<void> showWeeklyResult(BuildContext context, Player player, {required int points, required int before, required List<int> won}) {
  final medals = player.weeklyMedals;
  final next = medals < 3 ? weeklyMedalPoints[medals] : null;
  return showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Plongée de la semaine', 'Dive of the week'), textAlign: TextAlign.center, style: TextStyle(color: Sea.title, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text('$points pts', style: const TextStyle(color: Sea.ink, fontSize: 38, fontWeight: FontWeight.w900, height: 1)),
          const SizedBox(height: 4),
          Text(points > before && before > 0 ? tr('Nouveau record !', 'New record!') : (points > before ? tr('Premier score de la semaine', 'First score of the week') : tr('Record : $before pts', 'Record: $before pts')),
              style: TextStyle(color: points > before ? Sea.coralShadow : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: won.contains(i) ? 0 : 1, end: 1),
                  duration: Duration(milliseconds: 500 + 200 * i),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Medal(rank: i, won: i < medals, size: 52),
                ),
              ),
          ]),
          const SizedBox(height: 10),
          for (final i in won)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                  tr('${_medalNames[i]} : +${shortNumber(player.weeklyReward(i).$1)} écailles, +${shortNumber(player.weeklyReward(i).$2)} perles${i == 2 ? ', une carte' : ''}', '${_medalNames[i]}: +${shortNumber(player.weeklyReward(i).$1)} scales, +${shortNumber(player.weeklyReward(i).$2)} pearls${i == 2 ? ', one card' : ''}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
          if (won.isEmpty && next != null)
            Text(tr('Prochaine médaille à $next pts', 'Next medal at $next pts'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 14),
          RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
        ]),
      ),
    ),
  );
}
