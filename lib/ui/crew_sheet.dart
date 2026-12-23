import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/boss_voices.dart';
import '../data/crew.dart';
import '../data/species.dart';
import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'account_sheet.dart';
import 'crew_chat.dart';
import 'invite_link.dart';
import 'coop_screen.dart';
import 'crew_deck.dart' show mateDoing;
import 'profile_sheet.dart';
import 'road.dart' show showChestOpening;
import 'sheets.dart' show FishIcon, Tabs;
import 'skins_sheet.dart' show HookPicture, TrailPicture;
import 'theme.dart';
import '../game/boat_painter.dart' show BoatArt, sailorBodies;
import 'watch_screen.dart';
import 'visit.dart' show showVisit;

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);

/// Nom d'un boss reçu du serveur ; un boss inconnu (jeu plus récent) reste « un boss ».
String bossName(String id) => id == skeletonId ? skeletonBoss.name : allSpecies.where((s) => s.id == id).firstOrNull?.name ?? tr('Un boss', 'A boss');

/// Symbole du menu ouvert chez un équipier.
const _menuIcons = {'card', 'port', 'shop', 'book', 'quest', 'rod', 'ascension', 'skins', 'globe', 'monument', 'crew', 'trophy', 'settings', 'chest'};
String menuIcon(String what) => _menuIcons.contains(what) ? what : 'menu';

/// Le marin d'un joueur (skin, ou carte de marin du port). Endormi : gris, avec un « z ».
class CharacterPicture extends StatelessWidget {
  const CharacterPicture(this.id, {super.key, this.size = 64, this.asleep = false});
  final String id;
  final double size;
  final bool asleep;

  @override
  Widget build(BuildContext context) {
    final skin = sailorBodies[id];
    final Widget face;
    if (skin == null) {
      face = Image.asset('assets/sprites/sailors/$id.webp',
          width: size, height: size, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(), fit: BoxFit.contain, alignment: Alignment.bottomCenter, filterQuality: FilterQuality.medium);
    } else {
      // Le marin de son skin, découpé dans son image (la canne dépasse, on la laisse de côté).
      final (body, full) = skin;
      face = SizedBox(
        width: size,
        height: size,
        child: FittedBox(
          alignment: Alignment.bottomCenter,
          child: SizedBox.fromSize(
            size: body.size,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: full.width,
                maxWidth: full.width,
                minHeight: full.height,
                maxHeight: full.height,
                child: Transform.translate(offset: -body.topLeft, child: Image.asset('assets/sprites/persos/$id.webp', filterQuality: FilterQuality.medium)),
              ),
            ),
          ),
        ),
      );
    }
    if (!asleep) return face;
    return Stack(clipBehavior: Clip.none, children: [
      Opacity(
        opacity: 0.55,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix([0.33, 0.33, 0.33, 0, 20, 0.33, 0.33, 0.33, 0, 30, 0.33, 0.33, 0.33, 0, 40, 0, 0, 0, 1, 0]),
          child: face,
        ),
      ),
      Positioned(right: 0, top: -2, child: Text('z z', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * 0.2))),
    ]);
  }
}

/// L'écran d'équipage. Sans équipage : les invitations reçues, ou en créer un.
Future<void> showCrew(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  final crew = Crew.instance..beat();
  var t = tab;
  return showWoodSheet<void>(
    context: context,
    isScrollControlled: true,
    wallet: false,
    builder: (_) => TallSheet(
      builder: (_, scroll) => StatefulBuilder(
        builder: (_, set) => ListenableBuilder(
          listenable: Listenable.merge([crew, player]),
          builder: (ctx, _) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
            children: crew.joined
                ? [
                    _Header(crew: crew, player: player),
                    const SizedBox(height: 12),
                    for (final (i, x) in crew.invites.indexed) _InviteCard(crew: crew, invite: x, index: i),
                    Tabs(labels: [tr('À bord', 'Aboard'), 'Missions', tr('Niveaux', 'Levels')], selected: t, onTap: (i) => set(() => t = i)),
                    const SizedBox(height: 12),
                    ...switch (t) { 0 => _deck(ctx, player, crew), 1 => _missions(player, crew), _ => _levels(ctx, crew) },
                  ]
                : _alone(ctx, player, crew),
          ),
        ),
      ),
    ),
  );
}

List<Widget> _alone(BuildContext context, Player player, Crew crew) => [
      Text(tr('Équipage', 'Crew'), style: Sea.titleStyle, textAlign: TextAlign.center),
      const SizedBox(height: 6),
      const Center(child: GameIcon('crew', size: 120)),
      const SizedBox(height: 6),
      Text(
          tr('Pêche avec tes amis : ils montent sur ton bateau quand ils sont connectés, et vos missions font monter l\'équipage. Chaque niveau donne 10$pct d\'XP en plus à tous.',
              'Fish with your friends: they climb aboard your boat when they\'re online, and your missions level up the crew. Every level gives everyone 10$pct more XP.'),
          textAlign: TextAlign.center,
          style: _soft),
      const SizedBox(height: 16),
      if (!Online.instance.signedIn) ...[
        Text(tr('Il te faut un compte pour rejoindre tes amis.', 'You need an account to join your friends.'), textAlign: TextAlign.center, style: _strong),
        const SizedBox(height: 10),
        RopeButton(label: tr('Mon compte', 'My account'), height: 54, fontSize: 18, onTap: () => showAccountSheet(context, player)),
      ] else ...[
        for (final (i, x) in crew.invites.indexed) _InviteCard(crew: crew, invite: x, index: i),
        if (crew.invites.isEmpty)
          Text(tr('Un ami a déjà un équipage ? Donne-lui ton pseudo, ${Online.instance.playerName} : son invitation arrivera ici.', 'Does a friend already have a crew? Give them your nickname, ${Online.instance.playerName}: their invitation will show up here.'),
              textAlign: TextAlign.center, style: _soft),
        const SizedBox(height: 14),
        RopeButton(
          label: tr('Créer un équipage', 'Create a crew'),
          height: 56,
          fontSize: 19,
          onTap: () async {
            final ok = await askText(context,
                title: tr('Ton équipage', 'Your crew'),
                text: tr('Choisis son nom. Il ne changera plus.', 'Choose its name. It can\'t be changed later.'),
                button: tr('Créer', 'Create'),
                maxLength: 20,
                send: crew.create);
            if (ok) Feel.play(Sfx.carteRare);
          },
        ),
      ],
    ];

/// Une invitation reçue. Avec un équipage, l'accepter veut dire le quitter.
class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.crew, required this.invite, required this.index});
  final Crew crew;
  final CrewInvite invite;
  final int index;

  Future<void> _join(BuildContext context) async {
    final swap = crew.joined;
    if (swap) {
      final sure = await askSure(
          context,
          tr('Changer d\'équipage ?', 'Switch crews?'),
          tr('Tu quittes « ${crew.name} » pour « ${invite.name} ». Si tu y es seul à bord, « ${crew.name} » disparaît avec son niveau.',
              'You leave “${crew.name}” for “${invite.name}”. If you\'re its only member, “${crew.name}” disappears along with its level.'),
          tr('Changer', 'Switch'));
      if (!sure || !context.mounted) return;
    }
    if (await tryOnline(context, () => crew.join(invite, swap: swap))) Feel.play(Sfx.carteRare);
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: Sea.row(index, rare: true),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(invite.name, style: _strong.copyWith(fontSize: 19)),
          Text(tr('${invite.by} t\'invite dans son équipage de niveau ${invite.level}', '${invite.by} invites you to their level ${invite.level} crew'), style: _soft),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: RopeButton(label: tr('Rejoindre', 'Join'), height: 48, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _join(context))),
            TextButton(onPressed: () => tryOnline(context, () => crew.decline(invite)), child: Text(tr('Refuser', 'Decline'), style: _soft)),
          ]),
        ]),
      );
}

/// Demande un pseudo, puis dit toujours ce qu'est devenue l'invitation.
Future<void> _invitePlayer(BuildContext context, Crew crew) async {
  ({String name, String? crew})? sent;
  final ok = await askText(context,
      title: tr('Inviter un joueur', 'Invite a player'),
      text: tr('Écris son pseudo. L\'invitation l\'attendra dans son bouton Équipage.', 'Type their nickname. The invitation will wait in their Crew button.'),
      button: tr('Inviter', 'Invite'),
      maxLength: 16,
      send: (v) async => sent = await crew.invite(v));
  if (!ok || !context.mounted) return;
  final (:name, crew: other) = sent!;
  await tell(
      context,
      tr('Invitation envoyée', 'Invitation sent'),
      other == null
          ? tr('$name la trouvera dans son bouton Équipage, avec le jeu à jour.', '$name will find it in their Crew button, with the game up to date.')
          : tr('Attention : $name est déjà dans l\'équipage « $other ». Pour te rejoindre, il faut ouvrir son bouton Équipage et accepter. Sur une ancienne version du jeu, il faut d\'abord quitter « $other ».',
              'Heads up: $name is already in the crew “$other”. To join you, they need to open their Crew button and accept. On an older version of the game, they have to leave “$other” first.'));
}

class _Header extends StatelessWidget {
  const _Header({required this.crew, required this.player});
  final Crew crew;
  final Player player;

  @override
  Widget build(BuildContext context) {
    final (level, left, need) = crewLevelOf(crew.points);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        if (crew.flag case final f?) ...[FlagPicture(f, width: 74), const SizedBox(width: 10)] else const Padding(padding: EdgeInsets.only(right: 10), child: GameIcon('crew', size: 62)),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(crew.name!, style: Sea.titleStyle)),
            Text(tr('Niveau $level : +${(crewXpPerLevel * 100 * level).round()}$pct d\'XP pour tous', 'Level $level: +${(crewXpPerLevel * 100 * level).round()}$pct XP for everyone'),
                style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 14.5)),
          ]),
        ),
      ]),
      const SizedBox(height: 8),
      ProgressLine(value: left / need, height: 14),
      const SizedBox(height: 3),
      Text(tr('$left / $need points pour le niveau ${level + 1}', '$left / $need points to level ${level + 1}'), textAlign: TextAlign.center, style: _soft),
      if (player.crew.chestReady) ...[
        const SizedBox(height: 8),
        RopeButton(
          label: tr('Ouvrir le coffre de la semaine', 'Open this week\'s chest'),
          icon: 'chest',
          height: 54,
          fontSize: 17,
          onTap: () {
            final gains = player.crew.openChest();
            showChestOpening(context, tr('Coffre d\'équipage', 'Crew chest'), gains, big: true);
          },
        ),
      ],
    ]);
  }
}

/// La pêche au gros : un poisson géant que tout l'équipage fatigue, chacun pendant ses plongées.
class _Giant extends StatelessWidget {
  const _Giant({required this.crew, required this.player});
  final Crew crew;
  final Player player;

  @override
  Widget build(BuildContext context) {
    final q = crew.giant, due = crew.giantDue;
    final fish = speciesById(giantOf(missionWeek(missionDay())));
    final me = crew.mates.where((m) => m.me).firstOrNull?.name;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: Sea.row(0, rare: q?.done ?? true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('La pêche au gros', 'The big catch'), textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)),
        if (q != null) ...[
          GestureDetector(
            onTap: () => Feel.cry(bossCry(fish)),
            child: Center(child: FishIcon(species: fish, size: 190)),
          ),
          Text(q.done ? tr('${fish.name} : dans le filet !', '${fish.name}: in the net!') : fish.name, textAlign: TextAlign.center, style: _strong),
          const SizedBox(height: 6),
          // Sa force : la barre se vide à mesure que l'équipage tire.
          ProgressLine(value: max(0, 1 - q.n / q.goal), color: Sea.coral, height: 14),
          const SizedBox(height: 3),
          Text(
              q.done
                  ? tr('Un nouveau géant arrive lundi.', 'A new giant shows up on Monday.')
                  : tr('Encore ${shortNumber(q.goal - q.n)} de force à lui prendre avant lundi', '${shortNumber(q.goal - q.n)} strength left to drain before Monday'),
              textAlign: TextAlign.center,
              style: _soft),
          if (q.by.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text([for (final (name, n) in q.by) '${name == me ? tr('Toi', 'You') : name}\u00A0$n'].join('  ·  '), textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 12.5)),
          ],
          if (!q.done) ...[
            const SizedBox(height: 4),
            Text(tr('Chaque plongée avec un poisson le fatigue : plus tu approches ton record, plus tu tires fort.', 'Every dive with a catch wears it out: the closer you get to your record, the harder you pull.'),
                textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 12.5)),
          ],
        ],
        if (due != null) ...[
          const SizedBox(height: 8),
          RopeButton(
            label: tr('Prendre ma part du butin', 'Take my share of the haul'),
            icon: 'chest',
            height: 54,
            fontSize: 17,
            onTap: () {
              final gains = player.crew.openGiant(due);
              if (gains.isNotEmpty) showChestOpening(context, tr('La pêche au gros', 'The big catch'), gains, big: true);
            },
          ),
        ],
      ]),
    );
  }
}

/// Le pont : les connectés pêchent, les absents dorment.
List<Widget> _deck(BuildContext context, Player player, Crew crew) {
  final all = [...crew.mates.where((m) => m.me), ...crew.aboard, ...crew.others.where((m) => !m.online)];
  return [
    Container(
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Sea.border, width: 3),
        gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8FD8EC), Color(0xFF3FA9C9)]),
      ),
      child: LayoutBuilder(
        builder: (_, box) => Wrap(alignment: WrapAlignment.center, runSpacing: 10, children: [
          for (final m in all)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showMate(context, player, m),
              child: SizedBox(
                width: box.maxWidth / 4,
                child: Column(children: [
                  CharacterPicture(m.character, size: 66, asleep: !m.online && !m.me),
                  // Une planche du pont sous chacun.
                  Container(height: 5, color: const Color(0xFF8A5A3A)),
                  const SizedBox(height: 3),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (m.chief) const Icon(Icons.star_rounded, size: 14, color: Sea.gold),
                    Flexible(
                      child: Text(m.me ? tr('Toi', 'You') : m.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13, height: 1.15)),
                    ),
                  ]),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(m.me ? '' : (m.online ? mateDoing(m) : tr('Endormi', 'Asleep')),
                          style: TextStyle(color: m.online ? const Color(0xFFFFF0B8) : const Color(0xCCFFFFFF), fontWeight: FontWeight.w800, fontSize: 12, height: 1.15)),
                    ),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    ),
    const SizedBox(height: 12),
    if (crew.giant != null || crew.giantDue != null) ...[_Giant(crew: crew, player: player), const SizedBox(height: 12)],
    RopeButton(
        label: crew.chatNew ? tr('Chat : nouveau message !', 'Chat: new message!') : tr('Discuter', 'Chat'),
        height: 54,
        fontSize: 18,
        color: crew.chatNew ? Sea.coral : Sea.teal,
        shadow: crew.chatNew ? Sea.coralShadow : Sea.tealShadow,
        onTap: () => showCrewChat(context)),
    const SizedBox(height: 8),
    RopeButton(label: tr('Mode coop', 'Co-op'), icon: 'crew', height: 58, fontSize: 20, onTap: () => showCoop(context, player)),
    const SizedBox(height: 8),
    if (crew.mates.length < crewSize)
      RopeButton(
        label: tr('Inviter un joueur', 'Invite a player'),
        height: 54,
        fontSize: 18,
        color: Sea.teal,
        shadow: Sea.tealShadow,
        onTap: () => _invitePlayer(context, crew),
      ),
    if (crew.mates.length < crewSize)
      Center(
        child: TextButton(
          onPressed: () => showInviteLink(context, crew),
          child: Text(tr('Inviter par un lien', 'Invite with a link'), style: const TextStyle(color: Sea.tealShadow, fontWeight: FontWeight.w900, fontSize: 15.5)),
        ),
      ),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: Text(tr('Me rendre invisible', 'Make me invisible'), style: _strong)),
      Switch(value: crew.hidden, activeTrackColor: Sea.teal, onChanged: crew.setHidden),
    ]),
    Center(
      child: TextButton(
        onPressed: () async {
          final sure = await askSure(context, tr('Quitter l\'équipage ?', 'Leave the crew?'), tr('Tu gardes tes skins, mais tu perds le bonus d\'XP.', 'You keep your skins, but you lose the XP bonus.'), tr('Quitter', 'Leave'));
          if (sure && context.mounted) await tryOnline(context, crew.leave);
        },
        child: Text(tr('Quitter l\'équipage', 'Leave the crew'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 14.5)),
      ),
    ),
  ];
}

List<Widget> _missions(Player player, Crew crew) {
  final all = player.crew.missions();
  Widget row(int i, (String, CrewMission, int) x, int points) {
    final (_, m, n) = x;
    final done = n >= m.goal;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
      decoration: Sea.row(i, rare: done),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.label, style: _strong),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ProgressLine(value: n / m.goal, color: done ? Sea.rare : Sea.teal, height: 11)),
              const SizedBox(width: 8),
              Text('$n / ${m.goal}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
            ]),
          ]),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 58,
          child: done
              ? const Icon(Icons.check_circle_rounded, color: Sea.rare, size: 34)
              : Text('+$points', textAlign: TextAlign.center, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 19)),
        ),
      ]),
    );
  }

  Widget title(String s) => Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 6), child: Text(s, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 16)));
  final me = crew.mates.where((m) => m.me).firstOrNull?.name;
  Widget together(int i, SharedQuest q) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
        decoration: Sea.row(i, rare: q.done),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(sharedLabel(q.kind, q.goal), style: _strong),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: ProgressLine(value: min(1, q.n / q.goal), color: q.done ? Sea.rare : Sea.teal, height: 11)),
                const SizedBox(width: 8),
                Text('${min(q.n, q.goal)} / ${q.goal}', style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
              ]),
              // La part de chacun : c'est elle qui donne envie de s'y mettre.
              if (q.by.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text([for (final (name, n) in q.by) '${name == me ? tr('Toi', 'You') : name}\u00A0$n'].join('  ·  '), style: _soft.copyWith(fontSize: 12.5)),
              ],
            ]),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 58,
            child: q.done
                ? const Icon(Icons.check_circle_rounded, color: Sea.rare, size: 34)
                : FittedBox(fit: BoxFit.scaleDown, child: Text('+${q.points}', style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 19))),
          ),
        ]),
      );
  return [
    Text(tr('Un niveau de coop réussi rapporte aussi ${dailyMissionPoints ~/ 2} points (${dailyMissionPoints ~/ 4} s\'il est déjà réussi aujourd\'hui).', 'Clearing a co-op level also earns ${dailyMissionPoints ~/ 2} points (${dailyMissionPoints ~/ 4} if already cleared today).'),
        textAlign: TextAlign.center, style: _soft),
    const SizedBox(height: 10),
    if (crew.shared.isNotEmpty) ...[
      title(tr('Tous ensemble, cette semaine', 'All together, this week')),
      // Le géant a sa carte sur le pont.
      for (final (i, q) in crew.shared.where((q) => q.kind != giantKind).indexed) together(i, q),
    ],
    title(tr('Chacun de son côté, aujourd\'hui', 'On your own, today')),
    row(0, all.first, dailyMissionPoints),
    title(tr('Chacun de son côté, cette semaine', 'On your own, this week')),
    for (final (i, x) in all.skip(1).indexed) row(i + 1, x, weeklyMissionPoints),
  ];
}

List<Widget> _levels(BuildContext context, Crew crew) => [
      for (final (i, (level, icon, label, how)) in crewGifts.indexed)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: Sea.row(i, rare: crew.level >= level),
          child: Row(children: [
            SizedBox(
              width: 46,
              child: Column(children: [
                Text('$level', style: TextStyle(color: crew.level >= level ? Sea.rareShadow : Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 24, height: 1)),
                Text(tr('niveau', 'level'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 11)),
              ]),
            ),
            const SizedBox(width: 6),
            Opacity(opacity: crew.level >= level ? 1 : 0.5, child: SizedBox(
              width: 64,
              height: 62,
              child: Center(
                child: switch (icon) {
                  'flag' => FlagPicture(crew.flag ?? defaultFlag, width: 60),
                  'trail' => const SizedBox(width: 50, height: 62, child: CustomPaint(painter: TrailPicture('equipage', 'classique'))),
                  'hook' => const SizedBox(width: 50, height: 62, child: CustomPaint(painter: HookPicture('equipage'))),
                  'chest' => const GameIcon('chest', size: 52),
                  _ => RawImage(image: Sprites.boats[icon], fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                },
              ),
            )),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label.text, style: _strong),
                Text(how.text, style: _soft.copyWith(fontSize: 13.5)),
                if (icon == 'flag' && crew.chief && crew.level >= level) ...[
                  const SizedBox(height: 8),
                  RopeButton(label: tr('Dessiner le fanion', 'Design the pennant'), height: 44, fontSize: 16, onTap: () => _designFlag(context, crew)),
                ],
              ]),
            ),
            Icon(crew.level >= level ? Icons.check_circle_rounded : Icons.lock_rounded, color: crew.level >= level ? Sea.rare : Sea.inkFaint, size: 26),
          ]),
        ),
    ];

Future<void> _designFlag(BuildContext context, Crew crew) {
  Feel.play(Sfx.clic);
  var f = [...crew.flag ?? defaultFlag];
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void pick(int part, int v) {
        Feel.light();
        set(() => f = [...f]..[part] = v);
      }

      Widget choice(int part, int v, Widget child) => GestureDetector(
            onTap: () => pick(part, v),
            child: Container(
              width: 54,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Sea.rowA,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: f[part] == v ? Sea.rare : Sea.rowABorder, width: f[part] == v ? 4 : 2),
              ),
              child: child,
            ),
          );
      Widget row(List<Widget> all) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Wrap(alignment: WrapAlignment.center, spacing: 7, runSpacing: 7, children: all));
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
        child: Column(children: [
          Text(tr('Votre fanion', 'Your pennant'), style: Sea.titleStyle),
          const SizedBox(height: 10),
          FlagPicture(f, width: 170),
          const SizedBox(height: 14),
          row([for (var i = 0; i < flagShapes; i++) choice(0, i, FlagPicture([i, f[1], f[2], f[3]], width: 38))]),
          row([for (var i = 0; i < flagSymbols.length; i++) choice(1, i, Icon(flagSymbols[i], color: Sea.ink, size: 28))]),
          // Les deux couleurs ne peuvent pas être identiques : le symbole disparaîtrait.
          for (final (part, other) in const [(2, 3), (3, 2)])
            row([
              for (final (i, c) in flagColors.indexed)
                if (i != f[other]) choice(part, i, Container(width: 30, height: 30, decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Sea.inkFaint)))),
            ]),
          RopeButton(
            label: tr('Hisser le fanion', 'Raise the pennant'),
            height: 54,
            fontSize: 18,
            onTap: () async {
              if (await tryOnline(ctx, () => crew.design(f)) && ctx.mounted) {
                Feel.play(Sfx.carteRare);
                Navigator.pop(ctx);
              }
            },
          ),
        ]),
      );
    }),
  );
}

/// Un équipier : lui faire signe, voir son profil, visiter son port.
Future<void> showMate(BuildContext context, Player player, Mate first) {
  if (first.me) return showMyProfile(context, player);
  Feel.play(Sfx.clic);
  final crew = Crew.instance;
  int? sent;
  return showWoodSheet<void>(
    context: context,
    wallet: false,
    builder: (_) => StatefulBuilder(
      builder: (_, set) => ListenableBuilder(
        listenable: crew,
        builder: (ctx, _) {
          final m = crew.mates.where((x) => x.name == first.name).firstOrNull ?? first;
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // Son marin sur son bateau, tel qu'il les porte.
              Container(
                height: 128,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: const Color(0xFF8FD8EC), borderRadius: BorderRadius.circular(20), border: Border.all(color: Sea.border, width: 3)),
                child: BoatArt(m.boat, char: m.character, rod: m.rod),
              ),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FittedBox(fit: BoxFit.scaleDown, child: Text(m.name, style: Sea.titleStyle)),
                    if (m.level > 0) Text(tr('Niveau ${m.level}', 'Level ${m.level}'), style: _soft),
                    Text(
                        !m.online
                            ? tr('Endormi', 'Asleep')
                            : switch (m.doing) {
                                MateDoing.dive => tr('En plongée, à ${m.depth} m', 'Diving, at ${m.depth} m'),
                                MateDoing.boss => tr('Affronte : ${bossName(m.what)}', 'Fighting: ${bossName(m.what)}'),
                                // Moi, c'est plus naturel que mon propre pseudo.
                                MateDoing.watch when crew.mates.any((x) => x.me && x.name == m.what) => tr('Te regarde pêcher', 'Watching you fish'),
                                _ => mateDoing(m),
                              },
                        style: _strong.copyWith(color: m.online ? Sea.tealShadow : Sea.inkSoft)),
                    Text(tr('${m.points} points pour l\'équipage', '${m.points} points for the crew'), style: _soft),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                for (final (i, s) in crewSigns.take(coopInviteSign).indexed)
                  GestureDetector(
                    onTap: sent != null
                        ? null
                        : () async {
                            set(() => sent = i);
                            Feel.light();
                            if (!await tryOnline(ctx, () => crew.sign(m, i)) && ctx.mounted) set(() => sent = null);
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: BoxDecoration(
                          color: sent == i ? Sea.teal : Sea.cream, borderRadius: BorderRadius.circular(18), border: Border.all(color: sent == null || sent == i ? Sea.teal : Sea.rowABorder, width: 2.5)),
                      child: Text(s.text, style: TextStyle(color: sent == i ? Colors.white : (sent == null ? Sea.ink : Sea.inkFaint), fontWeight: FontWeight.w900, fontSize: 15)),
                    ),
                  ),
              ]),
              const SizedBox(height: 14),
              if (m.online) ...[
                if (m.doing != MateDoing.coop) ...[
                  RopeButton(label: tr('Regarder en direct', 'Watch live'), height: 54, fontSize: 18, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => showWatch(ctx, m.name)),
                  const SizedBox(height: 10),
                ],
                m.doing == MateDoing.coop
                    ? RopeButton(label: tr('Le rejoindre en coop', 'Join them in co-op'), icon: 'crew', height: 54, fontSize: 18, onTap: () => showCoop(ctx, player, host: m.coopHost))
                    : RopeButton(label: tr('Jouer en coop ensemble', 'Play co-op together'), icon: 'crew', height: 54, fontSize: 18, onTap: () => showCoop(ctx, player, invite: m)),
                const SizedBox(height: 10),
              ],
              Row(children: [
                Expanded(child: RopeButton(label: tr('Son profil', 'Their profile'), height: 50, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => showProfile(ctx, m.name))),
                const SizedBox(width: 10),
                Expanded(child: RopeButton(label: tr('Son port', 'Their port'), height: 50, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => showVisit(ctx, m.name))),
              ]),
              if (crew.chief)
                TextButton(
                  onPressed: () async {
                    final sure = await askSure(ctx, tr('Retirer ${m.name} ?', 'Remove ${m.name}?'), tr('Il faudra l\'inviter à nouveau pour qu\'il revienne.', 'You\'ll have to invite them again to bring them back.'), tr('Retirer', 'Remove'));
                    if (sure && ctx.mounted && await tryOnline(ctx, () => crew.kick(m)) && ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(tr('Retirer de l\'équipage', 'Remove from the crew'), style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 14)),
                ),
            ]),
          );
        },
      ),
    ),
  );
}
