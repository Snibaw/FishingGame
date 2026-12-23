import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/cards.dart';
import '../data/coop.dart';
import '../data/crew.dart';
import '../game/coop/coop_run.dart';
import '../game/coop/coop_scenery.dart';
import '../game/coop/stages.dart';
import '../game/feel.dart';
import '../game/hook_painter.dart';
import '../game/trail_painter.dart';
import '../lang.dart';
import '../state/coop.dart';
import '../state/crew.dart';
import '../state/online.dart';
import '../state/player.dart';
import '../game/sprites.dart';
import 'account_sheet.dart' show askSure, tryOnline;
import 'cards_sheet.dart' show CardToken;
import 'crew_sheet.dart' show CharacterPicture;
import 'theme.dart';
import 'watch_screen.dart';

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);
const _light = TextStyle(color: Colors.white, fontWeight: FontWeight.w900, shadows: [Shadow(color: Color(0x99052338), blurRadius: 5)]);

bool _open = false;

/// Ma plongée ordinaire, lancée depuis le salon : c'est l'accueil qui sait la mener jusqu'au bilan.
Future<void> Function()? salonDive;

/// Le mode coop : mon groupe, ou celui de [host] si je rejoins un ami.
Future<void> showCoop(BuildContext context, Player player, {String? host, Mate? invite}) async {
  final online = Online.instance, me = online.playerName, token = online.token;
  if (_open || me == null || token == null) return;
  Feel.play(Sfx.clic);
  _open = true;
  final room = CoopRoom(token: token, me: me, host: host ?? me, next: player.coop.next, won: player.coop.wonBits);
  try {
    if (invite != null) unawaited(tryOnline(context, () => Crew.instance.sign(invite, coopInviteSign)));
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CoopScreen(player: player, room: room)));
  } finally {
    _open = false;
    Crew.instance
      ..salon = null
      ..salonMates = const [];
    room.dispose();
  }
}

class CoopScreen extends StatefulWidget {
  const CoopScreen({super.key, required this.player, required this.room});
  final Player player;
  final CoopRoom room;

  @override
  State<CoopScreen> createState() => _CoopScreenState();
}

class _CoopScreenState extends State<CoopScreen> {
  CoopRoom get room => widget.room;
  Map<String, int>? _gains;
  bool _first = false;
  (String, String)? _sign;
  Timer? _signTimer;

  /// La dernière plongée du groupe suivie, et si c'est moi qui viens d'en lancer une.
  int _dived = 0;
  bool _launching = false, _away = false;

  /// Le chef lance : je le suis en direct. Si c'est moi, ma plongée commence.
  Future<void> _follow() async {
    final d = room.diving;
    if (d == null || d.n == _dived || _away || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _dived = d.n;
    _away = true;
    try {
      if (d.by != room.me) {
        await showWatch(context, d.by, salon: true);
      } else if (_launching) {
        _launching = false;
        await Sprites.focus(widget.player.world);
        await salonDive?.call();
        room.surface();
      } else {
        // Revenu après avoir fermé le jeu en pleine plongée.
        room.surface();
      }
    } finally {
      _away = false;
    }
    // Le chef a pu relancer pendant que je lisais mon bilan.
    if (mounted) unawaited(_follow());
  }

  /// Déjà invités pendant cette visite.
  final Set<String> _asked = {};

  @override
  void initState() {
    super.initState();
    room
      ..addListener(_news)
      ..onWon = _won
      ..onSign = _signed;
  }

  @override
  void dispose() {
    room.removeListener(_news);
    _signTimer?.cancel();
    Feel.scene(boss: false, deep: false);
    unawaited(Sprites.focus(widget.player.world));
    super.dispose();
  }

  /// Les niveaux à boss et leur cri.
  static const _bossCries = {
    CoopKind.espadons: 'cri_poisson_0',
    CoopKind.orques: 'cri_poisson_0',
    CoopKind.moulinet: 'cri_tentacule_1',
    CoopKind.nautile: 'cri_tentacule_1',
    CoopKind.ver: 'cri_serpent_2',
    CoopKind.devoreur: 'cri_astre_3',
  };

  CoopPhase _before = CoopPhase.joining;
  void _news() {
    if (!mounted) return;
    final crew = Crew.instance;
    if (room.phase != CoopPhase.joining && room.phase != CoopPhase.closed) {
      crew.salon = room.host;
      crew.salonMates = [for (final m in room.mates) if (m.here && m.name != room.me) m.name];
    }
    // Pendant une plongée, c'est elle qui dit ce que je fais.
    if (!_away) crew.doing(MateDoing.coop, what: '${room.here}:${room.host}', depth: room.level);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    if (room.phase != _before) {
      if (room.phase == CoopPhase.lost) {
        Feel.play(Sfx.echappe);
        Feel.heavy();
      }
      final cry = room.phase == CoopPhase.run ? _bossCries[room.run?.level.kind] : null;
      Feel.scene(boss: cry != null, deep: false);
      if (cry != null) Feel.cry(cry);
    }
    _before = room.phase;
    setState(() {});
  }

  void _won(int number, int seed) {
    if (number > coopLevels.length) return;
    final p = widget.player, l = coopLevels[number - 1];
    _first = !p.coop.won.contains(number);
    final run = room.run;
    final got = p.coop.win(l, seed, players: run?.players ?? room.here, stars: run?.judge?.call(run.wonAt ?? run.time()) ?? 0);
    if (got == null) return;
    _gains = got;
    Feel.play(Sfx.legendaire);
    Feel.heavy();
  }

  void _signed(String name, int kind) {
    if (!mounted) return;
    Feel.light();
    setState(() => _sign = (name, crewSigns[kind.clamp(0, coopInviteSign - 1)].text));
    _signTimer?.cancel();
    _signTimer = Timer(const Duration(seconds: 3), () => mounted ? setState(() => _sign = null) : null);
  }

  Future<void> _leave() async {
    final playing = room.phase == CoopPhase.run || room.phase == CoopPhase.lost;
    if (playing && !await askSure(context, tr('Quitter le groupe ?', 'Leave the group?'), tr('Les autres devront recommencer sans toi.', 'The others will have to start over without you.'), tr('Quitter', 'Leave'))) return;
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final playing = room.run != null && (room.phase == CoopPhase.run || room.phase == CoopPhase.lost);
    return PopScope(
      canPop: !playing,
      onPopInvokedWithResult: (done, _) => done ? null : _leave(),
      child: Scaffold(
        backgroundColor: const Color(0xFF0B3F66),
        body: Stack(fit: StackFit.expand, children: [
          if (playing)
            CoopView(key: ObjectKey(room.run), room: room)
          else
            Container(
              decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3FA9C9), Color(0xFF0B3F66)])),
              child: SafeArea(child: _lobby()),
            ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Semantics(
                  button: true,
                  label: tr('Retour', 'Back'),
                  child: GestureDetector(
                    onTap: _leave,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: Sea.cream, shape: BoxShape.circle, border: Border.all(color: Sea.border, width: 3)),
                      child: const Icon(Icons.arrow_back_rounded, color: Sea.title, size: 26),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (room.phase == CoopPhase.lost) _lost(),
          if (room.phase == CoopPhase.won && room.run != null) _victory(),
          if (room.problem case final why? when room.phase != CoopPhase.closed)
            SafeArea(child: Align(alignment: const Alignment(0, -0.75), child: Parchment(child: Text(why, style: _strong)))),
          if (_sign case (final who, final text)?)
            SafeArea(child: IgnorePointer(child: Align(alignment: const Alignment(0, 0.8), child: Parchment(child: Text(tr('$who : $text', '$who: $text'), style: _strong))))),
        ]),
      ),
    );
  }

  // --- Le groupe ---

  Widget _lobby() {
    if (room.phase == CoopPhase.joining || room.phase == CoopPhase.closed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: room.phase == CoopPhase.joining
              ? const CircularProgressIndicator(color: Colors.white)
              : Parchment(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(room.problem ?? '', textAlign: TextAlign.center, style: _strong),
                    const SizedBox(height: 14),
                    RopeButton(label: tr('Revenir', 'Go back'), height: 50, fontSize: 17, onTap: () => Navigator.pop(context)),
                  ]),
                ),
        ),
      );
    }
    final level = coopLevels[min(room.level, coopLevels.length) - 1], p = widget.player;
    final missing = [for (final m in room.mates) if (m.won & (1 << (level.number - 1)) == 0) m.name == room.me ? tr('toi', 'you') : m.name];
    final lowest = room.mates.map((m) => min(m.next, coopLevels.length)).fold(coopLevels.length, min);
    final gains = p.coop.gains(level, room.here);
    return Column(children: [
      const SizedBox(height: 12),
      Text(tr('À plusieurs', 'Together'), style: _light.copyWith(fontSize: 28, fontFamily: 'serif')),
      const SizedBox(height: 8),
      _modes(),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < coopMaxPlayers; i++) Expanded(child: _seat(i)),
        ]),
      ),
      const SizedBox(height: 12),
      Expanded(
        flex: room.dive ? 2 : 3,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: room.dive ? _divePanel() : WoodPanel(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            child: ListView(padding: EdgeInsets.zero, children: [
              if (room.lead && room.mates.length > 1 && lowest != room.top) ...[
                Row(children: [
                  for (final (i, (label, to)) in [(tr('Le plus haut', 'The highest'), room.top), (tr('Au niveau de chacun', 'Everyone\'s level'), lowest)].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: RopeButton(label: label, height: 42, fontSize: 14, color: Sea.teal, shadow: Sea.tealShadow, onTap: () => room.pick(to))),
                  ],
                ]),
                const SizedBox(height: 10),
              ],
              LayoutBuilder(
                builder: (_, box) => Wrap(spacing: 8, runSpacing: 8, children: [for (final l in coopLevels) SizedBox(width: (box.maxWidth - 32) / 5, child: _tile(l))]),
              ),
              const SizedBox(height: 14),
              Text(level.name, textAlign: TextAlign.center, style: Sea.titleStyle.copyWith(fontSize: 23)),
              const SizedBox(height: 2),
              Text(level.how, textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 15.5)),
              const SizedBox(height: 4),
              Text(tr('Un seul touché, et tout le monde recommence.', 'One hit, and everyone starts over.'), textAlign: TextAlign.center, style: _soft.copyWith(color: Sea.coralShadow)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                decoration: Sea.row(0, rare: !p.coop.won.contains(level.number)),
                child: Column(children: [
                  Text(p.coop.won.contains(level.number) ? tr('Ta récompense', 'Your reward') : tr('Ta première victoire', 'Your first win'), style: _soft),
                  const SizedBox(height: 5),
                  _Gains(gains),
                  if (_prize(level.number) case final prize?) ...[const SizedBox(height: 8), prize],
                  if (p.coop.won.contains(level.number)) ...[
                    const SizedBox(height: 4),
                    Text(
                        p.coop.fullWinsLeft > 0
                            ? tr('Encore ${p.coop.fullWinsLeft} en entier aujourd\'hui', '${p.coop.fullWinsLeft} more at full value today')
                            : tr('Un quart de la récompense jusqu\'à demain', 'A quarter of the reward until tomorrow'),
                        style: _soft.copyWith(fontSize: 13)),
                  ],
                ]),
              ),
              if (missing.isNotEmpty && room.mates.length > 1) ...[
                const SizedBox(height: 8),
                Text(tr('Première victoire à gagner pour ${missing.join(', ')}', 'First win still to earn for ${missing.join(', ')}'), textAlign: TextAlign.center, style: _soft),
              ],
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: room.here < 2
            ? RopeButton(label: tr('Inviter un ami', 'Invite a friend'), height: 60, fontSize: 21, onTap: _invite)
            : room.dive && room.diving != null && room.diving!.by != room.me
                ? RopeButton(label: tr('Rejoindre la plongée', 'Join the dive'), height: 60, fontSize: 21, onTap: () {
                    _dived = 0;
                    unawaited(_follow());
                  })
            : room.lead
                ? RopeButton(label: room.dive ? tr('Lancer la plongée', 'Start the dive') : tr('C\'est parti !', 'Let\'s go!'), height: 60, fontSize: 22, serif: true, onTap: room.dive ? _launch : room.start)
                : Parchment(
                    child: Text(
                        room.busy
                            ? tr('Tu entres au prochain essai.', 'You join on the next try.')
                            : room.dive
                                ? tr('${room.mates.first.name} lance la plongée.', '${room.mates.first.name} starts the dive.')
                                : tr('${room.mates.first.name} choisit le niveau et lance.', '${room.mates.first.name} picks the level and starts.'),
                        textAlign: TextAlign.center,
                        style: _strong)),
      ),
    ]);
  }

  void _launch() {
    _launching = true;
    room.launchDive();
  }

  /// Plongée (la pêche du chef, à plusieurs) ou niveaux de coop : le chef choisit pour le groupe.
  Widget _modes() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final (i, (label, dive)) in [(tr('Plongée', 'Dive'), true), (tr('Niveaux', 'Levels'), false)].indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: RopeButton(
                  label: label,
                  height: 44,
                  fontSize: 17,
                  color: room.dive == dive ? Sea.coral : Sea.teal,
                  shadow: room.dive == dive ? Sea.coralShadow : Sea.tealShadow,
                  onTap: room.lead ? () => room.mode(dive: dive) : null),
            ),
          ],
        ]),
      );

  Widget _divePanel() {
    final chief = room.mates.first.name, mine = room.lead;
    return WoodPanel(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: ListView(padding: EdgeInsets.zero, children: [
        Text(mine ? tr('Ta plongée', 'Your dive') : tr('La plongée de $chief', '$chief\'s dive'), textAlign: TextAlign.center, style: Sea.titleStyle.copyWith(fontSize: 23)),
        const SizedBox(height: 6),
        Text(
            mine
                ? tr('Ta canne, tes cartes, ton monde. Tout le monde dirige l\'hameçon et affronte les boss avec toi.', 'Your rod, your cards, your world. Everyone steers the hook and fights the bosses with you.')
                : tr('Sa canne, ses cartes, son monde. Tu diriges l\'hameçon et affrontes les boss avec l\'équipe.', 'Their rod, their cards, their world. You steer the hook and fight the bosses with the team.'),
            textAlign: TextAlign.center,
            style: _soft.copyWith(fontSize: 15.5)),
        const SizedBox(height: 10),
        Text(tr('Chacun gagne selon ses propres records, et de l\'XP d\'équipage.', 'Everyone earns by their own records, plus crew XP.'), textAlign: TextAlign.center, style: _soft),
        if (mine && room.mates.length > 1) ...[
          const SizedBox(height: 10),
          Text(tr('Touche un équipier pour le nommer chef : il lancera alors sa propre plongée.', 'Tap a crewmate to make them leader: they\'ll then start their own dive.'), textAlign: TextAlign.center, style: _soft),
        ],
      ]),
    );
  }

  Future<void> _promote(String name) async {
    if (await askSure(context, tr('Nommer $name chef ?', 'Make $name leader?'), tr('C\'est $name qui choisira et lancera.', '$name will choose and start.'), tr('Nommer', 'Make leader')) && mounted) {
      room.chief(name);
    }
  }

  Widget _seat(int i) {
    final m = i < room.mates.length ? room.mates[i] : null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: m == null ? _invite : (room.lead && m.name != room.me && m.here ? () => _promote(m.name) : null),
      child: Column(children: [
        Container(
          width: 72,
          height: 72,
          clipBehavior: Clip.antiAlias,
          padding: EdgeInsets.only(top: m == null ? 0 : 6),
          decoration: BoxDecoration(color: m == null ? const Color(0x33FFFFFF) : const Color(0xFFBFEAF4), shape: BoxShape.circle, border: Border.all(color: m == null ? const Color(0x88FFFFFF) : coopColors[i], width: 4)),
          child: m == null ? const Icon(Icons.add_rounded, color: Colors.white, size: 34) : CharacterPicture(m.character, size: 60, asleep: !m.here),
        ),
        const SizedBox(height: 4),
        Text(m == null ? tr('Inviter', 'Invite') : (m.name == room.me ? tr('Toi', 'You') : m.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: _light.copyWith(fontSize: 14)),
        if (m != null)
          Text(
              i == 0
                  ? tr('Chef', 'Leader')
                  : room.dive
                      ? tr('Prêt', 'Ready')
                      : tr('Niveau ${min(m.next, coopLevels.length)}', 'Level ${min(m.next, coopLevels.length)}'),
              style: _light.copyWith(fontSize: 12.5, color: const Color(0xFFD6F3FA))),
      ]),
    );
  }

  Widget _tile(CoopLevel l) {
    final open = l.number <= room.top, chosen = l.number == room.level;
    // Un cadeau tant que quelqu'un du groupe n'a pas encore sa première victoire.
    final gift = open && room.mates.any((m) => m.won & (1 << (l.number - 1)) == 0);
    return GestureDetector(
      onTap: open && room.lead
          ? () {
              Feel.light();
              room.pick(l.number);
            }
          : null,
      child: AspectRatio(
        aspectRatio: 1,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: chosen ? Sea.coral : (open ? Sea.rowA : const Color(0xFFE3ECEE)),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: chosen ? Sea.coralShadow : (open ? Sea.border : const Color(0xFFCBD8DB)), width: 3),
              ),
              child: open ? Text('${l.number}', style: TextStyle(color: chosen ? Colors.white : Sea.title, fontWeight: FontWeight.w900, fontSize: 24)) : const Icon(Icons.lock_rounded, color: Sea.inkFaint),
            ),
          ),
          if (gift) const Positioned(right: -5, top: -6, child: Icon(Icons.redeem_rounded, color: Sea.rare, size: 22)),
        ]),
      ),
    );
  }

  Future<void> _invite() async {
    Feel.play(Sfx.clic);
    final crew = Crew.instance;
    await showWoodSheet<void>(
      context: context,
      wallet: false,
      builder: (_) => StatefulBuilder(
        builder: (_, set) => ListenableBuilder(
          listenable: crew,
          builder: (ctx, _) {
            final all = [for (final m in crew.aboard) if (!room.mates.any((x) => x.name == m.name)) m];
            return Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Inviter un équipier', 'Invite a crewmate'), style: Sea.titleStyle, textAlign: TextAlign.center),
                const SizedBox(height: 10),
                if (all.isEmpty)
                  Text(
                      crew.others.isEmpty
                          ? tr('Tu es seul dans ton équipage. Invite d\'abord un ami dans l\'équipage.', 'You\'re alone in your crew. Invite a friend to the crew first.')
                          : tr('Personne d\'autre n\'est connecté pour l\'instant. Tes équipiers apparaîtront ici en ouvrant le jeu.', 'Nobody else is online right now. Your crewmates will show up here when they open the game.'),
                      textAlign: TextAlign.center,
                      style: _soft),
                for (final (i, m) in all.indexed)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
                    decoration: Sea.row(i),
                    child: Row(children: [
                      CharacterPicture(m.character, size: 48),
                      const SizedBox(width: 10),
                      Expanded(child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: _strong)),
                      RopeButton(
                          label: _asked.contains(m.name) ? tr('Invité', 'Invited') : tr('Inviter', 'Invite'),
                          width: 112,
                          height: 42,
                          fontSize: 15,
                          onTap: _asked.contains(m.name)
                              ? null
                              : () async {
                                  if (await tryOnline(ctx, () => crew.sign(m, coopInviteSign)) && ctx.mounted) set(() => _asked.add(m.name));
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

  /// Ce que ce niveau offre en plus : sa carte, ou un doublon pour les boss.
  Widget? _prize(int number) {
    final p = widget.player, card = allCards.where((c) => c.coop == number).firstOrNull;
    if (card != null && !p.cards.contains(card.id)) {
      return _CardLine(card, tr('Carte : ${card.name}', 'Card: ${card.name}'), '${card.describe(1)}${number == 20 ? tr(' Et un bateau.', ' Plus a boat.') : ''}');
    }
    if (CoopSave.bossLevels.contains(number) && allCards.any((c) => c.coop != null && p.cards.contains(c.id) && !p.cardFull(c.id))) {
      return Text(tr('Boss : un doublon de carte de coop', 'Boss: a co-op card duplicate'), textAlign: TextAlign.center, style: _soft.copyWith(fontSize: 13));
    }
    return null;
  }

  // --- Défaite et victoire ---

  Widget _lost() {
    final (who, why) = room.loss ?? (null, '');
    final i = who == null ? -1 : room.run!.names.indexOf(who);
    return SafeArea(
      child: _Fit(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.5, end: 1),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          builder: (_, k, child) => Transform.scale(scale: k, child: child),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.fromLTRB(26, 14, 26, 16),
              decoration: BoxDecoration(color: Sea.cream, borderRadius: BorderRadius.circular(24), border: Border.all(color: i < 0 ? Sea.coral : coopColors[i], width: 5)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (i >= 0) CharacterPicture(_faceOf(who!), size: 84),
                if (who != null) Text(who == room.me ? tr('C\'est toi !', 'It was you!') : tr('C\'est $who !', 'It was $who!'), style: Sea.titleStyle.copyWith(color: Sea.coralShadow, fontSize: 28)),
                Text(who == room.me ? _mine(why) : coopLossText(why), textAlign: TextAlign.center, style: _strong),
                const SizedBox(height: 4),
                Text(tr('On recommence…', 'Starting over…'), style: _soft),
              ]),
            ),
            if (room.lead) TextButton(onPressed: room.stop, child: Text(tr('Changer de niveau', 'Change level'), style: _light.copyWith(fontSize: 16))),
          ]),
        ),
      ),
    );
  }

  String _faceOf(String name) => room.mates.where((m) => m.name == name).firstOrNull?.character ?? 'classique';

  static String _mine(String why) => switch (why) {
        'oursin' => tr('Tu as touché un oursin', 'You touched an urchin'),
        'poisson' => tr('Tu as touché un poisson', 'You touched a fish'),
        'ligne' => tr('Tu étais sur la ligne', 'You were on the line'),
        'temps' => tr('Tu as pêché le moins : temps écoulé', 'You caught the least: time\'s up'),
        _ => coopLossText(why),
      };

  Widget _victory() {
    final l = room.run!.level, gains = _gains;
    return Container(
      color: const Color(0x88052338),
      child: SafeArea(
        child: _Fit(
          child: Container(
            margin: const EdgeInsets.all(18),
            padding: const EdgeInsets.all(18),
            decoration: WoodPanel.decoration,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Réussi !', 'You did it!'), style: Sea.titleStyle.copyWith(fontSize: 32)),
              Text(tr('Niveau ${l.number} : ${l.name}', 'Level ${l.number}: ${l.name}'), textAlign: TextAlign.center, style: _strong),
              const SizedBox(height: 8),
              for (final (i, goal) in l.starTexts.indexed)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(widget.player.coop.starBits(l.number) & 1 << i != 0 ? Icons.star_rounded : Icons.star_outline_rounded, color: Sea.rare, size: 24),
                  const SizedBox(width: 4),
                  Flexible(child: Text(goal, style: _soft.copyWith(fontSize: 13.5))),
                ]),
              const SizedBox(height: 10),
              Wrap(alignment: WrapAlignment.center, spacing: 6, children: [
                for (final (i, n) in room.run!.names.indexed)
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    CharacterPicture(_faceOf(n), size: 64),
                    Text(n == room.me ? tr('Toi', 'You') : n, style: TextStyle(color: Color.lerp(coopColors[i], Sea.ink, 0.45), fontWeight: FontWeight.w900, fontSize: 13)),
                  ]),
              ]),
              if (gains != null) ...[
                const SizedBox(height: 12),
                if (_first) Text(tr('Première victoire', 'First win'), style: _strong.copyWith(color: Sea.coralShadow)),
                const SizedBox(height: 4),
                _Gains(gains),
                if (room.run!.players > 1) Text(tr('Récompense ×${room.run!.players}', '×${room.run!.players} reward'), style: _soft),
                if (room.crewPoints > 0) ...[
                  const SizedBox(height: 6),
                  Text(tr('+${room.crewPoints} points d\'équipage', '+${room.crewPoints} crew points'), style: _strong.copyWith(color: Sea.tealShadow)),
                ],
                if (widget.player.coop.lastCard case final id?) ...[
                  const SizedBox(height: 10),
                  _CardLine(cardById(id)!, tr('Nouvelle carte : ${cardById(id)!.name}', 'New card: ${cardById(id)!.name}'), cardById(id)!.describe(1)),
                ],
                if (widget.player.coop.lastCopy case final id?) ...[
                  const SizedBox(height: 10),
                  _CardLine(cardById(id)!, tr('Doublon : ${cardById(id)!.name}', 'Duplicate: ${cardById(id)!.name}'), tr('Il sert à améliorer la carte.', 'Use it to upgrade the card.')),
                ],
                if (l.number == 20 && _first) Text(tr('Nouveau bateau dans « Skins » !', 'New boat in “Skins”!'), style: _strong),
              ],
              const SizedBox(height: 16),
              if (room.lead) ...[
                if (l.number < min(room.top, coopLevels.length))
                  RopeButton(
                      label: tr('Niveau suivant', 'Next level'),
                      height: 54,
                      fontSize: 19,
                      onTap: () {
                        _gains = null;
                        room
                          ..pick(l.number + 1)
                          ..start();
                      }),
                const SizedBox(height: 8),
                TextButton(
                    onPressed: () {
                      _gains = null;
                      room.stop();
                    },
                    child: Text(tr('Choisir un niveau', 'Choose a level'), style: _soft.copyWith(fontSize: 16))),
              ] else
                Text(tr('${room.mates.first.name} choisit la suite.', '${room.mates.first.name} picks what\'s next.'), style: _soft),
            ]),
          ),
        ),
      ),
    );
  }
}

class _CardLine extends StatelessWidget {
  const _CardLine(this.card, this.title, this.text);
  final CardDef card;
  final String title, text;

  @override
  Widget build(BuildContext context) => Row(children: [
        CardToken(card: card, size: 42),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: _strong.copyWith(fontSize: 14.5)), Text(text, style: _soft.copyWith(fontSize: 12.5))])),
      ]);
}

/// Au centre, et réduit d'un bloc s'il est plus haut que l'écran.
class _Fit extends StatelessWidget {
  const _Fit({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => Center(child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: box.maxWidth, child: child))),
      );
}

class _Gains extends StatelessWidget {
  const _Gains(this.gains);
  final Map<String, int> gains;

  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 6, children: [
        for (final MapEntry(key: icon, value: n) in gains.entries)
          if (n > 0)
            Row(mainAxisSize: MainAxisSize.min, children: [
              GameIcon(icon, size: 24),
              const SizedBox(width: 4),
              Text(shortNumber(n), style: _strong),
            ]),
      ]);
}

/// L'essai en cours : la mer commune, mon doigt, et ce que le groupe a déjà fait.
class CoopView extends StatefulWidget {
  const CoopView({super.key, required this.room});
  final CoopRoom room;

  @override
  State<CoopView> createState() => _CoopViewState();
}

class _CoopViewState extends State<CoopView> with SingleTickerProviderStateMixin {
  late final CoopRun run = widget.room.run!;
  late final List<HookTrail> trails = [for (var i = 0; i < run.players; i++) HookTrail(run.gearOf(i).$2)];
  late final CoopStage stage = coopStage(run);
  late final Ticker _ticker = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);

  /// Le haut de l'écran ne se redessine que lorsque son contenu change.
  final _hud = ValueNotifier<String>('');
  double _scale = 1;
  Size _size = Size.zero;
  Duration _at = Duration.zero;
  int _count = 4;

  @override
  void initState() {
    super.initState();
    widget.room.onTake = _taken;
    unawaited(Sprites.focus(run.level.world));
    _ticker.start();
  }

  @override
  void dispose() {
    widget.room.onTake = null;
    _ticker.dispose();
    _frame.dispose();
    _hud.dispose();
    super.dispose();
  }

  void _taken(String id, int by) {
    if (!mounted || !stage.audible(id)) return;
    if (!stage.good(id, by)) {
      Feel.play(Sfx.echappe);
      Feel.heavy();
    } else if (by == run.me) {
      Feel.play(Sfx.accroche);
      Feel.medium();
    } else {
      Feel.play(Sfx.accroche, volume: 0.35);
    }
  }

  void _tick(Duration at) {
    final dt = (at - _at).inMicroseconds / 1e6;
    _at = at;
    widget.room.glide(min(dt, 0.1));
    for (final (i, trail) in trails.indexed) {
      trail.update(min(dt, 0.1), run.hooks[i], emit: true);
    }
    final t = run.time();
    final count = t < 0 ? (-t).ceil() : 0;
    if (count != _count) {
      _count = count;
      if (count < 4) count == 0 ? Feel.play(Sfx.plouf) : Feel.light();
    }
    if (t >= 0 && widget.room.phase == CoopPhase.run) {
      stage.watch(t);
      stage.tick(t);
    }
    _frame.value++;
    // Le décompte en fait partie : sans lui, l'écran restait figé sur « 4 » jusqu'au départ.
    _hud.value = '$_count|${stage.hint(max(0, t))}|${stage.label(max(0, t))}|${stage.timeLeft(max(0, t)).ceil()}|${(stage.progress(max(0, t)) * 200).round()}|${[for (var i = 0; i < run.players; i++) stage.share(i)]}';
  }

  /// Le doigt pousse l'hameçon sans le cacher : il peut se poser n'importe où. Dans les défis à toucher, l'hameçon
  /// est là où est le doigt.
  int? _finger;
  bool get _playing => widget.room.phase == CoopPhase.run && run.time() >= 0;
  Offset _clamped(Offset p) => Offset(p.dx.clamp(12, coopW - 12), p.dy.clamp(60, coopH - 14));
  Offset _field(Offset p) => _clamped((p - Offset(_size.width - coopW * _scale, _size.height - coopH * _scale) / 2) / _scale);

  void _press(PointerDownEvent e) {
    if (!stage.direct || _finger != null || !_playing) return;
    _finger = e.pointer;
    run.hooks[run.me] = _field(e.localPosition);
    stage.down(run.time());
  }

  void _drag(PointerMoveEvent e) {
    if (widget.room.phase != CoopPhase.run) return;
    if (!stage.direct) {
      run.hooks[run.me] = _clamped(run.hook + e.delta / _scale * 1.25);
    } else if (_finger == e.pointer && _playing) {
      final from = run.hook;
      run.hooks[run.me] = _field(e.localPosition);
      stage.slide(from, run.hook, run.time());
    }
  }

  void _release(PointerEvent e) {
    if (_finger != e.pointer) return;
    _finger = null;
    if (_playing) stage.up(run.time());
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _press,
        onPointerMove: _drag,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: Stack(fit: StackFit.expand, children: [
          LayoutBuilder(builder: (_, box) {
            _scale = min(box.maxWidth / coopW, box.maxHeight / coopH);
            _size = box.biggest;
            return RepaintBoundary(child: CustomPaint(painter: _CoopPainter(this, _frame), size: Size.infinite));
          }),
          SafeArea(child: IgnorePointer(child: ValueListenableBuilder(valueListenable: _hud, builder: (_, _, _) => _top()))),
        ]),
      );

  Widget _top() {
    final t = max(0.0, run.time()), left = stage.timeLeft(t).ceil();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(60, 8, 14, 0),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(stage.label(t), maxLines: 1, overflow: TextOverflow.ellipsis, style: _light.copyWith(fontSize: 19))),
            Text('$left s', style: _light.copyWith(fontSize: 19, color: left <= 10 ? const Color(0xFFFFD23F) : Colors.white)),
          ]),
          const SizedBox(height: 3),
          ProgressLine(value: stage.progress(t), color: Sea.rare, height: 11),
          const SizedBox(height: 5),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final (i, name) in run.names.indexed)
              Flexible(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 11, height: 11, decoration: BoxDecoration(color: coopColors[i], shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5))),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                        switch (stage.share(i)) {
                          null => i == run.me ? tr('Toi', 'You') : name,
                          (final n, 0) => '${i == run.me ? tr('Toi', 'You') : name} $n',
                          (final n, final of) => '${i == run.me ? tr('Toi', 'You') : name} $n/$of',
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _light.copyWith(fontSize: 13)),
                  ),
                ]),
              ),
          ]),
          if (stage.hint(t) case final role? when _count == 0) ...[
            const SizedBox(height: 4),
            Text(role, textAlign: TextAlign.center, style: _light.copyWith(fontSize: 16, color: const Color(0xFFFFE9A8))),
          ],
        ]),
      ),
      // Réduit d'un bloc si la consigne est longue pour l'écran.
      if (_count > 0)
        Expanded(
          child: _Fit(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$_count', style: _light.copyWith(fontSize: 96, fontFamily: 'serif')),
              if (widget.room.attempts <= 1)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 34), child: Text(run.level.how, textAlign: TextAlign.center, style: _light.copyWith(fontSize: 19)))
              else
                Text(tr('Essai ${widget.room.attempts}', 'Try ${widget.room.attempts}'), style: _light.copyWith(fontSize: 19)),
            ]),
          ),
        ),
    ]);
  }
}

class _CoopPainter extends CustomPainter {
  _CoopPainter(this.v, Listenable frame) : super(repaint: frame);
  final _CoopViewState v;

  static const _water = [
    [Color(0xFF2FA7CC), Color(0xFF12688F), Color(0xFF0A3558)],
    [Color(0xFF3AA08C), Color(0xFF17605F), Color(0xFF0A3340)],
    [Color(0xFF8A3B2A), Color(0xFF4B1E22), Color(0xFF220E16)],
    [Color(0xFF3B2C78), Color(0xFF1C1746), Color(0xFF0A0A22)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final run = v.run, t = run.time(), k = v._scale;
    canvas.drawRect(Offset.zero & size, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: _water[run.level.world]).createShader(Offset.zero & size));
    canvas.save();
    canvas.translate((size.width - coopW * k) / 2, (size.height - coopH * k) / 2);
    canvas.scale(k);
    // Rayons de lumière.
    for (var i = 0; i < 4; i++) {
      final x = 40.0 + i * 105 + sin(t * 0.25 + i) * 18;
      canvas.drawPath(
          Path()
            ..moveTo(x, -200)
            ..lineTo(x + 34, -200)
            ..lineTo(x + 120, coopH + 200)
            ..lineTo(x + 40, coopH + 200)
            ..close(),
          Paint()..color = const Color(0x12FFFFFF));
    }
    final side = (size.width / k - coopW) / 2, above = (size.height / k - coopH) / 2;
    drawCoopAquarium(canvas, Rect.fromLTRB(-side, -above, coopW + side, coopH + above), run.level.number, run.level.world, t);
    final shown = max(t, 0.0);
    v.stage.draw(canvas, shown);
    for (final trail in v.trails) {
      trail.paint(canvas);
    }
    for (var i = 0; i < run.players; i++) {
      if (i != run.me) _hook(canvas, i);
    }
    _hook(canvas, run.me);
    v.stage.drawOver(canvas, shown);
    canvas.restore();
  }

  static final Map<(String, int), TextPainter> _names = {};

  void _hook(Canvas canvas, int i) {
    final run = v.run, p = run.hooks[i], mine = i == run.me, color = coopColors[i];
    canvas.drawLine(Offset(p.dx + hookEye.dx, -300), p + hookEye, Paint()..color = color.withValues(alpha: mine ? 0.9 : 0.5)..strokeWidth = mine ? 2 : 1.4);
    canvas.drawCircle(
        p + const Offset(-1, -8),
        25,
        Paint()
          ..color = color.withValues(alpha: mine ? 0.34 : 0.2));
    if (mine) {
      canvas.drawCircle(
          p + const Offset(-1, -8),
          25,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = color);
    }
    drawHook(canvas, p, alpha: mine ? 1 : 0.8, skin: run.gearOf(i).$1);
    if (mine) return;
    final name = _names[(run.names[i], i)] ??= TextPainter(
      text: TextSpan(text: run.names[i], style: _light.copyWith(fontSize: 12, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    name.paint(canvas, p + Offset(-name.width / 2, 20));
  }

  @override
  bool shouldRepaint(_CoopPainter old) => old.v != v;
}
