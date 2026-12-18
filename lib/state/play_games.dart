import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Socket;

import 'package:flutter/foundation.dart';
import 'package:games_services/games_services.dart' as gs;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/achievements.dart';
import 'player.dart';

/// Une ligne de classement.
typedef BoardRow = ({int rank, String name, int raw, bool me, String? icon});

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

  final Map<String, int> _sent = {};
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
  Future<void> _loadIdentity() async {
    try {
      playerName ??= await gs.Player.getPlayerName();
      playerIcon ??= await gs.Player.getPlayerIconImage();
      notifyListeners();
    } catch (_) {}
  }

  /// Ouverture des classements : on envoie d'abord ses records, puis on recharge tout de suite.
  Future<void> refreshBoards() async {
    if (!signedIn) return;
    if (playerName == null || playerIcon == null) await _loadIdentity();
    await submitScores();
    _boardAt.clear();
    notifyListeners();
  }

  Future<void> _afterSignIn(Future<bool> Function(CloudSave cloud) onConflict) async {
    final p = _player;
    if (p == null) return;
    await _loadIdentity();
    final cloud = await _readCloud();
    if (cloud != null && cloud.totalGold > p.totalGoldEarned) {
      final take = await onConflict(cloud);
      if (take) {
        await p.importSave(cloud.raw);
      }
    }
    await uploadNow();
    await submitScores();
    prefetchBoards();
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
      submitScores();
    });
  }

  /// L'appli passe en arrière-plan : on envoie tout de suite ce qui a changé.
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

  /// Les 7 records du joueur, envoyés seulement s'ils ont changé.
  Map<String, int> scoresOf(Player p) => {
        'rank_gold': p.totalGoldEarned,
        'rank_depth': p.bestDepth.round(),
        'rank_dive': p.bestDiveGold,
        'rank_species': p.speciesAndVariants,
        'rank_size': p.biggestFishCm.round(),
        'rank_combo': p.bestCombo,
        'ascension': p.ascensions,
      };

  Future<void> submitScores() async {
    final p = _player;
    if (p == null || !signedIn) return;
    for (final e in scoresOf(p).entries) {
      if (e.value <= 0 || _sent[e.key] == e.value) continue;
      try {
        await gs.Leaderboards.submitScore(score: gs.Score(androidLeaderboardID: boards[e.key], value: e.value));
        _sent[e.key] = e.value;
      } catch (_) {}
    }
    await syncAchievements();
  }

  final Set<String> _unlocked = {};

  /// Débloque dans Google Play les succès atteints dans le jeu.
  Future<void> syncAchievements() async {
    final p = _player;
    if (p == null || !signedIn || achievementIds.isEmpty) return;
    for (final a in achievements) {
      final id = achievementIds[a.id];
      if (id == null || _unlocked.contains(a.id) || !p.achDone(a)) continue;
      try {
        await gs.Achievements.unlock(achievement: gs.Achievement(androidID: id));
        _unlocked.add(a.id);
      } catch (_) {}
    }
  }

  /// Les meilleurs scores d'un classement (monde ou amis). Null si indisponible.
  Future<List<gs.LeaderboardScoreData>?> top(String board, {required bool friends, bool images = true}) async {
    if (!signedIn) return null;
    try {
      return await _serial(() => gs.Leaderboards.loadLeaderboardScores(
            androidLeaderboardID: boards[board]!,
            scope: friends ? gs.PlayerScope.friendsOnly : gs.PlayerScope.global,
            timeScope: gs.TimeScope.allTime,
            maxResults: 25,
            ignoreImages: !images,
          ));
    } catch (_) {
      return null;
    }
  }

  /// Scores gardés en mémoire, par « classement/monde ». L'écran les affiche tout de suite.
  final Map<String, List<BoardRow>> boardRows = {};
  final Map<String, int> boardRank = {};
  final Map<String, DateTime> _boardAt = {};
  final Set<String> _boardLoading = {};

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

  static const _cacheKey = 'boards_cache';

  Future<void> _readBoardCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final icons = (j['icons'] as Map<String, dynamic>? ?? {}).cast<String, String>();
      (j['rows'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
        boardRows[k] = [
          for (final r in (v as List).cast<Map<String, dynamic>>())
            (rank: r['k'] as int, name: r['n'] as String, raw: r['s'] as int, me: r['m'] as bool, icon: icons[r['n']]),
        ];
      });
      (j['rank'] as Map<String, dynamic>? ?? {}).forEach((k, v) => boardRank[k] = v as int);
      notifyListeners();
    } catch (_) {}
  }

  Timer? _cacheTimer;

  /// Écrit les classements sur le téléphone (regroupé, au plus une fois toutes les 3 secondes).
  void _saveBoardCache() {
    _cacheTimer?.cancel();
    _cacheTimer = Timer(const Duration(seconds: 3), () async {
      final icons = <String, String>{};
      for (final l in boardRows.values) {
        for (final r in l) {
          if (r.icon != null && r.icon!.isNotEmpty && icons.length < 80) icons[r.name] = r.icon!;
        }
      }
      final data = jsonEncode({
        'rows': {
          for (final e in boardRows.entries)
            e.key: [for (final r in e.value) {'k': r.rank, 'n': r.name, 's': r.raw, 'm': r.me}],
        },
        'rank': boardRank,
        'icons': icons,
      });
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKey, data);
      } catch (_) {}
    });
  }

  static String boardKey(String board, bool world) => '$board/$world';
  bool boardLoading(String key) => _boardLoading.contains(key);

  /// Charge un classement : d'abord sans photos (rapide), le rang à part, puis les photos.
  Future<void> loadBoard(String board, {required bool world}) async {
    final key = boardKey(board, world);
    final at = _boardAt[key];
    if (!signedIn) {
      // Pas de compte : on sait au moins dire si on est hors ligne.
      if (available) await checkOnline();
      return;
    }
    if (_boardLoading.contains(key) || (at != null && DateTime.now().difference(at).inSeconds < 60)) return;
    _boardLoading.add(key);
    notifyListeners();
    try {
      if (!await checkOnline()) {
        // Hors ligne : on garde le dernier classement connu, on réessaiera plus tard.
        _boardAt[key] = DateTime.now().subtract(const Duration(seconds: 40));
        return;
      }
      List<BoardRow> rows(List<gs.LeaderboardScoreData> l, {List<BoardRow>? old}) => [
            for (final e in l)
              (
                rank: e.rank,
                name: e.scoreHolder.displayName,
                raw: e.rawScore,
                me: e.scoreHolder.playerID == playerId,
                // Les photos déjà chargées restent pendant la mise à jour.
                icon: e.scoreHolder.iconImage ??
                    old?.where((o) => o.name == e.scoreHolder.displayName).firstOrNull?.icon,
              ),
          ];
      final rankF = mine(board, friends: !world);
      final fast = await top(board, friends: !world, images: false);
      if (fast != null) {
        boardRows[key] = rows(fast, old: boardRows[key]);
        _boardAt[key] = DateTime.now();
        notifyListeners();
      }
      final r = await rankF;
      if (r != null && r.rank > 0) {
        boardRank[key] = r.rank;
        notifyListeners();
      }
      if (fast == null) {
        // Pas de réseau : on réessaiera dans 15 secondes, pas à chaque image.
        _boardAt[key] = DateTime.now().subtract(const Duration(seconds: 45));
        return;
      }
      final full = await top(board, friends: !world);
      if (full != null) {
        boardRows[key] = rows(full, old: boardRows[key]);
        notifyListeners();
      }
      _saveBoardCache();
    } finally {
      _boardLoading.remove(key);
      notifyListeners();
    }
  }

  /// Tous les classements, Monde puis Amis, à la suite (Google Play Jeux ne répond qu'à une demande à la fois).
  Future<void> loadAllBoards() async {
    for (final world in [true, false]) {
      for (final b in boards.keys) {
        await loadBoard(b, world: world);
      }
    }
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

  /// Après la connexion : tous les classements « Monde » sont préchargés en arrière-plan.
  Future<void> prefetchBoards() async {
    for (final b in boards.keys) {
      await loadBoard(b, world: true);
    }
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

  /// Le rang du joueur dans un classement.
  Future<gs.LeaderboardScoreData?> mine(String board, {required bool friends}) async {
    if (!signedIn) return null;
    try {
      return await _serial(() => gs.Leaderboards.getPlayerScoreObject(
            androidLeaderboardID: boards[board]!,
            scope: friends ? gs.PlayerScope.friendsOnly : gs.PlayerScope.global,
            timeScope: gs.TimeScope.allTime,
          ));
    } catch (_) {
      return null;
    }
  }
}
