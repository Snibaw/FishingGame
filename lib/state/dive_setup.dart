import 'dart:math';

import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/abordage.dart';
import '../data/species.dart';
import '../data/town.dart';
import '../data/upgrades.dart';
import '../data/zones.dart';
import 'crew.dart';
import 'player.dart';

/// Tout ce qui s'ajoute à la canne et aux cartes pour une plongée : aquarium, monuments, combos, constellations,
/// mascottes, appâts, défis. L'écran Statistiques lit le même calcul : ses totaux sont ceux de la vraie plongée.
extension DiveSetup on Player {
  /// [rng] : fourni pour une vraie plongée (tirage du boss errant), absent pour un simple calcul.
  DiveStats prepareDive({List<Bait> baits = const [], Random? rng}) {
    final st = freshStats();
    final fx = st.cards;
    fx.predatorTutorial = world == 1 && !predatorTutoSeen;
    fx.leviathan = leviathanAvailable;
    // Chaque boss attend à sa profondeur, dès qu'on l'atteint.
    fx.bosses = true;
    fx.recordDepth = worldBest;
    fx.mateRecords = [
      for (final m in Crew.instance.others)
        if (m.depthIn(world) >= 5) (m.name, m.depthIn(world)),
    ];
    fx.mechLevel = ascensions > 0 ? 99 : level;
    fx.known = bestiary.keys.toSet();
    fx.catchCounts = {for (final e in bestiary.entries) e.key: e.value.count};
    fx.knownVariants = {
      for (final e in bestiary.entries)
        for (final v in e.value.variants) '${e.key}:$v',
    };
    fx.knownMutations = {
      for (final e in bestiary.entries)
        for (final m in e.value.mutations) '${e.key}:$m',
    };
    fx.bossesBeaten = bossesBeaten.toSet();
    fx.bubblePity = bubblePity;
    fx.tensionTutorial = world == 1 && !invertTutoSeen;
    fx.bossTutorial = !bossTutoSeen;
    fx.harpoonTutorial = !harpoonTutoSeen;
    // Le frein à deux doigts s'explique quand le plomb rend la descente rapide.
    fx.brakeTutorial = !brakeTutoSeen && levelOf(Upgrade.plomb) >= 3;
    fx.starTutorial = !starTutoSeen;
    fx.bossTutosSeen = bossTutosSeen.toSet();
    fx.wanted = wanted;
    fx.powers = divePowers;
    var sell = st.sellMultiplier * aquariumGoldMult;
    var bonusAir = 0.0;
    fx.variantLuck *= aquariumVariantMult;
    if (town.activeDish case final d?) {
      final b = d.bonus(town.dishForce);
      switch (d) {
        case Dish.grillade:
          sell *= 1 + b;
        case Dish.bouillabaisse:
          fx.xpMult *= 1 + b;
        case Dish.cafe:
          bonusAir += b;
      }
    }
    final obsLv = monumentLevel(Monument.observatoire);
    if (obsLv > 0) fx.variantLuck *= 1.2 + 0.05 * (obsLv - 1);
    final syn = computeSynergies(activeCards);
    sell *= syn.goldMult;
    fx.scaleMult *= syn.scaleMult;
    fx.variantLuck *= syn.variantLuck;
    bonusAir += syn.extraAir;
    final cb = constellationBonuses;
    sell *= 1 + cb.goldPct / 100;
    fx.xpMult *= 1 + cb.xpPct / 100;
    fx.scaleMult *= 1 + cb.scalePct / 100;
    fx.variantLuck *= 1 + cb.variantPct / 100;
    fx.mutationLuck *= 1 + cb.mutationPct / 100;
    bonusAir += cb.airSec;
    fx.freeHits += cb.freeHits;
    fx.bossLoot *= 1 + cb.bossLootPct / 100;
    fx.extraPowerUses += cb.extraPowerUses;
    fx
      ..combatGain = cb.combatGain / 100
      ..combatGuard = cb.combatGuard / 100
      ..combatDrain = cb.combatDrain / 100
      ..combatSlow = cb.combatSlow / 100
      ..combatChances = cb.combatChances;
    for (final m in activeMascots) {
      final mlv = mascotLevel(m);
      if (mlv <= 0) continue;
      switch (m) {
        case Mascot.mouette:
          fx.xpMult *= 1 + 0.15 * mlv;
        case Mascot.phoque:
          bonusAir += 3.0 * mlv;
        case Mascot.crabe:
          sell *= 1 + 0.15 * mlv;
        case Mascot.dragonnet:
          fx.variantLuck *= 1 + 0.10 * mlv;
          fx.mutationLuck *= 1 + 0.04 * mlv;
        case Mascot.narval:
          fx.scaleMult *= 1 + 0.10 * mlv;
        case Mascot.pieuvre:
          fx.bossLoot *= 1 + 0.10 * mlv;
          fx.doubleCatch = 0.02 * mlv;
        case Mascot.ophthalmosaure:
          fx.epicBoost = 1 + 0.04 * mlv;
          fx.pityMax = Mascot.pityAt(mlv);
        case Mascot.salamandre:
          sell *= 1 + 0.15 * mlv;
          fx.doubleWin = 2;
        case Mascot.ouroboros:
          sell *= 1 + 0.20 * mlv;
          fx.xpMult *= 1 + 0.20 * mlv;
          fx.scaleMult *= 1 + 0.20 * mlv;
        case Mascot.cachalot:
          break;
      }
    }
    for (final b in baits) {
      switch (b) {
        case Bait.shiny:
          fx.variantLuck *= 3;
        case Bait.profond:
          fx.rareWeight *= 3;
        case Bait.tresor:
          fx.chestChance *= 3;
        case Bait.duJour:
          fx.favoredSpecies = Player.dailySpecies(DateTime.now()).id;
          fx.favoredWeight = 8;
        case Bait.experience:
          fx.xpMult *= 1.5;
        case Bait.boss:
          fx.bossLoot *= 1.5;
        case Bait.oxygene:
          bonusAir += 10;
        case Bait.pile:
          fx.extraPowerUses += 1;
      }
    }
    if (activeCurses.contains(Curse.sansFilet)) {
      fx.powers = const [];
    }
    if (activeCurses.contains(Curse.nuitNoire)) {
      fx.scaleMult *= 1.4;
      fx.variantLuck *= 1.4;
    }
    if (activeCurses.contains(Curse.eauxDechainees)) {
      sell *= 1.5;
      fx.xpMult *= 1.5;
      fx.hitCost *= 1.45;
    }
    if (activeCurses.contains(Curse.pressionMortelle)) {
      fx.rareWeight *= 1.75;
    }
    // Phase 2 : cartes Or & XP du monde actif.
    final wi = world.clamp(0, 3);
    sell *= fx.worldGold[wi];
    fx.xpMult *= fx.worldXp[wi];
    // Phase 2 : Pisteur d'espèces (cible l'espèce « Recherchée » au bestiaire).
    if (fx.wantedTrackMult > 1 && wanted != null && fx.favoredSpecies == null) {
      fx.favoredSpecies = wanted;
      fx.favoredWeight = fx.wantedTrackMult;
      fx.variantLuck *= 1 + fx.wantedVariantBonus;
    }
    // Phase 2 : Reliques de la Forge (100 % offensif & casino).
    final royal = relicTotal(RelicEffect.frappeCritique);
    if (royal > 0) {
      sell *= 1 + royal / 100;
      fx.xpMult *= 1 + royal / 100;
    }
    final varRain = relicTotal(RelicEffect.pluieVariantes);
    if (varRain > 0) fx.variantLuck *= 1 + varRain / 100;
    fx.bubbleSkipChance += relicTotal(RelicEffect.bulleSaut) / 100;
    fx.twinTripleChance += relicTotal(RelicEffect.quitteQuadruple) / 100;
    fx.casinoDieChance += relicTotal(RelicEffect.jackpotOr) / 100;
    fx.bossEchoChance += relicTotal(RelicEffect.echoBoss) / 100;
    // Défis d'ascension : la contrainte du cycle, et les bonus gagnés pour toujours.
    fx.xpMult *= (1 + oathBonus(Oath.mainsNues) / 100) * crew.xpMult;
    sell *= 1 + oathBonus(Oath.plein) / 100;
    fx.scaleMult *= 1 + oathBonus(Oath.mainLegere) / 100;
    bonusAir += oathBonus(Oath.souffleCourt);
    if (oaths.contains(Oath.mainsNues)) fx.powers = const [];
    // Voie du cycle.
    var airMult = 1.0;
    switch (voie) {
      case Voie.marchand:
        sell *= Voie.merchantGold;
        fx.scaleMult *= Voie.merchantScales;
        airMult = Voie.merchantAir;
      case Voie.explorateur:
        fx.xpMult *= Voie.explorerXp;
        sell *= Voie.explorerGold;
        fx.scaleMult *= Voie.explorerScales;
        fx.fishDensity *= Voie.explorerFish;
        airMult = Voie.explorerAir;
      case Voie.chasseur:
        fx.hooks *= Voie.hunterHooks;
        fx.miniGameSpeed *= Voie.hunterMiniGameSpeed;
        fx.variantLuck *= Voie.hunterVariants;
        fx.xpMult *= Voie.hunterXp;
        sell *= Voie.hunterGold;
      case Voie.aucune:
      case null:
        break;
    }
    // La vitesse de descente est plafonnée (×3 dans La fosse infinie) : ce qui dépasse devient un peu d'or.
    final descMult = 1 + cb.descentPct / 100;
    final pitSinkerMult = inPit ? 2.8 : 1.0;
    final wish = DiveStats.sinkerSpeed(levelOf(Upgrade.plomb)) * pitSinkerMult * fx.descentMult * (1 + 0.03 * currentRodOvercharge) * descMult;
    final cap = (inPit ? DiveStats.maxDescentSpeed * 3 : DiveStats.maxDescentSpeed) + st.leadOvercharge * 0.4;
    if (wish > cap) sell *= 1 + min(1.0, 0.25 * (wish / cap - 1));
    fx.masteredVariants = {
      for (final e in bestiary.entries)
        if (masteryVariantMult(speciesById(e.key), e.value.count) > 1) e.key,
    };
    // Cartes de coop.
    fx.xpMult *= 1 + fx.teamXp * min(4, Crew.instance.aboard.length);
    if (fx.orderValue > 0 && rng != null) {
      final deepest = max(60.0, worldBest * 0.6);
      final pool = allSpecies.where((s) => !s.boss && s.world == world && s.minDepth <= deepest && s.minDepth < abyssDepth && s.rarity.index < Rarity.epique.index).toList();
      if (pool.isNotEmpty) {
        final s = pool[rng.nextInt(pool.length)];
        fx.orderSpecies = s.id;
        fx.speciesValue[s.id] = (fx.speciesValue[s.id] ?? 1) * fx.orderValue;
      }
    }
    final wanderer = rng == null ? null : _rollWanderer(rng);
    return st.copyWith(
      diveTime: (st.diveTime + bonusAir) * airMult * (oaths.contains(Oath.souffleCourt) ? Oath.airMult : 1),
      gameSpeed: oaths.contains(Oath.plein) ? Oath.speed : 1,
      // L'Explorateur passe au-dessus du plafond : c'est sa règle.
      descentSpeed: min(cap, inPit ? wish : st.descentSpeed * descMult) * (voie == Voie.explorateur ? Voie.explorerSpeed : 1),
      pitMode: inPit,
      lightRadius: st.lightRadius * (activeCurses.contains(Curse.nuitNoire) ? 0.45 : 1),
      sellMultiplier: sell,
      cards: fx,
      wandererId: wanderer?.$1.id,
      wandererDepth: wanderer?.$2,
    );
  }

  /// Boss errant : le requin squelette, très rare. Il faut le bathyscaphe, et il attend à plus de 1000 m : la chance
  /// est donc par plongée qui descend jusque-là. Le boss renvoyé ne sert qu'à fixer son or et son XP.
  (Species, double)? _rollWanderer(Random rng) {
    // Chasseur de boss : il rôde plus souvent.
    if (bathyscapheStage < 1 || rng.nextDouble() >= 0.003 * stats.cards.wandererRate) return null;
    final ladder = bossLadderOf(world).where((b) => b.minDepth < trenchDepth).toList();
    final met = ladder.where((b) => bestiary.containsKey(b.id)).toList();
    final pool = met.isEmpty ? [ladder.first] : met;
    // L'alerte sonne un peu avant : même ainsi, elle reste sous les 1000 m.
    return (pool[rng.nextInt(pool.length)], max(startDepth, 1000) + 30 + rng.nextDouble() * 120);
  }

  /// Essai d'un boss : la canne du joueur dans ce monde, au moins à mi-chemin, sans boss errant ni départ différé.
  DiveStats trialDive(int w, {required bool apex}) {
    final before = world;
    world = w;
    final rod = {
      for (final u in Upgrade.values)
        if (u.maxLevel > 0 && u.worlds.contains(w)) u: max(levelOf(u), (u.maxLevel * 0.55).ceil()),
    };
    world = before;
    final s = DiveStats.fromLevels(rod, activeCards, cardLevels, const {}, const {}, w);
    s.cards
      ..known = bestiary.keys.toSet()
      ..bossTutosSeen = bossTutosSeen.toSet();
    return s.copyWith(apexMode: apex, abyssOpen: true);
  }

  /// Un combat du défilé des boss : la canne d'essai, une seule vie (la carte Seconde chance ne compte pas),
  /// sans aucun bonus entre les boss.
  DiveStats gauntletDive(int w, {bool apex = false}) {
    final s = trialDive(w, apex: apex).copyWith(gauntlet: true);
    s.cards
      ..secondChances = 0
      ..secondChance = false;
    return s;
  }

  /// La plongée de la semaine : une canne prêtée, sans carte ni bonus, dans un monde déjà atteint.
  int weeklyWorld([DateTime? now]) {
    final open = Player.worldAscensions.where((a) => ascensions >= a).length;
    return (Player.weekStart(now ?? DateTime.now()).difference(DateTime(2024)).inDays ~/ 7) % open;
  }

  DiveStats weeklyDive() {
    final w = weeklyWorld();
    final levels = {
      for (final u in Upgrade.values)
        if (u.maxLevel > 0 && u.worlds.contains(w)) u: (u.maxLevel * 0.55).ceil(),
      Upgrade.coque: 1,
    };
    final s = DiveStats.fromLevels(levels, {'double_crochet'}, {'double_crochet': 3}, const {}, const {}, w);
    s.cards
      ..bosses = false
      ..known = bestiary.keys.toSet();
    return s.copyWith(weekly: true);
  }

  /// Le défi du jour de l'Abordage : la même canne et la même mer pour tout le monde, rien qui vienne du joueur.
  DiveStats warDive(WarChallenge c) {
    final levels = {
      for (final u in Upgrade.values)
        if (u.maxLevel > 0 && u.worlds.contains(0)) u: (u.maxLevel * 0.55).ceil(),
      Upgrade.coque: 1,
    };
    final s = DiveStats.fromLevels(levels, const {}, const {}, const {}, const {}, 0);
    s.cards
      ..hooks = 1 + c.hooks
      ..bosses = false
      // Ni pouvoirs (aucune carte), ni boosts, ni Élan.
      ..mechLevel = 0
      ..known = bestiary.keys.toSet()
      ..bossTutosSeen = bossTutosSeen.toSet();
    return s.copyWith(
      weekly: true,
      diveTime: s.diveTime * c.air,
      descentSpeed: s.descentSpeed * c.sinker,
      lightRadius: s.lightRadius * c.light,
    );
  }

  /// Score : la profondeur, plus les prises selon leur rareté (doublé par une variante ou une mutation).
  static int weeklyScore(double depth, Iterable<(Rarity, bool, bool)> catches) {
    var p = depth / 10;
    for (final (r, variant, mutation) in catches) {
      p += const [10, 20, 45, 90, 200][min(4, r.index)] * (variant ? 2 : 1) * (mutation ? 2 : 1);
    }
    return p.round();
  }
}
