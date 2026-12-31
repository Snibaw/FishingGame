import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/crew.dart';
import '../game/boat_painter.dart' show wornRod, wornSailor;
import '../game/flag_painter.dart';
import '../lang.dart';
import '../ui/theme.dart' show shortNumber;
import 'online.dart';
import 'player.dart';
import 'push.dart';

/// Un membre de l'équipage.
class Mate {
  Mate(Map<String, dynamic> j)
      : name = j['name'] as String? ?? '?',
        me = j['me'] == true,
        chief = j['chief'] == true,
        points = _whole(j['points']),
        character = wornSailor(_map(j['look'])['k'], _map(j['look'])['p']),
        boat = _map(j['look'])['k'] is String ? _map(j['look'])['k'] as String : 'classique',
        rod = wornRod(_map(j['look'])['d'], _map(j['look'])['k'], _map(j['look'])['p']),
        level = _whole(_map(j['look'])['n']),
        online = j['state'] is Map,
        doing = MateDoing.values.where((d) => d.name == _map(j['state'])['k']).firstOrNull ?? MateDoing.home,
        depth = _whole(_map(j['state'])['d']),
        what = _map(j['state'])['w'] is String ? _map(j['state'])['w'] as String : '',
        salon = _map(j['state'])['r'] is String ? _map(j['state'])['r'] as String : null,
        seen = (j['seen'] as num?)?.toInt(),
        depths = _depths(_map(j['look'])['b'], j['best']);

  /// Son marin, son bateau et sa canne (noms de skins).
  final String name, character, boat, rod;
  final bool me, chief, online;
  final int points, level;
  final int? seen;
  final MateDoing doing;

  /// Profondeur en mètres (plongée), ou niveau (coop).
  final int depth;

  /// Le salon où il est (le nom qui permet de l'y rejoindre), même pendant qu'il plonge.
  final String? salon;

  /// Le nom par lequel on rejoint son groupe.
  String get groupHost => salon ?? (doing == MateDoing.coop ? coopHost : name);

  /// Menu ouvert, boss affronté ; en coop, « nombre de joueurs:chef du groupe ».
  final String what;
  int get coopCount => doing == MateDoing.coop ? int.tryParse(what.split(':').first) ?? 1 : 0;
  String get coopHost => what.contains(':') ? what.substring(what.indexOf(':') + 1) : name;

  /// Son record de profondeur dans chaque monde, en mètres. Un jeu pas à jour ne donne que celui du premier.
  final List<int> depths;
  static List<int> _depths(Object? all, Object? first) => all is List ? [for (final d in all.take(4)) _whole(d)] : [_whole(first)];
  int depthIn(int world) => world < depths.length ? depths[world] : 0;

  static Map<String, dynamic> _map(Object? v) => v is Map<String, dynamic> ? v : const {};
  static int _whole(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
}

/// Dans [Crew.signs] : un coup de pouce reçu, dont le texte est déjà écrit à la place du pseudo.
const boostSign = -1;

/// « +12k or et +300 écailles ».
String boostGains(Map<String, num> g) =>
    tr('+${shortNumber(g['coin'] ?? 0)} or et +${shortNumber(g['scale'] ?? 0)} écailles', '+${shortNumber(g['coin'] ?? 0)} gold and +${shortNumber(g['scale'] ?? 0)} scales');

typedef CrewInvite = ({String id, String name, String by, int level});

/// Un équipage du jeu, tel que tout le monde peut le consulter. [join] : entrée libre ; [apply] : sur candidature.
typedef ListedCrew = ({String id, String name, int level, int max, int online, bool join, bool apply, bool applied, bool mine, int trophies, CrewFlag? flag, List<Mate> members});

/// Un pêcheur dans l'Abordage, aujourd'hui.
typedef WarPlayer = ({String name, bool me, String character, int score, int bosses});

/// La semaine passée, pour qui y a joué.
typedef WarEnd = ({int week, bool won, int mine, int theirs, int played, String? rival});

/// L'Abordage de la semaine vu du serveur. [rival] nul : l'équipage fantôme. [mine] et [theirs] : les points de
/// chaque jour depuis lundi.
typedef War = ({
  int day,
  String? rival,
  CrewFlag? rivalFlag,
  List<int> mine,
  List<int> theirs,
  List<WarPlayer> players,
  List<WarPlayer> rivals,
  List<({List<WarPlayer> players, List<WarPlayer> rivals})> days,
  int trophies,
  WarEnd? last,
});

/// Le groupe de coop de l'équipage, tel que le serveur le voit : les places prises, et s'il est en partie.
typedef CoopRoster = ({bool open, bool playing, List<(String, String, bool)> players});

/// Un appel à l'aide contre un boss (server/src/help.js).
class HelpCall {
  HelpCall(Map<String, dynamic> j)
      : by = j['by'] as String,
        mine = j['mine'] == true,
        message = (j['message'] as num).toInt(),
        boss = j['boss'] as String,
        world = (j['world'] as num).toInt(),
        apex = j['apex'] == true,
        until = DateTime.now().add(Duration(milliseconds: (j['left'] as num).toInt())),
        allies = [for (final a in (j['allies'] as List).cast<Map<String, dynamic>>()) (name: a['name'] as String, here: a['here'] == true)],
        launched = (j['launched'] as List?)?.cast<String>();

  /// Qui appelle ; [mine] : c'est moi.
  final String by;
  final bool mine;

  /// Son message dans la discussion de l'équipage.
  final int message;
  final String boss;
  final int world;
  final bool apex;
  final DateTime until;

  /// Ceux qui ont rejoint ; [here] : sur l'écran d'attente en ce moment.
  final List<({String name, bool here})> allies;

  /// Ceux que le combat a emmenés ; null tant qu'il n'est pas lancé.
  final List<String>? launched;
}

/// Un message du chat d'équipage.
typedef ChatLine = ({int id, String name, String text, int at, bool me});

/// L'équipage du joueur, vu du serveur. Tant que l'accueil vit, un échange toutes les 15 secondes dit ce que je fais
/// et ramène ce que font les autres. Sans compte ou sans réseau, rien ne change dans le jeu.
class Crew extends ChangeNotifier {
  Crew(this._online);
  static final Crew instance = Crew(Online.instance);

  final Online _online;
  Player? _player;
  Player? get player => _player;
  SharedPreferences? _prefs;
  static const _cacheKey = 'equipage_vu', _chatKey = 'equipage_chat_lu', _dmKey = 'equipage_prives_lus';

  String? name;
  int points = 0;
  CrewFlag? flag;

  /// Accès à l'équipage : 0 = fermé, 1 = ouvert, 2 = sur candidature.
  bool open = false;
  int access = 0;
  List<String> requests = const [];

  /// Qui occupe les places du cadre « Coop ».
  CoopRoster? coop;

  /// Le numéro du fanion gardé ici : le serveur ne le renvoie pas tant qu'il n'a pas changé.
  String? _flagId;
  List<Mate> mates = const [];
  List<SharedQuest> shared = const [];

  /// Semaines (cette semaine, la précédente) où l'équipage a sorti le géant avec mon aide.
  List<int> giants = const [];

  /// Le géant de la semaine, si le serveur le connaît.
  SharedQuest? get giant => shared.where((q) => q.kind == giantKind).firstOrNull;

  /// La semaine dont le butin attend, s'il y en a une.
  int? get giantDue => giants.where((w) => w > (_player?.crew.giantPaid ?? w)).firstOrNull;
  List<CrewInvite> invites = const [];

  /// Les appels à l'aide en cours dans l'équipage, le mien compris.
  List<HelpCall> helps = const [];

  /// Petits signes reçus, montrés un par un sur l'accueil.
  final List<(String, int)> signs = [];

  /// Invitations en coop : quand la dernière est arrivée, et quand j'y ai répondu.
  final Map<String, DateTime> _invited = {}, _answered = {};

  String? _caller;

  /// L'invitation en coop qui attend ma réponse (affichée par-dessus tout, voir AppLayer) et son heure d'arrivée.
  /// Sans réponse, elle reste tant que l'ami attend dans le cadre « Coop », et au moins trois minutes.
  (String, DateTime)? get coopInvite {
    final who = _caller, at = _invited[who];
    if (who == null || at == null) return null;
    final waiting = coop?.players.any((p) => p.$1 == who) ?? false;
    return waiting || DateTime.now().difference(at) < const Duration(minutes: 3) ? (who, at) : null;
  }

  /// Une invitation fermée, acceptée ou refusée ne revient pas : ses doublons sont jetés pendant une minute.
  void closeInvite(String who) {
    _answered[who] = DateTime.now();
    if (_caller != who) return;
    _caller = null;
    notifyListeners();
  }

  bool get joined => name != null;
  int get level => joined ? crewLevelOf(points).$1 : 0;
  bool get chief => mates.any((m) => m.me && m.chief);
  bool weekLocked = false;
  bool mutinyCan = false, mutinyVoted = false;
  int mutinyVotes = 0, mutinyNeeded = 1;
  int? mutinyLastSeen;
  Iterable<Mate> get others => mates.where((m) => !m.me);
  List<Mate> get aboard => [for (final m in others) if (m.online) m];

  Timer? _timer;
  bool _awake = false;

  /// Un battement toutes les [_pace] secondes au plus : le plan gratuit de Cloudflare compte chaque échange.
  static const _pace = Duration(seconds: 10);

  /// Battements passés depuis le dernier signe de vie, et depuis le dernier toucher de l'écran.
  int _waited = 0, _untouched = 0;
  void _touched(PointerEvent e) => _untouched = 0;

  /// Cinq minutes sans toucher l'écran : le jeu est posé quelque part.
  static const _idleAfter = 30;

  /// Combien de battements entre deux signes de vie. Avec quelqu'un à bord, chacun ; seul, un sur deux ;
  /// sans équipage, une fois par minute. Toujours moins que le délai après lequel le serveur me croit parti.
  int get _every {
    if (_online.serverDown.value) return 12;
    if (!joined) return 6;
    final watching = _doing == MateDoing.watch || salon != null;
    if (_untouched >= _idleAfter && !watching) return 4;
    return watching || aboard.isNotEmpty || (coop?.players.isNotEmpty ?? false) ? 1 : 2;
  }

  Future<void> start(Player p) async {
    _player?.removeListener(_syncReadFromPlayer);
    _player = p;
    final prefs = _prefs = await SharedPreferences.getInstance();
    _chatRead = prefs.getInt(_chatKey) ?? 0;
    try {
      final read = jsonDecode(prefs.getString(_dmKey) ?? '{}') as Map<String, dynamic>;
      _dmRead
        ..clear()
        ..addAll({for (final e in read.entries) e.key: (e.value as num).toInt()});
    } catch (_) {}
    _syncReadFromPlayer();
    if (_chatRead > p.chatRead) p.setChatRead(_chatRead);
    for (final e in _dmRead.entries) {
      if (e.value > (p.dmRead[e.key] ?? 0)) p.setChatRead(e.value, from: e.key);
    }
    p.addListener(_syncReadFromPlayer);
    try {
      // Le dernier équipage connu, sans personne à bord : l'écran n'est pas vide hors ligne.
      if (prefs.getString(_cacheKey) case final raw?) _fillCrew(jsonDecode(raw) as Map<String, dynamic>?, cached: true);
    } catch (_) {}
    _online.removeListener(_accountChanged);
    _online.addListener(_accountChanged);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
    wake();
  }

  /// Aligne les repères de lecture locaux avec ceux de la sauvegarde cloud (toujours le plus avancé).
  void _syncReadFromPlayer() {
    final p = _player;
    if (p == null) return;
    var changed = false;
    if (p.chatRead > _chatRead) {
      _chatRead = p.chatRead;
      _prefs?.setInt(_chatKey, _chatRead);
      changed = true;
    }
    var dmChanged = false;
    for (final e in p.dmRead.entries) {
      if (e.value > (_dmRead[e.key] ?? 0)) {
        _dmRead[e.key] = e.value;
        dmChanged = true;
      }
    }
    if (dmChanged) {
      _prefs?.setString(_dmKey, jsonEncode(_dmRead));
      changed = true;
    }
    if (changed) notifyListeners();
  }

  bool _signedIn = false;
  void _accountChanged() {
    if (_online.signedIn == _signedIn) return;
    _signedIn = _online.signedIn;
    if (_signedIn) {
      beat();
    } else {
      _forget();
    }
  }

  void _forget() {
    _fillCrew(null);
    invites = const [];
    helps = const [];
    mail = false;
    _chatIds = const [];
    _dms = const [];
    signs.clear();
    _caller = null;
    notifyListeners();
  }

  void wake() {
    if (_awake) return;
    _awake = true;
    _signedIn = _online.signedIn;
    beat();
    // Aussi sans équipage : c'est ce battement qui apporte les messages.
    _timer = Timer.periodic(_pace, (_) {
      _untouched++;
      if (++_waited >= _every) beat();
    });
  }

  /// L'appli passe derrière : les autres me voient partir tout de suite.
  void sleep() {
    if (!_awake) return;
    _awake = false;
    _timer?.cancel();
    _soon?.cancel();
    _soon = null;
    if (_online.signedIn && joined) unawaited(_ask('live', {'s': null}).then((_) {}, onError: (_) {}));
  }

  // --- Ce que je fais ---

  MateDoing _doing = MateDoing.home;
  String _what = '';
  int _depth = 0;

  void doing(MateDoing k, {String what = '', int depth = 0}) {
    final changed = k != _doing || what != _what;
    _doing = k;
    _what = what;
    _depth = depth;
    // Un changement se voit vite chez les autres, sans jamais envoyer en rafale.
    if (changed && joined && _awake) _soon ??= Timer(const Duration(seconds: 2), beat);
  }

  Timer? _soon;
  bool _busy = false;

  /// Le salon où je suis, et les autres qui y sont : leur demande de plonger avec moi est acceptée d'office,
  /// et mon direct s'ouvre pour eux sans attendre leur signe de vie.
  String? salon;
  List<String> salonMates = const [];

  Future<void> beat() async {
    _soon?.cancel();
    _soon = null;
    if (!_awake || _busy || _player == null || !_online.signedIn) return;
    _busy = true;
    _waited = 0;
    try {
      final state = !joined ? null : {'k': _doing.name, if (_what != '') 'w': _what, if (salon != null) 'r': salon, if (_depth > 0) 'd': _depth};
      // « g » : ce jeu sait recevoir les coffres offerts.
      final totals = joined ? _player!.crew.weekTotals() : null;
      final news = totals != null && jsonEncode(totals) != _sentTotals;
      // La journée de l'Abordage ne part que quand elle a changé.
      final war = joined ? _player!.crew.warDayDone : null;
      final fought = war != null && jsonEncode(war) != _sentWar;
      _read(await _ask('live', {'s': state, 'g': 2, if (news) 'w': totals, if (fought) 'war': war, if (_flagId != null) 'fid': _flagId}));
      if (news) _sentTotals = jsonEncode(totals);
      if (fought) _sentWar = jsonEncode(war);
      await _sendMissions();
      // Aussi sans équipage : les messages de Snibaw s'annoncent à tous.
      Push.crewed = joined;
      unawaited(Push.sync(_online));
      if (joined) unawaited(Push.keepFlag(crewFlag));
    } on OnlineError catch (_) {
      // Hors ligne : on garde ce qu'on sait, sans montrer personne à bord depuis trop longtemps.
      if (_seen != null && DateTime.now().difference(_seen!) > const Duration(minutes: 1) && aboard.isNotEmpty) {
        mates = [for (final m in mates) if (m.me) m];
        notifyListeners();
      }
    } finally {
      _busy = false;
    }
  }

  String? _sentTotals, _sentWar;
  DateTime? _seen;
  Future<Map<String, dynamic>> _ask(String what, Map<String, dynamic> body) => _online.call('POST', 'crew/$what', body);

  /// Un message ou un cadeau du développeur attend sur le serveur ; l'accueil va le chercher.
  bool mail = false;

  void _read(Map<String, dynamic> j) {
    _seen = DateTime.now();
    mail = j['mail'] == true;
    _fillCrew(j['crew'] as Map<String, dynamic>?);
    _chatIds = [for (final id in ((j['chat'] as Map<String, dynamic>?)?['ids'] as List? ?? const [])) (id as num).toInt()];
    _dms = [for (final d in (j['dm'] as List? ?? const []).cast<List<dynamic>>()) ((d[0] as num).toInt(), d[1] as String)];
    helps = [for (final h in (j['help'] as List? ?? const []).cast<Map<String, dynamic>>()) HelpCall(h)];
    invites = [
      for (final i in (j['invites'] as List? ?? const []).cast<Map<String, dynamic>>())
        (id: i['id'] as String, name: i['name'] as String, by: i['by'] as String, level: (i['level'] as num).toInt()),
    ];
    for (final s in (j['signs'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final kind = (s['kind'] as num).toInt();
      // Au-delà de la limite du jour, le coffre offert passe sans bruit.
      if (kind == crewGiftSign && _player!.coop.openGift() == null) continue;
      final who = s['name'] as String;
      if (kind == coopInviteSign) {
        final answered = _answered[who];
        if (answered != null && DateTime.now().difference(answered) < const Duration(minutes: 1)) continue;
        _invited[who] = DateTime.now();
        _caller = who;
        continue;
      }
      signs.add((who, kind));
    }
    boosted = j['boosted'] == true;
    for (final b in (j['boosts'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final (:place, :gains) = _player!.town.receiveBoost(b['what'] as String);
      final who = b['name'] as String;
      signs.add((
        place == null
            ? tr('$who a lâché une caisse : ${boostGains(gains)}', '$who dropped a crate: ${boostGains(gains)}')
            : tr('$who a donné un coup de pouce : ${place.label} avance', '$who lent a hand: ${place.label} is ahead'),
        boostSign,
      ));
    }
    // Missions déjà comptées par le serveur : plus rien à envoyer.
    if (joined) _player!.crew.queueDone();
    _player!.crew.toSend.removeAll((j['done'] as List? ?? const []).cast<String>());
    notifyListeners();
  }

  void _fillCrew(Map<String, dynamic>? c, {bool cached = false}) {
    // Équipage quitté ou changé : mes totaux sont à redonner.
    if (c?['name'] != name) _sentTotals = _sentWar = null;
    name = c?['name'] as String?;
    points = (c?['points'] as num? ?? 0).toInt();
    open = c?['open'] == true;
    access = (c?['access'] as num?)?.toInt() ?? (open ? 1 : 0);
    requests = [for (final r in (c?['requests'] as List? ?? const []).cast<Map<String, dynamic>>()) r['name'] as String];
    weekLocked = c?['weekLocked'] == true;
    final mut = c?['mutiny'] as Map<String, dynamic>?;
    mutinyCan = mut?['can'] == true;
    mutinyVoted = mut?['voted'] == true;
    mutinyVotes = (mut?['votes'] as num? ?? 0).toInt();
    mutinyNeeded = (mut?['needed'] as num? ?? 1).toInt();
    mutinyLastSeen = (mut?['lastSeen'] as num?)?.toInt();
    // Fanion inchangé : la réponse n'en porte que le numéro, on garde celui qu'on a (aussi pour le cache).
    if (c != null && !c.containsKey('flag') && c['flagId'] == _flagId) c['flag'] = flag?.wire;
    flag = c?['flag'] == null ? null : cleanFlag(c!['flag']);
    _flagId = c?['flagId'] as String?;
    crewFlag = flag ?? defaultFlag;
    crewFlying = flag != null;
    mates = [
      for (final m in (c?['members'] as List? ?? const []).cast<Map<String, dynamic>>()) Mate(cached ? ({...m}..remove('state')) : m),
    ];
    shared = [
      for (final q in (c?['shared'] as List? ?? const []).cast<Map<String, dynamic>>())
        (
          kind: q['kind'] as String,
          n: (q['n'] as num).toInt(),
          goal: (q['goal'] as num).toInt(),
          points: (q['points'] as num).toInt(),
          done: q['done'] == true,
          by: [for (final b in (q['by'] as List).cast<Map<String, dynamic>>()) (b['name'] as String, (b['n'] as num).toInt())],
        ),
    ];
    final group = cached ? null : c?['coop'] as Map<String, dynamic>?;
    coop = group == null
        ? null
        : (
            open: group['open'] == true,
            playing: group['playing'] == true,
            players: [for (final p in (group['players'] as List).cast<Map<String, dynamic>>()) (p['name'] as String, wornSailor(null, p['look']), p['asleep'] == true)],
          );
    giants = [for (final w in (c?['giants'] as List? ?? const [])) (w as num).toInt()];
    if (cached) return;
    _player?.crew.sync(level);
    final raw = c == null ? null : jsonEncode({...c}..remove('coop'));
    if (raw == null) {
      _prefs?.remove(_cacheKey);
    } else {
      _prefs?.setString(_cacheKey, raw);
    }
  }

  Future<void> _sendMissions() async {
    final mine = _player!.crew;
    if (!joined) return;
    for (final id in mine.toSend.toList()) {
      final [period, slot] = id.split('.');
      try {
        _read(await _ask('mission', {'period': period, 'slot': int.parse(slot)}));
      } on OnlineError catch (e) {
        // Trop vieille : elle ne comptera plus.
        if (e.status != 400) return;
      }
      mine.toSend.remove(id);
    }
  }

  // --- Actions, qui lancent [OnlineError] avec l'explication du serveur ---

  /// Les derniers messages des autres, et jusqu'où j'ai lu : le canal de tous, puis les messages privés.
  List<int> _chatIds = const [];
  int _chatRead = 0;
  List<(int, String)> _dms = const [];
  final Map<String, int> _dmRead = {};

  /// Jusqu'où j'ai lu la conversation avec [from] (null : le canal de tous).
  int chatReadOf(String? from) => from == null ? _chatRead : _dmRead[from] ?? 0;
  int unreadIn(String? from) => !joined
      ? 0
      : from == null
          ? _chatIds.where((id) => id > _chatRead).length
          : _dms.where((d) => d.$2 == from && d.$1 > (_dmRead[from] ?? 0)).length;
  int get chatUnread => !joined ? 0 : unreadIn(null) + _dms.where((d) => d.$1 > (_dmRead[d.$2] ?? 0) && others.any((m) => m.name == d.$2)).length;

  /// Mes repères de lecture des messages privés, à cet instant.
  Map<String, int> get dmReadMarks => Map.of(_dmRead);

  /// Les équipiers dans l'ordre de la discussion : ceux qui ont un message privé non lu (le plus récent devant),
  /// puis les connectés, puis les autres. [read] : les repères de lecture pris à l'ouverture, pour qu'un onglet
  /// ne change pas de place quand on le lit.
  List<Mate> chatOrder(Map<String, int> read) {
    final last = <String, int>{};
    for (final (id, name) in _dms) {
      last[name] = max(id, last[name] ?? 0);
    }
    int unread(Mate m) => (last[m.name] ?? 0) > (read[m.name] ?? 0) ? last[m.name]! : 0;
    return others.toList()
      ..sort((a, b) {
        var by = unread(b).compareTo(unread(a));
        if (by == 0) by = (b.online ? 1 : 0) - (a.online ? 1 : 0);
        if (by == 0) by = (last[b.name] ?? 0).compareTo(last[a.name] ?? 0);
        return by != 0 ? by : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  /// La discussion à ouvrir : celle qui a le message non lu le plus récent (null : le canal de tous).
  String? get newestUnread {
    if (!joined) return null;
    var newest = _chatIds.where((id) => id > _chatRead).fold<int>(0, max);
    String? from;
    for (final (id, name) in _dms) {
      // Un équipier parti n'a plus d'onglet.
      if (id > newest && id > (_dmRead[name] ?? 0) && others.any((m) => m.name == name)) {
        newest = id;
        from = name;
      }
    }
    return from;
  }

  void readChat(int id, {String? from}) {
    if (id <= chatReadOf(from)) return;
    if (from == null) {
      _chatRead = id;
      _prefs?.setInt(_chatKey, id);
    } else {
      _dmRead[from] = id;
      _prefs?.setString(_dmKey, jsonEncode(_dmRead));
    }
    _player?.setChatRead(id, from: from);
    notifyListeners();
  }

  /// Les messages après [after] ; [text] est envoyé d'abord. [to] : la conversation privée avec cet équipier.
  Future<({List<ChatLine> messages, List<String> blocked})> chat({int after = 0, String? text, String? to}) async {
    final j = await _ask('chat', {'after': after, 'text': ?text, 'to': ?to});
    return (
      messages: [
        for (final m in (j['messages'] as List).cast<Map<String, dynamic>>())
          (id: (m['id'] as num).toInt(), name: m['name'] as String, text: m['text'] as String, at: (m['at'] as num).toInt(), me: m['me'] == true),
      ],
      blocked: (j['blocked'] as List).cast<String>(),
    );
  }

  /// L'appel à l'aide : [body] suit server/src/help.js. Rend l'appel tel qu'il est maintenant, ou null.
  Future<HelpCall?> help(Map<String, dynamic> body) async {
    final j = (await _ask('help', body))['help'] as Map<String, dynamic>?;
    final call = j == null ? null : HelpCall(j);
    // Sans attendre le signe de vie : la discussion montre tout de suite ce qui vient de changer.
    final who = call?.by ?? body['by'] as String?;
    helps = [
      for (final h in helps)
        if (who == null ? !h.mine : h.by != who) h,
      if (call != null && call.launched == null) call,
    ];
    notifyListeners();
    return call;
  }

  Future<void> report(int id) async => _ask('report', {'id': id});
  Future<void> block(String name, bool on) async => _ask('block', {'name': name, 'on': on});

  Future<void> create(String name) async => _read(await _ask('create', {'name': name}));
  /// [swap] : quitte mon équipage actuel pour celui qui m'invite.
  Future<void> join(CrewInvite i, {bool swap = false}) async => _read(await _ask('join', {'id': i.id, if (swap) 'swap': true}));
  Future<void> decline(CrewInvite i) async => _read(await _ask('decline', {'id': i.id}));
  /// Les équipages ouverts qui ont de la place, pour un joueur sans équipage.
  Future<List<ListedCrew>> allCrews() async => [
        for (final c in ((await _ask('all', {}))['crews'] as List).cast<Map<String, dynamic>>())
          (
            id: c['id'] as String,
            name: c['name'] as String,
            level: (c['level'] as num).toInt(),
            max: (c['max'] as num).toInt(),
            online: (c['online'] as num).toInt(),
            join: c['join'] == true,
            apply: c['apply'] == true,
            applied: c['applied'] == true,
            mine: c['mine'] == true,
            trophies: (c['trophies'] as num? ?? 0).toInt(),
            flag: c['flag'] == null ? null : cleanFlag(c['flag']),
            members: [for (final m in (c['members'] as List).cast<Map<String, dynamic>>()) Mate(m)],
          ),
      ];
  /// L'Abordage de la semaine. Ma journée part d'abord, pour que le score montré soit à jour.
  Future<War> war() async {
    await beat();
    final j = await _ask('war', {});
    List<int> points(Object? v) => [for (final n in (v as List? ?? const [])) (n as num).toInt()];
    List<WarPlayer> players(Object? v) => [
          for (final m in (v as List? ?? const []).cast<Map<String, dynamic>>())
            (
              name: m['name'] as String,
              me: m['me'] == true,
              character: wornSailor((m['look'] as Map?)?['k'], (m['look'] as Map?)?['p']),
              score: (m['score'] as num).toInt(),
              bosses: (m['bosses'] as num).toInt(),
            ),
        ];
    final rival = j['rival'] as Map<String, dynamic>?, last = j['last'] as Map<String, dynamic>?;
    return (
      day: (j['day'] as num).toInt(),
      rival: rival?['name'] as String?,
      rivalFlag: rival?['flag'] == null ? null : cleanFlag(rival!['flag']),
      mine: points(j['mine']),
      theirs: points(j['theirs']),
      players: players(j['players']),
      rivals: players(j['rivals']),
      days: [
        for (final d in (j['days'] as List? ?? const []).cast<Map<String, dynamic>>())
          (players: players(d['players']), rivals: players(d['rivals'])),
      ],
      trophies: (j['trophies'] as num? ?? 0).toInt(),
      last: last == null
          ? null
          : (
              week: (last['week'] as num).toInt(),
              won: last['won'] == true,
              mine: (last['mine'] as num).toInt(),
              theirs: (last['theirs'] as num).toInt(),
              played: (last['played'] as num).toInt(),
              rival: last['rival'] as String?,
            ),
    );
  }

  Future<void> walkIn(ListedCrew c) async => _read(await _ask('walkin', {'id': c.id}));
  Future<void> applyToCrew(ListedCrew c) async => _ask('apply', {'id': c.id});
  Future<void> handleRequest(String name, bool accept) async => _read(await _ask('request', {'name': name, 'accept': accept}));
  Future<void> setOpen(bool open) async => _read(await _ask('open', {'open': open}));
  Future<void> setAccess(int mode) async => _read(await _ask('open', {'access': mode}));

  /// Le lien d'invitation de l'équipage, à envoyer à un ami, et sa date de fin.
  Future<({Uri url, DateTime until})> link() async {
    final j = await _ask('link', {});
    return (url: Online.address.replace(queryParameters: {'equipage': j['code'] as String}), until: DateTime.fromMillisecondsSinceEpoch((j['until'] as num).toInt()));
  }

  Future<void> unlink() async => _ask('unlink', {});

  /// Ce qu'un lien reçu propose. Lance [OnlineError] (404 : il ne marche plus).
  Future<({String name, String by, int level, bool full})> peek(String code) async {
    final j = await _online.call('GET', 'invite?code=${Uri.encodeQueryComponent(code)}');
    return (name: j['name'] as String, by: j['by'] as String, level: (j['level'] as num).toInt(), full: j['full'] == true);
  }

  /// Entre par un lien ; [swap] : quitte mon équipage actuel.
  Future<void> enter(String code, {bool swap = false}) async => _read(await _ask('enter', {'code': code, if (swap) 'swap': true}));
  /// J'ai déjà donné mon coup de pouce aujourd'hui.
  bool boosted = false;

  /// Coup de pouce chez un équipier ([what] : « caisse » ou le nom d'un lieu). Renvoie ce que j'y gagne.
  Future<Map<String, num>> boost(String name, String what) async {
    await _ask('boost', {'name': name, 'what': what});
    boosted = true;
    final thanks = _player!.town.thankBoost();
    notifyListeners();
    return thanks;
  }

  Future<void> leave() async => _read(await _ask('leave', {}));
  Future<void> kick(Mate m) async => _read(await _ask('kick', {'name': m.name}));
  Future<Map<String, dynamic>> mutiny() async {
    final res = await _ask('mutiny', {});
    await beat();
    return res;
  }
  Future<void> design(CrewFlag flag) async => _read(await _ask('flag', {'flag': flag.wire}));

  /// Signale le fanion dessiné de mon équipage, ou de celui du joueur [name].
  Future<void> reportFlag([String? name]) async => _ask('report-flag', {'name': ?name});
  /// [crew] : l'équipage où le joueur invité se trouve déjà, sinon null.
  Future<({String name, String? crew})> invite(String name) async {
    final j = await _ask('invite', {'name': name});
    return (name: j['name'] as String, crew: j['crew'] as String?);
  }
  /// Faux : une invitation envoyée à quelqu'un dont le téléphone ne peut pas être prévenu.
  Future<bool> sign(Mate m, int kind) async => (await _ask('sign', {'name': m.name, 'kind': kind}))['push'] != false;

  /// L'état de l'équipage à l'instant, au démarrage du jeu compris : attend le signe de vie déjà parti.
  Future<void> refresh() async {
    for (var i = 0; i < 40 && (!_awake || _busy); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    await beat();
  }

  /// Carte « Trésor partagé » : offre un petit coffre à un équipier connecté. Son nom, ou null si rien ne part.
  String? shareChest(int perDay, Random rng) {
    final there = aboard;
    if (perDay <= 0 || there.isEmpty || _player == null || !_player!.coop.takeGift(perDay)) return null;
    final m = there[rng.nextInt(there.length)];
    unawaited(sign(m, crewGiftSign).then((_) {}, onError: (Object _) {}));
    return m.name;
  }

  @visibleForTesting
  void debugShow(Player p, Map<String, dynamic> answer) {
    _player = p;
    _read(answer);
  }
}
