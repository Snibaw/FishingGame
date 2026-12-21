import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:games_services/games_services.dart' as gs;
import 'package:shared_preferences/shared_preferences.dart';

import 'online.dart';
import 'player.dart';

/// Une sauvegarde trouvée dans le cloud Google, plus avancée que celle du téléphone.
class CloudSave {
  const CloudSave({required this.raw, required this.level, required this.totalGold, required this.savedAt});
  final String raw;
  final int level, totalGold, savedAt;

  /// Plus avancée que la partie du téléphone : d'abord les ascensions, puis l'or gagné.
  bool aheadOf(Player p) {
    var asc = 0;
    try {
      asc = (jsonDecode(raw) as Map<String, dynamic>)['ascensions'] as int? ?? 0;
    } catch (_) {
      return false;
    }
    if (asc != p.ascensions) return asc > p.ascensions;
    return totalGold > p.totalGoldEarned;
  }
}

/// Ancienne sauvegarde Google Play Jeux. Le compte du jeu (online.dart) l'a remplacée.
///
/// Elle reste un filet de sécurité silencieux tant que la partie n'est pas reliée à Google,
/// et reste récupérable ensuite depuis les réglages. Rien n'est effacé chez Google.
class PlayGames extends ChangeNotifier {
  PlayGames._();
  static final PlayGames instance = PlayGames._();

  static const _saveName = 'fishing_evolved_save';

  bool get available => !kIsWeb && Platform.isAndroid;

  Player? _player;
  String? playerId;
  bool get signedIn => playerId != null;
  bool busy = false;

  Timer? _uploadTimer;
  bool _dirty = false;

  /// La partie est reliée à Google : plus besoin de Play Jeux.
  static bool get _replaced => Online.instance.google;

  Future<bool> Function(CloudSave cloud)? _onConflict;

  /// Appelée par l'accueil. [onConflict] demande au joueur s'il veut récupérer une sauvegarde plus avancée.
  void start(Player player, {required Future<bool> Function(CloudSave cloud) onConflict}) {
    _player = player;
    _onConflict = onConflict;
    if (!available || _replaced) return;
    unawaited(_connect());
  }

  StreamSubscription<void>? _players;

  Future<void> _connect() async {
    if (_players == null) {
      _player!.addListener(_onPlayerChanged);
      _players = gs.GameAuth.player.listen((p) {
        final was = playerId;
        playerId = p?.playerID;
        notifyListeners();
        if (was == null && playerId != null && !_replaced) _afterSignIn();
      }, onError: (_) {});
    }
    try {
      await gs.GameAuth.signIn();
    } catch (_) {}
  }

  /// L'ancienne sauvegarde a été lue et comparée. Avant cela, rien n'est envoyé : une lecture ratée
  /// ne doit pas laisser une partie neuve remplacer l'ancienne.
  bool _compared = false;

  Future<void> _afterSignIn() async {
    final p = _player;
    if (p == null) return;
    final CloudSave? cloud;
    try {
      cloud = await _readCloud();
    } catch (_) {
      return;
    }
    if (cloud != null && cloud.aheadOf(p)) {
      if (!await _onConflict!(cloud)) {
        // La sauvegarde refusée reste récupérable dans les réglages : la prochaine copie va la remplacer sur Google.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(Player.refusedKey, cloud.raw);
        _compared = true;
        return;
      }
      await p.importSave(cloud.raw);
    }
    _compared = true;
    await uploadNow();
  }

  /// null : il n'y en a pas. Une lecture ratée lève une erreur.
  Future<CloudSave?> _readCloud() async {
    final String? s;
    try {
      s = await gs.SaveGame.loadGame(name: _saveName);
    } on PlatformException catch (e) {
      // SNAPSHOT_NOT_FOUND : jamais sauvegardé sur ce compte.
      if ('${e.message}'.contains('26570') || '${e.message}'.contains('NOT_FOUND')) return null;
      rethrow;
    }
    if (s == null || s.isEmpty) return null;
    final j = jsonDecode(s) as Map<String, dynamic>;
    return CloudSave(
      raw: jsonEncode(j['data']),
      level: j['lvl'] as int? ?? 0,
      totalGold: j['gold'] as int? ?? 0,
      savedAt: j['at'] as int? ?? 0,
    );
  }

  /// Récupère l'ancienne sauvegarde (réglages), si elle existe. Se connecte à Play Jeux au besoin.
  Future<CloudSave?> readCloud() async {
    if (!available) return null;
    if (!signedIn) await _connect();
    try {
      return await _readCloud();
    } catch (_) {
      return null;
    }
  }

  void _onPlayerChanged() {
    _dirty = true;
    // Une sauvegarde dans le cloud au plus toutes les 45 secondes.
    _uploadTimer ??= Timer(const Duration(seconds: 45), () {
      _uploadTimer = null;
      if (_dirty) uploadNow();
    });
  }

  /// L'appli passe en arrière-plan : on envoie tout de suite ce qui a changé.
  void onPause() {
    if (_dirty) uploadNow();
  }

  /// Envoie la partie dans le cloud (aussi quand l'appli passe en arrière-plan).
  Future<void> uploadNow() async {
    final p = _player;
    if (p == null || !signedIn || busy || !_compared || _replaced) return;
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
    } catch (_) {
      _dirty = true;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}
