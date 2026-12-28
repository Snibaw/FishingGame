import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/boss_stars.dart';
import '../data/species.dart';
import '../data/team_dive.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import 'account_sheet.dart';
import 'app_layer.dart';
import 'coop_lobby.dart';
import 'portrait.dart';
import 'sheets.dart' show FishIcon;
import 'theme.dart';
import 'watch_screen.dart';

/// La plongée droit sur le boss, avec les alliés qui attendent : l'accueil sait la lancer.
Future<void> Function(Species boss, List<String> allies)? startHelpDive;

/// Boss raté : on appelle l'équipage, puis on attend ses alliés.
Future<void> callForHelp(BuildContext context, BossResult fight) async {
  final crew = Crew.instance, player = crew.player;
  if (player == null) return;
  final name = speciesById(fight.id).name;
  final ok = await tryOnline(
      context,
      () => crew.help({
            'op': 'ask',
            'boss': fight.id,
            'world': player.world,
            'apex': fight.apex,
            'name': name,
            'text': tr('Besoin d\'aide contre $name !', 'I need help against $name!'),
          }));
  if (ok && context.mounted) await showHelp(context, Online.instance.playerName ?? '');
}

/// L'écran d'attente de l'appel de [by] : le mien si c'est moi.
Future<void> showHelp(BuildContext context, String by) async {
  if (CoopLobby.instance.room != null) {
    showAppNote(tr('Quitte d\'abord la coop', 'Leave co-op first'));
    return;
  }
  Feel.play(Sfx.clic);
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _HelpScreen(by)));
}

class _HelpScreen extends StatefulWidget {
  const _HelpScreen(this.by);
  final String by;

  @override
  State<_HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<_HelpScreen> {
  final crew = Crew.instance;
  late final bool mine = widget.by == Online.instance.playerName;
  late final Timer _clock;

  HelpCall? _call;

  /// Pourquoi il n'y a plus rien à attendre, ou le serveur ne répond pas.
  String? _end, _error;
  bool _joined = false, _asking = false, _left = false;

  @override
  void initState() {
    super.initState();
    _call = crew.helps.where((h) => h.by == widget.by).firstOrNull;
    _clock = Timer.periodic(const Duration(seconds: 4), (_) => _poll());
    _poll();
  }

  Future<void> _poll() async {
    if (_asking || _left || _end != null || !mounted) return;
    _asking = true;
    try {
      final call = await crew.help({'op': mine || _joined ? 'state' : 'join', 'by': widget.by});
      if (!mounted || _left) return;
      final me = Online.instance.playerName;
      if (call?.launched case final going? when !mine) {
        if (going.contains(me)) {
          _left = true;
          await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => WatchScreen(name: widget.by, salon: true, help: true)));
          return;
        }
      }
      setState(() {
        _error = null;
        _joined = true;
        _call = call ?? _call;
        if (call == null) {
          _end = tr('L\'appel est terminé.', 'The call is over.');
        } else if (call.launched != null && !mine) {
          _end = tr('Le combat est parti sans toi.', 'The fight started without you.');
        }
      });
    } on OnlineError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      _asking = false;
    }
  }

  Future<void> _launch() async {
    final call = _call, player = crew.player;
    if (call == null || player == null || _left) return;
    // Le boss appartient à un monde et à un mode : on y revient avant de lancer.
    if (player.world != call.world) {
      showAppNote(tr('Retourne dans le monde de ce boss', 'Go back to this boss\'s world'));
      return;
    }
    if (player.apexMode != call.apex) {
      showAppNote(call.apex ? tr('Repasse en mode Apex', 'Switch back to Apex mode') : tr('Quitte le mode Apex', 'Leave Apex mode'), seconds: 4);
      return;
    }
    List<String>? going;
    final ok = await tryOnline(context, () async => going = (await crew.help({'op': 'launch'}))?.launched);
    final allies = going;
    if (!ok || allies == null || !mounted) return;
    _left = true;
    final boss = speciesById(call.boss);
    Navigator.of(context).popUntil((r) => r.isFirst);
    await startHelpDive?.call(boss, allies);
  }

  Future<void> _cancel() async {
    if (await tryOnline(context, () => crew.help({'op': 'cancel'})) && mounted) {
      _left = true;
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    // Parti de l'écran : on n'attend plus, le chef ne doit pas m'emmener.
    if (!mine && !_left && _joined && _end == null) unawaited(crew.help({'op': 'leave', 'by': widget.by}).then((_) {}, onError: (Object _) {}));
    super.dispose();
  }

  Widget _seat(String? name, {bool chief = false, bool here = true}) {
    final mate = crew.mates.where((m) => m.name == name).firstOrNull;
    return Portrait(face: name == null ? null : mate?.character ?? 'classique', label: name, size: 82, chief: chief, off: !here);
  }

  @override
  Widget build(BuildContext context) {
    final call = _call;
    final boss = call == null ? null : speciesById(call.boss);
    final allies = call?.allies ?? const [];
    final ready = allies.where((a) => a.here).length;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B4A66), Color(0xFF021522)])),
        child: SafeArea(
          child: Stack(children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 56, 14, 16),
                child: WoodPanel(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(mine ? tr('Ton appel', 'Your call') : tr('À la rescousse', 'To the rescue'), style: Sea.titleStyle),
                    if (boss != null) ...[
                      Text(boss.name.toUpperCase(), textAlign: TextAlign.center, style: const TextStyle(color: Sea.subtitle, fontWeight: FontWeight.w900, letterSpacing: 1.5, fontSize: 12)),
                      const SizedBox(height: 10),
                      SizedBox(height: 120, child: Center(child: FishIcon(species: boss, size: 240))),
                      const SizedBox(height: 16),
                      Wrap(alignment: WrapAlignment.center, spacing: 18, runSpacing: 22, children: [
                        _seat(widget.by, chief: true),
                        for (final a in allies) _seat(a.name, here: a.here),
                        for (var i = allies.length; i < maxHelpers; i++) _seat(null),
                      ]),
                    ],
                    const SizedBox(height: 22),
                    if (_error case final e?) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(e, textAlign: TextAlign.center, style: panelText)),
                    if (_end case final end?)
                      Text(end, textAlign: TextAlign.center, style: panelTitle)
                    else if (mine) ...[
                      RopeButton(
                          label: ready == 0 ? tr('En attente d\'un allié…', 'Waiting for an ally…') : tr('Lancer à ${ready + 1}', 'Start with ${ready + 1}'),
                          width: 260,
                          height: 58,
                          fontSize: ready == 0 ? 17 : 22,
                          onTap: ready == 0 ? null : _launch),
                      TextButton(onPressed: _cancel, child: Text(tr('Annuler l\'appel', 'Cancel the call'), style: panelText)),
                    ] else
                      Text(tr('On attend que ${widget.by} lance…', 'Waiting for ${widget.by} to start…'), textAlign: TextAlign.center, style: panelTitle),
                  ]),
                ),
              ),
            ),
            const Positioned(left: 4, top: 4, child: BackArrow()),
          ]),
        ),
      ),
    );
  }
}
