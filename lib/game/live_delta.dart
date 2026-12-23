import 'dart:convert';

/// Le direct n'envoie que ce qui change. Les poissons et les dangers avancent tout seuls chez le spectateur, à la
/// vitesse annoncée : on n'en reparle que s'ils s'écartent de la route prévue, apparaissent ou disparaissent.
/// Une photo complète part de temps en temps (et à chaque nouvel arrivant), ce qui rattrape toute coupure.

/// Écart toléré avec la route prévue, en pixels.
const _drift = 3.0;

/// Entre deux photos complètes, et au plus entre deux envois (secondes).
const _fullEvery = 3.0, _heartbeat = 0.5;

/// Poissons et dangers : leur liste, leur ajout, leur retrait.
const _moving = {'f': ('f+', 'f-'), 'd': ('d+', 'd-')};

double _r1(double v) => (v * 10).round() / 10;

/// La route d'un objet telle que le spectateur la prévoit, et sa dernière place vue (pour mesurer sa vitesse).
class _Road {
  String still = '';
  double x = 0, y = 0, vx = 0, vy = 0, at = 0, lastX = 0, lastY = 0, lastAt = -1;
}

/// Côté plongeur. Un objet est une liste [numéro, sorte, x, y, …] ; on lui ajoute sa vitesse à la fin.
class LiveEncoder {
  final Map<String, String> _sent = {};
  final Map<String, Map<int, _Road>> _roads = {'f': {}, 'd': {}};
  double _fullAt = -1e9, _sentAt = 0;

  /// Un nouveau spectateur ou une coupure : la prochaine photo est complète.
  void reset() => _fullAt = -1e9;

  /// Ce qu'il faut envoyer pour la photo [frame] prise à l'instant [now], ou null s'il n'y a rien à dire.
  Map<String, dynamic>? encode(Map<String, dynamic> frame, double now) {
    final full = now - _fullAt >= _fullEvery;
    if (full) {
      _fullAt = now;
      _sent.clear();
    }
    final out = <String, dynamic>{'a': 'f', 'i': frame['i']};
    var news = full;
    for (final key in {...frame.keys, ..._sent.keys}) {
      if (key == 'a' || key == 'i' || key == 'ev' || _moving.containsKey(key)) continue;
      final value = frame[key], text = jsonEncode(value);
      if (!full && _sent[key] == text) continue;
      value == null ? _sent.remove(key) : _sent[key] = text;
      out[key] = value;
      news = true;
    }
    for (final MapEntry(key: key, value: (added, removed)) in _moving.entries) {
      final roads = _roads[key]!;
      final list = <List<dynamic>>[];
      final here = <int>{};
      for (final e in (frame[key] as List? ?? const []).cast<List<dynamic>>()) {
        final id = (e[0] as num).toInt(), x = (e[2] as num).toDouble(), y = (e[3] as num).toDouble();
        here.add(id);
        final road = roads.putIfAbsent(id, _Road.new);
        final still = jsonEncode([for (var i = 0; i < e.length; i++) if (i != 2 && i != 3) e[i]]);
        final dt = now - road.lastAt;
        final vx = road.lastAt < 0 || dt < 0.01 ? road.vx : (x - road.lastX) / dt;
        final vy = road.lastAt < 0 || dt < 0.01 ? road.vy : (y - road.lastY) / dt;
        road
          ..lastX = x
          ..lastY = y
          ..lastAt = now;
        final off = (road.x + road.vx * (now - road.at) - x).abs() + (road.y + road.vy * (now - road.at) - y).abs();
        if (!full && road.still == still && off <= _drift) continue;
        road
          ..still = still
          ..x = x
          ..y = y
          ..vx = _r1(vx)
          ..vy = _r1(vy)
          ..at = now;
        list.add([...e, road.vx, road.vy]);
      }
      final gone = [for (final id in roads.keys) if (!here.contains(id)) id];
      for (final id in gone) {
        roads.remove(id);
      }
      if (full) {
        out[key] = list;
        continue;
      }
      if (list.isNotEmpty) out[added] = list;
      if (gone.isNotEmpty) out[removed] = gone;
      if (list.isNotEmpty || gone.isNotEmpty) news = true;
    }
    if (frame['ev'] case final Object events) {
      out['ev'] = events;
      news = true;
    }
    if (!news && now - _sentAt < _heartbeat) return null;
    _sentAt = now;
    return out;
  }
}

/// Côté spectateur : reconstitue la photo entière. Un objet dont on n'a pas reparlé garde la même liste : son
/// dessin continue sur sa route.
class LiveMerge {
  final Map<String, dynamic> _state = {};
  final Map<String, Map<int, Object?>> _items = {'f': {}, 'd': {}};

  void reset() {
    _state.clear();
    for (final m in _items.values) {
      m.clear();
    }
  }

  /// La photo à montrer, ou null tant qu'il manque la photo complète.
  Map<String, dynamic>? apply(Map<String, dynamic> m) {
    final full = m.containsKey('f');
    if (full) {
      reset();
    } else if (_state.isEmpty || m['i'] != _state['i']) {
      return null;
    }
    for (final MapEntry(key: key, value: (added, removed)) in _moving.entries) {
      final items = _items[key]!;
      for (final id in (m[removed] as List? ?? const [])) {
        items.remove((id as num).toInt());
      }
      for (final e in ((full ? m[key] : m[added]) as List? ?? const [])) {
        items[((e as List)[0] as num).toInt()] = e;
      }
    }
    for (final MapEntry(:key, :value) in m.entries) {
      if (key == 'ev' || _moving.containsKey(key) || key.endsWith('+') || key.endsWith('-')) continue;
      value == null ? _state.remove(key) : _state[key] = value;
    }
    return {
      ..._state,
      for (final MapEntry(:key, :value) in _items.entries) key: [...value.values],
      if (m['ev'] != null) 'ev': m['ev'],
    };
  }
}
