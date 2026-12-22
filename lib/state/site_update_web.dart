import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// sw.js garde les fichiers du jeu : une version neuve se télécharge à côté, puis attend le prochain lancement
/// (web/index.html lui donne alors la main). On la cherche, et on dit si elle est prête.
Future<bool> newSiteReady() async {
  try {
    final reg = await web.window.navigator.serviceWorker.getRegistration().toDart;
    if (reg == null) return false;
    if (reg.waiting != null) return true;
    // Pas encore téléchargée : elle sera prête au retour suivant.
    reg.update().toDart.ignore();
    return false;
  } catch (_) {
    return false;
  }
}

void reloadSite() => web.window.location.reload();
