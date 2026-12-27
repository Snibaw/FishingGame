import 'dart:math';
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../data/coop.dart';
import '../../data/species.dart';
import '../../lang.dart';
import '../fish_painter.dart';
import '../sprites.dart';
import 'coop_run.dart';

part 'team_stages.dart';
part 'boss_stages.dart';
part 'arcade_stages.dart';

CoopStage coopStage(CoopRun run) => switch (run.level.kind) {
      CoopKind.banc => ShoalStage(run),
      CoopKind.silence => SilentStage(run),
      CoopKind.commande => OrderStage(run),
      CoopKind.lignes => LinesStage(run),
      CoopKind.espadons => TwinsStage(run),
      CoopKind.corde => RopeStage(run),
      CoopKind.nautile => NautilusStage(run),
      CoopKind.lanterne => LanternStage(run),
      CoopKind.vannes => GatesStage(run),
      CoopKind.ver => WormStage(run),
      CoopKind.signaux => SignalStage(run),
      CoopKind.devoreur => EaterStage(run),
      CoopKind.orques => OrcaStage(run),
      CoopKind.decoupe => SliceStage(run),
      CoopKind.rafale => BurstStage(run),
      CoopKind.fil => ThreadStage(run),
      CoopKind.moulinet => ReelStage(run),
    };

/// Les petits poissons de chaque monde, pour les défis de pêche et de descente.
List<Species> _shoal(int world) => [
      for (final id in const [
        ['sardine', 'maquereau', 'dorade', 'poisson_clown'],
        ['pikaia', 'trilobite', 'sacabambaspis', 'dipterus'],
        ['gobie_soufre', 'crevette_braise', 'blennie_cendre', 'perche_basalte'],
        ['vairon_etoile', 'anchois_aurore', 'papillon_lune', 'hippocampe_comete'],
      ][world])
        _s(id)
    ];

/// Rayon de la pointe de l'hameçon, pour les prises (large) et pour les dangers (juste).
const _reach = 13.0, _touch = 5.0;

/// Un poisson qui traverse : sa place se calcule d'après l'heure seule, donc pareille chez tous.
class _Swimmer {
  _Swimmer(this.id, this.kind, this.from, this.y, this.dir, this.speed, this.size, this.phase);
  final String id;

  /// Rang de l'espèce dans la liste du défi.
  final int kind;
  final double from, y, dir, speed, size, phase;

  double get until => from + (coopW + 2 * size) / speed;
  bool seen(double t) => t >= from && t <= until;
  Offset at(double t) {
    final x = -size + speed * (t - from);
    return Offset(dir > 0 ? x : coopW - x, y + sin(t * 1.7 + phase) * 9);
  }
}

bool _inside(Offset p, Offset c, double halfW, double halfH) {
  final dx = (p.dx - c.dx) / halfW, dy = (p.dy - c.dy) / halfH;
  return dx * dx + dy * dy < 1;
}

Species _s(String id) => speciesById(id);

/// Une mer pleine de poissons qui passent : la base du grand banc et de la commande.
abstract class _SeaStage extends CoopStage {
  _SeaStage(super.run, this.kinds, double flow) {
    final d = CoopDice(run.seed);
    // De quoi remplir la mer dès le départ, puis un flot régulier jusqu'au bout.
    var from = -3.5;
    for (var k = 0; from < run.level.seconds; k++) {
      final size = d.between(52, 68);
      fish.add(_Swimmer('f$k', kindOf(k, d), from, d.between(150, coopH - 50), d.next() < 0.5 ? -1 : 1, d.between(55, 105) * run.level.speed, size, d.next() * 6));
      from += d.between(0.6, 1.4) / flow;
    }
  }
  final List<Species> kinds;
  final List<_Swimmer> fish = [];
  int kindOf(int k, CoopDice d);

  /// Oursins qui traversent la mer, de gauche à droite, de droite à gauche, de haut en bas et de bas en haut.
  final List<_Urchin> _urchins = [];

  /// Un oursin toutes les [first] secondes au début, toutes les [last] à la fin.
  void addUrchins(double first, double last) {
    final d = CoopDice(run.seed + 7);
    var from = 2.5, side = d.upTo(4);
    while (from < run.level.seconds) {
      // Chaque côté à son tour : aucun bord n'est tranquille.
      final horizontal = side.isEven;
      _urchins.add(_Urchin(from, side, horizontal ? d.between(170, coopH - 40) : d.between(30, coopW - 30), d.between(58, 98) * run.level.speed, d.next() * 6));
      side = (side + 1) % 4;
      from += (first + (last - first) * from / run.level.seconds) * d.between(0.8, 1.2);
    }
  }

  Iterable<Offset> _danger(double t) sync* {
    for (final u in _urchins) {
      if (t < u.from) continue;
      final gone = (t - u.from) * u.speed - 30, sway = sin((t - u.from) * 1.6 + u.phase) * 24;
      final span = u.side.isEven ? coopW : coopH;
      if (gone > span + 40) continue;
      final along = u.side < 2 ? gone : span - gone;
      yield u.side.isEven ? Offset(along, u.lane + sway) : Offset(u.lane + sway, along);
    }
  }

  bool stung(double t) => _danger(t).any((p) => (p - run.hook).distance < 19 + _touch);

  /// Pour les essais : les oursins sur le trajet jusqu'à [p], puis là-bas.
  double urchinCost(Offset p, double t, double away) {
    var c = 0.0;
    for (final s in const [0.04, 0.1, 0.18, 0.28, 0.4, 0.55, 0.75]) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      if (_danger(t + s).any((u) => (u - at).distance < 36)) c += 12 * (1 - s);
    }
    return c;
  }

  void drawDanger(Canvas canvas, Offset p, double t) => drawUrchin(canvas, p, t);

  Iterable<_Swimmer> visible(double t) => fish.where((f) => f.seen(t));

  @override
  int fishTaken(int i) => fish.where((f) => run.takes[f.id]?.$1 == i && good(f.id, i)).length;
  bool wants(_Swimmer f) => true;

  @override
  void tick(double t) {
    for (final f in visible(t)) {
      if (run.gone(f.id) || !wants(f)) continue;
      final s = kinds[f.kind];
      if (_inside(run.hook, f.at(t), f.size / 2 + _reach, max(12, f.size * s.bodyRatio / 2) + _reach)) run.take(f.id);
    }
  }

  final Map<String, (Offset, double, int)> _pops = {};

  @override
  void draw(Canvas canvas, double t) {
    for (final f in visible(t)) {
      if (run.takes[f.id] case (final by, final at)?) {
        _pops[f.id] ??= (f.at(at), t, by);
        continue;
      }
      if (run.gone(f.id)) continue;
      under(canvas, f, t);
      drawFish(canvas, kinds[f.kind], f.at(t), length: f.size, dir: f.dir, wobble: t * 7 + f.phase, showMouth: false);
    }
    _pops.removeWhere((_, p) => t - p.$2 > 0.6);
    _pops.forEach((id, p) {
      final k = (t - p.$2) / 0.6;
      canvas.drawCircle(
          p.$1,
          12 + 26 * k,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * (1 - k)
            ..color = (good(id, p.$3) ? coopColors[p.$3] : const Color(0xFFFF3B3B)).withValues(alpha: 1 - k));
    });
    for (final u in _danger(t)) {
      drawDanger(canvas, u, t);
    }
  }

  void under(Canvas canvas, _Swimmer f, double t) {}

  /// Le poisson pris sous ce nom ; null pour un nom qui n'en désigne aucun.
  _Swimmer? _named(String id) => switch (id.startsWith('f') ? int.tryParse(id.substring(1)) : null) {
        final k? when k >= 0 && k < fish.length => fish[k],
        _ => null,
      };

  int count(bool Function(int kind, int by) ok) => run.takes.entries.where((e) => _named(e.key) != null && ok(_named(e.key)!.kind, e.value.$1)).length;
}

// --- 1. Le grand banc ---

class ShoalStage extends _SeaStage {
  ShoalStage(CoopRun run) : super(run, _shoal(run.level.world), bancFlow * run.players) {
    addUrchins(1.3 * urchinGap, 0.55 * urchinGap);
  }

  /// Espacement des oursins.
  double get urchinGap => 1;

  @override
  int kindOf(int k, CoopDice d) => d.upTo(4);

  @override
  double cost(Offset p, double t, double away) {
    final near = visible(t).where((f) => !run.gone(f.id)).map((f) => (f.at(t + away) - p).distance).fold(400.0, min);
    return urchinCost(p, t, away) + near / 400;
  }

  int get goal => bancGoal * run.players;

  @override
  bool earned(CoopStar s, double t) {
    if (!super.earned(s, t)) return false;
    if (s.rule != StarRule.balanced) return true;
    final by = [for (var i = 0; i < run.players; i++) count((_, who) => who == i)];
    return by.reduce(max) - by.reduce(min) <= s.n;
  }

  @override
  void tick(double t) {
    super.tick(t);
    if (stung(t)) return run.hit('oursin');
    if (run.takes.length >= goal) return run.won();
    if (t >= run.level.seconds) {
      final by = [for (var i = 0; i < run.players; i++) count((_, who) => who == i)];
      run.blame(by.indexOf(by.reduce(min)), 'temps');
    }
  }

  @override
  (int, int)? share(int i) => (count((_, who) => who == i), 0);
  @override
  double progress(double t) => run.takes.length / goal;
  @override
  String label(double t) => '${min(goal, run.takes.length)} / $goal';
}

void drawUrchin(Canvas canvas, Offset p, double t) {
  final img = Sprites.hazards['oursin'];
  if (img == null) {
    canvas.drawCircle(p, 19, Paint()..color = const Color(0xFF3B1A3F));
    return;
  }
  canvas.save();
  canvas.translate(p.dx, p.dy);
  canvas.rotate(sin(t * 0.8 + p.dx) * 0.3);
  canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromCenter(center: Offset.zero, width: 54, height: 54 * img.height / img.width), Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
}

class _Urchin {
  _Urchin(this.from, this.side, this.lane, this.speed, this.phase);
  final double from, lane, speed, phase;

  /// 0 : vient de la gauche, 1 : du haut, 2 : de la droite, 3 : du bas.
  final int side;
}

// --- 2. La descente silencieuse ---

/// Des rangées de poissons qui défilent, chacune avec un passage. Les hameçons descendent tout seuls.
class SilentStage extends CoopStage {
  SilentStage(super.run) {
    final d = CoopDice(run.seed);
    // Hauteur totale descendue, puis une rangée tous les 190, de plus en plus serrées.
    final deep = _fallen(run.level.seconds);
    var y = 760.0;
    while (y < deep + 200) {
      final k = (y / deep).clamp(0.0, 1.0);
      final kind = d.upTo(4);
      _rows.add(_Row(y, kind, (d.next() < 0.5 ? -1 : 1) * d.between(26, 46 + 42 * k) * run.level.speed, d.next() * _span, k < 0.42 ? 3 : 2, d.next() * 6, d.between(1.1, 2.1)));
      y += 205 - 45 * k;
    }
  }
  late final _kinds = run.level.world == 0 ? [_s('sardine'), _s('maquereau'), _s('rouget'), _s('girelle')] : _shoal(run.level.world);
  bool get _meteors => run.level.world == 3;
  static const _size = 58.0, _slot = 74.0, _slots = 7, _span = _slot * _slots;
  final List<_Row> _rows = [];

  /// Vitesse de descente : 95, puis 165 à la fin.
  double _fallen(double t) => (95 * t + 70 * t * t / (2 * run.level.seconds)) * run.level.speed;

  Iterable<Offset> _fishOf(_Row r, double t) sync* {
    final y = r.y - _fallen(max(0, t));
    if (y < -60 || y > coopH + 60) return;
    for (var i = r.gap; i < _slots; i++) {
      // La rangée presse puis traîne : de presque à l'arrêt à près du double de son allure.
      final surge = r.speed * 0.65 / r.surge * sin(t * r.surge + r.phase);
      final x = (r.from + i * _slot + r.speed * t + surge) % _span - (_span - coopW) / 2;
      yield Offset(x, y + sin(t * 2 + i + r.phase) * 5);
    }
  }

  /// Geste commun : les rangées de poissons évitées, les mêmes pour tous.
  @override
  int? tally(int i) => _rows.where((r) => r.y < _fallen(run.wonAt ?? run.level.seconds) + coopH / 2).length;

  @override
  void tick(double t) {
    for (final r in _rows) {
      final h = _meteors ? 13.0 : _size * min(0.5, _kinds[r.kind].bodyRatio) / 2;
      for (final f in _fishOf(r, t)) {
        if (_inside(run.hook, f, _size / 2 - 3 + _touch, max(8, h - 2) + _touch)) return run.hit(_meteors ? 'meteore' : 'poisson');
      }
    }
    // Un court répit : la touche d'un ami dans la dernière image arrive avant la victoire.
    if (t > run.level.seconds + 0.4) run.won();
  }

  @override
  void draw(Canvas canvas, double t) {
    for (final r in _rows) {
      for (final f in _fishOf(r, t)) {
        if (_meteors) {
          drawMeteor(canvas, f, 19, r.speed, t + r.phase);
        } else {
          drawFish(canvas, _kinds[r.kind], f, length: _size, dir: r.speed, wobble: t * 7 + f.dx * 0.02, showMouth: false);
        }
      }
    }
  }

  @override
  double cost(Offset p, double t, double away) {
    // Le trajet jusqu'à [p], puis le temps d'y rester : le premier choc prévu compte d'autant plus qu'il est proche.
    var c = (p.dy - 500).abs() / 4000;
    for (var s = 0.08; s < 1.9; s += 0.11) {
      final at = s < away ? Offset.lerp(run.hook, p, s / away)! : p;
      for (final r in _rows) {
        for (final f in _fishOf(r, t + s)) {
          if (_inside(at, f, _size / 2 + 9, 21)) return c + 8 / (0.3 + s);
        }
      }
    }
    return c;
  }

  @override
  double progress(double t) => (t / run.level.seconds).clamp(0, 1);
  @override
  String label(double t) => '${(_fallen(t.clamp(0, run.level.seconds)) / 22).round()} m';
}

class _Row {
  _Row(this.y, this.kind, this.speed, this.from, this.gap, this.phase, this.surge);
  final double y, speed, from, phase, surge;
  final int kind, gap;
}

// --- 3. La commande ---

class OrderStage extends _SeaStage {
  OrderStage(CoopRun run)
      : super(run, (run.level.world == 0 ? [_s('poisson_clown'), _s('perroquet'), _s('thon'), _s('dorade')] : _shoal(run.level.world)).take(run.players).toList(), orderFlow + orderFlowEach * run.players) {
    addUrchins(2.2, 1.1);
  }

  @override
  int kindOf(int k, CoopDice d) => d.upTo(kinds.length);

  @override
  double cost(Offset p, double t, double away) {
    var near = 400.0, bad = 0.0;
    for (final f in visible(t)) {
      if (run.gone(f.id)) continue;
      final d = (f.at(t + away) - p).distance;
      if (f.kind == run.me) {
        near = min(near, d);
      } else if (d < 58 || (f.at(t + away / 2) - Offset.lerp(run.hook, p, 0.5)!).distance < 52) {
        bad += 3;
      }
    }
    return bad + urchinCost(p, t, away) + near / 400;
  }

  /// Chaque erreur d'un joueur lui reprend aussi une prise : impossible de tout ratisser.
  int _done(int i) => max(0, count((kind, by) => kind == i && by == i) - count((kind, by) => kind != i && by == i));
  int get _wrong => count((kind, by) => kind != by);
  @override
  int get mistakes => _wrong;

  @override
  bool good(String id, int by) => _named(id)?.kind == by;

  @override
  double timeLeft(double t) => max(0, run.level.seconds - t - _wrong * orderPenalty);

  @override
  void tick(double t) {
    if (stung(t)) return run.hit('oursin');
    super.tick(t);
    final by = [for (var i = 0; i < run.players; i++) _done(i)];
    if (by.every((n) => n >= orderGoal)) return run.won();
    if (timeLeft(t) <= 0) run.blame(by.indexOf(by.reduce(min)), 'temps');
  }

  /// Mon espèce brille, pour la trouver d'un coup d'œil.
  @override
  // ignore: library_private_types_in_public_api
  void under(Canvas canvas, _Swimmer f, double t) {
    if (f.kind != run.me) return;
    final c = f.at(t);
    canvas.drawOval(
        Rect.fromCenter(center: c, width: f.size + 22, height: f.size * 0.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = coopColors[run.me].withValues(alpha: 0.55 + 0.25 * sin(t * 5)));
  }

  @override
  (int, int)? share(int i) => (min(orderGoal, _done(i)), orderGoal);
  @override
  double progress(double t) => [for (var i = 0; i < run.players; i++) min(orderGoal, _done(i))].fold(0, (a, b) => a + b) / (orderGoal * run.players);
  @override
  String label(double t) => tr('Pour toi : ${kinds[run.me].name}', 'Yours: ${kinds[run.me].name}');
}

// --- Charges en ligne droite (lignes rouges et espadons) ---

/// Une vague : la ligne s'affiche, puis le boss la traverse. Chaque joueur est visé là où il se trouve au début :
/// il l'annonce au groupe, et tout le monde voit toutes les lignes.
class _Wave {
  _Wave(this.n, this.at, this.warn, this.vertical, this.extra);
  final int n;
  final double at, warn;
  final bool vertical;

  /// Lignes tirées au sort, en plus : (verticale ?, rang).
  final List<(bool, int)> extra;
  double get go => at + warn;
  double get end => go + _Charges.cross + 0.1;
}

mixin _Charges on CoopStage {
  static const cross = 0.55, across = 6, rowCount = 9;
  /// Temps pour annoncer sa place avant que la ligne s'affiche : elle reste ainsi visible tout son préavis.
  static const _aimLead = 0.45, minWarn = 0.5;

  /// Préavis entre la ligne rouge et l'attaque, de [first] à [minWarn] quand [k] va de 0 à 1.
  static double warning(double first, double k) => max(minWarn, first + (minWarn - first) * k);
  // ignore: library_private_types_in_public_api
  List<_Wave> get waves;
  Species get beast;
  double get beastSize => 190;

  static double _slot(bool vertical) => vertical ? coopW / across : coopH / rowCount;

  Set<(bool, int)> _lanes(_Wave w) => {
        ...w.extra,
        for (final e in run.takes.entries)
          if (e.key.startsWith('v${w.n}.') && e.value.$2 < w.at) (w.vertical, int.parse(e.key.split('.')[1])),
      };

  /// Le sens du passage, tiré du rang : tout le monde le voit pareil.
  bool _forward(_Wave w, (bool, int) lane) => (w.n + lane.$2 + (lane.$1 ? 1 : 0)).isEven;

  double _head(_Wave w, double t, double span) => (t - w.go) / cross * (span + beastSize) ;

  int _aimed = -1;

  /// Vise, puis juge. Vrai si je suis touché.
  bool charge(double t) {
    for (final w in waves) {
      if (t < w.at - _aimLead || t > w.end) continue;
      if (_aimed < w.n) {
        _aimed = w.n;
        if (t < w.at - _aimLead / 2) {
          final h = run.hook;
          run.take('v${w.n}.${((w.vertical ? h.dx : h.dy) / _slot(w.vertical)).floor().clamp(0, (w.vertical ? across : rowCount) - 1)}');
        }
      }
      if (t < w.go) continue;
      for (final l in _lanes(w)) {
        final slot = _slot(l.$1), c = (l.$2 + 0.5) * slot, span = l.$1 ? coopH : coopW;
        final side = l.$1 ? run.hook.dx : run.hook.dy, raw = l.$1 ? run.hook.dy : run.hook.dx;
        final along = _forward(w, l) ? raw : span - raw, head = _head(w, t, span);
        if ((side - c).abs() < slot / 2 - 6 && along < head && along > head - beastSize) return true;
      }
    }
    return false;
  }

  double chargeCost(Offset p, double t, double away) {
    var c = 0.0;
    for (final w in waves) {
      if (t < w.at || t > w.end) continue;
      for (final l in _lanes(w)) {
        final slot = _slot(l.$1), mid = (l.$2 + 0.5) * slot;
        if (((l.$1 ? p.dx : p.dy) - mid).abs() < slot / 2 + 2) c += 5;
      }
    }
    return c;
  }

  void drawCharges(Canvas canvas, double t) {
    for (final w in waves) {
      if (t < w.at || t > w.end) continue;
      for (final l in _lanes(w)) {
        final slot = _slot(l.$1), c = (l.$2 + 0.5) * slot;
        final band = l.$1 ? Rect.fromLTWH(c - slot / 2, 0, slot, coopH) : Rect.fromLTWH(0, c - slot / 2, coopW, slot);
        final k = ((t - w.at) / w.warn).clamp(0.0, 1.0);
        canvas.drawRect(band.deflate(3), Paint()..color = const Color(0xFFFF2E2E).withValues(alpha: t < w.go ? 0.16 + 0.3 * k : 0.2));
        canvas.drawRect(
            band.deflate(3),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5
              ..color = const Color(0xFFFF6B5E).withValues(alpha: 0.4 + 0.6 * k));
        if (t < w.go) continue;
        final span = l.$1 ? coopH : coopW, fwd = _forward(w, l);
        final mid = _head(w, t, span) - beastSize / 2, at = fwd ? mid : span - mid;
        canvas.save();
        if (l.$1) {
          canvas.translate(c, at);
          canvas.rotate(fwd ? pi / 2 : -pi / 2);
          drawFish(canvas, beast, Offset.zero, length: beastSize, wobble: t * 16, showMouth: false);
        } else {
          drawFish(canvas, beast, Offset(at, c), length: beastSize, dir: fwd ? 1 : -1, wobble: t * 16, showMouth: false);
        }
        canvas.restore();
      }
    }
  }

  /// [lines] lignes en tout avec celles qui visent les joueurs, sur les deux axes. Il reste toujours au moins deux
  /// colonnes et trois rangées libres, donc des cases où se mettre.
  static List<(bool, int)> crossing(CoopDice d, bool vertical, int lines, int players) {
    final columns = [for (var i = 0; i < across; i++) i], rows = [for (var i = 0; i < rowCount; i++) i];
    var roomColumns = 4 - (vertical ? players : 0), roomRows = 6 - (vertical ? 0 : players);
    final out = <(bool, int)>[];
    for (var i = players; i < lines && roomColumns + roomRows > 0; i++) {
      final column = roomRows == 0 || (roomColumns > 0 && d.next() < 0.4);
      final pool = column ? columns : rows;
      out.add((column, pool.removeAt(d.upTo(pool.length))));
      column ? roomColumns-- : roomRows--;
    }
    return out;
  }
}

// --- 4. Les lignes rouges ---

class LinesStage extends CoopStage with _Charges {
  LinesStage(super.run) {
    final d = CoopDice(run.seed);
    final world = run.level.world;
    var at = 1.2;
    for (var n = 0; at < run.level.seconds - 2; n++) {
      final k = at / run.level.seconds;
      final warn = _Charges.warning((1.35 - 0.1 * world) / run.level.speed, min(1, k * 1.2));
      final vertical = n < 2 ? n.isOdd : d.next() < 0.5;
      // De plus en plus de lignes, jusqu'à huit ; les mondes suivants commencent plus haut.
      final first = world == 0 ? 3 : (world == 3 ? 5 : 4);
      final lines = first + ((8 - first) * min(1.0, k * 1.35)).round();
      final w = _Wave(n, at, warn, vertical, _Charges.crossing(d, vertical, lines, run.players));
      waves.add(w);
      at = w.end + 0.7 - 0.35 * k;
    }
  }
  /// Geste commun : les charges esquivées, les mêmes pour tous.
  @override
  int? tally(int i) => waves.where((w) => w.go < (run.wonAt ?? run.level.seconds)).length;

  @override
  // ignore: library_private_types_in_public_api
  final List<_Wave> waves = [];
  @override
  late final Species beast = _s(const ['boss_barracuda', 'boss_mosasaure', 'boss_requin_obsidienne', 'boss_requin_eclipse'][run.level.world]);

  @override
  void tick(double t) {
    if (charge(t)) return run.hit('ligne');
    if (t > run.level.seconds + 0.4) run.won();
  }

  @override
  void draw(Canvas canvas, double t) => drawCharges(canvas, t);

  @override
  double cost(Offset p, double t, double away) => chargeCost(p, t, away) + (p - Offset(coopW * (run.me + 0.5) / run.players, 400)).distance / 2000;

  @override
  double progress(double t) => (t / run.level.seconds).clamp(0, 1);
  @override
  String label(double t) => tr('Tenez bon !', 'Hold on!');
}

// --- 5. Les Espadons jumeaux ---

/// Un cycle : des charges, puis les deux espadons s'arrêtent. Deux joueurs désignés touchent chacun leur cercle, ensemble.
class _Pause {
  _Pause(this.n, this.open, this.close, this.a, this.b, this.hard);
  final int n;
  final double open, close, hard;
  final Offset a, b;
}

class TwinsStage extends CoopStage with _Charges {
  TwinsStage(super.run) {
    run.score = () => _hits;
    _cycle(1.2);
  }

  /// Une série de charges puis les deux cercles, réglée sur la barre : plus elle est remplie, plus c'est serré.
  /// Elle se construit quand la précédente est finie, avec les mêmes prises chez tous, donc pareil partout.
  void _cycle(double at) {
    final c = _pauses.length, d = CoopDice(run.seed + 101 * c), hard = min(1.0, _hits / life);
    for (var i = 0; i < 2 + (hard >= 0.25 ? 1 : 0); i++) {
      final n = waves.length, vertical = (n + c).isEven;
      final lines = 3 + (5 * min(1.0, hard * 1.25)).round();
      final w = _Wave(n, at, _Charges.warning(1.25, min(1, hard * 1.3)), vertical, _Charges.crossing(d, vertical, lines, run.players));
      waves.add(w);
      at = w.end + 0.55 - 0.3 * hard;
    }
    // Les cercles se montrent avant de s'ouvrir : le temps de se placer.
    final open = at + ready - 0.35 * hard;
    _pauses.add(_Pause(c, open, open + 2.1 - 1.3 * hard, Offset(d.between(60, 150), d.between(190, 640)), Offset(d.between(250, 340), d.between(190, 640)), hard));
  }

  static const ready = 1.1, _ring = 30.0;

  @override
  int? tally(int i) => took(i, 'c');

  @override
  // ignore: library_private_types_in_public_api
  final List<_Wave> waves = [];
  final List<_Pause> _pauses = [];
  @override
  final Species beast = _s('boss_espadon');

  int get life => twinHits + twinHitsEach * run.players;

  @override
  int get mistakes => _pauses.where((p) => p.close < _now && _hitAt(p) == null).length;
  double _now = 0;

  @override
  bool earned(CoopStar s, double t) =>
      super.earned(s, t) &&
      (s.rule != StarRule.sync ||
          _pauses.every((p) {
            final a = run.takes['c${p.n}.0'], b = run.takes['c${p.n}.1'];
            return _hitAt(p) == null || (a!.$2 - b!.$2).abs() <= s.n;
          }));

  /// Écart permis entre les deux touches : de [twinTogether] à la moitié, selon la barre.
  static double together(double hard) => twinTogether * (1 - 0.5 * hard);

  /// Chacun son tour, pour que tout le monde serve.
  int _who(_Pause p, int side) => (2 * p.n + side) % run.players;

  /// Touché : les deux cercles, à moins de [twinTogether] d'écart.
  @override
  double cost(Offset p, double t, double away) {
    for (final x in _pauses) {
      if (t < x.open - ready || t > x.close) continue;
      for (final (side, at) in [x.a, x.b].indexed) {
        if (_who(x, side) == run.me) return chargeCost(p, t, away) + ((p - at).distance - (t < x.open ? _ring + 14 : 0)).abs() / 400;
      }
    }
    return chargeCost(p, t, away) + (p - Offset(coopW * (run.me + 0.5) / run.players, 400)).distance / 2000;
  }

  double? _hitAt(_Pause p) {
    final a = run.takes['c${p.n}.0'], b = run.takes['c${p.n}.1'];
    return a != null && b != null && (a.$2 - b.$2).abs() <= together(p.hard) ? max(a.$2, b.$2) : null;
  }

  bool _missed(_Pause p, double t) => _hitAt(p) == null && [0, 1].any((s) => switch (run.takes['c${p.n}.$s']) { (_, final at) => t > at + together(p.hard), null => false });
  int get _hits => run.kept + _pauses.where((p) => _hitAt(p) != null).length;

  @override
  void tick(double t) {
    _now = t;
    // La marge après les cercles laisse arriver les dernières touches de tous.
    while (_pauses.last.close + 0.8 <= t && _pauses.last.close < run.level.seconds) {
      _cycle(_pauses.last.close + 1.4);
    }
    if (charge(t)) return run.hit('ligne');
    for (final p in _pauses) {
      if (t < p.open || t > p.close || _missed(p, t)) continue;
      for (final (side, at) in [p.a, p.b].indexed) {
        if (_who(p, side) == run.me && (run.hook - at).distance < _ring + _touch) run.take('c${p.n}.$side');
      }
    }
    if (_hits >= life) return run.won();
    if (t > run.level.seconds) run.blame(null, '');
  }

  @override
  void draw(Canvas canvas, double t) {
    drawCharges(canvas, t);
    for (final p in _pauses) {
      if (t < p.open - ready || t > p.close + 0.5) continue;
      final hit = _hitAt(p);
      for (final (side, at) in [p.a, p.b].indexed) {
        // Il arrive de son bord, s'arrête, et repart.
        final come = ((t - p.open + ready) / 0.5).clamp(0.0, 1.0), leave = ((t - p.close) / 0.5).clamp(0.0, 1.0);
        final dir = side == 0 ? 1.0 : -1.0;
        final x = at.dx - dir * (1 - Curves0.out(come)) * 420 - dir * leave * 420;
        final shake = hit != null && t - hit < 0.5 ? sin(t * 70) * 5 : 0.0;
        canvas.save();
        canvas.translate(x + shake, at.dy);
        drawFish(canvas, beast, Offset.zero, length: 210, dir: dir, wobble: t * 5, showMouth: false);
        canvas.restore();
        if (t > p.close || _missed(p, t)) continue;
        final who = _who(p, side), color = coopColors[who], open = t >= p.open, done = run.takes['c${p.n}.$side'] != null;
        canvas.drawCircle(at, _ring, Paint()..color = color.withValues(alpha: done ? 0.85 : (open ? 0.45 : 0.15)));
        canvas.drawCircle(
            at,
            _ring,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = open ? 5 : 3
              ..color = color);
        // L'anneau se referme sur le cercle au moment où il s'ouvre.
        if (!open) {
          canvas.drawCircle(
              at,
              _ring + 46 * (p.open - t) / ready,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 3
                ..color = const Color(0xCCFFFFFF));
        }
      }
    }
  }

  @override
  double progress(double t) => _hits / life;
  @override
  String label(double t) => '${min(_hits, life)} / $life';
}

/// Courbe d'arrivée, sans dépendre de Flutter.
abstract final class Curves0 {
  static double out(double k) => 1 - pow(1 - k, 3).toDouble();
}
