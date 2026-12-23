import 'package:audioplayers/audioplayers.dart';

/// Bruitages courts, plusieurs à la fois.
class SoundBank {
  final Map<String, AudioPool> _pools = {};

  Future<void> load(Iterable<String> names) async {
    await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    for (final n in names) {
      _pools[n] = await AudioPool.create(source: AssetSource('sounds/$n.flac'), maxPlayers: 3);
    }
  }

  void play(String name, double volume) => _pools[name]?.start(volume: volume);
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
