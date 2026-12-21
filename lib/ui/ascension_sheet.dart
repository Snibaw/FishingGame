import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'theme.dart';

/// L'ascension : ce qu'on gagne, ce qu'on garde, ce qui repart de zéro, et le défi du prochain cycle.
/// Renvoie true si le joueur a fait l'ascension.
Future<bool> showAscensionSheet(BuildContext context, Player player) async {
  final done = await showWoodSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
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
    final ready = p.level >= need;
    // En dessous du niveau demandé, on montre ce que donnerait le premier palier.
    final at = ready ? p.level : need;
    final pearls = (p.pearlsAt(at) * p.pearlGainMult).round();
    final tier = max(0, p.ascensionTierAt(at));
    final next = ready ? p.nextAscensionTier : null;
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
            const SizedBox(height: 14),
            // Les gains, en grand.
            Row(children: [
              _Prize(icon: 'pearl', value: '+${shortNumber(pearls)}', label: tr('perles', 'pearls')),
              const SizedBox(width: 8),
              _Prize(icon: 'star', value: '+${p.starsIfAscendNow}', label: p.starsIfAscendNow > 1 ? tr('étoiles', 'stars') : tr('étoile', 'star')),
              const SizedBox(width: 8),
              _Prize(icon: 'card', value: tr('+1 niveau', '+1 level'), label: tr('carte au choix', 'card of your choice')),
            ]),
            const SizedBox(height: 10),
            _Box(
              children: [
                _Change('card', Player.ascensionTierNames[tier]),
                _Change('coin', tr('Or et XP', 'Gold and XP'), x(now), x(after)),
                _Change('scale', tr('Écailles et perles', 'Scales and pearls'), x(nowS), x(nowS + 0.25)),
                if (next != null)
                  _Change('trophy', tr('Au niveau $next', 'At level $next'),
                      '', tr('${Player.ascensionTierNames[max(0, p.ascensionTierAt(next))]}, +${shortNumber((p.pearlsAt(next) * p.pearlGainMult).round())} perles', '${Player.ascensionTierNames[max(0, p.ascensionTierAt(next))]}, +${shortNumber((p.pearlsAt(next) * p.pearlGainMult).round())} pearls')),
                if (p.belowBestAscension)
                  _Change('trophy', tr('Au-delà du niveau ${p.bestAscensionLevel} (ton record)', 'Past level ${p.bestAscensionLevel} (your record)'), '', tr('récompenses entières', 'full rewards')),
              ],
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
            if (p.oath case final o?) _CurrentOath(player: p, oath: o),
            if (p.ascensions >= Player.oathMinAscension - 1) ...[
              _Title(tr('Défi du prochain cycle', 'Challenge for the next cycle'), _violet, Icons.local_fire_department_rounded),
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
            label: ready ? tr('Faire l\'ascension', 'Ascend') : tr('Niveau $need requis', 'Level $need required'),
            width: 280,
            height: 58,
            fontSize: 20,
            color: ready ? Sea.coral : const Color(0xFFAFC3C7),
            shadow: ready ? Sea.coralShadow : const Color(0xFF8CA4A9),
            trailing: ready ? null : const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.lock_rounded, color: Colors.white, size: 22)),
            onTap: ready ? () => _confirm(context, pearls) : null,
          ),
        ),
      ),
    ]);
  }

  Future<void> _confirm(BuildContext context, int pearls) async {
    final o = player.nextOath;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Repartir au niveau 1 ?', 'Start again at level 1?'), style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(tr('Tu gagnes ${shortNumber(pearls)} perles. Ton or et ta canne repartent de zéro.', 'You earn ${shortNumber(pearls)} pearls. Your gold and rod start from scratch.'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15)),
            if (o != null) ...[
              const SizedBox(height: 8),
              Text(tr('Défi ${o.label} : ${o.penalty.toLowerCase()}, pendant tout le cycle.', '${o.label} challenge: ${o.penalty.toLowerCase()}, for the whole cycle.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7A4DB8), fontSize: 15, fontWeight: FontWeight.w800)),
            ],
            const SizedBox(height: 16),
            RopeButton(label: tr('Ascension !', 'Ascend!'), width: 220, height: 52, fontSize: 18, onTap: () => Navigator.pop(d, true)),
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Pas encore', 'Not yet'), style: TextStyle(color: Sea.inkSoft))),
          ]),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    player.ascend();
    Navigator.pop(context, true);
  }
}

/// La montée : niveau actuel et les quatre paliers de récompense, sur une même ligne.
class _Climb extends StatelessWidget {
  const _Climb({required this.player, required this.need});
  final Player player;
  final int need;

  @override
  Widget build(BuildContext context) {
    final tiers = player.currentAscensionTiers;
    final last = tiers.last;
    const colors = [Color(0xFFB0BEC5), Color(0xFF4FC3F7), Color(0xFFBA68C8), Color(0xFFFFD54F)];
    // La première moitié de la barre mène au premier palier, l'autre traverse les suivants.
    double pos(int lv) => lv <= need ? 0.5 * lv / need : 0.5 + 0.5 * ((lv - need) / max(1, last - need)).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF6B4FB3), Color(0xFF2C6E9B)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const GameIcon('ascension', size: 40),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Niveau ${player.level}', 'Level ${player.level}'), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, height: 1.05)),
            Text(player.ascensions == 0 ? tr('Première ascension', 'First ascension') : tr('Déjà ${player.ascensions} faite${player.ascensions > 1 ? 's' : ''}', 'Already done ${player.ascensions} time${player.ascensions > 1 ? 's' : ''}'),
                style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 14, fontWeight: FontWeight.w700)),
          ]),
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (_, box) {
          final w = box.maxWidth - 22;
          return SizedBox(
            height: 46,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: 0,
                right: 0,
                top: 6,
                child: Container(height: 10, decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(5))),
              ),
              Positioned(
                left: 0,
                top: 6,
                child: Container(
                    width: max(10, 11 + w * pos(player.level)),
                    height: 10,
                    decoration: BoxDecoration(color: Sea.gold, borderRadius: BorderRadius.circular(5))),
              ),
              for (var i = 0; i < tiers.length; i++)
                Positioned(
                  left: w * pos(tiers[i]) - 14,
                  top: 0,
                  width: 50,
                  child: Column(children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: player.level >= tiers[i] ? colors[i] : const Color(0xFF274A6B),
                        shape: BoxShape.circle,
                        border: Border.all(color: colors[i], width: 3),
                      ),
                      child: player.level >= tiers[i] ? const Icon(Icons.check_rounded, size: 14, color: Color(0xFF1B2F45)) : null,
                    ),
                    const SizedBox(height: 4),
                    Text('${tiers[i]}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                  ]),
                ),
            ]),
          );
        }),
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

/// Les cinq rangs d'un défi : le niveau à atteindre et ce qu'il ajoute. Un rang gagné est plein.
class _Ranks extends StatelessWidget {
  const _Ranks({required this.oath, required this.rank, this.reached = 0});
  final Oath oath;

  /// Rang déjà gagné, et rang qu'on gagnerait en faisant l'ascension maintenant.
  final int rank, reached;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < Oath.maxRank; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                color: i < rank ? _violet : (i < reached ? const Color(0xFFFFE7A6) : const Color(0xFFF1E8FB)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: i >= rank && i < reached ? Sea.rare : Colors.transparent, width: 2),
              ),
              child: Column(children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(tr('Niv. ${Oath.rankLevels[i]}', 'Lv. ${Oath.rankLevels[i]}'),
                      style: TextStyle(color: i < rank ? const Color(0xDDFFFFFF) : Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                Text('+${oath.rankGains[i]}${oath.unit}',
                    style: TextStyle(color: i < rank ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
              ]),
            ),
          ),
        ],
      ]);
}

/// Le défi en cours : le rang visé, et le bouton pour abandonner.
class _CurrentOath extends StatelessWidget {
  const _CurrentOath({required this.player, required this.oath});
  final Player player;
  final Oath oath;

  @override
  Widget build(BuildContext context) {
    final rank = player.oathRankOf(oath), reached = Oath.rankAt(player.level);
    final next = max(rank, reached);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Title(tr('Défi en cours', 'Current challenge'), _violet, Icons.local_fire_department_rounded),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Sea.cream, borderRadius: BorderRadius.circular(16), border: Border.all(color: _violet, width: 3)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(oath.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5))),
            TextButton(
              onPressed: player.dropOath,
              child: Text(tr('Abandonner', 'Give up'), style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800)),
            ),
          ]),
          Text(
              reached > rank
                  ? tr('Rang ${Oath.rankNames[reached - 1]} gagné si tu fais l\'ascension maintenant.', 'Rank ${Oath.rankNames[reached - 1]} earned if you ascend now.')
                  : next < Oath.maxRank
                      ? tr('Rang ${Oath.rankNames[next]} au niveau ${Oath.rankLevels[next]}.', 'Rank ${Oath.rankNames[next]} at level ${Oath.rankLevels[next]}.')
                      : tr('Tous les rangs sont gagnés.', 'Every rank is earned.'),
              style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
          const SizedBox(height: 8),
          _Ranks(oath: oath, rank: rank, reached: reached),
        ]),
      ),
    ]);
  }
}

class _OathTile extends StatelessWidget {
  const _OathTile({required this.player, required this.oath});
  final Player player;
  final Oath oath;

  @override
  Widget build(BuildContext context) {
    final on = player.nextOath == oath;
    final bonus = player.oathBonus(oath);
    return GestureDetector(
      onTap: () {
        Feel.select();
        player.chooseNextOath(oath);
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
            Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: _violet, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(oath.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5)),
                Text(oath.penalty, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w700, fontSize: 13.5)),
                Text(bonus > 0 ? tr('Bonus gagné : +$bonus${oath.unit} ${oath.gain}', 'Bonus earned: +$bonus${oath.unit} ${oath.gain}') : tr('Chaque rang donne plus ${oath.gain}, pour toujours', 'Each rank gives more ${oath.gain.replaceFirst('of ', '')}, forever'),
                    style: const TextStyle(color: _gain, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          _Ranks(oath: oath, rank: player.oathRankOf(oath)),
        ]),
      ),
    );
  }
}
