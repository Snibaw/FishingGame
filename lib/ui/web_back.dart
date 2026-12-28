/// Sur le site, le retour arrière du navigateur ferme le menu ouvert, comme sur Android.
library;

export 'web_back_app.dart' if (dart.library.js_interop) 'web_back_web.dart';
