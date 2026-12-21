import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/features.dart';
import 'coach.dart';
import 'endgame_sheets.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/boat_painter.dart';
import '../game/fish_painter.dart';
import '../game/scenery.dart';
import '../game/sprites.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../state/play_games.dart';
import '../state/updates.dart';
import '../state/player.dart';
import '../game/notifier.dart';
import 'dive_screen.dart';
import 'port.dart';
import 'fx.dart';
import 'seagull.dart';
import 'sheets.dart';
import 'theme.dart';

/// La surface : le bateau, l'or, le niveau, et le bouton pour plonger.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.player});

  final Player player;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _waves =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  final _rng = Random();
  final _clock = Stopwatch()..start();
  bool _atelierOpen = false;
  String _seenShopDay = '';
  int _seenAscensionAt = -1;
  int _seenCardsCount = 0;

  String get _todayKey {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  Player get player => widget.player;

  @override
  void initState() {
    super.initState();
    // Les monnaies restent affichées en haut dans tous les menus.
    Wallet.listenable = widget.player;
    Wallet.read = () => (widget.player.gold, widget.player.scales, widget.player.pearls);
    Wallet.readNacre = () => widget.player.blackNacre;
    WidgetsBinding.instance.addPostFrameCallback((_) => _dailyGift());
    // Google Play Jeux : connexion automatique, classements et sauvegarde dans le cloud.
    PlayGames.instance.start(widget.player, onConflict: _askCloudSave);
    // Nouvelle version sur GitHub ? On propose, le joueur choisit.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    // Retour dans l'appli : vérification de mise à jour et cadeau du jour (sans vider la cale automatiquement).
    _life = AppLifecycleListener(
        onPause: () {
          player.flushSave();
          Notifier.scheduleFleet(player);
        },
        onResume: () {
      // Retour dans l'appli : on regarde à nouveau s'il y a une nouvelle version.
      Updates.start();
      _checkUpdate();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      _dailyGift();
    });
  }

  late final AppLifecycleListener _life;

  bool _updateOpen = false;
  NewVersion? _updateWaiting;

  /// Nouvelle version : la fenêtre s'ouvre dès l'accueil, même par-dessus un menu.
  /// Seule une plongée la repousse (elle s'affiche au retour à la surface).
  Future<void> _checkUpdate() async {
    final f = Updates.pending;
    if (f == null) return;
    final r = await f;
    final v = r.version;
    if (v == null || !mounted || await Updates.skipped(v.build)) return;
    if (Updates.diving) {
      _updateWaiting = v;
      return;
    }
    await _showUpdate(v);
  }

  Future<void> _showUpdate(NewVersion v) async {
    if (_updateOpen || !mounted) return;
    _updateOpen = true;
    _updateWaiting = null;
    final go = await showUpdateDialog(context, v);
    _updateOpen = false;
    if (go != true) await Updates.skip(v.build);
  }

  /// Une sauvegarde Google plus avancée existe : on demande avant de remplacer quoi que ce soit.
  Future<bool> _askCloudSave(CloudSave cloud) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Sauvegarde Google trouvée', textAlign: TextAlign.center, style: TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text('Sur ton compte : niveau ${cloud.level}, ${shortNumber(cloud.totalGold)} or gagnés.\nIci : niveau ${player.level}, ${shortNumber(player.totalGoldEarned)} or gagnés.',
                textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            RopeButton(label: 'Récupérer', width: 230, height: 54, fontSize: 19, onTap: () => Navigator.pop(d, true)),
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Garder la partie de ce téléphone', style: TextStyle(color: Sea.inkSoft))),
          ]),
        ),
      ),
    );
    return ok == true;
  }

  /// Série de connexion : le cadeau du jour, au premier passage de la journée.
  /// La cale de la flotte n'est plus jamais récupérée automatiquement au retour dans l'appli.
  Future<void> _dailyGift() async {
    if (!mounted) return;
    final day = player.checkDailyLogin();
    setState(() => _gift = true);
    if (day != null) await showStreakSheet(context, player, day);
    if (mounted) setState(() => _gift = false);
  }

  /// Cadeau du jour à l'écran : la bulle « Nouveau » attend qu'il soit fermé.
  bool _gift = false;

  @override
  void dispose() {
    _life.dispose();
    _waves.dispose();
    super.dispose();
  }

  bool _diving = false;

  Future<void> _dive() async {
    if (_diving) return;
    _diving = true;
    Feel.ambience(Ambience.fond);
    final diveStats = _diveStats();
    Updates.diving = true;
    DiveOutcome? outcome;
    try {
      outcome = await Navigator.of(context).push<DiveOutcome>(
        PageRouteBuilder(
          pageBuilder: (_, _, _) => DiveScreen(
            stats: diveStats,
            intro: _SeaPainter.ambientAt(_clock.elapsedMilliseconds / 1000 * 2 * pi / 6, MediaQuery.sizeOf(context), world: player.world),
            tutorial: player.dives < 2,
            reelTutorial: player.bestiary.isEmpty,
          ),
          // Même ciel, même bateau au même endroit : on passe à la plongée sans changement de plan.
          transitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
        ),
      );
    } finally {
      _diving = false;
      // De retour à la surface : la nouvelle version qui attendait peut s'afficher.
      Updates.diving = false;
    }
    final waiting = _updateWaiting;
    if (waiting != null) Future.delayed(const Duration(milliseconds: 1500), () => _showUpdate(waiting));
    Feel.ambience(Ambience.surface);
    if (!mounted) return;
    player.registerDive();
    if (outcome == null) {
      player.logDive(DiveLog(time: DateTime.now(), depth: 0, gold: 0, fish: const [], note: 'Plongée abandonnée'));
      return;
    }
    if (outcome.tensionTaught) {
      if (player.world == 1) {
        player.invertTutoSeen = true;
      } else {
        player.tensionTutoSeen = true;
      }
    }
    if (outcome.bossTaught) player.bossTutoSeen = true;
    if (outcome.harpoonTaught) player.harpoonTutoSeen = true;
    if (outcome.brakeTaught) player.brakeTutoSeen = true;
    if (outcome.starTaught) player.starTutoSeen = true;
    if (outcome.predatorTaught) player.predatorTutoSeen = true;
    if (outcome.bossTutosTaught.isNotEmpty) player.bossTutosSeen.addAll(outcome.bossTutosTaught);
    if (outcome.sharkAte) {
      player.hullHintSeen = true;
      player.save();
    }
    final daily = Player.dailySpecies(DateTime.now());
    final stats = diveStats;
    final before = player.level;
    final fx = stats.cards;
    // Bonus de cartes sur toute la plongée : premier lancer de l'heure, série de connexion, âme ancienne.
    final soul = 1 + fx.ancientSoul * player.ascensions;
    final diveGold = player.takeFirstDiveBonus(fx.firstDiveMult) * (1 + min(fx.loyalCap, 0.02 * player.streakDay)) * soul;
    final results = [
      for (final h in outcome.catches)
        player.registerCatch(Catch.roll(
          h.species,
          _rng,
          stats.sellMultiplier *
              player.masteryOf(h.species.id) *
              h.mult *
              player.ascensionGoldMult *
              diveGold *
              (h.species.boss ? fx.bossLoot * (player.apexMode ? 2.5 : 1) : 1) *
              (_rng.nextDouble() < fx.luckyChance ? 5 : 1) *
              fx.valueFor(h.species, daily: player.dailyActive && h.species.id == daily.id),
          variant: h.variant,
          mutation: h.mutation,
          isDaily: player.dailyActive && h.species.id == daily.id,
          // Chaque ascension : +50 % d'or et d'XP, +25 % d'écailles. Boss Apex : +150 % XP.
          xpMult: fx.xpMult * h.xpMult * player.ascensionGoldMult * soul * (h.species.boss && player.apexMode ? 2.5 : 1),
          scaleMult: fx.scaleMult * player.ascensionScaleMult * soul * (h.species.boss ? fx.bossLoot : 1),
          extraScales: fx.flatScales,
        )),
    ];
    player.addPearls([for (final _ in results) if (_rng.nextDouble() < fx.pearlChance) 1].length);
    final rewards = player.openChests([for (final c in outcome.chests) (c.tier, c.depth)], _rng, outcome.chestBonus);
    final newBosses = [
      for (final c in results)
        if (c.species.boss && player.beatBoss(c.species.id)) c.species.name,
    ];
    final apexCount = player.apexMode ? results.where((c) => c.species.boss).length : 0;
    final records = player.recordDiveResults(
        catches: results, maxDepth: outcome.maxDepth, chests: outcome.chests.length, dodges: outcome.perfectDodges, bestCombo: outcome.bestCombo);
    // Records battus et succès nouveaux : envoyés à Google en fin de plongée (rien sinon).
    PlayGames.instance.submitScores();
    player.logDive(DiveLog(
      time: DateTime.now(),
      depth: outcome.maxDepth,
      gold: results.fold<int>(0, (a, c) => a + c.value),
      fish: [for (final c in results) c.species.name],
      note: [
        if (newBosses.isNotEmpty) 'Première victoire contre ${newBosses.join(', ')} : un tirage de carte offert',
        if (apexCount > 0) 'Boss Apex vaincu${apexCount > 1 ? 's' : ''} ($apexCount) : bonus de perles',
        if (outcome.chestsLost > 0) outcome.chestsLost > 1 ? '${outcome.chestsLost} coffres perdus' : 'Coffre perdu',
      ].join('\n'),
    ));
    for (final c in results) {
      if (!mounted) return;
      await showCatchReveal(context, c);
    }
    if ((rewards.isNotEmpty || results.isNotEmpty) && mounted) {
      await showDiveLoot(context,
          depth: outcome.maxDepth,
          catches: results,
          chests: rewards,
          mult: outcome.catches.fold<double>(1, (a, h) => max(a, h.mult)));
    }
    if (records.isNotEmpty && mounted) await showNewRecords(context, records);
    if (player.level > before && mounted) await showLevelUp(context, player, before, player.level);
    if (outcome.sharkAte && mounted) await _hullPopup(outcome.maxDepth);
    // Une carte débloquée s'ouvre tout de suite : le choix est obligatoire.
    await _pickPendingCards();
    await _dailyGift();
    await _pickAscensionCard();
  }

  /// Statistiques de la plongée : canne et cartes, plus l'appât du moment.
  DiveStats _diveStats() {
    final st = player.stats;
    final fx = st.cards;
    fx.predatorTutorial = player.world == 1 && !player.predatorTutoSeen;
    fx.leviathan = player.leviathanAvailable;
    // Chaque boss attend à sa profondeur, dès qu'on l'atteint.
    fx.bosses = true;
    fx.recordDepth = player.worldBest;
    fx.known = player.bestiary.keys.toSet();
    fx.knownVariants = {
      for (final e in player.bestiary.entries)
        for (final v in e.value.variants) '${e.key}:$v',
    };
    fx.bossesBeaten = player.bossesBeaten.toSet();
    fx.tensionTutorial = player.world == 1 && !player.invertTutoSeen;
    fx.bossTutorial = !player.bossTutoSeen;
    fx.harpoonTutorial = !player.harpoonTutoSeen;
    // Le frein à deux doigts s'explique quand le plomb rend la descente rapide.
    fx.brakeTutorial = !player.brakeTutoSeen && player.levelOf(Upgrade.plomb) >= 3;
    fx.starTutorial = !player.starTutoSeen;
    fx.bossTutosSeen = player.bossTutosSeen.toSet();
    fx.wanted = player.wanted;
    fx.powers = player.divePowers;
    var sell = st.sellMultiplier * player.aquariumGoldMult;
    var bonusAir = 0.0;
    fx.variantLuck *= player.aquariumVariantMult;
    final obsLv = player.monumentLevel(Monument.observatoire);
    if (obsLv > 0) fx.variantLuck *= 1.2 + 0.05 * (obsLv - 1);
    final syn = computeSynergies(player.activeCards);
    sell *= syn.goldMult;
    fx.scaleMult *= syn.scaleMult;
    fx.variantLuck *= syn.variantLuck;
    bonusAir += syn.extraAir;
    final cb = player.constellationBonuses;
    sell *= 1 + cb.goldPct / 100;
    fx.xpMult *= 1 + cb.xpPct / 100;
    fx.scaleMult *= 1 + cb.scalePct / 100;
    fx.variantLuck *= 1 + cb.variantPct / 100;
    fx.mutationLuck *= 1 + cb.mutationPct / 100;
    bonusAir += cb.airSec;
    fx.freeHits += cb.freeHits;
    fx.bossLoot *= 1 + cb.bossLootPct / 100;
    fx.extraPowerUses += cb.extraPowerUses;
    for (final m in player.activeMascots) {
      final mlv = player.mascotLevel(m);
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
        case Mascot.narval:
          fx.scaleMult *= 1 + 0.15 * mlv;
        case Mascot.pieuvre:
          fx.bossLoot *= 1 + 0.10 * mlv;
        case Mascot.cachalot:
        case Mascot.ophthalmosaure:
        case Mascot.salamandre:
        case Mascot.ouroboros:
          break;
      }
    }
    for (final b in player.useBaits()) {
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
    final lure = player.consumeLure();
    if (lure == Lure.aimantCoffres) fx.magnetRange += 90;
    if (lure == Lure.profond) fx.rareWeight *= 1.5;
    if (player.activeCurses.contains(Curse.sansFilet)) {
      fx.powers = const [];
    }
    if (player.activeCurses.contains(Curse.nuitNoire)) {
      fx.scaleMult *= 1.4;
      fx.variantLuck *= 1.4;
    }
    if (player.activeCurses.contains(Curse.eauxDechainees)) {
      sell *= 1.5;
      fx.xpMult *= 1.5;
      fx.hitCost *= 1.45;
    }
    if (player.activeCurses.contains(Curse.pressionMortelle)) {
      fx.rareWeight *= 1.75;
    }
    // Carte « Flair du jour » : le poisson du jour se montre plus souvent (si aucun appât ne vise déjà une espèce).
    if (fx.dailyLure > 1 && fx.favoredSpecies == null && player.dailyActive) {
      fx.favoredSpecies = Player.dailySpecies(DateTime.now()).id;
      fx.favoredWeight = fx.dailyLure;
    }
    final descMult = 1 + cb.descentPct / 100;
    final ouroBonus = player.activeMascots.contains(Mascot.ouroboros)
        ? 1 + 0.02 * player.mascotLevel(Mascot.ouroboros)
        : 1.0;
    return DiveStats(
      diveTime: st.diveTime + bonusAir,
      descentSpeed: min(DiveStats.maxDescentSpeed + st.leadOvercharge * 0.4, st.descentSpeed * descMult),
      follow: st.follow,
      lightRadius: player.activeCurses.contains(Curse.nuitNoire) ? st.lightRadius * 0.45 : st.lightRadius,
      reelZone: st.reelZone,
      mouthRadius: st.mouthRadius,
      dodgeStep: st.dodgeStep,
      dodgeCap: st.dodgeCap,
      sellMultiplier: sell,
      hull: st.hull,
      cards: fx,
      world: st.world,
      shellHits: st.shellHits,
      shellLootMult: st.shellLootMult,
      cageChance: st.cageChance,
      heatResist: st.heatResist,
      temperBonus: st.temperBonus,
      thermalZone: st.thermalZone,
      gravityControl: st.gravityControl,
      astralWindow: st.astralWindow,
      constellationTime: st.constellationTime * ouroBonus,
      pressureResist: st.pressureResist,
      leadOvercharge: st.leadOvercharge,
      abyssOpen: st.abyssOpen,
      startDepth: player.startDepth,
      curses: player.activeCurses.map((c) => c.name).toSet(),
      apexMode: player.apexMode,
      apexBossesBeaten: player.apexBossesBeaten.toSet(),
      lure: lure?.name,
      mascot: player.activeMascot?.name,
      mascotLevel: player.activeMascot == null ? 0 : player.mascotLevel(player.activeMascot!),
    );
  }

  /// Écran d'ascension, puis la carte améliorée offerte.
  Future<void> _ascension() async {
    final done = await showAscensionSheet(context, player);
    if (done && mounted) await showAscensionFx(context, player.ascensions, player.ascensionGoldMult, player.ascensionScaleMult);
    await _pickAscensionCard();
    // Le tirage de palier (classique, rare, épique ou légendaire selon le niveau atteint).
    if (done && mounted) await _pickPendingCards();
  }

  Future<void> _pickAscensionCard() async {
    if (!player.ascensionPickPending || !mounted) return;
    final choices = player.ascensionChoices(_rng);
    final picked = await showCardUpgradePick(context, player, choices);
    final before = picked == null ? 0 : player.cardLevel(picked.id);
    player.pickAscensionCard(picked);
    // Comme le bouton Améliorer : la carte se retourne sur son nouveau niveau.
    if (picked != null && mounted && player.cardLevel(picked.id) > before) {
      await showCardUpgradeFx(context, picked, before, player.cardLevel(picked.id));
    }
  }

  /// Tirages en attente. Avec le réglage « Tirages plus tard », seuls la carte offerte et un tirage
  /// demandé (bouton carte de l'accueil, un à la fois) s'ouvrent.
  Future<void> _pickPendingCards() async {
    if (player.deferCardDraws && !player.nextPickIsStarter) return;
    await drawPendingCards(context, player, _rng);
  }

  bool get _cardsDeferred => player.deferCardDraws && !player.nextPickIsStarter && player.pendingCardPicks > 0;

  /// Tap sur un bouton : on note que l'élément a été vu, puis on ouvre l'écran.
  /// Repères des éléments que montrent les tutoriels au doigt.
  final _coachKeys = {for (final f in Feature.values) f: GlobalKey()};

  void _open(Feature f, VoidCallback open) {
    Feel.play(Sfx.clic);
    player.markSeen(f);
    open();
  }

  Widget _menuDropItem({
    IconData? icon,
    Widget? leading,
    required String label,
    int? badge,
    bool alertDot = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Sea.cream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Sea.border, width: 2),
              boxShadow: const [BoxShadow(color: Color(0x33003250), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Text(
              label,
              style: const TextStyle(color: Sea.ink, fontSize: 12, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 6),
          _SmallRound(
            icon: icon ?? Icons.circle,
            leading: leading,
            count: badge ?? 0,
            alertDot: alertDot,
            tooltip: label,
            onTap: onTap,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          final (cur, need) = player.levelProgress;
          final started = player.dives > 0;
          final newFeature = Feature.values.where(player.isNew).firstOrNull;
          // Ascension : déverrouillée au niveau 25, puis pour toujours après la première.
          final ascOpen = player.unlocked(Feature.ascension) || player.ascensions > 0;
          return ValueListenableBuilder<bool>(
            valueListenable: Feel.hideUi,
            builder: (context, hidden, _) => Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _waves,
                  // Horloge continue : avec la valeur de l'animation (qui reboucle), les poissons sautaient.
                  builder: (_, _) {
                    final step = 1000 / Feel.targetFps;
                    final ms = (_clock.elapsedMilliseconds ~/ step) * step;
                    return CustomPaint(
                        painter: _SeaPainter(ms / 1000 * 2 * pi / 6,
                            hour: DateTime.now().hour + DateTime.now().minute / 60,
                            fleet: player.fleet.length,
                            record: player.worldBest,
                            world: player.world));
                  },
                ),
              ),
              if (!hidden)
                // Zone tactile centrée sur la mer : évite de lancer la pêche en touchant les réglages ou les bords.
                Positioned(
                  top: 170,
                  bottom: 210,
                  left: 64,
                  right: 64,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _dive,
                  ),
                ),
              if (hidden)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onDoubleTap: () => Feel.setHideUi(false),
                  ),
                )
              else
                SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      if (started)
                        Row(
                          children: [
                            // Les trois monnaies, toujours affichées, à leur taille normale
                            // (les grands nombres s'abrègent : 12,4k).
                            const WalletRow(targets: true),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => showRecordsSheet(context, player),
                              child: const Padding(padding: EdgeInsets.only(left: 6), child: GameIcon('trophy', size: 36)),
                            ),
                            SettingsButton(onTap: _settings),
                          ],
                        ),
                      if (started || player.wanted != null || player.ascensions >= 3) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // En haut à gauche : Objectif, Mondes, Carte, Historique, puis le poisson recherché dessous.
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (started)
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  if (player.pendingCardPicks <= 0 && _goal() != null) ...[
                                    _SmallRound(
                                      icon: Icons.track_changes_rounded,
                                      badge: player.goalSeen != _goal(),
                                      tooltip: 'Objectif',
                                      onTap: _showGoal,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  if (player.ascensions > 0) ...[
                                    _SmallRound(
                                      icon: Icons.public_rounded,
                                      badge: player.worldUnlocked(1) && player.bestDepth2 == 0 && player.world == 0,
                                      tooltip: 'Mondes',
                                      onTap: () => showWorldsSheet(context, player),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  if (_cardsDeferred) ...[
                                    _SmallRound(
                                      icon: Icons.style_rounded,
                                      count: player.pendingCardPicks,
                                      tooltip: 'Tirer une carte',
                                      onTap: () => _open(Feature.cartes, () => drawPendingCards(context, player, _rng, one: true)),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  _SmallRound(
                                    icon: Icons.history_rounded,
                                    tooltip: 'Historique',
                                    onTap: () => showHistorySheet(context, player),
                                  ),
                                ]),
                              if (started && player.wanted != null) const SizedBox(height: 12),
                              // Poisson recherché : médaillon encadré d'or, bulle ×1,5.
                              if (player.wanted != null)
                                _Medallion(
                                  ring: Sea.rare,
                                  badge: '×1,5',
                                  badgeColor: Sea.rare,
                                  bottom: 'Recherché',
                                  onTap: () => showSpeciesSheet(context, player, speciesById(player.wanted!)),
                                  child: FishIcon(species: speciesById(player.wanted!), size: 40),
                                ),
                            ]),
                            const Spacer(),
                            // En haut à droite : bouton rond 3 barres (sans texte) qui déroule les 4 accès en dessous.
                            if (player.ascensions >= 3)
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _SmallRound(
                                    icon: _atelierOpen ? Icons.close_rounded : Icons.menu_rounded,
                                    count: (!_atelierOpen && player.ascStarsFree > 0) ? player.ascStarsFree : 0,
                                    alertDot: !_atelierOpen &&
                                        player.ascStarsFree == 0 &&
                                        player.ascensions >= 10 &&
                                        (!player.seenBathyscaphe || player.canBuyBathyscaphe()),
                                    tooltip: 'Menu',
                                    onTap: () => setState(() => _atelierOpen = !_atelierOpen),
                                  ),
                                  if (_atelierOpen) ...[
                                    const SizedBox(height: 8),
                                    _menuDropItem(
                                      icon: Icons.auto_awesome_rounded,
                                      label: 'Constellations',
                                      badge: player.ascStarsFree > 0 ? player.ascStarsFree : null,
                                      onTap: () {
                                        setState(() => _atelierOpen = false);
                                        showConstellationsSheet(context, player);
                                      },
                                    ),
                                    const SizedBox(height: 6),
                                    _menuDropItem(
                                      icon: Icons.account_balance_rounded,
                                      label: 'Monuments',
                                      onTap: () {
                                        setState(() => _atelierOpen = false);
                                        showMonumentsSheet(context, player);
                                      },
                                    ),
                                    const SizedBox(height: 6),
                                    _menuDropItem(
                                      icon: Icons.water_rounded,
                                      label: 'Aquarium',
                                      onTap: () {
                                        setState(() => _atelierOpen = false);
                                        showAquariumSheet(context, player);
                                      },
                                    ),
                                    const SizedBox(height: 6),
                                    _menuDropItem(
                                      icon: Icons.pets_rounded,
                                      label: 'Compagnons',
                                      onTap: () {
                                        setState(() => _atelierOpen = false);
                                        showCompanionsSheet(context, player);
                                      },
                                    ),
                                    if (player.ascensions >= 10) ...[
                                      const SizedBox(height: 6),
                                      _menuDropItem(
                                        leading: const GameIcon('bathyscaphe', size: 28),
                                        label: 'Bathyscaphe',
                                        alertDot: !player.seenBathyscaphe || player.canBuyBathyscaphe(),
                                        onTap: () {
                                          setState(() => _atelierOpen = false);
                                          showBathyscapheSheet(context, player);
                                        },
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                          ],
                        ),
                      ],
                      const Spacer(),
                      const SizedBox(height: 14),
                      if (player.pendingCardPicks > 0 && !_cardsDeferred)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _RoundAction(
                            key: player.isNew(Feature.cartes) ? _coachKeys[Feature.cartes] : null,
                            label: player.nextPickIsStarter ? 'Carte offerte !' : 'Choisir une carte (${player.pendingCardPicks})',
                            color: const Color(0xFFBA68C8),
                            onTap: () => _open(Feature.cartes, _pickPendingCards),
                            pulse: _waves,
                          ),
                        ),
                      Padding(
                        // Barre du bas : boutons ancrés à gauche et à droite, alignés sur les monnaies du haut.
                        padding: EdgeInsets.zero,
                        child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (player.unlocked(Feature.defis)) ...[
                                  _FeatureButton(
                                    key: _coachKeys[Feature.defis],
                                    icon: 'quest',
                                    label: 'Quêtes',
                                    highlight: player.isNew(Feature.defis),
                                    badge: player.claimableChallenges > 0 || player.claimableAchievements > 0 || player.carnetReady,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.defis, () => showChallengesSheet(context, player)),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.boutique)) ...[
                                  _FeatureButton(
                                    key: _coachKeys[Feature.boutique],
                                    icon: 'shop',
                                    label: 'Échoppe',
                                    highlight: player.isNew(Feature.boutique),
                                    badge: _seenShopDay != _todayKey &&
                                        player.unlocked(Feature.cartes) &&
                                        ((player.dailyShopCard != null && !player.dailyCardBought) ||
                                            (player.doublonTargets.isNotEmpty && !player.doublonBought) ||
                                            (player.canDrawMoreCards && player.scales >= player.packPrice(CardPack.surprise))),
                                    pulse: _waves,
                                    onTap: () => _open(Feature.boutique, () async {
                                      setState(() => _seenShopDay = _todayKey);
                                      await showShopSheet(context, player);
                                      await _pickPendingCards();
                                    }),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.canne))
                                  _FeatureButton(
                                    key: _coachKeys[Feature.canne],
                                    icon: 'rod',
                                    label: 'Améliorer',
                                    highlight: player.isNew(Feature.canne),
                                    badge: player.newUpgrades.isNotEmpty,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.canne, () async {
                                      await showUpgradesSheet(context, player);
                                      player.markUpgradesSeen();
                                    }),
                                  ),
                              ],
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (player.ascensions >= 6) ...[
                                GestureDetector(
                                  onTap: () => showAltarPanel(context, player),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: player.activeCurses.isNotEmpty ? Sea.coral : Sea.cream,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: player.activeCurses.isNotEmpty ? Sea.coralShadow : Sea.border,
                                        width: 2,
                                      ),
                                      boxShadow: const [BoxShadow(color: Color(0x33003250), blurRadius: 6, offset: Offset(0, 2))],
                                    ),
                                    child: Text(
                                      player.activeCurses.isNotEmpty
                                          ? 'Défi (${player.activeCurses.length})'
                                          : 'Défi',
                                      style: TextStyle(
                                        color: player.activeCurses.isNotEmpty ? Colors.white : Sea.ink,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              if (player.availableStartDepths.length > 1) ...[
                                GestureDetector(
                                  onTap: () {
                                    Feel.play(Sfx.clic);
                                    final list = player.availableStartDepths;
                                    final idx = list.indexOf(player.startDepth);
                                    player.setStartDepth(list[(idx + 1) % list.length]);
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: player.startDepth > 0 ? Sea.coral : const Color(0xBB0B2B36),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: Colors.white38, width: 1),
                                    ),
                                    child: Text(
                                      player.startDepth > 0 ? 'Départ : ${player.startDepth.round()} m' : 'Départ : 0 m',
                                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                              ],
                              if (player.bait != null || player.bait2 != null) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Sea.cream.withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Sea.border, width: 1.5),
                                  ),
                                  child: Text(
                                    player.bait != null && player.bait2 != null
                                        ? 'Appât : ${player.bait!.shortLabel} et ${player.bait2!.shortLabel}'
                                        : 'Appât : ${(player.bait ?? player.bait2)!.shortLabel}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Sea.ink, fontSize: 11, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                              _CastButton(
                                  onTap: _dive,
                                  pulse: _waves,
                                  firstTime: !started,
                                  level: started ? player.level : null,
                                  progress: cur / need),
                            ],
                          ),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (player.unlocked(Feature.port)) ...[
                                  _FeatureButton(
                                    key: _coachKeys[Feature.port],
                                    icon: 'port',
                                    label: 'Port',
                                    highlight: player.isNew(Feature.port),
                                    badge: player.anyHoldFull || player.anyExcursionBack,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.port, () async {
                                      final hadBoats = player.fleet.isNotEmpty;
                                      await showPortSheet(context, player);
                                      if (!hadBoats && player.fleet.isNotEmpty) await Notifier.requestPermission();
                                      await _pickPendingCards();
                                    }),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.bestiaire))
                                  _FeatureButton(
                                    key: _coachKeys[Feature.bestiaire],
                                    icon: 'book',
                                    label: 'Bestiaire',
                                    highlight: player.isNew(Feature.bestiaire),
                                    badge: player.unclaimedSpecies > 0 || player.claimableCollections > 0,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.bestiaire, () async {
                                      await showBestiarySheet(context, player);
                                      await _pickPendingCards();
                                    }),
                                  ),
                                // Visible (verrouillée) dès le bestiaire, pour donner envie d'atteindre le niveau 25.
                                if (player.unlocked(Feature.bestiaire)) ...[
                                  const SizedBox(height: 10),
                                  _FeatureButton(
                                    key: _coachKeys[Feature.ascension],
                                    icon: 'ascension',
                                    label: ascOpen ? 'Ascension' : 'Niv. ${player.currentAscensionLevel}',
                                    locked: !ascOpen,
                                    badge: player.level >= player.currentAscensionLevel && _seenAscensionAt != player.ascensions,
                                    highlight: player.isNew(Feature.ascension),
                                    pulse: _waves,
                                    // Verrouillé : on voit les explications, le bouton reste fermé jusqu'au niveau 25.
                                    onTap: () {
                                      if (player.level >= player.currentAscensionLevel) {
                                        setState(() => _seenAscensionAt = player.ascensions);
                                      }
                                      if (ascOpen) {
                                        _open(Feature.ascension, _ascension);
                                      } else {
                                        _ascension();
                                      }
                                    },
                                  ),
                                ],
                                if (player.unlocked(Feature.bestiaire) && player.unlocked(Feature.cartes))
                                  const SizedBox(height: 10),
                                if (player.unlocked(Feature.cartes))
                                  _FeatureButton(
                                    key: player.isNew(Feature.cartes) && player.pendingCardPicks > 0 ? null : _coachKeys[Feature.cartes],
                                    icon: 'card',
                                    label: 'Cartes',
                                    highlight: player.isNew(Feature.cartes) && player.pendingCardPicks == 0,
                                    badge: player.upgradableCards > _seenCardsCount,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.cartes, () async {
                                      setState(() => _seenCardsCount = player.upgradableCards);
                                      await showCardsSheet(context, player);
                                    }),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!hidden)
                Seagull(
                  enabled: player.dives >= 3,
                  rate: player.stats.cards.seagullRate,
                  onCaught: () async {
                    Feel.medium();
                    final rewards = player.gullReward();
                    await showDiveLoot(context, depth: 0, catches: const [], chests: rewards, mult: 1, title: 'Cadeau de la mouette');
                  },
                ),
              if (!hidden && newFeature != null && !_gift) _coach(newFeature),
            ],
            ),
          );
        },
      ),
    );
  }

  /// Tutoriel au doigt pour l'élément qui vient d'apparaître.
  Widget _coach(Feature f) {
    final isButton = f != Feature.poissonDuJour;
    return Positioned.fill(
      child: CoachMark(
        key: ValueKey(f),
        target: _coachKeys[f]!,
        title: 'Nouveau : ${f.title}',
        text: f.tip,
        onDismiss: isButton ? null : () => player.markSeen(f),
      ),
    );
  }

  /// Réglages : son et vibrations.
  /// Le monstre a gobé l'hameçon (600 m ou 1000 m) : on affiche le véritable prérequis bloquant.
  Future<void> _hullPopup(double maxDepth) {
    final w = player.world;
    final String msg;
    if (maxDepth >= 1000 && !player.abyssUnlocked) {
      final minAsc = bathyscapheMinAsc[w.clamp(0, bathyscapheMinAsc.length - 1)];
      if (player.ascensions < minAsc) {
        msg = 'Ascension $minAsc nécessaire pour descendre sous 1000 m';
      } else if (player.bathyscapheStage <= w) {
        msg = 'Bathyscaphe niveau ${w + 1} nécessaire pour descendre sous 1000 m';
      } else {
        final (bDone, bNeed, isApex) = player.abyssBossProgress(w);
        msg = 'Boss vaincus : $bDone / $bNeed ${isApex ? 'Apex ' : ''}pour descendre sous 1000 m';
      }
    } else if (player.levelOf(Upgrade.coque) <= 0) {
      msg = 'Achète la Coque renforcée pour descendre sous 600 m';
    } else {
      msg = 'Améliore ta canne à pêche pour descendre plus bas';
    }
    return showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Trop profond !',
                textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFE0573A), fontWeight: FontWeight.w900, fontSize: 22)),
            const SizedBox(height: 10),
            _GoalPill(text: msg),
            const SizedBox(height: 16),
            RopeButton(label: 'Compris', width: 200, height: 52, fontSize: 18, onTap: () => Navigator.pop(d)),
          ]),
        ),
      ),
    );
  }

  /// L'objectif en bulle : le texte, et la carte des régions pour s'y retrouver.
  Future<void> _showGoal() async {
    final goal = _goal();
    if (goal == null) return;
    player.markGoalSeen(goal);
    await showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: Colors.transparent,
        child: WoodPanel(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _GoalPill(text: goal),
            const SizedBox(height: 16),
            RopeButton(
              label: 'Voir la carte',
              width: 220,
              height: 52,
              fontSize: 18,
              onTap: () {
                Navigator.pop(d);
                showRegionMap(context, player);
              },
            ),
          ]),
        ),
      ),
    );
  }

  /// Le prochain objectif du joueur (bouton rond Objectif).
  String? _goal() {
    final record = player.worldBest;
    final hull = player.levelOf(Upgrade.coque) > 0 || player.world == 1;
    for (final b in bossLadderOf(player.world)) {
      if (player.bossesBeaten.contains(b.id)) continue;
      final d = b.minDepth.round();
      if (d >= 600 && !hull) {
        if (player.ascensions > 0) return 'Achète la coque renforcée pour la fosse';
        break;
      }
      return record + 5 >= d ? 'Bats le boss : ${b.name} ($d m)' : 'Descends à $d m pour trouver ${b.name}';
    }
    if (player.worldUnlocked(1) && player.bestDepth2 == 0) return 'Plonge dans la mer préhistorique (bouton Mondes)';
    if (player.level < Player.ascensionLevel) return 'Atteins le niveau ${Player.ascensionLevel}';
    return 'Fais ton ascension';
  }

  Future<void> _settings() => showSettingsSheet(context, player: player);
}

/// Médaillon rond de l'accueil (poisson recherché) : contenu au centre, bulle en haut, pastille en bas.
class _Medallion extends StatelessWidget {
  const _Medallion(
      {required this.child, this.badge, this.badgeColor = Sea.coral, this.bottom, this.ring = Sea.border, this.onTap});
  final Widget child;
  final String? badge;
  final Color badgeColor;
  final String? bottom;
  final Color ring;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 62,
        height: 58,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Sea.cream,
                  border: Border.all(color: ring, width: 3),
                  boxShadow: [
                    const BoxShadow(color: Color(0x44000000), blurRadius: 8),
                  ],
                ),
                alignment: Alignment.center,
                child: child,
              ),
            ),
            if (badge != null) Positioned(
              right: 0,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                    color: badgeColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white, width: 2)),
                child: Text(badge!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 10)),
              ),
            ),
            if (bottom != null)
              // Centrée sous le médaillon, pour ne jamais sortir de l'écran.
              Positioned(
                left: -20,
                width: 90,
                bottom: 0,
                child: Center(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: Sea.title, borderRadius: BorderRadius.circular(10)),
                  child: Text(bottom!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 10)),
                )),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pastille « Objectif » : ce qu'il y a à faire ensuite.
class _GoalPill extends StatelessWidget {
  const _GoalPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
        decoration: BoxDecoration(
          color: Sea.cream,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Sea.border, width: 2.5),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 3))],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(12)),
              child: const Text('Objectif',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12, decoration: TextDecoration.none)),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(text,
                  softWrap: true,
                  style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 14, decoration: TextDecoration.none)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Le gros bouton rond pour plonger.
class _CastButton extends StatelessWidget {
  const _CastButton({required this.onTap, required this.pulse, required this.firstTime, this.level, this.progress = 0});

  /// Niveau et barre d'XP, incrustés dans le bas du bouton.
  final int? level;
  final double progress;
  final VoidCallback onTap;
  final Animation<double> pulse;
  final bool firstTime;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: pulse,
          builder: (_, child) {
            final p = (sin(pulse.value * 2 * pi * 3) + 1) / 2;
            return Transform.scale(
              scale: 1 + 0.03 * p,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: Sea.teal.withValues(alpha: 0.25 + 0.3 * p), blurRadius: 14 + 12 * p)],
                ),
                child: child,
              ),
            );
          },
          child: Stack(
            children: [
              RopeButton.fish(label: 'PÊCHER', onTap: onTap, height: 74, fontSize: 26, width: 164, labelLift: level == null ? 0 : 16),
              // Barre d'XP incrustée dans le bas du bouton, niveau à droite (façon Dofus).
              if (level != null)
                Positioned(
                  left: 16,
                  right: 12,
                  top: 50,
                  child: IgnorePointer(
                    child: Row(children: [
                      Expanded(
                        child: Container(
                          key: Wallet.targets['xp'],
                          height: 9,
                          decoration: BoxDecoration(
                            color: Sea.tealShadow,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: const Color(0x88FFFFFF), width: 1.2),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: progress.clamp(0.0, 1.0),
                            child: Container(decoration: BoxDecoration(color: Sea.gold, borderRadius: BorderRadius.circular(5))),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('$level',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14, height: 1)),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        if (firstTime) ...[
          const SizedBox(height: 6),
          const Text('Touche l\'écran pour pêcher',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14, shadows: [
                Shadow(color: Colors.black54, blurRadius: 6),
              ])),
        ],
      ],
    );
  }
}

/// Bouton rond d'un écran (canne, cartes, bestiaire). Il pulse tant qu'il est nouveau.
class _FeatureButton extends StatelessWidget {
  const _FeatureButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.pulse,
    this.highlight = false,
    this.badge = false,
    this.locked = false,
  });

  /// Grisé avec un cadenas : pas encore débloqué.
  final bool locked;

  final String icon;
  final String label;
  final VoidCallback onTap;
  final Animation<double> pulse;
  final bool highlight;

  /// Pastille : quelque chose de nouveau à voir à l'intérieur.
  final bool badge;

  static const size = 64.0;

  /// Bouton carré arrondi crème (64 px), l'icône en haut et le nom dessous, comme sur la maquette.
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (_, _) {
          final p = highlight ? (sin(pulse.value * 2 * pi * 4) + 1) / 2 : 0.0;
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Sea.cream,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: highlight ? Color.lerp(Sea.border, Sea.coral, p)! : Sea.border, width: 3),
              boxShadow: [
                BoxShadow(
                  color: highlight ? Sea.coral.withValues(alpha: 0.5 * p) : const Color(0x40003250),
                  blurRadius: 8 + 10 * p,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                    left: 0,
                    right: 0,
                    top: 4,
                    child: Center(
                        child: locked
                            ? Opacity(
                                opacity: 0.45,
                                child: ColorFiltered(
                                  colorFilter: const ColorFilter.matrix([
                                    0.33, 0.33, 0.33, 0, 0, //
                                    0.33, 0.33, 0.33, 0, 0, //
                                    0.33, 0.33, 0.33, 0, 0, //
                                    0, 0, 0, 1, 0,
                                  ]),
                                  child: GameIcon(icon, size: 34),
                                ),
                              )
                            : GameIcon(icon, size: 34))),
                if (locked)
                  const Positioned(left: 0, right: 0, top: 12, child: Center(child: Icon(Icons.lock_rounded, color: Sea.title, size: 22))),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 4,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(label, style: const TextStyle(color: Sea.title, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
                if (badge)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Sea.coral,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2.5),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Bouton large pour une action importante (choisir une carte).
class _RoundAction extends StatelessWidget {
  const _RoundAction({super.key, required this.label, required this.color, required this.onTap, required this.pulse});

  final String label;
  final Color color;
  final VoidCallback onTap;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulse,
      builder: (_, child) {
        final p = (sin(pulse.value * 2 * pi * 4) + 1) / 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35 + 0.35 * p), blurRadius: 12 + 12 * p)],
          ),
          child: child,
        );
      },
      child: RopeButton(label: label, icon: 'card', onTap: onTap, height: 58, fontSize: 18),
    );
  }
}

/// Décor de la surface (style réaliste) : ciel, montagnes, barque, et la mer vue en coupe
/// avec ses rayons de lumière, quelques poissons et le fond.
class _SeaPainter extends CustomPainter {
  _SeaPainter(this.t, {this.hour = 12, this.fleet = 0, this.record = 0, this.world = 0});

  /// Monde choisi : la mer préhistorique a son ciel de volcans et ses propres poissons.
  final int world;

  /// Record de profondeur : la même planche qu'au départ de la plongée.
  final double record;

  final double t;

  /// Heure réelle : la lumière du ciel la suit (matin rosé, soir doré), sans faire la nuit.
  final double hour;

  /// Bateaux de la flotte : ils passent au loin, sur l'horizon.
  final int fleet;

  static final _ambient = [
    for (final id in ['sardine', 'maquereau', 'poisson_clown', 'rouget', 'dorade', 'sardine', 'bar'])
      allSpecies.firstWhere((s) => s.id == id),
  ];
  static final _ambient2 = [
    for (final id in ['pikaia', 'trilobite', 'sacabambaspis', 'dipterus', 'pikaia', 'opabinia', 'sacabambaspis'])
      allSpecies.firstWhere((s) => s.id == id),
  ];

  /// Position des poissons de l'accueil à l'instant [t] : la plongée reprend exactement les mêmes.
  static List<IntroFish> ambientAt(double t, Size size, {int world = 0}) {
    final w = size.width, h = size.height;
    final horizon = h * 0.36;
    final list = world == 1 ? _ambient2 : _ambient;
    return [
      for (var i = 0; i < list.length; i++)
        () {
          final s = list[i];
          final dir = i.isEven ? 1.0 : -1.0;
          final speed = 0.03 + (i % 3) * 0.015;
          var p = (t / (2 * pi) * speed * 6 + i * 0.37) % 1.4 - 0.2;
          if (dir < 0) p = 1 - p;
          final y = horizon + (h - horizon) * (0.12 + (i * 0.113) % 0.6);
          // Vitesse à l'écran (px/s) : t avance de 2π/6 par seconde.
          return IntroFish(s, p * w, y, dir, s.length * 0.4, speed * w);
        }(),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // Même cadrage que le début de la plongée (surface à 36 % de la hauteur, bateau au même endroit).
    final horizon = h * 0.36;

    final old = world == 1;
    if (world == 2) {
      drawVolcanicSky(canvas, w, horizon, t);
    } else if (world == 3) {
      drawAstralSky(canvas, w, horizon, t);
    } else if (old) {
      drawPrehistoricSky(canvas, w, horizon, t);
    } else {
      drawSky(canvas, w, horizon, t);
      _tintSky(canvas, w, horizon);
      _fleetOnHorizon(canvas, w, horizon);
    }

    // Mer en coupe : surface sombre puis profondeur.
    final sea = Rect.fromLTWH(0, horizon, w, h - horizon);
    final seaColors = switch (world) {
      1 => const [Color(0xFF2A9E8F), Color(0xFF1C6E62), Color(0xFF0F4740), Color(0xFF07261F)],
      2 => const [Color(0xFFC97B2E), Color(0xFF9C4B26), Color(0xFF6B2D1F), Color(0xFF331410)],
      3 => const [Color(0xFF3F51B5), Color(0xFF31358C), Color(0xFF4A2570), Color(0xFF150E36)],
      _ => const [Color(0xFF1E8FB5), Color(0xFF0E5C8C), Color(0xFF06345C), Color(0xFF021A33)],
    };
    canvas.drawRect(
      sea,
      Paint()
        ..shader = ui.Gradient.linear(
            Offset(0, horizon),
            Offset(0, h),
            seaColors,
            const [0, 0.3, 0.7, 1]),
    );
    drawLightRays(canvas, sea, t, 1);
    if (old) {
      // Pas de fond dans la mer préhistorique : des débris dérivent.
      for (var i = 0; i < 5; i++) {
        drawPrehistoricDrift(canvas, i % 3, Offset(w * (0.1 + 0.2 * i), horizon + (h - horizon) * (0.35 + 0.12 * (i % 3))), 1.0, t / 2, 0.3);
      }
    }

    // Quelques poissons qui passent, à des profondeurs différentes.
    for (final f in ambientAt(t, size, world: world)) {
      drawFish(canvas, f.s, Offset(f.x, f.y), length: f.len, dir: f.dir, wobble: t * 6 + f.y);
    }

    if (!old) drawSeabed(canvas, Rect.fromLTWH(0, h - 220, w, 220), t);
    // Même horloge qu'en plongée (secondes) : la planche y reprend exactement sa place.
    if (record >= 5) drawRecordSign(canvas, w, horizon, record, t / (2 * pi / 6));

    // Ligne de flottaison et petites vagues.
    final wave = Path()..moveTo(0, horizon);
    for (double x = 0; x <= w; x += 8) {
      wave.lineTo(x, horizon + sin(x / 30 + t * 2) * 2.5);
    }
    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x88E6F6FF),
    );

    // Barque, et le fil qui descend jusqu'à l'hameçon.
    final boatC = Offset(w / 2 - (Sprites.boat != null ? 50 : 0), horizon + sin(t * 1.6) * 2);
    final tip = drawBoat(canvas, boatC, tilt: sin(t) * 0.02);
    final hookP = Offset(tip.dx + 6 + sin(t * 0.8) * 6, horizon + (h - horizon) * 0.42);
    canvas.drawLine(tip, hookP, Paint()..color = const Color(0xBBFFFFFF)..strokeWidth = 1.1);
    final hook = Path()
      ..moveTo(hookP.dx, hookP.dy)
      ..lineTo(hookP.dx, hookP.dy + 11)
      ..arcToPoint(Offset(hookP.dx - 8, hookP.dy + 8), radius: const Radius.circular(5));
    canvas.drawPath(
      hook,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFD6DEE6),
    );
    canvas.drawCircle(hookP, 3.5, Paint()..color = const Color(0xFFE05A47));
  }

  /// Matin rosé (6 h à 10 h), soir doré (17 h à 21 h) : un voile léger sur le ciel.
  void _tintSky(Canvas canvas, double w, double horizon) {
    double bump(double a, double b) {
      if (hour < a || hour > b) return 0;
      return sin((hour - a) / (b - a) * pi);
    }

    final morning = bump(5.5, 10.5), evening = bump(16.5, 21.5);
    if (morning <= 0 && evening <= 0) return;
    final rect = Rect.fromLTWH(0, 0, w, horizon);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, 0), Offset(0, horizon), [
          Color.lerp(const Color(0x00FFB4A0), const Color(0x00FFA040), evening / (morning + evening))!
              .withValues(alpha: 0.05 * max(morning, evening)),
          Color.lerp(const Color(0xFFFFB4A0), const Color(0xFFFF9A3C), evening / (morning + evening))!
              .withValues(alpha: 0.28 * max(morning, evening)),
        ]),
    );
  }

  /// Les bateaux de la flotte, tout petits au loin, qui glissent sur l'horizon.
  void _fleetOnHorizon(Canvas canvas, double w, double horizon) {
    for (var i = 0; i < fleet; i++) {
      final speed = 0.012 + 0.004 * i;
      final x = ((t * speed + i * 0.31) % 1.2 - 0.1) * w;
      final y = horizon - 3 + sin(t * 1.3 + i) * 0.8;
      final k = 0.8 + 0.15 * i;
      final hull = Path()
        ..moveTo(x - 13 * k, y - 4 * k)
        ..lineTo(x + 13 * k, y - 4 * k)
        ..lineTo(x + 9 * k, y + 1)
        ..lineTo(x - 10 * k, y + 1)
        ..close();
      final col = Paint()..color = const Color(0x99304A5C);
      canvas.drawPath(hull, col);
      canvas.drawRect(Rect.fromLTWH(x - 4 * k, y - 10 * k, 7 * k, 6 * k), col);
      canvas.drawLine(Offset(x + 6 * k, y - 4 * k), Offset(x + 6 * k, y - 16 * k), col..strokeWidth = 1.2);
    }
  }

  @override
  bool shouldRepaint(covariant _SeaPainter old) => old.t != t;
}


/// Petit bouton rond de l'accueil (Objectif, Historique), avec une pastille corail quand il y a du nouveau.
class _SmallRound extends StatelessWidget {
  const _SmallRound({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.leading,
    this.badge = false,
    this.alertDot = false,
    this.count = 0,
  });

  final IconData icon;
  final Widget? leading;
  final String tooltip;
  final VoidCallback onTap;
  final bool badge;
  final bool alertDot;

  /// Nombre affiché dans une pastille (0 : pas de pastille).
  final int count;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: () {
            Feel.select();
            onTap();
          },
          child: SizedBox(
            width: 50,
            height: 50,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Sea.cream,
                  border: Border.all(color: Sea.border, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 8, offset: Offset(0, 3))],
                ),
                alignment: Alignment.center,
                child: leading ?? Icon(icon, color: Sea.title, size: 28),
              ),
              if (badge)
                Positioned(
                  right: -2,
                  top: -2,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Sea.coral,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                  ),
                ),
              if (alertDot && count <= 0)
                Positioned(
                  right: -5,
                  top: -5,
                  child: Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE53935),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                    child: const Text(
                      '!',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, height: 1),
                    ),
                  ),
                ),
              if (count > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Sea.coral,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                    child: Text('$count', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, height: 1)),
                  ),
                ),
            ]),
          ),
        ),
      );
}
