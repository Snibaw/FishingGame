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

  static Future<void> load() async {
    Map<String, dynamic> meta = {};
    try {
      meta = jsonDecode(await rootBundle.loadString('assets/sprites/sprites.json')) as Map<String, dynamic>;
    } catch (_) {
      return; // Pas d'images : tout reste dessiné en code.
    }
    boat = await _image('assets/sprites/boat.png');
    bgSurface = await _image('assets/sprites/bg_surface.png');
    seabed = await _image('assets/sprites/seabed.png');
    final b = meta['boat'] as Map<String, dynamic>?;
    if (b != null) {
      final tip = (b['rodTip'] as List).cast<num>();
      boatRodTip = ui.Offset(tip[0].toDouble(), tip[1].toDouble());
      boatWaterline = (b['waterline'] as num).toDouble();
    }
    final f = meta['fish'] as Map<String, dynamic>? ?? {};
    for (final e in f.entries) {
      final img = await _image('assets/sprites/fish/${e.key}.png');
      if (img == null) continue;
      fish[e.key] = img;
      final m = ((e.value as Map<String, dynamic>)['mouth'] as List?)?.cast<num>();
      fishMouth[e.key] = m == null ? ui.Offset(img.width.toDouble(), img.height / 2) : ui.Offset(m[0].toDouble(), m[1].toDouble());
    }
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
