import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart' show GZipEncoder;
import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../game/boat_painter.dart' show wornSailor;
import '../lang.dart';
import 'boards.dart';
import 'firsts.dart';
import 'visit.dart';
import 'player.dart';
import 'profile.dart';
import 'updates.dart';

/// La partie en ligne, telle que le serveur la décrit.
class OnlineSave {
  OnlineSave(Map<String, dynamic> j)
      : rev = (j['rev'] as num).toInt(),
        fmt = (j['fmt'] as num? ?? 0).toInt(),
        at = DateTime.fromMillisecondsSinceEpoch((j['at'] as num? ?? 0).toInt()),
        device = j['device'] as String? ?? '',
        level = (j['level'] as num? ?? 0).toInt(),
        gold = (j['gold'] as num? ?? 0).toInt(),
        ascensions = (j['ascensions'] as num? ?? 0).toInt(),
        push = j['push'] as String? ?? '',
        data = j['data'] as String?;

  final int rev, fmt, level, gold, ascensions;
  final DateTime at;
  final String device, push;

  /// Vide quand cet appareil a déjà cette version.
  final String? data;
}

/// Ce que le joueur lit quand le serveur est en panne (ou la limite quotidienne de Cloudflare atteinte).
String get serverDownText => tr('Le serveur a un problème, mais ça revient bientôt ! Tu peux continuer à jouer.',
    'The server is having a problem, but it will be back soon! You can keep playing.');

/// Un message du développeur, avec des ressources en cadeau ou non.
class Gift {
  Gift(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        gold = (j['gold'] as num).toDouble(),
        scales = (j['scales'] as num).toInt(),
        pearls = (j['pearls'] as num).toInt(),
        nacre = (j['nacre'] as num).toInt(),
        message = j['message'] as String;

  final int id, scales, pearls, nacre;
  final double gold;
  final String message;
  Map<String, dynamic> toJson() => {'id': id, 'gold': gold, 'scales': scales, 'pearls': pearls, 'nacre': nacre, 'message': message};
  bool get hasResources => gold > 0 || scales > 0 || pearls > 0 || nacre > 0;
}

class OnlineError implements Exception {
  const OnlineError(this.status, this.message, [this.body = const {}]);
  final int status;
  final String message;
  final Map<String, dynamic> body;
  @override
  String toString() => message;
}

/// Compte Fishing Evolved : la même partie sur tous les appareils, et notre classement.
/// Tout est facultatif : sans compte ou sans réseau, le jeu marche comme avant.
///
/// Chaque partie envoyée porte un numéro. Un appareil ne remplace la partie en ligne que s'il partait
/// de la dernière ; sinon le joueur choisit, et la partie écartée est gardée dans les réglages.
class Online extends ChangeNotifier implements BoardSource {
  Online({http.Client? client, Uri? server})
      : _client = client ?? http.Client(),
        _server = server ?? _defaultServer;

  static final Online instance = Online();

  /// Sur le web, le serveur est l'adresse même du jeu.
  static const _address = String.fromEnvironment('SERVER', defaultValue: 'https://snibawfishing.pages.dev/');
  static final Uri _defaultServer = kIsWeb ? Uri.base.resolve('/') : Uri.parse(_address);
  static Uri get address => _defaultServer;
  static bool get enabled => kIsWeb || _address != '';

  static const _accountKey = 'online_compte';
  static const _baseKey = 'online_base';
  static const _dirtyKey = 'online_a_envoyer';
  static const _pushKey = 'online_dernier_envoi';
  static const _boardsKey = 'online_classements';
  static const _googleKey = 'online_google';
  /// Les exploits déjà envoyés au serveur, ceux à annoncer, et ceux déjà annoncés.
  static const _sentKey = 'online_premiers', _wonKey = 'online_premiers_a_annoncer', _toldKey = 'online_premiers_annonces';

  /// Réponse de Google, déposée par web/connexion.html (même nom là-bas).
  static const googleReturnKey = 'online_google_retour';

  final http.Client _client;
  final Uri _server;
  late SharedPreferences _prefs;
  Player? _player;

  String? _token, _code;
  @override
  String? playerName;

  /// Le code secret, pour jouer sur un autre appareil. Gardé sur celui-ci pour pouvoir le relire.
  /// Inconnu quand on est entré avec Google.
  String? get code => _code;
  @override
  bool get signedIn => _token != null;

  /// Pour le direct, qui ne passe pas par [call].
  String? get token => _token;

  /// Compte relié à Google : il se retrouve sur tout appareil, sans code.
  bool google = false;

  /// Compte marqué « testeur » par le serveur : il peut essayer tous les boss depuis les réglages.
  bool tester = false;

  /// Version en ligne dont part la partie de cet appareil.
  int _base = 0;
  bool _dirty = false;

  /// Compte les changements : ceux arrivés pendant un envoi restent à envoyer.
  int _edits = 0;
  bool _importing = false;
  Timer? _timer;
  Future<void>? _syncing;

  DateTime? lastSync;
  String? lastError;

  /// La partie en ligne vient d'une version du jeu plus récente : rien n'est lu ni envoyé.
  bool tooOld = false;

  /// La partie a avancé ici ET ailleurs : l'accueil demande laquelle garder.
  OnlineSave? conflict;

  static String get deviceName => kIsWeb
      ? switch (defaultTargetPlatform) {
          TargetPlatform.iOS => tr('iPhone ou iPad', 'iPhone or iPad'),
          TargetPlatform.android => tr('Navigateur Android', 'Android browser'),
          _ => tr('Ordinateur', 'Computer'),
        }
      : tr('Appli Android', 'Android app');

  // --- Échanges ---

  static const _zipAbove = 20000;

  Future<Map<String, dynamic>> _call(String method, String path, [Map<String, dynamic>? body]) async {
    final req = http.Request(method, _server.resolve('/api/$path'));
    // Le serveur répond ses messages dans cette langue.
    req.headers['accept-language'] = Lang.code;
    final token = _token;
    if (token != null) req.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
      // Une grosse partie (jusqu'à 280 Ko) part compressée, environ dix fois plus petite (server/src/http.js).
      if (req.bodyBytes.length > _zipAbove) req.bodyBytes = const GZipEncoder().encodeBytes(req.bodyBytes, level: 1);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req)).timeout(const Duration(seconds: 15));
    } catch (_) {
      online = false;
      throw OnlineError(0, tr('Pas de connexion au serveur.', 'Can\'t connect to the server.'));
    }
    online = true;
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // Une page d'erreur de Cloudflare à la place de la réponse : limite atteinte ou panne.
      serverDown.value = true;
      throw OnlineError(res.statusCode, serverDownText);
    }
    serverDown.value = res.statusCode >= 500;
    if (serverDown.value) throw OnlineError(res.statusCode, serverDownText, j);
    if (res.statusCode >= 300) throw OnlineError(res.statusCode, j['error'] as String? ?? tr('Le serveur a refusé.', 'The server refused.'), j);
    return j;
  }

  /// Le serveur répond par une erreur. Les échanges automatiques s'espacent jusqu'à ce qu'il revienne.
  final ValueNotifier<bool> serverDown = ValueNotifier(false);

  /// Échange libre avec le serveur (équipage, profils). Lance [OnlineError].
  Future<Map<String, dynamic>> call(String method, String path, [Map<String, dynamic>? body]) => _call(method, path, body);

  // --- Compte ---

  /// Au démarrage, avant l'accueil : la partie jouée ailleurs est déjà là quand le jeu s'affiche.
  Future<void> start(Player player) async {
    if (!enabled) return;
    await attach(player);
    if (signedIn) await sync().timeout(const Duration(seconds: 4), onTimeout: () {});
  }

  @visibleForTesting
  Future<void> attach(Player player) async {
    _prefs = await SharedPreferences.getInstance();
    _player = player;
    try {
      final a = jsonDecode(_prefs.getString(_accountKey) ?? '{}') as Map<String, dynamic>;
      _token = a['token'] as String?;
      _code = a['code'] as String?;
      playerName = a['name'] as String?;
      google = a['google'] == true;
      tester = a['tester'] == true;
    } catch (_) {}
    _base = _prefs.getInt(_baseKey) ?? 0;
    _dirty = _prefs.getBool(_dirtyKey) ?? false;
    _readBoards();
    player.addListener(_onPlayerChanged);
  }

  Future<void> _writeAccount() =>
      _prefs.setString(_accountKey, jsonEncode({'token': _token, 'code': _code, 'name': playerName, 'google': google, 'tester': tester}));

  Future<void> _setBase(int rev) async {
    _base = rev;
    await _prefs.setInt(_baseKey, rev);
  }

  void _setDirty(bool on) {
    if (_dirty == on) return;
    _dirty = on;
    unawaited(_prefs.setBool(_dirtyKey, on));
  }

  /// Nouveau compte : la partie de cet appareil devient la partie en ligne.
  Future<void> register(String name) async {
    final j = await _call('POST', 'register', {'name': name, 'device': deviceName});
    _code = j['code'] as String;
    await _signIn(j);
  }

  /// Compte existant, avec son code secret.
  Future<void> login(String code) async {
    final j = await _call('POST', 'login', {'code': code, 'device': deviceName});
    _code = code.toUpperCase().replaceAll(RegExp('[^0-9A-Z]'), '').replaceAllMapped(RegExp('.{4}(?=.)'), (m) => '${m[0]}-');
    await _signIn(j);
  }

  Future<void> _signIn(Map<String, dynamic> j) async {
    _token = j['token'] as String;
    playerName = j['name'] as String;
    google = j['google'] == true;
    tooOld = false;
    conflict = null;
    lastError = null;
    await _prefs.remove(_pushKey);
    await _prefs.remove(_sentKey);
    await _setBase(0);
    // Une partie toute neuve ne mérite pas de question : celle du compte prend sa place.
    _setDirty(_hasProgress);
    await _writeAccount();
    notifyListeners();
    await sync();
    unawaited(refreshBoards());
  }

  // --- Google ---

  static String _random(int length) {
    const letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return [for (var i = 0; i < length; i++) letters[rng.nextInt(letters.length)]].join();
  }

  /// Adresse à ouvrir pour se connecter avec Google. Le secret reste sur cet appareil, Google n'en voit que l'empreinte.
  Future<Uri> googleStart() async {
    final secret = _random(50), state = '${kIsWeb ? 'web' : 'app'}-${_random(30)}';
    await _prefs.setString(_googleKey, jsonEncode({'secret': secret, 'state': state}));
    return _server.resolve('/api/google').replace(queryParameters: {'nonce': '${sha256.convert(utf8.encode(secret))}', 'state': state});
  }

  /// Sur le navigateur, le jeu redémarre au retour de Google : la réponse l'attend ici, une seule fois.
  Future<Map<String, String>?> takeGoogleReturn() async {
    final raw = _prefs.getString(googleReturnKey);
    if (raw == null) return null;
    await _prefs.remove(googleReturnKey);
    return Uri.splitQueryString(raw);
  }

  /// Réponse de Google. Relie le compte ouvert ici, ou retrouve celui du joueur.
  /// Renvoie false si ce compte Google n'a encore aucune partie : il faut alors un pseudo ([name]).
  Future<bool> googleFinish(Map<String, String> answer, {String? name}) async {
    final asked = jsonDecode(_prefs.getString(_googleKey) ?? '{}') as Map<String, dynamic>;
    if (asked['state'] == null || answer['state'] != asked['state']) {
      throw OnlineError(400, tr('Cette connexion a expiré. Recommence.', 'This sign-in has expired. Try again.'));
    }
    final token = answer['id_token'];
    if (token == null) throw OnlineError(400, tr('Connexion Google annulée.', 'Google sign-in canceled.'));
    final linking = signedIn;
    final j = await _call('POST', 'google', {'secret': asked['secret'], 'idToken': token, 'name': ?name, 'device': deviceName});
    if (j['unknown'] == true) return false;
    await _prefs.remove(_googleKey);
    if (linking) {
      google = true;
      await _writeAccount();
      notifyListeners();
      return true;
    }
    _code = j['code'] as String?;
    await _signIn(j);
    return true;
  }

  Future<void> googleUnlink() async {
    await _call('DELETE', 'google');
    google = false;
    await _writeAccount();
    notifyListeners();
  }

  /// Nouveau code secret : l'ancien ne marche plus.
  Future<void> renewCode() async {
    _code = (await _call('POST', 'code', {}))['code'] as String;
    await _writeAccount();
    notifyListeners();
  }

  bool get _hasProgress => _player!.dives > 0 || _player!.xp > 0 || _player!.ascensions > 0;

  Future<void> rename(String name) async {
    playerName = (await _call('POST', 'rename', {'name': name}))['name'] as String;
    await _writeAccount();
    notifyListeners();
    unawaited(refreshBoards());
  }

  /// La partie reste sur cet appareil ; elle n'est simplement plus envoyée.
  Future<void> logout() async {
    if (_dirty) await sync();
    try {
      await _call('POST', 'logout', {});
    } on OnlineError catch (_) {}
    await _forget();
  }

  Future<void> deleteAccount() async {
    await _call('DELETE', 'account');
    await _forget();
  }

  Future<void> _forget() async {
    _timer?.cancel();
    _timer = null;
    _token = _code = playerName = _sentProfile = null;
    google = tester = false;
    conflict = null;
    tooOld = false;
    lastSync = null;
    boardRows.clear();
    boardRank.clear();
    firsts.clear();
    boardsAt = null;
    _setDirty(false);
    await _setBase(0);
    for (final k in [_accountKey, _pushKey, _boardsKey, _googleKey, googleReturnKey, _sentKey, _wonKey, _toldKey]) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // --- Partie ---

  void _onPlayerChanged() {
    if (!signedIn || _importing) return;
    _edits++;
    _setDirty(true);
    _later();
  }

  /// Une minute entre deux envois pendant qu'on joue ; quitter l'appli envoie tout de suite ([flush]).
  void _later([Duration wait = const Duration(seconds: 60)]) {
    _timer ??= Timer(wait, () {
      _timer = null;
      sync();
    });
  }

  /// L'appli passe en arrière-plan, ou une plongée se termine : ce qui a changé part tout de suite.
  void flush() {
    if (_dirty) sync();
  }

  /// Récupère la partie jouée ailleurs, puis envoie celle d'ici si elle a changé. Une seule fois à la fois.
  Future<void> sync() {
    if (!signedIn || conflict != null) return Future.value();
    return _syncing ??= _sync().whenComplete(() {
      _syncing = null;
      notifyListeners();
    });
  }

  static const _giftsKey = 'gifts_to_show', _giftsDoneKey = 'gifts_done';

  /// Les cadeaux crédités mais pas encore affichés : gardés sur l'appareil, rien ne les perd avant l'écran.
  List<Gift> get waitingGifts {
    try {
      return [for (final g in jsonDecode(_prefs.getString(_giftsKey) ?? '[]') as List) Gift(g as Map<String, dynamic>)];
    } catch (_) {
      return [];
    }
  }

  /// Prend les cadeaux du serveur et rend tous ceux qui restent à afficher. Le serveur les redonne à cet appareil
  /// jusqu'à [giftSeen] ; chacun n'est crédité qu'une fois. La partie est d'abord mise à jour avec celle en ligne,
  /// pour que le cadeau s'ajoute à la bonne.
  Future<List<Gift>> claimGifts() async {
    if (!signedIn) return waitingGifts;
    if (conflict == null && !tooOld) await sync();
    final player = _player;
    if (!signedIn || player == null) return waitingGifts;
    // Partie en ligne pas à jour : un cadeau risquerait de se perdre, mais un message seul passe quand même.
    final messages = conflict != null || tooOld || lastError != null;
    try {
      final j = await _call('POST', 'gifts/claim', {'ack': true, 'messages': messages});
      final waiting = waitingGifts, done = _prefs.getStringList(_giftsDoneKey) ?? const [];
      final known = {for (final g in waiting) g.id};
      var added = false;
      final again = <int>[];
      for (final g in [for (final g in j['gifts'] as List) Gift(g as Map<String, dynamic>)]) {
        if (done.contains('${g.id}')) {
          // Déjà vu, mais la confirmation s'était perdue.
          again.add(g.id);
        } else if (!known.contains(g.id)) {
          if (g.hasResources) player.receiveGift(gold: g.gold, scales: g.scales, pearls: g.pearls, nacre: g.nacre);
          waiting.add(g);
          added = true;
        }
      }
      if (added) {
        await _prefs.setString(_giftsKey, jsonEncode(waiting));
        await player.flushSave();
        unawaited(sync());
      }
      if (again.isNotEmpty) await _confirmGifts(again);
    } on OnlineError catch (_) {}
    return waitingGifts;
  }

  /// Le message a été affiché et fermé : il ne reviendra plus.
  Future<void> giftSeen(Gift gift) async {
    final done = [...?_prefs.getStringList(_giftsDoneKey), '${gift.id}'];
    await _prefs.setStringList(_giftsDoneKey, done.length > 100 ? done.sublist(done.length - 100) : done);
    await _prefs.setString(_giftsKey, jsonEncode([for (final g in waitingGifts) if (g.id != gift.id) g]));
    await _confirmGifts([gift.id]);
  }

  Future<void> _confirmGifts(List<int> ids) async {
    if (!signedIn) return;
    try {
      await _call('POST', 'gifts/seen', {'ids': ids});
    } on OnlineError catch (_) {
      // Le serveur les redonnera : la confirmation repartira.
    }
  }

  Future<void> _sync() async {
    try {
      final j = await _call('GET', 'save?since=$_base');
      if ((j['google'] is bool && j['google'] != google) || (j['tester'] == true) != tester) {
        // Relié, délié ou marqué testeur depuis la dernière fois.
        google = j['google'] as bool? ?? google;
        tester = j['tester'] == true;
        await _writeAccount();
      }
      final remote = OnlineSave(j);
      // Pendant une plongée, la partie ne doit pas changer sous les pieds du joueur.
      if (remote.rev != _base && !await _receive(remote)) return;
      _player!.keepAbyss((j['bubbles'] as num? ?? 0).toInt());
      // Le compte du développeur a « Le numéro un » d'office.
      if (j['champion'] == true) _player!.keepFirstPlace();
      if (_dirty) await _send();
      lastSync = DateTime.now();
      lastError = null;
    } on OnlineError catch (e) {
      lastError = e.message;
      switch (e.status) {
        case 401:
          // Compte supprimé ou appareil déconnecté : la partie d'ici reste intacte.
          await _forget();
          lastError = e.message;
        case 409:
          // Un autre appareil vient d'écrire : on relit tout de suite.
          _later(const Duration(seconds: 1));
        case 426:
          tooOld = true;
        default:
          if (_dirty) _later(Duration(minutes: serverDown.value ? 5 : 1));
      }
    }
  }

  /// Une autre version est en ligne. Renvoie true si on peut continuer.
  Future<bool> _receive(OnlineSave remote) async {
    if (remote.rev == 0) {
      // Rien en ligne : la partie d'ici est la première.
      await _setBase(0);
      _setDirty(true);
      return true;
    }
    if (remote.push.isNotEmpty && remote.push == _prefs.getString(_pushKey)) {
      // C'est notre propre envoi, dont la réponse s'était perdue.
      await _setBase(remote.rev);
      return true;
    }
    if (remote.fmt > Player.saveFormat) {
      tooOld = true;
      return false;
    }
    if (Updates.diving) {
      _later();
      return false;
    }
    if (_dirty) {
      conflict = remote;
      return false;
    }
    return _import(remote);
  }

  Future<bool> _import(OnlineSave remote) async {
    _importing = true;
    try {
      final data = remote.data;
      if (data == null || !await _player!.importSave(data)) {
        lastError = tr('La partie en ligne est illisible.', 'The online save can\'t be read.');
        return false;
      }
    } finally {
      _importing = false;
    }
    await _setBase(remote.rev);
    _setDirty(false);
    return true;
  }

  String? _sentProfile;

  Future<void> _send() async {
    final p = _player!;
    final push = _random(20);
    await _prefs.setString(_pushKey, push);
    // Le profil est plus gros que le reste : il ne part que s'il a changé.
    final profile = jsonEncode([Profile.look(p), Profile.data(p)]);
    // Les exploits partent avec la partie, une seule fois chacun : aucun appel de plus.
    final sent = _prefs.getStringList(_sentKey) ?? const [];
    final claims = [for (final k in firstClaims(p)) if (!sent.contains(k)) k];
    final body = {
      if (claims.isNotEmpty) 'firsts': claims,
      'base': _base,
      'fmt': Player.saveFormat,
      'level': p.level,
      'gold': p.totalGoldEarned,
      'ascensions': p.ascensions,
      'push': push,
      'data': p.exportSave(),
      'scores': scoresOf(p),
      'town': TownView.of(p),
      if (profile != _sentProfile) 'profile': {'look': Profile.look(p), 'data': Profile.data(p)},
    };
    final edits = _edits;
    final j = await _call('PUT', 'save', body);
    await _setBase((j['rev'] as num).toInt());
    _sentProfile = profile;
    final won = j['firsts'];
    if (won is List) {
      if (claims.isNotEmpty) await _prefs.setStringList(_sentKey, [...sent, ...claims]);
      if (won.isNotEmpty) {
        await _announce(won.cast<String>());
        // Le classement doit montrer mon nom.
        boardsAt = null;
      }
    }
    // Effacé seulement une fois la réponse reçue : une appli fermée en plein envoi n'oublie rien.
    if (_edits == edits) {
      _setDirty(false);
    } else {
      _later();
    }
  }

  /// Les exploits que ce joueur vient de décrocher, à lui annoncer à l'accueil.
  List<String> get wonFirsts => _player == null ? const [] : _prefs.getStringList(_wonKey) ?? const [];

  Future<void> _announce(List<String> keys) async {
    final told = _prefs.getStringList(_toldKey) ?? const [];
    final fresh = [for (final k in keys) if (!told.contains(k)) k];
    if (fresh.isEmpty) return;
    await _prefs.setStringList(_toldKey, [...told, ...fresh]);
    await _prefs.setStringList(_wonKey, [...wonFirsts, ...fresh]);
  }

  Future<void> firstsSeen() => _prefs.remove(_wonKey);

  /// Les records du joueur.
  static Map<String, num> scoresOf(Player p) => {
        'rank_gold': p.maxGoldHeld,
        'rank_depth': p.bestDepthAll.round(),
        'rank_dive': p.bestDiveGold,
        'rank_species': p.speciesAndVariants,
        'rank_size': p.biggestFishCm.round(),
        'rank_combo_v2': p.comboBoardBest,
        'ascension': p.ascensions,
        'rank_level': p.bestAscensionLevel > p.level ? p.bestAscensionLevel : p.level,
        'rank_boss': p.uniqueBossesScore,
        'rank_gauntlet_v2': p.gauntletBoardScore,
        'rank_worlds': p.unlockedWorldsScore,
        'rank_bubble': p.abyssBubbles,
      };

  /// Réponse du joueur. La partie écartée reste récupérable dans les réglages.
  Future<void> resolve({required bool takeOnline}) async {
    final remote = conflict;
    if (remote == null) return;
    final aside = takeOnline ? _player!.exportSave() : remote.data;
    if (aside != null) await _prefs.setString(Player.refusedKey, aside);
    conflict = null;
    if (takeOnline) {
      await _import(remote);
    } else {
      await _setBase(remote.rev);
      _setDirty(true);
    }
    notifyListeners();
    await sync();
  }

  // --- Visites ---

  /// Le port d'un autre joueur. Lance [OnlineError] s'il est fermé ou sans réseau.
  Future<TownView> visit(String name) async => TownView.read((await _call('GET', 'town?name=${Uri.encodeQueryComponent(name)}'))['town'] as Map<String, dynamic>);

  /// Le profil d'un joueur. Lance [OnlineError] s'il n'en a pas encore ou sans réseau.
  Future<PlayerPage> page(String name) async {
    final j = await _call('GET', 'profile?name=${Uri.encodeQueryComponent(name)}');
    final c = j['crew'] as Map<String, dynamic>?;
    return PlayerPage(j['name'] as String, Profile.read(j['data'] as Map<String, dynamic>),
        port: j['port'] == true, lastSeen: (j['lastSeen'] as num?)?.toInt(), crew: c?['name'] as String?, crewLevel: (c?['level'] as num? ?? 0).toInt(), crewFlag: c?['flag']);
  }

  // --- Classements ---

  @override
  final Map<String, List<BoardRow>> boardRows = {};
  @override
  final Map<String, int> boardRank = {};
  @override
  DateTime? boardsAt;
  @override
  bool online = true;
  @override
  String? focus;
  Future<void>? _refreshing;

  @override
  String? get myPhoto => null;
  @override
  String? photoOf(BoardRow r) => null;
  @override
  bool boardLoading(String board) => _refreshing != null;

  @override
  void openBoards(String visible) {
    final at = boardsAt;
    if (at == null || DateTime.now().difference(at).inSeconds >= 60) refreshBoards();
  }

  @override
  Future<void> refreshBoards() => _refreshing ??= _loadBoards().whenComplete(() {
        _refreshing = null;
        notifyListeners();
      });

  /// Le marin montré par un joueur du classement ; rien si le serveur ne le connaît pas.
  static String? _faceOf(Object? look) => look is Map ? wornSailor(look['k'], look['p']) : null;

  Future<void> submitWeekly(int score) async {
    if (!enabled || !signedIn || score <= 0) return;
    try {
      await _call('POST', 'weekly', {'score': score});
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> fetchWeeklyBoard() async {
    if (!enabled) return null;
    try {
      return await _call('GET', 'weekly');
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadBoards() async {
    // Les records d'ici d'abord, pour se voir à la bonne place.
    if (_dirty) await sync();
    try {
      final j = await _call('GET', 'boards');
      _fillBoards(j['boards'] as Map<String, dynamic>);
      _fillFirsts(j['firsts']);
      boardsAt = DateTime.now();
      if (boardRows.values.any((rows) => rows.isNotEmpty && rows.first.me)) _player?.keepFirstPlace();
      unawaited(_prefs.setString(_boardsKey, jsonEncode({'at': boardsAt!.millisecondsSinceEpoch, 'boards': j['boards'], 'firsts': j['firsts']})));
      // Un premier d'équipage n'est envoyé par aucun jeu : on l'apprend ici.
      await _announce([for (final e in firsts.entries) if (e.key.startsWith('war') && e.value.me) e.key]);
    } on OnlineError catch (_) {
      // Hors ligne : on garde le dernier classement connu.
    }
  }

  void _fillBoards(Map<String, dynamic> boards) {
    for (final MapEntry(key: board, value: b) in boards.entries) {
      final rows = ((b as Map<String, dynamic>)['rows'] as List).cast<Map<String, dynamic>>();
      boardRows[board] = [
        for (final (i, r) in rows.indexed)
          (rank: i + 1, name: r['name'] as String, raw: (r['value'] as num), me: r['me'] as bool, id: null, face: _faceOf(r['look'])),
      ];
      boardRank[board] = (b['rank'] as num).toInt();
    }
  }

  @override
  final Map<String, First> firsts = {};

  void _fillFirsts(Object? raw) {
    if (raw is! Map<String, dynamic>) return;
    firsts.clear();
    for (final MapEntry(:key, :value) in raw.entries) {
      final f = value as Map<String, dynamic>;
      firsts[key] = (
        names: (f['names'] as List).cast<String>(),
        crew: f['crew'] as String?,
        at: DateTime.fromMillisecondsSinceEpoch((f['at'] as num).toInt()),
        me: f['me'] == true,
      );
    }
  }

  void _readBoards() {
    try {
      final raw = _prefs.getString(_boardsKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _fillBoards(j['boards'] as Map<String, dynamic>);
      _fillFirsts(j['firsts']);
      boardsAt = DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt());
    } catch (_) {}
  }
}
