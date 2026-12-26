import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/crew.dart';
import '../game/boat_painter.dart';
import '../game/feel.dart';
import '../game/sprites.dart';
import '../lang.dart';
import '../state/crew.dart';
import '../state/player.dart';
import 'account_sheet.dart' show askSure;
import 'app_layer.dart';
import 'coop_lobby.dart';
import 'crew_sheet.dart';
import 'theme.dart';

/// Ce que fait un équipier, en quelques mots.
String mateDoing(Mate m) => switch (m.doing) {
      MateDoing.home => tr('Sur le bateau', 'On the boat'),
      MateDoing.menu => switch (m.what) {
          'report' => tr('Lit son bilan', 'Reading results'),
          'card' => tr('Choisit ses cartes', 'Picking cards'),
          'shop' => tr('Améliore son bateau', 'Upgrading the boat'),
          _ => tr('Dans un menu', 'In a menu'),
        },
      MateDoing.dive => '${m.depth} m',
      MateDoing.boss => bossName(m.what),
      MateDoing.watch => tr('Regarde ${m.what}', 'Watching ${m.what}'),
      MateDoing.coop => tr('Coop ${m.depth}', 'Co-op ${m.depth}') + (m.coopCount > 1 ? tr(' à ${m.coopCount}', ', ${m.coopCount} players') : ''),
    };

/// Les équipiers sur le bateau de l'accueil : leurs bulles, le « +X », et les petits signes reçus.
/// Seule cette couche se reconstruit quand des nouvelles arrivent, pas l'accueil.
class CrewDeck extends StatefulWidget {
  const CrewDeck({super.key, required this.player});
  final Player player;

  @override
  State<CrewDeck> createState() => _CrewDeckState();
}

class _CrewDeckState extends State<CrewDeck> {
  final crew = Crew.instance;
  (String, int)? _sign;
  Timer? _signTimer;

  @override
  void initState() {
    super.initState();
    crew.addListener(_news);
    _news();
  }

  @override
  void dispose() {
    crew.removeListener(_news);
    _signTimer?.cancel();
    super.dispose();
  }

  void _news() {
    boatMates = [for (final m in crew.aboard.take(3)) (character: m.character, doing: m.doing)];
    if (mounted) setState(() {});
    _nextSign();
  }

  /// Un signe à la fois, seulement quand l'accueil est devant.
  void _nextSign() {
    if (_sign != null || crew.signs.isEmpty || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_sign != null || crew.signs.isEmpty || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
      Feel.play(Sfx.clic);
      Feel.light();
      final sign = crew.signs.removeAt(0);
      if (sign.$2 == coopInviteSign) {
        if (crew.staleInvite(sign.$1)) {
          _nextSign();
        } else {
          unawaited(_invited(sign.$1));
        }
        return;
      }
      setState(() => _sign = sign);
      _signTimer = Timer(const Duration(seconds: 4), () {
        if (!mounted) return;
        setState(() => _sign = null);
        _nextSign();
      });
    });
  }

  /// Un ami m'attend en coop.
  Future<void> _invited(String who) async {
    if (await askSure(context, tr('$who t\'invite en coop', '$who invites you to co-op'), tr('Tu gardes la main jusqu\'au départ.', 'You keep playing until it starts.'), tr('J\'y vais !', 'I\'m in!')) && mounted) {
      CoopLobby.instance.join(widget.player);
      showAppNote(tr('Tu es dans le groupe', 'You\'re in the group'));
    }
    crew.closeInvite(who);
    _nextSign();
  }

  @override
  Widget build(BuildContext context) {
    final aboard = crew.aboard;
    if (aboard.isEmpty && _sign == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, box) {
      // Même place que dans la scène : ligne d'eau à 36 % de la hauteur.
      final boat = Offset(box.maxWidth / 2 - (Sprites.boat != null ? 50 : 0), box.maxHeight * 0.36);
      return Stack(clipBehavior: Clip.none, children: [
        // Toucher le personnage ouvre sa fiche, comme toucher son nom.
        for (final (i, m) in aboard.take(3).indexed)
          Positioned(
            left: boat.dx + mateFace(i).dx - 30,
            top: boat.dy + mateFace(i).dy - 30,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showMate(context, widget.player, m),
              child: const SizedBox(width: 60, height: 80),
            ),
          ),
        for (final (i, m) in aboard.take(3).indexed)
          () {
            final face = boat + mateFace(i);
            // À la proue, la bulle est au-dessus de la tête. À la poupe, le haut de l'écran est déjà pris (coffre, poisson
            // recherché) : les deux noms se posent sur la coque, l'un sous l'autre.
            final bow = i == 1;
            return Positioned(
              left: (bow ? face.dx - 48 : 6.0).clamp(2.0, box.maxWidth - 98),
              top: bow ? face.dy - 64 : boat.dy - (i == 0 ? 46 : 3),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showMate(context, widget.player, m),
                child: SizedBox(
                  width: 96,
                  height: bow ? 100 : 44,
                  child: Align(alignment: bow ? Alignment.topCenter : Alignment.topLeft, child: _Bubble(m)),
                ),
              ),
            );
          }(),
        if (aboard.length > 3)
          Positioned(
            left: boat.dx - 14,
            top: boat.dy - 38,
            child: GestureDetector(
              onTap: () => showCrew(context, widget.player),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white, width: 2.5)),
                child: Text('+${aboard.length - 3}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15, height: 1.1)),
              ),
            ),
          ),
        if (_sign case (final who, final kind)?)
          Positioned(
            left: 30,
            right: 30,
            top: boat.dy + 26,
            child: IgnorePointer(
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(_sign),
                  tween: Tween(begin: 0.6, end: 1),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutBack,
                  builder: (_, k, child) => Transform.scale(scale: k, child: child),
                  child: Parchment(
                    child: Text.rich(
                      TextSpan(children: [
                        if (kind == boostSign) TextSpan(text: who) else ...[
                          TextSpan(text: tr('$who : ', '$who: '), style: const TextStyle(color: Sea.coralShadow)),
                          TextSpan(text: crewSigns[kind.clamp(0, crewSigns.length - 1)].text),
                        ],
                      ]),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.m);
  final Mate m;

  @override
  Widget build(BuildContext context) {
    final fight = m.doing == MateDoing.boss;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 3, 8, 4),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFDF7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fight ? Sea.coral : Sea.border, width: 2),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 11.5, height: 1.15)),
        switch (m.doing) {
          MateDoing.home => const SizedBox.shrink(),
          // Après une pêche, en toutes lettres : une icône ne dit pas assez qu'il n'est plus au fond.
          MateDoing.menu when m.what != 'report' && m.what != 'card' => GameIcon(menuIcon(m.what), size: 17),
          _ => Text(mateDoing(m),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fight ? Sea.coralShadow : Sea.title, fontWeight: FontWeight.w900, fontSize: 12, height: 1.15)),
        },
      ]),
    );
  }
}
