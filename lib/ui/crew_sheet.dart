import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../data/abordage.dart';
import '../data/species.dart';
import '../game/feel.dart';
import '../game/flag_painter.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import 'account_sheet.dart';
import 'app_layer.dart';
import 'invite_link.dart';
import 'coop_frame.dart';
import 'portrait.dart';
import 'coop_lobby.dart';
import 'crew_deck.dart' show mateDoing;
import 'crew_list.dart';
import 'crew_missions.dart';
import 'abordage_screen.dart';
import 'flag_studio.dart';
import 'giant_tab.dart';
import 'profile_sheet.dart';
import 'road.dart' show showChestOpening;
import 'sheets.dart' show Tabs;
import 'skins_sheet.dart' show HookPicture, TrailPicture;
import 'theme.dart';
import '../game/boat_painter.dart' show BoatArt;
import 'watch_screen.dart';
import 'visit.dart' show showVisit;

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);

/// Nom d'un boss reçu du serveur ; un boss inconnu (jeu plus récent) reste « un boss ».
String bossName(String id) => id == skeletonId ? skeletonBoss.name : allSpecies.where((s) => s.id == id).firstOrNull?.name ?? tr('Un boss', 'A boss');

/// Symbole du menu ouvert chez un équipier.
const _menuIcons = {'card', 'port', 'shop', 'book', 'quest', 'rod', 'ascension', 'skins', 'globe', 'monument', 'crew', 'trophy', 'settings', 'chest'};
String menuIcon(String what) => _menuIcons.contains(what) ? what : 'menu';

/// L'écran d'équipage, en pleine page. Sans équipage : les invitations reçues, les équipages du jeu, ou en créer un.
Future<void> showCrew(BuildContext context, Player player, {int tab = 0}) {
  Feel.play(Sfx.clic);
  final crew = Crew.instance..beat();
  var t = tab;
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: Sea.cream,
      // Jamais la police de base sur cet écran.
      body: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'serif'),
        child: SafeArea(
          child: StatefulBuilder(
            builder: (_, set) => ListenableBuilder(
              listenable: Listenable.merge([crew, player, Online.instance.serverDown]),
              builder: (ctx, _) => Column(children: [
                _Title(crew: crew),
                if (Online.instance.serverDown.value)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text(serverDownText, textAlign: TextAlign.center, style: _strong),
                  ),
                // La barre d'XP et les onglets ne défilent pas.
                if (crew.joined)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _Header(crew: crew),
                      const SizedBox(height: 8),
                      Tabs(
                        labels: [tr('À bord', 'Aboard'), 'Missions', tr('Au gros', 'Giant'), tr('Niveaux', 'Levels')],
                        // Un point tant qu'une part du géant attend.
                        badges: [false, false, crew.giantDue != null],
                        selected: t,
                        onTap: (i) => set(() => t = i)),
                    ]),
                  ),
                Expanded(
                  child: ListView(
                    // Chaque onglet repart du haut.
                    key: ValueKey(t),
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                    children: crew.joined
                        ? [
                            if (player.crew.chestReady) _ChestButton(player: player),
                            for (final (i, x) in crew.invites.indexed) _InviteCard(crew: crew, invite: x, index: i),
                            ...switch (t) {
                              0 => _deck(ctx, player, crew),
                              1 => crewMissions(ctx, player, crew),
                              2 => giantTab(ctx, player, crew),
                              _ => _levels(ctx, crew),
                            },
                          ]
                        : _alone(ctx, player, crew),
                  ),
                ),
                if (crew.joined && t == 0 && crew.mates.length < crewSize) _Actions(crew: crew),
              ]),
            ),
          ),
        ),
      ),
    ),
  ));
}

/// Le haut : la flèche, le nom de l'équipage, et son fanion.
class _Title extends StatelessWidget {
  const _Title({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(children: [
        const BackArrow(onDark: false),
        const SizedBox(width: 6),
        Expanded(
          child: crew.joined ? FittedBox(fit: BoxFit.scaleDown, child: Text(crew.name!, style: gameText(25, Sea.title))) : const SizedBox.shrink(),
        ),
        const SizedBox(width: 6),
        // La même largeur que la flèche, pour que le nom reste au milieu.
        SizedBox(
          width: BackArrow.size,
          child: !crew.joined
              ? null
              : switch (crew.flag) {
                  final f? => GestureDetector(onTap: () => showFlag(context, f), child: FlagPicture(f, width: BackArrow.size)),
                  _ => const GameIcon('crew', size: BackArrow.size),
                },
        ),
      ]),
    );
  }
}

/// En bas de l'onglet « À bord » : inviter, et en dessous par un lien.
class _Actions extends StatelessWidget {
  const _Actions({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          RopeButton(label: tr('Inviter un joueur', 'Invite a player'), serif: true, height: 48, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => _invitePlayer(context, crew)),
          TextButton(
            onPressed: () => showInviteLink(context, crew),
            child: Text(tr('Inviter par un lien', 'Invite with a link'), style: gameText(15, Sea.tealShadow)),
          ),
        ]),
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
            if (!await acceptRules(context) || !context.mounted) return;
            final ok = await askText(context,
                title: tr('Ton équipage', 'Your crew'),
                text: tr('Choisis son nom. Il ne changera plus.', 'Choose its name. It can\'t be changed later.'),
                button: tr('Créer', 'Create'),
                maxLength: 20,
                send: crew.create);
            if (ok) Feel.play(Sfx.carteRare);
          },
        ),
        CrewList(crew: crew),
      ],
    ];

/// Pour le chef : choisir l'accès (Fermé, Sur candidature, Ouvert) et gérer les candidatures reçues.
class _OpenSwitch extends StatelessWidget {
  const _OpenSwitch({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) {
    final desc = switch (crew.access) {
      1 => tr('N\'importe quel joueur peut vous rejoindre.', 'Any player can join you.'),
      2 => tr('Les joueurs postulent, tu acceptes ou refuses.', 'Players apply, you accept or decline.'),
      _ => tr('On n\'entre que sur invitation.', 'Invitation only.'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: Sea.row(0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Accès à l\'équipage', 'Crew access'), style: _strong),
          Text(desc, style: _soft.copyWith(fontSize: 13)),
          const SizedBox(height: 8),
          Row(children: [
            for (final (mode, label) in [(0, tr('Fermé', 'Closed')), (2, tr('Candidature', 'Apply')), (1, tr('Ouvert', 'Open'))]) ...[
              if (mode != 0) const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: crew.access == mode
                      ? null
                      : () {
                          Feel.select();
                          tryOnline(context, () => crew.setAccess(mode));
                        },
                  child: Container(
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: crew.access == mode ? Sea.teal : Sea.cream,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: crew.access == mode ? Sea.tealShadow : Sea.border, width: 2),
                    ),
                    child: Text(label, style: TextStyle(color: crew.access == mode ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ),
              ),
            ],
          ]),
        ]),
      ),
      if (crew.requests.isNotEmpty) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          decoration: Sea.row(1, rare: true),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Candidatures (${crew.requests.length})', 'Applications (${crew.requests.length})'), style: _strong),
            const SizedBox(height: 6),
            for (final who in crew.requests)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Expanded(child: Text(who, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 15))),
                  RopeButton(
                    label: tr('Accepter', 'Accept'),
                    width: 96,
                    height: 36,
                    fontSize: 13,
                    color: Sea.teal,
                    shadow: Sea.tealShadow,
                    onTap: () => tryOnline(context, () => crew.handleRequest(who, true)),
                  ),
                  const SizedBox(width: 6),
                  RopeButton(
                    label: tr('Refuser', 'Decline'),
                    width: 84,
                    height: 36,
                    fontSize: 13,
                    color: Sea.coral,
                    shadow: Sea.coralShadow,
                    onTap: () => tryOnline(context, () => crew.handleRequest(who, false)),
                  ),
                ]),
              ),
          ]),
        ),
      ],
    ]);
  }
}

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

/// Le niveau de l'équipage et sa barre. Le bonus d'XP se lit en touchant le rond.
class _Header extends StatelessWidget {
  const _Header({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) {
    final (level, left, need) = crewLevelOf(crew.points);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => tell(context, tr('Niveau $level', 'Level $level'),
          tr('+${(crewXpPerLevel * 100 * level).round()}$pct d\'XP pour tout l\'équipage.', '+${(crewXpPerLevel * 100 * level).round()}$pct XP for the whole crew.')),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Sea.teal, shape: BoxShape.circle, border: Border.all(color: Sea.cream, width: 2), boxShadow: const [BoxShadow(color: Sea.tealShadow, spreadRadius: 2)]),
          child: Text('$level', style: gameText(18, Colors.white)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProgressLine(value: left / need, height: 13),
            const SizedBox(height: 3),
            Text('$left / $need', textAlign: TextAlign.right, style: _soft.copyWith(fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 10),
        _CrewsButton(crew: crew),
      ]),
    );
  }
}

/// Le bouton rond vers tous les équipages du jeu.
class _CrewsButton extends StatelessWidget {
  const _CrewsButton({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showCrewList(context, crew),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.teal, width: 3)),
            child: const GameIcon('crew', size: 34),
          ),
          const SizedBox(height: 4),
          Text(tr('Équipages', 'Crews'), style: gameText(11, Sea.title)),
        ]),
      );
}

class _ChestButton extends StatelessWidget {
  const _ChestButton({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: RopeButton(
          label: tr('Ouvrir le coffre de la semaine', 'Open this week\'s chest'),
          icon: 'chest',
          height: 54,
          fontSize: 17,
          onTap: () {
            final gains = player.crew.openChest();
            showChestOpening(context, tr('Coffre d\'équipage', 'Crew chest'), gains, big: true);
          },
        ),
      );
}

String _seenAge(int ms) {
  final mins = max(0, (DateTime.now().millisecondsSinceEpoch - ms) ~/ 60000);
  if (mins < 60) return tr('${max(1, mins)} min', '${max(1, mins)}m');
  final hours = mins ~/ 60;
  if (hours < 24) return tr('$hours h', '${hours}h');
  final days = hours ~/ 24;
  return tr('$days j', '${days}d');
}

/// À bord : le groupe de coop, puis les connectés en grand et les autres en petit et en gris.
List<Widget> _deck(BuildContext context, Player player, Crew crew) {
  final tries = player.crew.warTriesLeft;
  final online = [...crew.mates.where((m) => m.me), ...crew.aboard];
  final offline = [...crew.others.where((m) => !m.online)];
  Widget grid(List<Mate> list, int columns, double largest, {bool off = false}) => LayoutBuilder(
        builder: (_, box) {
          final width = box.maxWidth / columns, size = min(largest, width - 14);
          return Wrap(runSpacing: 10, children: [
            for (final m in list)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showMate(context, player, m),
                child: SizedBox(
                  width: width,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Center(child: Portrait(face: m.character, size: size, label: m.me ? tr('Toi', 'You') : m.name, chief: m.chief, online: !off, off: off)),
                    if (off && m.seen != null)
                      Text(
                        _seenAge(m.seen!),
                        style: _soft.copyWith(fontSize: 11),
                        overflow: TextOverflow.ellipsis,
                      ),
                  ]),
                ),
              ),
          ]);
        },
      );
  Widget heading(String text) => Padding(padding: const EdgeInsets.fromLTRB(8, 14, 8, 12), child: Text(text, style: gameText(16, Sea.title)));
  return [
    Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: Sea.row(0, rare: true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const GameIcon('boarding', size: 34),
          const SizedBox(width: 8),
          Flexible(child: Text(warName.text, textAlign: TextAlign.center, style: gameText(20, Sea.title))),
        ]),
        const SizedBox(height: 2),
        Text(
            tries > 0 ? tr('$tries essai${tries > 1 ? 's' : ''} à jouer aujourd\'hui', '$tries ${tries > 1 ? 'tries' : 'try'} left today') : tr('Essais du jour joués', 'Today\'s tries are done'),
            textAlign: TextAlign.center,
            style: _soft),
        const SizedBox(height: 8),
        RopeButton(label: tr('Affronter l\'autre équipage', 'Fight the other crew'), height: 48, fontSize: 17, onTap: () => showWar(context, player, crew)),
      ]),
    ),
    if (crew.weekLocked)
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: Sea.row(1),
        child: Text(
          tr('Nouvel équipage : les récompenses d\'Abordage reprendront lundi.', 'New crew: Boarding rewards resume on Monday.'),
          textAlign: TextAlign.center,
          style: _soft.copyWith(fontSize: 13, color: Sea.ink),
        ),
      ),
    if (crew.mutinyCan || crew.mutinyVotes > 0) _MutinyCard(crew: crew),
    CoopFrame(player: player),
    heading(tr('En ligne · ${online.length}', 'Online · ${online.length}')),
    grid(online, 4, 70),
    if (offline.isNotEmpty) ...[
      heading(tr('Hors ligne · ${offline.length}', 'Offline · ${offline.length}')),
      grid(offline, 5, 56, off: true),
    ],
    const SizedBox(height: 18),
    if (crew.chief) ...[_OpenSwitch(crew: crew), const SizedBox(height: 10)],
    Center(
      child: TextButton(
        onPressed: () async {
          final sure = await askSure(context, tr('Quitter l\'équipage ?', 'Leave the crew?'), tr('Tu gardes tes skins, mais tu perds le bonus d\'XP.', 'You keep your skins, but you lose the XP bonus.'), tr('Quitter', 'Leave'));
          if (sure && context.mounted) await tryOnline(context, crew.leave);
        },
        child: Text(tr('Quitter l\'équipage', 'Leave the crew'), style: gameText(14, Sea.coralShadow)),
      ),
    ),
  ];
}

/// Mutinerie : quand le chef est inactif depuis plus de 7 jours, les membres votent pour le remplacer.
class _MutinyCard extends StatelessWidget {
  const _MutinyCard({required this.crew});
  final Crew crew;

  @override
  Widget build(BuildContext context) {
    final days = crew.mutinyLastSeen == null
        ? null
        : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(crew.mutinyLastSeen!)).inDays;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: Sea.row(0, rare: true),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Mutinerie', 'Mutiny'), textAlign: TextAlign.center, style: _strong),
        const SizedBox(height: 2),
        Text(
          days == null
              ? tr('Chef inactif depuis plus de 7 jours.', 'Chief inactive for over 7 days.')
              : tr('Chef inactif depuis $days jours.', 'Chief inactive for $days days.'),
          textAlign: TextAlign.center,
          style: _soft.copyWith(fontSize: 13),
        ),
        const SizedBox(height: 6),
        ProgressLine(value: (crew.mutinyVotes / max(1, crew.mutinyNeeded)).clamp(0.0, 1.0), height: 11),
        const SizedBox(height: 3),
        Text(tr('${crew.mutinyVotes} / ${crew.mutinyNeeded} votes', '${crew.mutinyVotes} / ${crew.mutinyNeeded} votes'),
            textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 12)),
        if (crew.mutinyCan && !crew.mutinyVoted) ...[
          const SizedBox(height: 8),
          RopeButton(
            label: tr('Voter la mutinerie', 'Vote for mutiny'),
            height: 44,
            fontSize: 15,
            onTap: () => tryOnline(context, () async {
              final r = await crew.mutiny();
              if (!context.mounted) return;
              if (r['won'] == true) {
                Feel.play(Sfx.carteRare);
                await tell(context, tr('Mutinerie réussie !', 'Mutiny succeeded!'), tr('Tu es maintenant le chef de l\'équipage.', 'You are now the crew chief.'));
              }
            }),
          ),
        ] else if (crew.mutinyVoted) ...[
          const SizedBox(height: 4),
          Text(tr('Vote enregistré.', 'Vote recorded.'), textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 12.5, color: Sea.tealShadow)),
        ],
      ]),
    );
  }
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
                  RopeButton(label: tr('Dessiner le fanion', 'Design the pennant'), height: 44, fontSize: 16, onTap: () => designFlag(context, crew)),
                ],
              ]),
            ),
            Icon(crew.level >= level ? Icons.check_circle_rounded : Icons.lock_rounded, color: crew.level >= level ? Sea.rare : Sea.inkFaint, size: 26),
          ]),
        ),
    ];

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
              ],
              () {
                final there = crew.coop?.players.any((p) => p.$1 == m.name) ?? false;
                return RopeButton(
                    label: there ? tr('Rejoindre la coop', 'Join co-op') : tr('Inviter en coop', 'Invite to co-op'),
                    icon: 'crew',
                    height: 54,
                    fontSize: 18,
                    onTap: () async {
                      // La fiche se ferme : les quatre places sont juste derrière.
                      Navigator.pop(ctx);
                      CoopLobby.instance.join(player);
                      var told = true;
                      if (!there) await tryOnline(context, () async => told = await crew.sign(m, coopInviteSign));
                      if (!m.online && !told) showAppNote(noPushNote(m.name));
                    });
              }(),
              const SizedBox(height: 10),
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
