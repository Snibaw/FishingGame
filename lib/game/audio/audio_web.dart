import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _context;

/// Le navigateur garde le son coupé jusqu'au premier toucher : on le réveille à chaque geste s'il dort.
web.AudioContext get _audio {
  final known = _context;
  if (known != null) return known;
  final ctx = _context = web.AudioContext();
  void wake(web.Event _) {
    if (ctx.state != 'running' && !web.document.hidden) ctx.resume().toDart.ignore();
  }

  for (final gesture in ['pointerup', 'touchend', 'keydown', 'click']) {
    web.window.addEventListener(gesture, wake.toJS, web.AddEventListenerOptions(capture: true, passive: true));
  }
  return ctx;
}

Future<web.AudioBuffer> _fetch(String path) async {
  final res = await web.window.fetch(path.toJS).toDart;
  if (!res.ok) throw StateError('$path : ${res.status}');
  return _audio.decodeAudioData(await res.arrayBuffer().toDart).toDart;
}

/// Bruitages courts, plusieurs à la fois.
class SoundBank {
  final Map<String, web.AudioBuffer> _sounds = {};
  final Map<String, Set<web.AudioBufferSourceNode>> _playing = {};

  Future<void> load(Iterable<String> names) =>
      Future.wait([for (final n in names) _fetch('assets/assets/sounds/$n.flac').then((b) => _sounds[n] = b)]);

  void play(String name, double volume, [double rate = 1]) {
    final sound = _sounds[name];
    // Son encore endormi : sans ça, tous les bruitages en attente partiraient d'un coup au réveil.
    if (sound == null || _audio.state != 'running') return;
    final gain = _audio.createGain()..gain.value = volume;
    gain.connect(_audio.destination);
    final source = _audio.createBufferSource()..buffer = sound;
    source.playbackRate.value = rate;
    source.connect(gain);
    final playing = _playing[name] ??= {};
    source.onended = ((web.Event _) {
      playing.remove(source);
      gain.disconnect();
    }).toJS;
    playing.add(source);
    source.start();
  }

  /// Coupe un son en cours.
  void stop(String name) {
    for (final s in _playing[name]?.toList() ?? const <web.AudioBufferSourceNode>[]) {
      s.stop();
    }
  }
}

/// Les fonds d'ambiance sont courts : décodés une seule fois, puis gardés.
final Map<String, Future<web.AudioBuffer>> _loops = {};

/// Une boucle (musique ou ambiance) dont on change le morceau et le volume.
///
/// Une ambiance courte est décodée en entier, pour boucler sans blanc. Une musique est lue au fil de l'eau par une
/// balise audio : décodée en entier, elle prenait 25 à 30 Mo à chaque changement de morceau, que Safari rendait trop
/// tard, jusqu'à fermer la page sur iPhone.
class LoopTrack {
  late final web.GainNode _gain = _audio.createGain()..connect(_audio.destination);
  web.AudioBuffer? _buffer;
  web.AudioBufferSourceNode? _source;
  double _position = 0, _startedAt = 0;
  bool _wanted = false;
  int _request = 0;

  web.HTMLAudioElement? _element;

  /// Le morceau en cours, tenu en mémoire sous sa forme compressée (1 Mo).
  String? _url;

  /// La balise passe par le volume du jeu (sur iPhone, son propre volume est ignoré). Sur iPhone elle ne démarre
  /// qu'après avoir été touchée par un geste du joueur : on le fait au premier.
  web.HTMLAudioElement get _player {
    final known = _element;
    if (known != null) return known;
    final el = _element = (web.document.createElement('audio') as web.HTMLAudioElement)..loop = true;
    _audio.createMediaElementSource(el).connect(_gain);
    var unlocked = false;
    void wake(web.Event _) {
      if (_wanted && _url != null && el.paused) {
        _play(el);
      } else if (!unlocked && el.paused) {
        el.load();
      }
      unlocked = true;
    }

    for (final gesture in ['pointerup', 'touchend', 'keydown', 'click']) {
      web.window.addEventListener(gesture, wake.toJS, web.AddEventListenerOptions(capture: true, passive: true));
    }
    return el;
  }

  /// Un refus (aucun geste encore) n'est pas grave : le prochain toucher relance.
  void _play(web.HTMLAudioElement el) => el.play().toDart.then((_) {}, onError: (Object _) {});

  Future<void> loadSound(String name) async {
    final request = ++_request;
    _stop();
    _buffer = null;
    _position = 0;
    _wanted = false;
    final path = 'assets/assets/sounds/$name.flac';
    final web.AudioBuffer b;
    try {
      b = await (_loops[path] ??= _fetch(path));
    } catch (_) {
      _loops.remove(path); // À redemander la prochaine fois.
      rethrow;
    }
    if (request != _request) return;
    _buffer = b;
    if (_wanted) _start();
  }

  /// Safari ne lit pas les .ogg : le navigateur reçoit les mêmes musiques en .mp3 (dossier web/music). Le fichier est
  /// pris en entier avant d'être lu : une balise audio le demanderait par morceaux, ce que la copie hors ligne
  /// (sw.js) ne sait pas servir.
  Future<void> loadMusic(String name) async {
    final request = ++_request;
    final el = _player;
    el.pause();
    _wanted = false;
    final res = await web.window.fetch('music/$name.mp3'.toJS).toDart;
    if (!res.ok) throw StateError('$name : ${res.status}');
    final blob = await res.blob().toDart;
    if (request != _request) return;
    final old = _url;
    el.src = _url = web.URL.createObjectURL(blob);
    if (old != null) web.URL.revokeObjectURL(old);
    if (_wanted) _play(el);
  }

  Future<void> setVolume(double v) async => _gain.gain.value = v;

  Future<void> resume() async {
    _wanted = true;
    final el = _element;
    if (el != null) {
      if (_url != null && el.paused) _play(el);
    } else if (_source == null) {
      _start();
    }
  }

  Future<void> pause() async {
    _wanted = false;
    _element?.pause();
    final b = _buffer;
    if (_source != null && b != null) _position = (_position + _audio.currentTime - _startedAt) % b.duration;
    _stop();
  }

  void _start() {
    final b = _buffer;
    if (b == null) return;
    final s = _audio.createBufferSource()
      ..buffer = b
      ..loop = true;
    s.connect(_gain);
    s.start(0, _position);
    _startedAt = _audio.currentTime;
    _source = s;
  }

  void _stop() {
    _source?.stop();
    _source?.disconnect();
    _source = null;
  }
}
