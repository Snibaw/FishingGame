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
import '../state/player.dart';
import '../game/sprites.dart';
import 'account_sheet.dart' show askSure;
import 'app_layer.dart';
import 'coop_frame.dart';
import 'coop_lobby.dart';
import 'coop_map.dart';
import 'cards_sheet.dart' show CardToken;
import 'crew_sheet.dart' show CharacterPicture;
import 'theme.dart';
import 'watch_screen.dart';

const _soft = TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.25);
const _strong = TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 16);
const _light = TextStyle(color: Colors.white, fontWeight: FontWeight.w900, shadows: [Shadow(color: Color(0x99052338), blurRadius: 5)]);

/// Ma plongée ordinaire, lancée depuis l'écran coop : c'est l'accueil qui sait la mener jusqu'au bilan.
Future<void> Function()? salonDive;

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

  /// Le groupe a déjà pêché ensemble : le bouton du chef dit « Rejouer ».
  bool _fished = false;

  /// Un équipier prêt attend depuis [_patience] : le chef peut partir sans les autres.
  static const _patience = Duration(seconds: 15);
  Timer? _waitTimer;
  bool _canForce = false;

  /// Les équipiers sur l'écran coop (le chef à part) qui n'ont pas touché « Prêt ».
  List<String> get _late => [for (final m in room.mates.skip(1)) if (m.here && m.on && !m.ready) m.name];
  int get _playing => room.mates.where((m) => m.here && m.on).length;
  bool get _allReady => _playing >= 2 && _late.isEmpty;

  void _watchLate() {
    // Il faut au moins un prêt avec le chef, sinon il partirait seul.
    final idle = room.phase == CoopPhase.lobby || room.phase == CoopPhase.won;
    if (room.lead && idle && _late.isNotEmpty && _playing - _late.length >= 2) {
      _waitTimer ??= Timer(_patience, () {
        if (mounted) setState(() => _canForce = true);
      });
    } else {
      _waitTimer?.cancel();
      _waitTimer = null;
      _canForce = false;
    }
  }

  /// Le chef lance : je le suis en direct. Si c'est moi, ma plongée commence.
  Future<void> _follow() async {
    final d = room.diving;
    if (d == null || d.n == _dived || _away || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _dived = d.n;
    // Parti sans moi : je peux encore la rejoindre avec le bouton.
    if (d.by != room.me && !(d.names?.contains(room.me) ?? true)) return;
    _away = true;
    _fished = true;
    try {
      if (d.by != room.me) {
        await showWatch(context, d.by, salon: true);
        if (CoopLobby.instance.quitAsked && mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context);
          return;
        }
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

  @override
  void initState() {
    super.initState();
    room
      ..addListener(_news)
      ..onWon = _won
      ..onSign = _signed;
    // Le groupe est déjà là quand l'écran s'ouvre depuis le cadre de l'équipage.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (room.phase != CoopPhase.joining) _news();
    });
  }

  @override
  void dispose() {
    room.removeListener(_news);
    _signTimer?.cancel();
    _waitTimer?.cancel();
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
      crew.salonMates = [for (final m in room.mates) if (m.here && m.on && m.name != room.me) m.name];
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
    if (room.phase == CoopPhase.run) _gains = null;
    _watchLate();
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
    return Quiet(active: playing, child: PopScope(
      canPop: !playing,
      onPopInvokedWithResult: (done, _) => done ? null : _leave(),
      child: Scaffold(
        backgroundColor: const Color(0xFF0B3F66),
        body: Stack(fit: StackFit.expand, children: [
          if (playing)
            CoopView(key: ObjectKey(room.run), room: room)
          else ...[
            const CoopBackground(),
            SafeArea(child: _lobby()),
          ],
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
    ));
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
    // Ceux dont l'écran est ouvert : ils partiront avec moi, et la récompense les compte.
    final gains = p.coop.gains(level, max(1, _playing));
    final ready = _allReady;
    final diving = room.diving;
    return Column(children: [
      const SizedBox(height: 6),
      Padding(
        // La place du bouton retour.
        padding: const EdgeInsets.fromLTRB(56, 0, 6, 0),
        child: Container(
          padding: const EdgeInsets.fromLTRB(4, 7, 4, 4),
          decoration: BoxDecoration(color: const Color(0xE6FFFDF7), borderRadius: BorderRadius.circular(18)),
          child: Row(children: [for (var i = 0; i < coopMaxPlayers; i++) Expanded(child: _seat(i))]),
        ),
      ),
      Expanded(
        child: CoopMap(
          player: p,
          top: room.top,
          chosen: level.number,
          gifts: {
            for (final l in coopLevels)
              if (room.mates.any((m) => m.won & (1 << (l.number - 1)) == 0)) l.number,
          },
          onPick: room.lead ? room.pick : null,
        ),
      ),
      // Ce que le niveau choisi me rapporte.
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(color: const Color(0xF2FFFDF7), borderRadius: BorderRadius.circular(16)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [_Gains(gains), const SizedBox(width: 16), _ChestGauge(p.coop.chestStars)]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (diving != null && diving.by != room.me)
            RopeButton(label: tr('Rejoindre la pêche', 'Join the fishing'), height: 56, fontSize: 20, onTap: () {
              _dived = 0;
              unawaited(_follow());
            })
          else if (room.lead) ...[
            RopeButton(label: _fished ? tr('Rejouer la pêche', 'Fish again') : tr('Lancer une pêche', 'Go fishing'), height: 48, fontSize: 18, color: Sea.teal, shadow: Sea.tealShadow, onTap: ready ? () => _launch() : null),
            const SizedBox(height: 7),
            RopeButton(label: tr('Lancer le niveau ${level.number}', 'Start level ${level.number}'), height: 56, fontSize: 20, onTap: ready ? room.start : null),
            if (_canForce) _without(() => _launch(force: true), () => room.start(force: true)),
          ] else ...[
            Parchment(
                child: Text(room.busy ? tr('Tu entres au prochain essai.', 'You join on the next try.') : tr('${room.mates.first.name} choisit', '${room.mates.first.name} picks'),
                    textAlign: TextAlign.center, style: _strong)),
            const SizedBox(height: 7),
            ..._mine(),
          ],
        ]),
      ),
    ]);
  }

  void _launch({bool force = false}) {
    _launching = true;
    room.launchDive(force: force);
  }

  /// Un équipier traîne : le chef part sans lui, il reste dans le groupe.
  Widget _without(VoidCallback fish, VoidCallback level) {
    final names = _late.join(', ');
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(children: [
        Expanded(child: RopeButton(label: tr('Pêche sans $names', 'Fish without $names'), height: 42, fontSize: 13.5, color: Sea.teal, shadow: Sea.tealShadow, onTap: fish)),
        const SizedBox(width: 8),
        Expanded(child: RopeButton(label: tr('Niveau sans $names', 'Level without $names'), height: 42, fontSize: 13.5, onTap: level)),
      ]),
    );
  }

  /// Pour un équipier : « Prêt », et « Quitter » bien plus discret.
  List<Widget> _mine() {
    final ok = room.mates.where((m) => m.name == room.me).firstOrNull?.ready ?? false;
    return [
      RopeButton(
          label: ok ? tr('Prêt ✓', 'Ready ✓') : tr('Prêt ?', 'Ready?'),
          height: 56,
          fontSize: 21,
          color: ok ? Sea.teal : Sea.coral,
          shadow: ok ? Sea.tealShadow : Sea.coralShadow,
          onTap: () {
            Feel.play(Sfx.clic);
            room.ready(!ok);
          }),
      Center(
        child: TextButton(
          onPressed: _leave,
          child: Text(tr('Quitter', 'Leave'), style: _soft.copyWith(fontSize: 13, color: room.phase == CoopPhase.won ? Sea.inkFaint : Colors.white70)),
        ),
      ),
    ];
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
      onTap: m == null ? () => inviteToCoop(context) : (room.lead && m.name != room.me && m.here ? () => _promote(m.name) : null),
      child: CoopSeat(
        size: 48,
        color: coopColors[i],
        face: m?.character,
        name: m == null ? '' : (m.name == room.me ? tr('Toi', 'You') : m.name),
        chief: m != null && i == 0,
        ready: m != null && i > 0 && m.here && m.on && m.ready,
        // Endormi : parti, ou pas encore arrivé sur cet écran.
        away: m != null && (!m.here || !m.on),
      ),
    );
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
                Text(who == room.me ? _myLoss(why) : coopLossText(why), textAlign: TextAlign.center, style: _strong),
                const SizedBox(height: 4),
                Text(tr('On recommence…', 'Starting over…'), style: _soft),
              ]),
            ),
            if (room.lead) ...[
              const SizedBox(height: 10),
              RopeButton(label: tr('Carte', 'Map'), width: 160, height: 46, fontSize: 17, color: Sea.teal, shadow: Sea.tealShadow, onTap: room.stop),
            ],
          ]),
        ),
      ),
    );
  }

  String _faceOf(String name) => room.mates.where((m) => m.name == name).firstOrNull?.character ?? 'classique';

  static String _myLoss(String why) => switch (why) {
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
                  GameIcon(widget.player.coop.starBits(l.number) & 1 << i != 0 ? 'coop_etoile' : 'coop_etoile_vide', size: 24),
                  const SizedBox(width: 4),
                  Flexible(child: Text(goal, style: _soft.copyWith(fontSize: 13.5))),
                ]),
              const SizedBox(height: 10),
              Wrap(alignment: WrapAlignment.center, spacing: 6, children: [
                for (final (i, n) in room.run!.names.indexed)
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    CharacterPicture(_faceOf(n), size: 64),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      if (room.mates.skip(1).any((m) => m.name == n && m.ready)) const Icon(Icons.check_circle_rounded, color: Sea.tealShadow, size: 16),
                      Flexible(child: Text(n == room.me ? tr('Toi', 'You') : n, textAlign: TextAlign.center, style: TextStyle(color: Color.lerp(coopColors[i], Sea.ink, 0.45), fontWeight: FontWeight.w900, fontSize: 13))),
                    ]),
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
              const SizedBox(height: 10),
              if (widget.player.coop.lastChest case final chest? when gains != null) ...[
                const GameIcon('chest', size: 72),
                Text(tr('Coffre d\'équipage !', 'Crew chest!'), style: _strong.copyWith(color: Sea.coralShadow)),
                const SizedBox(height: 4),
                _Gains(chest),
                if (widget.player.coop.lastChestCard case final id?) ...[
                  const SizedBox(height: 8),
                  _CardLine(cardById(id)!, tr('Doublon : ${cardById(id)!.name}', 'Duplicate: ${cardById(id)!.name}'), tr('Il sert à améliorer la carte.', 'Use it to upgrade the card.')),
                ],
              ] else
                _ChestGauge(widget.player.coop.chestStars),
              const SizedBox(height: 16),
              if (room.lead) ...[
                if (l.number < min(room.top, coopLevels.length))
                  RopeButton(
                      label: tr('Niveau suivant', 'Next level'),
                      height: 54,
                      fontSize: 19,
                      onTap: _allReady
                          ? () {
                              room
                                ..pick(l.number + 1)
                                ..start();
                            }
                          : null),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: RopeButton(
                        label: tr('Rejouer', 'Play again'),
                        height: 46,
                        fontSize: 16,
                        onTap: _allReady ? room.start : null),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: RopeButton(
                        label: tr('Carte', 'Map'),
                        height: 46,
                        fontSize: 16,
                        color: Sea.teal,
                        shadow: Sea.tealShadow,
                        onTap: room.stop),
                  ),
                ]),
                if (_canForce)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: RopeButton(label: tr('Rejouer sans ${_late.join(', ')}', 'Play again without ${_late.join(', ')}'), height: 42, fontSize: 14, onTap: () => room.start(force: true)),
                  ),
              ] else
                SizedBox(width: 240, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _mine())),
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

/// Où en est le coffre d'équipage : les étoiles qu'il me reste à réunir.
class _ChestGauge extends StatelessWidget {
  const _ChestGauge(this.stars);
  final int stars;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const GameIcon('chest', size: 28),
        const SizedBox(width: 4),
        Text('$stars/${CoopSave.chestEvery}', style: _strong),
        const SizedBox(width: 2),
        const GameIcon('coop_etoile', size: 18),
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
