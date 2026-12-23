import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/coop.dart';
import '../data/crew.dart';
import '../game/feel.dart';
import '../lang.dart';
import '../state/coop.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'account_sheet.dart' show askSure, tryOnline;
import 'coop_lobby.dart';
import 'crew_sheet.dart' show CharacterPicture;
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
              ? [for (final m in room.mates) (m.name, m.character, m.here)]
              : [for (final (name, face) in crew.coop?.players ?? const <(String, String)>[]) (name, face, true)];
          final playing = room != null ? room.phase == CoopPhase.run || room.phase == CoopPhase.lost || room.diving != null : (crew.coop?.playing ?? false);
          final me = room?.me;
          return Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.teal, width: 3)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Coop', textAlign: TextAlign.center, style: Sea.titleStyle.copyWith(fontSize: 20)),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < coopMaxPlayers; i++)
                  Expanded(
                    child: () {
                      final seat = i < seats.length ? seats[i] : null;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: seat == null
                            ? (room != null
                                ? () => inviteToCoop(context)
                                : (playing ? null : () => lobby.join(widget.player)))
                            : (seat.$1 == me ? lobby.leave : (room != null && room.lead && seat.$3 ? () => _promote(room, seat.$1) : null)),
                        child: CoopSeat(
                          color: coopColors[i],
                          face: seat?.$2,
                          name: seat == null ? '' : (seat.$1 == me ? tr('Toi', 'You') : seat.$1),
                          chief: seat != null && i == 0,
                          away: seat != null && !seat.$3,
                          leave: seat != null && seat.$1 == me,
                          locked: seat == null && room == null && playing,
                        ),
                      );
                    }(),
                  ),
              ]),
              if (room != null) ...[
                const SizedBox(height: 8),
                if (room.mates.isEmpty)
                  const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)))
                else if (room.lead)
                  RopeButton(label: tr('Commencer', 'Start'), height: 50, fontSize: 19, onTap: () {
                    Feel.play(Sfx.clic);
                    room.validate();
                  })
                else
                  Text(tr('${room.mates.first.name} lance', '${room.mates.first.name} starts'),
                      textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 14.5)),
              ] else if (playing) ...[
                const SizedBox(height: 6),
                Text(tr('En partie', 'Playing'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 14.5)),
              ],
            ]),
          );
        },
      );
}

/// Une place du groupe : un rond, et le nom dessous. Libre : un « + ».
class CoopSeat extends StatelessWidget {
  const CoopSeat({super.key, required this.color, required this.face, required this.name, this.chief = false, this.away = false, this.leave = false, this.locked = false, this.ready = false, this.size = 56});
  final Color color;
  final String? face;
  final String name;
  final bool chief, away, leave, locked, ready;
  final double size;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: size,
          height: size,
          child: Stack(clipBehavior: Clip.none, children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                  color: face == null ? const Color(0x66BFEAF4) : const Color(0xFFBFEAF4),
                  shape: BoxShape.circle,
                  border: Border.all(color: face == null ? Sea.teal : color, width: 3.5)),
              child: face == null
                  ? Icon(locked ? Icons.lock_rounded : Icons.add_rounded, color: Sea.tealShadow, size: size * 0.5)
                  : CharacterPicture(face!, size: size - 12, asleep: away),
            ),
            // La casquette du chef.
            if (chief) Positioned(left: -5, top: -9, child: Transform.rotate(angle: -0.3, child: GameIcon('casquette', size: size * 0.6))),
            if (ready)
              Positioned(
                right: -4,
                bottom: -2,
                child: Container(
                  decoration: BoxDecoration(color: Sea.teal, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: Icon(Icons.check_rounded, color: Colors.white, size: size * 0.32),
                ),
              ),
            if (leave)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  decoration: BoxDecoration(color: Sea.coral, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: const Icon(Icons.close_rounded, color: Colors.white, size: 15),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 3),
        Text(name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 12.5)),
      ]);
}

/// Inviter dans le groupe un équipier connecté.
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
          final all = [for (final m in crew.aboard) if (!inside.any((x) => x.name == m.name)) m];
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Inviter', 'Invite'), style: Sea.titleStyle, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              if (all.isEmpty)
                Text(tr('Personne d\'autre n\'est connecté.', 'Nobody else is online.'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5)),
              for (final (i, m) in all.indexed)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
                  decoration: Sea.row(i),
                  child: Row(children: [
                    CharacterPicture(m.character, size: 48),
                    const SizedBox(width: 10),
                    Expanded(child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16))),
                    RopeButton(
                        label: asked.contains(m.name) ? tr('Invité', 'Invited') : tr('Inviter', 'Invite'),
                        width: 112,
                        height: 42,
                        fontSize: 15,
                        onTap: asked.contains(m.name)
                            ? null
                            : () async {
                                if (await tryOnline(ctx, () => crew.sign(m, coopInviteSign)) && ctx.mounted) set(() => asked.add(m.name));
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
