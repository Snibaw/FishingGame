import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/species.dart';
import '../data/upgrades.dart';

/// Une prise ramenée à la surface.
class Catch {
  const Catch({
    required this.species,
    required this.sizeCm,
    required this.value,
    required this.xp,
    this.isNew = false,
    this.isRecord = false,
  });

  final Species species;
  final double sizeCm;
  final int value;
  final int xp;
  final bool isNew;
  final bool isRecord;

  /// Tire la taille et calcule la valeur d'une prise.
  static Catch roll(Species s, Random rng, double sellMultiplier) {
    // Taille entre 60 % et 150 % de la moyenne, les grandes tailles étant plus rares.
    final r = rng.nextDouble();
    final factor = 0.6 + 0.9 * pow(r, 2.2);
    final size = s.sizeCm * factor;
    final value = (s.value * factor * factor * sellMultiplier).round().clamp(1, 1 << 31);
    return Catch(species: s, sizeCm: size, value: value, xp: s.xp);
  }
}

class BestiaryEntry {
  BestiaryEntry({this.count = 0, this.bestSize = 0});

  int count;
  double bestSize;

  Map<String, dynamic> toJson() => {'c': count, 'b': bestSize};
  static BestiaryEntry fromJson(Map<String, dynamic> j) =>
      BestiaryEntry(count: j['c'] as int, bestSize: (j['b'] as num).toDouble());
}

/// Toute la progression du joueur, sauvegardée sur le téléphone.
class Player extends ChangeNotifier {
  static const _key = 'save_v1';

  int gold = 0;
  int xp = 0;
  int dives = 0;
  final Map<Upgrade, int> upgrades = {};
  final Map<String, BestiaryEntry> bestiary = {};

  DiveStats get stats => DiveStats.fromLevels(upgrades);

  int levelOf(Upgrade u) => upgrades[u] ?? 0;

  // --- Niveaux ---

  static int xpForLevel(int level) => (12 * pow(level, 1.45)).round();

  int get level {
    var lvl = 1;
    var rest = xp;
    while (rest >= xpForLevel(lvl)) {
      rest -= xpForLevel(lvl);
      lvl++;
    }
    return lvl;
  }

  /// XP déjà gagnée dans le niveau en cours, et XP nécessaire pour le finir.
  (int, int) get levelProgress {
    var lvl = 1;
    var rest = xp;
    while (rest >= xpForLevel(lvl)) {
      rest -= xpForLevel(lvl);
      lvl++;
    }
    return (rest, xpForLevel(lvl));
  }

  // --- Actions ---

  bool canBuy(Upgrade u) => levelOf(u) < u.maxLevel && gold >= u.costAt(levelOf(u));

  void buy(Upgrade u) {
    if (!canBuy(u)) return;
    gold -= u.costAt(levelOf(u));
    upgrades[u] = levelOf(u) + 1;
    _changed();
  }

  /// Enregistre une prise (vente automatique) et renvoie la prise annotée (nouvelle espèce, record).
  Catch registerCatch(Catch c) {
    final entry = bestiary[c.species.id];
    final isNew = entry == null;
    final isRecord = !isNew && c.sizeCm > entry.bestSize;
    final e = bestiary.putIfAbsent(c.species.id, BestiaryEntry.new);
    e.count++;
    if (c.sizeCm > e.bestSize) e.bestSize = c.sizeCm;
    gold += c.value;
    xp += c.xp;
    _changed();
    return Catch(
      species: c.species,
      sizeCm: c.sizeCm,
      value: c.value,
      xp: c.xp,
      isNew: isNew,
      isRecord: isRecord,
    );
  }

  void registerDive() {
    dives++;
    _changed();
  }

  // --- Sauvegarde ---

  void _changed() {
    notifyListeners();
    save();
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_toJson()));
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return;
    try {
      _fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Sauvegarde illisible : on repart de zéro plutôt que de planter.
    }
    notifyListeners();
  }

  Future<void> reset() async {
    gold = 0;
    xp = 0;
    dives = 0;
    upgrades.clear();
    bestiary.clear();
    _changed();
  }

  Map<String, dynamic> _toJson() => {
        'gold': gold,
        'xp': xp,
        'dives': dives,
        'upgrades': {for (final e in upgrades.entries) e.key.name: e.value},
        'bestiary': {for (final e in bestiary.entries) e.key: e.value.toJson()},
      };

  void _fromJson(Map<String, dynamic> j) {
    gold = j['gold'] as int? ?? 0;
    xp = j['xp'] as int? ?? 0;
    dives = j['dives'] as int? ?? 0;
    upgrades.clear();
    (j['upgrades'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final u = Upgrade.values.where((u) => u.name == k);
      if (u.isNotEmpty) upgrades[u.first] = v as int;
    });
    bestiary.clear();
    (j['bestiary'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      if (allSpecies.any((s) => s.id == k)) {
        bestiary[k] = BestiaryEntry.fromJson(v as Map<String, dynamic>);
      }
    });
  }
}
