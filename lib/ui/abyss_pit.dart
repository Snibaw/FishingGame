import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/endgame.dart';
import '../data/species.dart';
import '../game/dive_game.dart' show DiveOutcome;
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/dive_setup.dart';
import '../state/player.dart';
import 'dive_screen.dart';
import 'theme.dart';

/// La Fosse Infinie (Monde 5) : descente sans limite de profondeur avec la Canne de la Fosse,
/// une anomalie aléatoire sur chaque traversée de 500 m, un boss Apex/Cauchemar, et des reliques casino !
Future<void> showAbyssPit(BuildContext context, Player player) async {
  Feel.play(Sfx.clic);
  if (!player.seenFeatures.contains('fosse_intro')) {
    final start = await _pitIntro(context, player);
    if (start != true || !context.mounted) return;
    player.seenFeatures.add('fosse_intro');
  }

  final rng = Random();
  var stage = 0;
  var bankGold = 0.0;
  var bankScales = 0;
  var bankPearls = 0;
  var bankNacre = 0;
  var bankTokens = 0;

  // Bonus de run cumulés via les reliques temporaires de la Fosse.
  var nextApexGamble = false;
  var extraHooks = 0;
  var extraRare = 1.0;
  var extraAir = 0.0;
  var extraDescent = 1.0;
  var nacreDouble = false;
  var nextGuaranteedEpic = false;

  while (context.mounted) {
    stage++;
    final depth = stage * 500;
    final w = (stage - 1) % 4;
    final ladder = bossLadderOf(w);
    final boss = ladder[(stage - 1) % ladder.length];
    final anomaly = PitAnomaly.values[rng.nextInt(PitAnomaly.values.length)];
    // Paliers 1–4 : Normal · Paliers 5–8 : Apex · Paliers 9+ : Extrême (+8 % vitesse par palier).
    final isExtreme = stage >= 9 || (nextApexGamble && stage >= 5);
    final isApex = isExtreme || stage >= 5 || nextApexGamble;
    final extremeMult = isExtreme
        ? (1.0 + max(1, stage - 8) * 0.08 + (nextApexGamble && stage < 9 ? 0.07 : 0.0)).clamp(1.08, 1.8)
        : 1.0;
    final gambleMult = nextApexGamble ? 2.5 : 1.0;
    nextApexGamble = false;

    final go = await _pitStageCard(
      context,
      stage: stage,
      depth: depth,
      worldName: Player.worldNames[w],
      anomaly: anomaly,
      isApex: isApex,
      extremeMult: extremeMult,
      bossName: boss.name,
    );
    if (go != true || !context.mounted) {
      stage--;
      break;
    }

    await Sprites.focus(w);
    Feel.ambience(Ambience.fond, world: w);

    final base = player.prepareDive(rng: rng);
    final pressureAirMult = (1.0 - (stage - 1) * 0.03).clamp(0.65, 1.0);
    final anomalyGoldMult = switch (anomaly) {
      PitAnomaly.courantDore => 3.0,
      PitAnomaly.pressionAbyssale => 2.5,
      _ => 1.0,
    };
    final anomalyScaleMult = anomaly == PitAnomaly.pluieCoffres ? 2.0 : 1.0;

    final fx = base.cards
      ..hooks += extraHooks
      ..rareWeight *= extraRare * (anomaly == PitAnomaly.bancsFrenetiques || anomaly == PitAnomaly.fievreMutante ? 2.0 : 1.0)
      ..variantLuck *= (anomaly == PitAnomaly.bancsFrenetiques ? 2.0 : 1.0)
      ..mutationLuck *= (anomaly == PitAnomaly.fievreMutante ? 2.5 : 1.0)
      ..chestChance *= (anomaly == PitAnomaly.pluieCoffres ? 3.0 : 1.0)
      ..hitCost *= (anomaly == PitAnomaly.bancsFrenetiques ? 1.5 : 1.0)
      ..bubblePity = nextGuaranteedEpic ? base.cards.pityMax : base.cards.bubblePity;
    nextGuaranteedEpic = false;

    // 1) Traversée des 500 m avec anomalie + poissons légendaires : toutes les prises alimentent le butin !
    final startD = ((stage - 1) * 500 % 3500).toDouble();
    final traverseStats = base.copyWith(
      world: w,
      apexMode: isApex,
      pitMode: true,
      abyssOpen: true,
      startDepth: startD,
      diveTime: max(10.0, (base.diveTime + extraAir) * pressureAirMult * (anomaly == PitAnomaly.pressionAbyssale ? 0.8 : 1.0)),
      descentSpeed: base.descentSpeed * extraDescent * (anomaly == PitAnomaly.courantDore ? 1.3 : 1.0),
      lightRadius: base.lightRadius * (anomaly == PitAnomaly.pluieCoffres ? 0.7 : 1.0),
      cards: fx,
    );

    if (!context.mounted) break;
    final runOut = await Navigator.of(context).push(
      MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(player: player, stats: traverseStats)),
    );
    if (runOut != null) {
      for (final h in runOut.catches) {
        final rolled = Catch.roll(
          h.species,
          rng,
          base.sellMultiplier * anomalyGoldMult * gambleMult * (1.0 + stage * 0.25),
          variant: h.variant,
          mutation: h.mutation,
          scaleMult: base.cards.scaleMult * anomalyScaleMult,
        );
        bankGold += rolled.value * 50; // Échelle d'or du Monde 5 (Canne de la Fosse)
        bankScales += rolled.scales;
      }
      if (runOut.chests.isNotEmpty) {
        bankGold += runOut.chests.length * max(50000.0, player.gold5 * 0.04) * anomalyGoldMult;
        bankScales += runOut.chests.length * (150 * stage * anomalyScaleMult).round();
      }
    }

    if (!context.mounted) break;

    // 2) Boss Gardien du palier : Normal (1–4) → Apex (5–8) → Extrême (9+) !
    var bossStats = base.copyWith(
      world: w,
      apexMode: isApex,
      bossSpeedMult: extremeMult,
      pitMode: true,
      abyssOpen: true,
      diveTime: max(12.0, (base.diveTime + extraAir) * pressureAirMult),
      descentSpeed: base.descentSpeed * extraDescent,
      cards: fx,
    );
    // Extrême : aucune carte ne compte, ni rien qui facilite le combat.
    if (isExtreme) bossStats = bossStats.bare();

    final out = await Navigator.of(context).push(
      MaterialPageRoute<DiveOutcome>(builder: (_) => DiveScreen(player: player, stats: bossStats, boss: boss)),
    );
    final r = out?.boss;
    if (r == null || !r.won) {
      // Défaite : 25 % du butin accumulé est conservé.
      bankGold *= 0.25;
      bankScales = (bankScales * 0.25).round();
      bankPearls = (bankPearls * 0.25).round();
      bankNacre = (bankNacre * 0.25).round();
      stage--;
      break;
    }

    // Récompense du palier (croissante sans plafond, alimente l'or de la Canne de la Fosse).
    final mult = (1.0 + stage * 0.55) * gambleMult * extremeMult * (isApex ? 1.5 : 1.0);
    final baseGoldRef = max(500000.0, max(player.gold5 * 0.35, player.cycleBestGold[3] * 10.0));
    final stageGold = baseGoldRef * mult;
    final stageScales = (max(800, player.cycleBestScales[3]) * 0.5 * mult).round();
    final stagePearls = (100 * stage * player.ascensionScaleMult).round();
    final stageNacre = (max(8, player.nacreRecord(30) ~/ 20) * (nacreDouble ? 2 : 1) * (isApex ? 2 : 1));
    bankGold += stageGold;
    bankScales += stageScales;
    bankPearls += stagePearls;
    bankNacre += stageNacre;
    if (stage % 3 == 0) bankTokens++;

    if (!context.mounted) break;
    // Choix d'une relique temporaire (1 parmi 3, 100 % offensif & casino) + Encaisser ou Continuer !
    final pool = [...PitRelic.values]..shuffle(rng);
    final picks = pool.take(3).toList();
    final choice = await _pitBetween(
      context,
      stage: stage,
      depth: depth,
      gold: bankGold,
      scales: bankScales,
      pearls: bankPearls,
      nacre: bankNacre,
      tokens: bankTokens,
      picks: picks,
    );
    if (choice == null) break; // Encaisser 100 % !
    switch (choice) {
      case PitRelic.pariBoss:
        nextApexGamble = true;
      case PitRelic.aimantGeant:
        extraHooks += 3;
        extraRare *= 1.6;
      case PitRelic.deDestin:
        final roll = const [1.5, 2.0, 3.0][rng.nextInt(3)];
        bankGold *= roll;
        bankScales = (bankScales * roll).round();
        bankPearls = (bankPearls * roll).round();
        bankNacre = (bankNacre * roll).round();
      case PitRelic.bulleGarantie:
        nextGuaranteedEpic = true;
      case PitRelic.souffleInfini:
        extraAir += 12;
        extraDescent *= 1.3;
      case PitRelic.jackpotNacre:
        nacreDouble = true;
        bankTokens++;
    }
  }

  Feel.ambience(Ambience.surface, world: player.world);
  await Sprites.focus(player.world);
  player.recordPit(
    stage,
    stage * 500,
    goldGain: bankGold,
    scalesGain: bankScales,
    pearlsGain: bankPearls,
    nacreGain: bankNacre,
    tokensGain: bankTokens,
  );
  if (context.mounted) {
    await _pitEnd(context, stage: stage, depth: stage * 500, gold: bankGold, scales: bankScales, pearls: bankPearls, nacre: bankNacre, tokens: bankTokens);
  }
}

Future<bool?> _pitStageCard(
  BuildContext context, {
  required int stage,
  required int depth,
  required String worldName,
  required PitAnomaly anomaly,
  required bool isApex,
  required double extremeMult,
  required String bossName,
}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              tr('Palier $stage · $depth m', 'Stage $stage · $depth m'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.title, fontSize: 21, fontWeight: FontWeight.w900),
            ),
            Text(
              worldName,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.inkSoft, fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: Sea.row(0, rare: true),
              child: Row(children: [
                GameIcon(anomaly.icon, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      tr('Anomalie : ${anomaly.label}', 'Anomaly: ${anomaly.label}'),
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    Text(
                      anomaly.desc,
                      style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: Sea.row(1),
              child: Row(children: [
                const GameIcon('couronne_apex', size: 28),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    extremeMult > 1.0
                        ? tr('Boss Extrême (+${((extremeMult - 1) * 100).round()} %) : $bossName\nAucune carte ne compte',
                            'Extreme Boss (+${((extremeMult - 1) * 100).round()}%): $bossName\nNo card counts')
                        : isApex
                            ? tr('Boss Apex : $bossName', 'Apex Boss: $bossName')
                            : tr('Boss : $bossName', 'Boss: $bossName'),
                    style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 13),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            RopeButton(
              label: tr('Plonger !', 'Dive!'),
              height: 48,
              fontSize: 17,
              color: Sea.coral,
              shadow: Sea.coralShadow,
              onTap: () => Navigator.pop(d, true),
            ),
            if (stage == 1)
              TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: Text(tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
      ),
    );

/// Explication de La fosse infinie (bouton (i) sur le bandeau).
Future<void> showPitInfo(BuildContext context, Player p) => _pitIntro(context, p, infoOnly: true);

Future<bool?> _pitIntro(BuildContext context, Player p, {bool infoOnly = false}) => showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const GameIcon('fosse_infinie', size: 68),
            const SizedBox(height: 8),
            Text(tr('La fosse infinie', 'The Endless Pit'), style: const TextStyle(color: Sea.title, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(
              tr('Monde extrême sans limite de profondeur ! Utilise ta Canne de la Fosse (sans aides à la capture) : chaque palier de 500 m combine une anomalie aléatoire et un boss, suivi d\'une relique casino. Boss Apex dès le palier 5, Extrême dès le palier 9 : aucune carte ne compte contre eux.\n\n+1 Jeton de Forge tous les 3 paliers.',
                  'Extreme world with no depth cap! Use your Pit Rod (no catch-assist upgrades): every 500 m stage pairs a random anomaly with a boss, followed by a casino relic. Apex bosses from stage 5, Extreme from stage 9: no card counts against those.\n\n+1 Forge Token every 3 stages.'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.3),
            ),
            if (p.pitBestStage > 0) ...[
              const SizedBox(height: 10),
              Text(
                tr('Record : Palier ${p.pitBestStage} (${p.pitBestDepth} m)', 'Best: Stage ${p.pitBestStage} (${p.pitBestDepth} m)'),
                style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ],
            const SizedBox(height: 16),
            if (infoOnly)
              RopeButton(label: 'OK', width: 180, height: 48, fontSize: 17, onTap: () => Navigator.pop(d, false))
            else ...[
              RopeButton(label: tr('Plonger !', 'Dive in!'), width: 220, height: 52, fontSize: 18, color: Sea.coral, shadow: Sea.coralShadow, onTap: () => Navigator.pop(d, true)),
              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Plus tard', 'Later'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800))),
            ],
          ]),
        ),
      ),
    );

Future<PitRelic?> _pitBetween(
  BuildContext context, {
  required int stage,
  required int depth,
  required double gold,
  required int scales,
  required int pearls,
  required int nacre,
  required int tokens,
  required List<PitRelic> picks,
}) =>
    showDialog<PitRelic>(
      context: context,
      barrierDismissible: false,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Palier $stage réussi ! ($depth m)', 'Stage $stage cleared! ($depth m)'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 4,
                children: [
                  _MiniGain('coin', shortNumber(gold)),
                  _MiniGain('scale', shortNumber(scales)),
                  _MiniGain('pearl', shortNumber(pearls)),
                  if (nacre > 0) _MiniGain('black_nacre', shortNumber(nacre)),
                  if (tokens > 0) _MiniGain('jeton_forge', '$tokens'),
                ],
              ),
              const SizedBox(height: 12),
              Text(tr('Choisis une relique pour continuer :', 'Pick a relic to keep going:'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 14)),
              const SizedBox(height: 8),
              for (final (i, r) in picks.indexed)
                GestureDetector(
                  onTap: () {
                    Feel.play(Sfx.carteRare);
                    Navigator.pop(d, r);
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: Sea.row(i, rare: true),
                    child: Row(children: [
                      GameIcon(r.icon, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(r.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14.5)),
                          Text(r.desc, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              const SizedBox(height: 6),
              RopeButton(
                label: tr('Encaisser 100 % et remonter', 'Cash out 100% & surface'),
                height: 48,
                fontSize: 15,
                color: Sea.teal,
                shadow: Sea.tealShadow,
                onTap: () => Navigator.pop(d, null),
              ),
            ]),
          ),
        ),
      ),
    );

Future<void> _pitEnd(
  BuildContext context, {
  required int stage,
  required int depth,
  required double gold,
  required int scales,
  required int pearls,
  required int nacre,
  required int tokens,
}) =>
    showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const GameIcon('fosse_infinie', size: 54),
            const SizedBox(height: 6),
            Text(tr('Fin de la Fosse !', 'Pit run complete!'), style: const TextStyle(color: Sea.title, fontSize: 21, fontWeight: FontWeight.w900)),
            Text(tr('Palier $stage · $depth m', 'Stage $stage · $depth m'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                if (gold > 0) _MiniGain('coin', '+${shortNumber(gold)}'),
                if (scales > 0) _MiniGain('scale', '+${shortNumber(scales)}'),
                if (pearls > 0) _MiniGain('pearl', '+${shortNumber(pearls)}'),
                if (nacre > 0) _MiniGain('black_nacre', '+${shortNumber(nacre)}'),
                if (tokens > 0) _MiniGain('jeton_forge', '+$tokens'),
              ],
            ),
            const SizedBox(height: 16),
            RopeButton(label: 'OK', width: 180, height: 48, fontSize: 17, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );

class _MiniGain extends StatelessWidget {
  const _MiniGain(this.icon, this.label);
  final String icon, label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        GameIcon(icon, size: 20),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
      ]);
}
