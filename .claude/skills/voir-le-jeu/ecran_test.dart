// Photographie un écran du jeu sans le construire. Mode d'emploi : SKILL.md, à côté.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flame/game.dart' show GameWidget, Vector2;
import 'package:fishing_evolved/data/boss_stars.dart';
import 'package:fishing_evolved/data/cards.dart';
import 'package:fishing_evolved/data/crew.dart';
import 'package:fishing_evolved/data/endgame.dart' show Oath;
import 'package:fishing_evolved/data/endgame.dart';
import 'package:fishing_evolved/data/features.dart';
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/data/town.dart';
import 'package:fishing_evolved/data/upgrades.dart';
import 'package:fishing_evolved/data/zones.dart';
import 'package:fishing_evolved/game/dive_game.dart';
import 'package:fishing_evolved/game/hook_painter.dart';
import 'package:fishing_evolved/game/sprites.dart';
import 'package:fishing_evolved/game/trail_painter.dart';
import 'package:fishing_evolved/lang.dart';
import 'package:fishing_evolved/state/coop.dart';
import 'package:fishing_evolved/state/crew.dart';
import 'package:fishing_evolved/state/dive_setup.dart';
import 'package:fishing_evolved/state/online.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:fishing_evolved/state/visit.dart';
import 'package:fishing_evolved/ui/boss_book.dart';
import 'package:fishing_evolved/ui/cards_sheet.dart';
import 'package:fishing_evolved/ui/coop_screen.dart';
import 'package:fishing_evolved/ui/crew_sheet.dart';
import 'package:fishing_evolved/ui/endgame_sheets.dart'
    show showAquariumSheet, showConstellationsSheet, showEstateSheet, showMonumentsSheet, showPrepareSheet;
import 'package:fishing_evolved/ui/fx.dart' show showAscensionFx;
import 'package:fishing_evolved/ui/account_sheet.dart';
import 'package:fishing_evolved/ui/gift_dialog.dart';
import 'package:fishing_evolved/ui/home_screen.dart';
import 'package:fishing_evolved/ui/invite_link.dart';
import 'package:fishing_evolved/ui/port.dart';
import 'package:fishing_evolved/ui/profile_sheet.dart';
import 'package:fishing_evolved/ui/road.dart';
import 'package:fishing_evolved/ui/settings_sheet.dart';
import 'package:fishing_evolved/ui/sheets.dart';
import 'package:fishing_evolved/ui/skins_sheet.dart';
import 'package:fishing_evolved/ui/theme.dart';
import 'package:fishing_evolved/ui/town.dart';
import 'package:fishing_evolved/ui/visit.dart';
import 'package:fishing_evolved/ui/watch_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

String _env(String key, String or) => Platform.environment[key] ?? or;

/// Les quatre défis en cours, deux choisis pour le prochain cycle.
void _oaths(Player p) => p
  ..oaths = Oath.values.toSet()
  ..nextOaths = {Oath.mainsNues, Oath.plein}
  ..oathRanks[Oath.mainsNues] = 1;

/// Les menus qu'on peut photographier : ajouter ici celui qu'on vient de modifier.
final Map<String, void Function(BuildContext, Player)> _menus = {
  'ameliorations': showUpgradesSheet,
  // La fenêtre d'une carte, au milieu d'une liste qu'on parcourt en glissant.
  'carte': (c, p) {
    // Des cartes à emplacement et à combo : la fenêtre la plus haute.
    final list = allCards.where((x) => !x.retired && !x.isSailor && Player.usesSlot(x) && cardTags[x.id] != null && x.maxLevel > 1).take(9).toList();
    p.cards.addAll(list.map((x) => x.id));
    p.pearls = 100000;
    p.cardCopies[list[4].id] = 50;
    showCardDetail(c, p, list[4], among: list);
  },
  'cartes': (c, p) {
    // Trois cartes de chaque rareté, celles de départ comprises.
    for (final r in CardRarity.values) {
      p.cards.addAll(allCards.where((x) => x.rarity == r && !x.retired && !x.isSailor).take(3).map((x) => x.id));
    }
    showCardsSheet(c, p);
  },
  'marins': (c, p) {
    p.cards.addAll(sailorPlace.keys);
    showCardsSheet(c, p);
  },
  'carte_marin': (c, p) {
    _town(p);
    showCardDetail(c, p, cardById('marin_amiral')!);
  },
  'bestiaire': showBestiarySheet,
  'quai': showFleetSheet,
  'reglages': (c, p) => showSettingsSheet(c, player: p),
  'cadeau': (c, p) => showGift(c, Gift({'gold': 5000000, 'scales': 200, 'pearls': 50, 'nacre': 0, 'message': 'Bravo pour le boss du volcan !'})),
  'message': (c, p) => askMessage(c, (_) async {}),
  'port': (c, p) {
    _town(p);
    showTown(c, p);
  },
  'visites': (c, p) {
    _town(p);
    showTravel(c, p);
  },
  'visite': (c, p) {
    _town(p);
    for (final s in allSpecies.where((s) => s.boss)) {
      p.bossStars[s.id] = 1 + s.id.length % 4 * 2;
    }
  Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => VisitScreen(name: 'Capitaine Nemo', load: Future.value(TownView.preview(p)))));
  },
  for (final x in Place.values)
    'lieu_${x.name}': (c, p) {
      _town(p);
      showPlace(c, p, x);
    },
  // L'accueil avec un équipage connecté (POINTS=… pour son niveau).
  'accueil_equipage': (c, p) {
    p.wantedByWorld[p.world] = allSpecies.first.id;
    _crew(p);
    // Forcés sans regarder s'ils sont gagnés : c'est pour les voir.
    if (_env('BATEAU', '') case final b when b != '') p.boatSkin = BoatSkin.values.byName(b);
    if (_env('MARIN', '') case final m when m != '') p.charSkin = CharSkin.values.byName(m);
  },
  // Le port d'un équipier, avec le coup de pouce (ECRAN=coup_de_pouce).
  'coup_de_pouce': (c, p) {
    _town(p);
    _crew(p);
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => VisitScreen(name: 'Lila', load: Future.value(TownView.preview(p)))));
  },
  'fiche_joueur': (c, p) {
    _crew(p);
    showProfile(c, 'Lila');
  },
  // Un lien d'invitation ouvert par quelqu'un sans compte.
  'lien_recu': (c, p) {
    final online = Online(client: MockClient((_) async => http.Response('{"name":"Les Marsouins","by":"Lila","level":4,"full":false}', 200)));
    SharedPreferences.getInstance().then((prefs) async {
      await prefs.setString(inviteLinkKey, 'abcdefghjkmnpqrs');
      if (c.mounted) await offerCrewInvite(c, p, crew: Crew(online), online: online);
    });
  },
  'equipage_seul': (c, p) => showCrew(c, p),
  for (final (i, t) in const ['equipage', 'equipage_missions', 'equipage_niveaux'].indexed)
    t: (c, p) {
      _crew(p);
      showCrew(c, p, tab: i);
    },
  'equipier': (c, p) {
    _crew(p);
    showMate(c, p, Crew.instance.others.first);
  },
  'profil': (c, p) {
    _crew(p);
    showMyProfile(c, p);
  },
  // Le groupe de coop (COOP=niveau choisi), et un essai en cours depuis SECONDES_COOP secondes.
  'coop': (c, p) => _coop(c, p, playing: false),
  'coop_jeu': (c, p) => _coop(c, p, playing: true),
  'coop_perdu': (c, p) => _coop(c, p, playing: true, end: {'a': 'lost', 'n': 1, 'who': 'Lila', 'why': 'ligne'}),
  'coop_gagne': (c, p) => _coop(c, p, playing: true, end: {'a': 'won', 'n': 1, 'level': int.parse(_env('COOP', '4')), 'seed': 5}),
  // La plongée d'un équipier regardée en direct (BOSS=… pour un combat), et l'attente avant qu'elle n'arrive.
  'direct': (c, p) {
    _crew(p);
    final line = _Line();
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => WatchScreen(name: 'Capitaine Nemo', token: 'essai', open: (_, _) => line)));
    final diver = DiveGame(stats: p.prepareDive().copyWith(startDepth: double.parse(_env('PROFONDEUR', '30'))), onEnd: (_) {}, seed: int.parse(_env('GRAINE', '1')))
      ..onGameResize(Vector2(400, 860));
    void run(int n) {
      for (var i = 0; i < n; i++) {
        diver.update(1 / 60);
      }
    }
    run(10);
    if (Platform.environment['BOSS'] case final b?) diver.startBossTrial(speciesById(b));
    diver.pointerDown(const Offset(220, 400), 1);
    run(150);
    Timer(const Duration(milliseconds: 100), () => line.input.add(jsonEncode(diver.liveFrame())));
  },
  'direct_attente': (c, p) {
    _crew(p);
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => WatchScreen(name: 'Capitaine Nemo', token: 'essai', open: (_, _) => _Line())));
  },
  'route': showRoad,
  // Mondes engloutis 1 et 2 ouverts (avec NIVEAU=1070, 1920, 3020 ou 4370).
  'route_englouti': (c, p) {
    p
      ..ascensions = 21
      ..bathyscapheStage = 2;
    showRoad(c, p);
  },
  'boss': (c, p) {
    for (final (i, b) in bossLadderOf(p.world).take(5).indexed) {
      p.recordBossFight(BossResult(b.id, won: i < 4, errors: i % 2, seconds: i < 2 ? 5 : 90));
    }
    showBossBook(c, p);
  },
  'etoiles': (c, p) => showBossResult(c, p, const BossResult('boss_kraken', won: true, errors: 0, seconds: 12.4), won: p.recordBossFight(const BossResult('boss_kraken', won: true, errors: 0, seconds: 12.4))),
  'essai': (c, p) => showBossBook(c, p, test: true),
  'ascension': showAscensionSheet,
  // Les quatre défis d'ascension en cours, deux déjà choisis pour la suite.
  'defis': (c, p) {
    _oaths(p);
    showAscensionSheet(c, p);
  },
  'preparer': (c, p) {
    _oaths(p);
    showPrepareSheet(c, p, onShop: () {});
  },
  'ascension_faite': (c, p) => showAscensionFx(c, 4, 3, 2, oaths: [for (final o in Oath.values) (o, o.index % 3, 2)]),
  'boutique': showShopSheet,
  'bateaux': showSkinsSheet,
  'marins': (c, p) => showSkinsSheet(c, p, tab: 1),
  'hamecons': (c, p) => showSkinsSheet(c, p, tab: 2),
  'trainees': (c, p) => showSkinsSheet(c, p, tab: 3),
  'domaine': showEstateSheet,
  'mondes': showWorldsSheet,
  'quetes': showChallengesSheet,
  'monuments': showMonumentsSheet,
  'constellations': showConstellationsSheet,
  'aquarium': showAquariumSheet,
  // Par-dessus le bestiaire, comme en jeu.
  'regions': (c, p) {
    showBestiarySheet(c, p);
    showRegionMap(c, p);
  },
  'espece': (c, p) => showSpeciesSheet(c, p, allSpecies.first),
  'reglages': (c, p) => showSettingsSheet(c, player: p),
};

/// Les skins portés par chaque équipier.
const _worn = {
  'marin_mousse': {'k': 'classique', 'p': 'marin'},
  'marin_amiral': {'k': 'pirate', 'p': 'marin'},
  'marin_perliere': {'k': 'classique', 'p': 'grandMere'},
  'marin_vieux_loup': {'k': 'volcan', 'p': 'viking'},
  'marin_nageur': {'k': 'classique', 'p': 'ado'},
  'marin_vigie': {'k': 'banquise', 'p': 'marin'},
  'marin_bosco': {'k': 'classique', 'p': 'cuisinier'},
  'marin_conteuse': {'k': 'astral', 'p': 'marin'},
};

/// Un équipage de huit joueurs, cinq connectés.
void _crew(Player p) {
  final now = DateTime.now().millisecondsSinceEpoch;
  Map<String, dynamic> mate(String name, String look, [Map<String, dynamic>? state]) =>
      {'name': name, 'me': false, 'chief': name == 'Capitaine Nemo', 'points': 120, 'look': {'c': look, 'n': 84, ..._worn[look]!}, 'state': state};
  Crew.instance.debugShow(p, {
    'now': now, 'day': missionDay(), 'week': missionWeek(missionDay()),
    'crew': {
      'name': 'Les Marsouins', 'points': int.parse(_env('POINTS', '4000')), 'flag': [1, 2, 0, 4],
      'shared': [
        for (final (kind, goal, points, parts) in const [
          ('prises', 750, 300, [('Capitaine Nemo', 310), ('Romain', 142), ('Lila', 60)]),
          ('boss', 40, 200, [('Romain', 28), ('Lila', 14)]),
          ('coffres', 400, 150, [('Romain', 120)]),
          ('coop', 25, 200, <(String, int)>[]),
        ])
          {'kind': kind, 'goal': goal, 'points': points, 'done': kind == 'boss', 'n': parts.fold(0, (a, x) => a + x.$2), 'by': [for (final (n, v) in parts) {'name': n, 'n': v}]},
      ],
      'members': [
        {...mate('Romain', 'marin_mousse', {'k': 'home'}), 'me': true, 'chief': false},
        mate('Capitaine Nemo', 'marin_amiral', {'k': 'dive', 'd': 340}),
        mate('Lila', 'marin_perliere', {'k': 'boss', 'w': 'boss_kraken'}),
        mate('Barbe Bleue', 'marin_vieux_loup', {'k': 'menu', 'w': 'book'}),
        mate('Tom', 'marin_nageur', {'k': 'home'}),
        mate('Zoé', 'marin_vigie', {'k': 'coop', 'd': 4}),
        mate('Gaspard', 'marin_bosco'),
        mate('Mina', 'marin_conteuse'),
      ],
    },
    'invites': <Object>[], 'signs': <Object>[], 'done': <Object>[],
  });
}

class _Line implements WebSocketChannel {
  final input = StreamController<dynamic>();
  @override
  Stream<dynamic> get stream => input.stream;
  @override
  WebSocketSink get sink => _Mute();
  @override
  Future<void> get ready => Future.value();
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

class _Mute implements WebSocketSink {
  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #close ? Future<void>.value() : null;
}

CoopRoom? _room;

void _coop(BuildContext c, Player p, {required bool playing, Map<String, dynamic>? end}) {
  _crew(p);
  final line = _Line(), level = int.parse(_env('COOP', '4')), n = int.parse(_env('JOUEURS', '3'));
  p.cycleBestGold[p.world] = 2400000;
  p.coop.noteDive(p.world, 52000);
  p.coop.won.addAll([for (var i = 1; i < level; i++) i]);
  final room = CoopRoom(token: 't', me: 'Romain', host: 'Romain', next: level, won: p.coop.wonBits, open: (_, _) => line);
  final names = ['Romain', 'Lila', 'Tom', 'Zoé'].take(n).toList();
  const looks = ['marin_mousse', 'marin_perliere', 'marin_nageur', 'marin_vigie'];
  void say(Map<String, dynamic> m) => line.input.add(jsonEncode(m));
  say({
    'a': 'room', 'level': level, 'top': level, 'phase': 'lobby',
    'players': [for (final (i, name) in names.indexed) {'name': name, 'look': looks[i], 'next': i == 0 ? level : 2, 'won': i == 0 ? p.coop.wonBits : 1, 'here': true}],
  });
  _room = room;
  Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => CoopScreen(player: p, room: room)));
  if (!playing) return;
  final at = DateTime.now().millisecondsSinceEpoch - int.parse(_env('SECONDES_COOP', '9')) * 1000;
  say({'a': 'go', 'n': 1, 'level': level, 'seed': 5, 'at': at, 'names': names, 'looks': looks.take(n).toList(), 'takes': <Object>[], 'phase': 'run'});
  // Les autres hameçons, et les lignes visées.
  for (var i = 1; i < n; i++) {
    say({'a': 'p', 'n': 1, 'i': i, 'x': 60.0 + 110 * i, 'y': 260.0 + 90 * i});
  }
  for (var w = 0; level >= 4 && w < 12; w++) {
    for (final slot in [1, 4]) {
      say({'a': 'take', 'n': 1, 'id': 'v$w.$slot', 'i': 1, 't': 0});
    }
  }
  if (end != null) Timer(const Duration(milliseconds: 600), () => say(end));
}

/// Un port avancé : tout construit, des marins au travail.
void _town(Player p) {
  final long = DateTime.now().subtract(const Duration(minutes: 40));
  p.cards.addAll(sailorPlace.keys);
  for (final x in Place.values) {
    p.gold = Upgrade.maxSafeGold;
    p.town.build(x, long);
  }
  p.gold = 4800000;
  for (final t in p.town.places.values) {
    t.levels[TownUpgrade.production] = min(100, 6 + t.place.index * 18);
    t.levels[TownUpgrade.stock] = 5;
    final crew = sailorPlace.entries.where((e) => e.value == t.place).map((e) => e.key).toList();
    p.town.hire(t, 0, crew[0]);
    if (t.place.index.isEven) p.town.hire(t, 1, crew[1]);
  }
  for (final z in Zone.values) {
    p.town.addCrates(z, 25);
  }
  p.town.shards = 7;
}

Future<void> _fonts() async {
  final flutter = Platform.environment['FLUTTER_ROOT']!;
  final dir = '$flutter/bin/cache/artifacts/material_fonts';
  Future<void> family(String name, List<String> paths) async {
    final loader = FontLoader(name);
    for (final p in paths) {
      loader.addFont(File(p).readAsBytes().then(ByteData.sublistView));
    }
    await loader.load();
  }

  await family('Roboto', [for (final w in ['Regular', 'Medium', 'Bold', 'Black']) '$dir/Roboto-$w.ttf']);
  await family('serif', ['web/fonts/NotoSerif-Bold.ttf', 'web/fonts/NotoSerif-Black.ttf']);
  await family('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
}

/// Une partie avancée, pour que les menus soient remplis.
Future<Player> _player(int world, int level) async {
  final p = Player();
  final save = jsonDecode(p.exportSave()) as Map<String, dynamic>;
  var xp = 0;
  for (var l = 1; l < level; l++) {
    xp += Player.xpForLevel(l);
  }
  final now = DateTime.now();
  save.addAll({
    // Cadeau du jour déjà pris : sa fenêtre cacherait l'accueil.
    'ach': {...save['ach'] as Map<String, dynamic>, 'sd': 3, 'sl': '${now.year}-${now.month}-${now.day}'},
    'xp': xp, 'gold': 4825000, 'scales': 23500, 'pearls': 640, 'ascensions': 3, 'dives': 200, 'world': world,
    'seen': [for (final f in Feature.values) f.name],
    'seenUp': [for (final u in Upgrade.values) u.name],
    'bestiary': {
      for (final s in allSpecies.where((s) => s.world <= world)) s.id: {'c': 5, 'b': s.length * 1.0, 'r': true, 'v': <String>[], 'm': <String>[]},
    },
  });
  await p.importSave(jsonEncode(save));
  return p;
}

void main() {
  testWidgets('photo', (tester) async {
    final screen = _env('ECRAN', 'accueil');
    final world = int.parse(_env('MONDE', '1')) - 1;
    Lang.en = _env('LANGUE', 'fr') == 'en';
    SharedPreferences.setMockInitialValues({'online_invitation_google': true});
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = Size(double.parse(_env('LARGEUR', '400')) * 2, double.parse(_env('HAUTEUR', '860')) * 2);
    addTearDown(tester.view.reset);

    late Player player;
    await tester.runAsync(() async {
      await _fonts();
      player = await _player(world, int.parse(_env('NIVEAU', '40')));
      await Sprites.load(world: world);
      await Sprites.loadTown();
      await Online.instance.attach(player);
    });

    final Widget home;
    hookSkinName = _env('HAMECON', 'classique');
    trailSkinName = _env('TRAINEE', 'classique');
    if (screen == 'plongee') {
      // Les records d'équipiers (AMIS=32,33,40), et mon record (RECORD=…).
      if (Platform.environment['AMIS'] case final l?) {
        Crew.instance.debugShow(player, {
          'crew': {
            'name': 'Les Marsouins', 'points': 400,
            'members': [for (final (i, d) in l.split(',').indexed) {'name': const ['Lila', 'Tom', 'Capitaine Nemo', 'Zoé'][i % 4], 'best': int.parse(d)}],
          },
        });
      }
      if (Platform.environment['RECORD'] case final r?) player.bestDepth = double.parse(r);
      final game = DiveGame(
        stats: player.prepareDive().copyWith(startDepth: double.parse(_env('PROFONDEUR', '30'))),
        onEnd: (_) {},
        seed: int.parse(_env('GRAINE', '1')),
      );
      home = Scaffold(body: GameWidget(game: game));
      final boss = Platform.environment['BOSS'];
      if (boss != null) {
        await tester.pumpWidget(MaterialApp(theme: Sea.materialTheme(), home: home));
        await tester.pump(const Duration(milliseconds: 100));
        if (_env('TUTO', '0') == '0') {
          game.stats.cards
            ..bossTutosSeen = {'mer_aveugle', 'mer_trait', 'preh_zone', 'preh_lane', 'preh_traque', 'preh_yeux', 'preh_gueule', 'volc_pulse', 'volc_reverse', 'volc_geyser', 'volc_marteau', 'volc_cheminees', 'volc_coeur', 'astral_eclipse', 'astral_derive', 'astral_fronde', 'astral_memoire', 'astral_treuil', 'astral_fil'}
            ..bossTutorial = false
            ..harpoonTutorial = false;
        }
        game.startBossTrial(speciesById(boss));
        // Un joueur automatique tient le doigt là où il faut.
        var down = false;
        for (var i = 0; i < (double.parse(_env('SECONDES', '3')) * 30).round(); i++) {
          final f = game.debugFight;
          final at = f?.at;
          if (at == null || f!.tap || f.beat) {
            if (down) game.pointerUp(1);
            down = false;
          }
          if (at != null) {
            down ? game.pointerMove(at, 1) : game.pointerDown(at, 1);
            down = true;
          }
          await tester.pump(const Duration(milliseconds: 33));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file(_env('SORTIE', '/tmp/$screen.png'))));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        return;
      }
      // ECLAIR=prises (l'espèce ferrée), FERRAGE=prises puis geste (la maîtrise), REQUIN=1 (le requin squelette).
      final eclair = Platform.environment['ECLAIR'] ?? Platform.environment['FERRAGE'];
      final shark = Platform.environment['REQUIN'] != null;
      if (eclair != null || shark) {
        await tester.pumpWidget(MaterialApp(theme: Sea.materialTheme(), home: home));
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 33));
        }
        if (shark) {
          await tester.runAsync(Sprites.loadShark);
          game.debugShark();
        } else {
          final s = speciesById('sardine');
          game.stats.cards.catchCounts = {s.id: int.parse(eclair!)};
          game.caughtFish.add(game.debugSpawn(s, 0, 20));
          game.debugReel();
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 33));
          }
          if (Platform.environment['FERRAGE'] != null) game.pointerDown(const Offset(200, 500), 1);
        }
        for (var i = 0; i < (double.parse(_env('SECONDES', '1')) * 30).round(); i++) {
          await tester.pump(const Duration(milliseconds: 33));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file(_env('SORTIE', '/tmp/$screen.png'))));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        return;
      }
      final boost = Platform.environment['ACCEL'];
      if (boost != null) {
        // Descente accélérée : l'hameçon suit le passage (ou le doigt fait des ronds autour du trou noir).
        await tester.pumpWidget(MaterialApp(theme: Sea.materialTheme(), home: home));
        for (var i = 0; i < 75; i++) {
          await tester.pump(const Duration(milliseconds: 33));
        }
        game.pointerDown(const Offset(200, 500), 1);
        game.boosts.debugStart(boost);
        final n = (double.parse(_env('SECONDES', '3')) * 30).round();
        for (var i = 0; i < n; i++) {
          final b = game.boosts;
          final x = b.orbiting || b.inRoom
              ? Offset(200 + 60 * cos(i * 0.5), 600 + 60 * sin(i * 0.5))
              : Offset(double.tryParse(_env('DOIGT', '')) ?? b.giant?.x ?? b.path?.xAt(game.hookY + 40) ?? game.hookX, 500);
          game.pointerMove(x, 1);
          await tester.pump(const Duration(milliseconds: 33));
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file(_env('SORTIE', '/tmp/$screen.png'))));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        return;
      }
    } else {
      home = HomeScreen(player: player);
    }
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: Sea.materialTheme(), home: home));
    await tester.pump(const Duration(milliseconds: 500));

    // Les images des menus ne se décodent qu'en dehors du temps simulé des tests.
    await tester.runAsync(() async {
      final context = tester.element(find.byType(Scaffold).first);
      for (final f in ['assets/ui', 'assets/sprites/sailors'].expand((d) => Directory(d).listSync(recursive: true)).whereType<File>().where((f) => f.path.endsWith('.png') || f.path.endsWith('.webp'))) {
        await precacheImage(AssetImage(f.path.replaceAll(r'\', '/')), context);
      }
    });

    if (screen != 'plongee' && screen != 'accueil') {
      final open = _menus[screen] ?? (throw ArgumentError('ECRAN inconnu : $screen. Choix : accueil, plongee, ${_menus.keys.join(', ')}'));
      open(tester.element(find.byType(HomeScreen)), player);
    }
    // Les portraits se chargent à la demande : un peu de temps réel, pendant que l'écran s'ouvre.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 33));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    }
    // Pas de pumpAndSettle : les vagues et les poissons ne s'arrêtent jamais.
    final frames = (double.parse(_env('SECONDES', '3')) * 30).round();
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file(_env('SORTIE', '/tmp/$screen.png'))));
    await tester.pumpWidget(const SizedBox());
    _room?.dispose();
    await tester.pump(const Duration(seconds: 10));
  });
}
