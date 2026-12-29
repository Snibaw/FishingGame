import 'dart:math';

import '../lang.dart';
import 'cards.dart';

/// La route des récompenses : une récompense tous les quelques niveaux, gagnée une seule fois.
/// Elle suit le plus haut niveau jamais atteint, ascensions comprises. On équilibre ici.
enum RoadGift {
  gold,
  scales,
  pearls,
  nacre,
  bait,
  boat,

  /// Ce qui s'ouvre une par une : un choix ou une surprise attend le joueur.
  draw,
  duplicate,
  sailor,
  chest;

  bool get opens => index >= draw.index;
}

class RoadReward {
  const RoadReward(this.gift, {this.amount = 1, this.min = CardRarity.commune, this.scales = 0, this.pearls = 0, this.nacre = 0, this.sunken = false});
  final RoadGift gift;

  /// Or et écailles : en « meilleures plongées » du cycle. Perles : le nombre. Appât : les plongées.
  final double amount;

  /// Rareté garantie de la carte (tirage ou grand coffre).
  final CardRarity min;

  /// Grand coffre : écailles (en plongées) et perles en plus de l'or.
  final double scales;
  final int pearls;

  /// Nacre noire : au moins ce nombre, sinon [amount] (coffre englouti : un dixième) du record détenu.
  final int nacre;

  /// Coffre à l'entrée d'un monde englouti.
  final bool sunken;

  /// Icône dessinée (assets/ui/icons).
  String get icon => switch (gift) {
        RoadGift.gold => 'coin',
        RoadGift.scales => 'scale',
        RoadGift.pearls => 'pearl',
        RoadGift.nacre => 'black_nacre',
        RoadGift.bait => 'shop',
        RoadGift.boat || RoadGift.sailor => 'port',
        RoadGift.draw || RoadGift.duplicate => 'card',
        RoadGift.chest => 'chest',
      };
}

/// Les décors traversés par la route.
enum RoadRegion {
  crique(Tr('La crique', 'The Cove'), 1, 0),
  large(Tr('Le large', 'The Open Sea'), 25, 0),
  prehistoire(Tr('La mer préhistorique', 'The Prehistoric Sea'), 50, 1),
  volcans(Tr('Les mers volcaniques', 'The Volcanic Seas'), 100, 2),
  astral(Tr('La mer astrale', 'The Astral Sea'), 250, 3),

  // Les mondes engloutis s'ouvrent au nombre d'ascensions du bathyscaphe (15, 20, 25, 30) :
  // [from] est le niveau de la dernière ascension à faire pour y arriver.
  englouti1(Tr('Monde englouti 1', 'Sunken World 1'), 1075, 0, sunken: true),
  englouti2(Tr('Monde englouti 2', 'Sunken World 2'), 1925, 1, sunken: true),
  englouti3(Tr('Monde englouti 3', 'Sunken World 3'), 3025, 2, sunken: true),
  englouti4(Tr('Monde englouti 4', 'Sunken World 4'), 4375, 3, sunken: true);

  const RoadRegion(this._label, this.from, this.world, {this.sunken = false});
  final Tr _label;
  String get label => _label.text;

  /// Premier niveau de la région.
  final int from;

  /// Monde qui s'ouvre à ce niveau (0 : aucun).
  final int world;

  /// Les grands fonds de [world], sous 2000 m.
  final bool sunken;

  static RoadRegion at(int level) => values.lastWhere((r) => level >= r.from, orElse: () => crique);
}

/// Niveau demandé pour l'ascension numéro [asc] + 1 : 25, 35, 55, 85…
int ascensionLevelAt(int asc) => 25 + 5 * asc * (asc + 1);

const _early = <int, List<RoadReward>>{
  5: [RoadReward(RoadGift.gold, amount: 2)],
  8: [RoadReward(RoadGift.scales, amount: 1)],
  12: [RoadReward(RoadGift.bait, amount: 3)],
  15: [RoadReward(RoadGift.boat)],
  17: [RoadReward(RoadGift.duplicate)],
  22: [RoadReward(RoadGift.scales, amount: 2)],
  25: [RoadReward(RoadGift.chest, amount: 3, scales: 2)],
  30: [RoadReward(RoadGift.gold, amount: 3)],
  35: [RoadReward(RoadGift.sailor)],
  45: [RoadReward(RoadGift.duplicate)],
  50: [RoadReward(RoadGift.chest, amount: 4, pearls: 150, min: CardRarity.rare)],
};

/// Un tirage garanti à 10, 20 et 30 niveaux au-dessus de chaque seuil d'ascension :
/// dépasser le minimum demandé finit toujours par payer.
CardRarity? _overshoot(int level) {
  CardRarity? best;
  for (var a = 0; ascensionLevelAt(a) < level; a++) {
    final r = switch (level - ascensionLevelAt(a)) {
      10 => CardRarity.rare,
      20 => CardRarity.epique,
      30 => CardRarity.legendaire,
      _ => null,
    };
    if (r != null && (best == null || r.index > best.index)) best = r;
  }
  return best;
}

const _cycle = [RoadGift.gold, RoadGift.duplicate, RoadGift.scales, RoadGift.draw];

final _cache = <int, List<RoadReward>>{};

/// Récompenses gagnées une seule fois à ce niveau (vide : rien de spécial).
/// Les tirages de [cardMilestones], eux, reviennent à chaque ascension : ils ne sont pas ici.
List<RoadReward> roadRewardsAt(int level) => _cache[level] ??= _rewards(level);

/// Niveaux des grands coffres : espacés de manière exponentielle après le début.
int _roundChestStep(double raw) {
  if (raw < 100) return ((raw / 50).round() * 50).clamp(50, 100);
  if (raw < 500) return (raw / 50).round() * 50;
  if (raw < 2000) return (raw / 100).round() * 100;
  return (raw / 500).round() * 500;
}

bool _isBigChestLevel(int level) {
  if (level <= 50) return false;
  var cur = 100;
  var step = 100.0;
  while (cur < level) {
    final inc = _roundChestStep(step);
    cur += inc;
    step *= 1.5;
  }
  return cur == level;
}

List<RoadReward> _rewards(int level) {
  if (level < 1) return const [];
  final out = <RoadReward>[...?_early[level]];
  // Passé ce niveau, les multiplicateurs sont tels qu'on ramasse des centaines de récompenses d'un coup : les coffres
  // et les perles de la route y sont plus petits.
  final late = level > 1000;
  if (level > 50) {
    if (_isBigChestLevel(level)) {
      final int pearls = 150 + 50 * min(17, level ~/ 50);
      out.add(RoadReward(RoadGift.chest,
          amount: late ? 2 : 5, scales: late ? 1 : 3, pearls: late ? pearls ~/ 3 : pearls, min: level % 500 == 0 ? CardRarity.legendaire : CardRarity.epique));
    } else if (level <= 250 && level % 10 == 0) {
      final k = (level ~/ 10) % 5;
      out.add(_small(_cycle[k == 0 ? 0 : k - 1]));
    } else if (level > 250 && level <= 1000 && level % 25 == 0) {
      out.add(_small(_cycle[(level ~/ 25) % 4]));
    }
  }
  // Mondes engloutis : un coffre spécial à l'entrée, puis de la nacre noire entre les grands coffres.
  final region = RoadRegion.at(level);
  if (region.sunken) {
    final nacre = const [40, 80, 160, 300][region.world];
    if (level == region.from) {
      out.add(RoadReward(RoadGift.chest, amount: 10, scales: 6, pearls: 1000 + 500 * region.world, nacre: nacre, min: CardRarity.legendaire, sunken: true));
    } else if (level % 50 == 25) {
      out.add(RoadReward(RoadGift.nacre, amount: 0.02, nacre: nacre ~/ 4));
    }
  }
  if (_overshoot(level) case final r?) out.add(RoadReward(RoadGift.draw, min: r));
  if (level > 25 && level % 5 == 0) out.add(RoadReward(RoadGift.pearls, amount: late ? 25 : 75));
  return List.unmodifiable(out);
}

RoadReward _small(RoadGift g) => switch (g) {
      RoadGift.gold || RoadGift.scales => RoadReward(g, amount: 3),
      RoadGift.draw => const RoadReward(RoadGift.draw, min: CardRarity.rare),
      _ => RoadReward(g),
    };

/// Ce niveau a sa place sur la route.
bool onRoad(int level) => roadRewardsAt(level).isNotEmpty || cardMilestones.contains(level);

/// Prochain grand coffre au-dessus de ce niveau.
int nextBigChest(int level) {
  if (level < 25) return 25;
  if (level < 50) return 50;
  var cur = 100;
  var step = 100.0;
  while (cur <= level) {
    cur += _roundChestStep(step);
    step *= 1.5;
  }
  // Prend en compte les coffres spéciaux d'entrée des mondes engloutis s'ils tombent avant.
  for (final r in RoadRegion.values) {
    if (r.sunken && r.from > level && r.from < cur) return r.from;
  }
  return cur;
}
