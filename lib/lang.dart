import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Langue du jeu : français ou anglais.
///
/// Chaque texte affiché s'écrit avec ses deux langues côte à côte, impossible d'en oublier une :
/// - dans le code : `tr('Le port', 'The Port')`, variables comprises ;
/// - dans une table `const` : `Tr('Le port', 'The Port')`, lue par un getter `.text`.
///
/// Ne jamais garder le résultat de [tr] dans une variable globale ou `static` : elle resterait
/// dans l'ancienne langue quand le joueur en change.
abstract final class Lang {
  static const _key = 'lang';

  /// Choix du joueur : 'fr', 'en', ou null pour suivre l'appareil.
  static String? choice;

  /// Vrai quand le jeu s'affiche en anglais. Français par défaut (et dans les tests).
  static bool en = false;

  static String get code => en ? 'en' : 'fr';

  /// Pendant une plongée que d'autres regardent : chaque texte affiché et son pendant dans l'autre langue, pour que
  /// chacun le lise dans la sienne. Null le reste du temps.
  static Map<String, String>? twins;

  /// Le texte [shown], tel qu'il est affiché ici, en français et en anglais.
  static (String, String) both(String shown) {
    final other = twins?[shown] ?? shown;
    return en ? (other, shown) : (shown, other);
  }

  /// À appeler avant le premier écran.
  static Future<void> init() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      choice = saved == 'fr' || saved == 'en' ? saved : null;
    } catch (_) {
      // Stockage indisponible : on suit l'appareil.
    }
    _apply();
  }

  static Future<void> choose(String? lang) async {
    choice = lang;
    _apply();
    _redrawEverything();
    final prefs = await SharedPreferences.getInstance();
    lang == null ? await prefs.remove(_key) : await prefs.setString(_key, lang);
  }

  /// L'appareil a changé de langue pendant que le jeu était ouvert.
  static void onDeviceChange() {
    if (choice != null) return;
    final before = en;
    _apply();
    if (en != before) _redrawEverything();
  }

  static void _apply() => en = choice != null ? choice == 'en' : !_deviceSpeaksFrench;

  /// La première langue de l'appareil décide : le français pour les francophones, l'anglais pour tous les autres.
  static bool get _deviceSpeaksFrench => WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'fr';

  /// Les widgets `const` ne se redessinent pas tout seuls : on redemande à chacun de se construire.
  static void _redrawEverything() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}

/// Le texte dans la langue du joueur.
String tr(String fr, String en) {
  final shown = Lang.en ? en : fr;
  final twins = Lang.twins;
  if (twins != null) {
    if (twins.length > 600) twins.clear();
    twins[shown] = Lang.en ? fr : en;
  }
  return shown;
}

/// Un texte dans les deux langues, pour les tables `const`.
class Tr {
  const Tr(this.fr, this.en);

  /// Le même mot dans les deux langues.
  const Tr.same(String s) : fr = s, en = s;

  final String fr, en;

  String get text => Lang.en ? en : fr;
}

/// « 25 % » en français, « 25% » en anglais : s'écrit collé au nombre.
String get pct => Lang.en ? '%' : ' %';

extension DecimalText on String {
  /// Virgule en français, point en anglais : `2.5.toStringAsFixed(1).dec`.
  String get dec => Lang.en ? this : replaceAll('.', ',');
}
