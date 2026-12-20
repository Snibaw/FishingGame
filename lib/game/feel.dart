import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:shared_preferences/shared_preferences.dart';

/// Bruitages du jeu (fichiers de assets/sounds, fabriqués par tool/make_sounds.py).
enum Sfx {
  plouf,
  accroche,
  ferre,
  echappe,
  rebond,
  combo,
  esquive,
  pieces,
  coffre,
  carte,
  carteRare,
  legendaire,
  niveau,
  rarete,
  clic;

  String get file => switch (this) {
        carteRare => 'carte_rare',
        _ => name,
      };
}

enum Ambience { surface, fond }

/// Son et vibrations, avec les réglages du joueur. Si l'audio n'est pas disponible
/// (tests, téléphone muet), tout reste silencieux sans erreur.
class Feel {
  static bool soundOn = true;
  static bool hapticsOn = true;
  static int targetFps = 60;
  static final currentFps = ValueNotifier<int>(60);
  /// Masque toute l'interface (accueil & plongée) pour prendre des captures propres.
  static final hideUi = ValueNotifier<bool>(false);
  static void setHideUi(bool on) => hideUi.value = on;

  static final Map<Sfx, AudioPool> _pools = {};
  static AudioPlayer? _ambient;
  static Ambience? _ambience;
  static bool _paused = false;

  /// Annonces en plongée (clé, intitulé). Le joueur choisit lesquelles s'affichent.
  static const announceKinds = [
    ('argente', 'Poisson argenté'),
    ('dore', 'Poisson doré'),
    ('arcEnCiel', 'Poisson arc-en-ciel'),
    ('fantome', 'Poisson fantôme'),
    ('shiny', 'Couleur alternative'),
    ('legendaire', 'Poisson légendaire'),
    ('boss', 'Boss'),
    ('recherche', 'Poisson recherché'),
  ];

  /// Toutes allumées sauf l'argenté (trop fréquent : il n'était pas annoncé avant).
  static Set<String> announces = {for (final k in announceKinds) if (k.$1 != 'argente') k.$1};

  static bool announce(String kind) => announces.contains(kind);

  static void setAnnounce(String kind, bool on) {
    on ? announces.add(kind) : announces.remove(kind);
    SharedPreferences.getInstance().then((p) => p.setStringList('reglage_annonces', announces.toList()));
  }

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    soundOn = prefs.getBool('reglage_son') ?? true;
    hapticsOn = prefs.getBool('reglage_vibration') ?? true;
    final fps = prefs.getInt('reglage_fps') ?? 60;
    targetFps = fps >= 60 ? 60 : 30;
    final ann = prefs.getStringList('reglage_annonces');
    if (ann != null) announces = ann.toSet();
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
      for (final s in Sfx.values) {
        _pools[s] = await AudioPool.create(source: AssetSource('sounds/${s.file}.wav'), maxPlayers: 3);
      }
      _ambient = AudioPlayer()..setReleaseMode(ReleaseMode.loop);
    } catch (_) {
      // Pas d'audio : le jeu continue en silence.
    }
  }

  static void play(Sfx s, {double volume = 1}) {
    if (!soundOn) return;
    try {
      _pools[s]?.start(volume: volume);
    } catch (_) {}
  }

  /// Boucle d'ambiance : les vagues à la surface, un grondement sourd sous l'eau.
  static Future<void> ambience(Ambience a) async {
    final p = _ambient;
    if (p == null || _ambience == a) return;
    _ambience = a;
    try {
      await p.stop();
      await p.setSource(AssetSource('sounds/ambiance_${a.name}.wav'));
      await p.setVolume(a == Ambience.surface ? 0.3 : 0.35);
      if (soundOn && !_paused) await p.resume();
    } catch (_) {}
  }

  /// L'appli passe en arrière-plan ou revient.
  static void setPaused(bool paused) {
    _paused = paused;
    _refreshAmbient();
  }

  static void setSound(bool on) {
    soundOn = on;
    _refreshAmbient();
    SharedPreferences.getInstance().then((p) => p.setBool('reglage_son', on));
  }

  static void setHaptics(bool on) {
    hapticsOn = on;
    SharedPreferences.getInstance().then((p) => p.setBool('reglage_vibration', on));
  }

  static void setTargetFps(int fps) {
    targetFps = fps >= 60 ? 60 : 30;
    currentFps.value = targetFps;
    SharedPreferences.getInstance().then((p) => p.setInt('reglage_fps', targetFps));
  }

  static void _refreshAmbient() {
    final p = _ambient;
    if (p == null || _ambience == null) return;
    try {
      if (soundOn && !_paused) {
        p.resume();
      } else {
        p.pause();
      }
    } catch (_) {}
  }

  static void light() {
    if (hapticsOn) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (hapticsOn) HapticFeedback.mediumImpact();
  }

  static void heavy() {
    if (hapticsOn) HapticFeedback.heavyImpact();
  }

  static void select() {
    if (hapticsOn) HapticFeedback.selectionClick();
  }
}
