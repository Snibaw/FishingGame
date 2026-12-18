import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:games_services/games_services.dart' as gs;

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

  Future<void> _afterSignIn(Future<bool> Function(CloudSave cloud) onConflict) async {
    final p = _player;
    if (p == null) return;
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
      return await gs.Leaderboards.loadLeaderboardScores(
        androidLeaderboardID: boards[board]!,
        scope: friends ? gs.PlayerScope.friendsOnly : gs.PlayerScope.global,
        timeScope: gs.TimeScope.allTime,
        maxResults: 25,
        ignoreImages: !images,
      );
    } catch (_) {
      return null;
    }
  }

  /// Scores gardés en mémoire, par « classement/monde ». L'écran les affiche tout de suite.
  final Map<String, List<BoardRow>> boardRows = {};
  final Map<String, int> boardRank = {};
  final Map<String, DateTime> _boardAt = {};
  final Set<String> _boardLoading = {};

  static String boardKey(String board, bool world) => '$board/$world';
  bool boardLoading(String key) => _boardLoading.contains(key);

  /// Charge un classement : d'abord sans photos (rapide), le rang à part, puis les photos.
  Future<void> loadBoard(String board, {required bool world}) async {
    final key = boardKey(board, world);
    final at = _boardAt[key];
    if (!signedIn || _boardLoading.contains(key) || (at != null && DateTime.now().difference(at).inSeconds < 60)) return;
    _boardLoading.add(key);
    notifyListeners();
    try {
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
    } finally {
      _boardLoading.remove(key);
      notifyListeners();
    }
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
      return await gs.Leaderboards.getPlayerScoreObject(
        androidLeaderboardID: boards[board]!,
        scope: friends ? gs.PlayerScope.friendsOnly : gs.PlayerScope.global,
        timeScope: gs.TimeScope.allTime,
      );
    } catch (_) {
      return null;
    }
  }
}
