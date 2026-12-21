/// Lecture des sons : audioplayers sur téléphone, Web Audio dans le navigateur.
/// Sur iPhone, un lecteur web classique ignore le volume et refuse de démarrer sans un toucher par son.
library;

export 'audio_app.dart' if (dart.library.js_interop) 'audio_web.dart';
