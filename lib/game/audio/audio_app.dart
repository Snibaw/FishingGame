import 'package:audioplayers/audioplayers.dart';

/// Bruitages courts, plusieurs à la fois.
///
/// Lecteurs en mode « latence courte » (SoundPool sur Android) : chaque son est décodé une seule fois en mémoire,
/// et ses lecteurs le partagent. Avec des lecteurs ordinaires, Android gardait un décodeur ouvert par lecteur, des
/// dizaines au fil d'une plongée, de quoi faire planter le téléphone.
class SoundBank {
  /// Un même son peut se superposer à lui-même jusqu'à ce nombre de fois.
  static const _maxVoices = 4;

  /// Au-delà, un son est forcément fini : son lecteur est libre.
  static const _longest = Duration(milliseconds: 1500);

  /// Les sons qui se superposent en plein combat : leurs lecteurs sont tous prêts d'avance, aucun n'est créé au
  /// milieu d'un coup.
  static const _busy = ['pieces', 'rebond', 'ferre', 'coeur'];

  final Map<String, List<_Voice>> _voices = {};

  Future<void> load(Iterable<String> names) async {
    await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    for (final n in names) {
      try {
        _voices[n] = [await _Voice.create(n)];
      } catch (_) {
        // Ce son-là manquera, les autres restent.
      }
    }
    for (final n in _busy) {
      final voices = names.contains(n) ? _voices[n] : null;
      while (voices != null && voices.length < _maxVoices) {
        try {
          voices.add(await _Voice.create(n));
        } catch (_) {
          break;
        }
      }
    }
  }

  void play(String name, double volume, [double rate = 1]) {
    final voices = _voices[name];
    if (voices != null) _play(name, voices, volume, rate).ignore();
  }

  /// Coupe un son en cours.
  void stop(String name) {
    for (final v in _voices[name] ?? const <_Voice>[]) {
      v.player.stop().ignore();
    }
  }

  Future<void> _play(String name, List<_Voice> voices, double volume, double rate) async {
    final now = DateTime.now();
    var voice = voices.reduce((a, b) => a.started.isBefore(b.started) ? a : b);
    // Tous encore en train de jouer : un lecteur de plus, plutôt que de couper un son.
    if (now.difference(voice.started) < _longest && voices.length < _maxVoices) {
      final extra = voice = _Voice(AudioPlayer()..positionUpdater = null)..started = now;
      voices.add(extra);
      try {
        await extra.prepare(name);
      } catch (_) {
        voices.remove(extra);
        return;
      }
    }
    voice.started = now;
    // En latence courte, rien ne signale la fin d'un son : on arrête le lecteur avant de le relancer.
    await voice.player.stop();
    await voice.player.setVolume(volume);
    // La hauteur ne change que si on la demande ; un refus laisse le son normal.
    if (voice.rate != rate) {
      try {
        await voice.player.setPlaybackRate(rate);
        voice.rate = rate;
      } catch (_) {}
    }
    await voice.player.resume();
  }
}

class _Voice {
  /// [player] est créé sans suivi de la position : il interrogerait Android à chaque image.
  _Voice(this.player);

  static Future<_Voice> create(String name) async {
    final v = _Voice(AudioPlayer()..positionUpdater = null);
    await v.prepare(name);
    return v;
  }

  final AudioPlayer player;
  DateTime started = DateTime.fromMillisecondsSinceEpoch(0);
  double rate = 1;

  Future<void> prepare(String name) async {
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setSource(AssetSource('sounds/$name.flac'));
  }
}

/// Une boucle (musique ou ambiance) dont on change le morceau et le volume.
class LoopTrack {
  final _player = AudioPlayer()..setReleaseMode(ReleaseMode.loop);

  Future<void> loadSound(String name) => _load('sounds/$name.flac');
  Future<void> loadMusic(String name) => _load('music/$name.ogg');

  Future<void> _load(String path) async {
    await _player.stop();
    await _player.setSource(AssetSource(path));
  }

  Future<void> setVolume(double v) => _player.setVolume(v);
  Future<void> resume() => _player.resume();
  Future<void> pause() => _player.pause();
}
