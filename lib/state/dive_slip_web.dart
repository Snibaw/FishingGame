import 'package:web/web.dart' as web;

/// Directement dans le navigateur : l'écriture est faite tout de suite, avant qu'un rechargement puisse la devancer.
const keepsSlip = true;
const _key = 'plongee_en_cours';

String? readSlip() => web.window.localStorage.getItem(_key);

void writeSlip(String text) {
  try {
    web.window.localStorage.setItem(_key, text);
  } catch (_) {} // Stockage plein ou refusé : la pêche ne sera simplement pas reprise.
}

void removeSlip() => web.window.localStorage.removeItem(_key);
