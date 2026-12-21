import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Polices du navigateur (dossier web/fonts) : les mêmes que sur Android, sans dépendre des serveurs de Google.
Future<void> loadWebFonts() async {
  Future<ByteData> font(String name) async {
    final r = await http.get(Uri.base.resolve('/fonts/$name.ttf'));
    if (r.statusCode != 200) throw StateError('police $name : ${r.statusCode}');
    return ByteData.sublistView(r.bodyBytes);
  }

  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      loader.addFont(font(f));
    }
    await loader.load();
  }

  try {
    await Future.wait([
      family('Roboto', ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold', 'Roboto-Black']),
      family('serif', ['NotoSerif-Bold', 'NotoSerif-Black']),
    ]).timeout(const Duration(seconds: 10));
  } catch (_) {
    // Police manquante : le jeu s'affiche avec celle de secours.
  }
}
