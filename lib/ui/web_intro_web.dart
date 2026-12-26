import 'dart:js_interop';

@JS('introEtat')
external _Intro? get _intro;

extension type _Intro._(JSObject _) implements JSObject {
  external JSPromise get fin;
  external set pret(bool value);
  external void relais();
}

/// Vrai quand la page joue l'intro (web/intro.js).
bool get webIntro => _intro != null;

Future<void> webIntroEnd() async => await _intro?.fin.toDart;

void webIntroShown() => _intro?.relais();

void webIntroReady() => _intro?.pret = true;
