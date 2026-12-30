import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../data/road.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'account_sheet.dart' show showPanel;
import 'endgame_sheets.dart';
import 'theme.dart';
import 'voie_screen.dart';

/// L'ascension : ce qu'on gagne, ce qu'on garde, ce qui repart de zéro, et le défi du prochain cycle.
/// Renvoie true si le joueur a fait l'ascension.
Future<bool> showAscensionSheet(BuildContext context, Player player) async {
  final done = await showWoodSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => _Ascension(player: player, scroll: scroll),
      ),
    ),
  );
  return done == true;
}

const _gain = Color(0xFF1E7A41);

class _Ascension extends StatelessWidget {
  const _Ascension({required this.player, required this.scroll});
  final Player player;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final need = p.currentAscensionLevel;
    final leveled = p.level >= need, locked = p.ascensionNeedsBathyscaphe;
    final capped = p.ascensions >= Player.maxAscensions;
    final ready = p.canAscend;
    final boost = p.hasCardToBoost;
    final stage = p.bathyscapheStageRequired;
    // En dessous du niveau demandé, on montre ce que donnerait le premier palier.
    final at = leveled ? p.level : need;
    final pearls = (p.pearlsAt(at) * p.pearlGainMult).round();
    final chest = nextBigChest(p.bestLevelEver), left = chest - p.bestLevelEver;
    final now = p.ascensionGoldMult, after = now + 0.5 + p.pendingAscensionBossBonus;
    final nowS = p.ascensionScaleMult;
    String x(double m) => '×${m.toStringAsFixed(2).dec}';
    final relocked = [for (var w = 1; w < Player.playableWorlds; w++) if (p.ascensions >= Player.worldAscensions[w]) w];
    return Column(children: [
      Expanded(
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          children: [
            const Text('Ascension', style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            _Climb(player: p, need: need),
            // Le prochain blocage, annoncé à l'avance.
            if (p.nextBathyscapheGate case (final asc, final level)?) ...[
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const GameIcon('bathyscaphe', size: 22),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(tr('Ascension $asc : bathyscaphe niveau $level requis', 'Ascension $asc: bathyscaphe level $level required'),
                      textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ]),
            ],
            const SizedBox(height: 14),
            if (capped) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: Sea.row(0, rare: true),
                child: Row(children: [
                  const GameIcon('ascension', size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                        tr('Ascension maximale atteinte (${Player.maxAscensions}) pour le moment !',
                            'Maximum ascension reached (${Player.maxAscensions}) for now!'),
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
            ] else if (locked) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
                decoration: Sea.row(0, rare: true),
                child: Column(children: [
                  Row(children: [
                    const GameIcon('bathyscaphe', size: 44),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          tr('Pour passer à l\'ascension ${p.ascensions + 1}, il te faut le bathyscaphe au niveau $stage (tu as le niveau ${p.bathyscapheStage}).',
                              'To reach ascension ${p.ascensions + 1}, you need the bathyscaphe at level $stage (yours is level ${p.bathyscapheStage}).'),
                          style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  RopeButton(label: tr('Voir le bathyscaphe', 'See the bathyscaphe'), width: 250, height: 50, fontSize: 17, onTap: () => showBathyscapheSheet(context, p)),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            // Les gains, en grand.
            Row(children: [
              _Prize(icon: 'pearl', value: '+${shortNumber(pearls)}', label: tr('perles', 'pearls')),
              const SizedBox(width: 8),
              _Prize(icon: 'star', value: '+${p.starsIfAscendNow}', label: p.starsIfAscendNow > 1 ? tr('étoiles', 'stars') : tr('étoile', 'star')),
              const SizedBox(width: 8),
              if (boost)
                _Prize(icon: 'card', value: tr('+1 niveau', '+1 level'), label: tr('carte au choix', 'card of your choice'))
              else
                _Prize(icon: 'pearl', value: '+100', label: tr('perles bonus', 'bonus pearls')),
            ]),
            if (!boost) ...[
              const SizedBox(height: 6),
              Text(tr('Toutes tes cartes sont au maximum : des perles à la place.', 'All your cards are at max level: pearls instead.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
            ],
            const SizedBox(height: 10),
            _Box(
              children: [
                _Change('card', tr('Un tirage de carte', 'A card draw')),
                _Change('coin', tr('Or et XP', 'Gold and XP'), x(now), x(after)),
                _Change('scale', tr('Écailles et perles', 'Scales and pearls'), x(nowS), x(nowS + 0.25)),
              ],
            ),
            const SizedBox(height: 8),
            // Rester un peu plus : la route paie chaque nouveau niveau, une seule fois.
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              decoration: Sea.row(0, rare: true),
              child: Row(children: [
                const GameIcon('chest', size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      tr('Encore $left niveau${left > 1 ? 'x' : ''} avant le grand coffre du niveau $chest', '$left more level${left > 1 ? 's' : ''} to the great chest of level $chest'),
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14.5)),
                ),
              ]),
            ),
            _Title(tr('Tu gardes', 'You keep'), Color(0xFF11998D), Icons.verified_rounded),
            _Chips([
              tr('Cartes et doublons', 'Cards and duplicates'),
              tr('Écailles et perles', 'Scales and pearls'),
              tr('Bestiaire et succès', 'Bestiary and achievements'),
              if (p.fleet.isNotEmpty) tr('Bateaux et marins', 'Boats and sailors'),
              if (p.ascensions >= 3) ...['Monuments', 'Aquarium', tr('Compagnons', 'Companions'), tr('Étoiles', 'Stars')],
              if (p.bathyscapheStage > 0) 'Bathyscaphe',
            ], const Color(0xFFDFF6F2), const Color(0xFF0B6F66)),
            _Title(tr('Ça repart de zéro', 'Starts from scratch'), Sea.coralShadow, Icons.refresh_rounded),
            _Chips([tr('Niveau', 'Level'), tr('Or', 'Gold'), tr('Canne à pêche', 'Fishing rod'), tr('Appâts', 'Bait'), tr('Boss (ils reviennent)', 'Bosses (they come back)')], Color(0xFFFFE9E1), Color(0xFFA83F22)),
            if (relocked.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final w in relocked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    const Icon(Icons.lock_clock_rounded, color: Sea.coralShadow, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(tr('${Player.worldNames[w]} : de nouveau au niveau ${Player.worldMinLevels[w]}', '${Player.worldNames[w]}: again at level ${Player.worldMinLevels[w]}'),
                          style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                  ]),
                ),
            ],
            if (p.fleet.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(tr('Les cales de tes bateaux sont récoltées juste avant.', 'Your boats\' holds are collected right before.'),
                  style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13.5)),
            ],
            if (p.voie case final v?) ...[
              _Title(tr('Voie de ce cycle', 'This cycle\'s path'), _path, Icons.explore_rounded),
              _VoieTile(voie: v),
            ] else if (p.ascensions >= 1) ...[
              _Title(tr('Pas encore de voie pour ce cycle', 'No path for this cycle yet'), _path, Icons.explore_rounded),
              Center(
                child: RopeButton(
                    label: tr('Choisir ma voie', 'Choose my path'), width: 240, height: 50, fontSize: 17, onTap: () => chooseCyclePath(context, p)),
              ),
            ],
            _Title(tr('Une fois monté, tu choisis ta voie', 'Once up, you choose your path'), _path, Icons.alt_route_rounded),
            Row(children: [
              for (final v in Voie.values)
                Expanded(
                  child: Column(children: [
                    voiePortrait(v, 62),
                    Text(v.label, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 13)),
                  ]),
                ),
            ]),
            if (p.oaths.isNotEmpty) ...[
              _Title(p.oaths.length > 1 ? tr('Défis en cours', 'Current challenges') : tr('Défi en cours', 'Current challenge'), _violet,
                  Icons.local_fire_department_rounded),
              for (final o in Oath.values.where(p.oaths.contains)) _CurrentOath(player: p, oath: o),
            ],
            if (p.ascensions >= Player.oathMinAscension - 1) ...[
              _Title(tr('Défis du prochain cycle', 'Challenges for the next cycle'), _violet, Icons.local_fire_department_rounded),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(tr('Avec un défi, le changeur d\'écailles en or est fermé.', 'With a challenge on, the scales-to-gold exchange is closed.'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              for (final o in Oath.values) _OathTile(player: p, oath: o),
            ],
          ],
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
          child: RopeButton(
            label: ready
                ? tr('Faire l\'ascension', 'Ascend')
                : capped
                    ? tr('Ascension max (${Player.maxAscensions})', 'Max ascension (${Player.maxAscensions})')
                    : leveled
                        ? tr('Bathyscaphe $stage requis', 'Bathyscaphe $stage required')
                        : tr('Niveau $need requis', 'Level $need required'),
            width: 280,
            height: 58,
            fontSize: 20,
            color: ready ? Sea.coral : const Color(0xFFAFC3C7),
            shadow: ready ? Sea.coralShadow : const Color(0xFF8CA4A9),
            trailing: ready ? null : const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock_rounded, color: Colors.white, size: 22)),
            onTap: ready ? () => _leave(context) : null,
          ),
        ),
      ),
    ]);
  }

  /// Une dernière question qui rappelle ce qu'on perd. La voie se choisit une fois monté.
  Future<void> _leave(BuildContext context) async {
    if (!await _confirmAscension(context, player) || !context.mounted) return;
    player.ascend();
    Navigator.pop(context, true);
  }
}

/// « Es-tu sûr ? » : tout ce qui sera perdu, en rouge, avec les vrais montants.
Future<bool> _confirmAscension(BuildContext context, Player p) async {
  final golds = [p.gold0, p.gold2, p.gold3, p.gold4];
  final relocked = [for (var w = 1; w < Player.playableWorlds; w++) if (p.ascensions >= Player.worldAscensions[w]) w];
  Widget loss(String icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          GameIcon(icon, size: 30),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: _loss, fontWeight: FontWeight.w900, fontSize: 15.5))),
        ]),
      );
  final sure = await showPanel<bool>(
    context,
    (d) => [
      const GameIcon('ascension', size: 60),
      const SizedBox(height: 8),
      Text(tr('Es-tu sûr de vouloir faire une ascension ?', 'Are you sure you want to ascend?'),
          textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20)),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: const Color(0xFFFFE9E1), borderRadius: BorderRadius.circular(16), border: Border.all(color: _loss, width: 3)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('TU VAS PERDRE', 'YOU WILL LOSE'), textAlign: TextAlign.center, style: const TextStyle(color: _loss, fontWeight: FontWeight.w900, fontSize: 19, letterSpacing: 1)),
          const SizedBox(height: 6),
          if (golds.every((g) => g <= 0)) loss('coin', tr('Tout ton or', 'All your gold')),
          for (var w = 0; w < golds.length; w++)
            if (golds[w] > 0)
              loss('coin', golds.where((g) => g > 0).length > 1
                  ? tr('${shortNumber(golds[w])} or (${Player.worldNames[w]})', '${shortNumber(golds[w])} gold (${Player.worldNames[w]})')
                  : tr('Tout ton or : ${shortNumber(golds[w])}', 'All your gold: ${shortNumber(golds[w])}')),
          loss('star', tr('Ton niveau ${p.level} (retour au niveau 1)', 'Your level ${p.level} (back to level 1)')),
          loss('rod', tr('Toutes les améliorations de ta canne', 'Every upgrade on your rod')),
          if (p.bait != null || p.bait2 != null) loss('shop', tr('Tes appâts en cours', 'Your active bait')),
          loss('target', tr('Tes boss vaincus (ils reviennent)', 'Your beaten bosses (they come back)')),
          for (final w in relocked)
            loss('globe', tr('${Player.worldNames[w]} : fermé jusqu\'au niveau ${Player.worldMinLevels[w]}', '${Player.worldNames[w]}: closed until level ${Player.worldMinLevels[w]}')),
        ]),
      ),
      const SizedBox(height: 10),
      Text(tr('Tes cartes, écailles, perles et bateaux restent.', 'Your cards, scales, pearls and boats stay.'),
          textAlign: TextAlign.center, style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
      const SizedBox(height: 14),
      RopeButton(label: tr('Oui, je monte', 'Yes, ascend'), width: 230, height: 52, fontSize: 18, color: Sea.coral, shadow: Sea.coralShadow, onTap: () => Navigator.pop(d, true)),
      const SizedBox(height: 10),
      RopeButton(label: tr('Non, pas maintenant', 'No, not now'), width: 230, height: 48, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => Navigator.pop(d, false)),
    ],
  );
  return sure == true;
}

const _loss = Color(0xFFC0261B);

/// La montée : le niveau actuel vers le niveau demandé.
class _Climb extends StatelessWidget {
  const _Climb({required this.player, required this.need});
  final Player player;
  final int need;

  @override
  Widget build(BuildContext context) {
    final n = player.ascensions;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6B4FB3), Color(0xFF2C6E9B)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const GameIcon('ascension', size: 40),
          const SizedBox(width: 10),
          // Avec de grands niveaux, le texte rétrécit pour rester dans la case.
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FitText(tr('Niveau ${player.level} sur $need', 'Level ${player.level} of $need'), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.05)),
              Text(n == 0 ? tr('Première ascension', 'First ascension') : tr('Déjà $n faite${n > 1 ? 's' : ''}', 'Already done $n time${n > 1 ? 's' : ''}'),
                  style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 14, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        ProgressLine(value: player.level / need, color: Sea.gold, height: 12),
      ]),
    );
  }
}

class _Prize extends StatelessWidget {
  const _Prize({required this.icon, required this.value, required this.label});
  final String icon, value, label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF6DC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF2C24E), width: 2),
          ),
          child: Column(children: [
            GameIcon(icon, size: 36),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
        ),
      );
}

class _Box extends StatelessWidget {
  const _Box({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: Sea.row(0),
        child: Column(children: children),
      );
}

/// Une ligne « avant, après » : l'ancienne valeur en gris, la nouvelle en vert.
class _Change extends StatelessWidget {
  const _Change(this.icon, this.label, [this.before = '', this.after = '']);
  final String icon, label, before, after;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          GameIcon(icon, size: 26),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14.5))),
          if (before.isNotEmpty) ...[
            Text(before, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 14.5)),
            const Icon(Icons.chevron_right_rounded, color: Sea.inkSoft, size: 20),
          ],
          if (after.isNotEmpty)
            Flexible(child: Text(after, textAlign: TextAlign.right, style: const TextStyle(color: _gain, fontWeight: FontWeight.w900, fontSize: 14.5))),
        ]),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text, this.color, this.icon);
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
        child: Row(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 17)),
        ]),
      );
}

class _Chips extends StatelessWidget {
  const _Chips(this.labels, this.fill, this.ink);
  final List<String> labels;
  final Color fill, ink;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final l in labels)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(14)),
            child: Text(l, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13.5)),
          ),
      ]);
}

const _violet = Color(0xFF7A4DB8);
const _path = Color(0xFF0B6C82);

/// La voie suivie : son marin, ce qu'elle donne et ce qu'elle coûte.
class _VoieTile extends StatelessWidget {
  const _VoieTile({required this.voie});
  final Voie voie;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFDFF6F2), borderRadius: BorderRadius.circular(16), border: Border.all(color: _path, width: 3)),
        child: Row(children: [
          voiePortrait(voie, 62),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(voie.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5)),
              Text(voie.gain, style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
              if (voie.cost.isNotEmpty) Text(voie.cost, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
        ]),
      );
}

/// Les cinq rangs d'un défi : le niveau à atteindre et ce qu'il ajoute. Un rang gagné est plein, et un rang qui
/// n'ajoute plus rien porte un tiret.
class _Ranks extends StatelessWidget {
  const _Ranks({required this.player, required this.oath, this.reached = 0});
  final Player player;
  final Oath oath;

  /// Rang qu'on gagnerait en faisant l'ascension maintenant.
  final int reached;

  static String _levelLabel(int lv) => lv >= 1000 && lv % 1000 == 0 ? '${lv ~/ 1000}k' : shortNumber(lv);

  @override
  Widget build(BuildContext context) {
    // Au maximum, tout est plein.
    final rank = player.oathMaxed(oath) ? Oath.maxRank : player.oathRankOf(oath);
    int gain(int i) => i < rank ? oath.rankGains[i] : player.oathBonusAt(oath, i + 1) - player.oathBonusAt(oath, i);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 4, left: 2),
        child: Text(
            tr(
              'Niveaux requis (${oath.gain.replaceFirst("d'", '').replaceFirst('of ', '')})',
              'Required levels (${oath.gain.replaceFirst("d'", '').replaceFirst('of ', '')})',
            ),
            style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 11)),
      ),
      Row(children: [
        for (var i = 0; i < Oath.maxRank; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              decoration: BoxDecoration(
                color: i < rank ? _violet : (i < reached ? const Color(0xFFFFE7A6) : const Color(0xFFF1E8FB)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: i >= rank && i < reached ? Sea.rare : Colors.transparent, width: 2),
              ),
              child: Column(children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_levelLabel(Oath.rankLevels[i]),
                      style: TextStyle(color: i < rank ? const Color(0xEEFFFFFF) : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5)),
                ),
                const SizedBox(height: 1),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(gain(i) > 0 ? '+${gain(i)}${oath.unit}' : '-',
                      style: TextStyle(color: i < rank ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
                ),
              ]),
            ),
          ),
        ],
      ]),
    ]);
  }
}

/// Cocher un défi dont tous les rangs sont gagnés : la contrainte sans la récompense.
Future<bool> _confirmMaxed(BuildContext context, Player p, Oath oath) async {
  final sure = await showPanel<bool>(
    context,
    (d) => [
      Text(tr('Aucune récompense en plus', 'No further reward'),
          textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20)),
      const SizedBox(height: 10),
      Text(
          tr('Tu as déjà le maximum sur « ${oath.label} » (+${p.oathBonus(oath)}${oath.unit} ${oath.gain}). Si tu le coches, tu auras la difficulté en plus, mais aucune récompense supplémentaire.',
              'You already have the maximum for “${oath.label}” (+${p.oathBonus(oath)}${oath.unit} ${oath.gain}). If you turn it on, you get the handicap but no extra reward.'),
          textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15)),
      if (p.allOathsLevel < Oath.skinLevel) ...[
        const SizedBox(height: 8),
        Text(
            tr('Seule exception : il compte pour le bateau astral, avec les 4 défis à la fois au niveau ${Oath.skinLevel}.',
                'One exception: it counts for the Astral boat, with all 4 challenges at once at level ${Oath.skinLevel}.'),
            textAlign: TextAlign.center, style: const TextStyle(color: _violet, fontWeight: FontWeight.w800, fontSize: 13.5)),
      ],
      const SizedBox(height: 14),
      RopeButton(label: tr('Ne pas le cocher', 'Leave it off'), width: 230, height: 52, fontSize: 18, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => Navigator.pop(d, false)),
      const SizedBox(height: 10),
      RopeButton(label: tr('Le cocher quand même', 'Turn it on anyway'), width: 230, height: 48, fontSize: 16, color: Sea.coral, shadow: Sea.coralShadow, onTap: () => Navigator.pop(d, true)),
    ],
  );
  return sure == true;
}

/// Un défi en cours : le rang visé, et le bouton pour abandonner.
class _CurrentOath extends StatelessWidget {
  const _CurrentOath({required this.player, required this.oath});
  final Player player;
  final Oath oath;

  @override
  Widget build(BuildContext context) {
    final rank = player.oathRankOf(oath), reached = Oath.rankAt(player.level);
    final next = max(rank, reached);
    final maxed = player.oathMaxed(oath);
    final currentBonus = player.oathBonus(oath);
    final reachedBonus = reached > rank ? player.oathBonusAt(oath, reached) : currentBonus;
    final nextGain = next < Oath.maxRank ? player.oathBonusAt(oath, next + 1) - player.oathBonusAt(oath, next) : 0;
    return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Sea.cream, borderRadius: BorderRadius.circular(16), border: Border.all(color: _violet, width: 3)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(oath.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5))),
            TextButton(
              onPressed: () => player.dropOath(oath),
              child: Text(tr('Abandonner', 'Give up'), style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800)),
            ),
          ]),
          if (currentBonus > 0 && !maxed)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                tr('Bonus acquis : +$currentBonus${oath.unit} ${oath.gain}', 'Earned bonus: +$currentBonus${oath.unit} ${oath.gain}'),
                style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
          Text(
              !maxed && reached > rank
                  ? tr(
                      'Rang ${Oath.rankNames[reached - 1]} gagné si tu fais l\'ascension maintenant : +$reachedBonus${oath.unit} ${oath.gain} au total.',
                      'Rank ${Oath.rankNames[reached - 1]} earned if you ascend now: +$reachedBonus${oath.unit} ${oath.gain} total.',
                    )
                  : !maxed && next < Oath.maxRank
                      ? tr(
                          'Rang ${Oath.rankNames[next]} au niveau ${Oath.rankLevels[next]} : +$nextGain${oath.unit} ${oath.gain}.',
                          'Rank ${Oath.rankNames[next]} at level ${Oath.rankLevels[next]}: +$nextGain${oath.unit} ${oath.gain}.',
                        )
                      : tr('Maximum atteint : +$currentBonus${oath.unit} ${oath.gain}, acquis pour toujours. Il n\'y a plus rien à gagner, tu peux abandonner sans rien perdre.', 'Maxed out: +$currentBonus${oath.unit} ${oath.gain}, yours forever. Nothing left to earn, you can give up without losing anything.'),
              style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
          const SizedBox(height: 8),
          _Ranks(player: player, oath: oath, reached: reached),
        ]),
    );
  }
}

class _OathTile extends StatelessWidget {
  const _OathTile({required this.player, required this.oath});
  final Player player;
  final Oath oath;

  @override
  Widget build(BuildContext context) {
    final on = player.nextOaths.contains(oath);
    final bonus = player.oathBonus(oath);
    return GestureDetector(
      onTap: () async {
        Feel.select();
        // Plus rien à gagner : on le dit avant de cocher.
        if (!on && player.oathMaxed(oath) && !await _confirmMaxed(context, player, oath)) return;
        player.toggleNextOath(oath);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFF1E8FB) : Sea.cream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? _violet : const Color(0xFFDCCFEA), width: on ? 3 : 2),
        ),
        child: Column(children: [
          Row(children: [
            Icon(on ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: _violet, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(oath.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5)),
                Text(oath.penalty, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w700, fontSize: 13.5)),
                if (player.oathMaxed(oath))
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFFFE7A6), borderRadius: BorderRadius.circular(10), border: Border.all(color: Sea.rare, width: 2)),
                    child: Text(tr('MAXIMUM : aucune récompense en plus', 'MAXED: no further reward'),
                        style: const TextStyle(color: Color(0xFF7A5200), fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                Text(player.oathMaxed(oath) ? tr('Ton bonus de +$bonus${oath.unit} ${oath.gain} reste toujours actif.', 'Your +$bonus${oath.unit} ${oath.gain} bonus stays active.') : bonus > 0 ? tr('Bonus gagné : +$bonus${oath.unit} ${oath.gain}', 'Bonus earned: +$bonus${oath.unit} ${oath.gain}') : tr('Chaque rang donne plus ${oath.gain}, pour toujours', 'Each rank gives more ${oath.gain.replaceFirst('of ', '')}, forever'),
                    style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          _Ranks(player: player, oath: oath),
        ]),
      ),
    );
  }
}
