import 'dart:js_interop';

import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

/// Entrées d'historique posées d'avance, soit autant de retours d'affilée sans toucher l'écran.
const _reserve = 8;

/// Le moteur de Flutter remet son entrée d'historique pendant le retour lui-même, sans geste du joueur : Chrome et
/// Safari sautent une telle entrée au retour suivant, et la page se rechargeait. On se passe donc de lui : les entrées
/// sont posées pendant un toucher, et chaque retour en consomme une. [back] ferme ce qui est ouvert, et répond faux
/// quand il n'y a rien à fermer.
void initWebBack(Future<bool> Function() back) {
  setUrlStrategy(null);
  final history = web.window.history;

  // « retour » : hauteur dans la réserve. « dessous » : entrées à nous laissées par un chargement précédent.
  (int, int) read() {
    final state = history.state.dartify();
    if (state is! Map) return (0, 0);
    return ((state['retour'] as num?)?.toInt() ?? 0, (state['dessous'] as num?)?.toInt() ?? 0);
  }

  JSAny? entry(int level, int under) => {'retour': level, 'dessous': under}.jsify();

  final (level, under) = read();
  final below = level + under;
  history.replaceState(entry(0, below), '');
  var at = 0;

  void refill(web.Event _) {
    for (var i = read().$1; i < _reserve; i++) {
      history.pushState(entry(i + 1, below), '');
    }
    at = _reserve;
  }

  for (final gesture in ['pointerup', 'touchend', 'keydown', 'click']) {
    web.window.addEventListener(gesture, refill.toJS, web.AddEventListenerOptions(capture: true, passive: true));
  }

  Future<void> popped() async {
    final now = read().$1, before = at;
    at = now;
    if (now >= before) return; // « Suivant » : rien à fermer.
    // Rien d'ouvert : on quitte le jeu, en sautant le reste de la réserve.
    if (!await back()) history.go(-(now + below + 1));
  }

  web.window.addEventListener('popstate', ((web.Event _) {
    popped();
  }).toJS);
}
