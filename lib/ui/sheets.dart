import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'abyss_pit.dart';
import 'bubble_line.dart';
import 'dive_share.dart';
import 'firsts.dart';
import 'forge_sheet.dart';
import 'endgame_sheets.dart' show showBathyscapheSheet;
import '../game/feel.dart';
import 'package:material_ui/material_ui.dart';

import '../data/achievements.dart';
import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../game/boat_painter.dart' show BoatArt, RodArt, SailorArt, wornSailor;
import '../game/fish_painter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../lang.dart';
import '../state/boards.dart';
import '../state/online.dart';
import '../state/updates.dart';
import '../state/player.dart';
import '../state/profile.dart';
import 'portrait.dart' show Portrait, gameText;
import 'fx.dart' show MasteryBadge;
import 'stats_sheet.dart' show showStatsSheet;
import 'theme.dart';
import 'anims.dart';
import 'buy_fx.dart';
import 'road.dart' show showChestOpening;
import 'profile_sheet.dart';
import 'skins_sheet.dart' show HookPicture, TrailPicture;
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
            SheetTitle(switch (player.world) {
              1 => tr('Canne en os', 'Bone rod'),
              2 => tr('Canne d\'obsidienne', 'Obsidian rod'),
              3 => tr('Canne stellaire', 'Stellar rod'),
              4 => tr('Canne de la Fosse', 'Pit rod'),
              _ => tr('Améliorations', 'Upgrades'),
            }),
            if (player.forgeUnlocked) ...[
              const SizedBox(height: 10),
              RopeButton(
                label: player.forgeTokens > 0
                    ? tr('Forge des Reliques (${player.forgeTokens} jeton${player.forgeTokens > 1 ? 's' : ''})', 'Relic Forge (${player.forgeTokens} token${player.forgeTokens > 1 ? 's' : ''})')
                    : tr('Forge des Reliques', 'Relic Forge'),
                icon: 'jeton_forge',
                height: 50,
                fontSize: 16,
                color: Sea.coral,
                shadow: Sea.coralShadow,
                onTap: () => showForgeSheet(ctx, player),
              ),
            ] else if (player.ascensions >= 10) ...[
              const SizedBox(height: 10),
              RopeButton(
                label: tr('Forge des Reliques · Bathyscaphe niv. 5', 'Relic Forge · Bathyscaphe lv. 5'),
                icon: 'lock',
                height: 46,
                fontSize: 13.5,
                color: const Color(0xFF9EB3B8),
                shadow: const Color(0xFF7B9399),
                onTap: () => showBathyscapheSheet(ctx, player),
              ),
            ],
            if (Upgrade.values.any((u) => player.upgradeVisible(u) && player.levelOf(u) < u.maxLevel && player.canBuy(u))) ...[
              const SizedBox(height: 10),
              RopeButton(
                label: tr('Tout acheter', 'Buy all'),
                height: 48,
                fontSize: 17,
                color: Sea.teal,
                shadow: Sea.tealShadow,
                onTap: () {
                  final bought = player.buyAllUpgrades();
                  if (bought > 0) {
                    Feel.play(Sfx.pieces);
                    Feel.medium();
                  }
                },
              ),
            ],
            const SizedBox(height: 12),
            if (!player.inPit &&
                player.ascensions >= bathyscapheMinAsc.first &&
                (player.bathyscapheStage > player.world ? player.ascensions >= bathyscapheMinAsc[player.world] : player.rodAllMaxed()))
              _OverchargeTile(key: ValueKey('surcharge ${player.world}'), player: player),
            for (final u in [...Upgrade.values]..sort((a, b) => a.unlockLevel - b.unlockLevel))
              if (player.upgradeVisible(u) && (player.level >= u.unlockLevel || player.levelOf(u) > 0 || u == Upgrade.coque))
                _UpgradeTile(key: ValueKey(u), player: player, upgrade: u),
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
      Upgrade.refroidisseur => tr('La lave te coûte moins d\'air', 'Lava costs you less air'),
      Upgrade.trempeDoree => tr('Une trempe sans faute vaut plus d\'or', 'A flawless quench pays more'),
      Upgrade.pinceThermique => tr('Zone dorée plus large', 'Wider golden zone'),
      Upgrade.ancreGravite => tr('Résiste aux trous noirs', 'Resists black holes'),
      Upgrade.prismeAstral => tr('Des éclipses plus longues', 'Longer eclipses'),
      Upgrade.filConstellation => tr('Plus de temps pour relier les étoiles', 'More time to link the stars'),
      Upgrade.scaphandre => tr('Moins d\'air perdu sous 2000 m', 'Less air lost below 2000 m'),
      Upgrade.hydrodynamisme => tr('Les accélérations vont plus loin', 'Boosts take you further'),
      Upgrade.hamecon => u.description,
    };

/// Une case comme au quai : le dessin, le nom et l'effet en haut, une petite phrase, puis le gros bouton.
class _UpgradeTile extends StatelessWidget {
  const _UpgradeTile({super.key, required this.player, required this.upgrade});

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
    return BuyFx(
      level: lvl,
      soft: true,
      // Avec une surcharge, le dernier niveau normal n'est pas la fin : « MAX » seulement s'il n'y a plus rien à acheter.
      stampAt: upgrade.maxLevel,
      stamp: upgrade.canOvercharge ? tr('SURCHARGE !', 'OVERCHARGE!') : 'MAX',
      child: _Case(
      art: _upgradeArt[upgrade] ?? 'rod',
      title: upgrade.label,
      effect: effect,
      progress: over ? 1 : lvl / max(1, upgrade.maxLevel),
      level: over ? '+${lvl - upgrade.maxLevel}' : '$lvl/${upgrade.maxLevel}',
      hint: _upgradeHint(upgrade),
      golden: over,
      isNew: isNew,
      button: HoldToRepeat(
        can: () => player.canBuy(upgrade),
        // La rafale s'arrête en arrivant à la surcharge ; un nouvel appui long continue sans fin.
        stage: () => player.levelOf(upgrade) >= upgrade.maxLevel,
        act: () {
          player.buy(upgrade);
          Feel.select();
        },
        builder: (onTap) => _CaseButton(
          onTap: onTap,
          max: maxed,
          lock: lock,
          label: tr('Améliorer · ${_short(cost)}', 'Upgrade · ${_short(cost)}'),
        ),
      ),
    ),
    );
  }
}

/// La surcharge de la canne du monde choisi, dans la même case que les améliorations.
class _OverchargeTile extends StatelessWidget {
  const _OverchargeTile({super.key, required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final bathyscaphe = player.bathyscapheStage > player.world;
    final open = bathyscaphe && player.rodAllMaxed();
    final lvl = player.currentRodOvercharge;
    final maxed = lvl >= 10;
    final cost = player.rodOverchargeCost();
    String bonus(int level) => '+${level * 3}$pct';
    return BuyFx(
      level: lvl,
      stampAt: 10,
      stamp: 'MAX',
      sound: false,
      child: _Case(
      art: 'rod',
      title: tr('Surcharge de canne', 'Rod overcharge'),
      effect: maxed
          ? tr('${bonus(10)} or, air, vitesse', '${bonus(10)} gold, air, speed')
          : tr('${bonus(lvl)}  »  ${bonus(lvl + 1)} or, air, vitesse', '${bonus(lvl)}  »  ${bonus(lvl + 1)} gold, air, speed'),
      progress: lvl / 10,
      level: '$lvl/10',
      hint: !bathyscaphe
          ? tr('À partir de ${bathyscapheMinAsc[player.world]} ascensions', 'From ${bathyscapheMinAsc[player.world]} ascensions')
          : tr('Plus d\'or, d\'air et de vitesse à chaque niveau', 'More gold, air and speed at each level'),
      golden: open,
      button: HoldToRepeat(
        can: () => player.bathyscapheStage > player.world && player.rodAllMaxed() && player.currentRodOvercharge < 10 && player.gold >= player.rodOverchargeCost(),
        tap: () {
          Feel.play(Sfx.legendaire);
          player.buyRodOvercharge();
        },
        act: () {
          Feel.select();
          Feel.play(Sfx.clic, volume: 0.4);
          player.buyRodOvercharge();
        },
        builder: (onTap) => _CaseButton(
          onTap: onTap,
          max: maxed,
          lock: !bathyscaphe
              ? tr('Bathyscaphe niveau ${player.world + 1}', 'Bathyscaphe level ${player.world + 1}')
              : !open
                  ? tr('Canne au maximum', 'Rod fully upgraded')
                  : null,
          label: tr('Surcharger · ${_short(cost)}', 'Overcharge · ${_short(cost)}'),
        ),
      ),
    ),
    );
  }
}

/// Le gros bouton d'une case : le prix, « Niveau max », ou le cadenas avec ce qui manque.
class _CaseButton extends StatelessWidget {
  const _CaseButton({required this.onTap, required this.max, required this.lock, required this.label});

  final VoidCallback? onTap;
  final bool max;
  final String? lock;
  final String label;

  @override
  Widget build(BuildContext context) => max ? const MaxButton() : PopButton(
        onPressed: onTap,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: lock != null
                  // Cadenas : ce qui manque pour l'acheter.
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock_rounded, size: 18),
                      const SizedBox(width: 6),
                      Text(lock!, style: const TextStyle(fontSize: 17)),
                    ])
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(label, style: const TextStyle(fontSize: 17)),
                      const SizedBox(width: 6),
                      const GameIcon('coin', size: 22),
                    ]),
        ),
      );
}

/// Une case comme au quai : le dessin, le nom et l'effet en haut, une petite phrase, puis le gros bouton.
class _Case extends StatelessWidget {
  const _Case({
    required this.art,
    required this.title,
    required this.effect,
    required this.progress,
    required this.level,
    required this.hint,
    required this.button,
    this.golden = false,
    this.isNew = false,
  });

  final String art, title, effect, level, hint;
  final double progress;
  final Widget button;

  /// Surcharge : la case passe à l'or.
  final bool golden, isNew;

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FBFB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: golden ? Sea.gold : Sea.border, width: 2.5),
        ),
        // Toutes les cases ont la même taille et le bouton ne bouge jamais, quels que soient les chiffres.
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: golden ? const [Color(0xFFFFF8E1), Color(0xFFFFE9AE)] : const [Color(0xFFE2F8FB), Color(0xFFABE4EE)],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15.5)),
            ),
            child: Row(children: [
              GameIcon(art, size: 66),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  FitText(title, style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.w900, color: Sea.ink, fontSize: 19)),
                  FitText(effect, style: const TextStyle(color: Color(0xFF0F8EA0), fontWeight: FontWeight.w900, fontSize: 15)),
                  const SizedBox(height: 4),
                  Row(children: [
                    // En surcharge, la barre reste pleine : la case garde sa taille.
                    Expanded(child: ProgressLine(value: progress, color: golden ? Sea.gold : Sea.teal)),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      // Le niveau change en fondu, avec un léger glissement, sans cadre qui coupe le texte.
                      // L'ancien s'efface très vite pour rester lisible quand l'appui long enchaîne les niveaux.
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 140),
                        switchInCurve: Curves.easeOut,
                        switchOutCurve: const Interval(0.6, 1),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                              position: Tween(begin: Offset(0, child.key == ValueKey(level) ? 0.4 : -0.4), end: Offset.zero).animate(a),
                              child: child),
                        ),
                        child: FitText(level,
                            key: ValueKey(level), style: TextStyle(color: golden ? Sea.coralShadow : Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800)),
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
              FitText(hint, align: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              SizedBox(height: 48, child: button),
            ]),
          ),
        ]),
      ),
      // « Nouveau » toujours dans le coin en haut à droite de la carte.
      if (isNew) Positioned(right: 4, top: -6, child: _Tag(tr('Nouveau', 'New'), Sea.coralShadow, solid: true)),
    ]);
  }
}

/// Série de connexion : la semaine en cours, et le cadeau du jour à ramasser.
Future<void> showStreakSheet(BuildContext context, Player player, int day) async {
  // Fixés à l'ouverture : après le ramassage, l'écran montre toujours ce qui vient d'être donné.
  final gift = player.streakGift(day);
  final gains = player.streakGains(day);
  final copy = gift.duplicate ? player.streakDuplicate(day) : null;
  final first = (day - 1) ~/ 7 * 7 + 1;
  final next = StreakGift.nextMilestone(day);
  // Toucher à côté ferme aussi le cadeau : il est alors ramassé quand même.
  final bait = gift.bait > 0 && (player.bait == null || player.bait == Player.roadBait);
  await showWoodSheet<void>(
    context: context,
    builder: (ctx) => PopScope(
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
                  for (var d = first; d < first + 7; d++)
                    _StreakTile(player: player, day: d, today: day, claimed: false, gift: d == day ? gift : player.streakGift(d)),
                ],
              ),
              const SizedBox(height: 12),
              // Tout ce que donne la case du jour.
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (gift.pack case final pack?) _StreakChip('card', _packLabel(pack)),
                  for (final g in gains.entries) _StreakChip(g.key, '+${_short(g.value)}'),
                  if (gift.bait > 0 && (player.bait == null || player.bait == Player.roadBait))
                    _StreakChip('boite', '${Player.roadBait.label} ×${gift.bait}'),
                  if (copy != null) _StreakChip('card', tr('Doublon : ${copy.name}', 'Duplicate: ${copy.name}')),
                ],
              ),
              const SizedBox(height: 8),
              Text(tr('Grand cadeau au jour $next', 'Big gift on day $next'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12)),
              const SizedBox(height: 16),
              Center(
                child: RopeButton(
                  label: tr('Récupérer', 'Collect'),
                  width: 200,
                  onTap: () {
                    Feel.medium();
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
  );
  player.claimStreak(day);
  if (!context.mounted) return;
  // Le coffre montre tout ce que la case donne (déjà dans la partie).
  await showChestOpening(
    context,
    day % 7 == 0 ? tr('Jour $day : le gros cadeau', 'Day $day: the big gift') : tr('Cadeau du jour', 'Gift of the day'),
    gains,
    big: day % 7 == 0,
    more: [
      if (gift.pack case final pack?) (const GameIcon('card', size: 40), _packLabel(pack)),
      if (bait) (const GameIcon('boite', size: 40), '${Player.roadBait.label} ×${gift.bait}'),
      if (copy != null) (const GameIcon('card', size: 40), tr('Doublon : ${copy.name}', 'Duplicate: ${copy.name}')),
    ],
  );
}

class _StreakTile extends StatelessWidget {
  const _StreakTile({required this.player, required this.day, required this.today, required this.claimed, required this.gift});

  final Player player;
  final int day, today;
  final bool claimed;
  final StreakGift gift;

  @override
  Widget build(BuildContext context) {
    final r = gift;
    final isToday = day == today;
    final past = day < today || (isToday && claimed);
    final ms = player.ascensionScaleMult;
    final icon = r.big ? 'card' : (r.gold > 0 ? 'coin' : (r.scales > 0 ? 'scale' : 'pearl'));
    final amount = r.big
        ? _packLabel(r.pack!)
        : r.gold > 0
            ? _short(player.streakGold(r))
            : r.scales > 0
                ? _short(player.streakScales(r))
                : _short((r.pearls * ms).round());
    // Ce qui vient en plus, en petites icônes.
    final extras = [
      if (!r.big && r.bait > 0) 'boite',
      if (!r.big && r.nacre && player.maxBlackNacreHeld > 0) 'black_nacre',
      if (!r.big && r.duplicate) 'card',
    ];
    // Les jours à carte : en grand, bordure dorée et fond doré.
    final border = isToday ? Sea.coral : (r.big ? Sea.gold : Sea.border);
    final tile = Container(
      width: (day - 1) % 7 == 6 ? 152 : 70,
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
            GameIcon(icon, size: r.big ? 34 : (extras.isEmpty ? 28 : 24)),
            for (final e in extras) GameIcon(e, size: 18),
            if (r.big && r.pearls > 0) ...[
              const SizedBox(width: 6),
              const GameIcon('pearl', size: 26),
            ],
          ]),
          const SizedBox(height: 2),
          // « Nouvelle carte » passe sur deux lignes plutôt que de rétrécir.
          Text(r.big && r.pearls > 0 ? '$amount + ${_short((r.pearls * ms).round())}' : amount,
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

/// Le nom du tirage offert, selon sa rareté minimale.
String _packLabel(int pack) => switch (pack) {
      0 => tr('Nouvelle carte', 'New card'),
      3 => tr('Carte rare', 'Rare card'),
      4 => tr('Carte épique', 'Epic card'),
      5 => tr('Carte légendaire', 'Legendary card'),
      _ => tr('Carte mythique', 'Mythic card'),
    };

class _StreakChip extends StatelessWidget {
  const _StreakChip(this.icon, this.text);
  final String icon, text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        GameIcon(icon, size: 22),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
      ]);
}

/// Récapitulatif « Butin de plongée » (maquette du style final) : profondeur, trouvailles, multiplicateur et gains.
Future<void> showDiveLoot(BuildContext context,
    {required double depth,
    required List<Catch> catches,
    required List<ChestReward> chests,
    required double mult,
    bool wanderer = false,
    double wandererGold = 0,
    int bubble = -1,
    int pearls = 0,
    String? title}) {
  final lootTitle = title ?? tr('Butin de plongée', 'Dive loot');
  if (chests.isNotEmpty) Feel.play(Sfx.coffre);
  final gold = wandererGold + catches.fold<double>(0, (a, c) => a + c.value) + chests.fold<double>(0, (a, r) => a + r.gold);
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
            SheetTitle(lootTitle),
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
            if (bubble >= 0) BubbleLine(bubble, catches.fold<double>(0, (a, c) => a + c.value)),
            if (mult > 1.001 || wanderer) ...[
              const SizedBox(height: 12),
              CustomPaint(
                painter: _DashedBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (mult > 1.001)
                      Row(children: [
                        Expanded(
                            child: Text(tr('Esquives', 'Dodges'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w800, fontSize: 17))),
                        Text('×${mult.toStringAsFixed(1).dec}',
                            style: const TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 26)),
                      ]),
                    if (wanderer)
                      Row(children: [
                        Expanded(
                            child: Text(tr('Boss errant', 'Roaming boss'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 17))),
                        const Text('×50',
                            style: TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 26)),
                      ]),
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
            if (depth > 0 || catches.isNotEmpty)
              TextButton.icon(
                onPressed: () => showDiveShareCard(
                  ctx,
                  depth: depth,
                  catches: catches,
                  gains: gains,
                  mult: mult,
                  wanderer: wanderer,
                  bubble: bubble,
                ),
                icon: const Icon(Icons.share_rounded, size: 17, color: Sea.tealShadow),
                label: Text(tr('Partager', 'Share'), style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w800, fontSize: 14)),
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
                    child: MasteryBadge(species: s, count: list.map((c) => c.speciesCount).reduce(max), up: list.any((c) => c.masteryUp))),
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
                    // À droite de la croix.
                    Padding(
                      padding: const EdgeInsets.only(left: 34),
                      child: Tabs(
                        labels: [tr('Quêtes', 'Quests'), tr('Succès', 'Achievements'), tr('Carnet', 'Logbook')],
                        badges: [player.claimableChallenges > 0, player.claimableAchievements > 0, player.carnetReady],
                        selected: tab,
                        onTap: (i) => setTab(() => tab = i),
                      ),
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
                                Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(_short(player.questBonusGold), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                    const SizedBox(width: 3),
                                    const GameIcon('coin', size: 20),
                                  ]),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(_short(player.questBonusScales), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                    const SizedBox(width: 3),
                                    const GameIcon('scale', size: 20),
                                  ]),
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                    Text(_short(player.questBonusPearls), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                    const SizedBox(width: 3),
                                    const GameIcon('pearl', size: 20),
                                  ]),
                                  if (player.forgeUnlocked)
                                    Row(mainAxisSize: MainAxisSize.min, children: [
                                      const Text('+1', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                                      const SizedBox(width: 3),
                                      const GameIcon('jeton_forge', size: 20),
                                    ]),
                                ]),
                              ]),
                            ),
                            const SizedBox(width: 8),
                            if (player.allChallengesClaimed && !player.challengeBonusClaimed)
                              PopButton(
                                onPressed: () {
                                  final gains = <String, num>{
                                    'coin': player.questBonusGold,
                                    'scale': player.questBonusScales,
                                    'pearl': player.questBonusPearls,
                                    if (player.forgeUnlocked) 'jeton_forge': 1,
                                  };
                                  player.claimChallengeBonus();
                                  showChestOpening(context, tr('Coffre du jour', 'Chest of the day'), gains);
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
      for (final a in current) ...[
        // Les succès « 100 % » puis les succès à skins forment leurs propres rubriques, à la fin.
        if (a == current.where((c) => c.metric.index >= AchMetric.especesSurface.index && c.metric.index < AchMetric.combatsBoss.index).firstOrNull)
          _AchievementSection(tr('Le 100$pct', 'The 100$pct')),
        if (a == current.where((c) => c.metric.index >= AchMetric.combatsBoss.index).firstOrNull)
          _AchievementSection(tr('Les succès à skins', 'Skin achievements')),
        _AchievementTile(player: player, a: a),
      ],
      if (claimable.isEmpty && current.isEmpty)
        Text(tr('Tous les succès sont réussis. Chapeau !', 'Every achievement is complete. Hats off!'), style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w700)),
    ]);
  }
}

class _AchievementSection extends StatelessWidget {
  const _AchievementSection(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        child: Text(title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
      );
}

/// Le skin (ou l'ensemble) qu'un succès fait gagner : son dessin et son nom.
(Widget, String)? _skinReward(Achievement a, Player p) {
  if (BoatSkin.values.where((s) => s.cent == a.id).firstOrNull case final boat?) {
    final sailor = CharSkin.values.where((s) => s.boat == boat).firstOrNull;
    return (
      BoatArt(boat.name, char: sailor?.name ?? p.charSkin.name),
      sailor == null
          ? boat.label
          : tr('${boat.label}, avec son marin, sa canne, son hameçon et sa traînée', '${boat.label}, with its sailor, rod, hook and trail'),
    );
  }
  if (CharSkin.values.where((s) => s.cent == a.id).firstOrNull case final s?) return (SailorArt(s.name), s.label);
  if (RodSkin.values.where((s) => s.cent == a.id).firstOrNull case final s?) return (RodArt(s.name), s.label);
  if (HookSkin.values.where((s) => s.cent == a.id).firstOrNull case final s?) {
    return (CustomPaint(size: Size.infinite, painter: HookPicture(s.name)), s.label);
  }
  if (TrailSkin.values.where((s) => s.cent == a.id).firstOrNull case final s?) {
    return (CustomPaint(size: Size.infinite, painter: TrailPicture(s.name, p.hookSkin.name)), s.label);
  }
  return null;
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
    final (scales, pearls) = player.achReward(a);
    String fmt(num n) => n >= 10000 ? _short(n.round()) : '${n.floor()}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ready ? const Color(0xFFFFF6EF) : Sea.rowA,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: ready ? Sea.coral : Sea.rowABorder, width: 2),
      ),
      // La récompense a sa propre ligne, sur toute la largeur : les grands nombres ne débordent plus.
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconPlate(child: GameIcon(a.metric.icon, size: 36)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(a.title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
              Text(a.text, style: const TextStyle(color: Sea.inkSoft, fontSize: 13)),
              const SizedBox(height: 6),
              ProgressLine(value: v / a.goal, color: ready ? Sea.coral : Sea.teal),
              const SizedBox(height: 3),
              Text('${fmt(min(v, a.goal))} / ${fmt(a.goal)}', style: const TextStyle(color: Sea.inkSoft, fontSize: 12)),
            ]),
          ),
        ]),
        if (_skinReward(a, player) case (final picture, final name)?) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(12), border: Border.all(color: Sea.rowABorder, width: 2)),
            child: Row(children: [
              SizedBox(width: 76, height: 60, child: ClipRect(child: picture)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('Skin à gagner : $name', 'Skin to win: $name'),
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 8),
        _RewardChips(
          scales: scales,
          pearls: pearls,
          onClaim: ready
              ? () {
                  _claimFx(context, {'scale': scales, 'pearl': pearls});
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
    final color = onClaim != null ? Colors.white : Sea.ink;
    final gains = Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 2, children: [
      for (final (n, icon) in [(scales, 'scale'), (pearls, 'pearl')])
        if (n > 0)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_short(n), style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 14)),
            const SizedBox(width: 4),
            GameIcon(icon, size: 18),
          ]),
    ]);
    if (onClaim == null) {
      return Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
        Text(tr('Récompense', 'Reward'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 12)),
        gains,
      ]);
    }
    return PopButton(
      style: FilledButton.styleFrom(backgroundColor: Sea.coral, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
      onPressed: onClaim,
      child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text(tr('Ramasser', 'Claim'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
        gains,
      ]),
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
    return Jolt(
      trigger: claimed,
      child: Container(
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
            PopButton(
              onPressed: () {
                _claimFx(context, {'coin': player.questGold(index), 'scale': player.questScales(index), 'pearl': player.questPearls(index)});
                player.claimChallenge(index);
              },
              child: _QuestReward(player: player, index: index, color: Colors.white),
            )
          else
            _QuestReward(player: player, index: index, color: Sea.inkSoft),
        ],
      ),
    ),
    );
  }
}

/// Une récompense prise : le tampon claque sur la ligne et les gains volent vers les compteurs.
void _claimFx(BuildContext row, Map<String, num> gains) {
  stampDone(row);
  Feel.play(Sfx.pieces);
  final rb = row.findRenderObject() as RenderBox?;
  final won = {for (final g in gains.entries) if (g.value > 0) g.key: g.value};
  if (rb == null || !rb.hasSize || won.isEmpty) return;
  Wallet.hold(won);
  Wallet.fly(row, rb.localToGlobal(Offset(rb.size.width - 60, rb.size.height / 2)), won);
}

/// Nombre court : 1 250 → « 1,3 k », 2 400 000 → « 2,4 M », 5 000 000 000 → « 5 Md ».
String _short(num n) => shortNumber(n);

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
  const _Board(this.icon, this.title, this.value, this.text, this.unit, {String? art, String? board})
      : art = art ?? icon,
        board = board ?? icon;

  /// [board] nomme le classement chez le serveur ; [icon] et [art] sont ses images.
  final String icon, board, title, text, unit, art;
  final double value;
}

/// Écran Classements, version finale : catégories, Amis / Monde, podium, liste des rangs,
/// et ta position collée en bas. Sans compte, toi seul.
const _firstsTab = 'firsts';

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
    _src.openBoards(_boards[_cat].board);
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
      // Pas un classement de scores : la liste des premiers.
      _Board(_firstsTab, tr('Premiers du jeu', 'Game firsts'), 0, '', '', art: 'first'),
      _Board('rank_gold', tr('Or max', 'Max gold'), p.maxGoldHeld.toDouble(), _short(p.maxGoldHeld), tr('or', 'gold')),
      _Board('rank_depth', tr('Profondeur', 'Depth'), p.bestDepthAll, '${p.bestDepthAll.round()}', 'm'),
      _Board('rank_dive', tr('Meilleure plongée', 'Best dive'), p.bestDiveGold.toDouble(), _short(p.bestDiveGold), tr('or', 'gold')),
      // Espèces et variantes : chaque espèce découverte, plus chaque variante trouvée.
      _Board('rank_species', tr('Espèces et variantes', 'Species and variants'), p.speciesAndVariants.toDouble(), _short(p.speciesAndVariants), tr('trouvailles', 'finds')),
      _Board('rank_size', tr('Plus gros poisson', 'Biggest fish'), p.biggestFishCm, _short(p.biggestFishCm.round()), 'cm'),
      _Board('rank_combo', 'Combo', p.comboBoardBest.toDouble(), _short(p.comboBoardBest), tr('esquives', 'dodges'), board: 'rank_combo_v2'),
      _Board('ascension', 'Ascensions', p.ascensions.toDouble(), _short(p.ascensions), p.ascensions > 1 ? 'ascensions' : 'ascension'),
      _Board('rank_level', tr('Niveau maximum', 'Highest level'), (p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level).toDouble(),
          _short(p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level), tr('niv.', 'lv.')),
      _Board('rank_boss', tr('Boss vaincus', 'Bosses beaten'), p.uniqueBossesScore.toDouble(), _short(p.uniqueBossesScore), tr('boss', 'bosses')),
      _Board('rank_gauntlet', tr('Défilé des boss', 'Boss gauntlet'), p.gauntletBoardScore.toDouble(), _short(p.gauntletBoardScore), tr('boss', 'bosses'), board: 'rank_gauntlet_v2'),
      _Board('rank_worlds', tr('Mondes et abysses', 'Worlds and abysses'), p.unlockedWorldsScore.toDouble(), '${p.unlockedWorldsScore}', '/ 8'),
      _Board('rank_bubble', tr('Bulles abyssales', 'Abyssal bubbles'), p.abyssBubbles.toDouble(), _short(p.abyssBubbles), tr('fois', '×'), art: 'abyss'),
    ];
  }

  String _fmt(String board, num raw) => board == 'rank_depth' || board == 'rank_worlds' ? '${raw.round()}' : _short(raw);

  @override
  Widget build(BuildContext context) {
    final b = _boards[_cat];
    final key = b.board;
    final online = _src.boardRows[key];
    // Avec un compte : les vrais joueurs. Sinon (ou en attendant) : toi seul.
    final g = _src;
    // Ton pseudo quand tu es connecté.
    final onlineMe = online?.where((e) => e.me).firstOrNull;
    final look = Profile.look(widget.player);
    final _BoardEntry meEntry = (name: g.playerName ?? onlineMe?.name ?? tr('Toi', 'You'), score: b.text, me: true, icon: g.myPhoto, face: wornSailor(look['k'], look['p']));
    // Ton record local passe avant un score en ligne pas encore à jour : le haut et le bas concordent.
    final localRaw = Online.scoresOf(widget.player)[key] ?? 0;
    final sorted = online == null
        ? null
        : ([for (final e in online) (row: e, raw: e.me ? max(e.raw, localRaw) : e.raw)]..sort((a, c) => c.raw.compareTo(a.raw)));
    final entries = sorted == null || sorted.isEmpty
        ? [meEntry]
        : [
            for (final e in sorted)
              (name: e.row.name, score: _fmt(key, e.raw), me: e.row.me, icon: g.photoOf(e.row), face: e.row.me ? meEntry.face : e.row.face)
          ];
    final meIndex = sorted?.indexWhere((e) => e.row.me) ?? -1;
    final myRank = sorted == null || sorted.isEmpty
        ? 1
        : (meIndex >= 0 ? meIndex + 1 : (_src.boardRank[key] ?? 0));
    final loading = _src.online && _src.boardLoading(key);
    final empty = key == _firstsTab ? _src.boardsAt == null : online == null || online.isEmpty;
    // Sans réseau ou sans compte : tes records seulement, et on le dit. Sinon : l'âge du classement affiché.
    final String? status = loading
        ? tr('Actualisation…', 'Updating…')
        : Online.instance.serverDown.value
            ? serverDownText
        : !_src.online
            ? (empty ? tr('Hors ligne : tes records seulement', 'Offline: your records only') : tr('Hors ligne : dernier classement connu', 'Offline: last known leaderboard'))
            : empty
                ? (_src.signedIn ? tr('Classement indisponible : tes records seulement', 'Leaderboard unavailable: your records only') : tr('Non connecté : tes records seulement', 'Not signed in: your records only'))
                : (_src.signedIn && _src.boardsAt != null ? _ago(_src.boardsAt!) : null);
    final pad = MediaQuery.paddingOf(context);
    _BoardEntry? at(int i) => i < entries.length ? entries[i] : null;
    void open(_BoardEntry e) => e.me ? showMyProfile(context, widget.player) : showProfile(context, e.name);
    return Scaffold(
      backgroundColor: const Color(0xFF0E5C8C),
      // Jamais la police de base sur cet écran.
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'serif', color: Sea.ink),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF8FD3EC), Color(0xFF3B93BD), Color(0xFF13557F), Color(0xFF072A47)],
              stops: [0, 0.4, 0.75, 1],
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(top: pad.top + 8),
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                // La flèche en haut à gauche, les statistiques du joueur en face.
                child: Row(children: [
                  const BackArrow(),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tr('Classements', 'Leaderboards'),
                          style: gameText(27, Colors.white).copyWith(shadows: const [Shadow(color: Color(0x88052338), blurRadius: 4, offset: Offset(0, 2))])),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: tr('Mes stats', 'My stats'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Feel.play(Sfx.clic);
                        showStatsSheet(context, widget.player);
                      },
                      child: const SizedBox.square(dimension: BackArrow.size, child: Center(child: GameIcon('rank_level', size: 36))),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              // Catégories.
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: _boards.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 7),
                  itemBuilder: (_, i) {
                    final sel = i == _cat;
                    return GestureDetector(
                      onTap: () {
                        Feel.select();
                        setState(() => _cat = i);
                        // Actualisation en cours : cet onglet passe devant les autres.
                        _src.focus = _boards[i].board;
                      },
                      child: Container(
                        width: 70,
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                        decoration: BoxDecoration(
                          color: sel ? const Color(0xFFFFF1EA) : Sea.rowA,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: sel ? Sea.coral : Sea.border, width: sel ? 3 : 2),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          GameIcon(_boards[i].art, size: 34),
                          const SizedBox(height: 2),
                          // Les noms longs passent à la ligne au lieu d'être coupés.
                          Text(_boards[i].title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: gameText(10.5, Sea.ink, height: 1.05)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 24,
                child: status == null
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                            decoration: BoxDecoration(color: const Color(0x55052338), borderRadius: BorderRadius.circular(14)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (loading) const SizedBox.square(dimension: 13, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) else Icon(_src.online && !empty ? Icons.update_rounded : Icons.cloud_off_rounded, color: Colors.white, size: 15),
                              const SizedBox(width: 6),
                              Text(status, style: gameText(12, Colors.white)),
                            ]),
                          ),
                        ),
                      ),
              ),
              // Le podium défile avec la liste : sur un petit téléphone, il ne l'écrase pas.
              if (key == _firstsTab)
                Expanded(child: FirstsList(player: widget.player))
              else
              Expanded(
                // Glisser vers le bas : actualisation tout de suite, même avant la minute.
                child: RefreshIndicator(
                  color: Sea.coral,
                  onRefresh: () {
                    _src.focus = b.board;
                    return _src.refreshBoards();
                  },
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 310),
                              // Podium : 2e, 1er, 3e, chacun debout sur sa marche.
                              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                for (final rank in const [2, 1, 3])
                                  Expanded(flex: _Podium.widths[rank - 1], child: _Podium(rank: rank, entry: at(rank - 1), unit: b.unit, onTap: open)),
                              ]),
                            ),
                          ),
                        ),
                      ),
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                          decoration: const BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
                          child: Column(children: [
                            for (var i = 3; i < max(entries.length, 6); i++)
                              GestureDetector(
                                onTap: at(i) == null ? null : () => open(at(i)!),
                                child: _RankRow(rank: i + 1, entry: at(i), unit: b.unit),
                              ),
                            if (key == 'rank_bubble')
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Text(tr('Compté depuis la version qui a ajouté ce classement', 'Counted since the version that added this leaderboard'),
                                    textAlign: TextAlign.center, style: gameText(12, Sea.inkSoft)),
                              ),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Ta position, toujours visible.
              if (key != _firstsTab)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: Sea.cream,
                padding: EdgeInsets.fromLTRB(8, 6, 8, pad.bottom + 6),
                child: _RankRow(rank: myRank, entry: meEntry, unit: b.unit, sticky: true),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

typedef _BoardEntry = ({String name, String score, bool me, String? icon, String? face});

/// Le portrait d'un joueur : son marin quand le serveur le connaît, sinon son initiale.
Widget _boardFace(_BoardEntry e, double size, {Color? ring}) {
  final face = e.face, photo = e.icon;
  if (face != null && (photo == null || photo.isEmpty)) return SizedBox.square(dimension: size, child: Portrait(face: face, size: size, ring: ring));
  return _Avatar(name: e.name, size: size, me: e.me, icon: photo);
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

/// Une place du podium : le joueur, son score, puis sa marche numérotée.
class _Podium extends StatelessWidget {
  const _Podium({required this.rank, required this.entry, required this.unit, required this.onTap});
  final int rank;
  final _BoardEntry? entry;
  final String unit;
  final void Function(_BoardEntry) onTap;

  /// La largeur de chaque marche dans son dessin : les trois gardent ainsi la même échelle et se touchent.
  static const widths = [380, 297, 298];

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final size = rank == 1 ? 88.0 : 72.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: e == null ? null : () => onTap(e),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (e != null) ...[
          _boardFace(e, size, ring: rank == 1 ? Sea.rare : null),
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: gameText(14, Colors.white)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text('${e.score} $unit', maxLines: 1, style: gameText(14, Sea.gold))),
          ),
        ] else
          Text('—', style: gameText(20, const Color(0x99FFFFFF))),
        const SizedBox(height: 4),
        // La marche dessinée, numéro compris.
        AspectRatio(
          aspectRatio: widths[rank - 1] / const [443, 337, 312][rank - 1],
          child: Image.asset('assets/ui/icons/podium_$rank.webp', fit: BoxFit.fill, filterQuality: FilterQuality.medium),
        ),
      ]),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.entry, required this.unit, this.sticky = false});
  final int rank;
  final _BoardEntry? entry;
  final String unit;
  final bool sticky;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final me = e?.me ?? false;
    final ink = sticky ? Colors.white : (e == null ? Sea.inkFaint : Sea.ink);
    return Container(
      height: 52,
      margin: EdgeInsets.only(bottom: sticky ? 0 : 7),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: sticky ? Sea.teal : (me ? const Color(0xFFFFF1E0) : (rank.isEven ? Sea.rowA : Sea.rowB)),
        borderRadius: BorderRadius.circular(16),
        border: sticky ? null : Border.all(color: me ? Sea.rare : Sea.border, width: me ? 2.5 : 1.5),
      ),
      child: Row(children: [
        SizedBox(
          width: 30,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(rank > 0 ? '$rank' : '-', style: gameText(17, sticky ? Colors.white : Sea.inkSoft))),
        ),
        const SizedBox(width: 6),
        if (e != null) _boardFace(e, 40) else const SizedBox(width: 40),
        const SizedBox(width: 10),
        Expanded(child: Text(e?.name ?? '—', maxLines: 1, overflow: TextOverflow.ellipsis, style: gameText(15, ink))),
        if (e != null) Text('${e.score} $unit', style: gameText(15, sticky ? Colors.white : Sea.title)),
      ]),
    );
  }
}

/// Fenêtre « Nouvelle version disponible ». Renvoie true si le joueur va la chercher.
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
          if (Updates.fromStore) ...[
            const SizedBox(height: 8),
            Text(tr('Elle t\'attend sur le Play Store.', 'It\'s waiting for you on the Play Store.'),
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800)),
          ],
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
          RopeButton(label: Updates.fromStore ? tr('Mettre à jour', 'Update') : tr('Télécharger', 'Download'), width: 220, height: 54, fontSize: 19, onTap: () => Navigator.pop(d, true)),
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: Text(tr('Plus tard', 'Later'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700))),
        ]),
      ),
    ),
  );
  // APK : le téléphone le télécharge, il n'y a plus qu'à l'ouvrir. Play Store : sa fiche s'ouvre.
  if (go == true) await launchUrl(Uri.parse(v.url), mode: LaunchMode.externalApplication);
  return go;
}

/// Choix du monde : quatre grands paysages, un par monde. Un monde fermé est grisé, avec ce qu'il demande.
Future<void> showWorldsSheet(BuildContext context, Player player) {
  Feel.play(Sfx.clic);
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => _WorldsPage(player: player, scroll: scroll),
    ),
  );
}

class _WorldsPage extends StatelessWidget {
  const _WorldsPage({required this.player, required this.scroll});
  final Player player;
  final ScrollController scroll;

  static const _skies = ['bg_surface', 'ciel_prehistoire', 'ciel_volcan', 'ciel_astral'];

  static const _grey = ColorFilter.matrix(<double>[
    0.12, 0.3, 0.04, 0, 0, //
    0.07, 0.35, 0.04, 0, 0,
    0.07, 0.3, 0.09, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
        // Jamais la police de base sur cet écran.
        style: const TextStyle(fontFamily: 'serif'),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: player,
            // Les quatre paysages se partagent la hauteur ; le défilement sert à tirer la fenêtre vers le bas.
            builder: (context, _) => LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                controller: scroll,
                child: SizedBox(
                  height: box.maxHeight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SheetTitle(tr('Mondes', 'Worlds')),
                      const SizedBox(height: 8),
                      for (var w = 0; w < Player.worldNames.length; w++) Expanded(child: _band(context, w)),
                      Expanded(child: _pitBand(context)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _pitBand(BuildContext context) {
    final open = player.pitUnlocked;
    final chosen = player.inPit;
    const shadows = [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2)), Shadow(color: Colors.black, blurRadius: 8)];
    final sub = !open
        ? tr('Bathyscaphe niv. 6 requis (Asc. 40 · Défilés Apex)', 'Bathyscaphe lv. 6 required (Asc. 40 · Apex Gauntlets)')
        : (player.pitBestStage > 0
            ? tr('Record : Palier ${player.pitBestStage} (${player.pitBestDepth} m)', 'Best: Stage ${player.pitBestStage} (${player.pitBestDepth} m)')
            : tr('Descente sans limite · Reliques casino', 'Endless dive · Casino relics'));
    Widget sky = Image.asset('assets/sprites/ciel_fosse.webp', fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    if (!open) sky = ColorFiltered(colorFilter: _grey, child: sky);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: open
            ? () {
                Feel.play(Sfx.clic);
                player.setWorld(Player.pitWorld);
                Navigator.pop(context);
              }
            : (player.ascensions >= 10 ? () => showBathyscapheSheet(context, player) : null),
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: chosen ? Sea.gold : (open ? Colors.white : const Color(0xFF8A9598)), width: chosen ? 4 : 3),
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: const Color(0xFF062130)),
          child: Stack(fit: StackFit.expand, children: [
            sky,
            if (!open) const Align(alignment: Alignment(0.75, 0), child: GameIcon('lock', size: 54)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 52, 12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomLeft,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('La fosse infinie', 'The Endless Pit'), style: gameText(23, Colors.white).copyWith(shadows: shadows)),
                  Text(sub, style: gameText(13, Colors.white).copyWith(shadows: shadows)),
                ]),
              ),
            ),
            if (open)
              Positioned(
                top: 8,
                right: 8,
                child: GestureDetector(
                  onTap: () {
                    Feel.play(Sfx.clic);
                    showPitInfo(context, player);
                  },
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(color: Color(0x88041421), shape: BoxShape.circle),
                    child: const Icon(Icons.info_outline_rounded, color: Colors.white, size: 18),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _band(BuildContext context, int w) {
    final open = player.worldUnlocked(w);
    final soon = w >= Player.playableWorlds;
    final chosen = player.world == w;
    final line = [
      tr('Du lagon à la fosse', 'From the lagoon to the trench'),
      tr('On y est chassé', 'Here you are hunted'),
      tr('Magma et ruines', 'Magma and ruins'),
      tr('Météores et constellations', 'Meteors and constellations'),
    ][w];
    final need = soon
        ? tr('Ascension ${Player.worldAscensions[w]} requise', 'Ascension ${Player.worldAscensions[w]} required')
        : [
            if (player.ascensions < Player.worldAscensions[w])
              tr('Ascension ${Player.worldAscensions[w]} requise (${player.ascensions}/${Player.worldAscensions[w]})', 'Ascension ${Player.worldAscensions[w]} required (${player.ascensions}/${Player.worldAscensions[w]})'),
            if (player.level < Player.worldMinLevels[w])
              tr('Niv. ${Player.worldMinLevels[w]} requis (${player.level}/${Player.worldMinLevels[w]})', 'Lv. ${Player.worldMinLevels[w]} required (${player.level}/${Player.worldMinLevels[w]})'),
          ].join(' / ');
    // Les abysses : la surcharge de la canne de ce monde, ou, faute de bathyscaphe, un raccourci pour aller l'améliorer.
    final toBathyscaphe = open && player.ascensions >= 10 && w >= player.bathyscapheStage;
    final abyss = !open || player.ascensions < 10 || toBathyscaphe ? null : tr('Surcharge ${player.rodOverchargeOf(w)}/10', 'Overcharge ${player.rodOverchargeOf(w)}/10');
    const shadows = [Shadow(color: Colors.black, blurRadius: 4, offset: Offset(0, 2)), Shadow(color: Colors.black, blurRadius: 8)];
    Widget sky = Image.asset('assets/sprites/${_skies[w]}.webp', fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    if (!open) sky = ColorFiltered(colorFilter: _grey, child: sky);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: open
            ? () {
                Feel.play(Sfx.clic);
                player.setWorld(w);
                Navigator.pop(context);
              }
            : null,
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: chosen ? Sea.gold : (open ? Colors.white : const Color(0xFF8A9598)), width: chosen ? 4 : 3),
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: const Color(0xFF123C4C)),
          child: Stack(fit: StackFit.expand, children: [
            sky,
            if (!open) const Align(alignment: Alignment(0.75, 0), child: GameIcon('lock', size: 54)),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomLeft,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(soon && !open ? '???' : Player.worldNames[w], style: gameText(23, Colors.white).copyWith(shadows: shadows)),
                  Text(open ? line : need, style: gameText(13, Colors.white).copyWith(shadows: shadows)),
                  if (abyss != null)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: const Color(0x99052338), borderRadius: BorderRadius.circular(10)),
                      child: Text(abyss, style: gameText(11.5, const Color(0xFFA7F3D0))),
                    ),
                  if (toBathyscaphe)
                    GestureDetector(
                      onTap: () => showBathyscapheSheet(context, player),
                      child: Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
                        decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white, width: 2)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const GameIcon('bathyscaphe', size: 20),
                          const SizedBox(width: 6),
                          Text(tr('Abysses fermés : bathyscaphe niveau ${w + 1}', 'Abyss closed: bathyscaphe level ${w + 1}'), style: gameText(11.5, Colors.white)),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
