import 'dart:convert';

import 'package:fishing_evolved/data/crew.dart';
import 'package:fishing_evolved/data/endgame.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/variants.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:fishing_evolved/state/crew.dart';
import 'package:fishing_evolved/state/online.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/state/profile.dart';
import 'package:fishing_evolved/ui/crew_sheet.dart';
import 'package:fishing_evolved/ui/invite_link.dart';
import 'package:fishing_evolved/ui/profile_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Un lundi.
  final day = DateTime.utc(2026, 12, 21, 12);

  test('records des équipiers : par monde, et lisibles quand ils sont proches', () {
    final m = Mate({'name': 'Lila', 'look': {'b': [340, 120]}, 'best': 900});
    expect([m.depthIn(0), m.depthIn(1), m.depthIn(3)], [340, 120, 0]);
    // Un jeu pas à jour : seul le premier monde est connu.
    expect(Mate({'name': 'Tom', 'look': {'n': 3}, 'best': 900}).depthIn(0), 900);
    final labels = mateRecordLabels([('b', 341), ('a', 340), ('c', 342)], 10, 341 * 10 - 18);
    expect([for (final l in labels) l.$1], ['a', 'b', 'c']);
    for (var i = 1; i < labels.length; i++) {
      expect(labels[i].$3 - labels[i - 1].$3, greaterThanOrEqualTo(15));
    }
  });

  test('niveaux d\'équipage', () {
    expect(crewLevelOf(0), (1, 0, 200));
    expect(crewLevelOf(199).$1, 1);
    expect(crewLevelOf(200).$1, 2);
    expect(crewLevelOf(1400).$1, 5);
    expect(crewLevelOf(5400).$1, 10);
  });

  test('la semaine des missions commence le lundi', () {
    final monday = missionWeek(missionDay(day));
    expect(missionWeek(missionDay(day.add(const Duration(days: 6)))), monday);
    expect(missionWeek(missionDay(day.subtract(const Duration(days: 1)))), monday - 1);
    for (var w = 0; w < 30; w++) {
      expect(weeklyMissions(w).map((m) => m.kind).toSet().length, 3);
    }
  });

  test('les missions ne comptent que dans un équipage, et partent une seule fois', () {
    final p = Player();
    final fish = allSpecies.firstWhere((s) => !s.boss);
    void dive() => p.crew.noteDive(catches: [for (var i = 0; i < 1000; i++) Catch(species: fish, variant: Variant.values.last, sizeCm: 10, value: 1, xp: 1)], chests: 50, depth: 100, record: 100, now: day);
    dive();
    expect(p.crew.toSend, isEmpty);
    p.crew.sync(1);
    for (var i = 0; i < 60; i++) {
      dive();
    }
    final sent = {...p.crew.toSend};
    expect(sent, isNotEmpty);
    expect(sent.length, p.crew.missions(day).where((m) => m.$3 >= m.$2.goal).length);
    p.crew.toSend.clear();
    dive();
    expect(p.crew.toSend, isEmpty);
    // Le lendemain, la mission du jour repart de zéro, pas celles de la semaine.
    final next = p.crew.missions(day.add(const Duration(days: 1)));
    expect(next.first.$3, 0);
    expect(next.skip(1).any((m) => m.$3 > 0), isTrue);
  });

  test('sauvegarde : tout revient, et une ancienne partie se lit', () async {
    final p = Player();
    p.crew.sync(12);
    p.crew.character = 'marin_mousse';
    p.crew.noteDive(catches: const [], chests: 3, depth: 100, record: 100, now: day);
    p.crew.openChest();
    final q = Player();
    expect(await q.importSave(p.exportSave()), isTrue);
    expect(q.crew.toJson(), p.crew.toJson());
    expect(q.crew.chestReady, isFalse);
    final old = (jsonDecode(p.exportSave()) as Map<String, dynamic>)..remove('crew');
    expect(await q.importSave(jsonEncode(old)), isTrue);
    expect((q.crew.level, q.crew.xpMult), (0, 1.0));
  });

  test('invitation en coop : des doublons n\'en font qu\'une, et fermée elle ne revient pas', () {
    final crew = Crew.instance, p = Player();
    final invite = {'name': 'Ami', 'kind': coopInviteSign};
    crew.debugShow(p, {'signs': [invite, invite]});
    crew.debugShow(p, {'signs': [invite]});
    expect(crew.coopInvite?.$1, 'Ami');
    expect(crew.signs, isEmpty);
    crew.closeInvite('Ami');
    crew.debugShow(p, {'signs': [invite]});
    expect(crew.coopInvite, isNull);
  });

  test('quitter l\'équipage garde les skins, pas le bonus', () {
    final p = Player();
    p.crew.sync(10);
    expect(p.crew.xpMult, closeTo(2, 0.001));
    expect(p.skinUnlocked(BoatSkin.equipage) && p.trailUnlocked(TrailSkin.equipage), isTrue);
    expect(p.skinUnlocked(BoatSkin.amiral) || p.hookUnlocked(HookSkin.equipage), isFalse);
    p.crew.sync(0);
    expect(p.crew.xpMult, 1);
    expect(p.skinUnlocked(BoatSkin.equipage), isTrue);
  });

  test('profil : ce qui part se relit, même abîmé', () {
    final p = Player();
    final sent = jsonDecode(jsonEncode(Profile.data(p))) as Map<String, dynamic>;
    expect(Profile.read(sent).character, 'marin_mousse');
    for (final k in sent.keys) {
      Profile.read({...sent, k: 'n\'importe quoi'});
      Profile.read({...sent}..remove(k));
    }
  });

  testWidgets('écrans d\'équipage et de profil sur un petit téléphone, textes agrandis', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final p = Player();
    Crew.instance.debugShow(p, {
      'crew': {
        'name': 'Les Marsouins du Grand', 'points': 90000, 'flag': [1, 2, 0, 4],
        'members': [
          for (var i = 0; i < 20; i++)
            {'name': 'Capitaine Nemo $i', 'me': i == 0, 'chief': i == 0, 'points': 99999, 'look': {'c': 'inconnu', 'n': 1200}, 'state': i > 12 ? null : {'k': 'dive', 'd': 3999}},
        ],
      },
    });
    for (final open in <void Function(BuildContext)>[
      for (var t = 0; t < 4; t++) (c) => showCrew(c, p, tab: t),
      (c) => showMate(c, p, Crew.instance.others.first),
      (c) => showMyProfile(c, p),
    ]) {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        builder: (_, child) => MediaQuery.withClampedTextScaling(minScaleFactor: 1.2, maxScaleFactor: 1.2, child: child!),
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('ouvrir')))),
      ));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('lien d\'invitation sans compte : qui invite, et « Non merci » l\'oublie', (tester) async {
    SharedPreferences.setMockInitialValues({inviteLinkKey: 'abcdefghjkmnpqrs'});
    final online = Online(client: MockClient((_) async => http.Response('{"name":"Les Marsouins","by":"Lila","level":4,"full":false}', 200)));
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    var done = false;
    offerCrewInvite(context, Player(), crew: Crew(online), online: online).then((had) => done = had);
    await tester.pumpAndSettle();
    expect(find.textContaining('Les Marsouins'), findsOneWidget);
    await tester.tap(find.text('Non merci'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect((await SharedPreferences.getInstance()).getString(inviteLinkKey), isNull);
  });
}
