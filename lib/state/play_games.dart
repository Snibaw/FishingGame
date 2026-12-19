import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Socket;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:games_services/games_services.dart' as gs;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/achievements.dart';
import 'player.dart';

/// Une ligne de classement.
typedef BoardRow = ({int rank, String name, int raw, bool me, String? id});

/// Une sauvegarde trouvée dans le cloud Google, plus avancée que celle du téléphone.
class CloudSave {
  const CloudSave({required this.raw, required this.level, required this.totalGold, required this.savedAt});
  final String raw;
  final int level, totalGold, savedAt;
}

/// Google Play Jeux : connexion, classements mondiaux et sauvegarde dans le cloud.
/// Tout est facultatif : sans connexion (ou hors Android), le jeu marche comme avant.
class PlayGames extends ChangeNotifier {
  PlayGames._();
  static final PlayGames instance = PlayGames._();

  /// Identifiants des classements (Play Console, projet 385860946645).
  static const boards = {
    'rank_gold': 'CgkI1ZXruJ0LEAIQAQ',
    'rank_depth': 'CgkI1ZXruJ0LEAIQAg',
    'rank_dive': 'CgkI1ZXruJ0LEAIQAw',
    'rank_species': 'CgkI1ZXruJ0LEAIQBA',
    'rank_size': 'CgkI1ZXruJ0LEAIQBQ',
    'rank_combo': 'CgkI1ZXruJ0LEAIQBg',
    'ascension': 'CgkI1ZXruJ0LEAIQBw',
  };

  /// Succès Google Play : id du jeu (achievements.dart) vers id Play Console (CgkI...).
  /// Créés par l'API Games Configuration (18/12), même ordre que achievements.dart.
  static const achievementIds = <String, String>{
    'prises_0': 'CgkI1ZXruJ0LEAIQCQ',
    'prises_1': 'CgkI1ZXruJ0LEAIQCg',
    'prises_2': 'CgkI1ZXruJ0LEAIQCw',
    'prises_3': 'CgkI1ZXruJ0LEAIQDA',
    'prof_0': 'CgkI1ZXruJ0LEAIQDQ',
    'prof_1': 'CgkI1ZXruJ0LEAIQDg',
    'prof_2': 'CgkI1ZXruJ0LEAIQDw',
    'prof_3': 'CgkI1ZXruJ0LEAIQEA',
    'prof_4': 'CgkI1ZXruJ0LEAIQEQ',
    'esp_0': 'CgkI1ZXruJ0LEAIQEg',
    'esp_1': 'CgkI1ZXruJ0LEAIQEw',
    'esp_2': 'CgkI1ZXruJ0LEAIQFA',
    'var_0': 'CgkI1ZXruJ0LEAIQFQ',
    'var_1': 'CgkI1ZXruJ0LEAIQFg',
    'var_2': 'CgkI1ZXruJ0LEAIQFw',
    'boss_0': 'CgkI1ZXruJ0LEAIQGA',
    'boss_1': 'CgkI1ZXruJ0LEAIQGQ',
    'boss_2': 'CgkI1ZXruJ0LEAIQGg',
    'or_0': 'CgkI1ZXruJ0LEAIQGw',
    'or_1': 'CgkI1ZXruJ0LEAIQHA',
    'or_2': 'CgkI1ZXruJ0LEAIQHQ',
    'or_3': 'CgkI1ZXruJ0LEAIQHg',
    'combo_0': 'CgkI1ZXruJ0LEAIQHw',
    'combo_1': 'CgkI1ZXruJ0LEAIQIA',
    'combo_2': 'CgkI1ZXruJ0LEAIQIQ',
    'coffres_0': 'CgkI1ZXruJ0LEAIQIg',
    'coffres_1': 'CgkI1ZXruJ0LEAIQIw',
    'coffres_2': 'CgkI1ZXruJ0LEAIQJA',
    'niv_0': 'CgkI1ZXruJ0LEAIQJQ',
    'niv_1': 'CgkI1ZXruJ0LEAIQJg',
    'niv_2': 'CgkI1ZXruJ0LEAIQJw',
    'asc_0': 'CgkI1ZXruJ0LEAIQKA',
    'asc_1': 'CgkI1ZXruJ0LEAIQKQ',
    'cartes_0': 'CgkI1ZXruJ0LEAIQKg',
    'cartes_1': 'CgkI1ZXruJ0LEAIQKw',
    'cartes_2': 'CgkI1ZXruJ0LEAIQLA',
    'taille_0': 'CgkI1ZXruJ0LEAIQLQ',
    'taille_1': 'CgkI1ZXruJ0LEAIQLg',
  };

  static const _saveName = 'fishing_evolved_save';

  bool get available => !kIsWeb && Platform.isAndroid;

  Player? _player;
  Player? get player => _player;
  String? playerId, playerName, playerIcon;
  bool get signedIn => playerId != null;
  bool busy = false;

  /// Dernier envoi au cloud réussi.
  DateTime? lastCloudSave;
  String? lastError;

  Timer? _uploadTimer;
  bool _dirty = false;

  /// Appelée par l'accueil. [onConflict] demande au joueur s'il veut récupérer une sauvegarde plus avancée.
  Future<void> start(Player player, {required Future<bool> Function(CloudSave cloud) onConflict}) async {
    _player = player;
    if (!available) return;
    // Derniers classements connus : affichés tout de suite, même hors ligne.
    await _readBoardCache();
    player.addListener(_onPlayerChanged);
    gs.GameAuth.player.listen((p) {
      final was = playerId;
      playerId = p?.playerID;
      playerName = p?.displayName;
      playerIcon = p?.iconImage;
      notifyListeners();
      if (was == null && playerId != null) _afterSignIn(onConflict);
    }, onError: (_) {});
    try {
      await gs.GameAuth.signIn();
    } catch (e) {
      lastError = '$e';
      notifyListeners();
    }
  }

  /// Bouton « Se connecter » des réglages.
  Future<void> signIn() async {
    if (!available) return;
    try {
      await gs.GameAuth.signIn();
    } catch (e) {
      lastError = '$e';
      notifyListeners();
    }
  }

  /// Pseudo et photo demandés à part : le flux de connexion ne les donne pas toujours.
  /// La photo n'est redemandée que si celle gardée sur le téléphone a plus de 3 jours.
  Future<void> _loadIdentity() async {
    try {
      playerName ??= await _serial(() => gs.Player.getPlayerName());
      final id = playerId;
      if (id != null && !_photoFresh(id)) {
        final raw = playerIcon ?? await _serial(() => gs.Player.getPlayerIconImage());
        await _storePhoto(id, raw);
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _afterSignIn(Future<bool> Function(CloudSave cloud) onConflict) async {
    final p = _player;
    if (p == null) return;
    await _readSentCache();
    await _loadIdentity();
    final cloud = await _readCloud();
    var skipUpload = false;
    if (cloud != null && cloud.totalGold > p.totalGoldEarned) {
      final take = await onConflict(cloud);
      if (take) {
        await p.importSave(cloud.raw);
      } else {
        skipUpload = true;
      }
    }
    if (!skipUpload) await uploadNow();
    // Envoie seulement les records et succès que Google n'a pas encore.
    await submitScores();
    refreshBoards();
  }

  Future<CloudSave?> _readCloud() async {
    try {
      final s = await gs.SaveGame.loadGame(name: _saveName);
      if (s == null || s.isEmpty) return null;
      final j = jsonDecode(s) as Map<String, dynamic>;
      return CloudSave(
        raw: jsonEncode(j['data']),
        level: j['lvl'] as int? ?? 0,
        totalGold: j['gold'] as int? ?? 0,
        savedAt: j['at'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Récupère la sauvegarde du cloud (réglages), si elle existe.
  Future<CloudSave?> readCloud() => signedIn ? _readCloud() : Future.value(null);

  void _onPlayerChanged() {
    _dirty = true;
    // Une sauvegarde dans le cloud au plus toutes les 45 secondes.
    _uploadTimer ??= Timer(const Duration(seconds: 45), () {
      _uploadTimer = null;
      if (_dirty) uploadNow();
    });
  }

  /// L'appli passe en arrière-plan : on envoie tout de suite ce qui a changé
  /// (records et succès seulement s'ils sont nouveaux, donc souvent rien).
  void onPause() {
    if (_dirty) uploadNow();
    submitScores();
  }

  /// Envoie la partie dans le cloud (aussi quand l'appli passe en arrière-plan).
  Future<bool> uploadNow() async {
    final p = _player;
    if (p == null || !signedIn || busy) return false;
    busy = true;
    _dirty = false;
    try {
      final blob = jsonEncode({
        'v': 1,
        'at': DateTime.now().millisecondsSinceEpoch,
        'lvl': p.level,
        'gold': p.totalGoldEarned,
        'data': jsonDecode(p.exportSave()),
      });
      await gs.SaveGame.saveGame(
        data: blob,
        name: _saveName,
        description: 'Niveau ${p.level}, record ${p.bestDepth.round()} m',
      );
      lastCloudSave = DateTime.now();
      lastError = null;
      return true;
    } catch (e) {
      lastError = '$e';
      _dirty = true;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Les 7 records du joueur.
  Map<String, int> scoresOf(Player p) => {
        'rank_gold': p.totalGoldEarned,
        'rank_depth': p.bestDepth.round(),
        'rank_dive': p.bestDiveGold,
        'rank_species': p.speciesAndVariants,
        'rank_size': p.biggestFishCm.round(),
        'rank_combo': p.bestCombo,
        'ascension': p.ascensions,
      };

  // --- Records et succès déjà envoyés (gardés sur le téléphone, par compte Google) ---

  /// Dernier score envoyé à Google, par classement.
  final Map<String, int> _sent = {};

  /// Succès déjà débloqués chez Google (ids du jeu).
  final Set<String> _unlocked = {};
  String? _sentFor;
  bool _submitting = false;

  Future<void> _readSentCache() async {
    final id = playerId;
    if (id == null || _sentFor == id) return;
    _sent.clear();
    _unlocked.clear();
    var knownAch = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final s = prefs.getString('gpg_sent_$id');
      if (s != null) (jsonDecode(s) as Map<String, dynamic>).forEach((k, v) => _sent[k] = v as int);
      final a = prefs.getStringList('gpg_ach_$id');
      if (a != null) {
        _unlocked.addAll(a);
        knownAch = true;
      }
    } catch (_) {}
    _sentFor = id;
    // Première fois sur ce téléphone : on demande une seule fois à Google les succès déjà obtenus.
    if (!knownAch) {
      final list = await _serial(() => gs.Achievements.loadAchievements(ignoreImages: true));
      if (list != null) {
        final back = {for (final e in achievementIds.entries) e.value: e.key};
        for (final a in list) {
          final mine = back[a.id];
          if (a.unlocked && mine != null) _unlocked.add(mine);
        }
        await _writeSentCache();
      }
    }
  }

  Future<void> _writeSentCache() async {
    final id = _sentFor;
    if (id == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('gpg_sent_$id', jsonEncode(_sent));
      await prefs.setStringList('gpg_ach_$id', _unlocked.toList());
    } catch (_) {}
  }

  /// Fin de plongée, ascension, sortie de l'appli : on envoie seulement les records battus
  /// et les succès nouveaux. Rien n'est envoyé à l'ouverture des classements.
  Future<void> submitScores() async {
    final p = _player;
    if (p == null || !signedIn || _submitting) return;
    _submitting = true;
    try {
      await _readSentCache();
      var changed = false;
      for (final e in scoresOf(p).entries) {
        if (e.value <= (_sent[e.key] ?? 0)) continue;
        final ok = await _serial(() async {
          await gs.Leaderboards.submitScore(score: gs.Score(androidLeaderboardID: boards[e.key], value: e.value));
          return true;
        });
        if (ok == true) {
          _sent[e.key] = e.value;
          changed = true;
        }
      }
      for (final a in achievements) {
        final id = achievementIds[a.id];
        if (id == null || _unlocked.contains(a.id) || !p.achDone(a)) continue;
        final ok = await _serial(() async {
          await gs.Achievements.unlock(achievement: gs.Achievement(androidID: id));
          return true;
        });
        if (ok == true) {
          _unlocked.add(a.id);
          changed = true;
        }
      }
      if (changed) await _writeSentCache();
    } finally {
      _submitting = false;
    }
  }

  // --- Classements ---

  /// Scores gardés sur le téléphone, par classement. L'écran les affiche tout de suite.
  final Map<String, List<BoardRow>> boardRows = {};

  /// Ton rang quand tu n'es pas dans le top 25.
  final Map<String, int> boardRank = {};

  /// Dernière actualisation réussie (tous les classements ensemble).
  DateTime? boardsAt;

  /// Classements pas encore rechargés pendant l'actualisation en cours.
  final Set<String> _boardLoading = {};
  bool boardLoading(String board) => _boardLoading.contains(board);
  bool get refreshing => _refreshing != null;

  /// L'onglet regardé : il passe toujours en premier.
  String? focus;

  Future<void>? _refreshing;
  Completer<void>? _focusDone;

  /// Vrai réseau (Google renvoie son cache sans prévenir quand on est hors ligne).
  bool online = true;
  DateTime? _onlineAt;

  Future<bool> checkOnline() async {
    final at = _onlineAt;
    if (at != null && DateTime.now().difference(at).inSeconds < 20) return online;
    var ok = false;
    try {
      final sock = await Socket.connect('www.google.com', 443, timeout: const Duration(seconds: 3));
      sock.destroy();
      ok = true;
    } catch (_) {}
    _onlineAt = DateTime.now();
    if (ok != online) {
      online = ok;
      notifyListeners();
    }
    return ok;
  }

  /// Ouverture de l'écran : on recharge seulement si la dernière actualisation date de plus d'une minute.
  void openBoards(String visible) {
    focus = visible;
    final at = boardsAt;
    if (at == null || DateTime.now().difference(at).inSeconds >= 60) {
      refreshBoards();
    } else if (available && !signedIn) {
      checkOnline();
    }
  }

  /// Recharge tous les classements : l'onglet regardé d'abord, puis les autres en fond.
  /// Le futur rendu se termine quand l'onglet regardé est prêt (pour le glisser vers le bas).
  Future<void> refreshBoards() {
    if (!signedIn) return available ? checkOnline() : Future.value();
    if (_refreshing == null) {
      final done = _focusDone = Completer<void>();
      _refreshing = _refreshAll().whenComplete(() {
        _refreshing = null;
        if (!done.isCompleted) done.complete();
        _boardLoading.clear();
        notifyListeners();
      });
    }
    return _focusDone!.future;
  }

  Future<void> _refreshAll() async {
    if (!await checkOnline()) return; // Hors ligne : on garde le dernier classement connu.
    final todo = boards.keys.toList();
    _boardLoading
      ..clear()
      ..addAll(todo);
    notifyListeners();
    var any = false;
    while (todo.isNotEmpty) {
      final b = todo.contains(focus) ? focus! : todo.first;
      todo.remove(b);
      final ok = await _loadList(b);
      any |= ok;
      _boardLoading.remove(b);
      if (ok) {
        boardsAt = DateTime.now();
        notifyListeners();
      }
      // L'onglet regardé est prêt : la roue du glisser vers le bas s'arrête.
      if (b == focus && !_focusDone!.isCompleted) _focusDone!.complete();
      if (ok) await _loadPhotos(b);
    }
    if (any) _saveBoardCache();
  }

  /// La liste seule, sans photos, en demandant à Google des données fraîches (pas son cache).
  Future<bool> _loadList(String board) async {
    final l = await _serial(() => gs.Leaderboards.loadLeaderboardScores(
          androidLeaderboardID: boards[board]!,
          scope: gs.PlayerScope.global,
          timeScope: gs.TimeScope.allTime,
          maxResults: 25,
          forceRefresh: true,
          ignoreImages: true,
        ));
    if (l == null) return false;
    final rows = [
      for (final e in l)
        (
          rank: e.rank,
          name: e.scoreHolder.displayName,
          raw: e.rawScore,
          me: e.scoreHolder.playerID == playerId,
          id: e.scoreHolder.playerID,
        ),
    ];
    boardRows[board] = rows;
    notifyListeners();
    // Ton rang est dans la liste si tu es dans le top 25 ; sinon, une demande de plus.
    if (!rows.any((r) => r.me)) {
      final r = await _serial(() => gs.Leaderboards.getPlayerScoreObject(
            androidLeaderboardID: boards[board]!,
            scope: gs.PlayerScope.global,
            timeScope: gs.TimeScope.allTime,
          ));
      if (r != null && r.rank > 0) {
        boardRank[board] = r.rank;
        notifyListeners();
      }
    }
    return true;
  }

  // --- Photos : une par joueur, réduites, partagées entre tous les classements ---

  static const _photoSize = 96;
  static const _photoMaxAge = Duration(days: 3);
  static const _photoMax = 120;

  /// Photo réduite (PNG en base64, vide si le joueur n'en a pas) et date de chargement, par joueur.
  final Map<String, ({String img, int at})> _photos = {};

  static String photoKey(String? id, String name) => id ?? 'n:$name';

  /// Photo d'une ligne de classement, ou null.
  String? photoOf(BoardRow r) {
    final img = _photos[photoKey(r.id, r.name)]?.img;
    return img == null || img.isEmpty ? (r.me ? myPhoto : null) : img;
  }

  /// Ta photo Google Play.
  String? get myPhoto {
    final id = playerId;
    final img = id == null ? null : _photos[id]?.img;
    return img != null && img.isNotEmpty ? img : playerIcon;
  }

  bool _photoFresh(String key) {
    final p = _photos[key];
    return p != null && DateTime.now().millisecondsSinceEpoch - p.at < _photoMaxAge.inMilliseconds;
  }

  /// Ne demande que les photos des joueurs qu'on n'a pas encore (ou vieilles de plus de 3 jours),
  /// et seulement jusqu'au dernier d'entre eux dans la liste.
  Future<void> _loadPhotos(String board) async {
    final rows = boardRows[board] ?? const [];
    var last = -1;
    for (var i = 0; i < rows.length; i++) {
      if (!_photoFresh(photoKey(rows[i].id, rows[i].name))) last = i;
    }
    if (last < 0) return;
    final l = await _serial(() => gs.Leaderboards.loadLeaderboardScores(
          androidLeaderboardID: boards[board]!,
          scope: gs.PlayerScope.global,
          timeScope: gs.TimeScope.allTime,
          maxResults: last + 1,
          ignoreImages: false,
        ));
    if (l == null) return;
    for (final e in l) {
      final key = photoKey(e.scoreHolder.playerID, e.scoreHolder.displayName);
      if (_photoFresh(key)) continue;
      await _storePhoto(key, e.scoreHolder.iconImage);
    }
    notifyListeners();
    _savePhotos();
  }

  /// Réduit la photo (96 px) avant de la garder : plus légère en mémoire et sur le téléphone.
  Future<void> _storePhoto(String key, String? raw) async {
    var img = '';
    if (raw != null && raw.isNotEmpty) {
      try {
        final bytes = base64Decode(raw.contains(',') ? raw.substring(raw.indexOf(',') + 1) : raw);
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: _photoSize, targetHeight: _photoSize);
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
        frame.image.dispose();
        codec.dispose();
        if (data != null) img = base64Encode(data.buffer.asUint8List());
      } catch (_) {}
    }
    _photos[key] = (img: img, at: DateTime.now().millisecondsSinceEpoch);
    if (_photos.length > _photoMax) {
      // Trop de photos : on oublie les plus anciennes.
      final old = _photos.entries.toList()..sort((a, b) => a.value.at - b.value.at);
      for (final e in old.take(_photos.length - _photoMax)) {
        _photos.remove(e.key);
      }
    }
  }

  static const _cacheKey = 'boards_cache_v2';
  static const _photosKey = 'boards_photos_v1';

  Future<void> _readBoardCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Ancien cache (photos en pleine taille) : trop lourd, on le jette.
      if (prefs.containsKey('boards_cache')) await prefs.remove('boards_cache');
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        (j['rows'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
          boardRows[k] = [
            for (final r in (v as List).cast<Map<String, dynamic>>())
              (rank: r['k'] as int, name: r['n'] as String, raw: r['s'] as int, me: r['m'] as bool, id: r['i'] as String?),
          ];
        });
        (j['rank'] as Map<String, dynamic>? ?? {}).forEach((k, v) => boardRank[k] = v as int);
        final at = j['at'] as int?;
        if (at != null) boardsAt = DateTime.fromMillisecondsSinceEpoch(at);
      }
      final ph = prefs.getString(_photosKey);
      if (ph != null) {
        (jsonDecode(ph) as Map<String, dynamic>).forEach((k, v) {
          final m = v as Map<String, dynamic>;
          _photos[k] = (img: m['p'] as String, at: m['t'] as int);
        });
      }
      notifyListeners();
    } catch (_) {}
  }

  void _saveBoardCache() async {
    final data = jsonEncode({
      'rows': {
        for (final e in boardRows.entries)
          e.key: [for (final r in e.value) {'k': r.rank, 'n': r.name, 's': r.raw, 'm': r.me, 'i': r.id}],
      },
      'rank': boardRank,
      'at': boardsAt?.millisecondsSinceEpoch,
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, data);
    } catch (_) {}
  }

  Timer? _photoTimer;

  /// Écrit les photos sur le téléphone (regroupé, au plus une fois toutes les 3 secondes).
  void _savePhotos() {
    _photoTimer?.cancel();
    _photoTimer = Timer(const Duration(seconds: 3), () async {
      final data = jsonEncode({
        for (final e in _photos.entries) e.key: {'p': e.value.img, 't': e.value.at},
      });
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_photosKey, data);
      } catch (_) {}
    });
  }

  /// File d'attente : une seule demande à Google Play Jeux à la fois, et jamais plus de 10 s d'attente.
  /// (Plusieurs demandes en même temps : le module n'en termine qu'une, les autres attendaient pour toujours.)
  Future<void> _queue = Future.value();
  Future<T?> _serial<T>(Future<T?> Function() call) {
    final c = Completer<T?>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await call().timeout(const Duration(seconds: 10)));
      } catch (_) {
        c.complete(null);
      }
    });
    return c.future;
  }

  /// Page Google Play Jeux des succès.
  Future<void> showAchievements() async {
    if (!signedIn) {
      await signIn();
      if (!signedIn) return;
    }
    try {
      await gs.Achievements.showAchievements();
    } catch (_) {}
  }
}
