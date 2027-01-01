import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/cards.dart';
import '../data/endgame.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'card_icons.dart';
import 'fx.dart' show CardFace, CardUpgradeButton, LivelyCard, cardDeep, showCardUpgradeFx;
import 'theme.dart';

enum _Show { toutes, ameliorer, pouvoirs, passives, xp, monde, marins, manquantes }

/// Les cartes : en haut, ce qui part en plongée et les combos ; dessous, la collection à filtrer.
Future<void> showCardsSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => _CardsBody(player: player, scroll: scroll),
    ),
  );
}

class _CardsBody extends StatefulWidget {
  const _CardsBody({required this.player, required this.scroll});
  final Player player;
  final ScrollController scroll;

  @override
  State<_CardsBody> createState() => _CardsBodyState();
}

class _CardsBodyState extends State<_CardsBody> {
  _Show _show = _Show.toutes;
  CardTag? _tag;
  CardGoal? _goal;

  /// Vrai : toutes les cartes portées sont montrées, chacune avec son nom et une croix pour la retirer.
  bool _wholeDeck = false;

  /// Carte équipée sélectionnée pour être échangée directement avec une autre carte non équipée.
  String? _swapId;

  Player get p => widget.player;

  /// La liste affichée, dans l'ordre du tri : on passe de l'une à l'autre en glissant sur la carte.
  List<CardDef> _shown = const [];

  /// Rangées de cartes déjà construites : une de plus à chaque image à l'ouverture, au lieu de tout d'un coup.
  /// Ensuite, toute la collection est prête : faire défiler ne construit plus rien.
  final _rows = ValueNotifier(1);
  bool _filling = false;

  /// Cases déjà faites, refaites seulement si la carte change (niveau, doublons, équipée).
  final _tiles = <String, (Object, Widget)>{};

  @override
  void initState() {
    super.initState();
    _fill(1);
  }

  /// Repart de [from] rangées visibles, puis complète à raison d'une par image.
  void _fill(int from) {
    _rows.value = from;
    if (_filling) return;
    _filling = true;
    WidgetsBinding.instance.addPostFrameCallback(_nextRow);
  }

  void _nextRow(Duration _) {
    if (!mounted) return;
    _rows.value++;
    if (_rows.value * 3 < allCards.length) {
      WidgetsBinding.instance.addPostFrameCallback(_nextRow);
      WidgetsBinding.instance.scheduleFrame();
    } else {
      _filling = false;
    }
  }

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  bool _worn(CardDef c) => c.isPower
      ? p.equippedPower == c.id || (p.stats.cards.twoPowers && p.equippedPower2 == c.id)
      : !Player.usesSlot(c) || p.isEquipped(c.id);

  List<CardDef> _visible(List<CardDef> catalog) {
    final list = catalog.where((c) {
      final own = p.cards.contains(c.id);
      if (_tag != null) return cardTags[c.id] == _tag;
      if (_goal case final g?) return own && g.cards.contains(c.id);
      return switch (_show) {
        _Show.toutes => own,
        _Show.ameliorer => p.canUpgradeCard(c.id),
        _Show.pouvoirs => own && c.isPower,
        _Show.passives => own && !c.isPower && !c.isSailor,
        _Show.xp => own && CardGoal.xp.cards.contains(c.id),
        _Show.monde => own && c.world != null,
        _Show.marins => own && c.isSailor,
        _Show.manquantes => !own,
      };
    }).toList();
    return list
      ..sort((a, b) {
        if (_show == _Show.monde && a.world != b.world) return (a.world ?? 99) - (b.world ?? 99);
        // Les cartes de départ d'abord, avant même les mythiques (Romain).
        if (a.starter != b.starter) return a.starter ? -1 : 1;
        final q = b.rarity.index - a.rarity.index;
        return q != 0 ? q : p.cardLevel(b.id) - p.cardLevel(a.id);
      });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: p,
        builder: (context, _) {
          final catalog = allCards.where((c) => (!c.retired && (!c.isSailor || p.sailorsUnlocked)) || p.cards.contains(c.id)).toList();
          final list = _shown = _visible(catalog);
          final next = p.nextCardLevel;
          final up = p.upgradableCards;
          final missing = catalog.where((c) => !p.cards.contains(c.id)).length;
          // Largeur d'une carte, calculée une fois : trois colonnes, 12 px de marge et 12 px entre elles.
          return LayoutBuilder(builder: (context, box) {
          final tile = (box.maxWidth - 48) / 3;
          return CustomScrollView(
            controller: widget.scroll,
            scrollCacheExtent: const ScrollCacheExtent.pixels(8000),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                sliver: SliverList.list(children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    // À droite de la croix.
                    const SizedBox(width: 34),
                    Text(tr('Cartes', 'Cards'), style: Sea.titleStyle),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(tr('${p.cards.length} sur ${catalog.length}', '${p.cards.length} of ${catalog.length}'),
                          style: const TextStyle(fontSize: 15, color: Sea.inkSoft, fontWeight: FontWeight.w800)),
                    ),
                  ]),
                  if (next != null)
                    Text(tr('Prochaine carte au niveau $next', 'Next card at level $next'),
                        style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  _deck(),
                  const SizedBox(height: 10),
                  _combos(),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 38,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      child: Row(children: [
                        _chip(tr('Toutes', 'All'), _Show.toutes),
                        if (up > 0) _chip(tr('À améliorer', 'Upgradable'), _Show.ameliorer, count: up),
                        _chip(tr('Pouvoirs', 'Powers'), _Show.pouvoirs),
                        _chip('Passives', _Show.passives),
                        _chip('XP', _Show.xp),
                        _chip(tr('Monde', 'World'), _Show.monde),
                        _effectChip(),
                        if (p.sailorsUnlocked) _chip(tr('Marins', 'Sailors'), _Show.marins),
                        if (missing > 0) _chip(tr('Manquantes', 'Missing'), _Show.manquantes, count: missing, quiet: true),
                      ]),
                    ),
                  ),
                ]),
              ),
              if (list.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(tr('Aucune carte ici pour l\'instant.', 'No cards here yet.'),
                        textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 12, childAspectRatio: 1 / 1.45),
                  delegate: SliverChildBuilderDelegate(
                    childCount: list.length,
                    (ctx, i) => _LaterRow(key: ValueKey(list[i].id), row: i ~/ 3, ready: _rows, builder: (_) => _tile(list[i], tile)),
                  ),
                ),
              ),
            ],
          );
          });
        },
      );

  Widget _tile(CardDef c, double w) {
    final swapTarget = _swapId != null && p.cards.contains(c.id) && Player.usesSlot(c) && !p.isEquipped(c.id);
    final state = (w, p.cards.contains(c.id), p.cardLevel(c.id), _worn(c), p.isEquipped(c.id), p.copiesShown(c.id), swapTarget);
    final old = _tiles[c.id];
    if (old != null && old.$1 == state) return old.$2;
    final tile = _makeTile(c, w, swapTarget: swapTarget);
    _tiles[c.id] = (state, tile);
    return tile;
  }

  /// La case est gardée d'un tri à l'autre : son toucher doit passer par le contexte du menu (celui de l'écran),
  /// pas par celui de l'emplacement où elle a été faite, qui disparaît quand la carte change de place.
  Widget _makeTile(CardDef c, double w, {bool swapTarget = false}) {
    if (!p.cards.contains(c.id)) return _UnknownCard(card: c, width: w);
    final isPassiveAlwaysOn = !c.isPower && !c.isSailor && !Player.usesSlot(c);
    return GestureDetector(
      onLongPress: () => _showCardPreview(c),
      onTap: () {
        final from = _swapId;
        if (from != null && Player.usesSlot(c) && !p.isEquipped(c.id)) {
          Feel.select();
          p.toggleEquip(from);
          p.toggleEquip(c.id);
          setState(() => _swapId = null);
          return;
        }
        showCardDetail(context, p, c, among: [for (final x in _shown) if (p.cards.contains(x.id)) x]);
      },
      // Pas équipée : un voile crème par-dessus (une vraie transparence coûte un calque par carte).
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            foregroundDecoration: Player.usesSlot(c) && !p.isEquipped(c.id)
                ? BoxDecoration(
                    color: Sea.cream.withValues(alpha: swapTarget ? 0.18 : 0.45),
                    borderRadius: BorderRadius.circular(14 * (w / 150).clamp(0.7, 2.2)),
                    border: swapTarget ? Border.all(color: Sea.teal, width: 3) : null,
                  )
                : null,
            child: CardFace(
              card: c,
              width: w,
              compact: true,
              level: p.cardLevel(c.id),
              equipped: Player.usesSlot(c) || c.isPower ? _worn(c) : false,
              copies: c.maxLevel > 1 ? p.copiesShown(c.id) : null,
            ),
          ),
          if (isPassiveAlwaysOn)
            Positioned(
              top: 3,
              left: 3,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Sea.title,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.all_inclusive_rounded, color: Colors.white, size: 13),
              ),
            ),
          if (swapTarget)
            Positioned(
              top: 3,
              right: 3,
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: Sea.teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 13),
              ),
            ),
        ],
      ),
    );
  }

  /// Ce qui part en plongée : les pouvoirs, puis les cartes équipées en jetons (deux rangées, ou toutes).
  Widget _deck() {
    final two = p.stats.cards.twoPowers;
    final worn = p.equippedCards.where(p.cards.contains).map(cardById).whereType<CardDef>().where(Player.usesSlot).toList()
      ..sort((a, b) => a.starter != b.starter ? (a.starter ? -1 : 1) : b.rarity.index - a.rarity.index);
    final free = max(0, p.cardSlots - worn.length);
    final any = p.cards.map(cardById).whereType<CardDef>().any(Player.usesSlot);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF17A2AE), Color(0xFF0B6C82)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(tr('En plongée', 'Diving'), style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
          const Spacer(),
          if (any)
            GestureDetector(
              onTap: () async {
                Feel.select();
                final pick = await _pickGoal(tr('Remplir pour…', 'Fill for…'), CardGoal.fillable,
                    first: tr('Les plus rares', 'Rarest'), note: tr('Les cartes portées sont remplacées.', 'The cards you wear are replaced.'));
                if (pick != null) p.fillSlots(pick.$1);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(color: Sea.coral, borderRadius: BorderRadius.circular(14)),
                child: Text(tr('Remplir', 'Fill'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
              ),
            ),
          Text('${worn.length} / ${p.cardSlots}',
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900)),
        ]),
        if (any) ...[
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Feel.select();
                    p.switchDeck(i);
                  },
                  onLongPress: () {
                    Feel.light();
                    _renameDeck(i);
                  },
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.activeDeck == i ? const Color(0xFFFFD54F) : const Color(0x33FFFFFF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        p.deckLabel(i),
                        maxLines: 1,
                        style: TextStyle(color: p.activeDeck == i ? Sea.ink : Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                Feel.select();
                _renameDeck(p.activeDeck);
              },
              child: Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0x33FFFFFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.edit_rounded, color: Colors.white, size: 16),
              ),
            ),
          ]),
        ],
        if (p.oaths.contains(Oath.mainLegere))
          Text(tr('Défi Main légère : ${Oath.lightHandSlots} cartes au maximum', 'Light Hand challenge: ${Oath.lightHandSlots} cards at most'),
              style: const TextStyle(color: Color(0xFFFFE08A), fontSize: 13, fontWeight: FontWeight.w800)),
        if (p.powersBlockedBy case final name?)
          Text(tr('Pouvoirs coupés par le défi $name', 'Powers turned off by the $name challenge'),
              style: const TextStyle(color: Color(0xFFFFE08A), fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Row(children: [
          _power(p.equippedPower),
          if (two) ...[const SizedBox(width: 8), _power(p.equippedPower2)],
          const SizedBox(width: 10),
          Expanded(
            child: worn.isEmpty
                ? const SizedBox.shrink()
                : Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () {
                        Feel.select();
                        setState(() => _wholeDeck = !_wholeDeck);
                      },
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.only(left: 16, right: 10),
                        decoration: BoxDecoration(
                          color: _wholeDeck ? Sea.title : Sea.rowA,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: _wholeDeck ? Colors.white54 : Sea.border, width: 2),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(_wholeDeck ? tr('Réduire', 'Show less') : tr('Tout voir', 'See all'),
                                  style: TextStyle(color: _wholeDeck ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(_wholeDeck ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                              color: _wholeDeck ? Colors.white : Sea.ink, size: 24),
                        ]),
                      ),
                    ),
                  ),
          ),
        ]),
        const SizedBox(height: 10),
        if (_swapId != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Sea.gold, width: 1.5),
            ),
            child: Row(children: [
              const Icon(Icons.swap_horiz_rounded, color: Sea.gold, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr('Touche une carte non équipée pour échanger', 'Tap an unequipped card to swap'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              GestureDetector(
                onTap: () {
                  Feel.select();
                  setState(() => _swapId = null);
                },
                child: Text(tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 12)),
              ),
            ]),
          ),
        ],
        _wholeDeck && worn.isNotEmpty ? _openDeck(worn, free) : _shortDeck(worn, free),
      ]),
    );
  }

  /// Deux rangées de jetons ; s'il y en a plus, la dernière case dit combien et ouvre tout.
  Widget _shortDeck(List<CardDef> worn, int free) => LayoutBuilder(builder: (context, box) {
        const gap = 6.0;
        final columns = max(1, (box.maxWidth + gap) ~/ (46 + gap));
        final size = (box.maxWidth - gap * (columns - 1)) / columns;
        final cells = worn.length + (free > 0 ? 1 : 0);
        final over = cells > columns * 2;
        final count = over ? columns * 2 - 1 : worn.length;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final c in worn.take(count))
            GestureDetector(
              onLongPress: () => _showCardPreview(c),
              onTap: () {
                if (_swapId == c.id) {
                  showCardDetail(context, p, c, among: worn);
                  return;
                }
                Feel.select();
                setState(() => _swapId = c.id);
              },
              child: Container(
                decoration: _swapId == c.id
                    ? BoxDecoration(borderRadius: BorderRadius.circular(size * 0.28), border: Border.all(color: Sea.gold, width: 3))
                    : null,
                child: CardToken(card: c, size: size),
              ),
            ),
          if (over)
            GestureDetector(
              onTap: () {
                Feel.select();
                setState(() => _wholeDeck = true);
              },
              child: _deckCell('+${worn.length - count}', size),
            )
          else if (free > 0)
            _deckCell('+$free', size, empty: true),
        ]);
      });

  /// Toutes les cartes portées, avec leur nom : toucher la carte la choisit pour l'échanger (ou l'ouvre), la croix la retire.
  Widget _openDeck(List<CardDef> worn, int free) => LayoutBuilder(builder: (context, box) {
        const gap = 6.0;
        final width = (box.maxWidth - gap * 3) / 4;
        final size = min(58.0, width - 14);
        return Wrap(spacing: gap, runSpacing: 8, children: [
          for (final c in worn)
            SizedBox(
              width: width,
              child: Stack(children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () => _showCardPreview(c),
                  onTap: () {
                    if (_swapId == c.id) {
                      showCardDetail(context, p, c, among: worn);
                      return;
                    }
                    Feel.select();
                    setState(() => _swapId = c.id);
                  },
                  child: Column(children: [
                    const SizedBox(height: 7),
                    Center(
                      child: Container(
                        decoration: _swapId == c.id
                            ? BoxDecoration(borderRadius: BorderRadius.circular(size * 0.28), border: Border.all(color: Sea.gold, width: 3))
                            : null,
                        child: CardToken(card: c, size: size),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(c.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5, height: 1.15)),
                  ]),
                ),
                if (p.canUpgradeCard(c.id))
                  Positioned(
                    top: 2,
                    left: 2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 14),
                    ),
                  ),
                // La zone touchée est plus large que la pastille.
                Positioned(
                  top: 0,
                  right: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      Feel.select();
                      p.toggleEquip(c.id);
                    },
                    child: Semantics(
                      button: true,
                      label: tr('Retirer ${c.name}', 'Remove ${c.name}'),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: Container(
                            width: 23,
                            height: 23,
                            decoration: BoxDecoration(
                              color: Sea.coral,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 15),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          if (free > 0)
            SizedBox(width: width, child: Padding(padding: const EdgeInsets.only(top: 7), child: Center(child: _deckCell('+$free', size, empty: true)))),
        ]);
      });

  /// Case de texte de la taille d'un jeton : places libres, ou cartes pas encore montrées.
  Widget _deckCell(String text, double size, {bool empty = false}) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color(empty ? 0x22FFFFFF : 0x55FFFFFF),
          borderRadius: BorderRadius.circular(size * 0.24),
          border: Border.all(color: empty ? Colors.white38 : Colors.white, width: 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
        ),
      );

  Widget _power(String? id) {
    final c = id == null || !p.cards.contains(id) ? null : cardById(id);
    return GestureDetector(
      onLongPress: c == null ? null : () => _showCardPreview(c),
      onTap: () {
        if (c != null) {
          showCardDetail(context, p, c);
        } else {
          setState(() {
            _tag = null;
            _goal = null;
            _show = _Show.pouvoirs;
          });
        }
      },
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c == null ? const Color(0x22FFFFFF) : c.rarity.color,
          border: Border.all(color: c == null ? Colors.white38 : Sea.gold, width: 3),
        ),
        child: c == null
            ? const Icon(Icons.add_rounded, color: Colors.white, size: 30, shadows: [Shadow(color: Color(0x880B2B3B), offset: Offset(0, 2))])
            : CardArt(c, size: 30),
      ),
    );
  }

  /// Fenêtre pour renommer un des 3 decks (ex. Boss, Or, XP…).
  Future<void> _renameDeck(int i) async {
    final ctrl = TextEditingController(text: p.deckNames[i]);
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                tr('Renommer le deck ${i + 1}', 'Rename deck ${i + 1}'),
                style: const TextStyle(color: Sea.title, fontSize: 19, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLength: 16,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800),
                onSubmitted: (val) {
                  Feel.select();
                  p.renameDeck(i, val);
                  Navigator.pop(ctx);
                },
                decoration: InputDecoration(
                  counterText: '',
                  hintText: tr('Ex. Boss, Or, XP…', 'E.g. Boss, Gold, XP…'),
                  hintStyle: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w600),
                  filled: true,
                  fillColor: Sea.rowA,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Sea.border, width: 2),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Sea.border, width: 2),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Sea.teal, width: 2.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              RopeButton(
                label: tr('Enregistrer', 'Save'),
                width: 220,
                height: 46,
                fontSize: 16,
                color: Sea.teal,
                shadow: Sea.tealShadow,
                onTap: () {
                  Feel.select();
                  p.renameDeck(i, ctrl.text);
                  Navigator.pop(ctx);
                },
              ),
              if (p.deckNames[i].trim().isNotEmpty)
                TextButton(
                  onPressed: () {
                    Feel.select();
                    p.renameDeck(i, '');
                    Navigator.pop(ctx);
                  },
                  child: Text(
                    tr('Nom par défaut', 'Default name'),
                    style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800),
                  ),
                )
              else
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    tr('Annuler', 'Cancel'),
                    style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800),
                  ),
                ),
            ]),
          ),
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }

  /// Aperçu rapide du pouvoir / effet d'une carte en maintenant le doigt dessus.
  Future<void> _showCardPreview(CardDef c) {
    Feel.light();
    final lv = max(1, p.cardLevel(c.id));
    final alwaysOn = !c.isPower && !c.isSailor && !Player.usesSlot(c);
    final typeLabel = c.isPower
        ? tr('Pouvoir actif', 'Active power')
        : c.isSailor
            ? tr('Marin', 'Sailor')
            : alwaysOn
                ? tr('Passive permanente', 'Always active')
                : tr('Carte passive', 'Passive card');
    final typeColor = c.isPower ? Sea.coral : (alwaysOn ? Sea.title : Sea.teal);
    final tag = cardTags[c.id];
    return showDialog<void>(
      context: context,
      barrierColor: const Color(0x9903111F),
      builder: (ctx) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(ctx),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: WoodPanel(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  CardToken(card: c, size: 44),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        c.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Sea.ink, fontSize: 17, fontWeight: FontWeight.w900, height: 1.1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${c.rarity.label} · ${tr('Niv. $lv', 'Lv. $lv')}',
                        style: TextStyle(color: cardDeep(c.rarity), fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ]),
                  ),
                ]),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: typeColor, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    typeLabel,
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: Sea.row(0),
                  child: Text(
                    c.describe(lv, stats: false),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Sea.ink, fontSize: 14, fontWeight: FontWeight.w700, height: 1.3),
                  ),
                ),
                if (c.isPower) ...[
                  const SizedBox(height: 8),
                  Text(
                    tr('${c.usesAt(lv)} utilisation${c.usesAt(lv) > 1 ? 's' : ''} · Recharge ${CardDef.fmt(c.delay)} s',
                        '${c.usesAt(lv)} use${c.usesAt(lv) > 1 ? 's' : ''} · Cooldown ${CardDef.fmt(c.delay)} s'),
                    style: const TextStyle(color: Sea.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ],
                if (tag != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${tag.label} : ${tag.bonus}',
                    style: const TextStyle(color: Color(0xFF9A6400), fontSize: 12, fontWeight: FontWeight.w900),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// Les quatre combos : trois cartes de la même famille en plongée donnent un bonus.
  Widget _combos() {
    final counts = countCardTags(p.activeCards);
    Widget combo(CardTag t) {
      final n = min(counts[t] ?? 0, CardTag.needed);
      final on = n >= CardTag.needed;
      final picked = _tag == t;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            Feel.select();
            _fill(4);
            setState(() {
              _tag = picked ? null : t;
              _goal = null;
            });
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: BoxDecoration(
              color: on ? const Color(0xFFFFF3C9) : Sea.rowA,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: picked ? Sea.coral : (on ? Sea.rare : Sea.rowABorder), width: picked ? 3 : 2),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(t.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(t.bonus,
                        style: TextStyle(color: on ? const Color(0xFF9A6400) : Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 12.5)),
                  ),
                ]),
              ),
              const SizedBox(width: 6),
              Column(children: [
                for (var i = 0; i < CardTag.needed; i++)
                  Container(
                    width: 9,
                    height: 9,
                    margin: const EdgeInsets.symmetric(vertical: 1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < n ? (on ? Sea.rare : Sea.teal) : Sea.barBack,
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      );
    }

    const t = CardTag.values;
    return Column(children: [
      Row(children: [combo(t[0]), const SizedBox(width: 8), combo(t[1])]),
      const SizedBox(height: 8),
      Row(children: [combo(t[2]), const SizedBox(width: 8), combo(t[3])]),
    ]);
  }

  /// Choix d'un but. Renvoie null si on referme, et (null,) pour [first].
  Future<(CardGoal?,)?> _pickGoal(String title, List<CardGoal> goals, {String? first, String? note}) => showDialog<(CardGoal?,)>(
        context: context,
        builder: (d) => Dialog(
          backgroundColor: Colors.transparent,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: const TextStyle(color: Sea.ink, fontSize: 20, fontWeight: FontWeight.w900)),
                if (note != null) ...[
                  const SizedBox(height: 4),
                  Text(note, textAlign: TextAlign.center, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w700)),
                ],
                for (final g in [if (first != null) null, ...goals]) ...[
                  const SizedBox(height: 10),
                  RopeButton(
                    label: g?.label ?? first!,
                    width: 240,
                    height: 46,
                    fontSize: 17,
                    color: g == null ? Sea.coral : Sea.teal,
                    shadow: g == null ? Sea.coralShadow : Sea.tealShadow,
                    onTap: () => Navigator.pop(d, (g,)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );

  /// Chercher une carte par son effet.
  Widget _effectChip() {
    final on = _goal != null;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () async {
          Feel.select();
          final pick = await _pickGoal(tr('Chercher par effet', 'Search by effect'), CardGoal.values);
          if (pick == null || !mounted) return;
          _fill(4);
          setState(() {
            _tag = null;
            _goal = pick.$1;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Sea.title : Sea.rowA,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: on ? Sea.title : Sea.border, width: 2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.search_rounded, color: on ? Colors.white : Sea.ink, size: 17),
            const SizedBox(width: 4),
            Text(_goal?.label ?? tr('Effet', 'Effect'), style: TextStyle(color: on ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
          ]),
        ),
      ),
    );
  }

  Widget _chip(String label, _Show v, {int? count, bool quiet = false}) {
    final on = _tag == null && _goal == null && _show == v;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          Feel.select();
          _fill(4);
          setState(() {
            _tag = null;
            _goal = null;
            _show = v;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Sea.title : Sea.rowA,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: on ? Sea.title : Sea.border, width: 2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(color: on ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5)),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: quiet ? Sea.inkSoft : const Color(0xFF2FAE5E), borderRadius: BorderRadius.circular(9)),
                child: Text('$count', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Case de la collection, vide tant que sa rangée n'est pas prête.
class _LaterRow extends StatefulWidget {
  const _LaterRow({super.key, required this.row, required this.ready, required this.builder});
  final int row;
  final ValueNotifier<int> ready;
  final WidgetBuilder builder;

  @override
  State<_LaterRow> createState() => _LaterRowState();
}

class _LaterRowState extends State<_LaterRow> {
  late bool _on = widget.row < widget.ready.value;

  @override
  void initState() {
    super.initState();
    if (!_on) widget.ready.addListener(_check);
  }

  void _check() {
    if (widget.row >= widget.ready.value) return;
    widget.ready.removeListener(_check);
    setState(() => _on = true);
  }

  @override
  void dispose() {
    widget.ready.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _on ? widget.builder(context) : const SizedBox.shrink();
}

/// Une carte réduite à son symbole, sur la couleur de sa rareté.
class CardToken extends StatelessWidget {
  const CardToken({super.key, required this.card, this.size = 46});
  final CardDef card;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: RadialGradient(colors: [Color.lerp(card.rarity.color, Colors.white, 0.35)!, card.rarity.color]),
          borderRadius: BorderRadius.circular(size * 0.24),
          border: Border.all(color: Color.lerp(card.rarity.color, const Color(0xFF0B2B3B), 0.55)!, width: 2),
        ),
        child: CardPicture(card,
            margin: const EdgeInsets.fromLTRB(1, 2, 1, 0), iconSize: size * 0.58, shadows: const [Shadow(color: Color(0x990B2B3B), offset: Offset(0, 1.5))]),
      );
}

/// Carte pas encore trouvée : un dos de carte, avec la couleur de sa rareté.
class _UnknownCard extends StatelessWidget {
  const _UnknownCard({required this.card, required this.width});
  final CardDef card;
  final double width;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width * 1.45,
        decoration: BoxDecoration(
          color: const Color(0xFFDCE9EA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Color.lerp(card.rarity.color, const Color(0xFFDCE9EA), 0.35)!, width: 3),
        ),
        alignment: Alignment.center,
        child: card.minAscension > 0
            // Dit à partir de quand elle peut tomber.
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.lock_rounded, color: Sea.inkFaint, size: width * 0.42),
                Text('Asc. ${card.minAscension}', style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: width * 0.14)),
              ])
            : card.coop == null
            ? Icon(Icons.question_mark_rounded, color: Sea.inkFaint, size: width * 0.42)
            // Une carte de coop dit où la gagner.
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.groups_rounded, color: Sea.inkFaint, size: width * 0.42),
                Text(tr('Coop ${card.coop}', 'Co-op ${card.coop}'), style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: width * 0.14)),
              ]),
      );
}

/// Deck plein : on choisit la carte à sortir, [incoming] prend sa place.
Future<void> _swapInto(BuildContext context, Player player, CardDef incoming) async {
  final worn = player.equippedCards.where(player.cards.contains).map(cardById).whereType<CardDef>().where(Player.usesSlot).toList()
    ..sort((a, b) => a.starter != b.starter ? (a.starter ? -1 : 1) : b.rarity.index - a.rarity.index);
  final out = await showDialog<String>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      child: WoodPanel(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('Quelle carte remplacer ?', 'Which card to replace?'),
              textAlign: TextAlign.center, style: const TextStyle(color: Sea.title, fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: LayoutBuilder(builder: (_, box) {
                const gap = 6.0;
                // Un pouce de marge contre les arrondis, pour garder quatre cartes par rangée.
                final width = (box.maxWidth - gap * 3) / 4 - 0.1;
                return Wrap(spacing: gap, runSpacing: 10, children: [
                  for (final w in worn)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.pop(ctx, w.id),
                      child: SizedBox(
                        width: width,
                        child: Column(children: [
                          CardToken(card: w, size: min(54.0, width - 6)),
                          const SizedBox(height: 3),
                          Text(w.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w800, fontSize: 11, height: 1.15)),
                        ]),
                      ),
                    ),
                ]);
              }),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('Annuler', 'Cancel'), style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    ),
  );
  if (out == null) return;
  Feel.select();
  player.toggleEquip(out);
  player.toggleEquip(incoming.id);
}

/// Détail d'une carte : la carte en très grand sur fond sombre, « Améliorer » et son coût dessous,
/// une croix en haut à droite ; toucher à côté de la carte referme.
/// Carte en grand. Avec [selectLabel] et [onSelect] : un bouton de choix en plus (ex. embarquer un marin).
/// Avec [among] : glisser sur le côté passe à la carte suivante ou précédente de cette liste.
Future<void> showCardDetail(BuildContext context, Player player, CardDef c,
    {String? selectLabel, VoidCallback? onSelect, List<CardDef>? among}) {
  // La liste est figée à l'ouverture : une carte améliorée ne change pas de place sous le doigt.
  final cards = among != null && among.contains(c) ? List.of(among) : [c];
  var index = cards.indexOf(c);
  // Sens du dernier passage (1 : vers la suivante), et distance parcourue par le doigt.
  var way = 1;
  var drag = 0.0;
  return Navigator.of(context).push(PageRouteBuilder(
    opaque: false,
    barrierColor: const Color(0xD903111F),
    barrierDismissible: true,
    transitionDuration: const Duration(milliseconds: 280),
    transitionsBuilder: (_, anim, _, child) => Stack(fit: StackFit.expand, children: [
      FadeTransition(
        opacity: anim,
        child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)), child: child),
      ),
      const WalletLayer(),
    ]),
    // Un Material sous la page : sans lui, tout le texte est souligné deux fois en jaune.
    pageBuilder: (ctx, _, _) => Material(type: MaterialType.transparency, child: StatefulBuilder(builder: (_, setPage) => ListenableBuilder(
      listenable: player,
      builder: (ctx, _) {
        void go(int step) {
          final to = index + step;
          if (to < 0 || to >= cards.length) return;
          Feel.select();
          setPage(() {
            way = step;
            index = to;
          });
        }

        final c = cards[index];
        final cost = player.cardUpgradeCost(c.id);
        final lv = player.cardLevel(c.id);
        final size = MediaQuery.sizeOf(ctx);
        // Le compteur en bas prend un peu de place quand on peut glisser.
        final foot = cards.length > 1 ? 40.0 : 0.0;
        final w = min(size.width * 0.82, (size.height - 270 - 2 * foot) / 1.45);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.pop(ctx),
          onHorizontalDragStart: (_) => drag = 0,
          onHorizontalDragUpdate: (d) => drag += d.delta.dx,
          onHorizontalDragEnd: (d) {
            final speed = d.primaryVelocity ?? 0;
            if (drag < -50 || speed < -300) {
              go(1);
            } else if (drag > 50 || speed > 300) {
              go(-1);
            }
          },
          child: SafeArea(
            child: Stack(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  // La nouvelle carte arrive du côté vers lequel on va, l'ancienne part de l'autre.
                  transitionBuilder: (child, anim) {
                    final coming = child.key == ValueKey(c.id);
                    return IgnorePointer(
                      ignoring: !coming,
                      child: SlideTransition(
                        position: Tween(begin: Offset((coming ? way : -way).toDouble(), 0), end: Offset.zero).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  child: Padding(
                  key: ValueKey(c.id),
                  // Autant en haut : la carte ne monte pas sous les monnaies.
                  padding: EdgeInsets.symmetric(vertical: foot),
                  child: Center(
                  // Les boutons (même grisés) ne ferment pas la carte : seul le fond la ferme.
                  child: GestureDetector(onTap: () {}, child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () {},
                        child: LivelyCard(
                          rarity: c.rarity,
                          child: CardFace(
                            card: c,
                            width: w,
                            level: lv,
                            equipped: player.equippedPower == c.id || player.equippedPower2 == c.id || (Player.usesSlot(c) && player.isEquipped(c.id)),
                            copies: c.maxLevel > 1 ? player.copiesShown(c.id) : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (cardTags[c.id] case final t?) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(color: const Color(0xFFFFF3C9), borderRadius: BorderRadius.circular(16)),
                          child: Text(
                              tr('Combo ${t.label} (${min(countCardTags(player.activeCards)[t] ?? 0, CardTag.needed)}/${CardTag.needed}) : ${t.bonus}', '${t.label} combo (${min(countCardTags(player.activeCards)[t] ?? 0, CardTag.needed)}/${CardTag.needed}): ${t.bonus}'),
                              style: const TextStyle(color: Color(0xFF9A6400), fontWeight: FontWeight.w900, fontSize: 14)),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (onSelect != null) ...[
                        RopeButton(
                          label: selectLabel ?? tr('Sélectionner', 'Select'),
                          width: 260,
                          height: 58,
                          onTap: () {
                            Feel.select();
                            Navigator.pop(ctx);
                            onSelect();
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (cost != null)
                        // Grisé quand il manque des doublons ou des perles : le toucher ne ferme pas la carte.
                        GestureDetector(
                          onTap: () {},
                          // Un toucher : la mise en scène. Le doigt gardé : les niveaux s'enchaînent sur place.
                          child: Builder(
                            builder: (btn) => HoldToRepeat(
                              can: () => player.canUpgradeCard(c.id),
                              tap: () {
                                // La place du bouton : l'animation le redessine au même endroit, pour enchaîner.
                                final box = btn.findRenderObject() as RenderBox;
                                final at = box.localToGlobal(Offset.zero, ancestor: Navigator.of(ctx).overlay!.context.findRenderObject()) & box.size;
                                final before = player.cardLevel(c.id);
                                player.upgradeCard(c.id);
                                // Même mise en scène que le tirage : la carte se retourne et brille.
                                showCardUpgradeFx(ctx, c, before, player.cardLevel(c.id), player: player, button: at);
                              },
                              act: () {
                                Feel.medium();
                                Feel.play(Sfx.clic);
                                player.upgradeCard(c.id);
                              },
                              builder: (onTap) => CardUpgradeButton(player: player, card: c, onTap: onTap),
                            ),
                          ),
                        )
                      // Carte au maximum : la place du bouton reste, les autres ne bougent pas.
                      else if (c.maxLevel > 1 && player.cards.contains(c.id))
                        GestureDetector(
                          onTap: () {},
                          child: const SizedBox(height: 58 * 1.08, child: MaxButton(height: 58, width: 240)),
                        ),
                      if (Player.usesSlot(c)) ...[
                        const SizedBox(height: 12),
                        RopeButton(
                          label: player.isEquipped(c.id)
                              ? tr('Retirer', 'Remove')
                              : player.usedSlots >= player.cardSlots
                                  ? tr('Échanger', 'Swap')
                                  : tr('Équiper', 'Equip'),
                          width: 260,
                          height: 58,
                          color: player.isEquipped(c.id) ? const Color(0xFF7D9BA3) : Sea.teal,
                          shadow: player.isEquipped(c.id) ? const Color(0xFF5E7A82) : Sea.tealShadow,
                          onTap: () {
                            Feel.select();
                            if (player.isEquipped(c.id) || player.usedSlots < player.cardSlots) {
                              player.toggleEquip(c.id);
                            } else {
                              _swapInto(ctx, player, c);
                            }
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(tr('Emplacements ${player.usedSlots}/${player.cardSlots}', 'Slots ${player.usedSlots}/${player.cardSlots}'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ],
                      if (Player.canSwitchOff(c) && player.cards.contains(c.id)) ...[
                        const SizedBox(height: 12),
                        RopeButton(
                          label: player.disabledCards.contains(c.id) ? tr('Activer', 'Turn on') : tr('Désactiver', 'Turn off'),
                          width: 260,
                          height: 58,
                          color: player.disabledCards.contains(c.id) ? Sea.teal : const Color(0xFF7D9BA3),
                          shadow: player.disabledCards.contains(c.id) ? Sea.tealShadow : const Color(0xFF5E7A82),
                          onTap: () {
                            Feel.select();
                            player.toggleCardOff(c.id);
                          },
                        ),
                        const SizedBox(height: 6),
                        Text(player.disabledCards.contains(c.id) ? tr('Carte désactivée : les communes reviennent.', 'Card turned off: common cards are back.') : tr('Carte active.', 'Card active.'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                      ],
                      if (c.isPower) ...[
                        const SizedBox(height: 12),
                        if (player.equippedPower == c.id)
                          Text(tr('Équipé', 'Equipped'), style: TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 20))
                        else if (player.equippedPower2 == c.id)
                          Text(tr('Équipé en deuxième pouvoir', 'Equipped as second power'), style: TextStyle(color: Sea.gold, fontWeight: FontWeight.w900, fontSize: 18))
                        else
                          RopeButton(
                            label: player.stats.cards.twoPowers ? tr('Pouvoir 1', 'Power 1') : tr('Équiper', 'Equip'),
                            width: 240,
                            height: 58,
                            onTap: () {
                              Feel.select();
                              player.equipPower(c.id);
                            },
                          ),
                        if (player.stats.cards.twoPowers && player.equippedPower != c.id && player.equippedPower2 != c.id) ...[
                          const SizedBox(height: 8),
                          RopeButton(
                            label: tr('Pouvoir 2', 'Power 2'),
                            width: 240,
                            height: 58,
                            onTap: () {
                              Feel.select();
                              player.equipPower2(c.id);
                            },
                          ),
                        ],
                      ],
                    ],
                  ),
                )))),
                if (cards.length > 1)
                  // En bas : en haut, les monnaies prennent la place.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      IconButton(
                        onPressed: index > 0 ? () => go(-1) : null,
                        icon: const Icon(Icons.chevron_left_rounded, size: 34),
                        color: Colors.white,
                        disabledColor: Colors.white24,
                        tooltip: tr('Carte précédente', 'Previous card'),
                      ),
                      Text('${index + 1} / ${cards.length}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                      IconButton(
                        onPressed: index < cards.length - 1 ? () => go(1) : null,
                        icon: const Icon(Icons.chevron_right_rounded, size: 34),
                        color: Colors.white,
                        disabledColor: Colors.white24,
                        tooltip: tr('Carte suivante', 'Next card'),
                      ),
                    ]),
                  ),
                // Sous les monnaies.
                Positioned(
                  left: 4,
                  top: 50,
                  child: IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const CrossDot(onDark: true),
                    tooltip: tr('Fermer', 'Close'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    )),
  )));
}

