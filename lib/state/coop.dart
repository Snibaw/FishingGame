import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Offset;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/coop.dart';
import '../game/boat_painter.dart' show sailorBodies;
import '../game/coop/coop_run.dart';
import '../game/hook_painter.dart';
import '../game/trail_painter.dart';
import '../lang.dart';
import 'online.dart';

/// [on] : son écran coop est ouvert (sinon il se balade encore dans le jeu).
/// [doing] : « report » (il lit son bilan), « card » (il choisit ses cartes), « shop », « rod », ou vide.
/// [asleep] : téléphone en veille ou autre application ; il reste du groupe.
typedef CoopMate = ({String name, String character, int next, int won, bool here, bool on, bool asleep, String doing});

enum CoopPhase { joining, lobby, run, lost, won, closed }

/// Un groupe de coop, vu de ce téléphone (en face : server/live/worker.js). Une coupure se répare seule pendant dix secondes.
class CoopRoom extends ChangeNotifier {
  CoopRoom({required this.token, required this.me, required this.host, required this.next, required this.won, this.crew = false, WebSocketChannel Function(Uri, List<String>)? open})
      : _open = open ?? ((u, p) => WebSocketChannel.connect(u, protocols: p)) {
    _connect();
  }


  final String token, me, host;

  /// La salle de tout l'équipage (celle du cadre « Coop »), et non celle d'un joueur.
  final bool crew;

  /// Le chef a validé le groupe : l'écran coop doit s'ouvrir.
  bool open = false;

  /// Mon écran coop est ouvert : le groupe peut m'emmener.
  bool onScreen = false;

  /// Parti dans les menus sans quitter le groupe.
  bool _wandering = false;

  /// Depuis quand mon téléphone dort (null : je suis là).
  DateTime? _asleepAt;

  /// La dernière plongée du groupe suivie, et s'il a déjà pêché ensemble : gardés d'une visite de l'écran à l'autre.
  int seenDive = 0;
  bool fished = false;

  /// Ma progression au moment d'entrer : elle fixe ce que le groupe peut lancer.
  final int next, won;
  final WebSocketChannel Function(Uri, List<String>) _open;

  CoopPhase phase = CoopPhase.joining;

  /// Où le chef regarde sur la carte (hauteur du milieu de son écran). Null : il ne l'a pas encore dit.
  final view = ValueNotifier<double?>(null);
  Timer? _viewTimer;
  double _viewNext = 0;
  List<CoopMate> mates = const [];
  int level = 1, top = 1;

  /// Plongée à plusieurs (celle du chef) ou niveaux de coop. Un serveur d'avant le salon ne fait que des niveaux.
  bool dive = false;

  /// La plongée du groupe en cours : qui la mène, et son numéro.
  /// [names] : ceux qu'elle emmène d'office (null : tout le monde).
  ({String by, int n, List<String>? names})? diving;

  /// Pourquoi le groupe s'est fermé, ou la connexion est coupée.
  String? problem;

  CoopRun? run;

  /// XP d'équipage rapportée par la dernière victoire (0 : pas encore annoncée).
  int crewPoints = 0;
  int _n = 0, startsAt = 0, attempts = 0;
  (String?, String)? loss;

  /// Victoire : le niveau et le tirage, qui sert à ne payer qu'une fois.
  void Function(int level, int seed)? onWon;
  void Function(String id, int by)? onTake;
  void Function(String name, int kind)? onSign;

  /// Un essai se joue sans moi : j'entre au prochain.
  bool busy = false;

  bool get lead => mates.isNotEmpty && mates.first.name == me;
  int get here => mates.where((m) => m.here).length;

  // --- Horloge commune ---

  int _offset = 0, _bestTrip = 1 << 30;
  int get now => DateTime.now().millisecondsSinceEpoch + _offset;
  void _ping() => _say({'a': 'ping', 'c': DateTime.now().millisecondsSinceEpoch});
  void _pong(int sent, int server) {
    final at = DateTime.now().millisecondsSinceEpoch, trip = at - sent;
    // Le plus court aller-retour donne l'heure la plus juste ; il vieillit un peu à chaque fois.
    if (trip > _bestTrip) {
      _bestTrip += 2;
      return;
    }
    _bestTrip = trip;
    final fresh = server + trip ~/ 2 - at;
    // Jamais de saut pendant un essai : l'heure glisse.
    _offset = phase == CoopPhase.run && _synced ? _offset + (fresh - _offset).clamp(-15, 15) : fresh;
    _synced = true;
  }

  bool _synced = false;

  // --- Connexion ---

  /// Version des niveaux : le groupe n'en lance un que si tous les téléphones ont la même (server/live/worker.js).
  static const _content = 3;

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _heard;
  Timer? _clock, _retry;
  DateTime? _lostAt;
  bool _gone = false;

  void _connect() {
    if (_gone) return;
    _heard?.cancel();
    _ws?.sink.close();
    final site = Online.address;
    final uri = site.replace(scheme: site.scheme == 'http' ? 'ws' : 'wss', path: '/api/coop', queryParameters: {'avec': host, 'niveau': '$next', 'gagnes': '$won', 'langue': Lang.en ? 'en' : 'fr', 'hamecon': hookSkinName, 'trainee': trailSkinName, 'contenu': '$_content', if (crew) 'equipage': '1'});
    try {
      final ws = _ws = _open(uri, ['fe1', token]);
      ws.ready.then((_) {
        if (_gone || ws != _ws) return;
        for (var i = 0; i < 5; i++) {
          Timer(Duration(milliseconds: 150 * i), _ping);
        }
      }, onError: (_) {});
      _heard = ws.stream.listen(_hear, onDone: () => _cut(ws), onError: (_) => _cut(ws));
    } catch (_) {
      _cut(null);
    }
    _clock ??= Timer.periodic(const Duration(seconds: 2), (_) => _ping());
  }

  void _cut(WebSocketChannel? ws) {
    if (_gone || phase == CoopPhase.closed || ws != null && ws != _ws) return;
    _ws = null;
    // Endormi, le téléphone coupe souvent la liaison : on la refait au réveil, sans abandonner le groupe.
    if (_asleepAt != null) return;
    _lostAt ??= DateTime.now();
    if (DateTime.now().difference(_lostAt!) > const Duration(seconds: 12)) {
      return _close(phase == CoopPhase.joining
          ? tr('Le mode coop ne répond pas. Vérifie ta connexion et réessaie.', 'Co-op isn\'t responding. Check your connection and try again.')
          : tr('La connexion est coupée.', 'The connection was lost.'));
    }
    if (phase != CoopPhase.joining) problem = tr('Connexion coupée, on revient…', 'Connection lost, coming back…');
    _retry?.cancel();
    _retry = Timer(const Duration(milliseconds: 1200), _connect);
    notifyListeners();
  }

  void _close(String why) {
    problem = why;
    phase = CoopPhase.closed;
    _shut();
    notifyListeners();
  }

  void _shut() {
    _viewTimer?.cancel();
    _clock?.cancel();
    _retry?.cancel();
    _posTimer?.cancel();
    _heard?.cancel();
    _ws?.sink.close();
    _ws = null;
  }

  @override
  void dispose() {
    _gone = true;
    // Parti pour de bon : le groupe n'attend pas mon retour.
    _say({'a': 'bye'});
    _shut();
    super.dispose();
  }

  void _say(Map<String, dynamic> m) {
    try {
      _ws?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  static String _face(Object? id) => sailorBodies.containsKey(id) ? id as String : 'classique';

  void _hear(dynamic raw) {
    if (_gone || raw is! String) return;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final sameRun = j['n'] == _n;
    switch (j['a']) {
      case 'ping':
        return _pong((j['c'] as num).toInt(), (j['s'] as num).toInt());
      case 'p':
        final i = (j['i'] as num).toInt(), r = run;
        if (r != null && i >= 0 && i < r.players && i != r.me) _aims[i] = Offset((j['x'] as num).toDouble(), (j['y'] as num).toDouble());
        return;
      case 'take':
        if (sameRun) _taken(j);
        return;
      case 'view':
        view.value = (j['y'] as num).toDouble();
        return;
      case 'crew':
        if (sameRun) crewPoints = (j['points'] as num).toInt();
      case 'sign':
        onSign?.call(j['name'] as String, (j['kind'] as num).toInt());
        return;
      case 'no':
        return _close(j['text'] as String);
      case 'room':
        _lostAt = null;
        problem = null;
        level = (j['level'] as num).toInt();
        top = min(coopLevels.length, (j['top'] as num).toInt());
        dive = j['mode'] == 'dive';
        final d = j['diving'];
        diving = d is Map ? (by: d['by'] as String, n: (d['n'] as num).toInt(), names: (d['names'] as List?)?.cast<String>()) : null;
        mates = [
          for (final m in (j['players'] as List).cast<Map<String, dynamic>>())
            (name: m['name'] as String, character: _face(m['look']), next: (m['next'] as num).toInt(), won: (m['won'] as num).toInt(), here: m['here'] == true, on: m['on'] != false, asleep: m['asleep'] == true, doing: m['doing'] as String? ?? ''),
        ];
        open = j['open'] == true;
        view.value = (j['view'] as num?)?.toDouble();
        // Le serveur ne sait pas (ou plus, après une coupure) que mon écran est ouvert.
        if (onScreen && mates.any((m) => m.name == me && !m.on)) _say({'a': 'screen'});
        // De même s'il me croit encore devant alors que je suis parti.
        if (_wandering && mates.any((m) => m.name == me && m.on)) _say({'a': 'away'});
        final p = j['phase'];
        busy = p == 'run' || p == 'lost';
        if (p == 'lobby' || phase == CoopPhase.joining) {
          phase = p == 'won' ? CoopPhase.won : CoopPhase.lobby;
          if (p == 'lobby') run = null;
        }
      case 'go':
        _start(j);
      case 'lost':
        if (!sameRun) return;
        loss = (j['who'] as String?, j['why'] as String);
        phase = CoopPhase.lost;
        _posTimer?.cancel();
      case 'won':
        if (!sameRun) return;
        _posTimer?.cancel();
        phase = CoopPhase.won;
        run?.wonAt = j['t'] is num ? (j['t'] as num) / 1000 : run?.time();
        onWon?.call((j['level'] as num).toInt(), (j['seed'] as num).toInt());
    }
    notifyListeners();
  }

  void _taken(Map<String, dynamic> t) {
    final id = t['id'] as String, by = (t['i'] as num).toInt();
    // Un défi d'étoile manqué : ce n'est pas une prise.
    if (id.startsWith('z')) {
      run?.faults.add(id);
      return;
    }
    run?.takes[id] = (by, (t['t'] as num) / 1000);
    onTake?.call(id, by);
  }

  void _start(Map<String, dynamic> j) {
    final names = (j['names'] as List).cast<String>(), place = names.indexOf(me), number = (j['level'] as num).toInt();
    // Parti sans moi : je reste avec le groupe, pour la manche suivante.
    if (place < 0) {
      phase = CoopPhase.lobby;
      run = null;
      return;
    }
    if (number > coopLevels.length) return _close(tr('Mets le jeu à jour pour jouer ce niveau.', 'Update the game to play this level.'));
    final n = (j['n'] as num).toInt();
    // Le même essai, retrouvé après une coupure : mon hameçon ne bouge pas.
    if (n != _n || run == null) {
      final before = run;
      _n = n;
      crewPoints = 0;
      attempts = before != null && before.level.number == number ? attempts + 1 : 1;
      startsAt = (j['at'] as num).toInt();
      run = CoopRun(
        level: coopLevels[number - 1],
        seed: (j['seed'] as num).toInt(),
        names: names,
        me: place,
        send: (m) => _say({...m, 'n': n}),
        time: () => (now - startsAt) / 1000,
        kept: (j['kept'] as num? ?? 0).toInt(),
        gear: [for (final g in j['gear'] as List? ?? const []) ((g as List)[0] as String, g[1] as String)],
      );
      _aims
        ..clear()
        ..addAll(run!.hooks);
    }
    for (final t in (j['takes'] as List).cast<Map<String, dynamic>>()) {
      final id = t['id'] as String;
      if (id.startsWith('z')) {
        run!.faults.add(id);
      } else {
        run!.takes[id] = ((t['i'] as num).toInt(), (t['t'] as num) / 1000);
      }
    }
    final p = j['phase'];
    if (p == 'won' && phase != CoopPhase.won) onWon?.call(number, run!.seed);
    phase = p == 'won' ? CoopPhase.won : CoopPhase.run;
    loss = null;
    _posTimer?.cancel();
    _posTimer = Timer.periodic(const Duration(milliseconds: 66), (_) => _sendPos());
  }

  // --- Hameçons ---

  Timer? _posTimer;
  Offset _sent = Offset.zero;
  void _sendPos() {
    final h = run?.hook;
    if (h == null || (h - _sent).distance < 0.8) return;
    _sent = h;
    _say({'a': 'p', 'n': _n, 'x': (h.dx * 10).round() / 10, 'y': (h.dy * 10).round() / 10});
  }

  /// Où vont les autres hameçons ; ils y glissent d'une image à l'autre.
  final List<Offset> _aims = [];
  void glide(double dt) {
    final r = run;
    if (r == null) return;
    final k = 1 - exp(-dt * 20);
    for (var i = 0; i < r.players; i++) {
      if (i != r.me) r.hooks[i] = Offset.lerp(r.hooks[i], _aims[i], k)!;
    }
  }

  // --- Ce que je demande au groupe ---

  /// Je suis le chef et ma carte bouge : dix envois par seconde au plus, le dernier compris.
  void look(double y) {
    _viewNext = y;
    _viewTimer ??= Timer(const Duration(milliseconds: 100), () {
      _viewTimer = null;
      _say({'a': 'view', 'y': _viewNext.round()});
    });
  }

  void validate() => _say({'a': 'open'});
  void screen() {
    onScreen = true;
    _wandering = false;
    _say({'a': 'screen'});
  }

  /// Je reste dans le groupe, mais parti dans les menus : rien ne m'emmène avant [screen].
  void away() {
    onScreen = false;
    _wandering = true;
    // La victoire est vue : au retour, c'est la carte.
    if (phase == CoopPhase.won) run = null;
    _say({'a': 'away'});
  }

  /// Le jeu passe derrière ([on]) ou revient : le groupe voit un « Zzz » au lieu d'une déconnexion.
  void sleep(bool on) {
    if (_gone || phase == CoopPhase.closed || on == (_asleepAt != null)) return;
    if (on) {
      _asleepAt = DateTime.now();
      _retry?.cancel();
      _say({'a': 'sleep', 'on': true});
      return;
    }
    final long = DateTime.now().difference(_asleepAt!) > const Duration(seconds: 5);
    _asleepAt = null;
    _lostAt = null;
    // Après un moment, la liaison peut être morte sans le dire : on la refait.
    if (_ws == null || long) {
      _connect();
    } else {
      _say({'a': 'sleep', 'on': false});
    }
  }

  void pick(int level) => _say({'a': 'pick', 'level': level});
  void start() => _say({'a': 'start'});
  void stop() => _say({'a': 'stop'});
  void sign(int kind) => _say({'a': 'sign', 'kind': kind});
  void mode({required bool dive}) => _say({'a': 'mode', 'mode': dive ? 'dive' : 'levels'});
  void chief(String name) => _say({'a': 'chief', 'name': name});
  void launchDive() => _say({'a': 'dive'});
  void surface() => _say({'a': 'surface'});

  /// Ce que je fais hors de l'écran coop, pour que le groupe le voie tout de suite.
  void busyWith(String what) => _say({'a': 'doing', 'what': what});
}
