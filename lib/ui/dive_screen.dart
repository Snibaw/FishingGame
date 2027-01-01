import 'dart:async';
import 'dart:convert';

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../state/crash_report.dart';
import '../state/crew.dart';
import '../state/dive_slip.dart';
import '../state/live.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../lang.dart';
import 'sheets.dart' show SettingsButton, showSettingsSheet;
import 'app_layer.dart';
import 'boss_book.dart' show BossStarsGuide;
import 'theme.dart';

/// Écran de plongée : affiche le jeu Flame et lui transmet le doigt.
/// Se ferme tout seul en renvoyant un [DiveOutcome].
class DiveScreen extends StatefulWidget {
  const DiveScreen({super.key, required this.player, required this.stats, this.tutorial = false, this.reelTutorial = false, this.intro = const [], this.seed, this.duel = false, this.boss, this.grows, this.rumble, this.slip, this.resume});

  /// Commencer par le grondement du fond (première plongée au niveau 2) ; appelé quand la scène est finie.
  final VoidCallback? rumble;

  /// Essai d'un boss : le combat commence tout de suite.
  final Species? boss;

  /// De quoi reprendre cette pêche si la page se recharge (site) ; null : elle ne se reprend pas.
  final Map<String, dynamic>? slip;

  /// La pêche interrompue à remettre en place.
  final Map<String, dynamic>? resume;

  /// La prise qui grandit jusqu'à son écran en arrivant à la surface.
  final bool Function(SwimmingFish)? grows;

  /// Même mer pour tout le monde (plongée de la semaine).
  final int? seed;

  /// L'Abordage : mer fixe, sans rencontres.
  final bool duel;

  final DiveStats stats;

  /// Pour les étoiles de boss déjà prises, montrées à la pause.
  final Player player;
  final List<IntroFish> intro;
  final bool tutorial;
  final bool reelTutorial;

  @override
  State<DiveScreen> createState() => _DiveScreenState();
}

class _DiveScreenState extends State<DiveScreen> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late DiveGame game = _makeGame();
  bool _askingRetry = false;

  DiveGame _makeGame({Map<String, Helper>? keepHelpers}) {
    final g = DiveGame(
      stats: widget.stats,
      tutorial: widget.tutorial,
      reelTutorial: widget.reelTutorial,
      intro: widget.intro,
      seed: widget.seed,
      fixedSea: widget.duel,
      // Pas de rencontres pendant les premières plongées ni à l'entraînement contre un boss.
      lively: !widget.tutorial && !widget.duel && widget.boss == null && widget.stats.helpBoss == null && widget.resume == null,
      onEnd: _onDiveEnd,
    )
      ..bossIntros = true
      ..rumble = widget.rumble
      ..grows = widget.grows;
    g.myName = Online.instance.playerName ?? '';
    if (keepHelpers != null && keepHelpers.isNotEmpty) {
      g.helpers.addAll(keepHelpers);
      g.team = [g.myName, ...g.helpers.keys];
    }
    return g;
  }

  /// Cette pêche, pour le bulletin : voir [DiveSlip].
  final String _owner = '${DateTime.now().microsecondsSinceEpoch}';
  String? _kept;
  final Stopwatch _sinceKept = Stopwatch()..start();

  /// Faux si le navigateur refuse d'écrire : rien n'est alors vérifié.
  bool _claimed = false;

  /// La pêche a été reprise dans un autre onglet : elle ne rapporte plus rien ici.
  bool get _takenOver => _claimed && !DiveSlip.owns(_owner);

  void _keep(DiveGame g) {
    // Quatre fois par seconde suffisent : photographier la pêche à chaque image alourdissait les combats.
    if (_kept != null && _sinceKept.elapsedMilliseconds < 250) return;
    _sinceKept.reset();
    final state = g.snapshot();
    final text = jsonEncode(state);
    if (text == _kept || _takenOver) return;
    _kept = text;
    DiveSlip.write(_owner, widget.slip!, state);
  }

  Future<void> _onDiveEnd(DiveOutcome outcome) async {
    if (widget.stats.helpBoss != null && outcome.boss != null && !outcome.boss!.won && !_askingRetry && mounted) {
      _askingRetry = true;
      _cast.tell({'a': 'retry', 's': 'ask'});
      final retry = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Material(
              color: Colors.transparent,
              child: Parchment(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('Boss raté !', 'Boss lost!'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20)),
                  const SizedBox(height: 8),
                  Text(
                    tr('Veux-tu relancer le combat avec l\'équipe ?', 'Retry the boss fight with the team?'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: RopeButton(
                        label: tr('Arrêter', 'Stop'),
                        height: 46,
                        fontSize: 16,
                        color: Sea.coral,
                        shadow: Sea.coralShadow,
                        onTap: () => Navigator.of(ctx).pop(false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RopeButton(
                        label: tr('Relancer', 'Retry'),
                        height: 46,
                        fontSize: 16,
                        color: Sea.teal,
                        shadow: Sea.tealShadow,
                        onTap: () => Navigator.of(ctx).pop(true),
                      ),
                    ),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      );
      _askingRetry = false;
      if (!mounted) return;
      if (retry == true) {
        final keep = Map<String, Helper>.from(game.helpers);
        _cast.tell({'a': 'retry', 's': 'yes'});
        setState(() {
          _over = false;
          game = _makeGame(keepHelpers: keep);
        });
        game.resendFight();
        return;
      }
      _cast.tell({'a': 'retry', 's': 'no'});
    }
    _payHelpers(outcome);
    if (!mounted) return;
    final lost = _takenOver;
    _surfaced();
    Navigator.of(context).pop(lost ? null : outcome);
  }

  /// La pêche est finie : plus rien à reprendre.
  void _dropSlip() {
    game.keeper = null;
    if (_claimed && DiveSlip.owns(_owner)) DiveSlip.clear();
    _claimed = false;
  }

  @override
  void initState() {
    super.initState();
    // Site seulement : sur Android la page ne se recharge pas, rien à photographier.
    if (keepsSlip && widget.slip != null) {
      DiveSlip.claim(_owner, resumed: widget.resume != null);
      _claimed = DiveSlip.owns(_owner);
      if (widget.resume case final state?) {
        WidgetsBinding.instance.addPostFrameCallback((_) => game.loaded.then((_) {
              if (!mounted) return;
              game.restore(state);
              game.keeper = _keep;
              _keep(game);
              // La page vient de revenir toute seule : la pêche attend que le joueur soit prêt.
              _pause();
            }));
      } else {
        game.keeper = _keep;
      }
    }
    game.myName = Online.instance.playerName ?? '';
    WidgetsBinding.instance.addObserver(this);
    CrashReport.event('debut de plongee');
    // Les équipiers voient où en est la plongée.
    _tell();
    _report = Timer.periodic(const Duration(seconds: 3), (_) {
      _tell();
      CrashReport.now(game.crashState);
    });
    Feel.echo = _echo;
    Lang.twins = _twins;
    HardwareKeyboard.instance.addHandler(_onKey);
    // Plongée de salon : elle attend que l'équipage soit entré, dix secondes au plus.
    if (_expected.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => game.loaded.then((_) {
            if (mounted && _waiting.value) game.pauseEngine();
          }));
      // À l'appel à l'aide, les alliés n'apprennent le départ qu'à leur prochain coup d'œil au serveur.
      _waitTimer = Timer(Duration(seconds: widget.stats.helpBoss == null ? 10 : 20), _go);
    }
    if (widget.boss case final b?) {
      // Le jeu connaît sa taille une fois affiché.
      WidgetsBinding.instance.addPostFrameCallback((_) => game.loaded.then((_) => game.startBossTrial(b)));
    }
  }

  late final List<String> _expected = widget.stats.weekly || widget.boss != null || widget.resume != null ? const [] : Crew.instance.salonMates;
  late final ValueNotifier<bool> _waiting = ValueNotifier(_expected.isNotEmpty);
  Timer? _waitTimer;

  /// L'équipage est là (ou on ne l'attend plus) : la plongée commence.
  void _go() {
    _waitTimer?.cancel();
    if (!mounted || !_waiting.value) return;
    _waiting.value = false;
    if (!_paused) game.resumeEngine();
  }

  late final Timer _report;
  late final LiveCast _cast =
      LiveCast(frame: () => game.liveDelta(), fresh: () => game.liveReset(), pace: liveFramePace, onCheer: _cheered, onTeam: _team, fast: () => game.helpers.isNotEmpty, more: () => game.takeFightLog());

  final DateTime _start = DateTime.now();

  /// Mes sons et vibrations, repris chez ceux qui regardent.
  final List<List<Object>> _echo = [];
  final Map<String, String> _twins = {};

  void _team(Map<String, dynamic> m) {
    if (!mounted) return;
    final from = m['from'];
    switch (m['a']) {
      // Seuls ceux de mon groupe de coop plongent avec moi. Aux autres (une version d'avant le demande encore
      // depuis « Regarder en direct »), c'est non sans me déranger.
      case 'ask' when from is String:
        _accept(from, !game.stats.weekly && Crew.instance.salonMates.contains(from));
      // Ceux que j'ai acceptés à la plongée d'avant.
      case 'crew' when !game.stats.weekly:
        for (final name in (m['names'] as List).cast<String>()) {
          game.helpers[name] = Helper();
        }
        game.team = [game.myName, ...game.helpers.keys];
        game.resendFight();
        if (_expected.every(game.helpers.containsKey)) _go();
      case 'h' when from is String:
        if (m case {'x': num x, 'y': num y, 'd': num d}) game.helperMoved(from, x.toDouble(), y.toDouble(), d == 1);
      case 'i' when from is String:
        if (m case {'n': num n, 'k': String k, 'x': num x, 'y': num y}) {
          game.helperTouch(from, n.toInt(), k, x.toDouble(), y.toDouble());
          if (k != 'm') _cast.flush();
        }
      case 'w' when from is String:
        if (m['id'] case final String id) game.helperPower(from, id);
      case 'left':
        // Après la prise, les invités repartent d'eux-mêmes : rien à annoncer.
        if (game.helpers.remove(from) != null && !_over) showAppNote(tr('$from a quitté la pêche', '$from left the fishing'), seconds: 4);
        game.marks = const [];
    }
  }

  void _accept(String name, bool yes) {
    if (yes) {
      game.helpers[name] = Helper();
      game.team = [game.myName, ...game.helpers.keys];
      game.resendFight();
      if (_expected.every(game.helpers.containsKey)) _go();
    }
    _cast.tell({'a': 'ok', 'to': name, 'yes': yes});
  }

  /// La plongée est finie.
  bool _over = false;

  /// La prise reste à moi ; mes invités apprennent ce qui a été fait pour être payés chez eux.
  void _payHelpers(DiveOutcome o) {
    _over = true;
    if (game.helpers.isEmpty) return;
    final b = o.boss;
    _cast.tell({
      'a': 'end',
      'd': o.maxDepth.round(),
      'n': o.team,
      'c': [for (final f in o.catches.take(20)) [f.species.id, f.variant.index, f.mutation.index]],
      if (o.wandererCaught) 'w': 1,
      if (o.bubble >= 0) 'z': o.bubble,
      't': DateTime.now().difference(_start).inSeconds,
      if (b != null) 'b': [b.id, b.won ? 1 : 0, b.errors, b.seconds.round(), b.apex ? 1 : 0],
    });
  }

  /// Le dernier encouragement reçu, affiché un instant à côté de « te regarde ».
  final ValueNotifier<String?> _cheer = ValueNotifier(null);
  Timer? _cheerTimer;
  void _cheered(String from, bool air) {
    final text = mounted ? game.receiveCheer(from, air: air) : null;
    if (text == null) return;
    Feel.light();
    _cheer.value = text;
    _cheerTimer?.cancel();
    _cheerTimer = Timer(const Duration(seconds: 3), () => _cheer.value = null);
  }
  /// La pêche est finie : les équipiers ne doivent pas rester sur la dernière profondeur.
  void _surfaced() {
    _report.cancel();
    _dropSlip();
    Crew.instance.doing(MateDoing.menu, what: widget.boss == null ? 'report' : 'book');
  }

  void _tell() {
    final (:depth, :boss) = game.report;
    Crew.instance.doing(boss == null ? MateDoing.dive : MateDoing.boss, what: boss ?? '', depth: depth);
  }

  @override
  void dispose() {
    // La plongée suivante a pu commencer avant que cet écran se ferme.
    if (identical(Feel.echo, _echo)) Feel.echo = null;
    if (identical(Lang.twins, _twins)) Lang.twins = null;
    CrashReport.event('retour de plongee');
    CrashReport.now('Hors plongee');
    _report.cancel();
    _dropSlip();
    _cast.dispose();
    _waitTimer?.cancel();
    _waiting.dispose();
    _cheerTimer?.cancel();
    _cheer.dispose();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _steer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // Le bouton ou le geste retour d'Android met en pause, il ne fait jamais perdre la pêche.
        canPop: false,
        onPopInvokedWithResult: (done, _) {
          if (!done) _pause();
        },
        child: Quiet(child: _body(context)),
      );

  Widget _body(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Le doigt n'est transmis au jeu que sur la zone de jeu (pas sur le bouton réglages).
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => game.pointerDown(e.localPosition, e.pointer),
              onPointerMove: (e) => game.pointerMove(e.localPosition, e.pointer),
              onPointerUp: (e) => game.pointerUp(e.pointer),
              onPointerCancel: (e) => game.pointerUp(e.pointer),
              child: GameWidget(key: ValueKey(game), game: game),
            ),
          ),
          // Qui me regarde en ce moment.
          Positioned(
            left: 12,
            bottom: MediaQuery.paddingOf(context).bottom + 10,
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: _cast.viewers,
                builder: (_, _) {
                  final names = _cast.viewers.value;
                  if (names.isEmpty) return const SizedBox.shrink();
                  return _tag(Icons.visibility_rounded, Sea.tealShadow,
                      names.length == 1 ? tr('${names.first} te regarde', '${names.first} is watching') : tr('${names.length} te regardent', '${names.length} watching'));
                },
              ),
            ),
          ),
          // Encouragement « Bravo ! » affiché en grand au centre-haut de l'écran.
          Positioned(
            left: 20,
            right: 20,
            top: MediaQuery.paddingOf(context).top + 74,
            child: IgnorePointer(
              child: ValueListenableBuilder<String?>(
                valueListenable: _cheer,
                builder: (_, text, _) => AnimatedOpacity(
                  opacity: text == null ? 0 : 1,
                  duration: const Duration(milliseconds: 220),
                  child: AnimatedScale(
                    scale: text == null ? 0.85 : 1,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: text == null
                        ? const SizedBox.shrink()
                        : Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xE6FFFDF7),
                                borderRadius: BorderRadius.circular(26),
                                border: Border.all(color: Sea.coral, width: 3),
                                boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 6))],
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.favorite_rounded, color: Sea.coral, size: 32),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    text,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 24, height: 1.15),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder(
              valueListenable: _waiting,
              builder: (_, waiting, _) => !waiting
                  ? const SizedBox.shrink()
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: Center(
                        child: Parchment(
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Text(tr('On attend l\'équipage…', 'Waiting for the crew…'), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
                            const SizedBox(height: 10),
                            RopeButton(label: tr('Plonger sans attendre', 'Dive now'), width: 230, height: 46, fontSize: 16, onTap: _go),
                          ]),
                        ),
                      ),
                    ),
            ),
          ),
          // Même roue des réglages que sur l'accueil : met en pause.
          Positioned(
            right: 4,
            top: MediaQuery.paddingOf(context).top + 30,
            child: SettingsButton(onTap: _pause),
          ),
        ],
      ),
    );
  }

  static Widget _tag(IconData icon, Color color, String text) => Container(
        margin: const EdgeInsets.only(top: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xCCFFFDF7), borderRadius: BorderRadius.circular(16)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12.5)),
        ]),
      );

  // --- Clavier (ordinateur) : les flèches guident comme un doigt posé, Espace touche, Échap met en pause. ---

  static const _keyFinger = -1;
  static final _left = {LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyQ};
  static final _right = {LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD};

  late final Ticker _steer = createTicker(_steerTick);
  Duration _steerLast = Duration.zero;
  double _keyX = 0;

  /// Assez haut pour ne jamais tomber sur un bouton de pouvoir.
  Offset get _keyPoint => Offset(_keyX, game.size.y * 0.3);

  int get _keyDirection {
    final held = HardwareKeyboard.instance.logicalKeysPressed;
    return (held.any(_right.contains) ? 1 : 0) - (held.any(_left.contains) ? 1 : 0);
  }

  bool _onKey(KeyEvent e) {
    if (!mounted || _paused || ModalRoute.of(context)?.isCurrent != true || e is KeyRepeatEvent) return false;
    final key = e.logicalKey, down = e is KeyDownEvent;
    if (_left.contains(key) || _right.contains(key)) {
      if (down && !_steer.isActive) {
        _keyX = game.targetX;
        _steerLast = Duration.zero;
        game.pointerDown(_keyPoint, _keyFinger);
        _steer.start();
      } else if (_keyDirection == 0) {
        _releaseKeys();
      }
      return true;
    }
    if (key == LogicalKeyboardKey.space) {
      if (down) {
        final ready = game.phase == DivePhase.descending ? game.slots.indexWhere((s) => s.ready) : -1;
        if (!_steer.isActive) _keyX = game.targetX;
        game.pointerDown(ready >= 0 ? game.powerButtonOf(ready) : _keyPoint, _keyFinger - 1);
      } else {
        game.pointerUp(_keyFinger - 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.escape && down) {
      _pause();
      return true;
    }
    return false;
  }

  void _steerTick(Duration t) {
    final dt = (t - _steerLast).inMicroseconds / 1e6;
    _steerLast = t;
    _keyX = (_keyX + _keyDirection * dt * game.size.x * 1.3).clamp(14.0, game.size.x - 14.0);
    game.pointerMove(_keyPoint, _keyFinger);
  }

  void _releaseKeys() {
    if (!_steer.isActive) return;
    _steer.stop();
    game.pointerUp(_keyFinger);
  }

  bool _paused = false;

  Future<void> _pause() async {
    if (_paused) return;
    _paused = true;
    _releaseKeys();
    game.pointerUp();
    game.pauseEngine();
    final fight = game.bossNow;
    final quit = await showSettingsSheet(context,
        inDive: true,
        quitLabel: Crew.instance.salon != null ? tr('Quitter cette pêche', 'Leave this fishing') : null,
        // Ni l'entraînement contre un boss ni la plongée de la semaine ne donnent d'étoile.
        header: fight == null ? null : BossStarsGuide(player: widget.player, fight: fight, counts: widget.boss == null && widget.seed == null));
    _paused = false;
    if (!mounted) return;
    if (quit) {
      _surfaced();
      Navigator.of(context).pop();
    } else {
      game.pointerUp();
      if (!_waiting.value) game.resumeEngine();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      game.pointerUp();
      // La pause reste active tant que le menu est ouvert.
      if (!_paused && !_waiting.value) game.resumeEngine();
    } else {
      game.pauseEngine();
    }
  }
}
