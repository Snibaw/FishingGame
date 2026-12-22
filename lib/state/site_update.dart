/// Version navigateur : savoir si une nouvelle version du site attend, et la prendre. Sans effet sur Android.
library;

export 'site_update_app.dart' if (dart.library.js_interop) 'site_update_web.dart';
