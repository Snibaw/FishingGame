import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

import '../data/species.dart';

/// Images du jeu (style 2, rendues en 3D), chargées au démarrage.
/// Si une image manque, le jeu dessine la version vectorielle à la place.
/// Pose un dessin des combats dans [to]. [tint] le colore (dessins clairs), [src] n'en prend qu'un morceau.
void drawFx(ui.Canvas canvas, String name, ui.Rect to, {double alpha = 1, ui.Color? tint, ui.Rect? src}) {
  final img = Sprites.fx[name];
  if (img == null || alpha <= 0) return;
  final paint = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium
    ..color = ui.Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
  if (tint != null) paint.colorFilter = ui.ColorFilter.mode(tint, ui.BlendMode.modulate);
  canvas.drawImageRect(img, src ?? ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), to, paint);
}

/// Le même, centré sur [at] : [width] de large, proportions du dessin gardées.
void drawFxAt(ui.Canvas canvas, String name, ui.Offset at, double width, {double angle = 0, double alpha = 1, ui.Color? tint}) {
  final img = Sprites.fx[name];
  if (img == null) return;
  canvas.save();
  canvas.translate(at.dx, at.dy);
  if (angle != 0) canvas.rotate(angle);
  drawFx(canvas, name, ui.Rect.fromCenter(center: ui.Offset.zero, width: width, height: width * img.height / img.width), alpha: alpha, tint: tint);
  canvas.restore();
}

class Sprites {
  Sprites._();

  static ui.Image? boat;
  /// La bouée qui tient la planche du record, à la surface.
  static ui.Image? buoy;
  static ui.Image? bgSurface;
  static ui.Image? seabed;

  /// Outils du combat au marteau.
  static ui.Image? anvil, hammer;

  /// Dessins des combats de boss (assets/sprites/fx), voir [drawFx].
  static final Map<String, ui.Image> fx = {};
  static const _fx = [
    'gencive_haut', 'gencive_bas', 'ver_tete', 'ver_anneau', 'ver_eteint', 'coeur', 'barre_rouge', 'barre_doree', 'cheminee', 'couvercle',
    'scie', 'oeil_jaune', 'oeil_rouge', 'moulinet', 'manivelle', 'mine', 'os', 'encre', 'tourbillon', 'mur', 'vanne', 'acide', 'etoile',
    'roc_lave_1', 'roc_lave_2', 'roc_lave_3', 'roc_froid', 'roc_grotte_1', 'roc_grotte_2', 'roc_cristal', 'roc_clair_1', 'roc_clair_2', //
    'eau_1', 'eau_2', 'bulle', 'algue_1', 'algue_2', 'boule_lave', 'cendre', 'filet_titan_ouvert', 'filet_titan_ferme', //
    'cetus_ouvert', 'cetus_rocher', 'cetus_mine', 'vortex_or', 'anneau_trounoir', 'fissure_lave_1', 'fissure_lave_2', 'etoile_variante', 'lanterne_plongee',
  ];
  static final Map<String, ui.Image> fish = {};

  /// Morceaux de boss dessinés à part (assets/sprites/parts) : le serpent, le tentacule, les pinces et le rostre.
  static final Map<String, ui.Image> parts = {};
  static const _parts = [
    'serpent_tete', 'serpent_tete_ouverte', 'serpent_corps', 'serpent_queue', 'serpent_nageoire', //
    'tentacule', 'pince_ouverte', 'pince_fermee', 'rostre',
  ];


  /// Position de la bouche de chaque poisson, en pixels de l'image.
  static final Map<String, ui.Offset> fishMouth = {};

  /// Dangers de zone et mouette (oursin, meduse, anguille, mouette_haut, mouette_bas).
  static final Map<String, ui.Image> hazards = {};

  /// Images de bateaux déjà dessinées (dossier assets/sprites/boats) : flotte et skins du bateau principal.
  /// Un nom absent garde le dessin d'avant.
  static final Map<String, ui.Image> boats = {};

  /// Repères des bateaux, en pixels de l'image : où s'assoit le marin, la ligne de flottaison, et s'il y a déjà une caisse.
  static final Map<String, ({ui.Offset seat, double deck, double shift, double waterline, bool crate, List<ui.Offset> rim, ui.Path? front})> boatMarks = {};

  /// Marins qui pêchent (dossier assets/sprites/persos), à l'échelle des bateaux, sans leur canne : leur assise, le
  /// haut de leur poing ([grip]) et la place du bout de la canne ([tip]).
  static final Map<String, ({ui.Image image, ui.Offset seat, ui.Offset grip, ui.Offset tip})> persos = {};

  /// Les cannes (dossier assets/sprites/rods), dessinées derrière le marin : leur prise et leur bout, dans leur image.
  static final Map<String, ({ui.Image image, ui.Offset grip, ui.Offset tip})> rods = {};

  /// La caisse glissée sous un vieux marin quand le bateau n'en a pas.
  static ui.Image? crate;

  /// Mât de chaque bateau, où flotte le fanion de l'équipage, en pixels de l'image.
  static final Map<String, ui.Offset> flagMarks = {};

  /// Hameçons à gagner (dossier assets/sprites/hooks), avec le centre de leur anneau en pixels de l'image.
  static final Map<String, (ui.Image, ui.Offset)> hooks = {};

  /// Les boules de magma de la coop (assets/sprites/coop).
  static final Map<String, ui.Image> coop = {};

  /// Décors (assets/sprites/decor), nommés « monde_nom ». Le 5 regroupe les objets : grotte, coffres, portails...
  static final Map<String, ui.Image> decor = {};
  static const _decor = [
    'banc,baleine,baleine2,monts,arche,carcasse',
    'banc,plesiosaure,mosasaure,monts,arche,carcasse',
    'volcan,volcan2,monts,arche,anneau,dragon',
    'baleine,constellation,nebuleuse,eclipse,planete,galaxie',
    'grotte,coffre,groscoffre,bouteille,portail,portail_or,trounoir,meteore,perle,nid',
  ];

  /// Ne garde que les décors du monde où l'on pêche, plus les objets.
  static Future<void> _loadDecor(int world) async {
    decor.removeWhere((k, _) => !k.startsWith('${world + 1}_') && !k.startsWith('5_'));
    for (final w in [world + 1, 5]) {
      await Future.wait([
        for (final n in _decor[w - 1].split(','))
          if (!decor.containsKey('${w}_$n'))
            _image('assets/sprites/decor/${w}_$n.webp').then((i) {
              if (i != null && (w == 5 || _focus == world)) decor['${w}_$n'] = i;
            }),
      ]);
    }
  }

  /// Largeur des poissons des autres mondes : assez pour le bestiaire et l'aquarium.
  static const _smallWidth = 256;

  /// Monde dont les poissons sont en pleine définition. Tout garder en grand prendrait près de 170 Mo.
  static int? _focus;
  static Map<String, dynamic> _fishMeta = const {};

  /// Image de poisson : les mondes où elle sert (une coquille fermée suit son espèce).
  static final Map<String, Set<int>> _worldsOf = () {
    final m = <String, Set<int>>{};
    for (final s in allSpecies) {
      (m[s.spriteId ?? s.id] ??= {}).add(s.world);
    }
    // Le boss errant rôde dans tous les mondes.
    m[skeletonId] = {0, 1, 2, 3};
    return m;
  }();
  static bool _inWorld(String key, int world) =>
      _worldsOf[key.endsWith('_ferme') ? key.substring(0, key.length - 6) : key]?.contains(world) ?? false;

  /// Passe les poissons de [world] en pleine définition, puis réduit tous les autres derrière, sans faire attendre.
  static Future<void> focus(int world) async {
    if (_focus == world) return;
    _focus = world;
    unawaited(_loadDecor(world));
    final here = <String>[], away = <String>[];
    for (final MapEntry(key: k, value: e) in _fishMeta.entries) {
      final width = fish[k]?.width, full = ((e as Map<String, dynamic>)['w'] as num?)?.toInt() ?? 0;
      if (_inWorld(k, world)) {
        if (width == null || width < full) here.add(k);
      } else if (width == null || width > _smallWidth) {
        away.add(k);
      }
    }
    await _batch(here, world);
    unawaited(_batch(away, world));
  }

  // Huit à la fois : plus rapide qu'une par une, sans tout décoder d'un coup.
  static Future<void> _batch(List<String> keys, int world) async {
    for (var i = 0; i < keys.length; i += 8) {
      if (_focus != world) return; // Monde changé entre-temps : l'autre appel prend la suite.
      await Future.wait(keys.sublist(i, i + 8 > keys.length ? keys.length : i + 8).map((k) => _fish(k, world)));
    }
  }

  static Future<void> _fish(String key, int world) async {
    final e = _fishMeta[key] as Map<String, dynamic>;
    final full = (e['w'] as num?)?.toDouble();
    final small = !_inWorld(key, world) && full != null && full > _smallWidth;
    final img = await _image('assets/sprites/fish/$key.webp', width: small ? _smallWidth : null);
    if (img == null || _focus != world) return;
    final m = (e['mouth'] as List?)?.cast<num>();
    final k = full == null ? 1.0 : img.width / full;
    fishMouth[key] = m == null ? ui.Offset(img.width.toDouble(), img.height / 2) : ui.Offset(m[0] * k, m[1] * k);
    fish[key] = img;
  }

  /// Ciels dessinés des mondes 2 à 4 (la mer a le sien : [bgSurface]), par numéro de monde.
  static final Map<int, ui.Image> skies = {};

  /// Dessins posés directement sur la toile : boutons et objets de la plongée.
  static final Map<String, ui.Image> icons = {};
  static const _diveIcons = [
    'p_bulle_air', 'p_coup_filet', 'p_hamecon_collant', 'p_gros_hamecon', 'p_sonar_flash', 'p_bouclier', 'p_souffle_profond', 'p_repulsif', //
    'p_grappin', 'p_onde_choc', 'p_remontee', 'p_turbo', 'p_ralenti', 'p_leurre', 'p_gel', 'p_appat_dore', 'pilote_auto', 'jumeau', 'banc_or', 'p_filet_titan',
    'coup_de_plomb', 'ciseaux', 'coop_cadenas', 'piece', 'piece_tranche', 'ecaille_or', 'chevron', 'double_chevron',
    'ile_palmier', 'ile_phare', 'ile_epave', 'bouee', 'recif', 'monde_volcan', 'monde_astral', // la route des récompenses
    'coin', 'scale', 'xp', // la pluie de la bulle des boss
  ];

  /// Charge tout ; les poissons de [world] d'abord, les autres arrivent derrière sans faire attendre.
  /// Le devant d'un bateau : ses morceaux, réunis en un seul contour. Tous tournent dans le même sens, sinon deux
  /// morceaux qui se recouvrent se creusent l'un l'autre.
  static ui.Path? _front(List<dynamic>? polys) {
    if (polys == null) return null;
    final path = ui.Path();
    for (final poly in polys) {
      final q = [for (final xy in poly as List) _point(xy)];
      var area = 0.0;
      for (var i = 0; i < q.length; i++) {
        final a = q[i], b = q[(i + 1) % q.length];
        area += a.dx * b.dy - b.dx * a.dy;
      }
      path.addPolygon(area < 0 ? q.reversed.toList() : q, true);
    }
    return path;
  }

  static Future<void> load({int world = 0}) async {
    Map<String, dynamic> meta = {};
    try {
      meta = jsonDecode(await rootBundle.loadString('assets/sprites/sprites.json')) as Map<String, dynamic>;
    } catch (_) {
      return; // Pas d'images : tout reste dessiné en code.
    }
    await Future.wait([
      _image('assets/sprites/boat.webp').then((i) => boat = i),
      _image('assets/sprites/bouee.webp').then((i) => buoy = i),
      _image('assets/sprites/persos/caisse.webp').then((i) => crate = i),
      for (final MapEntry(key: n, value: m) in (meta['persos'] as Map<String, dynamic>? ?? const {}).entries)
        _image('assets/sprites/persos/$n.webp').then((i) {
          if (i != null) persos[n] = (image: i, seat: _point((m as Map<String, dynamic>)['seat']), grip: _point(m['grip']), tip: _point(m['tip']));
        }),
      _image('assets/sprites/bg_surface.webp').then((i) => bgSurface = i),
      _image('assets/sprites/seabed.webp').then((i) => seabed = i),
      for (final (world, n) in const [(1, 'prehistoire'), (2, 'volcan'), (3, 'astral'), (4, 'fosse')])
        _image('assets/sprites/ciel_$n.webp').then((i) {
          if (i != null) skies[world] = i;
        }),
      for (final n in _diveIcons)
        _image('assets/ui/icons/$n.webp').then((i) {
          if (i != null) icons[n] = i;
        }),
      for (final n in _parts)
        _image('assets/sprites/parts/$n.webp').then((i) {
          if (i != null) parts[n] = i;
        }),
      _image('assets/sprites/forge/anvil.webp').then((i) => anvil = i),
      _image('assets/sprites/forge/hammer.webp').then((i) => hammer = i),
      for (final n in _fx)
        _image('assets/sprites/fx/$n.webp').then((i) {
          if (i != null) fx[n] = i;
        }),
      for (final MapEntry(key: n, value: m) in (meta['rods'] as Map<String, dynamic>? ?? const {}).entries)
        _image('assets/sprites/rods/$n.webp').then((i) {
          if (i != null) rods[n] = (image: i, grip: _point((m as Map<String, dynamic>)['grip']), tip: _point(m['tip']));
        }),
      for (final n in (meta['boats'] as List? ?? const []).cast<String>())
        _image('assets/sprites/boats/$n.webp').then((i) {
          if (i != null) boats[n] = i;
        }),
      for (final MapEntry(key: n, value: ring) in (meta['hooks'] as Map<String, dynamic>? ?? const {}).entries)
        _image('assets/sprites/hooks/$n.webp').then((i) {
          final [x, y] = (ring as List).cast<num>();
          if (i != null) hooks[n] = (i, ui.Offset(x.toDouble(), y.toDouble()));
        }),
    ]);
    final skins = {
      'classique': meta['boat'] as Map<String, dynamic>?,
      for (final e in (meta['skins'] as Map<String, dynamic>? ?? {}).entries) e.key: e.value as Map<String, dynamic>,
    };
    for (final MapEntry(key: k, value: m) in skins.entries) {
      if (m == null) continue;
      if (m['flag'] case final List<dynamic> f) flagMarks[k] = _point(f);
      boatMarks[k] = (seat: _point(m['sit'] ?? m['seat']), deck: _point(m['seat']).dy, shift: (m['shift'] as num? ?? 0).toDouble(), waterline: (m['waterline'] as num).toDouble(), crate: k == 'classique' || m['crate'] == true, rim: [for (final q in m['rim'] as List? ?? const []) _point(q)], front: _front(m['front'] as List?));
    }
    _fishMeta = meta['fish'] as Map<String, dynamic>? ?? const {};
    await focus(world);
    for (final id in (meta['hazards'] as Map<String, dynamic>? ?? {}).keys) {
      final img = await _image('assets/sprites/hazards/$id.webp');
      if (img != null) hazards[id] = img;
    }
    for (final n in const ['magma', 'magma_ronde', 'magma_pics']) {
      final img = await _image('assets/sprites/coop/$n.webp');
      if (img != null) coop[n] = img;
    }
    unawaited(loadTown());
  }

  /// Le requin squelette géant, en deux moitiés (une seule image dépasserait la taille permise par bien des téléphones).
  /// Chargé seulement quand on approche de la profondeur où il surgit.
  static (ui.Image, ui.Image)? shark;
  static Future<void>? _shark;
  // Décodées à moitié : en entier, les deux moitiés prendraient 50 Mo d'un coup, en pleine plongée.
  static Future<void> loadShark() => _shark ??= () async {
        final (a, b) = (
          await _image('assets/sprites/shark/requin_0.webp', width: 1450),
          await _image('assets/sprites/shark/requin_1.webp', width: 1450),
        );
        if (a != null && b != null) shark = (a, b);
      }();

  /// Lieux du port (assets/sprites/town) : un par île, le terrain à bâtir et les passants. Chargés en dernier, ou dès qu'on ouvre le port.
  static final Map<String, ui.Image> town = {};
  static Future<void>? _town;
  static Future<void> loadTown() => _town ??= Future.wait([
        for (final n in const ['quai', 'casiers', 'criee', 'auberge', 'phare', 'fumoir', 'huitres', 'aquarium', 'atelier', 'cale', 'trophees', 'voyage', 'monuments', 'constellations', 'compagnons', 'bathyscaphe', 'chantier', 'passants', 'fanion_bronze', 'fanion_argent', 'fanion_or', 'socle'])
          _image('assets/sprites/town/$n.webp').then((i) {
            if (i != null) town[n] = i;
          }),
      ]);

  /// Portraits des marins qui servent de personnages, chargés quand un équipier monte à bord.
  static final Map<String, ui.Image> sailors = {};
  static final Set<String> _asked = {};
  static void needSailor(String id) {
    if (!_asked.add(id)) return;
    _image('assets/sprites/sailors/$id.webp', width: 200).then((i) {
      if (i != null) sailors[id] = i;
    });
  }

  static ui.Offset _point(Object? p) {
    final [x, y] = (p as List).cast<num>();
    return ui.Offset(x.toDouble(), y.toDouble());
  }

  static Future<ui.Image?> _image(String path, {int? width}) async {
    try {
      final data = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(), targetWidth: width);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}

/// L'étoile des combats de la mer astrale, teintée : [r] comme son rayon moyen, centrée sur [at].
void drawFxStar(ui.Canvas canvas, ui.Offset at, double r, ui.Color color, {double alpha = 1}) {
  final img = Sprites.fx['etoile'];
  if (img == null) return;
  final w = r * 2.6, h = w * img.height / img.width;
  drawFx(canvas, 'etoile', ui.Rect.fromLTWH(at.dx - w / 2, at.dy - h * 0.553, w, h), alpha: alpha, tint: color);
}

/// La gencive d'une grande gueule, de [left] sur [width] : [edge] est le bord où plantent les dents, [side] vaut -1 pour
/// celle du haut, 1 pour celle du bas. [beyond] remplit le fond jusqu'à cette distance.
void drawGum(ui.Canvas canvas, double left, double width, double edge, double side, {double alpha = 1, double beyond = 0}) {
  final name = side < 0 ? 'gencive_haut' : 'gencive_bas';
  final img = Sprites.fx[name];
  if (img == null) return;
  final height = width * img.height / img.width;
  final far = edge + side * height;
  if (beyond > 0) {
    final end = far + side * beyond, start = far - side * 2;
    canvas.drawRect(ui.Rect.fromLTRB(left, start < end ? start : end, left + width, start < end ? end : start),
        ui.Paint()..color = const ui.Color(0xFF3B0A14).withValues(alpha: alpha));
  }
  drawFx(canvas, name, ui.Rect.fromLTRB(left, side < 0 ? far : edge, left + width, side < 0 ? edge : far), alpha: alpha);
}
