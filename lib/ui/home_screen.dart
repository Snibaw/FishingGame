import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/bubble.dart';
import '../lang.dart';
import '../data/crew.dart';
import '../data/daily.dart';
import '../data/endgame.dart';
import '../data/features.dart';
import 'abyss_pit.dart';
import 'account_sheet.dart';
import 'app_layer.dart' show ChatBubble, appNavigator, homeFront, showAppNote;
import 'boss_book.dart';
import 'coach.dart';
import 'coop_lobby.dart';
import 'crew_chat.dart';
import 'coop_screen.dart' show salonDive;
import 'crew_deck.dart';
import 'crew_sheet.dart';
import 'endgame_sheets.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/zones.dart';
import '../data/variants.dart';
import '../game/boat_painter.dart';
import '../game/fish_painter.dart';
import '../game/hook_painter.dart';
import '../game/scenery.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../state/crash_report.dart';
import '../state/crew.dart';
import '../state/push.dart';
import '../state/online.dart';
import '../state/rating.dart';
import '../state/site_update.dart';
import '../state/updates.dart';
import '../state/dive_setup.dart';
import '../state/dive_slip.dart';
import '../state/player.dart';
import '../game/notifier.dart';
import 'dive_screen.dart';
import 'world_show.dart';
import 'town.dart';
import 'road.dart';
import 'depth_help.dart';
import 'dive_report.dart';
import 'fx.dart';
import 'seagull.dart';
import 'sheets.dart';
import 'my_day.dart';
import 'resource_sheet.dart';
import 'skins_sheet.dart';
import 'firsts.dart';
import 'gift_dialog.dart';
import 'help_screen.dart';
import 'invite_link.dart';
import 'theme.dart';
import 'anims.dart';
import 'voie_screen.dart';
import 'weekly.dart';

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
  final _playClock = Stopwatch()..start();
  Timer? _playTimer;
  final _seaShot = SnapshotController();

  void _flushPlayTime() {
    final s = _playClock.elapsed.inSeconds;
    if (s <= 0) return;
    _playClock.reset();
    player.addPlayTime(s);
  }

  Player get player => widget.player;

  /// La mer s'arrête dès qu'un menu ou une plongée passe devant : rien à dessiner, batterie épargnée.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final front = ModalRoute.isCurrentOf(context) ?? true;
    // Après la construction en cours : la bulle au-dessus de tout s'efface devant celle de l'accueil.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) homeFront.value = front;
    });
    if (front) {
      _askSaveConflict();
      _warnSaveTooNew();
    }
    // Ce que voient les équipiers : l'accueil, ou le menu ouvert (la plongée s'annonce elle-même).
    if (front) {
      Crew.instance.doing(MateDoing.home);
      // Un message arrivé pendant une plongée ou dans un menu s'affiche dès le retour.
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkMail());
      _announceFirsts();
    } else if (!_diving) {
      Crew.instance.doing(MateDoing.menu, what: _FeatureButton.last);
    }
    // Pas de photo de la mer sur navigateur : la prendre fige la page, alors que la mer est déjà à l'arrêt.
    _seaShot.allowSnapshotting = !front && !kIsWeb;
    if (front == _waves.isAnimating) return;
    if (front) {
      _clock.start();
      _waves.repeat();
    } else {
      _clock.stop();
      _waves.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    // Les monnaies restent affichées en haut dans tous les menus.
    Wallet.listenable = widget.player;
    Wallet.read = () => (widget.player.gold, widget.player.scales, widget.player.pearls);
    Wallet.readNacre = () => widget.player.blackNacre;
    salonDive = _dive;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Retour de Google (navigateur) : le joueur attend sa partie, avant tout le reste.
      await finishGoogleReturn(context);
      // La page s'est rechargée au milieu d'une pêche : elle reprend, avant tout le reste.
      if (mounted) await _resumeDive();
      // Ouvert par une notification : ce qu'elle annonce passe avant le reste.
      if (mounted) await _openPush();
      if (mounted) await _dailyGift();
      // Un lien d'invitation passe avant la proposition de compte, qu'il contient déjà.
      if (mounted && !await offerCrewInvite(context, player) && mounted) await showOnlineInvite(context, player);
      if (mounted) await _checkGifts();
      // Cycle commencé sans voie : on la propose une fois par lancement, « Plus tard » reste possible.
      if (mounted && player.voie == null && player.ascensions >= 1 && !_diving && ModalRoute.of(context)?.isCurrent == true) {
        await chooseCyclePath(context, player);
      }
    });
    // Un cadeau ou un message peut arriver pendant qu'on joue : la liaison d'équipage le signale.
    Crew.instance.addListener(_checkMail);
    Online.instance.addListener(_askSaveConflict);
    Online.instance.addListener(_warnSaveTooNew);
    Online.instance.addListener(_announceFirsts);
    unawaited(Crew.instance.start(player));
    startHelpDive = (boss, allies) => _dive(rescue: (boss: boss, allies: allies));
    // Temps de jeu, pour la demande de note (version Play Store seulement) et la statistique du joueur.
    Rating.resume();
    _playTimer = Timer.periodic(const Duration(seconds: 30), (_) => _flushPlayTime());
    unawaited(_readGoogleSnooze());
    // Nouvelle version sur GitHub ? On propose, le joueur choisit.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
    // Retour dans l'appli : vérification de mise à jour et cadeau du jour (sans vider la cale automatiquement).
    _life = AppLifecycleListener(
        onHide: () {
          Rating.pause();
          _flushPlayTime();
          _playClock.stop();
          player.flushSave();
          Crew.instance.sleep();
          Notifier.scheduleFleet(player);
        },
        onResume: () {
      Rating.resume();
      _playClock.start();
      Crew.instance.wake();
      // Retour dans l'appli : on regarde à nouveau s'il y a une nouvelle version.
      Updates.start();
      _checkUpdate();
      _reloadSite();
      _openPush().then((_) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        _dailyGift().then((_) => _checkGifts());
      });
    });
  }

  /// La notification touchée : la discussion, ou l'invitation en coop si le groupe est encore au salon.
  Future<void> _openPush() async {
    final push = await Push.opened();
    if (push == null || !mounted) return;
    final crew = Crew.instance;
    final (:kind, :from) = push;
    // Un message de Snibaw : il s'affiche avec les cadeaux, juste après.
    if (kind == 'admin') return;
    // Après un redémarrage, l'invitation ne doit pas être proposée une deuxième fois.
    if (kind == 'invite') crew.closeInvite(from);
    await crew.refresh();
    final top = appNavigator.currentState?.overlay?.context;
    if (!mounted || top == null || !top.mounted || !crew.joined) return;
    if (kind == 'help' || kind == 'helper') {
      unawaited(showHelp(top, kind == 'help' ? from : Online.instance.playerName ?? ''));
      return;
    }
    if (kind != 'invite') {
      unawaited(showCrewChat(top, to: kind == 'dm' ? from : null));
      return;
    }
    crew.closeInvite(from);
    if (CoopLobby.instance.room != null) return;
    final salon = crew.coop;
    if (salon == null || salon.playing || !salon.players.any((p) => p.$1 == from)) {
      showAppNote(tr('Le groupe de $from n\'est plus au salon', '$from\'s group has left the lobby'));
      return;
    }
    if (await askSure(top, tr('$from t\'invite en coop', '$from invites you to co-op'), tr('Tu gardes la main jusqu\'au départ.', 'You keep playing until it starts.'), tr('J\'y vais !', 'I\'m in!')) && mounted) {
      CoopLobby.instance.join(player);
      showAppNote(tr('Tu es dans le groupe', 'You\'re in the group'));
    }
  }

  bool _siteUpdateReady = false;

  /// Sur navigateur, une page reste ouverte des jours : au retour, on propose la nouvelle version sans recharger par surprise.
  Future<void> _reloadSite() async {
    if (!await newSiteReady() || !mounted) return;
    if (!_siteUpdateReady) setState(() => _siteUpdateReady = true);
  }

  Future<void> _applySiteUpdate() async {
    Feel.play(Sfx.clic);
    await player.flushSave();
    await Online.instance.sync().timeout(const Duration(seconds: 4), onTimeout: () {});
    reloadSite();
  }

  /// Le serveur signale un message que cet appareil ne peut pas prendre (parties à départager, jeu à mettre à jour) :
  /// on ne le redemande pas à chaque signe de vie.
  DateTime? _nothingAt;

  void _checkMail() {
    final last = _nothingAt;
    if (Online.instance.waitingGifts.isEmpty && last != null && DateTime.now().difference(last) < const Duration(minutes: 5)) return;
    if (Crew.instance.mail || Online.instance.waitingGifts.isNotEmpty) _checkGifts();
  }

  bool _claiming = false;

  /// Cadeaux et messages du développeur : seulement devant l'accueil, jamais par-dessus une plongée ou un menu.
  Future<void> _checkGifts() async {
    final awake = WidgetsBinding.instance.lifecycleState;
    if (_claiming || !mounted || _diving || (awake != null && awake != AppLifecycleState.resumed) || ModalRoute.of(context)?.isCurrent != true) return;
    _claiming = true;
    Crew.instance.mail = false;
    try {
      final gifts = await Online.instance.claimGifts();
      _nothingAt = gifts.isEmpty ? DateTime.now() : null;
      for (final gift in gifts) {
        // Parti en plongée ou dans un menu entre-temps : le message attendra le retour à l'accueil.
        if (!mounted || _diving || ModalRoute.of(context)?.isCurrent != true) break;
        await showGift(context, gift);
        await Online.instance.giftSeen(gift);
      }
    } finally {
      _claiming = false;
    }
  }

  late final AppLifecycleListener _life;

  bool _conflictOpen = false;

  /// La partie a avancé sur deux appareils : la question attend que l'accueil soit devant.
  void _askSaveConflict() {
    if (Online.instance.conflict == null || _conflictOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _conflictOpen || _diving || ModalRoute.of(context)?.isCurrent != true) return;
      _conflictOpen = true;
      await showSaveConflict(context, player);
      _conflictOpen = false;
    });
  }

  bool _tooNewWarned = false;

  /// La partie en ligne est plus récente que ce jeu : dit une fois par lancement, devant l'accueil.
  void _warnSaveTooNew() {
    if (!Online.instance.tooOld || _tooNewWarned) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _tooNewWarned || _diving || ModalRoute.of(context)?.isCurrent != true) return;
      _tooNewWarned = true;
      await showSaveTooNew(context);
    });
  }

  bool _firstsOpen = false;

  /// Un « premier du jeu » décroché : annoncé devant l'accueil, jamais par-dessus une plongée ou un menu.
  void _announceFirsts() {
    if (_firstsOpen || Online.instance.wonFirsts.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _firstsOpen || _claiming || _diving || ModalRoute.of(context)?.isCurrent != true) return;
      final keys = Online.instance.wonFirsts;
      if (keys.isEmpty) return;
      _firstsOpen = true;
      await showFirstsWon(context, keys);
      await Online.instance.firstsSeen();
      _firstsOpen = false;
    });
  }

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
    _playTimer?.cancel();
    _flushPlayTime();
    Crew.instance.removeListener(_checkMail);
    Online.instance.removeListener(_askSaveConflict);
    Online.instance.removeListener(_warnSaveTooNew);
    Online.instance.removeListener(_announceFirsts);
    startHelpDive = null;
    Crew.instance.sleep();
    _life.dispose();
    _waves.dispose();
    _seaShot.dispose();
    super.dispose();
  }

  bool _diving = false;

  /// Plongée de la semaine : canne prêtée, rien n'est vendu, seul le score compte.
  Future<void> _weeklyDive() async {
    if (_diving) return;
    _diving = true;
    Updates.diving = true;
    final stats = player.weeklyDive();
    await Sprites.focus(stats.world);
    if (!mounted) return;
    Feel.ambience(Ambience.fond, world: stats.world);
    DiveOutcome? outcome;
    try {
      outcome = await Navigator.of(context).push<DiveOutcome>(MaterialPageRoute(
          builder: (_) => DiveScreen(player: player, stats: stats, seed: Player.weekStart(DateTime.now()).millisecondsSinceEpoch ~/ 1000)));
    } finally {
      _diving = false;
      Updates.diving = false;
    }
    Feel.ambience(Ambience.surface, world: player.world);
    unawaited(Sprites.focus(player.world));
    if (outcome == null || !mounted) return;
    _FeatureButton.last = 'report';
    final points = DiveSetup.weeklyScore(
        outcome.maxDepth, outcome.catches.map((h) => (h.species.rarity, h.variant != Variant.normal, h.mutation != Mutation.aucune)));
    final before = player.weeklyBest;
    final won = player.recordWeekly(points);
    if (points > 0) unawaited(Online.instance.submitWeekly(points));
    await showWeeklyResult(context, player, points: points, before: before, won: won);
    if (mounted) await _pickPendingCards();
    _FeatureButton.last = '';
  }

  /// Le choix du monde, puis, la première fois qu'on arrive dans un monde, sa découverte.
  Future<void> _worlds() async {
    final from = player.world;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    await showWorldsSheet(context, player);
    final to = player.world;
    if (!mounted || to == from) return;
    final seen = prefs.getStringList('mondes_vus') ?? [];
    await prefs.setStringList('mondes_vus', {...seen, '$from', '$to'}.toList());
    if (!mounted || seen.contains('$to')) return;
    final hour = DateTime.now().hour + DateTime.now().minute / 60;
    await showWorldShow(context,
        from: from,
        to: to,
        name: to == Player.pitWorld ? tr('La fosse infinie', 'The Endless Pit') : Player.worldNames[to],
        sea: (world, t, surge) => _SeaPainter(t, hour: hour, fleet: player.fleet.length, world: world, surge: surge));
  }

  /// Affiche l'animation de découverte dès qu'un nouveau monde vient d'être débloqué.
  Future<void> _checkNewWorldUnlock() async {
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getStringList('mondes_debloques_vus') ?? [];
    for (var w = 1; w < Player.worldNames.length; w++) {
      if (player.worldUnlocked(w) && !seen.contains('$w')) {
        final next = {...seen, '$w'}.toList();
        await prefs.setStringList('mondes_debloques_vus', next);
        if (!mounted) return;
        final hour = DateTime.now().hour + DateTime.now().minute / 60;
        await showWorldShow(context,
            from: player.world,
            to: w,
            name: Player.worldNames[w],
            sea: (world, t, surge) => _SeaPainter(t, hour: hour, fleet: player.fleet.length, world: world, surge: surge));
        return;
      }
    }
  }

  /// « Pêcher » touché sur l'accueil. En coop, on demande d'abord, car ce bouton se touche par réflexe.
  /// Chef d'un groupe prêt à partir : oui lance la pêche du groupe. Équipier : oui part pêcher seul.
  Future<void> _tapFish() async {
    if (HelpLobby.instance.isHelper) {
      final host = HelpLobby.instance.joinedBy ?? '';
      final quit = await askSure(
        context,
        tr('Demande d\'aide en cours', 'Help request active'),
        tr('Quitte d\'abord le lobby d\'aide de $host pour pouvoir pêcher.', 'Leave $host\'s help lobby first before fishing.'),
        tr('Quitter l\'aide', 'Leave help'),
      );
      if (quit && mounted) await HelpLobby.instance.leave();
      return;
    }
    if (CoopLobby.instance.wouldLeaveGroup) {
      final solo = await askSure(context, tr('Tu es en coop', 'You\'re in co-op'),
          tr('Tu pars pour une pêche solo. Tu ne pourras rejoindre la coop qu\'à la fin de ta pêche.', 'You\'re going fishing on your own. You can only rejoin co-op once your dive is over.'),
          tr('Pêcher seul', 'Fish alone'));
      if (solo && mounted) await _dive();
      return;
    }
    if (!CoopLobby.instance.wouldLeadDive) return _dive();
    final yes = await askSure(context, tr('Tu es en coop', 'You\'re in co-op'),
        tr('Attention, tu vas pêcher à plusieurs, avec ton groupe.', 'Careful, you\'re about to fish together with your group.'), tr('Oui, on pêche', 'Yes, let\'s fish'));
    if (!yes || !mounted) return;
    // Le groupe a pu partir pendant la question : la pêche se fait alors seul.
    if (!CoopLobby.instance.wouldLeadDive) return _dive();
    CoopLobby.instance.comeBack(launch: true);
  }

  /// Ce que les équipiers voient que je fais après la pêche : « report », « card » ou « shop ».
  void _showing(String what) {
    _FeatureButton.last = what;
    Crew.instance.doing(MateDoing.menu, what: what);
    CoopLobby.instance.room?.busyWith(what);
  }

  /// Le groupe de coop attend la fin de la pêche (et de son bilan) pour ouvrir son écran.
  Future<void> _dive({({Species boss, List<String> allies})? rescue}) async {
    CoopLobby.instance.hold(true);
    try {
      await _goDive(rescue: rescue);
    } finally {
      CoopLobby.instance.room?.busyWith('');
      CoopLobby.instance.hold(false);
    }
  }

  /// Armé au retour d'une plongée sans aucun autre tuto : le doigt montre alors le bestiaire, puis la carte des boss.
  bool _bossTour = false;

  /// Reprend la pêche coupée par un rechargement de la page. Sans choix : abandonner ou rater ne doit pas pouvoir
  /// se rattraper en rechargeant.
  Future<void> _resumeDive() async {
    final slip = DiveSlip.read();
    if (slip == null) return;
    if (slip['etat'] == null || slip['monde'] != player.world || player.inPit) return DiveSlip.clear();
    try {
      await _goDive(resumed: slip);
    } catch (e, stack) {
      // Bulletin illisible (version d'avant) : tant pis.
      DiveSlip.clear();
      CrashReport.error(e, stack, 'reprise de peche');
    }
  }

  /// [rescue] : appel à l'aide, droit sur le boss avec ces alliés (lib/ui/help_screen.dart).
  /// [resumed] : le bulletin d'une pêche interrompue (lib/state/dive_slip.dart).
  Future<void> _goDive({({Species boss, List<String> allies})? rescue, Map<String, dynamic>? resumed}) async {
    if (_diving) return;
    if (rescue == null && resumed == null && player.inPit) {
      _diving = true;
      try {
        await showAbyssPit(context, player);
      } finally {
        _diving = false;
      }
      return;
    }
    _diving = true;
    _bossTour = false;
    CoopLobby.instance.room?.busyWith('');
    Feel.ambience(Ambience.fond, world: player.world);
    // Une pêche reprise a déjà ses appâts et son boss errant : rien n'est retiré ni retiré au sort.
    final baits = resumed != null
        ? [for (final n in resumed['appats'] as List? ?? const []) ?Bait.values.asNameMap()[n]]
        : (rescue == null ? player.useBaits() : const <Bait>[]);
    final diveStats = rescue == null
        ? (resumed == null
            ? player.prepareDive(baits: baits, rng: _rng)
            : player.prepareDive(baits: baits).copyWith(
                startDepth: 0, wandererId: resumed['errant'] as String?, wandererDepth: (resumed['errant_m'] as num?)?.toDouble()))
        : player.prepareDive().copyWith(helpBoss: rescue.boss.id, startDepth: max(0, rescue.boss.minDepth - 30).toDouble());
    // Les alliés sont traités comme des équipiers du salon : la plongée les attend et les accepte.
    if (rescue != null) Crew.instance.salonMates = rescue.allies;
    // Le grondement du fond, une seule fois, et jamais à plusieurs. Il compte comme vu une fois fini ou passé.
    final rumble = rescue == null && resumed == null && player.needsRumble && Crew.instance.salonMates.isEmpty ? player.markRumble : null;
    Updates.diving = true;
    DiveOutcome? outcome;
    // La belle prise a grandi au milieu de l'écran en sortant de l'eau : son écran la reprend là.
    var landed = false;
    try {
      outcome = await Navigator.of(context).push<DiveOutcome>(
        PageRouteBuilder(
          pageBuilder: (_, _, _) => DiveScreen(
            player: player,
            stats: diveStats,
            rumble: rumble,
            slip: rescue != null
                ? null
                : {
                    'monde': player.world,
                    'appats': [for (final b in baits) b.name],
                    'errant': diveStats.wandererId,
                    'errant_m': diveStats.wandererDepth,
                  },
            resume: resumed?['etat'] as Map<String, dynamic>?,
            intro: resumed != null ? const [] : _SeaPainter.ambientAt(_clock.elapsedMilliseconds / 1000 * 2 * pi / 6, MediaQuery.sizeOf(context), world: player.world),
            tutorial: rescue == null && resumed == null && player.dives < 2,
            reelTutorial: rescue == null && player.bestiary.isEmpty,
            // Les mêmes prises que celles de la mise en scène (Catch.worthReveal), à ce qu'on en sait avant le bilan.
            grows: (f) {
              final big = !Feel.shortReport &&
                  (f.s.boss || f.s.rarity.index >= Rarity.epique.index || f.variant != Variant.normal || f.mutation != Mutation.aucune || !player.bestiary.containsKey(f.s.id));
              landed |= big;
              return big;
            },
          ),
          // Même ciel, même bateau au même endroit : on passe à la plongée sans changement de plan.
          transitionDuration: const Duration(milliseconds: 250),
          transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
        ),
      );
    } finally {
      _diving = false;
      if (rescue != null) Crew.instance.salonMates = const [];
      // De retour à la surface : la nouvelle version qui attendait peut s'afficher.
      Updates.diving = false;
    }
    // La pêche est finie dès maintenant pour le groupe, pas quand le bilan est refermé.
    CoopLobby.instance.room
      ?..surface()
      ..busyWith('report');
    final waiting = _updateWaiting;
    if (waiting != null) Future.delayed(const Duration(milliseconds: 1500), () => _showUpdate(waiting));
    Feel.ambience(Ambience.surface, world: player.world);
    if (!mounted) return;
    player.registerDive();
    if (outcome != null) _showing('report');
    if (outcome == null) {
      // Abandon : rien n'est ramené, mais les appâts reviennent.
      player.refundBaits(baits);
      player.logDive(DiveLog(time: DateTime.now(), depth: 0, gold: 0, fish: const [], note: tr('Plongée abandonnée', 'Dive abandoned')));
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
    player.town.refreshMerchant();
    // La bulle du boss multiplie toute la pêche (pas les coffres, les perles ni la nacre noire).
    final bubble = outcome.bubble;
    final prize = bubble < 0 ? 1.0 : bubbleTiers[bubble].real, prizeXp = bubble < 0 ? 1.0 : bubbleXp(bubble);
    if (bubble >= 0) player.noteBubble(bubble);
    // Salamandre + Quitte ou triple + Chaîne infernale : gains explosifs sur quitte ou double réussi.
    final tripleHit = outcome.doubled && fx.twinTripleChance > 0 && _rng.nextDouble() < fx.twinTripleChance;
    final twice = outcome.doubled ? fx.doubleWin * fx.twinChainMult * (tripleHit ? 1.5 : 1.0) : 1.0;
    // Dé du capitaine + Relique Jackpot : jackpot casino en fin de plongée !
    final casinoMult = (fx.casinoDieChance > 0 && _rng.nextDouble() < fx.casinoDieChance)
        ? const [2.0, 3.0, 5.0][_rng.nextInt(3)]
        : 1.0;
    final extra = [
      for (final h in outcome.catches)
        if (!h.species.boss && _rng.nextDouble() < fx.doubleCatch) h,
    ];
    final team = outcome.team;
    final wandererCaught = outcome.wandererCaught;
    final results = [
      for (final h in [...outcome.catches, ...extra])
        (() {
          final cnt = player.bestiary[h.species.id]?.count ?? 0;
          final isMaxMastery = masteryStars(h.species, cnt) >= masteryStepsOf(h.species).length;
          final starMasterMult = isMaxMastery ? 1 + fx.masteryMaxBonus : 1.0;
          final bossEcho = h.species.boss && fx.bossEchoChance > 0 && _rng.nextDouble() < fx.bossEchoChance ? 2.0 : 1.0;
          final dblMut = h.mutation != Mutation.aucune && fx.doubleMutChance > 0 && _rng.nextDouble() < fx.doubleMutChance ? 2.0 : 1.0;
          final skelBonus = h.species.id == skeletonId ? 1 + fx.skeletonLootBonus : 1.0;
          return player.registerCatch(
            Catch.roll(
              h.species,
              _rng,
              stats.sellMultiplier *
                  team *
                  player.masteryOf(h.species.id) *
                  h.mult *
                  player.ascensionGoldMult *
                  diveGold *
                  prize *
                  twice *
                  casinoMult *
                  starMasterMult *
                  bossEcho *
                  dblMut *
                  skelBonus *
                  (h.species.boss ? fx.bossLoot * (player.apexMode ? 2.5 : 1) : 1) *
                  (_rng.nextDouble() < fx.luckyChance ? 5 : 1) *
                  fx.valueFor(h.species, daily: player.dailyActive && h.species.id == daily.id),
              variant: h.variant,
              mutation: h.mutation,
              isDaily: player.dailyActive && h.species.id == daily.id,
              // Chaque ascension : +50 % d'or et d'XP, +25 % d'écailles. Boss Apex : +150 % XP.
              xpMult: prizeXp *
                  twice *
                  team *
                  fx.xpMult *
                  h.xpMult *
                  player.masteryXpOf(h.species.id) *
                  player.ascensionGoldMult *
                  soul *
                  starMasterMult *
                  bossEcho *
                  dblMut *
                  skelBonus *
                  (h.species.boss && player.apexMode ? 2.5 : 1),
              scaleMult: prize *
                  twice *
                  team *
                  fx.scaleMult *
                  player.ascensionScaleMult *
                  bossEcho *
                  skelBonus *
                  (h.species.world == 2 && (h.species.boss || h.variant != Variant.normal) ? 1 + fx.emberScales : 1) *
                  soul *
                  (h.species.boss ? fx.bossLoot * (wandererCaught ? wandererLoot : 1) : 1),
              extraScales: fx.flatScales * team,
            ),
            team,
          );
        })(),
    ];
    for (final c in results) {
      player.town.noteCatch(c.species.id);
    }
    player.addPearls([for (final _ in results) if (_rng.nextDouble() < fx.pearlChance) 1].length);
    final extraChests = [
      if (results.any((c) => c.species.boss) && fx.bossChestRainChance > 0 && _rng.nextDouble() < fx.bossChestRainChance)
        for (var i = 0; i < 2 + _rng.nextInt(3); i++) (ChestTier.coffre, outcome.maxDepth),
    ];
    final rewards = player.openChests([...outcome.chests.map((c) => (c.tier, c.depth)), ...extraChests], _rng, outcome.chestBonus, outcome.team);
    final newBosses = [
      for (final c in results)
        if (c.species.boss && c.species.id != skeletonId && player.beatBoss(c.species.id)) c.species.name,
    ];
    // Défi « Sans filet » : les coffres donnent aussi des perles.
    if (player.activeCurses.contains(Curse.sansFilet) && rewards.isNotEmpty) player.addPearls((2.5 * rewards.fold<int>(0, (a, r) => a + r.tier.weight)).ceil());
    final fight = outcome.boss;
    // Quitte ou double réussi ou non, les étoiles du premier combat restent acquises.
    final stars = [
      if (outcome.firstBoss case final first?) ...player.recordBossFight(first),
      if (fight != null) ...player.recordBossFight(fight),
    ];
    final wandererPearls = outcome.wandererCaught ? player.beatWanderer() : 0;
    // Le boss de mon appel est pris : plus besoin d'aide.
    if (Crew.instance.helps.any((h) => h.mine && results.any((c) => c.species.id == h.boss))) {
      unawaited(Crew.instance.help({'op': 'cancel'}).then((_) {}, onError: (Object _) {}));
    }
    // Boss raté avec un équipage : on peut l'appeler (une fois par heure, sinon on ne propose pas la pop-up).
    final helpPrefs = await SharedPreferences.getInstance();
    final savedAskMs = helpPrefs.getInt('dernier_appel_aide');
    if (savedAskMs != null && HelpLobby.lastAsked == null) {
      HelpLobby.lastAsked = DateTime.fromMillisecondsSinceEpoch(savedAskMs);
    }
    final lost = fight != null &&
        !fight.won &&
        !fight.apex &&
        Crew.instance.joined &&
        Crew.instance.salon == null &&
        results.every((c) => !c.species.boss) &&
        HelpLobby.canAsk;
    var wantHelp = false;
    final apexCount = player.apexMode ? results.where((c) => c.species.boss && c.species.id != skeletonId).length : 0;
    final records = player.recordDiveResults(
        catches: results, maxDepth: outcome.maxDepth, chests: outcome.chests.length, dodges: outcome.perfectDodges, bestCombo: outcome.bestCombo,
        perfect: outcome.perfect, together: outcome.together, schools: outcome.schools, team: outcome.team, prize: prize * twice, prizeXp: prizeXp * twice);
    Online.instance.flush();
    final giftedTo = outcome.chests.isEmpty ? null : Crew.instance.shareChest(fx.giftsPerDay, _rng);
    final note = [
        if (twice > 1) tr('Salamandre : quitte ou double réussi, pêche ×2', 'Salamander: double or nothing won, catch ×2'),
        if (extra.isNotEmpty) tr('Pieuvre : prise remontée en double', 'Octopus: double catch'),
        if (outcome.team > 1) tr('Plongée à ${outcome.team} : récompense ×${outcome.team}', 'Dive of ${outcome.team}: ×${outcome.team} reward'),
        if (newBosses.isNotEmpty) tr('Première victoire contre ${newBosses.join(', ')} : un tirage de carte offert', 'First win against ${newBosses.join(', ')}: a free card draw'),
        if (giftedTo != null) tr('Trésor partagé : un petit coffre offert à $giftedTo', 'Shared treasure: a small chest sent to $giftedTo'),
        if (wandererPearls > 0)
          tr('Boss errant vaincu : +${shortNumber(player.wandererGold)} or et +${shortNumber(wandererPearls)} perles',
              'Roaming boss beaten: +${shortNumber(player.wandererGold)} gold and +${shortNumber(wandererPearls)} pearls'),
        if (apexCount > 0) tr('Boss Apex vaincu${apexCount > 1 ? 's' : ''} ($apexCount) : bonus de perles', 'Apex boss${apexCount > 1 ? 'es' : ''} beaten ($apexCount): bonus pearls'),
        if (outcome.chestsLost > 0) outcome.chestsLost > 1 ? tr('${outcome.chestsLost} coffres perdus', '${outcome.chestsLost} chests lost') : tr('Coffre perdu', 'Chest lost'),
    ];
    player.logDive(DiveLog(
      time: DateTime.now(),
      depth: outcome.maxDepth,
      gold: results.fold<double>(wandererCaught ? player.wandererGold : 0, (a, c) => a + c.value),
      fish: [for (final c in results) c.species.name],
      note: note.join('\n'),
    ));
    // Bilan réduit (réglage) : tout sur un seul écran. Sinon le bilan complet, une étape après l'autre.
    var again = false;
    if (!Feel.shortReport) {
      // Mise en scène pour les belles prises seulement : le reste est dans le butin de plongée.
      for (final c in results.where((c) => c.worthReveal)) {
        if (!mounted) return;
        await showCatchReveal(context, c, landed: landed);
        landed = false;
      }
      if (mounted) await openDiveChests(context, rewards);
      if ((rewards.isNotEmpty || results.isNotEmpty) && mounted) {
        await showDiveLoot(context,
            depth: outcome.maxDepth,
            catches: results,
            chests: rewards,
            pearls: wandererPearls,
            bubble: bubble,
            mult: outcome.lootMult,
            wanderer: outcome.wandererCaught,
            wandererGold: wandererCaught ? player.wandererGold : 0);
      }
      if (stars.isNotEmpty && mounted) await showBossResult(context, player, fight!, won: stars);
      if (records.isNotEmpty && mounted) await showNewRecords(context, records);
      if (player.level > before && mounted) await showLevelUp(context, player, before, player.level);
      if (outcome.sharkAte && mounted) await _tooDeep(outcome.maxDepth);
      if (lost && mounted) {
        wantHelp = await askSure(context, tr('Il s\'est échappé…', 'It got away…'), tr('Ton équipage peut venir le combattre avec toi.', 'Your crew can come and fight it with you.'),
            tr('Appeler à l\'aide', 'Call for help'));
      }
    } else if (mounted) {
      final help = outcome.sharkAte ? DepthHelp.of(player, outcome.maxDepth) : null;
      var askedHelp = false;
      again = await showDiveReport(
          context,
          player,
          DiveReport(
            // À plusieurs : on relance depuis l'écran coop, quand le chef veut.
            together: Crew.instance.salon != null,
            again: rescue == null,
            askHelp: lost ? () => wantHelp = true : null,
            depth: outcome.maxDepth,
            catches: results,
            chests: rewards,
            mult: outcome.lootMult,
            wanderer: outcome.wandererCaught,
            wandererGold: wandererCaught ? player.wandererGold : 0,
            bubble: bubble,
            levelBefore: before,
            pearls: wandererPearls,
            fight: fight,
            stars: stars,
            records: records,
            hull: help?.line,
            onHull: () => askedHelp = true,
            notes: note,
            goal: _nextGoal(outcome.maxDepth),
          ));
      // Le capitaine vient après le bilan, pour qu'on puisse aller tout de suite au bon menu.
      if (help != null && mounted) {
        final first = player.firstDepthHelp(help.key);
        if ((first || askedHelp) && await _depthHelp(help)) again = false;
      }
    }
    // Une carte débloquée s'ouvre tout de suite : le choix est obligatoire.
    await _pickPendingCards();
    await _dailyGift();
    await _pickAscensionCard();
    if (results.any((c) => c.species.boss)) _bossWon = true;
    // Jamais deux tutos à la suite : ni après un tuto en mer, ni après le capitaine, ni avant une bulle « Nouveau ».
    final taught = outcome.tensionTaught ||
        outcome.bossTaught ||
        outcome.harpoonTaught ||
        outcome.brakeTaught ||
        outcome.starTaught ||
        outcome.predatorTaught ||
        outcome.bossTutosTaught.isNotEmpty ||
        outcome.sharkAte;
    // Plus rien à lire : les équipiers ne doivent plus voir « Bilan » ni « cartes ».
    _FeatureButton.last = '';
    if (mounted && ModalRoute.of(context)?.isCurrent == true) Crew.instance.doing(MateDoing.home);
    if (wantHelp && fight != null && mounted) {
      // Une fois l'écran d'attente ouvert, rien ne doit retenir la plongée suivante.
      unawaited(callForHelp(context, fight).then((_) {
        if (HelpLobby.lastAsked case final at?) {
          unawaited(helpPrefs.setInt('dernier_appel_aide', at.millisecondsSinceEpoch));
        }
      }));
      return;
    }
    if (!again && !taught && mounted) setState(() => _bossTour = player.bossMapTourDue && !Feature.values.any(player.isNew));
    if (again && mounted) {
      await _goDive();
    } else if (mounted) {
      await _askRating();
    }
  }

  /// Le prochain but montré au bilan : le boss qui attend un peu plus bas, sinon le but de l'accueil.
  String? _nextGoal(double depth) {
    final hull = player.levelOf(Upgrade.coque) > 0 || player.world == 1;
    for (final b in bossLadderOf(player.world)) {
      final d = b.minDepth.round();
      if (player.huntedBeaten.contains(b.id) || d <= depth.round()) continue;
      if ((d >= trenchDepth && !hull) || (d >= abyssDepth && !player.abyssUnlocked)) break;
      // Après le grondement, le crabe reste un mystère jusqu'à la victoire.
      final hidden = _crabHunt && b.id == Species.firstCrabId;
      final apex = player.apexMode ? ' Apex' : '';
      return tr('Encore ${d - depth.round()} m pour trouver ${hidden ? 'ce qui se cache en bas' : '${b.name}$apex'}', '${d - depth.round()} m more to find ${hidden ? 'what hides below' : '${b.name}$apex'}');
    }
    return _goal();
  }

  /// Un boss vient d'être battu : le capitaine peut demander une note au retour sur l'accueil.
  bool _bossWon = false;

  Future<void> _askRating() async {
    final won = _bossWon;
    _bossWon = false;
    if (!won || player.ascensions < 1 || !await Rating.due()) return;
    if (!mounted || _diving || ModalRoute.of(context)?.isCurrent != true) return;
    await Rating.asked();
    if (mounted && await showCaptainRating(context)) await Rating.given();
  }

  /// Rappel « relie ta partie à Google », caché quelques jours après « Plus tard ».
  static const _googleSnooze = 'rappel_google';
  bool _googleSnoozed = true;

  Future<void> _readGoogleSnooze() async {
    final until = (await SharedPreferences.getInstance()).getInt(_googleSnooze) ?? 0;
    if (mounted) setState(() => _googleSnoozed = DateTime.now().millisecondsSinceEpoch < until);
  }

  Future<void> _googleReminder() async {
    Feel.play(Sfx.clic);
    final code = Online.instance.signedIn;
    final link = await showPanel<bool>(
      context,
      (d) => [
        Text(tr('Protège ta partie', 'Protect your game'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        Text(
            code
                ? tr('Pour l\'instant, tu ne la retrouves qu\'avec ton code secret. Relie-la à Google pour ne plus dépendre de ce code.', 'For now you can only get it back with your secret code. Link it to Google so you no longer depend on that code.')
                : kIsWeb
                    ? tr('Elle n\'est que sur cet appareil. Si tu effaces les données du navigateur ou changes d\'appareil, tu la perds.', 'It is only on this device. If you clear the browser data or change devices, you lose it.')
                    : tr('Elle n\'est que sur ce téléphone. Si tu désinstalles le jeu ou changes de téléphone, tu la perds.', 'It is only on this phone. If you uninstall the game or change phones, you lose it.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Sea.inkSoft, fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        GoogleButton(label: tr('Relier à Google', 'Link to Google'), onTap: () => Navigator.pop(d, true)),
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Plus tard', 'Later'), style: const TextStyle(color: Sea.inkSoft))),
      ],
    );
    if (link == true) {
      if (mounted) await continueWithGoogle(context);
    } else if (link == false) {
      final until = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch;
      await (await SharedPreferences.getInstance()).setInt(_googleSnooze, until);
      if (mounted) setState(() => _googleSnoozed = true);
    }
  }

  /// Écran d'ascension, puis la carte améliorée offerte.
  Future<void> _ascension() async {
    player.markAscensionSeen();
    final done = await showAscensionSheet(context, player);
    // Le bathyscaphe construit depuis l'écran lève le blocage sous ses yeux : c'est vu.
    if (!done) player.markAscensionSeen();
    if (done && mounted) {
      await showAscensionFx(context, player.ascensions, player.ascensionGoldMult, player.ascensionScaleMult, oaths: player.lastOathResults, bonusAt: player.oathBonusAt);
      // La voie se choisit une fois monté.
      if (mounted && player.voie == null) await chooseCyclePath(context, player, must: true);
    }
    await _pickAscensionCard();
    // Le tirage de palier (classique, rare, épique ou légendaire selon le niveau atteint).
    if (done && mounted) await _pickPendingCards();
    if (done && mounted) await _checkNewWorldUnlock();
  }

  Future<void> _pickAscensionCard() async {
    if (!player.ascensionPickPending || !mounted) return;
    final choices = player.ascensionChoices(_rng);
    if (choices.isEmpty) {
      player.pickAscensionCard(null);
      noCardNote(context, tr('Toutes tes cartes sont au maximum : +100 perles à la place.', 'All your cards are at max level: +100 pearls instead.'));
      return;
    }
    _showing('card');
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
    if (player.pendingCardPicks > 0) _showing('card');
    await drawPendingCards(context, player, _rng);
  }

  /// Cartes qui attendent que le joueur les demande : tirages plus tard, ou mises de côté par « Tout ouvrir ».
  int get _keptCards => player.keptCardPicks + player.dupesAside;

  Future<void> _openKeptCard() async {
    if (player.keptCardPicks > 0) {
      player.takeAsideCard();
      await drawPendingCards(context, player, _rng, one: true);
    } else {
      var all = false;
      final c = await pickDuplicate(context, player, _rng, onOpenAll: () => all = true);
      if (!all) {
        player.takeAsideDuplicate(c?.id);
      } else if (mounted) {
        await openAllCards(context, player, _rng);
      }
    }
  }

  /// Tap sur un bouton : on note que l'élément a été vu, puis on ouvre l'écran.
  /// Repères des éléments que montrent les tutoriels au doigt.
  final _coachKeys = {for (final f in Feature.values) f: GlobalKey()};

  void _open(Feature f, VoidCallback open) {
    Feel.play(Sfx.clic);
    player.markSeen(f);
    open();
  }

  /// Résumé de la préparation (départ, défis, appâts), ou null tant qu'il n'y a rien à préparer.
  String? _prepSummary() {
    final p = player;
    final depths = p.availableStartDepths.length > 1;
    final baits = [?p.bait, ?p.bait2];
    if (!depths && p.ascensions < 6 && baits.isEmpty && p.oaths.isEmpty && p.powersBlockedBy == null) return null;
    final n = p.activeCurses.length;
    final parts = [
      if (p.powersBlockedBy != null && p.divePowers.isNotEmpty) tr('Sans pouvoirs', 'No powers'),
      if (depths) tr('Départ ${p.startDepth.round()} m', 'Start ${p.startDepth.round()} m'),
      if (n > 0) tr('$n défi${n > 1 ? 's' : ''}', '$n challenge${n > 1 ? 's' : ''}'),
      if (p.apexMode) 'Apex',
      for (final b in baits) b.shortLabel,
    ];
    return parts.isEmpty ? tr('Préparer', 'Prepare') : parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: player,
        builder: (context, _) {
          boatSkinName = player.boatSkin.name;
          charSkinName = player.charSkin.name;
          rodSkinName = player.rodSkin.name;
          hookSkinName = player.hookSkin.name;
          trailSkinName = player.trailSkin.name;
          // Monde changé (ascension, carte des mondes, partie importée) : ses poissons passent en pleine définition.
          if (!_diving) unawaited(Sprites.focus(player.world));
          final (cur, need) = player.levelProgress;
          final started = player.dives > 0;
          final newFeature = Feature.values.where(player.isNew).firstOrNull;
          // Ascension : déverrouillée au niveau 25, puis pour toujours après la première.
          final ascOpen = player.unlocked(Feature.ascension) || player.ascensions > 0;
          return Stack(
            children: [
              Positioned.fill(
                // Derrière un menu, la mer devient une image fixe : rien à redessiner pendant qu'on fait défiler.
                // À part : la mer bouge à chaque image, sans faire redessiner les boutons posés dessus.
                child: RepaintBoundary(child: SnapshotWidget(
                  controller: _seaShot,
                  autoresize: true,
                  child: AnimatedBuilder(
                  animation: _waves,
                  // Horloge continue : avec la valeur de l'animation (qui reboucle), les poissons sautaient.
                  builder: (_, _) {
                    var ms = _clock.elapsedMicroseconds / 1000;
                    if (Feel.targetFps < 60) ms -= ms % (1000 / 30);
                    return CustomPaint(
                        painter: _SeaPainter(ms / 1000 * 2 * pi / 6,
                            hour: DateTime.now().hour + DateTime.now().minute / 60,
                            fleet: player.fleet.length,
                            record: player.worldBest,
                            world: player.world));
                  },
                ))),
              ),
                // La pêche ne se lance qu'en touchant la mer sous le bateau : au niveau du pont et au-dessus,
                // on touche les équipiers sans partir à la pêche par erreur.
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (_, box) => Padding(
                      // Ligne d'eau à 36 % de la hauteur, puis la coque et les noms qui s'y posent.
                      padding: EdgeInsets.fromLTRB(64, box.maxHeight * 0.36 + 56, 64, 210),
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _tapFish,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(child: CrewDeck(player: player)),
                SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: _Roomy(
                  child: Column(
                    children: [
                      if (started)
                        Row(
                          children: [
                            // Les trois monnaies, toujours affichées, à leur taille normale
                            // (les grands nombres s'abrègent : 12,4k).
                            Expanded(child: HomeWallet(onTap: (icon) => showResourceSheet(context, player, icon))),
                            GestureDetector(
                              onTap: () => showRecordsSheet(context, player),
                              child: const Padding(padding: EdgeInsets.only(left: 6), child: GameIcon('trophy', size: 36)),
                            ),
                            SettingsButton(onTap: _settings),
                          ],
                        ),
                      if (player.loadProblem ?? (player.saveFailing ? tr('Le téléphone refuse d\'enregistrer ta partie. Libère un peu de place.', 'Your phone won\'t save your game. Free up some space.') : null) case final msg?)
                        _SaveWarning(text: msg, onClose: player.loadProblem == null ? null : () => setState(() => player.loadProblem = null)),
                      if (_siteUpdateReady)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Material(
                            color: Sea.teal,
                            borderRadius: BorderRadius.circular(18),
                            elevation: 2,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: _applySiteUpdate,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                                  const SizedBox(width: 6),
                                  Text(
                                    tr('Nouvelle version prête · Recharger', 'New version ready · Reload'),
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                                  ),
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => setState(() => _siteUpdateReady = false),
                                    child: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ),
                      if (started || player.wanted != null || player.ascensions >= 3) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // En haut à gauche : coffre de la route, Objectif, carte à tirer, puis le poisson recherché dessous.
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (started)
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  // La route des récompenses, juste au-dessus du poisson recherché.
                                  _SmallRound(
                                    icon: Icons.redeem_rounded,
                                    leading: const GameIcon('chest', size: 36),
                                    badge: player.roadHasReward,
                                    tooltip: tr('Route des récompenses', 'Reward road'),
                                    onTap: () async {
                                      Feel.play(Sfx.clic);
                                      await showRoad(context, player);
                                      await _pickPendingCards();
                                    },
                                  ),
                                  const SizedBox(width: 8),
                                  _SmallRound(
                                    icon: Icons.track_changes_rounded,
                                    leading: const GameIcon('target', size: 32),
                                    tooltip: tr('Ma journée', 'My day'),
                                    onTap: _myDay,
                                  ),
                                  const SizedBox(width: 8),
                                  if (_keptCards > 0) ...[
                                    _SmallRound(
                                      icon: Icons.style_rounded,
                                      count: _keptCards,
                                      tooltip: tr('Tirer une carte', 'Draw a card'),
                                      onTap: () => _open(Feature.cartes, _openKeptCard),
                                    ),
                                  ],
                                ]),
                              if (started && player.wanted != null) const SizedBox(height: 12),
                              // Poisson recherché : médaillon encadré d'or, bulle ×1,5.
                              if (player.wanted != null)
                                _Medallion(
                                  ring: Sea.rare,
                                  badge: '×1,5',
                                  badgeColor: Sea.rare,
                                  bottom: tr('Recherché', 'Wanted'),
                                  onTap: () => showSpeciesSheet(context, player, speciesById(player.wanted!)),
                                  child: FishIcon(species: speciesById(player.wanted!), size: 40),
                                ),
                            ]),
                            const Spacer(),
                            // En haut à droite : les skins et l'équipage.
                            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                if (player.level >= 7 || player.ascensions > 0 || player.newSkins.isNotEmpty)
                                  _FeatureButton(
                                    icon: 'skins',
                                    label: 'Skins',
                                    badge: player.newSkins.isNotEmpty,
                                    pulse: _waves,
                                    onTap: () => showSkinsSheet(context, player),
                                  ),
                                if ((player.level >= 12 || player.ascensions > 0 || Crew.instance.joined) && Online.enabled) ...[
                                  const SizedBox(height: 10),
                                  ListenableBuilder(
                                    listenable: Crew.instance,
                                    builder: (context, _) {
                                      final crew = Crew.instance;
                                      return _FeatureButton(
                                        icon: 'crew',
                                        label: tr('Équipage', 'Crew'),
                                        // Une invitation, un coffre ou un butin à ouvrir.
                                        badge: crew.invites.isNotEmpty || player.crew.chestReady || crew.giantDue != null,
                                        pulse: _waves,
                                        onTap: () => showCrew(context, player),
                                      );
                                    },
                                  ),
                                ],
                                // La discussion, à sa place fixe sous le bouton Équipage.
                                ListenableBuilder(
                                  listenable: Crew.instance,
                                  builder: (_, _) => !Crew.instance.joined
                                      ? const SizedBox.shrink()
                                      : const Padding(
                                          padding: EdgeInsets.only(top: 8, right: (_FeatureButton.size - ChatBubble.size) / 2),
                                          child: ChatBubble(),
                                        ),
                                ),
                            ]),
                          ],
                        ),
                      ],
                      // Le premier grand but, sous les yeux jusqu'à la victoire. Un toucher mène aux améliorations.
                      if (_crabHunt) ...[
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: !player.unlocked(Feature.canne)
                              ? null
                              : () => _open(Feature.canne, () async {
                                    await showUpgradesSheet(context, player);
                                    player.markUpgradesSeen();
                                  }),
                          child: _GoalPill(text: _goal()!),
                        ),
                      ],
                      const Spacer(),
                      const SizedBox(height: 14),
                      if (player.freshCardPicks > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _RoundAction(
                            key: player.isNew(Feature.cartes) ? _coachKeys[Feature.cartes] : null,
                            label: player.nextPickIsStarter ? tr('Carte offerte !', 'Free card!') : tr('Choisir une carte (${player.freshCardPicks})', 'Choose a card (${player.freshCardPicks})'),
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
                                if (player.ascensions > 0) ...[
                                  _FeatureButton(
                                    icon: 'globe',
                                    label: tr('Mondes', 'Worlds'),
                                    pulse: _waves,
                                    onTap: _worlds,
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.defis)) ...[
                                  _FeatureButton(
                                    key: _coachKeys[Feature.defis],
                                    icon: 'quest',
                                    label: tr('Quêtes', 'Quests'),
                                    highlight: player.isNew(Feature.defis),
                                    badge: player.claimableChallenges > 0 || player.claimableAchievements > 0 || player.carnetReady,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.defis, () => showChallengesSheet(context, player, onWeekly: _weeklyDive)),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.boutique)) ...[
                                  _FeatureButton(
                                    key: _coachKeys[Feature.boutique],
                                    icon: 'shop',
                                    label: tr('Échoppe', 'Shop'),
                                    highlight: player.isNew(Feature.boutique),
                                    pulse: _waves,
                                    onTap: () => _open(Feature.boutique, () async {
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
                                    label: tr('Améliorer', 'Upgrades'),
                                    highlight: player.isNew(Feature.canne),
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
                              // Partie pas reliée à Google : un rappel discret. Au milieu, il ne pousse pas les boutons.
                              ListenableBuilder(
                                listenable: Online.instance,
                                builder: (_, _) => !Online.enabled || Online.instance.google || _googleSnoozed || player.dives < 3
                                    ? const SizedBox.shrink()
                                    : _GoogleReminder(onTap: _googleReminder),
                              ),
                              if (_prepSummary() case final prep?)
                                GestureDetector(
                                  onTap: () => showPrepareSheet(context, player, onShop: () => showShopSheet(context, player)),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    constraints: const BoxConstraints(maxWidth: 172, minHeight: 34),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                    decoration: BoxDecoration(
                                      color: Sea.cream,
                                      borderRadius: BorderRadius.circular(17),
                                      border: Border.all(color: player.activeCurses.isNotEmpty || player.apexMode ? Sea.coral : Sea.border, width: 2.5),
                                      boxShadow: const [BoxShadow(color: Color(0x33003250), blurRadius: 6, offset: Offset(0, 2))],
                                    ),
                                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                                      const Icon(Icons.tune_rounded, color: Sea.title, size: 18),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(prep,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(color: Sea.ink, fontSize: 13, fontWeight: FontWeight.w900, height: 1.1)),
                                      ),
                                    ]),
                                  ),
                                ),
                              _CastButton(
                                  onTap: _tapFish,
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
                                    // Une récolte, un coffre, une commande prête ou des étoiles à placer.
                                    badge: player.town.anyReady || player.anyExcursionBack || (player.ascensions >= 3 && player.ascStarsFree > 0),
                                    pulse: _waves,
                                    onTap: () => _open(Feature.port, () async {
                                      await showTown(context, player);
                                      await _pickPendingCards();
                                    }),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (player.unlocked(Feature.bestiaire))
                                  _FeatureButton(
                                    key: _coachKeys[Feature.bestiaire],
                                    icon: 'book',
                                    label: tr('Bestiaire', 'Bestiary'),
                                    highlight: player.isNew(Feature.bestiaire),
                                    badge: player.unclaimedSpecies > 0 || player.claimableCollections > 0,
                                    pulse: _waves,
                                    onTap: () {
                                      // Lu avant que _open note le bestiaire comme vu.
                                      final tour = (_bossTour || player.isNew(Feature.bestiaire)) && player.bossMapTourDue;
                                      _bossTour = false;
                                      _open(Feature.bestiaire, () async {
                                        await showBestiarySheet(context, player, bossTour: tour);
                                        await _pickPendingCards();
                                      });
                                    },
                                  ),
                                // Visible (verrouillée) dès le bestiaire, pour donner envie d'atteindre le niveau 25.
                                if (player.unlocked(Feature.bestiaire)) ...[
                                  const SizedBox(height: 10),
                                  _FeatureButton(
                                    key: _coachKeys[Feature.ascension],
                                    icon: 'ascension',
                                    label: ascOpen ? 'Ascension' : tr('Niv. ${player.currentAscensionLevel}', 'Lv. ${player.currentAscensionLevel}'),
                                    locked: !ascOpen,
                                    highlight: player.isNew(Feature.ascension),
                                    badge: player.ascensionDot,
                                    pulse: _waves,
                                    // Verrouillé : on voit les explications, le bouton reste fermé jusqu'au niveau 25.
                                    onTap: () {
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
                                    label: tr('Cartes', 'Cards'),
                                    highlight: player.isNew(Feature.cartes) && player.pendingCardPicks == 0,
                                    pulse: _waves,
                                    onTap: () => _open(Feature.cartes, () async {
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
              ),
                Seagull(
                  // Clé : l'attente ne repart pas de zéro quand l'écran change autour d'elle.
                  key: const ValueKey('mouette'),
                  enabled: player.dives >= 3,
                  rate: player.stats.cards.seagullRate,
                  onCaught: () async {
                    Feel.medium();
                    final rewards = player.gullReward();
                    await showDiveLoot(context, depth: 0, catches: const [], chests: rewards, mult: 1, title: tr('Cadeau de la mouette', 'Seagull\'s gift'));
                  },
                ),
              if (newFeature != null && !_gift) _coach(newFeature),
              if (_bossTour && newFeature == null && !_gift && player.bossMapTourDue)
                Positioned.fill(
                  child: CoachMark(
                    key: const ValueKey('tutoBoss'),
                    target: _coachKeys[Feature.bestiaire]!,
                    title: tr('Le crabe géant est battu !', 'The giant crab is beaten!'),
                    text: tr('Ouvre le bestiaire pour voir ce qui t\'attend plus bas.', 'Open the bestiary to see what awaits you below.'),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Tutoriel au doigt pour l'élément qui vient d'apparaître.
  Widget _coach(Feature f) {
    return Positioned.fill(
      child: CoachMark(
        key: ValueKey(f),
        target: _coachKeys[f]!,
        title: tr('Nouveau : ${f.title}', 'New: ${f.title}'),
        // Crabe battu avant le déblocage du bestiaire : un seul tuto, qui continue jusqu'à la carte des boss.
        text: f == Feature.bestiaire && player.bossMapTourDue
            ? tr('Tes prises y sont notées. Et ton crabe géant battu ? Viens voir qui t\'attend plus bas.',
                'Your catches are recorded there. And your beaten giant crab? Come see who awaits you below.')
            : f.tip,
      ),
    );
  }

  /// Le monstre a gobé l'hameçon, en bilan complet : le capitaine la première fois, ensuite une simple ligne.
  Future<void> _tooDeep(double depth) async {
    final help = DepthHelp.of(player, depth);
    if (!player.firstDepthHelp(help.key)) {
      final open = await showDialog<bool>(
        context: context,
        builder: (d) => Dialog(
          backgroundColor: Colors.transparent,
          child: DepthLine(text: help.line, onTap: () => Navigator.pop(d, true)),
        ),
      );
      if (open != true || !mounted) return;
    }
    await _depthHelp(help);
  }

  /// Les étapes, puis le menu demandé. Vrai si le joueur y est allé.
  Future<bool> _depthHelp(DepthHelp help) async {
    final step = await showDepthHelp(context, help);
    if (step == null || !mounted) return false;
    switch (step.action) {
      case DepthAction.ascension:
        await _ascension();
      case DepthAction.upgrades:
        _showing('shop');
        await showUpgradesSheet(context, player);
        player.markUpgradesSeen();
      case DepthAction.bathyscaphe:
        await showBathyscapheSheet(context, player);
    }
    return true;
  }

  /// Le grondement a été entendu et le crabe géant attend toujours : l'objectif reste sur l'accueil.
  bool get _crabHunt => player.crabHunted && player.world == 0;

  /// « Ma journée » : le prochain objectif et ce qu'il reste à faire, puis on y va.
  Future<void> _myDay() async {
    final goal = _goal();
    if (goal != null) player.markGoalSeen(goal);
    // Bloqué à 1200 ou 2000 m : la ligne rouge rouvre les étapes du capitaine, sans replonger.
    final help = DepthHelp.blocked(player);
    var askedHelp = false;
    final task = await showMyDay(context, player,
        goal: help != null
            ? Builder(
                builder: (c) => DepthLine(
                    text: help.line,
                    onTap: () {
                      askedHelp = true;
                      Navigator.pop(c);
                    }))
            : goal == null
                ? null
                : _GoalPill(text: goal));
    if (askedHelp && mounted) {
      await _depthHelp(help!);
      return;
    }
    if (task == null || !mounted) return;
    switch (task) {
      case DayTask.carte:
        await showBossBook(context, player);
      case DayTask.route:
        await showRoad(context, player);
        await _pickPendingCards();
      case DayTask.quetes:
        await showChallengesSheet(context, player, onWeekly: _weeklyDive);
      case DayTask.boutique:
        await showShopSheet(context, player);
        await _pickPendingCards();
      case DayTask.port:
        await showTown(context, player);
        await _pickPendingCards();
      case DayTask.equipage:
        await showCrew(context, player);
    }
  }

  /// Le prochain objectif du joueur (« Ma journée » et bilan de plongée).
  String? _goal() {
    if (_crabHunt) {
      final what = tr('Trouve ce qui se cache à ${Species.firstCrabDepth.round()} m', 'Find what hides at ${Species.firstCrabDepth.round()} m');
      return player.unlocked(Feature.canne) ? tr('$what. Améliore ta canne pour y arriver !', '$what. Upgrade your rod to get there!') : what;
    }
    final record = player.worldBest;
    final hull = player.levelOf(Upgrade.coque) > 0 || player.world == 1;
    for (final b in bossLadderOf(player.world)) {
      if (player.huntedBeaten.contains(b.id)) continue;
      final d = b.minDepth.round();
      // Sous 2000 m sans le bathyscaphe, le boss est hors d'atteinte : on passe à la suite.
      if (d >= abyssDepth && !player.abyssUnlocked) break;
      if (d >= trenchDepth && !hull) {
        if (player.ascensions > 0) return tr('Achète la coque renforcée pour la fosse', 'Buy the reinforced hull for the trench');
        break;
      }
      final apex = player.apexMode ? ' Apex' : '';
      return record + 5 >= d ? tr('Bats le boss$apex : ${b.name} ($d m)', 'Beat the$apex boss: ${b.name} ($d m)') : tr('Descends à $d m pour trouver ${b.name}', 'Dive to $d m to find ${b.name}');
    }
    for (var w = 1; w < Player.playableWorlds; w++) {
      if (player.worldUnlocked(w) && player.bestDepthOf(w) == 0) return tr('Plonge dans ce nouveau monde : ${Player.worldNames[w]}', 'Dive into this new world: ${Player.worldNames[w]}');
    }
    if (player.canAscend) return tr('Fais ton ascension', 'Do your ascension');
    if (player.ascensions >= 10 && player.canBuyBathyscaphe()) return tr('Améliore ton bathyscaphe (Port)', 'Upgrade your bathyscaphe (Port)');
    if (player.level >= player.currentAscensionLevel && player.ascensionNeedsBathyscaphe) {
      return tr('Bathyscaphe niveau ${player.bathyscapheStageRequired} requis pour ton ascension (Port)', 'Bathyscaphe level ${player.bathyscapheStageRequired} needed to ascend (Port)');
    }
    if (player.abyssUnlocked && record < 4000) return tr('Descends à 4000 m dans les grands fonds', 'Dive to 4000 m in the deep');
    for (var w = 1; w < Player.playableWorlds; w++) {
      if (player.ascensions >= Player.worldAscensions[w] && player.level < Player.worldMinLevels[w] && Player.worldMinLevels[w] < player.currentAscensionLevel) {
        return tr('Atteins le niveau ${Player.worldMinLevels[w]} pour ouvrir ${Player.worldNames[w].replaceFirst('La ', 'la ').replaceFirst('Les ', 'les ')}', 'Reach level ${Player.worldMinLevels[w]} to open ${Player.worldNames[w].replaceFirst('The ', 'the ')}');
      }
    }
    if (player.ascensions >= 3) {
      final m = Monument.values.where((m) => player.monumentLevel(m) == 0).firstOrNull;
      if (m != null && player.gold >= player.monumentUpgradeCost(m)) return tr('Bâtis ton monument : ${m.label} (Port)', 'Build your monument: ${m.label} (Port)');
    }
    return tr('Atteins le niveau ${player.currentAscensionLevel} pour ton ascension', 'Reach level ${player.currentAscensionLevel} for your ascension');
  }

  Future<void> _settings() => showSettingsSheet(context, player: player);
}

/// Bandeau corail : la sauvegarde a un problème, le joueur doit le savoir tout de suite.
class _SaveWarning extends StatelessWidget {
  const _SaveWarning({required this.text, this.onClose});
  final String text;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: Sea.coral,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Row(children: [
          const Icon(Icons.warning_rounded, color: Colors.white, size: 24),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14))),
          if (onClose != null) IconButton(onPressed: onClose, icon: const CrossDot(onDark: true)) else const SizedBox(width: 8),
        ]),
      );
}

class _GoogleReminder extends StatelessWidget {
  const _GoogleReminder({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: const BoxConstraints(maxWidth: 172, minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(17), border: Border.all(color: Sea.coral, width: 2.5)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, color: Sea.coralShadow, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(tr('Partie à protéger', 'Protect your game'),
                  maxLines: 2, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontSize: 13, fontWeight: FontWeight.w900, height: 1.1)),
            ),
          ]),
        ),
      );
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
                child: Text(badge!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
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
                  child: Text(bottom!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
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
              child: Text(tr('Objectif', 'Goal'),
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
        // À part : son battement ne fait pas redessiner tout l'accueil à chaque image.
        RepaintBoundary(child: AnimatedBuilder(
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
              RopeButton.fish(label: tr('PÊCHER', 'FISH'), onTap: onTap, height: 74, fontSize: 26, width: 164, labelLift: level == null ? 0 : 16),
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
        )),
        if (firstTime) ...[
          const SizedBox(height: 6),
          // Sur une pastille : le fond marin est trop coloré pour lire un texte posé dessus.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xCC062B3D), borderRadius: BorderRadius.circular(14)),
            child: Text(tr('Touche sous le bateau pour pêcher', 'Tap below the boat to fish'),
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
          ),
        ],
      ],
    );
  }
}

/// Sur un écran très court, tout l'accueil rapetisse un peu : les boutons des bords ne se chevauchent jamais.
class _Roomy extends StatelessWidget {
  const _Roomy({required this.child});
  final Widget child;
  static const _height = 690.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => box.maxHeight >= _height
            ? child
            : FittedBox(child: SizedBox(width: box.maxWidth * _height / box.maxHeight, height: _height, child: child)),
      );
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

  /// Dernier bouton touché : le menu que les équipiers voient ouvert.
  static String last = '';

  /// Bouton carré arrondi crème (64 px), l'icône en haut et le nom dessous, comme sur la maquette.
  @override
  Widget build(BuildContext context) {
    return Squish(
      child: GestureDetector(
      onTap: () {
        last = icon;
        onTap();
      },
      child: AnimatedBuilder(
        // Seul un bouton nouveau bat : les autres ne se redessinent pas à chaque image.
        animation: highlight ? pulse : kAlwaysDismissedAnimation,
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
                      child: Text(label, style: const TextStyle(color: Sea.title, fontSize: 12, fontWeight: FontWeight.w800)),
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
    return RepaintBoundary(child: AnimatedBuilder(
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
    ));
  }
}

/// Décor de la surface (style réaliste) : ciel, montagnes, barque, et la mer vue en coupe
/// avec ses rayons de lumière, quelques poissons et le fond.
class _SeaPainter extends CustomPainter {
  _SeaPainter(this.t, {this.hour = 12, this.fleet = 0, this.record = 0, this.world = 0, this.surge = 0});

  /// Le bateau qui file vers un nouveau monde (0 à 1).
  final double surge;

  /// Monde choisi : la mer préhistorique a son ciel de volcans et ses propres poissons.
  final int world;

  /// Record de profondeur : la même planche qu'au départ de la plongée.
  final double record;

  final double t;

  /// Heure réelle : la lumière du ciel la suit (matin rosé, soir doré), sans faire la nuit.
  final double hour;

  /// Bateaux de la flotte : ils passent au loin, sur l'horizon.
  final int fleet;

  /// Sept petits poissons par monde.
  static final _ambient = [
    for (final ids in const [
      ['sardine', 'maquereau', 'poisson_clown', 'rouget', 'dorade', 'sardine', 'bar'],
      ['pikaia', 'trilobite', 'sacabambaspis', 'dipterus', 'pikaia', 'opabinia', 'sacabambaspis'],
      ['gobie_soufre', 'crevette_braise', 'blennie_cendre', 'perche_basalte', 'gobie_soufre', 'hippocampe_pyro', 'blennie_cendre'],
      ['vairon_etoile', 'anchois_aurore', 'papillon_lune', 'exocet_meteore', 'vairon_etoile', 'hippocampe_comete', 'anchois_aurore'],
    ])
      [for (final id in ids) allSpecies.firstWhere((s) => s.id == id)],
  ];

  /// Position des poissons de l'accueil à l'instant [t] : la plongée reprend exactement les mêmes.
  static List<IntroFish> ambientAt(double t, Size size, {int world = 0}) {
    final w = size.width, h = size.height;
    final horizon = h * 0.36;
    final list = _ambient[world.clamp(0, 3)];
    return [
      for (var i = 0; i < list.length; i++)
        () {
          final s = list[i];
          final dir = i.isEven ? 1.0 : -1.0;
          final speed = 0.03 + (i % 3) * 0.015;
          var p = (t / (2 * pi) * speed * 6 + i * 0.37) % 1.4 - 0.2;
          if (dir < 0) p = 1 - p;
          final y = horizon + (h - horizon) * (0.2 + (i * 0.113) % 0.55);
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
    // Quelques poissons qui passent, à des profondeurs différentes.
    for (final f in ambientAt(t, size, world: world)) {
      drawFish(canvas, f.s, Offset(f.x, f.y), length: f.len, dir: f.dir, wobble: t * 6 + f.y);
    }

    if (!old) drawSeabed(canvas, Rect.fromLTWH(0, h - 220, w, 220), t, world: world);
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
    final boatC = Offset(w / 2 - (Sprites.boat != null ? 50 : 0) + surge * 40, horizon + sin(t * 1.6) * 2 * (1 + surge * 3));
    final tip = drawBoat(canvas, boatC, tilt: sin(t) * 0.02 - surge * .07, time: t);
    final hookP = Offset(tip.dx + 6 + sin(t * 0.8) * 6, horizon + (h - horizon) * 0.42);
    canvas.drawLine(tip, hookP, Paint()..color = const Color(0xBBFFFFFF)..strokeWidth = 1.1);
    drawHook(canvas, hookP - hookEye);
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
    this.count = 0,
  });

  final IconData icon;
  final Widget? leading;
  final String tooltip;
  final VoidCallback onTap;
  final bool badge;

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
