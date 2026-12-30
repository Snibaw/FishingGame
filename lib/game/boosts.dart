part of 'dive_game.dart';

/// Passages accélérés : courant plongeant et grotte (mer), couloir de lave (volcans), couloir étroit (là où la mer se sépare).
enum PathKind { courant, grotte, lave, couloir }

/// Un passage qui serpente vers le bas. Positions en pixels du monde.
class BoostPath {
  BoostPath(this.kind, this.top, this.bottom, this.center, this.swing, this.wave, this.phase, this.half);
  final PathKind kind;
  final double top, center, swing, wave, phase, half;
  double bottom;

  /// Vitesse dans le passage, en mètres par seconde.
  double pace = 0;
  bool done = false;
  double entered = 0;

  /// Depuis combien de temps l'hameçon est à côté, une fois l'entrée passée. Et le calme autour (pixels).
  double off = 0, quiet = 30 * ppm;

  /// Deux chemins : le couloir rapide est à droite (1) ou à gauche (-1). La phase le dit, elle voyage avec le direct.
  double get side => kind == PathKind.couloir && phase.abs() > 1 ? -1 : 1;

  /// Lave touchée : quand et où le couloir s'est éteint (-1 : toujours allumé).
  double lostAt = -1, lostY = 0;

  /// Milieu du passage à la hauteur [y]. Les virages arrivent doucement après l'entrée.
  double xAt(double y) {
    final k = ((y - top) / (wave * 0.5)).clamp(0.0, 1.0);
    return center + swing * k * sin((y - top) / wave * 2 * pi + phase);
  }

  /// Demi-largeur : l'entrée est évasée, pour être vue et prise facilement.
  double halfAt(double y) => half + switch (kind) { PathKind.grotte => 26, PathKind.couloir => 6, _ => 34 } * (1 - ((y - top) / 150).clamp(0.0, 1.0));

  /// Là où la mer se sépare, un mur de roche sépare le couloir d'un côté du passage plein de poissons de l'autre.
  static const wall = 30.0;
  bool holds(double y) => kind == PathKind.couloir && y >= top && y <= bottom;

  /// Face du mur côté poissons. Il est pointu en haut et en bas.
  double wallAt(double y) => xAt(y) - side * (halfAt(y) + wall / 2 + wall / 2 * (min(y - top, bottom - y) / 60).clamp(0.0, 1.0));
}

/// Les façons d'aller plus vite : la jauge d'Élan et son plongeon, dans tous les mondes, puis une par monde.
/// Pendant une descente accélérée, les poissons ordinaires passent à l'arrière-plan et ne se touchent plus.
class DiveBoosts {
  DiveBoosts(this.g);
  final DiveGame g;

  Random get _rng => g.rng;
  double get _w => g.size.x;
  int get _level => g.stats.cards.mechLevel;
  double get _far => 1 + g.stats.hydro;

  /// Ce que le Turbo fait gagner, en mètres, avant Hydrodynamisme. Les cartes gardent leur longueur.
  static const reach = 400.0;

  // --- Règles de la descente (Romain, 26/12) ---

  /// Aucun boost ne dépose à moins de [margin] mètres d'une barrière fermée.
  static const margin = 100.0;

  /// Boosts pris ou posés pendant la plongée : un grand d'abord, puis de plus petits.
  int _used = 0;

  /// Le maximum du joueur dans ce monde, sans dépasser une barrière fermée.
  double get _record {
    var m = g.stats.cards.recordDepth;
    if (!g.stats.hull) m = min(m, trenchDepth);
    if (!g.stats.abyssOpen) m = min(m, abyssDepth);
    return m;
  }

  /// Longueur du prochain boost, en mètres : un quart du record, entre 200 et 800 m, plus l'Hydrodynamisme.
  double get boostMeters => ((_record / 4).clamp(200.0, 800.0) * const [1.2, 1.0, 0.85][min(_used, 2)]).clamp(200.0, 800.0) * _far;

  /// Reste-t-il, sous [y] (pixels), la place pour au moins la moitié d'un boost ?
  bool _roomFor(double y) => _limit - y >= boostMeters / 2 * ppm;

  /// Profondeur (mètres) du premier boost d'une sorte : entre [low] et [high] du record, jamais avant [least].
  /// La tranche est large pour qu'il ne revienne pas au même endroit à chaque plongée (Romain, 30/12).
  double _firstDepth(double least, double low, double high) {
    final d = max(least, _record * (low + (high - low) * _rng.nextDouble()));
    final from = g.stats.startDepth + 100;
    return g.stats.startDepth > 0 && d < from ? from + 600 * _rng.nextDouble() : d;
  }

  /// Boosts de chaque sorte par plongée : un par tranche de 1 000 m du record, arrondi au-dessus (Romain, 26/12).
  int get _quota => max(1, (_record / 1000).ceil());

  /// Profondeur (mètres) du boost suivant après un boost de [start] à [end] : environ 1 000 m plus loin, jamais la même
  /// distance, et toujours une vraie pause après le précédent.
  double _nextBoost(double start, double end) => max(start + 800 + 400 * _rng.nextDouble(), end + 200 + 200 * _rng.nextDouble());

  /// Rien de gros ne se pose au-dessus de [freeY] : une distance, jamais la même, entre deux événements.
  double freeY = 0;
  void reserve(double end) => freeY = max(freeY, end + (30 + 60 * _rng.nextDouble()) * ppm);

  final _picks = <String, (int, int)>{};

  /// Une position parmi [n]. À deux côtés, jamais 3 fois de suite le même ; à trois places, jamais 2 fois de suite.
  int pick(String what, int n, [Random? rng]) {
    rng ??= _rng;
    var k = rng.nextInt(n);
    final last = _picks[what];
    if (last != null && last.$1 == k && last.$2 >= (n == 2 ? 2 : 1)) k = (k + 1 + rng.nextInt(n - 1)) % n;
    _picks[what] = (k, last != null && last.$1 == k ? last.$2 + 1 : 1);
    return k;
  }

  bool side(String what, [Random? rng]) => pick(what, 2, rng) == 1;

  /// Longueur qui règle la vitesse dans un passage : un passage plus long dure plus longtemps, sans aller plus vite.
  static const _paceReach = 300.0;

  // --- Élan ---
  static const grazesToFill = 12;
  double elan = 0;
  bool get elanOpen => _level >= 4;
  bool get elanReady => elanOpen && elan >= 1;
  Offset get elanButton => Offset(44, g.size.y * 0.64 + DiveGame.powerRadius * 2 + 22);

  /// Zone d'appui du bouton, plus large que son rond (le texte « Plonge ! » compris), sans mordre sur le coupe-fil.
  bool onElan(Offset p) {
    final d = p - elanButton;
    return d.dx.abs() < 62 && d.dy > -DiveGame.powerRadius - 10 && d.dy < DiveGame.powerRadius + 36;
  }

  /// Faux pendant une accélération ou près d'un boss : le plongeon ne partirait pas, le bouton ne le propose pas.
  bool get elanFree => !busy && !_noBoost;

  void addElan(double part) {
    if (!elanOpen || elan >= 1) return;
    elan = min(1.0, elan + part);
    if (elan >= 1) {
      Feel.medium();
      Feel.play(Sfx.esquive);
    }
  }

  void hit() => elan *= 0.5;

  /// Un appui bref : le plongeon part tout de suite, ou après [wait] s'il peut devenir un double tap (pouvoir).
  double _plungeAt = -1;
  void askPlunge(double wait) {
    if (elanReady && elanFree) _plungeAt = g.clock + wait;
  }

  void cancelPlunge() => _plungeAt = -1;

  void _plunge() {
    _plungeAt = -1;
    if (_glide(boostMeters, 2.0)) {
      _used++;
      elan = 0;
      g._spawnFloater(tr('Plongeon !', 'Plunge!'), g.hookX, g.hookY - 40, const Color(0xFF80DEEA), big: true);
    }
  }

  // --- Glissade : plongeon, portail bleu, lancer du trou noir ---
  double _from = 0, _to = 0, _t = 0, _dur = 0;
  bool get gliding => _t < _dur;

  /// Le plus bas qu'une descente accélérée peut atteindre : un peu au-dessus d'une barrière fermée. Les boss ne
  /// l'arrêtent pas, ils attendent qu'elle soit finie (voir [holdsBoss]).
  double get _limit {
    var m = 1e9;
    if (!g.stats.hull) m = min(m, trenchDepth - margin);
    if (!g.stats.abyssOpen) m = min(m, abyssDepth - margin);
    return m * ppm;
  }

  double _limitFrom(double now) {
    var m = 1e9;
    if (!g.stats.hull) m = min(m, trenchDepth - 1);
    if (!g.stats.abyssOpen) m = min(m, abyssDepth - 1);
    return m * ppm;
  }

  /// Jusqu'où poser une rencontre : jamais au-delà du prochain boss à battre (50 m dans La fosse infinie).
  double _clearOfBoss(double now) {
    var m = _limitFrom(now);
    if (g.stats.cards.bosses) {
      final beaten = g.stats.apexMode ? g.stats.apexBossesBeaten : g.stats.cards.bossesBeaten;
      for (final b in g._realmBosses) {
        if (b.minDepth >= abyssDepth && !g.stats.abyssOpen) continue;
        if (b.minDepth > now && !beaten.contains(b.id) && !g._bossSpawned.contains(b.id)) {
          m = min(m, (b.minDepth - (g.stats.pitMode ? 50 : g._bossLead + 4)) * ppm);
          break;
        }
      }
    }
    if (g.stats.wandererId != null && !g._wandererDone && g.stats.wandererDepth > now) {
      m = min(m, (g.stats.wandererDepth - (g.stats.pitMode ? 50 : 2)) * ppm);
    }
    return m;
  }

  /// Un boss ne surgit pas pendant une accélération, ni tant qu'un passage est devant ou autour de l'hameçon.
  /// Ni tant qu'un reste de lave éteinte est à l'écran : il passerait devant sans s'en soucier.
  bool get holdsBoss =>
      busy ||
      g._ghost ||
      paths.any((p) => !p.done && p.bottom > g.hookY && p.top < g.camY + g.size.y * 1.35 || p.lostAt >= 0 && p.bottom > g.camY);

  /// Ce portail ou ce trou noir peut-il nous emmener ? Sinon il ne se montre pas et n'attire pas : face à un boss
  /// ou près d'une limite de profondeur, il n'aurait rien fait.
  bool works(HazardObj hz) {
    if (hz == hole || (hz.kind != Hazard.portails && hz.kind != Hazard.trouNoir)) return true;
    if (_noBoost) return false;
    // La salle au trésor ne descend pas.
    if (hz.kind == Hazard.portails && hz.dir < 0) return true;
    // La place pour la moitié d'un boost depuis l'endroit où il nous prend (un trou noir nous prend en orbite).
    final grab = hz.kind == Hazard.trouNoir ? orbitRadius : 28.0;
    return _roomFor(hz.y + grab);
  }

  /// Le Coup de plomb : un plongeon immédiat de [meters]. Faux s'il ne mènerait nulle part.
  bool dive(double meters) {
    if (gliding || riding || orbiting || inRoom || _noBoost) return false;
    if (!_glide(meters * _far, 1.6)) return false;
    g._spawnFloater('+${((_to - _from) / ppm).round()} m', g.hookX, g.hookY - 40, const Color(0xFF80DEEA), big: true);
    return true;
  }

  /// Mètres que le Turbo peut encore ajouter sans dépasser une limite.
  double get turboRoom => _noBoost ? 0 : max(0.0, _limit - g.hookY);

  bool _glide(double meters, double seconds) {
    final to = min(g.hookY + meters * ppm, _limit);
    if (to < g.hookY + 12 * ppm) {
      g._spawnFloater(tr('La ligne ne va pas plus loin !', 'The line can\'t go any further!'), g.hookX, g.hookY - 40, const Color(0xFFFF8A65));
      return false;
    }
    _from = g.hookY;
    _to = to;
    _t = 0;
    _dur = seconds;
    path?.done = true;
    path = null;
    // Ceux qu'on survole en filant s'effacent : on ne peut plus les toucher.
    g.hazards.removeWhere((h) => (h.kind == Hazard.portails || h.kind == Hazard.trouNoir) && h.y > g.hookY - 30 && h.y < to + 30);
    // Rien de dangereux juste à l'arrivée.
    g.hazards.removeWhere((h) => (h.kind == Hazard.oursins || h.kind == Hazard.meduses) && h.y > to - 8 * ppm && h.y < to + 15 * ppm);
    reserve(to);
    // Les poissons reprennent un peu sous le point d'arrivée.
    g.nextSpawnY = to + g.size.y * 0.35;
    paths.removeWhere((p) => p.kind == PathKind.couloir || p.top > g.hookY && p.top < to + g.size.y * 0.3);
    _nextY = max(_nextY, to + g.size.y * 0.8);
    g.flash = max(g.flash, 0.25);
    Feel.heavy();
    Feel.play(Sfx.plouf, volume: 0.8);
    return true;
  }

  // --- Passages ---
  final List<BoostPath> paths = [];
  BoostPath? path;
  double _nextY = -1;
  int _count = 0;

  /// Courant ou grotte en mer, couloir de lave aux volcans : environ un tous les 1 000 m (voir [_quota]).
  /// Profondeur du suivant, en mètres ; -1 : pas encore tirée.
  double _pathDepth = -1;
  int _pathCount = 0;
  bool _lastWasCave = false;

  void _schedulePath(double horizon) {
    if (_pathCount >= _quota || !(g.realm == 2 || g.realm == 0 && _level >= 2)) return;
    if (_pathDepth < 0) _pathDepth = _firstDepth(300, 0.25, 0.55);
    if (horizon < _pathDepth * ppm || horizon < freeY) return;
    // Jamais par-dessus les deux chemins : on attend qu'ils soient passés.
    if (paths.any((p) => p.bottom + 40 * ppm > horizon)) return;
    if (!_roomFor(horizon)) return;
    final meters = boostMeters;
    final cave = g.realm == 0 && _level >= 9 && !_lastWasCave && _rng.nextDouble() < 0.4;
    final end = _addPath(g.realm == 2 ? PathKind.lave : (cave ? PathKind.grotte : PathKind.courant), horizon, meters * ppm);
    if (end <= horizon) return;
    _lastWasCave = cave;
    _pathCount++;
    _used++;
    _pathDepth = _nextBoost(horizon / ppm, end / ppm);
    reserve(end);
    _nextY = max(_nextY, end + g.stats.descentSpeed * ppm * 6);
  }

  /// Le dinosaure, le trou noir et le portail bleu : au même rythme.
  double _mountDepth = -1;
  int _mounts = 0;

  bool _mountDue(double y) {
    if (_mountDepth < 0) _mountDepth = _firstDepth(60, 0.15, 0.55);
    if (_mounts >= _quota || y < _mountDepth * ppm || !_roomFor(y)) return false;
    _mounts++;
    _mountDepth = _nextBoost(y / ppm, y / ppm + boostMeters);
    return true;
  }

  /// Vitesse donnée par le passage en cours, en multiple de la vitesse normale.
  double get speedMult {
    final p = path;
    if (p == null) return 1;
    final pace = p.pace / g.stats.descentSpeed;
    // Dans la lave, on va d'autant plus vite qu'on longe la paroi.
    return p.kind == PathKind.lave ? pace * (0.75 + 0.6 * _heat) : pace;
  }

  /// Dans le couloir de lave : 0 au milieu, 1 tout contre une paroi.
  double get _heat {
    final p = path!;
    return ((g.hookX - p.xAt(g.hookY)).abs() / (p.halfAt(g.hookY) - 8)).clamp(0.0, 1.0);
  }

  double get airMult => path?.kind == PathKind.grotte ? 0.5 : 1;

  // --- Géant (préhistoire) et météore (espace) : on s'accroche, ils nous emmènent ---
  SwimmingFish? giant;
  double _rideT = -1, _rideDur = 0, _rideFrom = 0, _rideTo = 0, _rideX = 0;

  /// Depuis combien de temps le doigt n'est plus sur le géant.
  double _off = 0;
  static const _gripAfter = 1.5, _letGo = 0.9;
  HazardObj? _meteor;
  bool get riding => _rideT >= 0;

  // --- Trou noir : on tourne le doigt, il nous lance ---
  HazardObj? hole;
  double _orbitT = 0, _spin = 0, _angle0 = 0;
  bool _spun = false;
  /// Par joueur (« '' » pour l'hôte) : où était son doigt, sa direction, et ses tours dans l'orbite.
  final _lastP = <String, Offset>{};
  final _lastA = <String, double>{};
  final _spins = <String, double>{};

  void lift(String who) {
    _lastP.remove(who);
    _lastA.remove(who);
  }
  double get turns => _spin.abs() / (2 * pi);
  bool get orbiting => hole != null;

  // --- Salle au trésor ---
  double _room = 0;
  static const roomTime = 8.0;
  final List<Offset> _coins = [];
  double _coinIn = 0;
  bool get inRoom => _room > 0;

  /// Descente accélérée en cours (ou tout juste finie) : les poissons ordinaires ne comptent plus.
  double _grace = 0;
  bool get active => path != null || gliding || riding || orbiting || inRoom;
  bool get busy => active || _grace > 0;

  /// Fondu des poissons vers l'arrière-plan.
  double calm = 0;

  bool get _bossWithin50m {
    if (!g.stats.pitMode || !g.stats.cards.bosses) return false;
    final cur = g.hookY / ppm;
    final beaten = g.stats.apexMode ? g.stats.apexBossesBeaten : g.stats.cards.bossesBeaten;
    for (final b in g._realmBosses) {
      if (b.minDepth >= abyssDepth && !g.stats.abyssOpen) continue;
      if (beaten.contains(b.id)) continue;
      if (b.minDepth >= cur - 5 && b.minDepth - cur <= 50) return true;
    }
    if (g.stats.wandererId != null && !g._wandererDone && g.stats.wandererDepth >= cur - 5 && g.stats.wandererDepth - cur <= 50) {
      return true;
    }
    return false;
  }

  bool get _bossNear => g._alertT >= 0 || g.fishes.any((f) => f.s.boss && !g.caughtFish.contains(f));
  bool get _noBoost => _bossNear || _bossWithin50m;

  /// Un doigt bouge : dans l'orbite d'un trou noir, on compte ses tours où qu'il soit sur l'écran. À plusieurs,
  /// celui qui a le plus tourné l'emporte : les tours ne s'additionnent pas.
  void finger(Offset p, [String who = '']) {
    if (!orbiting) return;
    final last = _lastP[who];
    if (last == null) {
      _lastP[who] = p;
      return;
    }
    final d = p - last;
    if (d.distance < 6) return;
    _lastP[who] = p;
    final a = d.direction;
    final before = _lastA[who];
    _lastA[who] = a;
    if (before == null) return;
    var turn = a - before;
    if (turn > pi) turn -= 2 * pi;
    if (turn < -pi) turn += 2 * pi;
    if (turn.abs() > 1.9) return;
    final was = turns.floor();
    final mine = _spins[who] = (_spins[who] ?? 0) + turn;
    if (mine.abs() >= _spin.abs()) _spin = mine;
    if (turns > 0.15) _spun = true;
    if (turns.floor() > was && turns < maxTurns) Feel.select();
  }

  /// Pour les tests et les photos : place l'hameçon à l'entrée d'une accélération.
  @visibleForTesting
  void debugStart(String what) {
    final y = g.hookY + 40;
    paths.clear();
    path = null;
    switch (what) {
      case 'plongeon':
        elan = 1;
        askPlunge(0);
      case 'chemins':
        _addFork(y, g.stats.descentSpeed * ppm, right: true);
      case 'courant' || 'grotte' || 'lave':
        _addPath(PathKind.values.byName(what), y, boostMeters * ppm);
        g.hookX = g.targetX = paths.first.xAt(y);
      case 'geant':
        _spawnGiant(y);
        g.hookX = g.targetX = giant!.x;
      case 'meteore':
        final hz = HazardObj(Hazard.meteores, 150, g.hookY + 12, vx: 135);
        g.hazards.add(hz);
        g.hookX = 104;
        grabMeteor(hz);
      case 'trou':
        final hz = HazardObj(Hazard.trouNoir, g.size.x / 2, y + 60);
        g.hazards.add(hz);
        enterHole(hz);
      case 'portail' || 'tresor':
        enterPortal(HazardObj(Hazard.portails, g.hookX, g.hookY, dir: what == 'tresor' ? -1 : 1));
    }
  }

  // --- Boucle ---

  /// Renvoie true si la descente normale doit attendre (glissade, orbite, salle au trésor, géant).
  bool update(double dt) {
    calm += ((busy ? 1.0 : 0.0) - calm) * min(1.0, dt * 9);
    if (_grace > 0 && !active) _grace -= dt;
    if (active) _grace = 0.6;
    if (_plungeAt >= 0 && g.clock >= _plungeAt) _plunge();
    if (gliding) return _updateGlide(dt);
    if (inRoom) return _updateRoom(dt);
    if (orbiting) return _updateOrbit(dt);
    if (riding) return _updateRide(dt);
    _schedule();
    _explain();
    _updatePaths(dt);
    _updateGiant();
    return false;
  }

  /// La première fois qu'on en croise un, un tuto arrête le jeu et montre le geste.
  void _explain() {
    final h = g.size.y;
    if (elanReady && !busy && !_noBoost) g.seaTuto(SeaTuto.elan, () => elanButton);
    for (final hz in g.hazards) {
      if (hz.kind != Hazard.portails || hz.cooldown > 0 || hz.y < g.hookY || hz.y - g.camY > h * 0.75 || !works(hz)) continue;
      g.seaTuto(hz.dir < 0 ? SeaTuto.portailOr : SeaTuto.portailBleu, () => Offset(hz.x, hz.y - g.camY));
    }
    for (final p in paths) {
      if (p.kind != PathKind.lave || p.done || p.top < g.hookY || p.top - g.camY > h * 0.7) continue;
      g.seaTuto(SeaTuto.lave, () => Offset(p.xAt(p.top + 60), p.top + 60 - g.camY));
    }
    final f = giant;
    if (f != null && !busy && !_noBoost && f.y > g.hookY && f.y - g.camY < h * 0.75) {
      g.seaTuto(SeaTuto.geant, () => Offset(f.x, f.y - g.camY));
    }
  }

  void _moved() {
    g.maxDepthPx = max(g.maxDepthPx, g.hookY);
    g._updateZone();
  }

  void _follow(double dt, [double k = 1]) {
    g.hookX = (g.hookX + (g.aim - g.hookX) * min(1.0, g.stats.follow * dt * k)).clamp(14.0, _w - 14.0);
  }

  bool _updateGlide(double dt) {
    _t = min(_dur, _t + dt);
    g.hookY = _from + (_to - _from) * Curves.easeInOutCubic.transform(_t / _dur);
    _follow(dt);
    _moved();
    return true;
  }

  /// Prépare le prochain passage un peu sous l'écran.
  void _schedule() {
    final horizon = g.hookY + g.size.y * 1.15;
    if (_nextY < 0) _nextY = max(20 * ppm, g.hookY + g.size.y * 0.9) + 120 * ppm * _rng.nextDouble();
    if (_noBoost || g._bossQueue.isNotEmpty || g._alertDue) return;
    _schedulePath(horizon);
    if (horizon < _nextY || horizon < freeY) return;
    final v = g.stats.descentSpeed * ppm;
    final y = max(_nextY, horizon);
    // De temps en temps, la mer se sépare en deux chemins.
    if (_forkAt < 0) _forkAt = y / ppm + 40 + 360 * _rng.nextDouble();
    if (_level >= 6 && y / ppm >= _forkAt && _addFork(y, v)) {
      _forkAt = paths.last.bottom / ppm + 200 + 150 * _rng.nextDouble();
      _nextY = paths.last.bottom + v * 6;
      reserve(paths.last.bottom);
      // Le couloir pris file beaucoup plus loin : voir [hold].
      return;
    }
    _count++;
    var end = y;
    switch (g.realm) {
      case 0 || 2:
        // Leur passage est posé à part (voir [_schedulePath]) ; on garde le même écart entre les deux chemins.
        end = y + boostMeters * ppm;
      case 1:
        if ((giant == null || !g.fishes.contains(giant)) && _mountDue(y)) {
          _spawnGiant(y);
          reserve(y);
        }
        if (_count % 3 != 0) {
          final nestY = y + v * 6;
          final left = side('nid');
          final x = left ? 34.0 : _w - 34;
          g.chests.add(Chest(ChestTier.nid, x, nestY));
          _guard(x + (left ? 90 : -90), nestY - 30);
        }
      default:
        // Un trou noir ou un portail bleu quand c'est leur tour ; sinon, parfois, un portail or.
        if (_mountDue(y)) {
          if (_rng.nextDouble() < 0.6) {
            g.hazards.add(HazardObj(Hazard.trouNoir, _w * (0.25 + 0.5 * _rng.nextDouble()), y));
          } else {
            _addPortal(y, gold: false);
          }
          reserve(y);
        } else if (_rng.nextDouble() < 0.3) {
          _addPortal(y, gold: true);
          reserve(y);
        }
    }
    // Chaque accélération emmène loin : on a de quoi pêcher entre deux.
    final rest = switch (g.realm) { 1 || 3 => max(v * 19, 330 * ppm), _ => max(v * 6, 220 * ppm) };
    _nextY = end + rest + v * 5 * _rng.nextDouble();
    // Le dinosaure ou le trou noir suivant n'attend pas un long repos après sa profondeur.
    if (_mounts < _quota && _mountDepth > 0 && (g.realm == 1 || g.realm == 3)) _nextY = min(_nextY, max(y + v * 6, _mountDepth * ppm));
  }

  void _addPortal(double y, {required bool gold}) =>
      g.hazards.add(HazardObj(Hazard.portails, 50 + _rng.nextDouble() * (_w - 100), y, dir: gold ? -1 : 1));

  double _addPath(PathKind kind, double y, double length) {
    final bottom = min(y + length, _limit);
    if (bottom - y < 14 * ppm) return y;
    // Ça passe en quelques secondes, juste le temps de suivre les virages.
    final pace = max(g.stats.descentSpeed * 2.2, _paceReach * _far / (kind == PathKind.courant ? 4.0 : 4.5));
    final half = switch (kind) { PathKind.courant => 46.0, PathKind.grotte => 58.0, _ => 76.0 };
    // L'entrée d'une grotte ou d'un couloir de lave est à gauche, au milieu ou à droite.
    final center = switch (kind) {
      PathKind.grotte => _w * const [0.36, 0.5, 0.64][pick('grotte', 3)],
      PathKind.lave => _w * const [0.4, 0.5, 0.6][pick('lave', 3)],
      _ => _w * (0.42 + 0.16 * _rng.nextDouble()),
    };
    // Des virages larges en temps : à cette vitesse, le doigt doit pouvoir suivre.
    final p = BoostPath(kind, y, bottom, center, _w * (kind == PathKind.lave ? 0.14 : 0.18), pace * ppm * 2.4, _rng.nextBool() ? 0 : pi, half)
      ..pace = pace
      ..quiet = (15 + 25 * _rng.nextDouble()) * ppm;
    paths.add(p);
    if (kind == PathKind.grotte) {
      g.chests.add(Chest(_rng.nextDouble() < 0.25 ? ChestTier.grosCoffre : ChestTier.coffre, p.xAt(bottom - 60), bottom - 60));
    }
    // Oursins posés au bord du courant, perles de feu tout contre la lave.
    final step = max(6 * ppm, (bottom - y) / 10);
    var side = _rng.nextBool() ? 1.0 : -1.0;
    for (var yy = y + step; yy < bottom - ppm * 4; yy += step) {
      side = -side;
      if (kind == PathKind.courant && _level >= 7 && _rng.nextDouble() < 0.6) {
        final h = HazardObj(_rng.nextDouble() < 0.7 ? Hazard.oursins : Hazard.meduses, p.xAt(yy) + side * (half + 6), yy);
        g.hazards.add(h);
      } else if (kind == PathKind.lave) {
        g.chests.add(Chest(ChestTier.perleFeu, p.xAt(yy) + side * (half - 20), yy));
      }
    }
    return bottom;
  }

  // --- Deux chemins : d'un côté large et plein de poissons, de l'autre étroit et rapide ---

  double _forkAt = -1;

  /// Sépare la mer sous [y], sur six secondes de descente normale.
  bool _addFork(double y, double v, {bool? right}) {
    final bottom = min(y + v * 6, _limit);
    if (bottom - y < 18 * ppm) return false;
    right ??= side('chemins');
    // Étroit : dedans il n'y a rien à faire, la place va aux poissons de l'autre côté (Romain, 26/12).
    final p = BoostPath(PathKind.couloir, y, bottom, right ? _w * 0.9 - 4 : _w * 0.1 + 4, 10, 20 * ppm, right ? 0.0 : pi, _w * 0.08)
      ..quiet = (15 + 25 * _rng.nextDouble()) * ppm;
    paths.add(p);
    // Ni oursin ni autre danger entre les deux murs.
    g.hazards.removeWhere((h) => h.y > y - p.quiet && h.y < bottom + p.quiet);
    for (var i = 1; i <= 2; i++) {
      final yy = y + (bottom - y) * i / 3;
      final x = _w * (0.1 + 0.45 * _rng.nextDouble());
      g.chests.add(Chest(ChestTier.bouteille, right ? x : _w - x, yy));
    }
    return true;
  }

  /// On a pris le couloir : il file beaucoup plus bas, sans rien dedans. De l'autre côté, la mer se referme au même
  /// endroit qu'avant.
  void _rush(BoostPath p) {
    final to = min(g.hookY + boostMeters * ppm, _limit);
    if (to > p.bottom) _used++;
    p.bottom = max(p.bottom, to);
    p.pace = max(g.stats.descentSpeed * 2.4, _paceReach * _far / 3.5);
    g.hazards.removeWhere((h) => h.y > g.hookY - 30 && h.y < p.bottom + 30);
    paths.removeWhere((o) => !identical(o, p) && o.top > g.hookY && o.top < p.bottom + g.size.y * 0.3);
    _nextY = max(_nextY, p.bottom + 220 * ppm);
    reserve(p.bottom);
    _forkAt = max(_forkAt, p.bottom / ppm + 200);
  }

  /// Le passage plein de poissons à la hauteur [y] : on y en croise presque deux fois plus.
  bool crowded(double y) => paths.any((p) => p.holds(y));

  /// Les murs des deux chemins retiennent l'hameçon. Le côté se choisit en arrivant à la pointe du mur.
  double hold(double x) {
    for (final p in paths) {
      if (!p.holds(g.hookY)) continue;
      if (p.entered == 0) {
        p.entered = g.clock;
        if ((x - p.xAt(g.hookY)) * p.side >= -p.halfAt(g.hookY) - BoostPath.wall / 2) {
          path = p;
          _rush(p);
          Feel.medium();
          Feel.play(Sfx.plouf, volume: 0.5);
        }
      }
      final c = p.xAt(g.hookY), h = p.halfAt(g.hookY) - 9;
      if (identical(p, path)) return x.clamp(max(c - h, 14.0), min(c + h, _w - 14));
      return p.side > 0 ? min(x, p.wallAt(g.hookY) - 9) : max(x, p.wallAt(g.hookY) + 9);
    }
    return x;
  }

  /// Poissons et trésors restent de leur côté du mur.
  void _keepAside() {
    for (final p in paths) {
      if (p.kind != PathKind.couloir) continue;
      for (final f in g.fishes) {
        if (f.s.boss || f.mount || f.carrier != null || !p.holds(f.y) || g.caughtFish.contains(f)) continue;
        final most = p.wallAt(f.y) - p.side * f.len * 0.5;
        if ((f.x - most) * p.side > 0) {
          f.x = most;
          f.dir = -p.side;
        }
      }
      for (final c in g.chests) {
        if (c.taken || !p.holds(c.y) || identical(p, path)) continue;
        final most = p.wallAt(c.y) - p.side * 24;
        if ((c.x - most) * p.side > 0) c.x = most;
      }
    }
  }

  /// Vrai si [y] tombe dans un passage : les dangers au hasard n'y apparaissent pas.
  bool covers(double y) => paths.any((p) => y > p.top - p.quiet && y < p.bottom + p.quiet);

  /// Passage pas pris, ou quitté depuis 2 s : il s'arrête sous l'écran, et un boss peut revenir (Romain, 26/12).
  void _cut(BoostPath p) {
    p.done = true;
    final end = min(p.bottom, g.camY + g.size.y + _fadeLen);
    bool below(double y) => y > g.camY + g.size.y && y < p.bottom + 30;
    g.hazards.removeWhere((h) => below(h.y) && (h.kind == Hazard.oursins || h.kind == Hazard.meduses));
    g.chests.removeWhere((c) => !c.taken && below(c.y));
    p.bottom = end;
  }

  void _updatePaths(double dt) {
    paths.removeWhere((p) => p.bottom < g.camY - 200 || (_noBoost && p.kind == PathKind.couloir && !identical(p, path)));
    _keepAside();
    final y = g.hookY, x = g.hookX;
    for (final p in paths) {
      if (identical(p, path)) {
        p.off = 0;
      } else if (!p.done && p.kind != PathKind.couloir && y > p.top) {
        p.off += dt;
        if (p.off >= 2) _cut(p);
      }
    }
    final cur = path;
    if (cur == null) {
      if (_noBoost) return;
      for (final p in paths) {
        if (p.done || p.kind == PathKind.couloir || y < p.top || y > p.bottom - 3 * ppm) continue;
        // Un courant se prend n'importe où ; la grotte et la lave, seulement par leur entrée.
        if (p.kind != PathKind.courant && y > p.top + 5 * ppm) continue;
        if ((x - p.xAt(y)).abs() > p.halfAt(y) - (p.kind == PathKind.courant ? 6 : 10)) continue;
        path = p;
        p.entered = g.clock;
        Feel.medium();
        Feel.play(Sfx.plouf, volume: 0.5);
        break;
      }
      return;
    }
    if (y >= cur.bottom || (_noBoost && cur.kind != PathKind.grotte)) {
      _leave();
      return;
    }
    final off = x - cur.xAt(y), h = cur.halfAt(y);
    switch (cur.kind) {
      case PathKind.courant:
        // Sorti du courant : il reste là, on peut y revenir.
        if (off.abs() > h + 10) path = null;
      case PathKind.couloir:
        break;
      case PathKind.grotte:
        if (off.abs() > h - 8) {
          final wall = cur.xAt(y) + off.sign * (h - 9);
          g.hookX = wall;
          if (g.bumpFlash <= 0) {
            g.bumpFlash = 0.35;
            if (!g._absorbHit()) g.timeLeft = max(0.0, g.timeLeft - 0.5 * g.stats.cards.hitCost);
            g._breakCombo();
            Feel.light();
            Feel.play(Sfx.rebond, volume: 0.6);
          }
        }
      case PathKind.lave:
        if (off.abs() > h - 7) {
          g.hookX = cur.xAt(y) + off.sign * (h - 26);
          g.targetX = g.hookX;
          if (g._absorbHit()) return;
          g.timeLeft = max(0.0, g.timeLeft - 1.6 * (1 - g.stats.heatResist) * g.stats.cards.hitCost);
          g._breakCombo();
          g.bumpFlash = 0.45;
          g.flash = max(g.flash, 0.3);
          // Le couloir éteint s'arrête juste sous l'écran, sans que la coupure se voie (le fondu du bout reste dessous).
          cur
            ..lostAt = g.clock
            ..lostY = y
            ..bottom = min(cur.bottom, g.camY + g.size.y + _fadeLen);
          g.chests.removeWhere((c) => c.tier == ChestTier.perleFeu && !c.taken && c.y > g.camY + g.size.y);
          g._spawnFloater(tr('Brûlé !', 'Burned!'), g.hookX, y - 28, const Color(0xFFFF7043), big: true);
          Feel.heavy();
          Feel.play(Sfx.rebond);
          _leave();
        }
    }
  }

  void _leave() {
    path?.done = true;
    path = null;
    // On ne retombe pas tout de suite sur un poisson.
    g.fishes.removeWhere((f) =>
        !f.s.boss && !f.isAnnounced && !g.caughtFish.contains(f) && !identical(f, g._lured) && (f.y - g.hookY - 90).abs() < 130 && (f.x - g.hookX).abs() < 130);
  }

  // --- Géant ---

  static const giantSpecies = 'elasmosaure';

  void _spawnGiant(double y) {
    final s = speciesById(giantSpecies);
    final dir = side('geant') ? 1.0 : -1.0;
    final f = SwimmingFish(s, dir > 0 ? _w * 0.12 : _w * 0.88, y, dir, 26, _w * 0.62)..mount = true;
    g.fishes.add(f);
    giant = f;
  }

  /// Le gardien d'un nid : un prédateur déjà en colère.
  void _guard(double x, double y) {
    final d = y / ppm;
    final pool = allSpecies.where((s) => angrySpecies.contains(s.id)).toList()
      ..sort((a, b) => (a.minDepth - d).abs().compareTo((b.minDepth - d).abs()));
    final f = g._makeFish(pool.first, x, y, x > _w / 2 ? -1 : 1, 24);
    f
      ..angry = true
      ..calm = false
      ..chargeCd = 0
      ..cocoon = null;
  }

  void _updateGiant() {
    final f = giant;
    if (f == null) return;
    if (!g.fishes.contains(f) || f.y < g.camY - 60) {
      giant = null;
      return;
    }
    f.x = f.x.clamp(_w * 0.2, _w * 0.8);
    if (f.x <= _w * 0.2) f.dir = 1;
    if (f.x >= _w * 0.8) f.dir = -1;
    // Il faut toucher son dessin, avec une bonne marge : on peut encore passer à côté. L'ovale suit le dessin, dont le
    // corps est sous le centre et en arrière de la tête.
    final dx = (g.hookX - f.x + f.dir * f.len * 0.04) / (f.len * 0.52), dy = (g.hookY - f.y - f.h * 0.14) / (f.h * 0.14 + 28);
    if (_noBoost || dx * dx + dy * dy > 1) return;
    final to = min(g.hookY + boostMeters * ppm, _limit);
    if (to < g.hookY + 20 * ppm) return;
    _used++;
    paths.removeWhere((p) => p.kind == PathKind.couloir);
    _rideFrom = g.hookY;
    _rideTo = to;
    _rideT = 0;
    _rideDur = 3.2;
    _rideX = f.x;
    _off = 0;
    Feel.heavy();
    Feel.play(Sfx.accroche);
  }

  bool _updateRide(double dt) {
    _rideT += dt;
    final k = (_rideT / _rideDur).clamp(0.0, 1.0);
    final m = _meteor;
    if (m != null) {
      // Le météore traverse l'écran en plongeant ; on se laisse porter.
      // Au bord de l'écran, il repart dans l'autre sens : on garde toute la descente.
      if (m.dir > 0 ? m.x > _w - 30 : m.x < 30) m.dir = -m.dir;
      m.x += m.dir * _w * 0.85 / _rideDur * dt;
      m.y = _rideFrom + (_rideTo - _rideFrom) * k;
      g.hookX = (m.x - m.dir * 44).clamp(14.0, _w - 14.0);
      g.targetX = g.hookX;
      g.hookY = m.y - 14;
      _moved();
      if (k >= 1) {
        m.cooldown = 99;
        _endRide();
      }
      return true;
    }
    final f = giant;
    if (f == null) {
      _endRide();
      return false;
    }
    final ease = Curves.easeInOut.transform(k);
    g.hookY = _rideFrom + (_rideTo - _rideFrom) * ease;
    // Il serpente doucement : le doigt n'a qu'à rester sur lui.
    final turn = _rideT * 1.8 + (_rideX > _w / 2 ? pi / 2 : -pi / 2);
    final want = _w / 2 + _w * 0.2 * sin(turn);
    f.x += (want - f.x) * min(1.0, dt * 5);
    f.y = g.hookY + 12;
    f.wobble += dt * 9;
    f.dir = cos(turn) >= 0 ? 1 : -1;
    _follow(dt);
    // Au départ, l'hameçon est attiré sur son dos, le temps d'y amener le doigt.
    final pull = max(0.0, 1 - _rideT / _gripAfter);
    g.hookX += (f.x - g.hookX) * min(1.0, pull * dt * 14);
    _moved();
    final away = _rideT > _gripAfter && (g.aim - f.x).abs() > f.len * 0.55;
    _off = away ? _off + dt : 0;
    final lost = _off > _letGo;
    if (k >= 1 || lost) {
      if (lost) g._spawnFloater(tr('Lâché !', 'Lost grip!'), g.hookX, g.hookY - 40, const Color(0xFFFFCC80), big: true);
      f
        ..mount = false
        ..fleeTimer = 3
        ..touched = true;
      giant = null;
      _endRide();
    }
    return true;
  }

  void _endRide() {
    _rideT = -1;
    _meteor = null;
    g.nextSpawnY = max(g.hookY + g.size.y * 0.35, min(g.nextSpawnY, g.hookY + g.size.y * 1.1));
    _nextY = max(_nextY, g.hookY + g.size.y * 0.8);
    _leave();
  }

  /// La queue d'un météore passe à portée : on s'y accroche.
  bool grabMeteor(HazardObj hz) {
    if (busy || _noBoost || hz.cooldown > 0) return false;
    final tail = Offset(hz.x - hz.dir * 46, hz.y - 12);
    if ((tail - Offset(g.hookX, g.hookY)).distance > 26) return false;
    final to = min(g.hookY + boostMeters * ppm, _limit);
    if (to < g.hookY + 10 * ppm) return false;
    _used++;
    _meteor = hz;
    paths.removeWhere((p) => p.kind == PathKind.couloir);
    _rideFrom = g.hookY;
    _rideTo = to;
    _rideT = 0;
    _rideDur = 1.8;
    Feel.heavy();
    Feel.play(Sfx.accroche);
    return true;
  }

  // --- Trou noir ---

  static const orbitTime = 2.0, orbitRadius = 74.0, fullTurns = 8.0, maxTurns = 9.0;

  /// Mètres lancés pour [n] tours : 8 tours valent un boost entier, le 9e un quart de plus (Romain, 26/12).
  double holeMeters(double n) => boostMeters * (n <= fullTurns ? n / fullTurns : 1 + 0.25 * (n - fullTurns));

  /// L'hameçon entre en orbite.
  bool enterHole(HazardObj hz) {
    if (busy || _noBoost || hz.cooldown > 0) return false;
    hole = hz;
    _orbitT = 0;
    _spin = 0;
    _spun = false;
    _lastP.clear();
    _lastA.clear();
    _spins.clear();
    _angle0 = atan2(g.hookY - hz.y, g.hookX - hz.x);
    g._bossTutosTaught.add('elan_fronde');
    Feel.medium();
    Feel.play(Sfx.rarete);
    return true;
  }

  bool _updateOrbit(double dt) {
    final hz = hole!;
    g.seaTuto(SeaTuto.trouNoir, () => Offset(hz.x, hz.y - g.camY));
    hz.phase += dt * 6;
    // Le temps ne part qu'au premier tour : on a toujours le temps de comprendre.
    final first = !g.stats.cards.bossTutosSeen.contains('elan_fronde');
    if (_spun || _orbitT > 0) {
      _orbitT += dt;
    } else {
      _wait += dt;
      if (_wait > (first ? 6 : 2.2)) _orbitT = orbitTime;
    }
    final a = _angle0 + _spin + _wait * 0.6;
    final to = Offset(hz.x + cos(a) * orbitRadius, hz.y + sin(a) * orbitRadius);
    g.hookX += (to.dx - g.hookX) * min(1.0, dt * 14);
    g.hookY += (to.dy - g.hookY) * min(1.0, dt * 14);
    if (_orbitT >= orbitTime || turns >= maxTurns) {
      final n = min(maxTurns, turns);
      hole = null;
      _wait = 0;
      hz.cooldown = 99;
      if (n < 0.6) {
        g._breakCombo();
        if (!g._absorbHit()) {
          g.timeLeft = max(0.0, g.timeLeft - 1.4 * (1 - g.stats.gravityControl * 0.45) * g.stats.cards.hitCost);
          g.stunTimer = 0.5;
          g.bumpFlash = 0.45;
        }
        g._spawnFloater(tr('Aspiré !', 'Sucked in!'), g.hookX, g.hookY - 24, const Color(0xFFEA80FC), big: true);
        Feel.heavy();
        Feel.play(Sfx.rebond);
      } else {
        g.hookX = hz.x.clamp(14.0, _w - 14.0);
        final from = g.hookY;
        if (_glide(holeMeters(n), 0.9 + 0.08 * n)) {
          _used++;
          g._spawnFloater('+${((_to - from) / ppm).round()} m', g.hookX, g.hookY - 40, const Color(0xFFEA80FC), big: true);
        }
      }
    }
    _moved();
    return true;
  }

  double _wait = 0;

  // --- Portails ---

  void enterPortal(HazardObj hz) {
    hz.cooldown = 99;
    if (hz.dir < 0) {
      _room = roomTime;
      _coins.clear();
      _coinIn = 0.3;
      g.flash = 0.6;
      Feel.play(Sfx.legendaire);
      Feel.heavy();
    } else if (_glide(boostMeters, 1.6)) {
      _used++;
      g._spawnFloater('+${((_to - _from) / ppm).round()} m', g.hookX, g.hookY - 40, const Color(0xFF82B1FF), big: true);
    }
  }

  bool _updateRoom(double dt) {
    _room -= dt;
    _follow(dt, 1.2);
    _coinIn -= dt;
    if (_coinIn <= 0 && _room > 1.6) {
      _coinIn = 0.26;
      // Une guirlande de pièces qui ondule : on la suit du doigt.
      final t = roomTime - _room;
      _coins.add(Offset(_w * (0.5 + 0.36 * sin(t * 1.7) * cos(t * 0.6)), g.size.y + 20));
    }
    final hook = Offset(g.hookX, g.hookY - g.camY);
    for (var i = _coins.length - 1; i >= 0; i--) {
      final c = _coins[i] - Offset(0, 330 * dt);
      _coins[i] = c;
      if ((c - hook).distance < 32) {
        _coins.removeAt(i);
        g.chests.add(Chest(ChestTier.piece, g.hookX, g.hookY)..taken = true);
        g._bottlePop = 1;
        g._spawnFloater('+1', g.hookX, g.hookY - 26, const Color(0xFFFFD54F));
        Feel.light();
        if (g.clock - g._lastChestSfx > 0.14) {
          g._lastChestSfx = g.clock;
          Feel.play(Sfx.combo);
        }
      } else if (c.dy < -30) {
        _coins.removeAt(i);
      }
    }
    if (_room <= 0) {
      g.flash = 0.4;
      _leave();
    }
    return true;
  }

  // --- Dessin (coordonnées du monde, sauf mention contraire) ---

  /// [alpha] : 1 pour le passage lui-même, moins pour sa lueur redessinée par-dessus le noir.
  void drawPaths(Canvas canvas, double w, double h, [double alpha = 1]) {
    for (final p in paths) {
      if (p.bottom < g.camY - 40 || p.top > g.camY + h + 120) continue;
      // Dedans, la roche de la grotte ferme aussi le haut de l'écran.
      final cave = p.kind == PathKind.grotte && identical(p, path);
      final y0 = cave ? g.camY - 40 : max(p.top, g.camY - 40), y1 = min(p.bottom, g.camY + h + 40);
      if (y1 <= y0) continue;
      final left = <Offset>[], right = <Offset>[];
      for (var y = y0;; y = min(y1, y + 10)) {
        final c = p.xAt(y), hw = p.halfAt(y);
        left.add(Offset(c - hw, y));
        right.add(Offset(c + hw, y));
        if (y >= y1) break;
      }
      switch (p.kind) {
        case PathKind.courant:
          _drawStream(canvas, p, left, right, y0, y1, alpha);
        case PathKind.grotte:
          _drawCave(canvas, p, left, right, w, y0, y1, alpha);
        case PathKind.lave:
          _drawLava(canvas, p, left, right, y0, y1, alpha);
        case PathKind.couloir:
          _drawFork(canvas, p, left, right, w, y0, y1, alpha);
      }
    }
  }

  static Path _line(List<Offset> a) => Path()..addPolygon(a, false);
  static Path _ribbon(List<Offset> a, List<Offset> b) => Path()..addPolygon([...a, ...b.reversed], true);

  /// Les passages apparaissent et s'effacent en fondu sur cette longueur, à leurs deux bouts.
  static const _fadeLen = 160.0;
  static double _fade(BoostPath p, double y) => (min(y - p.top, p.bottom - y) / _fadeLen).clamp(0.0, 1.0);
  static Shader _faded(BoostPath p, Color c) {
    final f = min(0.5, _fadeLen / max(1.0, p.bottom - p.top)), none = c.withValues(alpha: 0);
    return Gradient.linear(Offset(0, p.top), Offset(0, p.bottom), [none, c, c, none], [0, f, 1 - f, 1]);
  }

  /// Une paroi faite de rochers serrés le long d'un bord qui serpente, calés sur le monde pour ne pas trembler.
  /// [side] vaut -1 à gauche, 1 à droite ; [out] écarte leur centre du bord, vers la roche.
  void _rocks(Canvas canvas, BoostPath p, double y0, double y1, double side, List<String> names,
      {required double out, required double size, required double step, double alpha = 1, Color? tint, int seed = 0}) {
    final lo = max(y0 - size, p.top), hi = min(y1 + size, p.bottom);
    for (var i = (lo / step).ceil(); i * step <= hi; i++) {
      final k = i * 7 + seed + (side > 0 ? 3001 : 0);
      final y = i * step + (DiveGame._hash(k) - 0.5) * step * 0.35;
      final name = names[(DiveGame._hash(k + 1) * names.length).floor().clamp(0, names.length - 1)];
      _rock(canvas, name, Offset(p.xAt(y) + side * (p.halfAt(y) + out + (DiveGame._hash(k + 2) - 0.5) * 7), y), size * (0.86 + 0.3 * DiveGame._hash(k + 3)), k + 4,
          alpha: alpha * _fade(p, y), tint: tint);
    }
  }

  void _rock(Canvas canvas, String name, Offset at, double width, int k, {double alpha = 1, Color? tint}) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(DiveGame._hash(k) * 2 * pi);
    if (DiveGame._hash(k + 17) < 0.5) canvas.scale(-1, 1);
    drawFxAt(canvas, name, Offset.zero, width, alpha: alpha, tint: tint);
    canvas.restore();
  }

  void _drawStream(Canvas canvas, BoostPath p, List<Offset> left, List<Offset> right, double y0, double y1, double alpha) {
    final inside = identical(p, path);
    canvas.drawPath(_ribbon(left, right), Paint()..shader = _faded(p, Color.fromRGBO(150, 230, 255, (inside ? 0.34 : 0.26) * alpha)));
    // Des filets d'eau le long des deux bords, immobiles et assez serrés pour n'en faire qu'un.
    const step = 58.0;
    for (final side in const [-1.0, 1.0]) {
      for (var i = ((y0 - 50) / step).ceil(); i * step <= y1 + 50; i++) {
        final y = i * step;
        if (y < p.top || y > p.bottom) continue;
        canvas.save();
        canvas.translate(p.xAt(y) + side * p.halfAt(y), y);
        canvas.rotate(-atan2(p.xAt(y + 12) - p.xAt(y - 12), 24));
        canvas.scale(-side, 1);
        drawFxAt(canvas, i.isEven ? 'eau_1' : 'eau_2', Offset.zero, 52, alpha: 0.9 * alpha * _fade(p, y));
        canvas.restore();
      }
    }
    // Seuls les chevrons coulent vers le bas : on comprend tout de suite le sens et la vitesse.
    const gap = 84.0;
    final slide = (g.clock * 330) % gap;
    for (var y = (y0 / gap).floor() * gap + slide; y < y1 - 14; y += gap) {
      if (y < y0 + 6) continue;
      g._drawArt(canvas, 'chevron', Offset(p.xAt(y), y), 42, alpha: 0.85 * alpha * _fade(p, y));
    }
  }

  /// Le mur de roche entre les deux chemins, la paroi de droite, et ce qui attend de chaque côté.
  void _drawFork(Canvas canvas, BoostPath p, List<Offset> left, List<Offset> right, double w, double y0, double y1, double alpha) {
    _drawStream(canvas, p, left, right, y0, y1, alpha);
    final (rock, light) = switch (g.realm) {
      0 => (const Color(0xFF3B4C57), const Color(0xFF8FABBC)),
      1 => (const Color(0xFF4A4A36), const Color(0xFFADB982)),
      2 => (const Color(0xFF3A211C), const Color(0xFFD27A58)),
      _ => (const Color(0xFF33265C), const Color(0xFFAB90F0)),
    };
    final fill = Paint()..shader = _faded(p, rock.withValues(alpha: alpha));
    final s = p.side;
    final inner = s > 0 ? left : right, outer = s > 0 ? right : left;
    final edge = s > 0 ? w + 10 : -10.0;
    final far = [for (final o in inner) Offset(p.wallAt(o.dy), o.dy)];
    canvas.drawPath(_ribbon(far, inner), fill);
    canvas.drawPath(_ribbon(outer, [Offset(edge, y0), Offset(edge, y1)]), fill);
    _rocks(canvas, p, y0, y1, s, const ['roc_clair_1', 'roc_clair_2'], out: 14, size: 38, step: 21, alpha: alpha, tint: light);
    // Le mur du milieu : une colonne de rochers qui s'affine aux deux pointes.
    const step = 19.0;
    for (var i = (max(y0 - 40, p.top) / step).ceil(); i * step <= min(y1 + 40, p.bottom); i++) {
      final y = i * step;
      final a = p.wallAt(y), b = p.xAt(y) - s * p.halfAt(y);
      _rock(canvas, DiveGame._hash(i + 5) < 0.5 ? 'roc_clair_1' : 'roc_clair_2', Offset((a + b) / 2 + (DiveGame._hash(i) - 0.5) * 4, y), (b - a).abs() + 10, i * 3 + 1,
          alpha: alpha * _fade(p, y), tint: light);
    }
  }

  void _drawCave(Canvas canvas, BoostPath p, List<Offset> left, List<Offset> right, double w, double y0, double y1, double alpha) {
    if (alpha < 1) return;
    final inside = identical(p, path);
    // Dehors, on ne voit que l'entrée ; dedans, la roche ferme tout l'écran.
    if (!inside) {
      if (p.done || p.top < g.camY - 40) return;
      final c = Offset(p.xAt(p.top), p.top + 26);
      // L'ouverture de l'image tombe sur l'entrée du passage.
      g._drawObject(canvas, 'grotte', c + const Offset(0, 10), p.halfAt(p.top) * 2 + 44, anchor: const Offset(0.52, 0.45));
      return;
    }
    // Le fondu d'entrée évite que la roche surgisse d'un coup.
    final fade = ((g.clock - p.entered) / 0.35).clamp(0.0, 1.0);
    final rock = Paint()..shader = _faded(p, const Color(0xFF1B242C).withValues(alpha: fade));
    canvas.drawPath(_ribbon([Offset(-10, y0), Offset(-10, y1)], left), rock);
    canvas.drawPath(_ribbon([Offset(w + 10, y0), Offset(w + 10, y1)], right), rock);
    const rocks = ['roc_grotte_1', 'roc_grotte_2'];
    for (final side in const [-1.0, 1.0]) {
      // Trois rangs, de plus en plus sombres vers le fond.
      _rocks(canvas, p, y0, y1, side, rocks, out: 104, size: 70, step: 46, alpha: fade, tint: const Color(0xFF45505A), seed: 900);
      _rocks(canvas, p, y0, y1, side, rocks, out: 58, size: 64, step: 40, alpha: fade, tint: const Color(0xFF7F8C96), seed: 500);
      _rocks(canvas, p, y0, y1, side, rocks, out: 17, size: 48, step: 27, alpha: fade);
    }
    // Des cristaux pointent de la paroi.
    for (var i = (y0 / 170).floor(); i < y1 / 170; i++) {
      final y = i * 170.0 + DiveGame._hash(i) * 90;
      if (y < p.top + 60 || y > p.bottom - 40) continue;
      final s = DiveGame._hash(i * 3 + 1) < 0.5 ? -1.0 : 1.0;
      drawFxAt(canvas, 'roc_cristal', Offset(p.xAt(y) + s * (p.halfAt(y) + 14), y), 42, angle: -s * pi / 2, alpha: fade * _fade(p, y));
    }
  }

  void _drawLava(Canvas canvas, BoostPath p, List<Offset> left, List<Offset> right, double y0, double y1, double alpha) {
    final beat = 0.85 + 0.15 * sin(g.clock * 5);
    // Perdu : en une demi-seconde, la lave s'éteint en roche froide.
    final since = p.lostAt < 0 ? -1.0 : g.clock - p.lostAt;
    final cold = (since / 0.5).clamp(0.0, 1.0);
    canvas.drawPath(_ribbon(left, right), Paint()..shader = _faded(p, Color.fromRGBO(255, 120, 40, 0.10 * alpha * (1 - cold))));
    for (final side in [left, right]) {
      final s = identical(side, left) ? -1.0 : 1.0;
      final wall = _line([for (final o in side) o + Offset(s * 17, 0)]);
      void stroke(double width, Color c) => canvas.drawPath(
          wall,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = width
            ..strokeCap = StrokeCap.round
            ..shader = _faded(p, c.withValues(alpha: c.a * alpha)));
      // La coulée, sous les rochers, les soude en une seule paroi.
      stroke(58, Color.lerp(const Color(0x33FF5722), const Color(0x00000000), cold)!);
      stroke(34, Color.lerp(const Color(0xFF5D1F12), const Color(0xFF221D1F), cold)!);
      stroke(18, Color.lerp(Color.lerp(const Color(0xFFE64A19), const Color(0xFFFF9800), beat), const Color(0xFF3A3437), cold)!);
      void row(List<String> names, double a, {double out = 14, double size = 40, double step = 23, Color? tint, int seed = 0}) =>
          _rocks(canvas, p, y0, y1, s, names, out: out, size: size, step: step, alpha: a * alpha, tint: tint, seed: seed);
      const hot = ['roc_lave_1', 'roc_lave_2', 'roc_lave_1', 'roc_lave_2', 'roc_lave_3'];
      const dead = ['roc_froid'];
      if (cold < 1) row(hot, 1, out: 33, size: 34, step: 29, tint: const Color(0xFFB09A96), seed: 700);
      if (cold > 0) row(dead, cold, out: 33, size: 34, step: 29, tint: const Color(0xFFB09A96), seed: 700);
      if (cold < 1) row(hot, 1);
      if (cold > 0) row(dead, cold);
    }
    // Une bouffée de fumée part de l'endroit touché.
    if (since >= 0 && since < 1.2 && alpha == 1) {
      final k = since / 1.2;
      for (var i = 0; i < 16; i++) {
        final y = p.lostY + (DiveGame._hash(i) - 0.5) * 220;
        final s = i.isEven ? -1.0 : 1.0;
        final q = Offset(p.xAt(y) + s * (p.halfAt(y) + 6 - 50 * k * DiveGame._hash(i + 5)), y - 60 * k);
        canvas.drawCircle(q, 10 + 26 * k, Paint()..color = Color.fromRGBO(170, 160, 160, 0.55 * (1 - k)));
      }
    }
    if (identical(p, path) && alpha == 1) {
      // Plus on longe la paroi, plus les étincelles volent.
      final heat = _heat;
      final s = (g.hookX - p.xAt(g.hookY)).sign;
      for (var i = 0; i < (heat * 12).round(); i++) {
        final t = (g.clock * 2.4 + i * 0.137) % 1.0;
        canvas.drawCircle(Offset(g.hookX + s * (12 - 26 * t * DiveGame._hash(i + 3)), g.hookY - 90 * t), 3.2 * (1 - t),
            Paint()..color = Color.fromRGBO(255, 214, 110, 0.9 * (1 - t)));
      }
    }
  }

  /// Traits de vitesse pendant une descente accélérée (coordonnées de l'écran).
  void drawSpeed(Canvas canvas, double w, double h) {
    final k = gliding ? sin(pi * (_t / _dur)) : (riding ? 0.8 : (path == null ? 0.0 : ((speedMult - 1) / 2).clamp(0.0, 1.0)));
    if (k <= 0.05 || path?.kind == PathKind.grotte) return;
    final v = gliding ? 2600.0 : 1300.0;
    for (var i = 0; i < 22; i++) {
      final x = DiveGame._hash(i * 3 + 5) * w;
      final len = 60 + 120 * DiveGame._hash(i + 11);
      final y = h - (g.clock * v * (0.6 + 0.4 * DiveGame._hash(i + 77)) + DiveGame._hash(i * 7) * h) % (h + len);
      canvas.drawLine(
          Offset(x, y),
          Offset(x, y + len),
          Paint()
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round
            ..color = Color.fromRGBO(235, 250, 255, 0.34 * k));
    }
  }

  /// Anneau « accroche-toi » autour du géant.
  void drawGiantMark(Canvas canvas) {
    final f = giant;
    if (f == null) return;
    if (riding) {
      // Sur son dos : un anneau discret, qui devient orange et bat quand on va le lâcher.
      final slip = _off > 0;
      canvas.drawCircle(
          Offset(f.x, f.y - f.h * 0.12),
          slip ? 40 + 6 * sin(g.clock * 16) : 34,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = slip ? 5 : 2.5
            ..color = slip ? const Color(0xFFFF9800) : const Color(0x99F1F8E9));
      return;
    }
    final r = 34 + 4 * sin(g.clock * 5);
    final c = Offset(f.x, f.y - f.h * 0.12);
    canvas.drawCircle(c, r, Paint()..color = const Color(0x33C5E1A5));
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..color = const Color(0xDDF1F8E9));
    for (final dy in const [-9.0, 3.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - 10, c.dy + dy)
            ..lineTo(c.dx, c.dy + dy + 8)
            ..lineTo(c.dx + 10, c.dy + dy),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFFFFFFFF));
    }
  }

  /// Portail bleu (100 m plus bas) ou or (salle au trésor).
  void drawPortal(Canvas canvas, HazardObj hz) {
    if (hz.cooldown > 50) return;
    final gold = hz.dir < 0;
    final main = gold ? const Color(0xFFFFC93C) : const Color(0xFF448AFF);
    final p = Offset(hz.x, hz.y);
    canvas.drawCircle(p, 62, Paint()..shader = Gradient.radial(p, 62, [main.withValues(alpha: 0.6), main.withValues(alpha: 0)]));
    if (gold) {
      final vortex = Sprites.fx['vortex_or'];
      if (vortex != null) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(g.clock * 1.4);
        final sz = 112 * (1 + 0.04 * sin(g.clock * 4));
        final src = Offset.zero & Size(vortex.width.toDouble(), vortex.height.toDouble());
        canvas.drawImageRect(vortex, src, Rect.fromCenter(center: Offset.zero, width: sz, height: sz), Paint()..filterQuality = FilterQuality.medium);
        canvas.restore();
      }
    }
    g._drawObject(canvas, gold ? 'portail_or' : 'portail', p, gold ? 88 : 72, stretch: 1 + 0.04 * sin(g.clock * 4));
  }

  /// Trou noir : un grand anneau lumineux qu'on voit de loin.
  void drawHole(Canvas canvas, HazardObj hz) {
    if (hz.cooldown > 50) return;
    final p = Offset(hz.x, hz.y);
    final pulse = 1 + 0.05 * sin(g.clock * 3);
    canvas.drawCircle(p, 120 * pulse, Paint()..shader = Gradient.radial(p, 120 * pulse, const [Color(0x88D500F9), Color(0x337C4DFF), Color(0x007C4DFF)], const [0.2, 0.6, 1]));
    final ring = Sprites.fx['anneau_trounoir'];
    if (ring != null) {
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(-g.clock * 0.8);
      final sz = 210 * pulse;
      final src = Offset.zero & Size(ring.width.toDouble(), ring.height.toDouble());
      canvas.drawImageRect(ring, src, Rect.fromCenter(center: Offset.zero, width: sz, height: sz), Paint()..filterQuality = FilterQuality.medium);
      canvas.restore();
    }
    g._drawObject(canvas, 'trounoir', p, 168 * pulse);
  }

  /// Orbite : les tours comptés et la flèche qui s'allonge (coordonnées de l'écran).
  void drawOrbit(Canvas canvas, double w, double h) {
    final hz = hole;
    if (hz == null) return;
    final c = Offset(hz.x, hz.y - g.camY);
    final n = min(maxTurns, turns);
    final len = 60 + 29 * n;
    final tip = Offset(c.dx, min(h - 30, c.dy + 60 + len));
    final arrow = Paint()
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(const Color(0x66EA80FC), const Color(0xFFFFD166), n / maxTurns)!;
    canvas.drawLine(Offset(c.dx, c.dy + 52), tip, arrow);
    canvas.drawPath(
        Path()
          ..moveTo(tip.dx - 24, tip.dy - 14)
          ..lineTo(tip.dx, tip.dy + 14)
          ..lineTo(tip.dx + 24, tip.dy - 14)
          ..close(),
        Paint()..color = arrow.color);
    if (n >= 0.6) g._text(canvas, '${holeMeters(n).round()} m', Offset(c.dx + 26, tip.dy - 34), size: 20, bold: true, outline: true);
    // Temps restant autour du trou noir.
    canvas.drawArc(Rect.fromCircle(center: c, radius: 100), -pi / 2, 2 * pi * (1 - (_orbitT / orbitTime).clamp(0.0, 1.0)), false,
        Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = const Color(0xCCFFFFFF));
    if (!_spun) {
      // Un doigt qui montre le geste, tant qu'on n'a pas commencé.
      final o = Offset(w / 2, h * 0.78);
      final a = g.clock * 5;
      canvas.drawCircle(o, 46, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = const Color(0x88FFFFFF));
      canvas.drawCircle(o + Offset(cos(a), sin(a)) * 46, 17, Paint()..color = const Color(0xFFFFFFFF));
      canvas.drawCircle(o + Offset(cos(a), sin(a)) * 46, 17, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = const Color(0xFFFF7A59));
    }
  }

  /// Salle au trésor : fond d'or et guirlande de pièces (coordonnées de l'écran, sous l'hameçon).
  void drawRoom(Canvas canvas, double w, double h) {
    if (!inRoom) return;
    final a = min(1.0, min((roomTime - _room) / 0.4, _room / 0.4));
    canvas.drawRect(Offset.zero & Size(w, h),
        Paint()..shader = Gradient.linear(Offset.zero, Offset(0, h), [Color.fromRGBO(110, 66, 12, a), Color.fromRGBO(46, 20, 66, a)]));
    for (var i = 0; i < 26; i++) {
      final y = h - (g.clock * 120 * (0.5 + DiveGame._hash(i)) + DiveGame._hash(i * 5) * h) % h;
      canvas.drawCircle(Offset(DiveGame._hash(i * 3 + 1) * w, y), 1.5 + 2 * DiveGame._hash(i + 31), Paint()..color = Color.fromRGBO(255, 224, 130, 0.5 * a));
    }
    for (final c in _coins) {
      _coin(canvas, c, 13);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.2, h - 34, w * 0.6, 10), const Radius.circular(5)), Paint()..color = const Color(0x55000000));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.2, h - 34, w * 0.6 * (_room / roomTime), 10), const Radius.circular(5)),
        Paint()..color = const Color(0xFFFFD166));
  }

  void _coin(Canvas canvas, Offset c, double r) {
    final k = 0.35 + 0.65 * cos(g.clock * 4 + c.dy / 60).abs();
    // La pièce tourne : de face quand elle est large, de trois quarts sinon.
    final art = k > 0.8 ? 'piece' : 'piece_tranche';
    if (g._drawArt(canvas, art, c, r * 2.2, squash: k > 0.8 ? k : (k / 0.8).clamp(0.45, 1))) return;
    canvas.drawOval(Rect.fromCenter(center: c, width: r * 2 * k, height: r * 2), Paint()..color = const Color(0xFFB8860B));
    canvas.drawOval(Rect.fromCenter(center: c, width: r * 1.6 * k, height: r * 1.6), Paint()..color = const Color(0xFFFFD54F));
  }

  /// Bouton de l'Élan : un anneau qui se remplit, puis qui bat quand le plongeon est prêt.
  void drawElan(Canvas canvas) {
    if (!elanOpen || g._bossOn) return;
    final c = elanButton;
    final ready = elan >= 1 && elanFree;
    final beat = (sin(g.clock * 6) + 1) / 2;
    const r = DiveGame.powerRadius;
    if (ready) canvas.drawCircle(c, r + 8 + 5 * beat, Paint()..color = Color.fromRGBO(128, 222, 234, 0.35 + 0.2 * beat));
    canvas.drawCircle(c, r, Paint()..color = ready ? const Color(0xFF11998D) : const Color(0xB30B2B36));
    canvas.drawCircle(c, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0x55FFFFFF));
    if (elan > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), -pi / 2, 2 * pi * elan, false,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 5..strokeCap = StrokeCap.round..color = ready ? const Color(0xFFFFD166) : const Color(0xFF80DEEA));
    }
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Color.fromRGBO(255, 255, 255, ready ? 1 : 0.55);
    final dy = ready ? 3 * beat : 0.0;
    if (g._drawArt(canvas, 'double_chevron', c + Offset(0, dy), 34, alpha: ready ? 1 : 0.55)) {
      if (ready) g._text(canvas, tr('Plonge !', 'Plunge!'), c + const Offset(0, r + 8), size: 13, bold: true, center: true, outline: true);
      return;
    }
    for (final y in const [-11.0, 2.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - 11, c.dy + y + dy)
            ..lineTo(c.dx, c.dy + y + 9 + dy)
            ..lineTo(c.dx + 11, c.dy + y + dy),
          ink);
    }
    if (ready) g._text(canvas, tr('Plonge !', 'Plunge!'), c + const Offset(0, r + 8), size: 13, bold: true, center: true, outline: true);
  }
}
