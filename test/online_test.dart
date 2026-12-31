import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:fishing_evolved/data/species.dart';
import 'package:fishing_evolved/state/online.dart';
import 'package:fishing_evolved/state/player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Le minimum du serveur (server/src/index.js) : un compte, une partie numérotée.
class FakeServer {
  Map<String, dynamic>? save;
  bool offline = false, loseNextAnswer = false;
  int puts = 0;
  List<Map<String, dynamic>> gifts = [];

  /// Compte Google déjà connu du serveur.
  bool googleKnown = false;
  Map<String, dynamic>? googleAsk;

  http.Client get client => MockClient((r) async {
        if (offline) throw const SocketException('coupé');
        http.Response ok(Object j, [int status = 200]) =>
            http.Response(jsonEncode(j), status, headers: {'content-type': 'application/json; charset=utf-8'});
        switch ('${r.method} ${r.url.path}') {
          case 'POST /api/register' || 'POST /api/login':
            return ok({'id': 'x', 'name': 'Marin', 'code': 'ABCD-EFGH-JKMN-PQRS', 'token': 'jeton'});
          case 'POST /api/google':
            final b = googleAsk = jsonDecode(r.body) as Map<String, dynamic>;
            if (r.headers['authorization'] == null && !googleKnown && b['name'] == null) return ok({'unknown': true});
            googleKnown = true;
            return ok({'id': 'x', 'name': 'Marin', 'token': 'jeton', 'google': true, if (b['name'] != null) 'code': 'ABCD-EFGH-JKMN-PQRS'});
          case 'GET /api/save':
            final s = save;
            if (s == null || '${s['rev']}' == r.url.queryParameters['since']) return ok({'rev': s?['rev'] ?? 0});
            return ok(s);
          case 'PUT /api/save':
            final b = jsonDecode(r.body) as Map<String, dynamic>;
            if (b['base'] != (save?['rev'] ?? 0)) return ok({'error': 'changé'}, 409);
            puts++;
            save = {...b, 'rev': (b['base'] as int) + 1, 'at': 1, 'device': 'Essai'};
            if (loseNextAnswer) {
              loseNextAnswer = false;
              throw const SocketException('coupé');
            }
            return ok({'rev': save!['rev']});
          case 'POST /api/gifts/claim':
            return ok({'gifts': gifts});
          case 'POST /api/gifts/seen':
            gifts = [];
            return ok({'ok': true});
          case 'GET /api/boards':
            return ok({'boards': <String, dynamic>{}});
        }
        return ok({'error': 'inconnu'}, 404);
      });

  /// Un autre appareil a joué.
  void elsewhere(int gold) {
    final p = Player()
      ..gold0 = gold.toDouble()
      ..dives = 50;
    save = {...?save, 'rev': (save?['rev'] as int? ?? 0) + 1, 'fmt': Player.saveFormat, 'push': 'autre', 'data': p.exportSave(), 'level': 1, 'gold': gold, 'ascensions': 0, 'at': 1, 'device': 'Autre'};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late Player player;
  late Online online;

  Future<void> open() async {
    player = Player();
    await player.load();
    online = Online(client: server.client, server: Uri.parse('https://essai.test/'));
    await online.attach(player);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    await open();
  });

  void play(int gold) {
    player
      ..gold0 = gold.toDouble()
      ..dives += 1
      ..registerDive();
  }

  test('cadeau : crédité une seule fois, redemandé tant qu\'il n\'a pas été affiché', () async {
    await open();
    await online.register('Marin');
    server.gifts = [{'id': 7, 'gold': 0, 'scales': 0, 'pearls': 5, 'nacre': 0, 'message': 'Coucou'}];
    final before = player.pearls;
    expect((await online.claimGifts()).single.id, 7);
    // Appli fermée avant l'affichage : il revient, sans payer deux fois.
    await open();
    expect((await online.claimGifts()).single.message, 'Coucou');
    expect(player.pearls, before + 5);
    await online.giftSeen(online.waitingGifts.single);
    expect(server.gifts, isEmpty);
    expect(await online.claimGifts(), isEmpty);
    expect(player.pearls, before + 5);
  });

  test('nouveau compte : la partie de l\'appareil part telle quelle', () async {
    play(777);
    await online.register('Marin');
    expect(jsonDecode(server.save!['data'] as String)['gold'], 777);
    expect(player.gold0, 777);
    await online.sync();
    expect(server.puts, 1, reason: 'rien n\'a changé, rien ne repart');
  });

  test('appareil neuf : la partie du compte arrive sans question', () async {
    server.elsewhere(5000);
    await online.login('abcd efgh jkmn pqrs');
    expect(online.code, 'ABCD-EFGH-JKMN-PQRS');
    expect(player.gold0, 5000);
    expect(online.conflict, isNull);
    // Partie jouée ailleurs pendant que cet appareil n'avait rien de nouveau.
    server.elsewhere(6000);
    await online.sync();
    expect(player.gold0, 6000);
    expect(server.puts, 0);
  });

  test('Google : pseudo demandé une seule fois, puis partie retrouvée sans code', () async {
    play(700);
    final url = await online.googleStart();
    final answer = {'state': url.queryParameters['state']!, 'id_token': 'x.y.z'};
    expect(await online.googleFinish(answer), isFalse);
    expect(online.signedIn, isFalse);
    expect(await online.googleFinish(answer, name: 'Marin'), isTrue);
    expect('${sha256.convert(utf8.encode(server.googleAsk!['secret'] as String))}', url.queryParameters['nonce']);
    expect((online.google, online.code != null), (true, true));
    expect(jsonDecode(server.save!['data'] as String)['gold'], 700);

    // Nouveau téléphone.
    SharedPreferences.setMockInitialValues({});
    await open();
    final again = await online.googleStart();
    expect(await online.googleFinish({'state': again.queryParameters['state']!, 'id_token': 'x.y.z'}), isTrue);
    expect((player.gold0, online.google, online.code), (700, true, null));
  });

  test('Google : une réponse non demandée, rejouée ou annulée est refusée', () async {
    final refused = throwsA(isA<OnlineError>());
    await expectLater(online.googleFinish({'state': 'web-pirate', 'id_token': 'x'}), refused);
    await expectLater(online.googleFinish({'id_token': 'x'}), refused);
    final state = (await online.googleStart()).queryParameters['state']!;
    await expectLater(online.googleFinish({'state': state, 'error': 'access_denied'}), refused);
    await online.googleFinish({'state': state, 'id_token': 'x'}, name: 'Marin');
    await expectLater(online.googleFinish({'state': state, 'id_token': 'x'}), refused);
  });

  test('joué des deux côtés : rien n\'est écrasé sans réponse, et l\'autre partie est gardée', () async {
    play(100);
    await online.register('Marin');
    for (final takeOnline in [true, false]) {
      server.elsewhere(9000);
      play(200);
      await online.sync();
      expect(online.conflict, isNotNull);
      expect(player.gold0, 200);
      await online.sync();
      expect(jsonDecode(server.save!['data'] as String)['gold'], 9000);
      await online.resolve(takeOnline: takeOnline);
      expect(online.conflict, isNull);
      expect(player.gold0, takeOnline ? 9000 : 200);
      expect(jsonDecode(server.save!['data'] as String)['gold'], takeOnline ? 9000 : 200);
      final aside = (await SharedPreferences.getInstance()).getString(Player.refusedKey)!;
      expect(jsonDecode(aside)['gold'], takeOnline ? 200 : 9000);
    }
  });

  test('réponse perdue : l\'appareil reconnaît son propre envoi', () async {
    play(100);
    await online.register('Marin');
    play(300);
    server.loseNextAnswer = true;
    await online.sync();
    expect(online.lastError, isNotNull);
    play(400);
    await online.sync();
    expect(online.conflict, isNull);
    expect(jsonDecode(server.save!['data'] as String)['gold'], 400);
  });

  test('hors ligne puis appli fermée : la partie part à la réouverture', () async {
    play(100);
    await online.register('Marin');
    server.offline = true;
    play(300);
    await online.sync();
    await player.flushSave();
    server.offline = false;
    await open();
    expect(online.signedIn, isTrue);
    await online.sync();
    expect(jsonDecode(server.save!['data'] as String)['gold'], 300);
  });

  test('partie d\'une version du jeu plus récente : ni lue, ni remplacée', () async {
    play(100);
    await online.register('Marin');
    server.elsewhere(9000);
    server.save!['fmt'] = Player.saveFormat + 1;
    play(200);
    await online.sync();
    expect(online.tooOld, isTrue);
    expect(player.gold0, 200);
    expect(jsonDecode(server.save!['data'] as String)['gold'], 9000);
  });

  /// Une partie avec un peu de tout.
  Player rich() {
    final p = Player()
      ..xp = 5000000
      ..gold0 = 9e18
      ..scales = 100000
      ..pearls = 5000
      ..ascensions = 3
      ..dives = 40;
    for (final s in allSpecies.take(30)) {
      p.bestiary[s.id] = BestiaryEntry(count: 3, bestSize: 12, claimed: true);
    }
    p.checkDailyLogin();
    p.todayChallenges();
    p.recordDiveResults(catches: const [], maxDepth: 250, chests: 2, dodges: 3, bestCombo: 9);
    return p;
  }

  test('partie écrite par un navigateur : relue à l\'identique sur Android', () async {
    // Un navigateur écrit 12.0 sous la forme 12.
    Object? asBrowser(Object? v) => switch (v) {
          double() when v == v.roundToDouble() && v.abs() < 1e15 => v.toInt(),
          Map() => {for (final e in v.entries) e.key: asBrowser(e.value)},
          List() => [for (final e in v) asBrowser(e)],
          _ => v,
        };
    // Relue une première fois : le chargement complète déjà quelques records.
    await player.importSave(rich().exportSave());
    final original = player.exportSave();
    final browser = jsonEncode(asBrowser(jsonDecode(original)));
    expect(await player.importSave(browser), isTrue);
    Map<String, dynamic> clean(String s) => (jsonDecode(s) as Map<String, dynamic>)..remove('seenAt');
    expect(clean(player.exportSave()), clean(original));
  });

  test('code de sauvegarde : lisible par les anciennes versions, et inversement', () async {
    final p = rich();
    final code = p.exportCode();
    expect(jsonDecode(utf8.decode(gzip.decode(base64Url.decode(code.substring(4)))))['xp'], p.xp);
    final old = 'FE1:${base64Url.encode(gzip.encode(utf8.encode(p.exportSave())))}';
    expect(await player.importCode(old), isTrue);
    expect(player.xp, p.xp);
  });

  test('format de la partie : toute nouvelle information augmente Player.saveFormat', () {
    final keys = (jsonDecode(Player().exportSave()) as Map<String, dynamic>).keys.toList()..sort();
    expect((Player.saveFormat, keys.length, keys.join(' ')), (44, _keys.split(' ').length, _keys),
        reason: 'La partie a changé : augmente Player.saveFormat, puis recopie la nouvelle liste ici.');
  });
}

const _keys = 'abyssBubbles ach activeDeck apexBeaten apexBossOk apexWorlds aqDecor aqDecorUntil aqDecorUses aqFed aqFeedUses aqFish aqLv aqMut aqVar ascBestLv ascBoss ascLastStars ascPick ascensions aside asideDup bait bait2 bait2Dives baitDives bathy bathyBossDone bestDepth bestDepth2 bestDepth3 bestDepth4 bestiary beta bonusPicks bossStars bossTuto bossTutos bosses brakeTuto bubbleCounts bubblePity cNodes cStars cTree cardLv cardPicks cards cardsOff cent chatRead comboV2 coop copies crew curses cyBestG cyBestS cyGold cyMaxS cycleBestDepth dailyCardDay deckNames decks deferDraws defis dives doublonDay econV2 edgeTuto equipped equippedKept exBuys exDay exHist exMaxGold exMaxNacre exMaxPearls exMaxScales exSold fleet forgeShards forgeTokens gauntlet gauntletApex gauntletV2 goalSeen gold gold2 gold3 gold4 gold5 hist hook hullHint invertTuto kept lastDiveHour lcBoss lcDepth lcGold leviathan mascot mascotLv mascots monLv monuments nacre oath oathAll oathBest oathCycles oathNext oathOld oathRanks oathWins openSkins packMins packs packsBy pearls pearlsV2 perso pitDepth pitStage pity playSec power power2 predTuto rareCatches reach rec relics road rod rodOc salvoTuto scales seen seenAt seenBathy seenDots seenUp sk skin starTuto startDepth town trApex trBoss trail upgrades upgrades2 upgrades3 upgrades4 upgrades5 voie voieNext wander wanted wantedByWorld week world xp';
