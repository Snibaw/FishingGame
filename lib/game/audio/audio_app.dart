import 'package:audioplayers/audioplayers.dart';

/// Bruitages courts, plusieurs à la fois.
///
/// Un seul lecteur par son, en mode « latence courte » (SoundPool sur Android) : le son est décodé une fois en
/// mémoire. Avec des lecteurs ordinaires, Android gardait un décodeur ouvert par lecteur, des dizaines au fil d'une
/// plongée, de quoi faire planter le téléphone.
class SoundBank {
  final Map<String, AudioPlayer> _players = {};

  Future<void> load(Iterable<String> names) async {
    await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    for (final n in names) {
      try {
        // Sans suivi de la position : il interrogerait Android à chaque image.
        final p = AudioPlayer()..positionUpdater = null;
        await p.setPlayerMode(PlayerMode.lowLatency);
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(AssetSource('sounds/$n.flac'));
        _players[n] = p;
      } catch (_) {
        // Ce son-là manquera, les autres restent.
      }
    }
  }

  void play(String name, double volume) {
    final p = _players[name];
    if (p != null) _restart(p, volume).ignore();
  }

  // En latence courte, rien ne signale la fin d'un son : on l'arrête avant de le relancer.
  Future<void> _restart(AudioPlayer p, double volume) async {
    await p.stop();
    await p.setVolume(volume);
    await p.resume();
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
