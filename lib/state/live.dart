import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/crew.dart';
import '../lang.dart';
import 'crew.dart';
import 'online.dart';

typedef LiveOpen = WebSocketChannel Function(Uri, List<String>);

/// La liaison du direct avec un ami (en face : server/live/worker.js). [host] est celui qui plonge.
/// Une coupure se répare toute seule tant que la liaison n'est pas fermée.
class LiveLink {
  LiveLink({required this.token, required this.host, required this.hear, LiveOpen? open}) : _open = open ?? ((u, p) => WebSocketChannel.connect(u, protocols: p)) {
    _connect();
    // Sans rien à dire, une liaison finit par être coupée en route.
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => send({'a': 'ping'}));
  }

  final String token, host;
  final void Function(Map<String, dynamic>) hear;
  final LiveOpen _open;

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _heard;
  Timer? _clock, _retry;
  bool _gone = false;

  /// Coupures de suite sans rien recevoir : chaque essai attend deux fois plus, jusqu'à une demi-minute.
  int _cuts = 0;

  void _connect() {
    if (_gone) return;
    _heard?.cancel();
    final site = Online.address;
    final uri = site.replace(scheme: site.scheme == 'http' ? 'ws' : 'wss', path: '/api/coop', queryParameters: {'direct': '1', 'avec': host, 'langue': Lang.en ? 'en' : 'fr'});
    try {
      final ws = _ws = _open(uri, ['fe1', token]);
      ws.ready.then((_) {}, onError: (_) {});
      _heard = ws.stream.listen(_hear, onDone: () => _cut(ws), onError: (_) => _cut(ws));
    } catch (_) {
      _cut(null);
    }
  }

  void _cut(WebSocketChannel? ws) {
    if (_gone || ws != null && ws != _ws) return;
    _ws = null;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: min(30, 2 << min(_cuts++, 4))), _connect);
    hear({'a': 'cut'});
  }

  void _hear(dynamic raw) {
    if (_gone || raw is! String) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      _cuts = 0;
      // Refusé (plus dans l'équipage, compte déconnecté) : inutile d'insister.
      if (m['a'] == 'no') close();
      hear(m);
    } catch (_) {}
  }

  void send(Map<String, dynamic> m) {
    try {
      _ws?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  void close() {
    _gone = true;
    _clock?.cancel();
    _retry?.cancel();
    _heard?.cancel();
    _ws?.sink.close();
    _ws = null;
  }
}

/// Côté plongeur : ne s'allume que si un équipier dit me regarder, et n'envoie que tant que la liaison
/// confirme qu'il est là. Sans spectateur, rien ne part et rien n'est calculé.
class LiveCast {
  LiveCast({required this.frame, required Duration pace, this.onCheer, this.onTeam, this.fast, this.more, this.fresh, Crew? crew, LiveOpen? open})
      : _crew = crew ?? Crew.instance,
        _opener = open {
    _crew.addListener(_check);
    // Avec des invités, deux fois plus de photos (ils dirigent d'après elles), et la suite du combat encore plus souvent.
    _sender = Timer.periodic(pace ~/ 4, (t) {
      final team = fast?.call() ?? false;
      if (t.tick % 4 == 0 || team && t.tick.isEven) _send();
      // La suite du combat, pour les invités.
      if (team) flush();
    });
    _check();
  }

  /// La scène à montrer, lue seulement quand quelqu'un regarde.
  final Map<String, dynamic>? Function() frame;

  /// Un spectateur m'encourage : son pseudo, et si c'est une bulle d'air (sinon un bravo).
  final void Function(String from, bool air)? onCheer;

  /// Ce qui concerne les invités : une demande pour plonger avec moi, leurs doigts, leurs coups.
  final void Function(Map<String, dynamic>)? onTeam;
  final bool Function()? fast;
  final Map<String, dynamic>? Function()? more;

  /// Un spectateur arrive ou revient : la prochaine photo doit tout redire.
  final VoidCallback? fresh;
  final Crew _crew;

  /// La suite du combat, sans attendre le prochain tic (après le coup d'un invité).
  void flush() {
    if (more?.call() case final m?) _link?.send(m);
  }

  /// Ma réponse à une demande, ou la fin de la plongée et ce qu'elle a donné.
  void tell(Map<String, dynamic> m) => _link?.send(m);
  final LiveOpen? _opener;

  /// Les équipiers qui regardent, pour le dire au plongeur.
  final ValueNotifier<List<String>> viewers = ValueNotifier(const []);

  LiveLink? _link;
  late final Timer _sender;
  int _eyes = 0;

  void _check() {
    final me = Online.instance.playerName, token = Online.instance.token;
    final names = me == null
        ? const <String>[]
        // Ceux du salon sont attendus sans que leur signe de vie soit arrivé.
        : {..._crew.salonMates, for (final m in _crew.aboard) if (m.doing == MateDoing.watch && m.what == me) m.name}.toList();
    if (!listEquals(names, viewers.value)) viewers.value = names;
    if (names.isEmpty || token == null) {
      _link?.close();
      _link = null;
      _eyes = 0;
    } else {
      _link ??= LiveLink(
        token: token,
        host: me!,
        open: _opener,
        hear: (m) {
          if (m['a'] == 'eyes') {
            _eyes = (m['n'] as num).toInt();
            fresh?.call();
          }
          if (m['a'] == 'cut') _eyes = 0;
          if (const {'ask', 'crew', 'h', 'i', 'w', 'left'}.contains(m['a'])) onTeam?.call(m);
          if (m['a'] == 'cheer') {
            if (m['from'] case final String from) onCheer?.call(from, m['k'] == 1);
          }
        },
      );
    }
  }

  void _send() {
    if (_eyes == 0) return;
    if (frame() case final f?) _link?.send(f);
  }

  void dispose() {
    _crew.removeListener(_check);
    _sender.cancel();
    _link?.close();
    viewers.dispose();
  }
}
