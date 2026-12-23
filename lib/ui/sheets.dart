import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../data/achievements.dart';
import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import '../game/fish_painter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../lang.dart';
import '../state/boards.dart';
import '../state/online.dart';
import '../state/updates.dart';
import '../state/player.dart';
import 'boss_book.dart';
import 'fx.dart' show MasteryBadge;
import 'stats_sheet.dart' show showStatsSheet;
import 'theme.dart';
import 'profile_sheet.dart';
import 'weekly.dart';

export 'ascension_sheet.dart';
export 'bestiary.dart';
export 'cards_sheet.dart';
export 'settings_sheet.dart';
export 'shop_sheet.dart' show showShopSheet;
export 'stats_sheet.dart';

/// Un poisson dessiné, pour les menus.
class FishIcon extends StatelessWidget {
  const FishIcon({
    super.key,
    required this.species,
    this.size = 80,
    this.silhouette = false,
    this.grey = false,
    this.variant = Variant.normal,
    this.mutation = Mutation.aucune,
  });

  final Species species;
  final double size;
  final bool silhouette;

  /// Silhouette grise : espèce connue, variante pas encore attrapée (le noir = espèce inconnue).
  final bool grey;
  final Variant variant;
  final Mutation mutation;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.6,
      child: CustomPaint(painter: _FishPainter(species, silhouette || grey, variant, mutation, grey: grey)),
    );
  }
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.s, this.silhouette, this.variant, this.mutation, {this.grey = false});
  final bool grey;

  final Species s;
  final bool silhouette;
  final Variant variant;
  final Mutation mutation;

  @override
  void paint(Canvas canvas, Size size) {
    final len = min(size.width * 0.78, size.height * 0.85 / max(0.3, fishHeightRatio(s)));
    drawFish(canvas, s, Offset(size.width * 0.54, size.height / 2),
        length: len, silhouette: silhouette, silhouetteColor: grey ? const Color(0xFF9DB0BA) : const Color(0xFF10202E), showMouth: false, variant: variant, mutation: mutation, wobble: 2);
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) =>
      old.s != s || old.silhouette != silhouette || old.grey != grey || old.variant != variant || old.mutation != mutation;
}

const _sheetColor = Color(0xFFFFFDF7);

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color, {this.solid = false});

  final String text;
  final Color color;

  /// Fond plein et texte blanc : lisible par-dessus une autre case.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: solid ? color : color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: solid ? Colors.white : color, fontWeight: FontWeight.bold, fontSize: solid ? 12.5 : null)),
    );
  }
}

Future<void> showUpgradesSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    backgroundColor: _sheetColor,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                switch (player.world) {
                  1 => tr('Canne en os', 'Bone rod'),
                  2 => tr('Canne d\'obsidienne', 'Obsidian rod'),
                  3 => tr('Canne stellaire', 'Stellar rod'),
                  _ => tr('Améliorations', 'Upgrades'),
                },
                style: Sea.titleStyle,
              ),
            ),
            const SizedBox(height: 12),
            if (player.bathyscapheStage <= player.world && player.ascensions >= bathyscapheMinAsc.first && player.rodAllMaxed())
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECEFF1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF90A4AE), width: 2),
                ),
                child: Row(children: [
                  const Icon(Icons.lock_rounded, color: Color(0xFF607D8B), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('Surcharge de canne', 'Rod overcharge'),
                          style: const TextStyle(color: Color(0xFF546E7A), fontWeight: FontWeight.w900, fontSize: 15)),
                      Text(
                        tr('Demande le bathyscaphe niveau ${player.world + 1} (tu es au ${player.bathyscapheStage}), à partir de ${bathyscapheMinAsc[player.world]} ascensions.',
                            'Needs bathyscaphe level ${player.world + 1} (you are at ${player.bathyscapheStage}), from ${bathyscapheMinAsc[player.world]} ascensions.'),
                        style: const TextStyle(color: Color(0xFF546E7A), fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ]),
                  ),
                ]),
              ),
            if (player.bathyscapheStage > player.world && player.ascensions >= bathyscapheMinAsc[player.world])
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFE8EAF6), Color(0xFFE1F5FE)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: player.rodAllMaxed() ? const Color(0xFF4527A0) : const Color(0xFF90A4AE),
                    width: 2,
                  ),
                ),
                child: player.rodAllMaxed()
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                              child: Text(tr('Surcharge de canne', 'Rod overcharge'),
                                  style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                            ),
                            Text('${player.currentRodOvercharge}/10',
                                style: const TextStyle(color: Color(0xFF4527A0), fontWeight: FontWeight.w900, fontSize: 14)),
                          ]),
                          const SizedBox(height: 6),
                          for (final line in [
                            player.currentRodOvercharge >= 10
                                ? tr('+30 % d\'or', '+30% gold')
                                : tr('+${player.currentRodOvercharge * 3} % d\'or (+3 % / niv.)', '+${player.currentRodOvercharge * 3}% gold (+3% / lv.)'),
                            player.currentRodOvercharge >= 10
                                ? tr('+30 % d\'air', '+30% air')
                                : tr('+${player.currentRodOvercharge * 3} % d\'air (+3 % / niv.)', '+${player.currentRodOvercharge * 3}% air (+3% / lv.)'),
                            player.currentRodOvercharge >= 10
                                ? tr('+30 % de vitesse', '+30% speed')
                                : tr('+${player.currentRodOvercharge * 3} % de vitesse (+3 % / niv.)', '+${player.currentRodOvercharge * 3}% speed (+3% / lv.)'),
                            player.currentRodOvercharge >= 10
                                ? tr('Abysses 2000–4000 m ouverts', 'Abyss 2000–4000 m open')
                                : tr('Niv. 10 : ouvre 2000–4000 m', 'Lv. 10: opens 2000–4000 m'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                line,
                                style: const TextStyle(
                                  color: Color(0xFF2E7D32),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          if (player.currentRodOvercharge < 10) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              height: 36,
                              child: FilledButton(
                                onPressed: player.gold >= player.rodOverchargeCost()
                                    ? () {
                                        Feel.play(Sfx.legendaire);
                                        player.buyRodOvercharge();
                                      }
                                    : null,
                                child: Text(
                                  tr('Surcharger : ${shortNumber(player.rodOverchargeCost())} or', 'Overcharge: ${shortNumber(player.rodOverchargeCost())} gold'),
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          Icon(Icons.lock_rounded, color: Color(0xFF607D8B), size: 22),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr('Surcharge de canne', 'Rod overcharge'),
                              style: TextStyle(color: Color(0xFF546E7A), fontWeight: FontWeight.w900, fontSize: 15),
                            ),
                          ),
                        ],
                      ),
              ),
            for (final u in [...Upgrade.values]..sort((a, b) => a.unlockLevel - b.unlockLevel))
              if (player.upgradeVisible(u) && (player.level >= u.unlockLevel || player.levelOf(u) > 0 || u == Upgrade.coque))
                _UpgradeTile(player: player, upgrade: u),
            if (Upgrade.values.any((u) => u != Upgrade.coque && player.upgradeVisible(u) && u.maxLevel > 0 && player.level < u.unlockLevel && player.levelOf(u) == 0))
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  tr('Nouvelle amélioration au niveau ${Upgrade.values.where((u) => u != Upgrade.coque && player.upgradeVisible(u) && u.maxLevel > 0 && player.level < u.unlockLevel).map((u) => u.unlockLevel).reduce(min)}', 'New upgrade at level ${Upgrade.values.where((u) => u != Upgrade.coque && player.upgradeVisible(u) && u.maxLevel > 0 && player.level < u.unlockLevel).map((u) => u.unlockLevel).reduce(min)}'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.inkSoft),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Le dessin de chaque amélioration, dans assets/ui/icons.
const _upgradeArt = {
  Upgrade.poumons: 'poumons',
  Upgrade.plomb: 'plomb',
  Upgrade.criee: 'criee',
  Upgrade.ferrage: 'ferrage',
  Upgrade.lanterne: 'lanterne',
  Upgrade.moulinet: 'moulinet',
  Upgrade.esquive: 'frole',
  Upgrade.coque: 'coque',
  Upgrade.epuisette: 'epuisette',
  Upgrade.flotteur: 'flotteur',
  Upgrade.grattoir: 'grattoir',
  Upgrade.combinaison: 'combinaison',
  Upgrade.cuillere: 'cuillere',
  Upgrade.boiteAppats: 'boite',
  Upgrade.discretion: 'discretion',
  Upgrade.harponOs: 'harpon',
  Upgrade.cage: 'cage',
  Upgrade.refroidisseur: 'glaciere',
  Upgrade.trempeDoree: 'trempe',
  Upgrade.pinceThermique: 'pince',
  Upgrade.ancreGravite: 'ancre_gravite',
  Upgrade.prismeAstral: 'prisme',
  Upgrade.filConstellation: 'fil_etoiles',
  Upgrade.scaphandre: 'scaphandre',
  Upgrade.hydrodynamisme: 'hydro',
};

/// À quoi sert l'amélioration, en une petite phrase.
String _upgradeHint(Upgrade u) => switch (u) {
      Upgrade.poumons => tr('Plus de souffle pour plonger', 'More breath to dive'),
      Upgrade.plomb => tr('L\'hameçon descend plus vite', 'The hook goes down faster'),
      Upgrade.criee => tr('Tes poissons se vendent plus cher', 'Your fish sell for more'),
      Upgrade.ferrage => tr('Zone verte plus large au ferrage', 'Wider green zone when reeling'),
      Upgrade.lanterne => tr('Plus de lumière dans le noir', 'More light in the dark'),
      Upgrade.moulinet => tr('L\'hameçon suit mieux ton doigt', 'The hook follows your finger faster'),
      Upgrade.esquive => tr('Frôler un poisson rapporte plus', 'Grazing a fish pays more'),
      Upgrade.coque => tr('Ouvre la fosse, sous 1200 m', 'Opens the trench, below 1200 m'),
      Upgrade.epuisette => tr('Rattrape parfois un poisson raté', 'Sometimes saves a lost fish'),
      Upgrade.flotteur => tr('Plus d\'XP à chaque plongée', 'More XP on every dive'),
      Upgrade.grattoir => tr('Plus d\'écailles par poisson', 'More scales per fish'),
      Upgrade.combinaison => tr('Les chocs coûtent moins d\'air', 'Hits cost less air'),
      Upgrade.cuillere => tr('Plus de poissons argentés, dorés…', 'More silver and golden fish'),
      Upgrade.boiteAppats => tr('Tes appâts durent plus longtemps', 'Your bait lasts longer'),
      Upgrade.discretion => tr('Plus dur pour le poisson qui te chasse', 'Harder for the fish hunting you'),
      Upgrade.harponOs => tr('Perce les carapaces plus vite', 'Breaks shells faster'),
      Upgrade.cage => tr('Protège des prédateurs', 'Protects from predators'),
      Upgrade.refroidisseur => tr('La lave te gêne moins', 'Lava bothers you less'),
      Upgrade.trempeDoree => tr('Une trempe sans faute vaut plus d\'or', 'A flawless quench pays more'),
      Upgrade.pinceThermique => tr('Trempe plus facile', 'Easier quenching'),
      Upgrade.ancreGravite => tr('Résiste aux trous noirs', 'Resists black holes'),
      Upgrade.prismeAstral => tr('Des éclipses plus longues', 'Longer eclipses'),
      Upgrade.filConstellation => tr('Plus de temps pour relier les étoiles', 'More time to link the stars'),
      Upgrade.scaphandre => tr('Moins d\'air perdu sous 2000 m', 'Less air lost below 2000 m'),
      Upgrade.hydrodynamisme => tr('Les accélérations vont plus loin', 'Boosts take you further'),
      Upgrade.hamecon => u.description,
    };

/// Une case comme au quai : le dessin, le nom et l'effet en haut, une petite phrase, puis le gros bouton.
class _UpgradeTile extends StatelessWidget {
  const _UpgradeTile({required this.player, required this.upgrade});

  final Player player;
  final Upgrade upgrade;

  @override
  Widget build(BuildContext context) {
    final lvl = player.levelOf(upgrade);
    final over = upgrade.canOvercharge && lvl >= upgrade.maxLevel;
    final maxed = !upgrade.canOvercharge && lvl >= upgrade.maxLevel;
    final lock = lvl > 0
        ? null
        : !player.upgradeOpen(upgrade)
            ? 'Ascension 1'
            : player.level < upgrade.unlockLevel
                ? tr('Niveau ${upgrade.unlockLevel}', 'Level ${upgrade.unlockLevel}')
                : null;
    final cost = player.upgradeCost(upgrade);
    final isNew = !player.seenUpgrades.contains(upgrade.name);
    // Au-delà du dernier effet utile, la surcharge ne donne plus que de l'or : on n'écrit que ça.
    final beyond = upgrade.overflowAt(lvl + 1) > 0;
    String goldBonus(int level) => '+${(upgrade.overflowAt(level) * 100).round()}$pct';
    final effect = maxed
        ? upgrade.effectAt(lvl)
        : beyond
            ? tr('${goldBonus(lvl)}  »  ${goldBonus(lvl + 1)} d\'or', '${goldBonus(lvl)}  »  ${goldBonus(lvl + 1)} gold')
            : '${upgrade.effectValue(lvl)}  »  ${upgrade.effectValue(lvl + 1)}${upgrade.effectUnit}';
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FBFB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: over ? Sea.gold : Sea.border, width: 2.5),
        ),
        // Toutes les cases ont la même taille et le bouton ne bouge jamais, quels que soient les chiffres.
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: over ? const [Color(0xFFFFF8E1), Color(0xFFFFE9AE)] : const [Color(0xFFE2F8FB), Color(0xFFABE4EE)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15.5)),
            ),
            child: Row(children: [
              GameIcon(_upgradeArt[upgrade] ?? 'rod', size: 66),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FitText(upgrade.label, style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, color: Sea.ink, fontSize: 19)),
                  FitText(effect, style: const TextStyle(color: Color(0xFF0F8EA0), fontWeight: FontWeight.w900, fontSize: 15)),
                  const SizedBox(height: 4),
                  Row(children: [
                    // En surcharge, la barre reste pleine : la case garde sa taille.
                    Expanded(child: ProgressLine(value: over ? 1 : lvl / max(1, upgrade.maxLevel), color: over ? Sea.gold : Sea.teal)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: FitText(
                        over ? '+${lvl - upgrade.maxLevel}' : '$lvl/${upgrade.maxLevel}',
                        style: TextStyle(color: over ? Sea.coralShadow : Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FitText(_upgradeHint(upgrade),
                  align: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              SizedBox(
                height: 48,
                child: HoldToRepeat(
                  can: () => player.canBuy(upgrade),
                  // La rafale s'arrête en arrivant à la surcharge ; un nouvel appui long continue sans fin.
                  stage: () => player.levelOf(upgrade) >= upgrade.maxLevel,
                  act: () {
                    player.buy(upgrade);
                    Feel.select();
                    Feel.play(Sfx.clic, volume: 0.4);
                  },
                  builder: (onTap) => FilledButton(
                    onPressed: onTap,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: maxed
                          ? const Text('Max', style: TextStyle(fontSize: 17))
                          : lock != null
                              // Cadenas : ce qui manque pour l'acheter.
                              ? Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.lock_rounded, size: 18),
                                  const SizedBox(width: 6),
                                  Text(lock, style: const TextStyle(fontSize: 17)),
                                ])
                              : Row(mainAxisSize: MainAxisSize.min, children: [
                                  Text(tr('Améliorer · ${_short(cost)}', 'Upgrade · ${_short(cost)}'), style: const TextStyle(fontSize: 17)),
                                  const SizedBox(width: 6),
                                  const GameIcon('coin', size: 22),
                                ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
      // « Nouveau » toujours dans le coin en haut à droite de la carte.
      if (isNew) Positioned(right: 4, top: -6, child: _Tag(tr('Nouveau', 'New'), Sea.coralShadow, solid: true)),
    ]);
  }
}

/// Série de connexion : sept jours de récompenses, celle du jour à ramasser.
Future<void> showStreakSheet(BuildContext context, Player player, int day) {
  var claimed = false;
  // Toucher à côté ferme aussi le cadeau : il est alors ramassé quand même.
  return showWoodSheet(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => PopScope(
        canPop: true,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Le cadeau du jour', 'Gift of the day'), style: Sea.titleStyle, textAlign: TextAlign.center),
              Text(tr('Jour $day de ta série. Reviens demain pour le suivant !', 'Day $day of your streak. Come back tomorrow for the next one!'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft)),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var d = 1; d <= 7; d++) _StreakTile(player: player, day: d, today: day, claimed: claimed),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: RopeButton(
                  label: tr('Récupérer', 'Collect'),
                  width: 200,
                  onTap: () {
                    if (claimed) return;
                    Feel.play(Sfx.pieces);
                    Feel.medium();
                    player.claimStreak(day);
                    set(() => claimed = true);
                    // Le temps de voir la case cochée, puis on ferme.
                    Future.delayed(const Duration(milliseconds: 700), () {
                      if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
                    });
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    ),
  ).then((_) {
    if (claimed) return;
    Feel.play(Sfx.pieces);
    player.claimStreak(day);
  });
}

class _StreakTile extends StatelessWidget {
  const _StreakTile({required this.player, required this.day, required this.today, required this.claimed});

  final Player player;
  final int day, today;
  final bool claimed;

  @override
  Widget build(BuildContext context) {
    final r = StreakReward.values[day - 1];
    final isToday = day == today;
    final past = day < today || (isToday && claimed);
    final ms = player.ascensionScaleMult;
    final amount = r.big
        ? r.label
        : r.gold > 0
            ? _short(player.streakGold(r))
            : r.scales > 0
                ? _short(player.streakScales(r))
                : '${(r.pearls * ms).round()}';
    // Jours 2 et 7 : une carte, en grand, bordure dorée et fond doré.
    final border = isToday ? Sea.coral : (r.big ? Sea.gold : Sea.border);
    final tile = Container(
      width: day == 7 ? 152 : 70,
      height: 106,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: r.big && !past
            ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3C4), Color(0xFFFFE08A)])
            : null,
        color: r.big && !past ? null : (isToday ? const Color(0xFFFFF6EF) : (past ? Sea.rowA : Sea.cream)),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: isToday || r.big ? 3 : 2),
        boxShadow: r.big && !past ? [BoxShadow(color: Sea.gold.withValues(alpha: 0.6), blurRadius: 12, spreadRadius: 1)] : null,
      ),
      child: Stack(alignment: Alignment.center, children: [
        Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text(tr('Jour $day', 'Day $day'), style: TextStyle(color: isToday ? Sea.coral : Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 12)),
          const SizedBox(height: 4),
          Row(mainAxisSize: MainAxisSize.min, children: [
            GameIcon(r.icon, size: r.big ? 34 : 28),
            if (r.big && r.pearls > 0) ...[
              const SizedBox(width: 6),
              const GameIcon('pearl', size: 26),
            ],
          ]),
          const SizedBox(height: 2),
          // « Nouvelle carte » passe sur deux lignes plutôt que de rétrécir.
          Text(r.big && r.pearls > 0 ? '$amount + ${(r.pearls * ms).round()}' : amount,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: r.big ? 12 : 14, height: 1.05)),
        ]),
      ]),
    );
    if (!past) return tile;
    // Coche posée sur le coin, sans cacher le gain.
    return Stack(clipBehavior: Clip.none, children: [
      tile,
      Positioned(
        right: -5,
        top: -5,
        child: Container(
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: const Icon(Icons.check_circle_rounded, color: Sea.teal, size: 24),
        ),
      ),
    ]);
  }
}

/// Récapitulatif « Butin de plongée » (maquette du style final) : profondeur, trouvailles, multiplicateur et gains.
Future<void> showDiveLoot(BuildContext context,
    {required double depth,
    required List<Catch> catches,
    required List<ChestReward> chests,
    required double mult,
    int pearls = 0,
    String? title}) {
  final lootTitle = title ?? tr('Butin de plongée', 'Dive loot');
  if (chests.isNotEmpty) Feel.play(Sfx.coffre);
  final gold = catches.fold<int>(0, (a, c) => a + c.value) + chests.fold<int>(0, (a, r) => a + r.gold);
  final scales = catches.fold<int>(0, (a, c) => a + c.scales) + chests.fold<int>(0, (a, r) => a + r.scales);
  final nacre = catches.fold<int>(0, (a, c) => a + c.blackNacre);
  final xp = catches.fold<int>(0, (a, c) => a + c.xp);
  // Les compteurs attendent « Récupérer » : les pièces y voleront à ce moment-là.
  final gains = {'coin': gold, 'scale': scales, 'xp': xp, if (nacre > 0) 'black_nacre': nacre, if (pearls > 0) 'pearl': pearls};
  Wallet.hold(gains);
  int count(ChestTier t) => chests.where((r) => r.tier == t).length;
  final tiles = <(String, String, int)>[
    if (catches.isNotEmpty) ('fish', catches.length > 1 ? tr('Poissons', 'Fish') : tr('Poisson', 'Fish'), catches.length),
    if (count(ChestTier.bouteille) > 0) ('bottle', count(ChestTier.bouteille) > 1 ? tr('Bouteilles', 'Bottles') : tr('Bouteille', 'Bottle'), count(ChestTier.bouteille)),
    if (count(ChestTier.coffre) > 0) ('chest', count(ChestTier.coffre) > 1 ? tr('Coffres', 'Chests') : tr('Coffre', 'Chest'), count(ChestTier.coffre)),
    if (count(ChestTier.grosCoffre) > 0) ('chest', tr('Gros coffre', 'Big chest'), count(ChestTier.grosCoffre)),
    if (count(ChestTier.nid) > 0) ('chest', tr('Œufs de géant', 'Giant eggs'), count(ChestTier.nid)),
    if (count(ChestTier.perleFeu) > 0) ('pearl', tr('Perles de feu', 'Fire pearls'), count(ChestTier.perleFeu)),
    if (count(ChestTier.piece) > 0) ('coin', tr('Pièces anciennes', 'Ancient coins'), count(ChestTier.piece)),
  ];
  Widget line(String icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          GameIcon(icon, size: 26),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.w800))),
          Text(value, style: const TextStyle(color: Sea.ink, fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      );
  var flown = false;
  // Toucher à côté ferme aussi le butin : les gains volent quand même vers les compteurs.
  return showDialog(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => PopScope(canPop: true, child: Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(lootTitle, style: Sea.titleStyle)),
            if (depth > 0) ...[
              const SizedBox(height: 4),
              Text(tr('REMONTÉ DE ${depth.round()} M', 'BACK FROM ${depth.round()} M'),
                  style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w800, letterSpacing: 1.5, fontSize: 13)),
            ],
            const SizedBox(height: 14),
            if (tiles.isNotEmpty)
              Row(
                children: [
                  for (var i = 0; i < tiles.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                        child: _LootTile(
                            icon: tiles[i].$1,
                            label: tiles[i].$2,
                            count: tiles[i].$3,
                            fish: tiles[i].$1 == 'fish' ? catches.reduce((a, b) => b.value > a.value ? b : a).species : null)),
                  ],
                ],
              ),
            if (mult > 1.001) ...[
              const SizedBox(height: 12),
              CustomPaint(
                painter: _DashedBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    Expanded(
                        child: Text(tr('Esquives', 'Dodges'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 17))),
                    Text('×${mult.toStringAsFixed(1).dec}',
                        style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 26)),
                  ]),
                ),
              ),
            ],
            if (catches.any((c) => !c.species.boss && c.speciesCount > 0)) ...[
              const SizedBox(height: 12),
              Flexible(child: _LootSpecies(catches)),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: Sea.row(0),
              child: Column(children: [
                line('coin', tr('Or', 'Gold'), '+${shortNumber(gold)}'),
                if (scales > 0) line('scale', tr('Écailles', 'Scales'), '+${shortNumber(scales)}'),
                if (pearls > 0) line('pearl', tr('Boss errant', 'Roaming boss'), '+${shortNumber(pearls)}'),
                if (nacre > 0) line('black_nacre', tr('Nacre noire', 'Black nacre'), '+${shortNumber(nacre)}'),
                if (xp > 0) line('xp', 'XP', '+${shortNumber(xp)}'),
              ]),
            ),
            const SizedBox(height: 16),
            Builder(
              builder: (bctx) => RopeButton(
                  label: tr('Récupérer', 'Collect'),
                  width: 210,
                  height: 58,
                  onTap: () {
                    final rb = bctx.findRenderObject() as RenderBox?;
                    final from = rb == null ? Offset.zero : rb.localToGlobal(rb.size.center(Offset.zero));
                    Feel.play(Sfx.pieces);
                    flown = true;
                    Wallet.fly(ctx, from, gains);
                    Navigator.pop(ctx);
                  }),
            ),
          ],
        ),
      ),
    ),)
  ).then((_) {
    if (flown) return;
    if (!context.mounted) return Wallet.release(gains);
    Feel.play(Sfx.pieces);
    final size = MediaQuery.sizeOf(context);
    Wallet.fly(context, Offset(size.width / 2, size.height / 2), gains);
  });
}

/// Les espèces remontées, chacune avec ses étoiles et son propre compteur.
class _LootSpecies extends StatelessWidget {
  const _LootSpecies(this.catches);
  final List<Catch> catches;

  @override
  Widget build(BuildContext context) {
    final bySpecies = <Species, List<Catch>>{};
    for (final c in catches) {
      if (!c.species.boss && c.speciesCount > 0) (bySpecies[c.species] ??= []).add(c);
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 160),
      child: SingleChildScrollView(
        child: Column(children: [
          for (final (i, MapEntry(key: s, value: list)) in bySpecies.entries.indexed)
            Container(
              margin: EdgeInsets.only(top: i == 0 ? 0 : 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: Sea.row(i + 1),
              child: Row(children: [
                FishIcon(species: s, size: 44),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(list.length > 1 ? '${s.name} ×${list.length}' : s.name,
                        style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5))),
                SizedBox(
                    width: 92,
                    child: MasteryBadge(count: list.map((c) => c.speciesCount).reduce(max), up: list.any((c) => c.masteryUp))),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _LootTile extends StatelessWidget {
  const _LootTile({required this.icon, required this.label, required this.count, this.fish});
  final String icon, label;
  final int count;

  /// Tuile des poissons : le plus précieux, dessiné.
  final Species? fish;

  @override
  Widget build(BuildContext context) => Container(
        height: 104,
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
        decoration: Sea.row(0),
        child: Stack(children: [
          Positioned(
              right: 2,
              top: 0,
              child: Text('×$count', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15))),
          Center(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              fish != null ? FishIcon(species: fish!, size: 70) : GameIcon(icon, size: 48),
              const SizedBox(height: 6),
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14))),
            ]),
          ),
        ]),
      );
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFE6F8F6));
    final path = Path()..addRRect(rr.deflate(1));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Sea.teal;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 14) {
        canvas.drawPath(m.extractPath(d, d + 8), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

/// Après l'ascension : une carte améliorée d'un niveau, à choisir parmi 3.
/// Défis du jour : trois missions, une récompense chacune, et un bonus pour les trois.
Future<void> showChallengesSheet(BuildContext context, Player player, {bool achievementsFirst = false, int? startTab, VoidCallback? onWeekly}) {
  var tab = startTab ?? (achievementsFirst ? 1 : 0);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => StatefulBuilder(
      builder: (ctx, setTab) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) {
          final list = player.todayChallenges();
          return SafeArea(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Tabs(
                      labels: [tr('Quêtes', 'Quests'), tr('Succès', 'Achievements'), tr('Carnet', 'Logbook')],
                      badges: [player.claimableChallenges > 0, player.claimableAchievements > 0, player.carnetReady],
                      selected: tab,
                      onTap: (i) => setTab(() => tab = i),
                    ),
                    const SizedBox(height: 14),
                    if (tab == 2)
                      _Carnet(player: player)
                    else if (tab == 1) ...[
                      _AchievementsList(player: player),
                    ] else ...[
                      if (player.weeklyUnlocked && onWeekly != null)
                        WeeklyCard(
                          player: player,
                          onDive: () {
                            Navigator.of(ctx).pop();
                            onWeekly();
                          },
                        ),
                      for (var i = 0; i < list.length; i++) _ChallengeTile(player: player, index: i),
                      const SizedBox(height: 6),
                      // Le coffre du jour : une case par quête ramassée, puis on l'ouvre.
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: Sea.row(0, rare: true),
                        child: Row(
                          children: [
                            const GameIcon('chest', size: 58),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(player.challengeBonusClaimed ? tr('Coffre ouvert, à demain !', 'Chest opened, see you tomorrow!') : tr('Coffre du jour', 'Chest of the day'),
                                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
                                const SizedBox(height: 6),
                                Row(children: [
                                  for (var i = 0; i < 3; i++)
                                    Expanded(
                                      child: Container(
                                        height: 10,
                                        margin: EdgeInsets.only(right: i < 2 ? 4 : 0),
                                        decoration: BoxDecoration(
                                          color: i < player.challengeClaimed.where((c) => c).length ? Sea.rare : const Color(0x33CF8806),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                      ),
                                    ),
                                ]),
                                const SizedBox(height: 7),
                                Row(children: [
                                  Text(_short(player.questBonusGold), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                  const SizedBox(width: 3),
                                  const GameIcon('coin', size: 20),
                                  const SizedBox(width: 12),
                                  Text(_short(player.questBonusScales), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                  const SizedBox(width: 3),
                                  const GameIcon('scale', size: 20),
                                ]),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            if (player.allChallengesClaimed && !player.challengeBonusClaimed)
                              FilledButton(
                                onPressed: () {
                                  Feel.play(Sfx.pieces);
                                  player.claimChallengeBonus();
                                },
                                child: Text(tr('Ouvrir', 'Open')),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          );
        },
      ),
    ),
    ),
  );
}

/// Onglets en pastilles (crème et lagon), avec un point corail quand il y a quelque chose à ramasser.
/// Le point est posé par-dessus, dans le coin : qu'il soit là ou non, le mot ne bouge pas.
/// Avec des [icons], chaque dessin est au-dessus de son mot ; et si les onglets ne tiennent plus, la rangée défile.
class Tabs extends StatelessWidget {
  const Tabs({super.key, required this.labels, required this.selected, required this.onTap, this.badges = const [], this.icons = const []});

  final List<String> labels, icons;
  final List<bool> badges;
  final int selected;
  final ValueChanged<int> onTap;

  /// Sous cette largeur, un onglet à dessin n'est plus lisible.
  static const _minIconTab = 62.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(22), border: Border.all(color: Sea.border, width: 2)),
      child: icons.isEmpty
          ? Row(children: [for (var i = 0; i < labels.length; i++) Expanded(child: _tab(i))])
          : LayoutBuilder(builder: (context, box) {
              final width = max(_minIconTab, box.maxWidth / labels.length);
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: width * labels.length > box.maxWidth + 0.5 ? Clip.hardEdge : Clip.none,
                child: Row(children: [for (var i = 0; i < labels.length; i++) SizedBox(width: width, child: _tab(i))]),
              );
            }),
    );
  }

  Widget _tab(int i) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(labels[i],
          maxLines: 1,
          style: TextStyle(color: i == selected ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: icons.isEmpty ? 15 : 12.5)),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Feel.play(Sfx.clic);
        onTap(i);
      },
      child: Stack(clipBehavior: Clip.none, fit: StackFit.passthrough, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(horizontal: 2, vertical: icons.isEmpty ? 9 : 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: i == selected ? Sea.teal : Colors.transparent, borderRadius: BorderRadius.circular(18)),
          child: icons.isEmpty ? text : Column(mainAxisSize: MainAxisSize.min, children: [GameIcon(icons[i], size: 34), const SizedBox(height: 2), text]),
        ),
        if (i < badges.length && badges[i])
          Positioned(
            top: 1,
            right: 1,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: Sea.coral, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
            ),
          ),
      ]),
    );
  }
}

/// Liste des succès : ceux à ramasser d'abord, puis le palier en cours de chaque famille.
class _AchievementsList extends StatelessWidget {
  const _AchievementsList({required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final claimable = achievements.where((a) => player.achDone(a) && !player.achClaimed.contains(a.id)).toList();
    final current = <Achievement>[];
    for (final m in AchMetric.values) {
      final next = achievements.where((a) => a.metric == m && !player.achDone(a)).firstOrNull;
      if (next != null) current.add(next);
    }
    final done = player.achClaimed.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const GameIcon('trophy', size: 30),
        const SizedBox(width: 10),
        Expanded(child: ProgressLine(value: done / achievements.length, color: Sea.rare, height: 14)),
        const SizedBox(width: 10),
        Text(tr('$done sur ${achievements.length}', '$done of ${achievements.length}'),
            style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 15)),
      ]),
      const SizedBox(height: 12),
      for (final a in claimable) _AchievementTile(player: player, a: a),
      for (final a in current) _AchievementTile(player: player, a: a),
      if (claimable.isEmpty && current.isEmpty)
        Text(tr('Tous les succès sont réussis. Chapeau !', 'Every achievement is complete. Hats off!'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700)),
    ]);
  }
}

/// Le carnet de bord : la page en cours en grand, les pages lues au-dessus, la suite cachée.
class _Carnet extends StatelessWidget {
  const _Carnet({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final page = player.carnetPage;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const GameIcon('book', size: 30),
        const SizedBox(width: 10),
        Expanded(child: ProgressLine(value: player.carnetStep / carnet.length, height: 14)),
        const SizedBox(width: 10),
        Text(tr('${player.carnetStep} sur ${carnet.length}', '${player.carnetStep} of ${carnet.length}'),
            style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 15)),
      ]),
      const SizedBox(height: 10),
      if (page == null)
        Parchment(
          child: Text(tr('Tu as rempli tout le carnet. La suite... plus tard.', 'You have filled the whole logbook. To be continued... later.'),
              textAlign: TextAlign.center, style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15)),
        )
      else
        Parchment(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Page ${player.carnetStep + 1} : ${page.title}', 'Page ${player.carnetStep + 1}: ${page.title}'),
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(height: 6),
            Text(tr('« ${page.story} »', '“${page.story}”'), style: const TextStyle(color: Sea.ink, fontStyle: FontStyle.italic, fontSize: 14)),
            const SizedBox(height: 12),
            _AchievementTile(
              player: player,
              a: Achievement('carnet', Tr.same(page.task), const Tr('Mission du carnet', 'Logbook mission'), page.metric, page.goal, scales: page.scales, pearls: page.pearls),
              onClaim: () => player.claimCarnet(),
            ),
          ]),
        ),
      const SizedBox(height: 12),
      for (var i = player.carnetStep - 1; i >= 0; i--)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            const Icon(Icons.check_circle_rounded, color: Sea.teal, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('Page ${i + 1} : ${carnet[i].title}', 'Page ${i + 1}: ${carnet[i].title}'),
                  style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
    ]);
  }
}

class _AchievementTile extends StatelessWidget {
  const _AchievementTile({required this.player, required this.a, this.onClaim});

  final Player player;
  final Achievement a;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final v = player.achValue(a.metric);
    final ready = v >= a.goal;
    String fmt(num n) => n >= 10000 ? _short(n.round()) : '${n.floor()}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ready ? const Color(0xFFFFF6EF) : Sea.rowA,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ready ? Sea.coral : Sea.rowABorder, width: 2),
      ),
      child: Row(children: [
        IconPlate(child: GameIcon(a.metric.icon, size: 36)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
            Text(a.text, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
            const SizedBox(height: 6),
            ProgressLine(value: v / a.goal, color: ready ? Sea.coral : Sea.teal),
            const SizedBox(height: 3),
            Text('${fmt(min(v, a.goal))} / ${fmt(a.goal)}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 10),
        _RewardChips(
          scales: a.scales,
          pearls: a.pearls,
          onClaim: ready
              ? () {
                  Feel.play(Sfx.pieces);
                  Feel.medium();
                  if (onClaim != null) {
                    onClaim!();
                  } else {
                    player.claimAchievement(a);
                  }
                }
              : null,
        ),
      ]),
    );
  }
}

/// Récompense en écailles et perles ; un bouton « Ramasser » quand c'est prêt.
class _RewardChips extends StatelessWidget {
  const _RewardChips({this.scales = 0, this.pearls = 0, this.onClaim});

  final int scales, pearls;
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) {
    final color = onClaim != null ? Colors.white : Sea.inkSoft;
    final col = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (n, icon) in [(scales, 'scale'), (pearls, 'pearl')])
        if (n > 0)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_short(n), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            GameIcon(icon, size: 16),
          ]),
    ]);
    if (onClaim == null) return col;
    return FilledButton(
      style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      onPressed: onClaim,
      child: col,
    );
  }
}

String _questIcon(ChallengeKind k) => switch (k) {
      ChallengeKind.profondeur || ChallengeKind.prisesProfondes => 'rank_depth',
      ChallengeKind.rares || ChallengeKind.variante => 'star',
      ChallengeKind.esquives => 'rank_combo',
      ChallengeKind.coffres => 'chest',
      ChallengeKind.boss => 'rank_boss',
      ChallengeKind.mute => 'power',
      ChallengeKind.espece || ChallengeKind.prises || ChallengeKind.epiqueProfond => 'rank_species',
    };

/// Petit cadre crème derrière une icône de liste.
class IconPlate extends StatelessWidget {
  const IconPlate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(14), border: Border.all(color: Sea.rowABorder, width: 2)),
        child: child,
      );
}

class _ChallengeTile extends StatelessWidget {
  const _ChallengeTile({required this.player, required this.index});
  final Player player;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = player.challenges[index];
    final p = player.challengeProgress[index];
    final done = player.challengeDone(index);
    final claimed = player.challengeClaimed[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: done && !claimed ? const Color(0xFFFFF6EF) : Sea.rowA,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: done && !claimed ? Sea.coral : Sea.rowABorder, width: 2),
      ),
      child: Row(
        children: [
          IconPlate(
            child: claimed
                ? const Icon(Icons.check_rounded, color: Sea.teal, size: 36)
                : c.speciesId != null
                    ? FishIcon(species: speciesById(c.speciesId!), size: 44)
                    : GameIcon(_questIcon(c.kind), size: 36),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.text,
                    style: TextStyle(color: claimed ? Sea.inkSoft : Sea.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 6),
                ProgressLine(value: p / c.goal, color: done && !claimed ? Sea.coral : Sea.teal),
                const SizedBox(height: 3),
                Text('$p / ${c.goal}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (done && !claimed)
            FilledButton(
              onPressed: () {
                Feel.play(Sfx.pieces);
                player.claimChallenge(index);
              },
              child: _QuestReward(player: player, index: index, color: Colors.white),
            )
          else
            _QuestReward(player: player, index: index, color: Sea.inkSoft),
        ],
      ),
    );
  }
}

/// Nombre court : 1 250 → « 1,3 k », 2 400 000 → « 2,4 M », 5 000 000 000 → « 5 Md ».
String _short(int n) => shortNumber(n);

/// Récompense d'une quête : or et écailles, l'un sous l'autre.
class _QuestReward extends StatelessWidget {
  const _QuestReward({required this.player, required this.index, required this.color});
  final Player player;
  final int index;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_short(player.questGold(index)), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          const GameIcon('coin', size: 16),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(_short(player.questScales(index)), style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          const GameIcon('scale', size: 16),
        ]),
        if (player.questPearls(index) > 0)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text('${player.questPearls(index)}', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            const GameIcon('pearl', size: 16),
          ]),
      ]);
}

/// Classements du jeu.
Future<void> showRecordsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (_, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
    pageBuilder: (_, _, _) => _Leaderboard(player: player),
  ));
}

/// Une catégorie de classement : icône, nom, score du joueur (valeur pour trier, texte affiché).
class _Board {
  const _Board(this.icon, this.title, this.value, this.text, this.unit);
  final String icon, title, text, unit;
  final double value;
}

/// Écran Classements, version finale : catégories, Amis / Monde, podium, liste des rangs,
/// et ta position collée en bas. Sans compte, toi seul.
class _Leaderboard extends StatefulWidget {
  const _Leaderboard({required this.player});
  final Player player;

  @override
  State<_Leaderboard> createState() => _LeaderboardState();
}

class _LeaderboardState extends State<_Leaderboard> {
  int _cat = 0;

  final _src = BoardSource.current;

  // Connexion Google ou classement qui arrive pendant qu'on regarde : on redessine.
  void _onGames() => mounted ? setState(() {}) : null;

  /// Fait vivre « mis à jour il y a X min ».
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _src.addListener(_onGames);
    // Rien n'est envoyé à l'ouverture. On recharge seulement si le classement a plus d'une minute :
    // l'onglet regardé d'abord, puis les autres en fond.
    _src.openBoards(_boards[_cat].icon);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => _onGames());
  }

  @override
  void dispose() {
    _clock?.cancel();
    _src.removeListener(_onGames);
    super.dispose();
  }

  /// « Mis à jour il y a 3 min ».
  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return tr('Mis à jour à l\'instant', 'Updated just now');
    if (m < 60) return tr('Mis à jour il y a $m min', 'Updated $m min ago');
    final h = m ~/ 60;
    if (h < 24) return tr('Mis à jour il y a $h h', 'Updated $h h ago');
    final d = h ~/ 24;
    return tr('Mis à jour il y a $d jour${d > 1 ? 's' : ''}', 'Updated $d day${d > 1 ? 's' : ''} ago');
  }

  List<_Board> get _boards {
    final p = widget.player;
    return [
      _Board('rank_gold', tr('Or max', 'Max gold'), p.maxGoldHeld.toDouble(), _short(p.maxGoldHeld), tr('or', 'gold')),
      _Board('rank_depth', tr('Profondeur', 'Depth'), p.bestDepth, '${p.bestDepth.round()}', 'm'),
      _Board('rank_dive', tr('Meilleure plongée', 'Best dive'), p.bestDiveGold.toDouble(), _short(p.bestDiveGold), tr('or', 'gold')),
      // Espèces et variantes : chaque espèce découverte, plus chaque variante trouvée.
      _Board('rank_species', tr('Espèces et variantes', 'Species and variants'), p.speciesAndVariants.toDouble(), _short(p.speciesAndVariants), tr('trouvailles', 'finds')),
      _Board('rank_size', tr('Plus gros poisson', 'Biggest fish'), p.biggestFishCm, _short(p.biggestFishCm.round()), 'cm'),
      _Board('rank_combo', 'Combo', p.bestCombo.toDouble(), _short(p.bestCombo), tr('esquives', 'dodges')),
      _Board('ascension', 'Ascensions', p.ascensions.toDouble(), _short(p.ascensions), p.ascensions > 1 ? 'ascensions' : 'ascension'),
      _Board('rank_level', tr('Niveau maximum', 'Highest level'), (p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level).toDouble(),
          _short(p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level), tr('niv.', 'lv.')),
      _Board('rank_boss', tr('Boss vaincus', 'Bosses beaten'), p.uniqueBossesScore.toDouble(), _short(p.uniqueBossesScore), tr('boss', 'bosses')),
      _Board('rank_gauntlet', tr('Défilé des boss', 'Boss gauntlet'), p.gauntletScore.toDouble(), _short(p.gauntletScore), tr('boss', 'bosses')),
      _Board('rank_worlds', tr('Mondes et abysses', 'Worlds and abysses'), p.unlockedWorldsScore.toDouble(), '${p.unlockedWorldsScore}', '/ 8'),
    ];
  }

  String _fmt(String board, int raw) => board == 'rank_depth' || board == 'rank_worlds' ? '$raw' : _short(raw);

  @override
  Widget build(BuildContext context) {
    final b = _boards[_cat];
    final key = b.icon;
    final online = _src.boardRows[key];
    // Avec un compte : les vrais joueurs. Sinon (ou en attendant) : toi seul.
    final g = _src;
    // Ton pseudo quand tu es connecté.
    final onlineMe = online?.where((e) => e.me).firstOrNull;
    final meEntry = (name: g.playerName ?? onlineMe?.name ?? tr('Toi', 'You'), score: b.text, me: true, icon: g.myPhoto);
    // Ton record local passe avant un score en ligne pas encore à jour : le haut et le bas concordent.
    final localRaw = Online.scoresOf(widget.player)[b.icon] ?? 0;
    final sorted = online == null
        ? null
        : ([for (final e in online) (row: e, raw: e.me ? max(e.raw, localRaw) : e.raw)]..sort((a, c) => c.raw - a.raw));
    final entries = sorted == null || sorted.isEmpty
        ? [meEntry]
        : [
            for (final e in sorted)
              (name: e.row.name, score: _fmt(b.icon, e.raw), me: e.row.me, icon: g.photoOf(e.row))
          ];
    final meIndex = sorted?.indexWhere((e) => e.row.me) ?? -1;
    final myRank = sorted == null || sorted.isEmpty
        ? 1
        : (meIndex >= 0 ? meIndex + 1 : (_src.boardRank[key] ?? 0));
    return Scaffold(
      backgroundColor: const Color(0xFF0E5C8C),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF5FB8E0), Color(0xFF1E8FB5), Color(0xFF0E5C8C), Color(0xFF06345C)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(
              children: [
                // La flèche en haut à gauche, les statistiques globales du joueur en face.
                Row(children: [
                  const BackArrow(),
                  const Spacer(),
                  RopeButton(
                    label: tr('Mes stats', 'My stats'),
                    height: 42,
                    fontSize: 15,
                    color: Sea.teal,
                    shadow: Sea.tealShadow,
                    onTap: () {
                      Feel.play(Sfx.clic);
                      showStatsSheet(context, widget.player);
                    },
                  ),
                ]),
                const SizedBox(height: 8),
                // Le même panneau crème que les autres menus.
                Expanded(
                  child: WoodPanel(
                    padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
                    child: Column(children: [
                      Text(tr('Classements', 'Leaderboards'), style: Sea.titleStyle),
                      const SizedBox(height: 8),
                      // Catégories.
                      SizedBox(
                        height: 98,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.zero,
                          itemCount: _boards.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final sel = i == _cat;
                            return GestureDetector(
                              onTap: () {
                                Feel.select();
                                setState(() => _cat = i);
                                // Actualisation en cours : cet onglet passe devant les autres.
                                _src.focus = _boards[i].icon;
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 82,
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                decoration: BoxDecoration(
                                  color: sel ? const Color(0xFFFFF6EF) : Sea.rowA,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: sel ? Sea.coral : Sea.rowABorder, width: sel ? 3 : 2),
                                ),
                                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  GameIcon(_boards[i].icon, size: 38),
                                  const SizedBox(height: 2),
                                  // Les noms longs passent à la ligne au lieu d'être coupés.
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: Text(_boards[i].title,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w800, height: 1.1)),
                                  ),
                                ]),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Actualisation en cours : une petite roue, pour que le joueur sache que ça arrive.
                      // Sinon : l'âge du classement affiché.
                      if (_src.online && !_src.boardLoading(key) && _src.signedIn && _src.boardsAt != null && online != null && online.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: Sea.barBack, borderRadius: BorderRadius.circular(14)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.update_rounded, color: Sea.inkSoft, size: 16),
                              const SizedBox(width: 6),
                              Text(_ago(_src.boardsAt!), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                            ]),
                          ),
                        ),
                      if (_src.online && _src.boardLoading(key))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: Sea.barBack, borderRadius: BorderRadius.circular(14)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Sea.inkSoft)),
                              SizedBox(width: 8),
                              Text(tr('Actualisation…', 'Updating…'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
                            ]),
                          ),
                        ),
                      // Sans réseau ou sans compte : tes records seulement, et on le dit.
                      if (!_src.online || ((online == null || online.isEmpty) && !_src.boardLoading(key)))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: Sea.barBack, borderRadius: BorderRadius.circular(14)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.cloud_off_rounded, color: Sea.inkSoft, size: 18),
                              const SizedBox(width: 6),
                              Flexible(child: Text(
                                  !_src.online
                                      ? (online == null || online.isEmpty ? tr('Hors ligne : tes records seulement', 'Offline: your records only') : tr('Hors ligne : dernier classement connu', 'Offline: last known leaderboard'))
                                      : (_src.signedIn ? tr('Classement indisponible : tes records seulement', 'Leaderboard unavailable: your records only') : tr('Non connecté : tes records seulement', 'Not signed in: your records only')),
                                  style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13))),
                            ]),
                          ),
                        ),
                      const SizedBox(height: 8),
                      // Le podium défile avec la liste : sur un petit téléphone, il ne l'écrase pas.
                      Expanded(
                        // Glisser vers le bas : actualisation tout de suite, même avant la minute.
                        child: RefreshIndicator(
                          color: Sea.coral,
                          onRefresh: () {
                            _src.focus = b.icon;
                            return _src.refreshBoards();
                          },
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.zero,
                            children: [
                              // Podium : 2e, 1er, 3e.
                              // Le podium dessiné, chacun debout sur sa marche.
                              Center(
                                child: SizedBox(
                                  width: 264,
                                  height: 272,
                                  child: Stack(children: [
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 0,
                                      height: 162,
                                      child: Image.asset('assets/ui/icons/podium.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
                                    ),
                                    Positioned.fill(
                                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                        _Podium(rank: 2, height: 108, entry: entries.length > 1 ? entries[1] : null, unit: b.unit),
                                        _Podium(rank: 1, height: 162, entry: entries.first, unit: b.unit),
                                        _Podium(rank: 3, height: 108, entry: entries.length > 2 ? entries[2] : null, unit: b.unit),
                                      ]),
                                    ),
                                  ]),
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (var i = 0; i < entries.length; i++)
                                GestureDetector(
                                  onTap: () => entries[i].me ? showMyProfile(context, widget.player) : showProfile(context, entries[i].name),
                                  child: _RankRow(rank: i + 1, entry: entries[i], unit: b.unit),
                                ),
                              for (var i = entries.length; i < 6; i++) _RankRow(rank: i + 1, entry: null, unit: b.unit),
                            ],
                          ),
                        ),
                      ),
                      // Ta position, toujours visible.
                      const SizedBox(height: 4),
                      _RankRow(rank: myRank, entry: meEntry, unit: b.unit, sticky: true),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar rond du joueur (initiale sur fond corail).
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.size = 40, this.me = false, this.icon});
  final String name;
  final double size;
  final bool me;

  /// Photo (PNG en base64), décodée une seule fois.
  final String? icon;
  static final Map<int, Uint8List> _decoded = {};

  @override
  Widget build(BuildContext context) {
    final raw = icon;
    if (raw != null && raw.isNotEmpty) {
      final bytes = _decoded[raw.hashCode] ??= () {
        try {
          return base64Decode(raw.contains(',') ? raw.substring(raw.indexOf(',') + 1) : raw);
        } catch (_) {
          return Uint8List(0);
        }
      }();
      if (bytes.isNotEmpty) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: me ? Sea.coral : Colors.white, width: 2.5),
            image: DecorationImage(image: MemoryImage(bytes), fit: BoxFit.cover),
          ),
        );
      }
    }
    return _letter();
  }

  Widget _letter() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: me ? const [Color(0xFFFFB08F), Sea.coralShadow] : const [Color(0xFF8FE3FF), Color(0xFF2F7BF0)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white, width: 2.5),
        ),
        alignment: Alignment.center,
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.45)),
      );
}

class _Podium extends StatelessWidget {
  const _Podium({required this.rank, required this.height, required this.entry, required this.unit});
  final int rank;
  final double height;
  final ({String name, String score, bool me, String? icon})? entry;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    return GestureDetector(
      onTap: e == null || e.me ? null : () => showProfile(context, e.name),
      child: SizedBox(
      width: 88,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (rank == 1) const Icon(Icons.workspace_premium_rounded, color: Sea.rare, size: 30),
          if (e != null) ...[
            _Avatar(name: e.name, size: rank == 1 ? 58 : 46, me: e.me, icon: e.icon),
            const SizedBox(height: 4),
            Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
            Text('${e.score} $unit',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 12)),
          ] else
            const Text('—', style: TextStyle(color: Sea.inkFaint, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          // La marche, et la place écrite sur ses caisses.
          SizedBox(
            height: height,
            child: Align(
              alignment: const Alignment(0, 0.35),
              child: Text('$rank',
                  style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, shadows: [
                    Shadow(color: Color(0xCC3A2410), blurRadius: 4),
                    Shadow(color: Color(0xFF3A2410), offset: Offset(0, 2)),
                  ])),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.entry, required this.unit, this.sticky = false});
  final int rank;
  final ({String name, String score, bool me, String? icon})? entry;
  final String unit;
  final bool sticky;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final me = e?.me ?? false;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: me ? const Color(0xFFFFF1E0) : Sea.rowA,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: me ? Sea.rare : Sea.rowABorder, width: me ? 2.5 : 1.5),
      ),
      child: Row(children: [
        SizedBox(
          width: 34,
          child: Text(rank > 0 ? '$rank' : '-',
              textAlign: TextAlign.center,
              style: TextStyle(color: rank <= 3 && e != null ? Sea.rareShadow : Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 18)),
        ),
        const SizedBox(width: 8),
        if (e != null) _Avatar(name: e.name, size: 36, me: me, icon: e.icon) else const SizedBox(width: 36),
        const SizedBox(width: 10),
        Expanded(
          child: Text(e?.name ?? '—',
              style: TextStyle(color: e == null ? Sea.inkFaint : Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        if (e != null)
          Text.rich(TextSpan(children: [
            TextSpan(text: e.score, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            TextSpan(text: ' $unit', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
          ])),
        if (e != null && !me) const Icon(Icons.chevron_right_rounded, color: Sea.title, size: 22),
      ]),
    );
  }
}

/// Fenêtre « Nouvelle version disponible ». Renvoie true si le joueur télécharge.
Future<bool?> showUpdateDialog(BuildContext context, NewVersion v) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (d) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.system_update_rounded, color: Sea.teal, size: 44),
          const SizedBox(height: 6),
          Text(tr('Nouvelle version disponible', 'New version available'),
              textAlign: TextAlign.center, style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
          Text(tr('Build ${v.build} (tu as le build ${Updates.installed})', 'Build ${v.build} (you have build ${Updates.installed})'),
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
          if (v.notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 160),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(12)),
              child: SingleChildScrollView(child: Text(v.notes, style: const TextStyle(color: Sea.ink, fontSize: 13))),
            ),
          ],
          const SizedBox(height: 14),
          RopeButton(label: tr('Télécharger', 'Download'), width: 220, height: 54, fontSize: 19, onTap: () => Navigator.pop(d, true)),
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('Plus tard', 'Later'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700))),
        ]),
      ),
    ),
  );
  // Lien direct vers l'APK : le téléphone le télécharge, il n'y a plus qu'à l'ouvrir.
  if (go == true) await launchUrl(Uri.parse(v.url), mode: LaunchMode.externalApplication);
  return go;
}

/// Carte des régions : une coupe de l'océan, de la surface à la fosse, avec ce qu'on y a trouvé.
Future<void> showRegionMap(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
        children: [
          Text(tr('Carte des régions', 'Map of the regions'), style: Sea.titleStyle, textAlign: TextAlign.center),
          Text(tr('${Player.worldNames[player.world]}, ton record : ${player.worldBest.round()} m', '${Player.worldNames[player.world]}, your record: ${player.worldBest.round()} m'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Column(children: [
              for (final z in Zone.of(player.world).where((z) => z.top < abyssDepth || player.abyssUnlockedOf(player.world)))
                _RegionBand(player: player, zone: z),
            ]),
          ),
        ],
      ),
    ),
  );
}

class _RegionBand extends StatelessWidget {
  const _RegionBand({required this.player, required this.zone});

  final Player player;
  final Zone zone;

  @override
  Widget build(BuildContext context) {
    final z = zone;
    final best = player.reachOf(z.world);
    final known = best >= z.top || z == Zone.of(z.world).first;
    final species = Player.speciesOfZone(z);
    final got = species.where((s) => player.bestiary.containsKey(s.id)).length;
    final bosses = bossLadderOf(z.world).where((b) => Zone.at(b.minDepth - 1, z.world) == z).toList();
    final locked = z == Zone.fosse && player.levelOf(Upgrade.coque) == 0;
    final light = z == Zone.of(z.world).first;
    final text = light ? Sea.ink : Colors.white;
    final soft = light ? Sea.inkSoft : const Color(0xCCFFFFFF);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(z.color, Colors.white, light ? 0.45 : 0.08)!, Color.lerp(z.color, Colors.black, 0.15)!],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(known ? z.label : tr('Région inconnue', 'Unknown region'),
                style: TextStyle(color: text, fontWeight: FontWeight.w900, fontSize: 18)),
          ),
          Text(z.bottomless ? tr('${z.top.round()} m et plus', '${z.top.round()} m and more') : tr('${z.top.round()} à ${z.bottom.round()} m', '${z.top.round()} to ${z.bottom.round()} m'),
              style: TextStyle(color: soft, fontWeight: FontWeight.w800)),
        ]),
        if (known) ...[
          const SizedBox(height: 4),
          Text(z.hazardText, style: TextStyle(color: soft, fontSize: 13)),
          if (locked)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  player.ascensions > 0 ? tr('Il faut la coque renforcée pour y entrer.', 'You need the reinforced hull to enter.') : tr('Fermée pour l\'instant : la pression est trop forte.', 'Closed for now: the pressure is too strong.'),
                  style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w800, fontSize: 13)),
            ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(tr('Espèces : $got/${species.length}', 'Species: $got/${species.length}'),
                  style: TextStyle(color: text, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
            for (final b in bosses)
              GestureDetector(
                onTap: () {
                  Feel.play(Sfx.clic);
                  showBossBook(context, player);
                },
                child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 50,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: player.bossesBeaten.contains(b.id) ? Sea.gold : const Color(0x66FFFFFF), width: 2),
                    ),
                    child: Center(
                      child: FishIcon(species: b, size: 40, silhouette: !player.bestiary.containsKey(b.id)),
                    ),
                  ),
                  if (player.bossesBeaten.contains(b.id))
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 11),
                      ),
                    ),
                  Positioned(
                    right: -4,
                    bottom: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(6)),
                      child: Text('${b.minDepth.round()} m',
                          style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ]),
                ),
              ),
          ]),
        ],
        if (player.bestDepthOf(z.world) > 0 && Zone.at(player.bestDepthOf(z.world), z.world) == z) ...[
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.flag_rounded, color: Sea.gold, size: 18),
            const SizedBox(width: 4),
            Text(tr('Ton record est ici : ${player.bestDepthOf(z.world).round()} m', 'Your record is here: ${player.bestDepthOf(z.world).round()} m'),
                style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 13)),
          ]),
        ],
      ]),
    );
  }
}

/// Choix du monde : la mer, puis la mer préhistorique (ascension 2). Les mondes 3 et 4 sont annoncés, verrouillés.
Future<void> showWorldsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  final blurbs = [
    tr('Du lagon à la fosse.', 'From the lagoon to the trench.'),
    tr('On y est chassé : prédateurs en colère, cocons qui évoluent, carapaces à percer. Sa propre canne en os.', 'Here you are hunted: angry predators, evolving cocoons, shells to break. It has its own bone rod.'),
    tr('Chaleur, geysers de magma et ruines d\'orichalque. Canne d\'obsidienne.', 'Heat, magma geysers and orichalcum ruins. Obsidian rod.'),
    tr('Gravité variable, météores, éclipses et constellations. Canne stellaire.', 'Shifting gravity, meteors, eclipses and constellations. Stellar rod.'),
  ];
  const icons = ['sardine', 'ammonite', 'hippocampe_pyro', 'poisson_saturne'];
  const colors = [Color(0xFF1E8FB5), Color(0xFF2A9E8F), Color(0xFFB84A27), Color(0xFF3F3D9E)];
  return showWoodSheet(
    context: context,
    wallet: false,
    isScrollControlled: true,
    builder: (ctx) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(14),
          children: [
            Text(tr('Mondes', 'Worlds'), style: Sea.titleStyle, textAlign: TextAlign.center),
            const SizedBox(height: 10),
            for (var w = 0; w < Player.worldNames.length; w++)
              Builder(builder: (_) {
                final open = player.worldUnlocked(w);
                final soon = w >= Player.playableWorlds;
                final chosen = player.world == w;
                final icon = icons[w];
                return GestureDetector(
                  onTap: open
                      ? () {
                          Feel.play(Sfx.clic);
                          player.setWorld(w);
                          Navigator.of(ctx).pop();
                        }
                      : null,
                  child: Opacity(
                    opacity: open ? 1 : 0.6,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [colors[w], Color.lerp(colors[w], Colors.black, 0.35)!]),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: chosen ? Sea.gold : Colors.white24, width: chosen ? 3 : 2),
                      ),
                      child: Row(children: [
                        SizedBox(
                          width: 56,
                          height: 44,
                          child: (open || w == 1)
                              ? FishIcon(species: speciesById(icon), size: 56)
                              : const GameIcon('lock', size: 36),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(soon && !open ? '???' : Player.worldNames[w],
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
                            const SizedBox(height: 2),
                            Text(
                                open
                                    ? blurbs[w]
                                    : soon
                                        ? tr('Ascension ${Player.worldAscensions[w]} requise', 'Ascension ${Player.worldAscensions[w]} required')
                                        : [
                                            if (player.ascensions < Player.worldAscensions[w])
                                              tr('Ascension ${Player.worldAscensions[w]} requise (${player.ascensions}/${Player.worldAscensions[w]})', 'Ascension ${Player.worldAscensions[w]} required (${player.ascensions}/${Player.worldAscensions[w]})'),
                                            if (player.level < Player.worldMinLevels[w])
                                              tr('Niv. ${Player.worldMinLevels[w]} requis (${player.level}/${Player.worldMinLevels[w]})', 'Lv. ${Player.worldMinLevels[w]} required (${player.level}/${Player.worldMinLevels[w]})'),
                                          ].join(' / '),
                                style: const TextStyle(color: Color(0xDDFFFFFF), fontWeight: FontWeight.w600)),
                            if (open && player.ascensions >= 10 && w <= player.bathyscapheStage) ...[
                              const SizedBox(height: 6),
                              Builder(builder: (_) {
                                final abOpen = player.abyssUnlockedOf(w);
                                final oc = player.rodOverchargeOf(w);
                                final msg = abOpen
                                    ? tr('Surcharge $oc/10', 'Overcharge $oc/10')
                                    : tr('Nécessite Bathyscaphe niveau ${w + 1}', 'Requires Bathyscaphe level ${w + 1}');
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: abOpen ? const Color(0x6611998D) : const Color(0x66000000),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: abOpen ? const Color(0xFF4ADE80) : Colors.white30,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!abOpen) ...[
                                        const Icon(Icons.lock_rounded, color: Color(0xFFFFD54F), size: 13),
                                        const SizedBox(width: 5),
                                      ],
                                      Flexible(
                                        child: Text(
                                          msg,
                                          style: TextStyle(
                                            color: abOpen ? const Color(0xFFA7F3D0) : const Color(0xFFFFECB3),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ]),
                        ),
                        if (chosen) const Icon(Icons.check_circle_rounded, color: Sea.gold, size: 28),
                      ]),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    ),
  );
}
