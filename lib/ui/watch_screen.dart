import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/bubble.dart';
import '../data/crew.dart';
import '../data/boss_stars.dart';
import '../data/species.dart';
import '../data/team_dive.dart';
import '../data/variants.dart';
import '../game/boat_painter.dart';
import '../game/dive_game.dart';
import '../game/feel.dart';
import '../data/endgame.dart' show SkinGoal;
import '../game/flag_painter.dart';
import '../game/hook_painter.dart';
import '../game/live_delta.dart';
import '../game/scenery.dart';
import '../game/sprites.dart';
import '../game/trail_painter.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/live.dart';
import '../state/online.dart';
import 'coop_lobby.dart';
import 'dive_report.dart';
import 'settings_sheet.dart';
import 'app_layer.dart';
import 'theme.dart';

/// Regarder en direct la pêche d'un équipier. On reste là d'une plongée à l'autre.
/// [salon] : la plongée du chef de mon groupe. Je la rejoins d'office, et l'écran se ferme avec elle.
Future<void> showWatch(BuildContext context, String name, {LiveOpen? open, bool salon = false}) {
  Feel.play(Sfx.clic);
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WatchScreen(name: name, open: open, salon: salon)));
}

class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key, required this.name, this.open, this.token, this.salon = false, this.help = false});
  final bool salon;

  /// Venu à l'appel à l'aide : pas de groupe de coop à quitter après le combat.
  final bool help;
  final String name;
  final LiveOpen? open;

  /// Pour les essais : sinon, celui du compte connecté.
  final String? token;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  final crew = Crew.instance;
  LiveLink? _link;
  DiveGame? _game;
  Object? _dive;

  /// Reconstitue la photo entière à partir de ce qui a changé.
  final _merge = LiveMerge();
  Size _screen = Size.zero;

  /// Les prises accrochées à la dernière photo, rappelées quand la plongée est finie.
  List<String> _catches = const [];
  List<String>? _last;
  String? _refused;
  bool _retryPopup = false;
  late final Timer _clock;

  /// Encouragements : le jeu de l'ami sait-il les recevoir, ce que j'ai déjà envoyé pendant cette plongée,
  /// et si la bulle d'air peut servir en ce moment (pendant la descente, hors combat, et pas déjà donnée).
  bool _canCheer = false, _clapped = false, _blown = false, _airUseful = false;

  void _cheer(int kind) {
    Feel.play(Sfx.clic);
    _link?.send({'a': 'cheer', 'k': kind});
    crew.player?.countSkin(SkinGoal.bravos);
    setState(() => kind == 1 ? _blown = true : _clapped = true);
  }

  // --- Plonger avec lui ---

  /// Son jeu accepte des invités ; ma demande est partie ; il a dit oui.
  bool _joinable = false, _asked = false, _joined = false;

  /// Je suis venu pour plonger avec lui : la demande part toute seule.
  late bool _wantJoin = widget.salon;

  /// Contre un boss, son combat rejoué ici à l'identique, à la taille exacte de son écran.
  DiveGame? _fight;
  Size _fightSize = Size.zero;

  /// Mon doigt, en parts de l'écran de l'ami, et la dernière photo reçue.
  Offset _finger = const Offset(0.5, 0.5);
  bool _down = false;
  DateTime _sent = DateTime(2000), _seen = DateTime(2000);
  late final Timer _beat;

  /// Un message qui passe : une réponse, l'XP d'équipage.
  String? _earned;
  Timer? _earnedTimer;

  void _join() {
    Feel.play(Sfx.clic);
    _link?.send({'a': 'join'});
    setState(() => _asked = true);
    // Sans réponse, on pourra redemander.
    Timer(const Duration(seconds: 16), () {
      if (mounted && !_joined) setState(() => _asked = false);
    });
  }

  void _sendFinger() {
    _sent = DateTime.now();
    _link?.send({'a': 'h', 'x': (_finger.dx * 1000).round() / 1000, 'y': (_finger.dy * 1000).round() / 1000, 'd': _down ? 1 : 0});
  }

  /// [p] : sur l'écran de l'ami. La liaison n'a pas besoin de chaque mouvement.
  void _steer(Offset p, bool down) {
    if (!_joined || _screen.isEmpty) return;
    final changed = down != _down;
    _down = down;
    _game?.localFinger = down ? (p.dx / _screen.width).clamp(0.0, 1.0) : null;
    _finger = Offset((p.dx / _screen.width).clamp(0.0, 1.0), (p.dy / _screen.height).clamp(0.0, 1.0));
    _placeMarks();
    if (changed || DateTime.now().difference(_sent).inMilliseconds > 45) _sendFinger();
  }

  /// Un doigt immobile reste posé ; et sans nouvelles de l'ami (pause, coupure), mon combat attend.
  void _keepAlive() {
    if (_down) _sendFinger();
    final fight = _fight;
    if (fight == null) return;
    final stale = DateTime.now().difference(_seen).inMilliseconds > 1500;
    if (stale != fight.paused) stale ? fight.pauseEngine() : fight.resumeEngine();
  }

  DateTime _moved = DateTime(2000);

  /// Le doigt qui a touché un pouvoir : il ne dirige pas.
  int? _onButton;

  /// Mon toucher dans le combat : il part chez l'ami, qui le joue et me le renvoie.
  void _touch(String kind, Offset p) {
    final fight = _fight;
    if (fight == null || _screen.isEmpty) return;
    if (kind == 'm' && DateTime.now().difference(_moved).inMilliseconds < 40) return;
    if (kind != 'u') _moved = DateTime.now();
    if (kind == 'd') {
      fight.myTap(fight.myName, p);
      // Senti tout de suite, sans attendre la réponse de l'ami.
      Feel.light();
    }
    fight.myFinger(kind == 'u' ? null : p);
    _link?.send({'a': 'i', 'n': fight.fightSerial, 'k': kind, 'x': (p.dx * 10).round() / 10, 'y': (p.dy * 10).round() / 10});
  }

  /// La suite du combat, envoyée par l'ami.
  void _fightLog(Map<String, dynamic> m) {
    if (!_joined || _game == null) return;
    if (m['i'] == 0 && m['head'] != null && m['n'] != _fight?.fightSerial) {
      final size = (m['head']['size'] as List).cast<num>();
      setState(() {
        _fightSize = Size(size[0].toDouble(), size[1].toDouble());
        _fight = helperFight(m, me: Online.instance.playerName ?? '', host: widget.name)..team = _game!.team;
      });
    } else {
      _fight?.feedFight(m);
    }
  }

  /// Ce que la photo change pour un invité ; renvoie true s'il faut reconstruire l'écran.
  bool _team(Map<String, dynamic> m) {
    _seen = DateTime.now();
    final joinable = (m['v'] as num? ?? 0) >= 3;
    var rebuild = joinable != _joinable;
    _joinable = joinable;
    final watched = _game;
    if (!_joined || watched == null) return rebuild;
    if (_fight != null && m['bf'] != _fight!.fightSerial) {
      _fight = null;
      rebuild = true;
    }
    _shared = m;
    final me = Online.instance.playerName ?? '';
    watched
      ..myName = me
      ..team = (m['tm'] as List?)?.cast<String>() ?? [widget.name, me];
    _fight?.team = watched.team;
    _placeMarks();
    return rebuild;
  }

  /// La dernière photo de la plongée que je partage.
  Map<String, dynamic>? _shared;

  /// Les doigts pendant la descente (contre un boss, c'est son combat qui les montre). Le mien suit sans attendre.
  void _placeMarks() {
    final watched = _game, m = _shared;
    if (watched == null || m == null || !_joined) return;
    final me = watched.myName;
    final h = m['h'] as List, cam = (m['c'] as num).toDouble();
    final reeling = m['p'] == DivePhase.reeling.index;
    Offset place(double x, double y) =>
        Offset(x * _screen.width, reeling ? y * _screen.height : ((h[1] as num).toDouble() - cam + 46).clamp(60.0, _screen.height - 60));
    watched.marks = _fight != null
        ? const []
        : [
            for (final u in (m['u'] as List? ?? const []).cast<List<dynamic>>())
              if (u[0] != me) (u[0] as String, place((u[1] as num).toDouble(), (u[2] as num).toDouble())),
            if (_down) (me, place(_finger.dx, _finger.dy)),
          ];
  }

  /// La plongée partagée est finie : elle compte pour moi comme la mienne, avec des gains selon mes records.
  Future<void> _paid(Map<String, dynamic> m) async {
    final player = crew.player;
    if (player == null) return;
    BossResult? boss;
    if (m['b'] case [String id, num won, num errors, num seconds, num apex]) {
      boss = BossResult(id, won: won == 1, errors: errors.toInt(), seconds: seconds.toDouble(), apex: apex == 1);
    }
    T pick<T>(List<T> all, Object? i) => all[(i as num).toInt().clamp(0, all.length - 1)];
    final fish = <(Species, Variant, Mutation)>[
      for (final c in (m['c'] as List).cast<List<dynamic>>())
        if (c[0] == skeletonId || allSpecies.any((s) => s.id == c[0]))
          (speciesById(c[0] as String), pick(Variant.values, c[1]), pick(Mutation.values, c[2])),
    ];
    final before = player.level;
    final depth = (m['d'] as num).toDouble();
    final team = (m['n'] as num? ?? 2).toInt().clamp(2, diveMaxPlayers);
    final bubble = m['z'] is num ? (m['z'] as num).toInt().clamp(0, bubbleTiers.length - 1) : -1;
    final got = player.shareDive(depth: depth, fish: fish, boss: boss, wanderer: m['w'] == 1, team: team, bubble: bubble);
    if (got.catches.isEmpty) return;
    if (widget.help && (boss?.won ?? false)) player.countSkin(SkinGoal.aides);
    Online.instance.flush();
    await showDiveReport(
        context,
        player,
        DiveReport(
          depth: depth,
          catches: got.catches,
          chests: const [],
          mult: 1,
          bubble: bubble,
          levelBefore: before,
          pearls: got.pearls,
          wandererGold: m['w'] == 1 && got.pearls > 0 ? player.wandererGold : 0,
          fight: boss,
          stars: got.stars,
          notes: [
            tr('Pêché avec ${widget.name}', 'Fished with ${widget.name}'),
            if (m['w'] == 1 && got.pearls > 0)
              tr('Boss errant vaincu : +${shortNumber(player.wandererGold)} or', 'Roaming boss beaten: +${shortNumber(player.wandererGold)} gold'),
            if (got.newBosses.isNotEmpty) tr('Première victoire contre ${got.newBosses.join(', ')} : un tirage de carte offert', 'First win against ${got.newBosses.join(', ')}: a free card draw'),
          ],
          again: false,
          quit: widget.salon && !widget.help ? () => CoopLobby.instance.quitAsked = true : null,
        ));
  }

  void _earn(String text) {
    setState(() => _earned = _earned == null ? text : '$_earned · $text');
    _earnedTimer?.cancel();
    _earnedTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _earned = null);
    });
  }

  /// Le bilan de la plongée partagée est à l'écran.
  bool _paying = false;

  /// La plongée dont je viens de lire le bilan.
  Object? _paidDive;

  /// Plongée de salon finie : retour au salon.
  void _back() {
    // Une nouvelle plongée a commencé pendant que je lisais mon bilan : j'y suis déjà.
    if (_game != null && _dive != _paidDive && CoopLobby.instance.room?.diving?.by == widget.name) return;
    if (widget.salon && mounted && !_paying && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop();
  }

  /// Secondes passées à attendre une image alors que l'ami plonge.
  int _waited = 0;

  // Le bateau, le marin et l'hameçon de l'ami prennent la place des miens le temps de regarder.
  late final _mine = (boatSkinName, charSkinName, hookSkinName, trailSkinName, boatMates, crewFlag, rodSkinName);

  Mate? get _mate => crew.others.where((m) => m.name == widget.name).firstOrNull;
  bool get _diving {
    final m = _mate;
    return m != null && m.online && (m.doing == MateDoing.dive || m.doing == MateDoing.boss);
  }


  @override
  void initState() {
    super.initState();
    _mine;
    boatMates = const [];
    final token = widget.token ?? Online.instance.token;
    if (token != null) _link = LiveLink(token: token, host: widget.name, hear: _hear, open: widget.open);
    crew.addListener(_news);
    if (widget.salon) CoopLobby.instance.room?.addListener(_room);
    _beat = Timer.periodic(const Duration(milliseconds: 300), (_) => _keepAlive());
    _clock = Timer.periodic(const Duration(seconds: 3), (_) {
      _tell();
      if (_game == null && _diving) setState(() => _waited += 3);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _tell());
  }

  /// L'ami apprend que je regarde par mon signe de vie : c'est ce qui le fait envoyer sa plongée.
  void _tell() {
    if (mounted && !_paying) crew.doing(MateDoing.watch, what: widget.name);
  }

  void _news() {
    if (mounted) setState(() {});
  }

  /// Le chef n'est plus en pêche et je n'ai aucune image : inutile d'attendre, retour au salon.
  void _room() {
    if (_game == null && CoopLobby.instance.room?.diving?.by != widget.name) _back();
  }

  void _hear(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['a']) {
      case 'f':
        try {
          final whole = _merge.apply(m);
          if (whole == null) return;
          m = whole;
          final s = m['s'] as List;
          final screen = Size((s[0] as num).toDouble(), (s[1] as num).toDouble());
          final catches = [for (final id in m['q'] as List) for (final f in (m['f'] as List).cast<List<dynamic>>()) if (f[0] == id) f[1] as String];
          var rebuild = catches.length != _catches.length;
          _catches = catches;
          if (m['i'] != _dive) _clapped = _blown = false;
          final canCheer = m['v'] != null, airUseful = canCheer && m['x'] == null && m['p'] == DivePhase.descending.index && m['b'] == null;
          if (canCheer != _canCheer || airUseful != _airUseful) rebuild = true;
          _canCheer = canCheer;
          _airUseful = airUseful;
          if (_game == null || m['i'] != _dive || screen != _screen) {
            _dive = m['i'];
            _screen = screen;
            Sprites.focus((m['r'] as num).toInt());
            _game = watchedDive(m);
            Feel.ambience(Ambience.fond, world: (m['r'] as num).toInt());
            _last = null;
            _waited = 0;
            rebuild = true;
          } else {
            _game!.watch(m);
          }
          if (_team(m)) rebuild = true;
          // Ses sons, ses vibrations et ses textes ; contre un boss, le combat rejoué ici fait les siens.
          for (final e in (m['ev'] as List? ?? const []).cast<List<dynamic>>()) {
            if (e.first == 't') {
              _game!.liveText(e);
            } else if (_fight == null) {
              Feel.replay(e);
            }
          }
          Feel.scene(boss: m['bf'] != null || m['b'] != null, apex: _game!.liveApex, deep: _game!.liveDeep);
          if (_wantJoin && _joinable && !_joined && !_asked) _join();
          if (rebuild) setState(() {});
        } catch (_) {
          // Photo d'une version trop différente : on attend la suivante.
        }
      case 'gone':
        _merge.reset();
        if (_game == null) return;
        Feel.ambience(Ambience.surface, world: crew.player?.world ?? 0);
        setState(() {
          _last = _catches;
          _game = null;
          _fight = null;
          _down = false;
          _catches = const [];
          _retryPopup = false;
        });
        _back();
      // Coupure : le groupe me rend ma place au retour (« joined »), et le combat en cours repart du début.
      case 'cut':
        _merge.reset();
        _game?.localFinger = null;
        setState(() {
          _joined = false;
          _asked = false;
          _fight = null;
          _down = false;
          _retryPopup = false;
        });
      case 'joined':
        // Hors coop on ne fait que regarder : le direct garde pourtant sa place à qui a plongé avec lui sans la rendre.
        if (!widget.salon) {
          _link?.send({'a': 'leave'});
          return;
        }
        setState(() {
          _joined = m['ok'] == true;
          _asked = false;
        });
        // Accepté ou refusé : on ne redemande pas tout seul.
        _wantJoin = false;
        if (!_joined) _earn(m['full'] == true ? tr('Sa plongée est complète.', 'The dive is full.') : tr('${widget.name} préfère plonger sans aide.', '${widget.name} would rather dive alone.'));
      case 'k':
        try {
          _fightLog(m);
        } catch (_) {
          // Combat d'une version différente : on continue à regarder.
          setState(() => _fight = null);
        }
      case 'end':
        setState(() {
          _paying = true;
          _paidDive = _dive;
          _retryPopup = false;
        });
        final room = CoopLobby.instance.room?..busyWith('report');
        crew.doing(MateDoing.menu, what: 'report');
        _paid(m).catchError((_) {}).whenComplete(() {
          room?.busyWith('');
          if (mounted) setState(() {});
          _paying = false;
          _back();
        });
      case 'retry':
        switch (m['s']) {
          case 'ask':
            setState(() => _retryPopup = true);
          case 'yes':
            setState(() {
              _retryPopup = false;
              _fight = null;
            });
          case 'no':
            setState(() => _retryPopup = false);
        }
      case 'crew':
        if (m['points'] case final num points) _earn(tr('+$points XP d\'équipage', '+$points crew XP'));
      case 'no':
        setState(() {
          _refused = m['text'] as String;
          _game = null;
          _fight = null;
          _retryPopup = false;
        });
    }
  }

  @override
  void dispose() {
    Feel.ambience(Ambience.surface, world: crew.player?.world ?? 0);
    _clock.cancel();
    _beat.cancel();
    _earnedTimer?.cancel();
    crew.removeListener(_news);
    CoopLobby.instance.room?.removeListener(_room);
    // Quitter l'écran, c'est quitter le groupe.
    if (_joined || _asked) _link?.send({'a': 'leave'});
    _link?.close();
    // Sans attendre : l'ami peut arrêter d'envoyer.
    crew.doing(MateDoing.home);
    final (boat, sailor, hook, trail, mates, flag, rod) = _mine;
    boatSkinName = boat;
    charSkinName = sailor;
    rodSkinName = rod;
    hookSkinName = hook;
    trailSkinName = trail;
    boatMates = mates;
    crewFlag = flag;
    super.dispose();
  }

  static String _names(List<String> ids) {
    final count = <String, int>{};
    for (final id in ids) {
      final name = speciesById(id).name;
      count[name] = (count[name] ?? 0) + 1;
    }
    return [for (final e in count.entries) e.value > 1 ? '${e.key} ×${e.value}' : e.key].join(', ');
  }

  String get _waiting {
    final name = widget.name, mate = _mate;
    if (_refused != null) return _refused!;
    if (mate == null || !mate.online) return tr('$name n\'est plus là.', '$name has left.');
    if (_diving) {
      return _waited < 15
          ? tr('$name plonge, l\'image arrive…', '$name is diving, the picture is coming…')
          : tr('Rien n\'arrive. $name doit peut-être mettre son jeu à jour.', 'Nothing is coming. $name may need to update the game.');
    }
    if (_wantJoin) return tr('$name lance la plongée, l\'image arrive…', '$name is starting the dive, the picture is coming…');
    return tr('$name n\'est pas en plongée. Reste ici : la prochaine s\'affichera toute seule.', '$name isn\'t diving. Stay here: the next dive will show up on its own.');
  }

  @override
  Widget build(BuildContext context) => PopScope(
        // Invité dans la pêche d'un ami : le retour d'Android ouvre le menu au lieu de quitter.
        canPop: !widget.salon,
        onPopInvokedWithResult: (done, _) {
          if (!done) _menu();
        },
        child: Quiet(active: _game != null && !_paying, child: _body(context)),
      );

  Future<void> _menu() async {
    final quit = await showSettingsSheet(context, inDive: true, quitLabel: tr('Quitter cette pêche', 'Leave this fishing'));
    if (quit && mounted) Navigator.pop(context);
  }

  Widget _body(BuildContext context) {
    final game = _game;
    return Scaffold(
      backgroundColor: const Color(0xFF06283D),
      body: Stack(children: [
        // En attendant l'image : l'ami sur son bateau, à la surface.
        if (game == null) Positioned.fill(child: _Waiting(boat: _mate?.boat ?? 'classique', sailor: _mate?.character ?? 'classique', rod: _mate?.rod ?? 'classique')),
        if (game != null)
          // La scène est dessinée à la taille de l'écran de l'ami, puis ajustée au mien.
          Positioned.fill(
            child: FittedBox(
              child: SizedBox.fromSize(
                size: _screen,
                // Invité : le doigt dirige avec l'ami, et joue le boss quand il y en a un.
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    final power = _joined && _fight == null ? _game?.remotePowerAt(e.localPosition) : null;
                    if (power != null) {
                      _link?.send({'a': 'w', 'id': power});
                      _onButton = e.pointer;
                      return;
                    }
                    _touch('d', e.localPosition);
                    _steer(e.localPosition, true);
                  },
                  onPointerMove: (e) {
                    if (e.pointer == _onButton) return;
                    _touch('m', e.localPosition);
                    _steer(e.localPosition, true);
                  },
                  onPointerUp: (e) {
                    if (e.pointer == _onButton) {
                      _onButton = null;
                      return;
                    }
                    _touch('u', e.localPosition);
                    _steer(e.localPosition, false);
                  },
                  onPointerCancel: (e) {
                    if (e.pointer == _onButton) {
                      _onButton = null;
                      return;
                    }
                    _touch('u', e.localPosition);
                    _steer(e.localPosition, false);
                  },
                  // La pêche reste en place dessous : le combat vient se poser par-dessus.
                  child: Stack(fit: StackFit.expand, children: [
                    GameWidget(key: ValueKey(game), game: game),
                    if (_fight case final fight?) Positioned(left: 0, top: 0, width: _fightSize.width, height: _fightSize.height, child: GameWidget(key: ValueKey(fight), game: fight)),
                  ]),
                ),
              ),
            ),
          )
        else
          Positioned(
            left: 28,
            right: 28,
            // Sous la coque et l'hameçon.
            top: MediaQuery.sizeOf(context).height * _Waiting.waterline + 104,
            child: Parchment(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_last case final last?) ...[
                  Text(
                      last.isEmpty ? tr('Plongée terminée, sans prise.', 'Dive over, nothing caught.') : tr('Plongée terminée : ${_names(last)}', 'Dive over: ${_names(last)}'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 8),
                ],
                Text(_waiting, textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          ),
        if (widget.salon)
          Positioned(
            right: 4,
            top: MediaQuery.paddingOf(context).top + 30,
            child: SettingsButton(onTap: _menu),
          ),
        if (_earned case final text?)
          Positioned(left: 16, right: 16, top: MediaQuery.paddingOf(context).top + 12, child: IgnorePointer(child: Center(child: _Pill(text)))),
        Positioned(
          left: 12,
          right: 12,
          bottom: MediaQuery.paddingOf(context).bottom + 12,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (game != null && _catches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _Pill(tr('Accroché : ${_names(_catches)}', 'Hooked: ${_names(_catches)}')),
              ),
            if (game != null && widget.salon && _joinable && !_joined)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: RopeButton(
                    label: _asked ? tr('Demande envoyée…', 'Request sent…') : tr('Plonger avec ${widget.name}', 'Dive with ${widget.name}'),
                    height: 50,
                    fontSize: 17,
                    onTap: _asked ? null : _join),
              ),
            if (game != null && _joined && _fight == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _Pill(tr('Glisse le doigt pour diriger avec ${widget.name}', 'Drag to steer with ${widget.name}')),
              ),
            if (game != null && _canCheer && _fight == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Expanded(child: RopeButton(label: _clapped ? tr('Bravo envoyé', 'Cheer sent') : tr('Bravo !', 'Well done!'), height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: _clapped ? null : () => _cheer(0))),
                  const SizedBox(width: 10),
                  Expanded(child: RopeButton(label: _blown ? tr('Bulle envoyée', 'Bubble sent') : tr('Bulle d\'air', 'Air bubble'), height: 46, fontSize: 16, color: Sea.teal, shadow: Sea.tealShadow, onTap: _blown || !_airUseful ? null : () => _cheer(1))),
                ]),
              ),
            Row(children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: _Pill(tr('En direct : ${widget.name}', 'Live: ${widget.name}'), dot: game != null))),
              const SizedBox(width: 10),
              // En coop, on quitte par la roue en haut à droite.
              if (!widget.salon) RopeButton(label: tr('Quitter', 'Leave'), height: 46, fontSize: 16, onTap: () => Navigator.pop(context)),
            ]),
          ]),
        ),
        if (_retryPopup)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: ColoredBox(
                color: const Color(0x88000000),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Parchment(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(tr('Boss raté !', 'Boss lost!'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 20)),
                        const SizedBox(height: 8),
                        Text(
                          tr('En attente de ${widget.name} pour relancer…', 'Waiting for ${widget.name} to retry…'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// La surface de la mer avec le bateau de l'ami, son marin et sa ligne, qui se balancent doucement.
class _Waiting extends StatefulWidget {
  const _Waiting({required this.boat, required this.sailor, required this.rod});
  final String boat, sailor, rod;

  /// Hauteur de la ligne d'eau, en part de l'écran.
  static const waterline = 0.42;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((e) => _time.value = e.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.infinite, painter: _WaitingPainter(widget.boat, widget.sailor, widget.rod, _time));
}

class _WaitingPainter extends CustomPainter {
  _WaitingPainter(this.boat, this.sailor, this.rod, this.time) : super(repaint: time);
  final String boat, sailor, rod;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, horizon = h * _Waiting.waterline;
    // La même allure que l'accueil : une vague toutes les six secondes.
    final t = time.value * pi / 3;
    drawSky(canvas, w, horizon, t);
    final sea = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
        sea,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, horizon), Offset(0, h),
              const [Color(0xFF1E8FB5), Color(0xFF0E5C8C), Color(0xFF06345C), Color(0xFF021A33)], const [0, 0.3, 0.7, 1]));
    drawLightRays(canvas, sea, t, 1);
    drawSeabed(canvas, Rect.fromLTWH(0, h - 220, w, 220), t);

    final wave = Path()..moveTo(0, horizon);
    for (double x = 0; x <= w; x += 8) {
      wave.lineTo(x, horizon + sin(x / 30 + t * 2) * 2.5);
    }
    canvas.drawPath(
        wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x88E6F6FF));

    final tip = paintBoatAfloat(canvas, boat, sailor, Offset(w / 2, horizon + sin(t * 1.6) * 2), w * 0.92, tilt: sin(t) * 0.02, wind: t, rod: rod);
    if (tip == null) return;
    final hook = Offset(tip.dx + sin(t * 0.8) * 4, horizon + 70);
    canvas.drawLine(tip, hook, Paint()..color = const Color(0xBBFFFFFF)..strokeWidth = 1.1);
    drawHook(canvas, hook - hookEye, skin: 'classique');
  }

  @override
  bool shouldRepaint(_WaitingPainter old) => old.boat != boat || old.sailor != sailor;
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, {this.dot = false});
  final String text;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 2.5)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot) const Padding(padding: EdgeInsets.only(right: 7), child: Icon(Icons.circle, size: 10, color: Sea.coral)),
          Flexible(child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 14))),
        ]),
      );
}
