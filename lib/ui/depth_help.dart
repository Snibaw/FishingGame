import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../data/upgrades.dart';
import '../data/zones.dart';
import '../lang.dart';
import '../state/player.dart';
import 'gift_dialog.dart';
import 'portrait.dart' show gameText;
import 'theme.dart';

/// Le menu qu'ouvre le bouton du capitaine.
enum DepthAction { ascension, upgrades, bosses, apex, bathyscaphe }

class DepthStep {
  const DepthStep({required this.title, required this.detail, required this.done, required this.button, required this.action, this.world, this.sunken});
  final String title, detail, button;
  final bool done;
  final DepthAction action;

  /// Le livre des boss à montrer.
  final int? world;
  final bool? sunken;
}

/// Le monstre a gobé l'hameçon (1200 m sans coque, 2000 m sans bathyscaphe) : ce qu'il reste à faire, dans l'ordre.
class DepthHelp {
  const DepthHelp._(this.key, this.message, this.steps);

  /// Ce qui a déjà été expliqué : le capitaine revient quand une étape de plus est franchie.
  final String key;
  final String message;
  final List<DepthStep> steps;

  /// La première étape qui reste à faire.
  DepthStep get next => steps.firstWhere((s) => !s.done, orElse: () => steps.last);

  /// La ligne courte du bilan.
  String get line => tr('Trop profond ! À faire : ${next.title}', 'Too deep! Next: ${next.title}');

  static DepthHelp of(Player p, double depth) => depth >= abyssDepth && !p.abyssUnlocked ? _abyss(p) : _hull(p);

  static DepthStep _ascension({required String title, required bool done, required String detail}) =>
      DepthStep(title: title, detail: detail, done: done, button: tr('Voir l\'ascension', 'See the ascension'), action: DepthAction.ascension);

  static DepthHelp _hull(Player p) {
    final steps = [
      _ascension(
          title: tr('Faire une ascension', 'Do an ascension'),
          done: p.ascensions > 0,
          detail: tr('Au niveau ${p.currentAscensionLevel}, bouton « Ascension » de l\'accueil. Tu repars au niveau 1, en plus fort.',
              'At level ${p.currentAscensionLevel}, "Ascension" button on the home screen. You restart at level 1, but stronger.')),
      DepthStep(
          title: tr('Acheter la Coque renforcée', 'Buy the Reinforced hull'),
          detail: tr('Dans « Améliorer » : niveau ${Upgrade.coque.unlockLevel} et ${shortNumber(p.upgradeCost(Upgrade.coque))} d\'or.',
              'In "Upgrades": level ${Upgrade.coque.unlockLevel} and ${shortNumber(p.upgradeCost(Upgrade.coque))} gold.'),
          done: p.levelOf(Upgrade.coque) > 0,
          button: tr('Ouvrir les améliorations', 'Open upgrades'),
          action: DepthAction.upgrades),
    ];
    return DepthHelp._('depth:hull:${steps.where((s) => s.done).length}',
        tr('Sous 1200 m, il te faut la Coque renforcée.', 'Below 1200 m you need the Reinforced hull.'), steps);
  }

  static DepthHelp _abyss(Player p) {
    // Les niveaux du bathyscaphe s'achètent un par un : on montre le prochain.
    final stage = p.bathyscapheStage.clamp(0, 3), level = stage + 1, minAsc = bathyscapheMinAsc[stage];
    final (done, need, apex) = p.abyssBossProgress(stage);
    final first = Player.worldNames[0], third = Player.worldNames[2];
    final bosses = switch (stage) {
      0 => tr('Battre les boss des 4 mondes', 'Beat the bosses of all 4 worlds'),
      1 => tr('Battre les boss sous 2000 m : $first', 'Beat the bosses below 2000 m: $first'),
      2 => tr('Battre en Apex les boss des 4 mondes et ceux sous 2000 m : $first', 'Beat in Apex the bosses of all 4 worlds and those below 2000 m: $first'),
      _ => tr('Battre en Apex les boss sous 2000 m : $third', 'Beat in Apex the bosses below 2000 m: $third'),
    };
    final price = [
      tr('${shortNumber(bathyscapheGoldCosts[stage])} d\'or (${Player.worldNames[stage]})', '${shortNumber(bathyscapheGoldCosts[stage])} gold (${Player.worldNames[stage]})'),
      tr('${shortNumber(bathyscapheScaleCosts[stage])} écailles', '${shortNumber(bathyscapheScaleCosts[stage])} scales'),
      tr('${shortNumber(bathyscaphePearlCosts[stage])} perles', '${shortNumber(bathyscaphePearlCosts[stage])} pearls'),
      if (bathyscapheNacreCosts[stage] > 0) tr('${bathyscapheNacreCosts[stage]} nacres noires', '${bathyscapheNacreCosts[stage]} black nacre'),
    ].join(', ');
    final steps = [
      _ascension(
          title: tr('Arriver à l\'ascension $minAsc', 'Reach ascension $minAsc'),
          done: p.ascensions >= minAsc,
          detail: tr('Tu en es à ${p.ascensions}. La prochaine se fait au niveau ${p.currentAscensionLevel}, bouton « Ascension » de l\'accueil.',
              'You are at ${p.ascensions}. The next one is at level ${p.currentAscensionLevel}, "Ascension" button on the home screen.')),
      DepthStep(
          title: '$bosses ($done/$need)',
          detail: apex
              ? tr('Active le mode Apex dans « Préparer la plongée ». Tous pendant la même ascension.', 'Turn on Apex mode in "Prepare the dive". All in the same ascension.')
              : tr('Tous pendant la même ascension.', 'All in the same ascension.'),
          done: done >= need,
          button: apex && !p.apexMode ? tr('Activer le mode Apex', 'Turn on Apex mode') : tr('Voir les boss', 'See the bosses'),
          action: apex && !p.apexMode ? DepthAction.apex : DepthAction.bosses,
          world: switch (stage) { 1 => 0, 3 => 2, _ => null },
          sunken: stage.isOdd ? true : null),
      DepthStep(
          title: tr('Acheter le Bathyscaphe niveau $level', 'Buy the Bathyscaphe level $level'),
          detail: tr('Au Port. Il coûte $price.', 'At the Port. It costs $price.'),
          done: false,
          button: tr('Voir le Bathyscaphe', 'See the Bathyscaphe'),
          action: DepthAction.bathyscaphe),
    ];
    final here = p.world + 1;
    return DepthHelp._(
        'depth:abyss$stage:${steps.where((s) => s.done).length}',
        here > level
            ? tr('Sous 2000 m, ce monde demande le Bathyscaphe niveau $here. D\'abord le niveau $level :',
                'Below 2000 m this world needs Bathyscaphe level $here. First, level $level:')
            : tr('Sous 2000 m, il te faut le Bathyscaphe.', 'Below 2000 m you need the Bathyscaphe.'),
        steps);
  }
}

/// Le capitaine montre les étapes cochées. Renvoie l'étape dont le bouton a été touché ; toucher à côté ferme.
Future<DepthStep?> showDepthHelp(BuildContext context, DepthHelp help) {
  final next = help.next;
  return showDialog<DepthStep>(
    context: context,
    barrierColor: const Color(0xB3052338),
    useSafeArea: false,
    builder: (d) => CaptainSays(
      message: help.message,
      body: Column(children: [
        for (final (i, s) in help.steps.indexed) _StepRow(number: i + 1, step: s, current: s == next),
      ]),
      button: next.button,
      onDone: () => Navigator.pop(d, next),
      onRefuse: () => Navigator.pop(d),
    ),
  );
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.step, required this.current});
  final int number;
  final DepthStep step;
  final bool current;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: current ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: current ? Sea.coral : Sea.border, width: current ? 3 : 1.5),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (step.done)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32), size: 24)
          else
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: current ? Sea.coral : Sea.inkSoft),
              child: Text('$number', style: gameText(13, Colors.white)),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(step.title, style: gameText(current ? 16 : 14.5, current ? Sea.ink : Sea.inkSoft, height: 1.3)),
              if (current)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(step.detail, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
            ]),
          ),
        ]),
      );
}

/// La ligne « Trop profond ! » : on la touche pour revoir les étapes.
class DepthLine extends StatelessWidget {
  const DepthLine({super.key, required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white, width: 2)),
          child: Row(children: [
            const Icon(Icons.warning_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13.5))),
            const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 24),
          ]),
        ),
      );
}
