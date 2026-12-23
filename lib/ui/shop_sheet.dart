import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../lang.dart';
import '../data/cards.dart';
import '../data/daily.dart';
import '../data/features.dart';
import '../game/feel.dart';
import '../state/player.dart';
import 'cards_sheet.dart';
import 'fx.dart' show CardFace, drawPendingCards, showCardUpgradePick;
import 'theme.dart';

/// L'échoppe, payée en écailles : la carte du jour et les paquets, puis les appâts, puis le changeur.
Future<void> showShopSheet(BuildContext context, Player player) {
  return showWoodSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => TallSheet(
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: player,
        builder: (ctx, _) {
          final cards = player.unlocked(Feature.cartes);
          final packs = [for (final p in CardPack.values) if (p != CardPack.marins || player.sailorsUnlocked) p];
          return ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            children: [
              const _Awning(),
              if (cards) ...[
                if (player.dailyShopCard case final c?) _DailyCard(player: player, card: c),
                if (player.doublonTargets.isNotEmpty)
                  _WideOffer(
                    leading: const Icon(Icons.filter_none_rounded, color: Colors.white, size: 26),
                    title: tr('Doublon au choix', 'Duplicate of your choice'),
                    text: tr('Un exemplaire de la carte que tu veux', 'One copy of the card you want'),
                    price: Player.doublonPrice,
                    done: player.doublonBought ? tr('Demain', 'Tomorrow') : null,
                    enabled: player.scales >= Player.doublonPrice,
                    onBuy: () => _pickDoublon(ctx, player),
                  ),
                if (player.canDrawMoreCards) ...[
                  _Section(tr('Paquets de cartes', 'Card packs')),
                  _PityBar(player: player),
                  _pairs([
                    for (final p in packs)
                      _PackTile(
                        pack: p,
                        price: player.packPrice(p),
                        enabled: player.scales >= player.packPrice(p),
                        onBuy: () {
                          Feel.play(Sfx.coffre);
                          // Le tirage s'ouvre par-dessus l'échoppe, qui reste ouverte ensuite.
                          if (player.buyCardPack(p)) drawPendingCards(ctx, player, Random(), one: true);
                        },
                      ),
                  ]),
                ] else
                  Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(tr('Tu as déjà toutes les cartes.', 'You already have every card.'),
                        textAlign: TextAlign.center, style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700)),
                  ),
              ],
              _Section(tr('Appâts', 'Bait'),
                  trailing: player.doubleBaitUnlocked
                      ? tr('${(player.bait != null ? 1 : 0) + (player.bait2 != null ? 1 : 0)} sur 2 prêts', '${(player.bait != null ? 1 : 0) + (player.bait2 != null ? 1 : 0)} of 2 ready')
                      : null),
              _pairs([for (final b in Bait.values) _baitTile(player, b)]),
              _Section(tr('Changeur', 'Exchange')),
              _Exchanger(player: player),
            ],
          );
        },
      ),
    ),
  );
}

/// Tuiles deux par deux, de même hauteur sur une ligne.
Widget _pairs(List<Widget> tiles) => Column(children: [
      for (var i = 0; i < tiles.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: tiles[i]),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
            ]),
          ),
        ),
    ]);

Widget _baitTile(Player player, Bait b) {
  final in1 = player.bait == b, in2 = player.bait2 == b;
  final canSlot1 = player.bait == null;
  final canSlot2 = player.doubleBaitUnlocked && player.bait != null && player.bait2 == null && !in1;
  final price = player.baitPrice(b);
  final n = in1 ? player.baitDives : (in2 ? player.bait2Dives : 0);
  return _BaitTile(
    bait: b,
    price: price,
    ready: in1 || in2 ? (n > 1 ? tr('Prêt, $n plongées', 'Ready, $n dives') : tr('Prêt', 'Ready')) : null,
    enabled: (canSlot1 || canSlot2) && player.scales >= price,
    onBuy: () {
      Feel.play(Sfx.pieces);
      player.buyBait(b, slot2: !canSlot1 && canSlot2);
    },
  );
}

/// Choix de la carte qui reçoit le doublon acheté.
Future<void> _pickDoublon(BuildContext context, Player player) async {
  Feel.play(Sfx.clic);
  final targets = [...player.doublonTargets]..sort((a, b) => b.rarity.index - a.rarity.index);
  // Même écran que le tirage : on fait défiler ses cartes et on choisit celle qui reçoit l'exemplaire.
  final c = await showCardUpgradePick(context, player, targets,
      title: tr('Doublon au choix', 'Duplicate of your choice'), subtitle: tr('Celle que tu choisis reçoit un exemplaire.', 'The one you choose gets one more copy.'), copies: true, canCancel: true);
  if (c != null && player.buyDoublon(c.id)) Feel.play(Sfx.carteRare);
}

/// L'enseigne : un store rayé corail et crème au-dessus du titre.
class _Awning extends StatelessWidget {
  const _Awning();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(children: [
          const SizedBox(height: 26, width: double.infinity, child: CustomPaint(painter: _AwningPainter())),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            GameIcon('shop', size: 34),
            SizedBox(width: 8),
            Text(tr('L\'échoppe', 'The Shop'), style: Sea.titleStyle),
          ]),
        ]),
      );
}

class _AwningPainter extends CustomPainter {
  const _AwningPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const n = 11;
    final w = size.width / n;
    for (var i = 0; i < n; i++) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(i * w, 0, w + 0.5, size.height),
            topLeft: Radius.circular(i == 0 ? 14 : 0),
            topRight: Radius.circular(i == n - 1 ? 14 : 0),
            bottomLeft: Radius.circular(w / 2),
            bottomRight: Radius.circular(w / 2)),
        Paint()..color = i.isEven ? Sea.coral : const Color(0xFFFFE9DC),
      );
    }
    canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(0, 0, size.width, 6), topLeft: const Radius.circular(14), topRight: const Radius.circular(14)),
        Paint()..color = Sea.coralShadow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.trailing});
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 8),
        child: Row(children: [
          Text(title, style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w900, fontSize: 18)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w800, fontSize: 13)),
        ]),
      );
}

/// Prix en écailles : un vrai bouton, gris quand il manque des écailles.
class PriceButton extends StatelessWidget {
  const PriceButton({super.key, required this.price, required this.onTap, this.icon = 'scale'});
  final int price;
  final String icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => RopeButton(
        label: shortNumber(price),
        height: 40,
        fontSize: 16,
        color: onTap == null ? const Color(0xFFAFC3C7) : Sea.coral,
        shadow: onTap == null ? const Color(0xFF8CA4A9) : Sea.coralShadow,
        trailing: Padding(padding: const EdgeInsets.only(left: 6), child: GameIcon(icon, size: 20)),
        onTap: onTap,
      );
}

/// Pastille verte : déjà pris ou déjà prêt.
class _Done extends StatelessWidget {
  const _Done(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        // La hauteur du bouton de prix, ombre comprise : acheter ne décale rien.
        height: 40 * 1.08,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: const Color(0xFFDDF6E6), borderRadius: BorderRadius.circular(12)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF2FAE5E)),
            const SizedBox(width: 5),
            Text(text, style: const TextStyle(color: Color(0xFF1E7A41), fontWeight: FontWeight.w900, fontSize: 14)),
          ]),
        ),
      );
}

/// La carte du jour, exposée en vitrine : la vraie carte à gauche, son effet et son prix à droite.
class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.player, required this.card});
  final Player player;
  final CardDef card;

  @override
  Widget build(BuildContext context) {
    final price = Player.dailyCardPrice(card.rarity);
    final owned = player.cards.contains(card.id);
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color.lerp(card.rarity.color, Colors.white, 0.45)!, const Color(0xFFFFF9EC)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: card.rarity.color, width: 2.5),
      ),
      child: Row(children: [
        GestureDetector(
          onTap: owned ? () => showCardDetail(context, player, card) : null,
          child: CardFace(card: card, width: 104, compact: true, level: player.cardLevel(card.id)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Carte du jour', 'Card of the day'), style: TextStyle(color: Sea.title, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 4),
            Text(card.describe(max(1, player.cardLevel(card.id))),
                style: const TextStyle(color: Sea.ink, fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.25)),
            const SizedBox(height: 10),
            player.dailyCardBought
                ? _Done(tr('Achetée', 'Bought'))
                : PriceButton(
                    price: price,
                    onTap: player.scales < price
                        ? null
                        : () {
                            Feel.play(Sfx.carteRare);
                            player.buyDailyCard();
                          }),
          ]),
        ),
      ]),
    );
  }
}

class _WideOffer extends StatelessWidget {
  const _WideOffer(
      {required this.leading, required this.title, required this.text, required this.price, required this.enabled, required this.onBuy, this.done});
  final Widget leading;
  final String title, text;
  final int price;
  final bool enabled;
  final VoidCallback onBuy;
  final String? done;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: Sea.row(0),
        child: Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: Sea.title, borderRadius: BorderRadius.circular(13)),
            child: leading,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15.5)),
              Text(text, style: const TextStyle(color: Sea.inkSoft, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 8),
          done != null ? _Done(done!) : PriceButton(price: price, onTap: enabled ? onBuy : null),
        ]),
      );
}

/// Avancée vers la légendaire garantie : une case par paquet acheté.
class _PityBar extends StatelessWidget {
  const _PityBar({required this.player});
  final Player player;

  @override
  Widget build(BuildContext context) {
    final left = player.packsBeforePity;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3C9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CardRarity.legendaire.color, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(left <= 1 ? tr('Légendaire garantie au prochain paquet !', 'Legendary guaranteed in the next pack!') : tr('Légendaire garantie dans $left paquets', 'Legendary guaranteed in $left packs'),
            textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7A5200), fontWeight: FontWeight.w900, fontSize: 14)),
        const SizedBox(height: 7),
        Row(children: [
          for (var i = 0; i < Player.pityPacks; i++)
            Expanded(
              child: Container(
                height: 9,
                margin: const EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(
                  color: i < player.packPity ? Sea.rare : const Color(0xFFF1E2B8),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _PackTile extends StatelessWidget {
  const _PackTile({required this.pack, required this.price, required this.enabled, required this.onBuy});
  final CardPack pack;
  final int price;
  final bool enabled;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final color = pack == CardPack.marins ? const Color(0xFF3C8FE0) : (pack.atLeast ?? CardRarity.commune).color;
    final (what, icon) = switch (pack) {
      CardPack.surprise => (tr('1 tirage', '1 draw'), Icons.style_rounded),
      CardPack.rare => (tr('Rare ou mieux', 'Rare or better'), Icons.star_rounded),
      CardPack.epique => (tr('Épique ou mieux', 'Epic or better'), Icons.diamond_rounded),
      CardPack.legendaire => (tr('Légendaire', 'Legendary'), Icons.workspace_premium_rounded),
      CardPack.marins => (tr('Marin rare ou mieux', 'Rare or better sailor'), Icons.anchor_rounded),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: BoxDecoration(
        color: Color.lerp(color, Colors.white, 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color, width: 2.5),
      ),
      child: Column(children: [
        SizedBox(width: 74, height: 92, child: CustomPaint(painter: _PackPainter(color), child: Center(child: Icon(icon, color: Colors.white, size: 36, shadows: const [Shadow(color: Color(0x990B2B3B), offset: Offset(0, 2), blurRadius: 3)])))),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(pack.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 15)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(what, style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w700, fontSize: 13)),
        ),
        const SizedBox(height: 8),
        const Spacer(),
        PriceButton(price: price, onTap: enabled ? onBuy : null),
      ]),
    );
  }
}

/// Un paquet scellé : bords dentelés en haut et en bas, reflet en diagonale.
class _PackPainter extends CustomPainter {
  const _PackPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const teeth = 9;
    final w = size.width / teeth;
    final path = Path()..moveTo(0, 5);
    for (var i = 0; i < teeth; i++) {
      path
        ..lineTo(w * (i + 0.5), 0)
        ..lineTo(w * (i + 1), 5);
    }
    path.lineTo(size.width, size.height - 5);
    for (var i = teeth; i > 0; i--) {
      path
        ..lineTo(w * (i - 0.5), size.height)
        ..lineTo(w * (i - 1), size.height - 5);
    }
    path.close();
    final dark = Color.lerp(color, const Color(0xFF0B2B3B), 0.45)!;
    canvas.drawPath(path.shift(const Offset(0, 3)), Paint()..color = const Color(0x33003250));
    canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(color, Colors.white, 0.3)!, color, dark])
              .createShader(Offset.zero & size));
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
        Path()
          ..moveTo(size.width * 0.12, size.height)
          ..lineTo(size.width * 0.62, 0)
          ..lineTo(size.width * 0.84, 0)
          ..lineTo(size.width * 0.34, size.height)
          ..close(),
        Paint()..color = const Color(0x33FFFFFF));
    final band = Paint()..color = dark.withValues(alpha: 0.55);
    canvas.drawRect(Rect.fromLTWH(0, 11, size.width, 3), band);
    canvas.drawRect(Rect.fromLTWH(0, size.height - 14, size.width, 3), band);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PackPainter old) => old.color != color;
}

class _BaitTile extends StatelessWidget {
  const _BaitTile({required this.bait, required this.price, required this.enabled, required this.onBuy, this.ready});
  final Bait bait;
  final int price;
  final bool enabled;
  final VoidCallback onBuy;
  final String? ready;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (bait) {
      Bait.shiny => (Icons.auto_awesome_rounded, const Color(0xFFF2A81D)),
      Bait.profond => (Icons.south_rounded, const Color(0xFF4A5FC1)),
      Bait.tresor => (Icons.inventory_2_rounded, const Color(0xFFB9772B)),
      Bait.duJour => (Icons.today_rounded, const Color(0xFFFF7A59)),
      Bait.experience => (Icons.school_rounded, const Color(0xFF3C8FE0)),
      Bait.boss => (Icons.dangerous_rounded, const Color(0xFFD64545)),
      Bait.oxygene => (Icons.air_rounded, const Color(0xFF20A9C3)),
      Bait.pile => (Icons.battery_charging_full_rounded, const Color(0xFF2FAE5E)),
    };
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: ready != null ? const Color(0xFFF0FBF3) : Sea.rowA,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ready != null ? const Color(0xFF7FD19B) : Sea.rowABorder, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
            child: Icon(icon, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(bait.label, style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.1)),
          ),
        ]),
        const SizedBox(height: 6),
        Text(bait.description, style: const TextStyle(color: Sea.inkSoft, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2)),
        const SizedBox(height: 8),
        const Spacer(),
        ready != null ? _Done(ready!) : PriceButton(price: price, onTap: enabled ? onBuy : null),
      ]),
    );
  }
}

/// Changeur : des écailles contre l'or du monde, au cours du moment.
class _Exchanger extends StatefulWidget {
  const _Exchanger({required this.player});
  final Player player;

  @override
  State<_Exchanger> createState() => _ExchangerState();
}

class _ExchangerState extends State<_Exchanger> {
  double _part = 0.25;
  bool _chart = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final rate = p.exchangerRateOf(p.world);
    final history = p.exchangerHistory[p.world.clamp(0, 3)];
    final sell = (p.scales * _part).floor();
    final gain = p.exchangeGain(sell);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE4F8F7), Color(0xFFFFFDF7)]),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Sea.border, width: 2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: history.length < 2 ? null : () => setState(() => _chart = !_chart),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('1', style: TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 3),
            const GameIcon('scale', size: 22),
            const Text('  =  ', style: TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 17)),
            Text(shortNumber((max(1.0, rate) * Player.exchangerBonus).round()), style: const TextStyle(color: Sea.ink, fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 3),
            const GameIcon('coin', size: 22),
            if (history.length >= 2) ...[
              const SizedBox(width: 10),
              Icon(_chart ? Icons.expand_less_rounded : Icons.show_chart_rounded, color: Sea.title, size: 22),
            ],
          ]),
        ),
        if (_chart) ...[
          const SizedBox(height: 10),
          SizedBox(height: 140, child: CustomPaint(painter: _RateHistoryPainter([for (final r in history) r * Player.exchangerBonus]))),
        ],
        const SizedBox(height: 12),
        Row(children: [
          for (final f in const [0.1, 0.25, 0.5, 1.0])
            Expanded(
              child: GestureDetector(
                onTap: () {
                  Feel.select();
                  setState(() => _part = f);
                },
                child: Container(
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _part == f ? Sea.title : Sea.cream,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _part == f ? Sea.title : Sea.border, width: 2),
                  ),
                  child: Text(f == 1 ? tr('Tout', 'All') : '${(f * 100).round()}$pct',
                      style: TextStyle(color: _part == f ? Colors.white : Sea.ink, fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('-${shortNumber(sell)}', style: const TextStyle(color: Sea.inkSoft, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(width: 4),
          const GameIcon('scale', size: 22),
          const SizedBox(width: 18),
          Text('+${shortNumber(gain)}', style: const TextStyle(color: Color(0xFF1E7A41), fontWeight: FontWeight.w900, fontSize: 20)),
          const SizedBox(width: 4),
          const GameIcon('coin', size: 26),
        ])),
        if (p.exchangerClosed) ...[
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.lock_rounded, color: Sea.coralShadow, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                  p.oaths.isNotEmpty
                      ? tr('Fermé pendant un défi d\'ascension.', 'Closed during an ascension challenge.')
                      : tr('Toutes les améliorations ne sont pas au niveau maximum.', 'Not all upgrades are at max level.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Sea.coralShadow, fontWeight: FontWeight.w800, fontSize: 14)),
            ),
          ]),
        ],
        const SizedBox(height: 12),
        RopeButton(
          label: tr('Changer', 'Exchange'),
          height: 48,
          fontSize: 18,
          color: sell > 0 && !p.exchangerClosed ? Sea.teal : const Color(0xFFAFC3C7),
          shadow: sell > 0 && !p.exchangerClosed ? Sea.tealShadow : const Color(0xFF8CA4A9),
          onTap: sell <= 0 || p.exchangerClosed
              ? null
              : () {
                  Feel.play(Sfx.pieces);
                  p.exchangeScalesForGold(sell);
                },
        ),
      ]),
    );
  }
}

class _RateHistoryPainter extends CustomPainter {
  _RateHistoryPainter(this.points);
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    const padL = 44.0, padR = 12.0, padT = 12.0, padB = 22.0;
    final cw = max(1.0, size.width - padL - padR);
    final ch = max(1.0, size.height - padT - padB);
    final minV = points.reduce(min);
    final maxV = points.reduce(max);
    final span = max(1.0, maxV - minV);

    final grid = Paint()
      ..color = const Color(0xFFE0ECEF)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = padT + ch * (i / 3);
      canvas.drawLine(Offset(padL, y), Offset(padL + cw, y), grid);
      final val = maxV - span * (i / 3);
      final tp = TextPainter(
        text: TextSpan(
          text: shortNumber(val.round()),
          style: const TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(padL - tp.width - 6, y - tp.height / 2));
    }

    final axis = Paint()
      ..color = const Color(0xFF8FA8B2)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(padL, padT), Offset(padL, padT + ch), axis);
    canvas.drawLine(Offset(padL, padT + ch), Offset(padL + cw, padT + ch), axis);

    final line = Paint()
      ..color = Sea.teal
      ..strokeWidth = 2.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final dot = Paint()..color = Sea.coral;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1 ? padL + cw / 2 : padL + cw * (i / (points.length - 1));
      final y = padT + ch - ((points[i] - minV) / span) * ch;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 3.0, dot);
    }
    canvas.drawPath(path, line);

    // Repères axe X (numéros de changement, jamais de dates)
    for (final i in {0, points.length - 1}) {
      final x = points.length == 1 ? padL + cw / 2 : padL + cw * (i / (points.length - 1));
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, padT + ch + 4));
    }
  }

  @override
  bool shouldRepaint(covariant _RateHistoryPainter old) => old.points != points;
}

