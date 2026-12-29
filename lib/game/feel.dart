import 'dart:async' show FutureExtensions, Timer;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:shared_preferences/shared_preferences.dart';

import '../lang.dart';
import 'audio/audio.dart';

/// Les animations qu'on ne voit qu'une fois (ou presque) ne se passent qu'après ce délai, en secondes : un appui
/// accidentel ne les fait pas manquer. Avant, l'appui est ignoré. Les animations de tous les jours se passent de suite.
const rareSkipAfter = 1.0;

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
  clic,
  coeur,
  parfait,
  apex;

  String get file => switch (this) {
        carteRare => 'carte_rare',
        apex => 'apex_cri',
        _ => name,
      };
}

enum Ambience { surface, fond }

/// Musiques du jeu (assets/music, fabriquées par tool/make_music.py). Une par monde, plus quatre thèmes communs.
enum Music {
  surface,
  mer,
  prehistoire,
  volcan,
  astral,
  abysses,
  boss,
  apex,
  apexFil;

  /// Le fichier dans assets/music (et web/music).
  String get file => this == apexFil ? 'apex_fil' : name;

  static Music ofWorld(int world) => const [mer, prehistoire, volcan, astral][world.clamp(0, 3)];
}

/// Son et vibrations, avec les réglages du joueur. Si l'audio n'est pas disponible
/// (tests, téléphone muet), tout reste silencieux sans erreur.
class Feel {
  static bool soundOn = true;
  static bool musicOn = true;

  /// Volumes choisis par le joueur, de 0 à 1.
  static double soundVolume = 1;
  static double musicVolume = 0.7;

  /// Allège les éclairs, les secousses et les flashs de couleur.
  static bool calmEffects = false;

  /// Après la plongée : un seul écran résumé au lieu des fenêtres qui se suivent.
  static bool shortReport = false;
  static bool hapticsOn = true;

  /// 60 : aussi fluide que l'écran le permet (90 ou 120 compris). 30 : pour économiser la batterie.
  static int targetFps = 60;

  static final _sounds = SoundBank();
  static LoopTrack? _ambient;
  static Ambience? _ambience;
  static String? _ambientFile;

  /// Deux lecteurs : la nouvelle musique monte pendant que l'ancienne s'éteint.
  static final List<LoopTrack> _decks = [];
  static int _deck = 0;
  static double _fade = 1;
  static Timer? _fader;
  static Music? _music;
  static int _world = 0;
  static bool _deep = false;
  static bool _boss = false;
  static bool _apex = false;
  static bool _thread = false;
  static bool _paused = false;

  /// Annonces en plongée (clé, intitulé). Le joueur choisit lesquelles s'affichent.
  static List<(String, String)> get announceKinds => [
    ('argente', tr('Poisson argenté', 'Silver fish')),
    ('dore', tr('Poisson doré', 'Golden fish')),
    ('arcEnCiel', tr('Poisson arc-en-ciel', 'Rainbow fish')),
    ('fantome', tr('Poisson fantôme', 'Ghost fish')),
    ('shiny', tr('Couleur alternative', 'Alternate color')),
    ('legendaire', tr('Poisson légendaire', 'Legendary fish')),
    ('boss', 'Boss'),
    ('recherche', tr('Poisson recherché', 'Wanted fish')),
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
    musicOn = prefs.getBool('reglage_musique') ?? true;
    soundVolume = (prefs.getDouble('reglage_volume_sons') ?? 1).clamp(0.0, 1.0);
    musicVolume = (prefs.getDouble('reglage_volume_musique') ?? 0.7).clamp(0.0, 1.0);
    calmEffects = prefs.getBool('reglage_effets_calmes') ?? false;
    shortReport = prefs.getBool('reglage_bilan_reduit') ?? false;
    hapticsOn = prefs.getBool('reglage_vibration') ?? true;
    // Sur navigateur, l'ancien défaut était 30 FPS : une nouvelle clé repasse tout le monde à 60 FPS une fois,
    // tout en gardant le choix manuel si le joueur redescend à 30 ensuite.
    final fpsKey = kIsWeb ? 'reglage_fps_web_v2' : 'reglage_fps';
    final fps = prefs.getInt(fpsKey) ?? 60;
    targetFps = fps >= 60 ? 60 : 30;
    final ann = prefs.getStringList('reglage_annonces');
    if (ann != null) announces = ann.toSet();
    try {
      // Le son de l'intro d'abord : le téléphone les décode un par un, il ne doit pas faire la queue.
      await _introLoad?.timeout(const Duration(seconds: 3), onTimeout: () => false);
      await _sounds.load([
        ...Sfx.values.map((s) => s.file),
        for (final v in _announcedVariants) 'var_$v',
      ]);
      // La bulle ne sert qu'aux boss : ses sons se chargent derrière, sans retarder le démarrage.
      _sounds.load(_bubbleSounds).ignore();
      _ambient = LoopTrack();
      for (var i = 0; i < 2; i++) {
        _decks.add(LoopTrack());
      }
    } catch (_) {
      // Pas d'audio : le jeu continue en silence.
    }
  }

  static bool _introStopped = false;
  static Future<bool>? _introLoad;

  /// Le son de l'intro, chargé à part et avant tous les autres (demandé dès main) : elle commence avant que [init]
  /// soit fini. Faux si le joueur a coupé les sons.
  static Future<bool> loadIntro() => _introLoad ??= _loadIntro();

  static Future<bool> _loadIntro() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final on = prefs.getBool('reglage_son') ?? true;
      soundVolume = (prefs.getDouble('reglage_volume_sons') ?? 1).clamp(0.0, 1.0);
      if (!on || soundVolume <= 0) return false;
      await _sounds.load(['intro']);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sur le site, reste muet tant que le navigateur n'a pas laissé démarrer le son.
  static void playIntro() {
    if (_introStopped) return;
    try {
      _sounds.play('intro', soundVolume);
    } catch (_) {}
  }

  static void stopIntro() {
    _introStopped = true;
    try {
      _sounds.stop('intro');
    } catch (_) {}
  }

  /// Plongée regardée : ce que joue le plongeur, à rejouer chez ses spectateurs. Null hors plongée.
  static List<List<Object>>? echo;

  static void _echo(List<Object> e) {
    final list = echo;
    if (list != null && list.length < 16) list.add(e);
  }

  /// Rejoue un son ou une vibration reçus d'un ami.
  static void replay(List<dynamic> e) {
    switch (e) {
      case ['s', String name]:
        final s = Sfx.values.where((x) => x.name == name).firstOrNull;
        if (s != null) play(s);
      case ['b', String name]:
        bubble(name);
      case ['bx']:
        stopBubble();
      case ['r', String variant]:
        rare(variant);
      case ['c', String name]:
        cry(name);
      case ['cx', String name]:
        hushCry(name);
      case ['h', 0]:
        light();
      case ['h', 1]:
        medium();
      case ['h', 2]:
        heavy();
    }
  }

  static void play(Sfx s, {double volume = 1, double rate = 1}) {
    _echo(['s', s.name]);
    if (!soundOn || soundVolume <= 0) return;
    try {
      _sounds.play(s.file, volume * soundVolume, rate);
    } catch (_) {}
  }

  /// La bande-son de la bulle des boss (tool/make_bubble_sounds.py).
  static final _bubbleSounds = [
    for (var i = 0; i <= 6; i++) 'bulle_monte_$i',
    for (var i = 1; i <= 6; i++) 'bulle_casse_$i',
    for (var i = 0; i <= 6; i++) 'bulle_fin_$i',
  ];

  static void bubble(String name) {
    _echo(['b', name]);
    if (!soundOn || soundVolume <= 0) return;
    try {
      _sounds.play(name, soundVolume);
    } catch (_) {}
  }

  /// La bulle est passée au doigt : son grondement et ses craquements se taisent.
  static void stopBubble() {
    _echo(['bx']);
    for (final name in _bubbleSounds) {
      if (!name.startsWith('bulle_fin')) _sounds.stop(name);
    }
  }

  /// Musique et ambiance en retrait le temps d'une bulle, pour qu'on l'entende bien.
  static void duck(bool on) {
    final level = on ? 0.2 : 1.0;
    if (_duck == level) return;
    _duck = level;
    _ambient?.setVolume(_ambientVolume).catchError((_) {});
    _refreshMusic();
  }

  static double _duck = 1;

  /// Variantes qui ont leur propre annonce.
  static const _announcedVariants = ['argente', 'dore', 'arcEnCiel', 'fantome', 'shiny'];

  /// L'annonce d'une variante rare ; le scintillement commun pour le reste.
  static void rare(String variant) {
    if (_announcedVariants.contains(variant)) _echo(['r', variant]);
    if (!_announcedVariants.contains(variant)) return play(Sfx.rarete);
    if (!soundOn || soundVolume <= 0) return;
    try {
      _sounds.play('var_$variant', soundVolume);
    } catch (_) {}
  }

  /// Les cris de boss sont nombreux : chacun n'est chargé qu'à la première rencontre.
  static final Map<String, Future<void>> _cries = {};

  static Future<void>? _loadCry(String name) {
    // Pas d'audio : rien à charger.
    if (_ambient == null) return null;
    return _cries[name] ??= _sounds.load([name]).catchError((Object _) {
      _cries.remove(name);
    });
  }

  /// Le cri d'un boss (nom donné par bossCry, lib/data/boss_voices.dart).
  static void cry(String name, {double volume = 1}) {
    _echo(['c', name]);
    if (!soundOn || soundVolume <= 0) return;
    _loadCry(name)?.then((_) => _sounds.play(name, volume * soundVolume)).catchError((Object _) {});
  }

  /// Coupe le cri d'un boss encore en cours, pour qu'il ne se mélange pas au son qui suit.
  static void hushCry(String name) {
    _echo(['cx', name]);
    if (_cries.containsKey(name)) _sounds.stop(name);
  }

  /// Boucle d'ambiance (vagues ou grondement) et musique du lieu.
  static Future<void> ambience(Ambience a, {int world = 0}) async {
    // Sous l'eau, chaque monde a son propre fond sonore.
    final file = a == Ambience.fond && world > 0 ? 'ambiance_fond_${world.clamp(1, 3)}' : 'ambiance_${a.name}';
    final moved = _ambientFile != file;
    _ambientFile = file;
    _ambience = a;
    _world = world;
    _deep = false;
    _boss = false;
    _apex = false;
    _thread = false;
    duck(false);
    _chooseMusic();
    final p = _ambient;
    if (p == null || !moved) return;
    try {
      await p.loadSound(file);
      if (_ambientFile != file) return;
      await p.setVolume(_ambientVolume);
      if (soundOn && !_paused) await p.resume();
    } catch (_) {}
  }

  /// En plongée : le combat de boss (en Apex aussi) et les grands fonds ont leur propre thème.
  /// [thread] : un combat où l'on tire un fil, dont le thème Apex n'a pas le battement de cœur (Romain, 27/12).
  static void scene({required bool boss, required bool deep, bool apex = false, bool thread = false}) {
    if (boss == _boss && deep == _deep && apex == _apex && thread == _thread) return;
    _thread = thread;
    _boss = boss;
    _apex = apex;
    _deep = deep;
    _chooseMusic();
  }

  static double get _ambientVolume => (_ambience == Ambience.surface ? 0.22 : 0.26) * soundVolume * _duck;

  static bool get _musicPlays => musicOn && musicVolume > 0 && !_paused;

  static void _chooseMusic() {
    final m = _ambience == Ambience.surface
        ? Music.surface
        : _boss
            ? (_apex ? (_thread ? Music.apexFil : Music.apex) : Music.boss)
            : _deep
                ? Music.abysses
                : Music.ofWorld(_world);
    if (m == _music || _decks.length < 2) return;
    _music = m;
    _deck = 1 - _deck;
    _fade = 0;
    _startDeck(_decks[_deck], m);
    _fader?.cancel();
    _fader = Timer.periodic(const Duration(milliseconds: 80), (t) {
      _fade = (_fade + 0.05).clamp(0.0, 1.0);
      _mix();
      if (_fade >= 1) {
        t.cancel();
        _quiet(_decks[1 - _deck]);
      }
    });
  }

  static Future<void> _startDeck(LoopTrack p, Music m) async {
    try {
      await p.loadMusic(m.file);
      await p.setVolume(0);
      if (_musicPlays && _music == m) await p.resume();
    } catch (_) {}
  }

  static Future<void> _quiet(LoopTrack p) async {
    try {
      await p.pause();
    } catch (_) {}
  }

  static Future<void> _mix() async {
    try {
      await _decks[_deck].setVolume(musicVolume * _duck * 0.75 * _fade);
      await _decks[1 - _deck].setVolume(musicVolume * _duck * 0.75 * (1 - _fade));
    } catch (_) {}
  }

  static Future<void> _refreshMusic() async {
    if (_decks.length < 2 || _music == null) return;
    try {
      if (_musicPlays) {
        await _mix();
        await _decks[_deck].resume();
      } else {
        for (final d in _decks) {
          await d.pause();
        }
      }
    } catch (_) {}
  }

  /// L'appli passe en arrière-plan ou revient.
  static void setPaused(bool paused) {
    _paused = paused;
    _refreshAmbient();
    _refreshMusic();
  }

  static void setSound(bool on) {
    soundOn = on;
    _refreshAmbient();
    _saveBool('reglage_son', on);
  }

  static void setMusic(bool on) {
    musicOn = on;
    _refreshMusic();
    _saveBool('reglage_musique', on);
  }

  static void setSoundVolume(double v) {
    soundVolume = v;
    _ambient?.setVolume(_ambientVolume).catchError((_) {});
    SharedPreferences.getInstance().then((p) => p.setDouble('reglage_volume_sons', v));
  }

  static void setMusicVolume(double v) {
    musicVolume = v;
    _refreshMusic();
    SharedPreferences.getInstance().then((p) => p.setDouble('reglage_volume_musique', v));
  }

  static void setCalmEffects(bool on) {
    calmEffects = on;
    _saveBool('reglage_effets_calmes', on);
  }

  static void setShortReport(bool on) {
    shortReport = on;
    _saveBool('reglage_bilan_reduit', on);
  }

  static void _saveBool(String key, bool v) {
    SharedPreferences.getInstance().then((p) => p.setBool(key, v));
  }

  static void setHaptics(bool on) {
    hapticsOn = on;
    SharedPreferences.getInstance().then((p) => p.setBool('reglage_vibration', on));
  }

  static void setTargetFps(int fps) {
    targetFps = fps >= 60 ? 60 : 30;
    final fpsKey = kIsWeb ? 'reglage_fps_web_v2' : 'reglage_fps';
    SharedPreferences.getInstance().then((p) => p.setInt(fpsKey, targetFps));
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
    _echo(['h', 0]);
    if (hapticsOn) HapticFeedback.lightImpact();
  }

  static void medium() {
    _echo(['h', 1]);
    if (hapticsOn) HapticFeedback.mediumImpact();
  }

  static void heavy() {
    _echo(['h', 2]);
    if (hapticsOn) HapticFeedback.heavyImpact();
  }

  static void select() {
    if (hapticsOn) HapticFeedback.selectionClick();
  }
}
