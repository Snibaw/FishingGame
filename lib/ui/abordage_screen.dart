import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/boss_stars.dart';
import '../data/abordage.dart';
import '../data/endgame.dart' show SkinGoal;
import '../data/species.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/dive_setup.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../state/updates.dart';
import 'dive_screen.dart';
import 'account_sheet.dart' show tell;
import 'portrait.dart';
import 'road.dart' show showChestOpening;
import 'theme.dart';
import 'war_goal.dart';

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14, height: 1.3);
const _mine = Color(0xFF2F7BF0), _theirs = Sea.coral;

/// La page de l'Abordage : le score de la semaine, le défi du jour et les pêcheurs des deux équipages.
Future<void> showWar(BuildContext context, Player player, Crew crew) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _WarPage(player: player, crew: crew)));
}

class _WarPage extends StatefulWidget {
  const _WarPage({required this.player, required this.crew});
  final Player player;
  final Crew crew;

  @override
  State<_WarPage> createState() => _WarPageState();
}

class _WarPageState extends State<_WarPage> {
  War? _war;
  String? _error;
  bool _diving = false;
  int? _pickedDay;

  Player get player => widget.player;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final war = await widget.crew.war();
      if (!mounted) return;
      setState(() {
        _war = war;
        _error = null;
      });
      if (war.last case final last? when last.week > player.crew.warPaid) await _showEnd(last);
    } on OnlineError catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Un essai du défi : la même canne et la même mer pour tous. Rien n'est vendu, seul le score compte.
  Future<void> _dive(War war) async {
    final c = warChallenge(war.day);
    if (_diving || player.crew.warTriesLeft == 0) return;
    _diving = true;
    // Refermer la carte du but ne coûte pas d'essai.
    if (!await showWarGoal(context, c) || !mounted || !player.crew.warStart()) {
      _diving = false;
      return;
    }
    Updates.diving = true;
    final stats = player.warDive(c);
    DiveOutcome? o;
    try {
      await Sprites.focus(stats.world);
      if (!mounted) return;
      Feel.ambience(Ambience.fond, world: stats.world);
      o = await Navigator.of(context).push<DiveOutcome>(MaterialPageRoute(
          builder: (_) => DiveScreen(player: player, stats: stats, seed: war.day * 7919, duel: true, boss: c.boss == null ? null : speciesById(c.boss!))));
    } finally {
      _diving = false;
      Updates.diving = false;
    }
    Feel.ambience(Ambience.surface, world: player.world);
    unawaited(Sprites.focus(player.world));
    final score = o == null
        ? 0
        : switch (c.goal) {
            WarGoal.depth => warScoreOf(o.maxDepth, stats.diveTime * stats.descentSpeed),
            WarGoal.catches => warScoreOf(o.catches.length, stats.cards.hooks),
            WarGoal.rare => warScoreOf(o.catches.fold(0, (a, h) => a + rarePoints(h.species.rarity, h.variant, h.mutation)), o.seaBest),
            WarGoal.boss => warBossScore(o.boss?.won ?? false, o.boss?.seconds ?? 0, bossParOf(c.boss!)),
          };
    player.crew.warResult(war.day, score);
    if (!mounted) return;
    await _showScore(score);
    if (mounted) await _load();
  }

  Future<void> _showScore(int score) {
    final best = player.crew.warBest, bosses = player.crew.warBossCount * warBossPoints;
    return showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Défi terminé', 'Challenge done'), style: gameText(22, Sea.title)),
            const SizedBox(height: 8),
            Text('$score', style: gameText(64, Sea.rare, height: 1)),
            Text(tr('sur 100', 'out of 100'), style: _soft),
            const SizedBox(height: 8),
            Text(tr('Meilleur essai $best, boss +$bosses : ${best + bosses} pour ta journée', 'Best try $best, bosses +$bosses: ${best + bosses} for your day'),
                textAlign: TextAlign.center, style: _soft),
            const SizedBox(height: 14),
            RopeButton(label: tr('Continuer', 'Continue'), width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );
  }

  /// La semaine est finie : le résultat, puis le coffre.
  Future<void> _showEnd(WarEnd last) async {
    Feel.play(last.won ? Sfx.carteRare : Sfx.clic);
    final rival = last.rival ?? tr('l\'équipage fantôme', 'the ghost crew');
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (last.won) const GameIcon('trophy', size: 96),
            Text(last.won ? tr('Victoire !', 'Victory!') : tr('Défaite', 'Defeat'), style: gameText(34, last.won ? Sea.rareShadow : Sea.title)),
            const SizedBox(height: 6),
            Text(tr('${last.mine} à ${last.theirs} contre $rival', '${last.mine} to ${last.theirs} against $rival'), textAlign: TextAlign.center, style: _soft),
            const SizedBox(height: 6),
            Text(
                last.won
                    ? tr('Coffre doublé, une carte et un trophée pour l\'équipage', 'Double chest, a card and a trophy for the crew')
                    : tr('Un coffre pour t\'être battu', 'A chest for putting up a fight'),
                textAlign: TextAlign.center,
                style: _soft),
            const SizedBox(height: 14),
            RopeButton(label: tr('Ouvrir le coffre', 'Open the chest'), icon: 'chest', width: 240, height: 54, fontSize: 18, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    // Le vaisseau d'abordage va à qui a joué la semaine gagnée.
    if (last.won && last.played > 0) player.countSkin(SkinGoal.abordage);
    final gains = player.crew.openWar(last.week, won: last.won, days: last.played);
    if (gains.isNotEmpty) await showChestOpening(context, tr('Coffre de l\'Abordage', 'Boarding chest'), gains, big: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Sea.cream,
        body: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'serif'),
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Row(children: [
                  const BackArrow(onDark: false),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Text(warName.text, style: gameText(25, Sea.title)))),
                  const SizedBox(width: BackArrow.size),
                ]),
              ),
              Expanded(
                child: _war == null
                    ? Center(
                        child: _error != null
                            ? Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: _soft))
                            : const CircularProgressIndicator(color: Sea.teal))
                    : ListenableBuilder(listenable: player, builder: (_, _) => ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 20), children: _body(_war!))),
              ),
            ]),
          ),
        ),
      );

  List<Widget> _body(War war) {
    final c = warChallenge(war.day);
    final a = war.mine.fold(0, (x, y) => x + y), b = war.theirs.fold(0, (x, y) => x + y);
    final tries = player.crew.warTriesLeft, best = player.crew.warBest, bosses = player.crew.warBossCount;
    final today = warWeekday(war.day);
    final selected = (_pickedDay ?? today).clamp(0, today);
    final dayNames = [
      tr('Lundi', 'Monday'),
      tr('Mardi', 'Tuesday'),
      tr('Mercredi', 'Wednesday'),
      tr('Jeudi', 'Thursday'),
      tr('Vendredi', 'Friday'),
      tr('Samedi', 'Saturday'),
      tr('Dimanche', 'Sunday'),
    ];
    final shownPlayers = selected < war.days.length ? war.days[selected].players : (selected == today ? war.players : const <WarPlayer>[]);
    final shownRivals = selected < war.days.length ? war.days[selected].rivals : (selected == today ? war.rivals : const <WarPlayer>[]);
    Widget side(String name, CrewFlag? flag) => Expanded(
          child: Column(children: [
            SizedBox(height: 62, child: Center(child: flag == null ? const GameIcon('crew', size: 56) : FlagPicture(flag, width: 84))),
            Text(name, textAlign: TextAlign.center, style: gameText(14, Sea.ink)),
          ]),
        );
    return [
      Row(children: [
        side(widget.crew.name ?? '', widget.crew.flag),
        Text('VS', style: gameText(26, Sea.rareShadow)),
        side(war.rival ?? tr('Équipage fantôme', 'Ghost crew'), war.rivalFlag),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 16,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: a + 1, child: const ColoredBox(color: _mine)),
            const SizedBox(width: 3),
            Expanded(flex: b + 1, child: const ColoredBox(color: _theirs)),
          ]),
        ),
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('$a', style: gameText(19, _mine)), Text('$b', style: gameText(19, Sea.coralShadow))]),
      const SizedBox(height: 8),
      // La semaine : toucher un jour passé ou aujourd'hui affiche les scores de chacun ce jour-là.
      Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: i <= today
                  ? () {
                      Feel.select();
                      setState(() => _pickedDay = i);
                    }
                  : null,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i < today ? (war.mine[i] > war.theirs[i] ? _mine : _theirs) : (i == today ? const Color(0xFFFFF3C9) : Sea.rowA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: i == selected ? Sea.title : (i == today ? Sea.rare : Sea.rowABorder),
                    width: i == selected ? 3.5 : (i == today ? 3 : 2),
                  ),
                ),
                child: Text('${tr('LMMJVSD', 'MTWTFSS')[i]}${i == 6 ? '\n×2' : ''}',
                    textAlign: TextAlign.center, style: gameText(13, i < today ? Colors.white : Sea.inkSoft, height: 1.1)),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: Sea.row(0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Défi du jour', 'Today\'s challenge'), textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 12)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(c.label, style: gameText(25, Sea.title))),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < warTries; i++)
              Container(
                width: 20,
                height: 20,
                margin: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: i < tries ? Sea.gold : Sea.barBack, border: Border.all(color: i < tries ? Sea.rareShadow : Sea.border, width: 2)),
              ),
          ]),
          if (tries > 0) RopeButton(label: tr('Plonger', 'Dive'), height: 56, fontSize: 21, onTap: () => _dive(war)),
        ]),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 10),
        decoration: Sea.row(1, rare: true),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Tes points', 'Your points'), style: gameText(17, Sea.title)),
            Text(tr('Défi : $best', 'Challenge: $best'), style: _soft),
            Text(tr('Boss : ${bosses * warBossPoints}', 'Bosses: ${bosses * warBossPoints}'), style: _soft),
          ]),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 18, left: 8),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final id in player.crew.warBossIds.take(2))
                  Flexible(child: Image.asset('assets/sprites/fish/$id.webp', width: 66, height: 46, errorBuilder: (_, _, _) => const SizedBox.shrink())),
              ]),
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            _InfoDot(
                color: Sea.rareShadow,
                title: tr('Les boss', 'Bosses'),
                text: tr('Chaque boss battu rapporte +$warBossPoints, une fois par jour, plus +$warBossPoints en Apex (cumulables : +${warBossPoints * 2}).', 'Every boss you beat is worth +$warBossPoints once a day, plus +$warBossPoints in Apex (stacks to +${warBossPoints * 2}).')),
            Text('${best + bosses * warBossPoints}', style: gameText(36, Sea.rareShadow)),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        const GameIcon('chest', size: 56),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Ouverture lundi', 'Opens Monday'), style: gameText(17, Sea.ink)),
            Text(_until((war.day + 3) ~/ 7), style: gameText(20, Sea.rareShadow)),
          ]),
        ),
        _InfoDot(
            color: Sea.title,
            title: tr('Le coffre', 'The chest'),
            text: tr('Pour tous ceux qui ont joué, plein à partir de $warFullDays jours. Les vainqueurs ont le double, une carte et un trophée.',
                'For everyone who played, full from $warFullDays days on. Winners get double, a card and a trophy.')),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(
            selected == today ? tr('${dayNames[selected]} (aujourd\'hui)', '${dayNames[selected]} (today)') : dayNames[selected],
            style: gameText(16, Sea.title),
          ),
          if (selected < war.mine.length && selected < war.theirs.length)
            Text(
              '${war.mine[selected]} - ${war.theirs[selected]}',
              style: gameText(15, Sea.inkSoft),
            ),
        ]),
      ),
      if (shownPlayers.isEmpty && shownRivals.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            tr('Aucun score enregistré ce jour-là.', 'No scores recorded on that day.'),
            textAlign: TextAlign.center,
            style: _soft,
          ),
        ),
      for (final (list, name, color) in [(shownPlayers, widget.crew.name ?? '', _mine), (shownRivals, war.rival ?? '', Sea.coralShadow)])
        if (list.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(8, 10, 8, 6), child: Text(name, style: gameText(16, color))),
          for (final (i, m) in list.indexed)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
              decoration: Sea.row(i, rare: m.me),
              child: Row(children: [
                Portrait(face: m.character, size: 46),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(m.me ? tr('Toi', 'You') : m.name, style: gameText(16, Sea.ink)),
                    Text(tr('Défi : ${m.score}', 'Challenge: ${m.score}'), style: _soft.copyWith(fontSize: 12)),
                    Text(tr('Boss : ${m.bosses * warBossPoints}', 'Bosses: ${m.bosses * warBossPoints}'), style: _soft.copyWith(fontSize: 12)),
                  ]),
                ),
                Text('${m.score + m.bosses * warBossPoints}', style: gameText(22, Sea.ink)),
              ]),
            ),
        ],
      if (war.trophies > 0) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const GameIcon('trophy', size: 26),
          const SizedBox(width: 6),
          Text(war.trophies > 1 ? tr('${war.trophies} trophées', '${war.trophies} trophies') : tr('1 trophée', '1 trophy'), style: gameText(16, Sea.rareShadow)),
        ]),
      ],
    ];
  }
}

/// Le coffre s'ouvre lundi à midi, heure universelle : le temps qu'il reste.
String _until(int week) {
  var left = DateTime.fromMillisecondsSinceEpoch((week * 7 + 4) * Duration.millisecondsPerDay + 12 * Duration.millisecondsPerHour, isUtc: true)
      .difference(DateTime.now().toUtc());
  if (left.isNegative) left = Duration.zero;
  final d = left.inDays, h = left.inHours % 24, m = left.inMinutes % 60;
  return d > 0 ? tr('dans $d j $h h', 'in ${d}d ${h}h') : tr('dans $h h $m min', 'in ${h}h ${m}m');
}

/// Le petit « i » : l'explication reste cachée tant qu'on ne la demande pas.
class _InfoDot extends StatelessWidget {
  const _InfoDot({required this.color, required this.title, required this.text});
  final Color color;
  final String title, text;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => tell(context, title, text),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: color, width: 2)),
            child: Text('i', style: gameText(15, color)),
          ),
        ),
      );
}
