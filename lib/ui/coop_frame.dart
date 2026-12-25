import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/coop.dart';
import '../data/crew.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/coop.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'account_sheet.dart' show askSure, tryOnline;
import 'app_layer.dart';
import 'coop_lobby.dart';
import 'portrait.dart';
import 'theme.dart';

/// Le cadre « Coop » de l'équipage : quatre places. Toucher une place libre inscrit dans le groupe, sans changer de menu.
class CoopFrame extends StatefulWidget {
  const CoopFrame({super.key, required this.player});
  final Player player;

  @override
  State<CoopFrame> createState() => _CoopFrameState();
}

class _CoopFrameState extends State<CoopFrame> {
  final lobby = CoopLobby.instance, crew = Crew.instance;
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    // Les places des autres se remplissent sous les yeux.
    _clock = Timer.periodic(const Duration(seconds: 3), (_) {
      if (lobby.room == null) crew.beat();
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  Future<void> _promote(CoopRoom room, String name) async {
    if (await askSure(context, tr('Nommer $name chef ?', 'Make $name leader?'), tr('C\'est $name qui choisira et lancera.', '$name will choose and start.'), tr('Nommer', 'Make leader'))) {
      room.chief(name);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([lobby, crew]),
        builder: (context, _) {
          final room = lobby.room;
          final seats = room != null
              ? [for (final m in room.mates) (m.name, m.character, m.here, m.asleep)]
              : [for (final (name, face, asleep) in crew.coop?.players ?? const <(String, String, bool)>[]) (name, face, true, asleep)];
          final playing = room != null ? room.phase == CoopPhase.run || room.phase == CoopPhase.lost || room.diving != null : (crew.coop?.playing ?? false);
          final me = room?.me;
          return Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            decoration: BoxDecoration(color: Sea.rowA, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.teal, width: 3)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Coop', textAlign: TextAlign.center, style: gameText(19, Sea.title)),
              const SizedBox(height: 8),
              LayoutBuilder(builder: (context, box) {
                final size = min(70.0, box.maxWidth / coopMaxPlayers - 14);
                return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < coopMaxPlayers; i++)
                    () {
                      final seat = i < seats.length ? seats[i] : null;
                      final locked = seat == null && room == null && playing;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: seat == null
                            ? (room != null
                                ? () => inviteToCoop(context)
                                : (playing ? null : () => lobby.join(widget.player)))
                            : (seat.$1 == me ? lobby.leave : (room != null && room.lead && seat.$3 && !seat.$4 ? () => _promote(room, seat.$1) : null)),
                        child: Portrait(
                          size: size,
                          face: seat?.$2,
                          label: seat == null
                              ? (locked ? null : (room == null ? tr('Rejoindre', 'Join') : tr('Inviter', 'Invite')))
                              : (seat.$1 == me ? tr('Toi', 'You') : seat.$1),
                          chief: seat != null && i == 0,
                          off: seat != null && !seat.$3,
                          asleep: seat != null && seat.$4,
                          leave: seat != null && seat.$1 == me,
                          locked: locked,
                        ),
                      );
                    }(),
                ]);
              }),
              if (room != null) ...[
                const SizedBox(height: 8),
                if (room.mates.isEmpty)
                  const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)))
                else if (lobby.minimized)
                  RopeButton(label: tr('Revenir à la coop', 'Back to co-op'), serif: true, height: 50, fontSize: 18, onTap: () {
                    Feel.play(Sfx.clic);
                    lobby.comeBack();
                  })
                else if (room.lead)
                  RopeButton(label: tr('Commencer', 'Start'), serif: true, height: 50, fontSize: 19, onTap: () {
                    Feel.play(Sfx.clic);
                    room.validate();
                  })
                else
                  Text(tr('${room.mates.first.name} lance', '${room.mates.first.name} starts'),
                      textAlign: TextAlign.center, style: gameText(14.5, Sea.inkSoft)),
              ] else if (playing) ...[
                const SizedBox(height: 6),
                Text(tr('En partie', 'Playing'), textAlign: TextAlign.center, style: gameText(14.5, Sea.coralShadow)),
              ],
            ]),
          );
        },
      );
}

/// Inviter dans le groupe un équipier, même déconnecté : son téléphone le prévient.
Future<void> inviteToCoop(BuildContext context) async {
  Feel.play(Sfx.clic);
  final crew = Crew.instance, asked = <String>{};
  await showWoodSheet<void>(
    context: context,
    wallet: false,
    builder: (_) => StatefulBuilder(
      builder: (_, set) => ListenableBuilder(
        listenable: Listenable.merge([crew, CoopLobby.instance]),
        builder: (ctx, _) {
          final inside = CoopLobby.instance.room?.mates ?? const <CoopMate>[];
          // Les connectés d'abord.
          final all = [for (final m in crew.others) if (!inside.any((x) => x.name == m.name)) m]..sort((a, b) => (b.online ? 1 : 0) - (a.online ? 1 : 0));
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Inviter', 'Invite'), style: Sea.titleStyle, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              if (all.isEmpty)
                Text(tr('Personne d\'autre à inviter.', 'Nobody else to invite.'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5)),
              for (final (i, m) in all.indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
                  decoration: Sea.row(i),
                  child: Row(children: [
                    Portrait(face: m.character, size: 46),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16)),
                        if (!m.online) Text(tr('Hors ligne', 'Offline'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
                      ]),
                    ),
                    RopeButton(
                        label: asked.contains(m.name) ? tr('Invité', 'Invited') : tr('Inviter', 'Invite'),
                        width: 112,
                        height: 42,
                        fontSize: 15,
                        onTap: asked.contains(m.name)
                            ? null
                            : () async {
                                var told = true;
                                if (!await tryOnline(ctx, () async => told = await crew.sign(m, coopInviteSign)) || !ctx.mounted) return;
                                set(() => asked.add(m.name));
                                if (!m.online && !told) showAppNote(noPushNote(m.name));
                              }),
                  ]),
                ),
            ]),
          );
        },
      ),
    ),
  );
}

/// L'invité hors ligne ne sera pas prévenu.
String noPushNote(String name) => tr('$name ne recevra pas de notification', '$name won\'t get a notification');
