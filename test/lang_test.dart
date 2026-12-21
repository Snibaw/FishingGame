import 'dart:io';

import 'package:fishing_evolved/data/achievements.dart';
import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/endgame.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/lang.dart';
import 'package:fishing_evolved/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fin (exclue) de la chaîne qui commence en [i], interpolations comprises.
int _stringEnd(String s, int i) {
  final raw = i > 0 && s[i - 1] == 'r' && !RegExp(r'\w').hasMatch(i > 1 ? s[i - 2] : ' ');
  final quote = s.startsWith(s[i] * 3, i) ? s[i] * 3 : s[i];
  i += quote.length;
  while (!s.startsWith(quote, i)) {
    if (!raw && s[i] == r'\') {
      i += 2;
    } else if (!raw && s.startsWith(r'${', i)) {
      i = _codeEnd(s, i + 2, '{', '}');
    } else {
      i++;
    }
  }
  return i + quote.length;
}

/// Fin (exclue) du bloc de code ouvert juste avant [i].
int _codeEnd(String s, int i, String open, String close) {
  for (var depth = 1; depth > 0;) {
    if (s[i] == "'" || s[i] == '"') {
      i = _stringEnd(s, i);
      continue;
    }
    if (s[i] == open) depth++;
    if (s[i] == close) depth--;
    i++;
  }
  return i;
}

/// Les textes accentués écrits hors de `tr(…)` et `Tr(…)`.
List<String> _frenchOnly(String s) {
  final out = <String>[];
  final call = RegExp(r'\b[tT]r\(');
  for (var i = 0; i < s.length;) {
    if (s.startsWith('//', i)) {
      final end = s.indexOf('\n', i);
      i = end < 0 ? s.length : end;
    } else if (call.matchAsPrefix(s, i) case final m?) {
      i = _codeEnd(s, m.end, '(', ')');
    } else if (s[i] == "'" || s[i] == '"') {
      final end = _stringEnd(s, i);
      final text = s.substring(i, end).replaceAll(RegExp(r'\b[tT]r\(.*\)'), '');
      if (RegExp('[àâçèéêëîïôùûœÀÂÇÈÉÊÎÔŒ«]').hasMatch(text)) out.add(text);
      i = end;
    } else {
      i++;
    }
  }
  return out;
}

void main() {
  tearDown(() => Lang.en = false);

  test('aucun texte français sans sa version anglaise', () {
    // Le nom de la langue dans le menu, une tournure propre au français, et des erreurs jamais affichées.
    const allowed = {"'Français'", r"'à ${label.toLowerCase()}'", "'écriture refusée'", r"'Notification non programmée : $e'"};
    final alone = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && !f.path.endsWith('lang.dart'))
          for (final t in _frenchOnly(f.readAsStringSync()))
            if (!allowed.contains(t)) '${f.path} : $t',
    ];
    expect(alone, isEmpty, reason: "Écris tr('français', 'english') (voir lib/lang.dart)");
  });

  test('les tables changent de langue avec le jeu', () {
    expect(Upgrade.plomb.label, 'Plomb');
    expect(speciesById('dorade').name, 'Dorade');
    Lang.en = true;
    expect(Upgrade.plomb.label, 'Sinker');
    expect(speciesById('dorade').name, 'Sea Bream');
    expect(constellationTree.first.label, 'Star of the Port');
  });

  test('aucun accent français dans les tables en anglais', () {
    Lang.en = true;
    final texts = [
      for (final s in allSpecies) s.name,
      for (final a in achievements) ...[a.title, a.text],
      for (final p in carnet) ...[p.title, p.story, p.task],
      for (final n in constellationTree) ...[n.label, n.description],
      for (final c in allCards)
        for (var lv = 1; lv <= c.maxLevel; lv++) ...[c.name, c.describe(lv), c.nextStep(lv) ?? ''],
      for (final u in Upgrade.values) ...[u.label, u.description, u.effectAt(1), u.effectAt(5)],
      for (final m in Monument.values)
        for (var star = 0; star <= Monument.maxStars; star++) m.descriptionAt(star),
      for (final m in Mascot.values) ...[m.label, m.description, m.descriptionAt(3)],
    ];
    final wrong = texts.where((t) => RegExp('[àâçèéêëîïôùûœ«»]| %| :|[{}]').hasMatch(t)).toList();
    expect(wrong, isEmpty);
  });

  test('nombres : virgule et Md en français, point et B en anglais', () {
    expect(shortNumber(4500000000), '4,5Md');
    expect('5$pct', '5 %');
    Lang.en = true;
    expect(shortNumber(4500000000), '4.5B');
    expect('5$pct', '5%');
  });
}
