import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

/// Images du jeu (style 2, rendues en 3D), chargées au démarrage.
/// Si une image manque, le jeu dessine la version vectorielle à la place.
class Sprites {
  Sprites._();

  static ui.Image? boat;
  static ui.Image? bgSurface;
  static ui.Image? seabed;
  static final Map<String, ui.Image> fish = {};

  /// Bout de la canne et ligne de flottaison du bateau, en pixels de l'image.
  static ui.Offset boatRodTip = ui.Offset.zero;
  static double boatWaterline = 0;

  /// Position de la bouche de chaque poisson, en pixels de l'image.
  static final Map<String, ui.Offset> fishMouth = {};

  /// Dangers de zone et mouette (oursin, meduse, anguille, mouette_haut, mouette_bas).
  static final Map<String, ui.Image> hazards = {};

  /// Images de bateaux déjà dessinées (dossier assets/sprites/boats) : flotte et skins du bateau principal.
  /// Un nom absent garde le dessin d'avant.
  static final Map<String, ui.Image> boats = {};

  /// Repères des habillages : bout de la canne et ligne de flottaison, en pixels de l'image.
  static final Map<String, (ui.Offset, double)> skinMarks = {};

  /// [first] : poissons à attendre tout de suite. Les autres se chargent derrière (null : on attend tout).
  static Future<void> load({Set<String>? first}) async {
    Map<String, dynamic> meta = {};
    try {
      meta = jsonDecode(await rootBundle.loadString('assets/sprites/sprites.json')) as Map<String, dynamic>;
    } catch (_) {
      return; // Pas d'images : tout reste dessiné en code.
    }
    await Future.wait([
      _image('assets/sprites/boat.png').then((i) => boat = i),
      _image('assets/sprites/bg_surface.png').then((i) => bgSurface = i),
      _image('assets/sprites/seabed.png').then((i) => seabed = i),
      for (final n in (meta['boats'] as List? ?? const []).cast<String>())
        _image('assets/sprites/boats/$n.png').then((i) {
          if (i != null) boats[n] = i;
        }),
    ]);
    final b = meta['boat'] as Map<String, dynamic>?;
    if (b != null) {
      final tip = (b['rodTip'] as List).cast<num>();
      boatRodTip = ui.Offset(tip[0].toDouble(), tip[1].toDouble());
      boatWaterline = (b['waterline'] as num).toDouble();
    }
    (meta['skins'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      final m = v as Map<String, dynamic>;
      final tip = (m['rodTip'] as List).cast<num>();
      skinMarks[k] = (ui.Offset(tip[0].toDouble(), tip[1].toDouble()), (m['waterline'] as num).toDouble());
    });
    final f = meta['fish'] as Map<String, dynamic>? ?? {};
    Future<void> one(MapEntry<String, dynamic> e) async {
      final img = await _image('assets/sprites/fish/${e.key}.png');
      if (img == null) return;
      final m = ((e.value as Map<String, dynamic>)['mouth'] as List?)?.cast<num>();
      fishMouth[e.key] = m == null ? ui.Offset(img.width.toDouble(), img.height / 2) : ui.Offset(m[0].toDouble(), m[1].toDouble());
      fish[e.key] = img;
    }

    // Huit à la fois : plus rapide qu'une par une, sans tout décoder d'un coup.
    Future<void> batch(List<MapEntry<String, dynamic>> l) async {
      for (var i = 0; i < l.length; i += 8) {
        await Future.wait(l.sublist(i, i + 8 > l.length ? l.length : i + 8).map(one));
      }
    }

    final later = [for (final e in f.entries) if (first != null && !first.contains(e.key)) e];
    await batch([for (final e in f.entries) if (first == null || first.contains(e.key)) e]);
    if (later.isNotEmpty) unawaited(batch(later));
    for (final id in (meta['hazards'] as Map<String, dynamic>? ?? {}).keys) {
      final img = await _image('assets/sprites/hazards/$id.png');
      if (img != null) hazards[id] = img;
    }
  }

  static Future<ui.Image?> _image(String path) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}
