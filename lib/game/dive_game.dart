import 'dart:math';
import 'dart:ui';
import 'dart:typed_data';

import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, FontWeight, Shadow;
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart' show kDebugMode, visibleForTesting;
import 'package:material_ui/material_ui.dart' show Icons, IconData;

import '../lang.dart';
import '../state/crash_report.dart';
import '../ui/anims.dart' show wob, seg;
import 'feel.dart';

import '../data/abordage.dart';
import '../data/boss_stars.dart';
import '../data/boss_voices.dart';
import '../data/bubble.dart';
import '../data/cards.dart';
import '../data/crew.dart';
import '../data/daily.dart';
import '../data/species.dart';
import '../data/upgrades.dart';
import '../data/variants.dart';
import '../data/zones.dart';
import 'boat_painter.dart';
import 'fish_painter.dart';
import 'hook_painter.dart';
import 'scenery.dart';
import 'sprites.dart';
import 'trail_painter.dart';
import 'zone_decor.dart';
import 'live_delta.dart';

part 'apex_rage.dart';
part 'boss_brief.dart';
part 'boss_intro.dart';
part 'rumble_intro.dart';
part 'boss_landing.dart';
part 'landing.dart';
part 'prize.dart';
part 'dive_resume.dart';
part 'bubble_scene.dart';
part 'titan_net.dart';
part 'boosts.dart';
part 'boss_fight.dart';
part 'prehistoric_fights.dart';
part 'sea_fights.dart';
part 'chase_fights.dart';
part 'encounters.dart';
part 'sea_tutos.dart';
part 'volcanic_fights.dart';
part 'final_fights.dart';
part 'forge_fights.dart';
part 'star_fights.dart';
part 'astral_fights.dart';
part 'skeleton_fight.dart';
part 'live_view.dart';
part 'team_dive.dart';

/// Pixels par mètre de profondeur.
const double ppm = 22;

/// Taille des poissons à l'écran par rapport aux longueurs des tables d'espèces.
/// Des petits poissons donnent l'impression d'une eau vaste.
const double fishScale = 0.45;

/// Les poissons nagent sur une zone plus large que l'écran : ils sortent du champ et y reviennent.
const double roamOutside = 0.45;

/// Secondes de descente avant le premier poisson, le temps de comprendre les commandes.
const double calmStart = 1.0;

/// Mètres d'eau libre en plus quand on part de la surface.
const double startMargin = 2.0;

/// Rebond de l'hameçon quand il touche le corps d'un poisson : vitesse vers le haut (px/s)
/// et secondes d'air perdues.
const double bounceSpeed = 260;
const double bounceTimeCost = 0.4;

/// Frein : vitesse de descente quand le doigt est levé.
const double brakeFactor = 0.4;

/// Bonus d'esquive : chaque poisson frôlé sans le toucher augmente le butin (×1,05, ×1,10…).
/// Toucher un poisson en fait perdre la moitié.
double dodgeMaxMult = 3;

/// Style du combat final, selon la rareté du poisson.
enum ReelStyle {
  simple(Tr('Ça mord ! Ferre-le !', 'A bite! Reel it in!')),
  nerveux(Tr('Il est nerveux !', 'It\'s a nervous one!')),
  lent(Tr('Lent, mais il ne lâche rien !', 'Slow, but it won\'t let go!')),
  saccades(Tr('Il tire par saccades !', 'It pulls in jerks!')),
  feinte(Tr('Attention, il feinte !', 'Careful, it feints!')),
  legende(Tr('Combat de légende !', 'A legendary fight!'));

  const ReelStyle(this._intro);
  final Tr _intro;
  String get intro => _intro.text;

  /// Chaque espèce a son caractère (table `reelTraits`) ; légendaires et boss livrent un combat de légende.
  static ReelStyle of(Species s) {
    if (s.boss || s.rarity == Rarity.legendaire) return legende;
    final t = reelTraits[s.id];
    return t == null ? simple : ReelStyle.values.byName(t);
  }
}

/// Icône du bouton de chaque pouvoir (constantes, pour que la police d'icônes les garde).
/// Le dessin de chaque pouvoir, dans assets/ui/icons.
const Map<String, String> powerArt = {
  'bulle_air': 'p_bulle_air', 'coup_filet': 'p_coup_filet', 'hamecon_collant': 'p_hamecon_collant', 'gros_hamecon': 'p_gros_hamecon',
  'sonar_flash': 'p_sonar_flash', 'bouclier': 'p_bouclier', 'souffle_profond': 'p_souffle_profond', 'repulsif': 'p_repulsif',
  'grappin': 'p_grappin', 'onde_choc': 'p_onde_choc', 'remontee': 'p_remontee', 'turbo': 'p_turbo', 'ralenti': 'p_ralenti',
  'leurre': 'p_leurre', 'gel': 'p_gel', 'appat_dore': 'p_appat_dore', 'pilote_auto': 'pilote_auto', 'jumeau': 'jumeau',
  'banc_or': 'banc_or', 'coup_de_plomb': 'coup_de_plomb', titanNetId: 'p_filet_titan', 'eclat_inedit': 'variante',
};

const Map<String, IconData> powerIcons = {
  'coup_de_plomb': Icons.arrow_downward_rounded,
  'gros_hamecon': Icons.phishing_rounded,
  'turbo': Icons.bolt_rounded,
  'ralenti': Icons.hourglass_bottom_rounded,
  'pilote_auto': Icons.autorenew_rounded,
  'bulle_air': Icons.air_rounded,
  'repulsif': Icons.waves_rounded,
  'leurre': Icons.lightbulb_rounded,
  'bouclier': Icons.shield_rounded,
  'coup_filet': Icons.grid_on_rounded,
  'sonar_flash': Icons.radar_rounded,
  'hamecon_collant': Icons.adjust_rounded,
  'souffle_profond': Icons.bubble_chart_rounded,
  'grappin': Icons.anchor_rounded,
  'onde_choc': Icons.flare_rounded,
  'remontee': Icons.north_rounded,
  'gel': Icons.ac_unit_rounded,
  'appat_dore': Icons.star_rounded,
  'eclat_inedit': Icons.auto_awesome_rounded,
  'jumeau': Icons.content_copy_rounded,
  'banc_or': Icons.auto_awesome_rounded,
  titanNetId: Icons.grid_4x4_rounded,
};

/// Un pouvoir emporté en plongée : ses utilisations, sa durée qui s'écoule et son délai avant la suivante.
class PowerSlot {
  PowerSlot(this.id, this.level, this.uses, this.delay);
  final String id;
  final int level;
  int uses;
  final double delay;
  double timer = 0, timerMax = 1, cooldown = 0;
  CardDef get card => cardById(id)!;
  double get value => card.vAt(level);
  bool get ready => uses > 0 && timer <= 0 && cooldown <= 0;
}

enum DivePhase { descending, reeling, ascending, done }

/// Poisson de l'écran d'accueil transmis à la plongée (position à l'écran, en pixels).
class IntroFish {
  const IntroFish(this.s, this.x, this.y, this.dir, this.len, this.speed);
  final Species s;
  final double x, y, dir, len, speed;
}

/// Un poisson ferré pendant la plongée.
/// Jumeau sur un boss : multiplicateurs d'or et d'XP selon le niveau de la carte.
double twinBossGold(int lv) => const [2.0, 2.3, 2.4, 2.5, 2.5][lv.clamp(1, 5) - 1];
/// Boss errant : tout son butin est multiplié.
const double wandererLoot = 50;
double twinBossXp(int lv) => const [2.0, 2.3, 2.3, 2.5, 2.5][lv.clamp(1, 5) - 1];

class HookedFish {
  const HookedFish(this.species, this.variant, this.mutation, [this.mult = 1, double? xpMult]) : _xpMult = xpMult;
  final Species species;

  /// Multiplicateur d'esquive au moment où il a été accroché.
  final double mult;

  /// Multiplicateur d'XP, s'il diffère de celui de l'or (Jumeau sur un boss).
  final double? _xpMult;
  double get xpMult => _xpMult ?? mult;
  final Variant variant;
  final Mutation mutation;
}

/// Un coffre ou une bouteille ramassé pendant la plongée.
class ChestFound {
  const ChestFound(this.tier, this.depth);
  final ChestTier tier;
  final double depth;
}

/// Résultat d'une plongée : les poissons ferrés (souvent un seul, parfois aucun) et les coffres.
class DiveOutcome {
  const DiveOutcome(
      {this.catches = const [],
      this.chests = const [],
      required this.maxDepth,
      this.chestsLost = 0,
      this.perfectDodges = 0,
      this.perfect,
      this.together = false,
      this.team = 1,
      this.schools = 0,
      this.lootMult = 1,
      this.bestCombo = 0,
      this.tensionTaught = false,
      this.bossTaught = false,
      this.harpoonTaught = false,
      this.brakeTaught = false,
      this.starTaught = false,
      this.predatorTaught = false,
      this.bossTutosTaught = const {},
      this.sharkAte = false,
      this.bubble = -1,
      this.doubled = false,
      this.firstBoss,
      this.chestBonus = 1,
      this.wandererCaught = false,
      this.seaBest = 0,
      this.boss});

  /// Mer fixe : ce que vaut la plus belle prise possible (voir [rarePoints]).
  final int seaBest;

  /// Le combat de boss de la plongée, gagné ou perdu (jamais celui d'un boss errant).
  final BossResult? boss;

  /// Le boss errant de la plongée a été ramené.
  final bool wandererCaught;

  /// Tutoriels des mécaniques de boss découverts pendant cette plongée.
  final Set<String> bossTutosTaught;

  /// Le requin géant a gobé l'hameçon à 1200 m (pas de coque renforcée).
  final bool sharkAte;

  /// Coup de filet : bonus d'or sur les coffres de la plongée.
  final double chestBonus;

  /// L'étoile des variantes nouvelles a été expliquée pendant cette plongée.
  final bool starTaught;

  /// Le tuto d'esquive des prédateurs du monde 2 a été montré.
  final bool predatorTaught;

  /// Le tuto du combat de boss a été montré pendant cette plongée.
  final bool bossTaught;

  /// Le harpon a été expliqué pendant cette plongée.
  final bool harpoonTaught;

  /// Le frein à deux doigts a été expliqué pendant cette plongée.
  final bool brakeTaught;
  final double lootMult;

  /// La jauge de tension a été expliquée pendant cette plongée.
  final bool tensionTaught;

  /// Plus longue série de poissons frôlés sans en toucher.
  final int bestCombo;

  /// Poissons frôlés sans les toucher, et multiplicateur de butin (or et XP) qu'ils donnent.
  final int perfectDodges;

  /// Le ferrage de la plongée était parfait (null : rien à ferrer).
  final bool? perfect;

  /// Quelqu'un a plongé avec moi.
  final bool together;

  /// Joueurs de la plongée, moi compris : la récompense en est multipliée d'autant.
  final int team;

  /// Bancs traversés sans rien toucher.
  final int schools;
  final List<HookedFish> catches;

  /// Coffres gardés (on ne les garde que si on a ferré un poisson).
  final List<ChestFound> chests;

  /// Coffres perdus faute de poisson.
  final int chestsLost;
  final double maxDepth;

  /// Rang de la bulle qui multiplie toute la pêche (-1 : pas de boss ramené).
  final int bubble;

  /// Quitte ou double réussi : le deuxième boss est remonté.
  final bool doubled;

  /// Quitte ou double : le combat du premier boss ([boss] est alors celui du second).
  final BossResult? firstBoss;
}

class Chest {
  Chest(this.tier, this.x, this.y);
  final ChestTier tier;
  double x, y;
  bool taken = false;
  double bob = 0;

  /// Décroché de l'hameçon (remontée sans poisson) : il retombe au fond.
  bool dropped = false;
  double vy = 0, spin = 0;
  double pullAge = 0;
}

class SwimmingFish {
  SwimmingFish(this.s, this.x, this.y, this.dir, this.speed, this.len,
      {this.variant = Variant.normal, this.mutation = Mutation.aucune});

  Species s;
  int uid = ++_liveIds;
  Variant variant;

  /// Pouvoir « Jumeau » : ramené en double.
  /// Niveau du Jumeau posé sur ce poisson (0 : aucun).
  int twin = 0;
  Mutation mutation;

  // --- Mer préhistorique ---
  /// Prédateur en colère : il fonce en ligne droite sur l'hameçon pour manger une prise ([calm] : Trêve).
  bool angry = false, calm = false;
  double windup = 0, charge = 0, chargeCd = 0;
  double chargeVx = 0, chargeVy = 0;

  /// Coups de harpon d'os restants avant de pouvoir l'accrocher (0 = pas de carapace).
  int shell = 0;
  double crack = 0;

  /// Ammonite rentrée dans sa coquille (secondes restantes).
  double closedT = 0;

  /// L'hameçon n'est pas encore ressorti depuis son coup sur la carapace : un contact ne vaut qu'un coup.
  bool tapping = false;

  /// Cocon : progression de l'évolution (null = pas de cocon).
  double? cocoon;

  /// Petit poisson porté par le géant plateforme.
  SwimmingFish? carrier;
  double rideDx = 0;

  /// Attiré par l'écho d'une carapace percée.
  double lureT = 0, lureX = 0, lureY = 0;
  double x, y, dir, speed, len;

  /// Rareté annoncée par un éclat de lumière quand elle entre dans le champ.
  bool get isAnnounced => !mount && (variant.announced || s.rarity == Rarity.legendaire);
  bool announceDone = false, wantedDone = false;

  /// Géant à chevaucher : il ne s'accroche pas, on s'accroche à lui.
  bool mount = false;

  /// Boss errant : il rôde loin de son repaire et vaut beaucoup plus.
  bool wanderer = false;

  /// Caché dans un nuage de cendre : il n'en sort pas (centre du nuage).
  double? ashX;

  /// Multiplicateur d'esquive gagné au moment où il est accroché.
  double mult = 1;

  /// Assez précieux pour briller dans le noir et apparaître au sonar.
  bool get precious => s.rarity.index >= Rarity.rare.index || variant != Variant.normal || mutation != Mutation.aucune;
  Color get sparkleColor => variant != Variant.normal ? variant.color : s.rarity.color;
  double wobble = 0;
  double turnTimer = 1;
  double fleeTimer = 0;

  /// Combo d'esquive : l'hameçon est passé tout près (frôlé), ou l'a touché.
  bool grazed = false, touched = false, comboCounted = false;

  /// Le banc ou l'escorte dont il fait partie.
  Swarm? swarm;

  /// Remet à zéro un poisson recyclé depuis le pool.
  void reset(Species s, double x, double y, double dir, double speed, double len,
      {Variant variant = Variant.normal, Mutation mutation = Mutation.aucune}) {
    uid = ++_liveIds;
    this.s = s;
    this.x = x;
    this.y = y;
    this.dir = dir;
    this.speed = speed;
    this.len = len;
    this.variant = variant;
    this.mutation = mutation;
    wanderer = false;
    mount = false;
    ashX = null;
    twin = 0;
    angry = false;
    calm = false;
    windup = 0;
    charge = 0;
    chargeCd = 0;
    chargeVx = 0;
    chargeVy = 0;
    shell = 0;
    crack = 0;
    closedT = 0;
    tapping = false;
    cocoon = null;
    carrier = null;
    rideDx = 0;
    lureT = 0;
    lureX = 0;
    lureY = 0;
    announceDone = false;
    wantedDone = false;
    mult = 1;
    wobble = 0;
    turnTimer = 1;
    fleeTimer = 0;
    grazed = false;
    touched = false;
    comboCounted = false;
    swarm = null;
  }

  double get h => len * fishHeightRatio(s);
  Offset get mouth {
    final m = fishMouthOffset(s, len);
    return Offset(x + dir * m.dx, y + m.dy);
  }

  bool bodyContains(double px, double py) {
    final dx = (px - x) / (len * 0.48);
    final dy = (py - y) / (h * 0.5);
    return dx * dx + dy * dy < 1;
  }

  /// Pieuvre d'éclipse (monde 4) : le haut des tentacules accroche, jamais la tête (Romain, 27/12).
  /// Venu du dessus à côté de la tête, l'hameçon est pris avant de pouvoir cogner le corps.
  bool tentacleTop(double px, double py, double r) {
    if ((s.spriteId ?? s.id) != 'pieuvre_ombre') return false;
    final dx = (px - x) / (len * 0.48 + r);
    final dy = (py - y) / (h * 0.5 + r);
    if (py - y > h * 0.2 || dx * dx + dy * dy >= 1) return false;
    // La tête et sa couronne, en fractions du dessin tourné vers la droite.
    final u = ((px - x) * dir / len + 0.5 - 0.33) / 0.31;
    final v = ((py - y) / h + 0.5 - 0.28) / 0.29;
    return u * u + v * v > 1;
  }
}

/// La scène de plongée. Toute la logique et le dessin sont ici ; le widget lui transmet le doigt.
class DiveGame extends FlameGame {
  DiveGame(
      {required this.stats, required this.onEnd, this.tutorial = false, this.reelTutorial = false, this.intro = const [], this.lively = false, this.prologueEnd, this.fixedSea = false, int? seed})
      : rng = Random(seed),
        _seaSeed = seed;

  /// Poissons visibles sur l'écran d'accueil au moment de plonger : on les retrouve à la même place.
  final List<IntroFish> intro;

  final DiveStats stats;

  /// Prologue : un combat d'aperçu contre un monstre, qu'on ne peut pas perdre. Appelé quand la ligne va casser.
  final void Function()? prologueEnd;

  /// Durée de la ligne qui casse et de la fuite du monstre, après [prologueEnd].
  static const prologueSnapTime = _BossFight.snapTime;
  bool _prologueOver = false;

  /// Bancs à traverser et rencontres à choix pendant la descente.
  final bool lively;
  final int? _seaSeed;
  late final DiveEncounters encounters = DiveEncounters(this, (_seaSeed ?? Random().nextInt(1 << 30)) + 7919);

  /// Premières plongées : bulles d'aide pour apprendre les commandes.
  final bool tutorial;

  /// Tutoriel du mini-jeu de ferrage (tant que le joueur n'a jamais rien attrapé) :
  /// le combat attend, un doigt montre le geste, et tout démarre quand le joueur touche l'écran.
  final bool reelTutorial;
  bool _reelTuto = false, _reelTutoDone = false, _reelTutoNeedLift = false;

  /// Tuto de départ : un doigt glisse à gauche et à droite sous l'hameçon, jusqu'à ce que le joueur le fasse.
  late bool _swipeTuto = tutorial;
  double _swipeMoved = 0;
  double _reelTutoTime = 0;
  final void Function(DiveOutcome) onEnd;
  Random rng;

  /// L'Abordage : la même mer pour tous, quoi que fasse le joueur. Chaque apparition a son propre tirage, et rien
  /// d'extérieur (boost, bulle d'air d'un ami) ne s'ajoute. Demande un [seed].
  final bool fixedSea;
  double _seaStart = 0;
  int _slot = 0;

  /// Ordre des apparitions à l'arrière-plan, propre à chaque plongée. Tiré à part pour ne pas toucher à [rng].
  final int _sceneSeed = Random().nextInt(1 << 30);

  DivePhase phase = DivePhase.descending;

  /// Le direct : ce qui est reçu quand on regarde la plongée d'un autre (null en jouant).
  _LiveFeed? _feed;
  bool get spectating => _feed != null;

  /// Direct, côté plongeur : ce qui a déjà été dit, et l'horloge des routes.
  final LiveEncoder _encoder = LiveEncoder();
  final Stopwatch _liveClock = Stopwatch()..start();

  /// Direct, côté spectateur : mon doigt (part de largeur, null s'il est levé), et ce que le sonar du plongeur marque.
  double? localFinger;

  /// À plusieurs : où le groupe tire l'hameçon en ce moment (pixels vers la droite), lissé pour sa flèche.
  double _pull = 0;
  int liveSonar = 0;
  final Set<int> liveNew = {}, liveStar = {}, liveWanted = {};

  /// Numéro de cette plongée pour les spectateurs, et le doigt posé, qu'ils voient pendant un boss.
  final int _liveId = Random().nextInt(1 << 30);

  /// La bulle d'air d'un ami est déjà arrivée ; les secondes qui attendent la fin d'un ferrage ou d'un combat.
  bool friendBubbleUsed = false;
  double _friendAir = 0;
  final Set<String> _cheeredBy = {};
  Offset? _touch;

  /// Plongée à plusieurs : les invités chez l'hôte ; chez l'invité, son jeu de combat ([helper]).
  final Map<String, Helper> helpers = {};
  bool helper = false;

  /// Le combat se joue à plusieurs : toucher à côté ne compte pas.
  bool sharedFight = false;

  /// Le joueur dont le combat reçoit le doigt en ce moment (pour les gestes que plusieurs font à la fois).
  String fightWho = '';
  final _share = _FightShare();

  /// Le hasard des combats, à part : le même chez l'hôte et ses invités.
  Random fightRng = Random();

  /// Les doigts des autres, à dessiner (pendant la descente).
  List<(String, Offset)> marks = const [];

  /// Le groupe, l'hôte d'abord (il donne la couleur de chacun), et mon pseudo dedans.
  List<String> team = const [];
  String myName = '';

  /// Chez l'invité : les pouvoirs de l'hôte, qu'il peut déclencher.
  List<PowerSlot> remotePowers = const [];
  bool _ready = false;
  bool _ended = false;

  // Hameçon (coordonnées du monde : y = profondeur en pixels).
  double hookX = 0, hookY = 0, hookVx = 0, targetX = 0;
  double timeLeft = 0, maxDepthPx = 0;
  double bumpTimer = 0, bumpFlash = 0, bounceVy = 0, bounceVx = 0;
  bool finger = false;
  double camY = 0;
  double clock = 0;

  /// Élan, courants, lave, trous noirs… : tout ce qui fait descendre plus vite.
  late final DiveBoosts boosts = DiveBoosts(this);
  bool get _bossOn => _boss != null;

  /// Combat de boss : ni fil ni hameçon dans sa gueule, le seul est celui qui vient le prendre si on gagne (Romain,
  /// 26/12). Il reste là où le doigt le guide pour esquiver.
  bool get _hookAway =>
      _boss is _BossFight || (_boss != null && _boss is! _ArenaFight && _boss is! _AstralEclipseFight && (hooked?.s.boss ?? false));

  final List<SwimmingFish> fishes = [];
  final List<HazardObj> hazards = [];
  Zone zone = Zone.lagon;

  /// Monde de la plongée (0 = la mer, 1 = la mer préhistorique).
  int get realm => stats.world;
  bool get prehistoric => realm == 1;
  final Set<String> _bossSpawned = {};
  double stunTimer = 0;
  bool _wandererDone = false;

  /// Boss errant : temps depuis le début de l'alerte (-1 : pas d'alerte), et le squelette qui arrive sur l'hameçon.
  double _alertT = -1, _alertBeat = 0;
  SwimmingFish? _skeleton;
  Offset _skeletonFrom = Offset.zero;
  static const _alertTime = 3.0, _arrival = 1.5;

  /// L'alerte se déclenche ces quelques mètres avant sa profondeur.
  static const _alertLead = 25.0;

  /// Le boss errant arrive bientôt : plus rien de neuf n'est posé sur le chemin, pour ne pas le retarder.
  bool get _alertDue =>
      stats.wandererId != null && !_wandererDone && _doubling == null && (hookY + size.y * 1.35) / ppm >= stats.wandererDepth - _alertLead;

  void _startAlert() {
    _wandererDone = true;
    _alertT = 0;
    _alertBeat = 0;
    _skeleton = null;
    bannerTime = 0;
    stunTimer = 0;
    CrashReport.event('alerte boss errant (${(hookY / ppm).round()} m)');
    Feel.play(Sfx.legendaire);
    Feel.heavy();
  }

  /// Pendant l'alerte : l'air, les dangers et les pouvoirs attendent, les poissons fuient, puis il arrive et mord.
  void _updateAlert(double dt) {
    _alertT += dt;
    hookX += (aim - hookX) * min(1.0, dt * 10);
    hookY += stats.descentSpeed * ppm * 0.3 * dt;
    maxDepthPx = max(maxDepthPx, hookY);
    camY = hookY - size.y * 0.36;
    _prevDepth = hookY / ppm;
    if ((_alertBeat -= dt) <= 0 && _alertT < _alertTime) {
      _alertBeat = 0.6;
      Feel.medium();
    }
    for (final f in fishes) {
      if (f == _skeleton || caughtFish.contains(f)) continue;
      f.x += f.dir * (f.speed + 80) * 3 * dt;
      f.wobble += dt * 20;
    }
    if (_alertT < _alertTime) return;
    var f = _skeleton;
    if (f == null) {
      final ref = stats.wandererId;
      final s = ref == null ? skeletonBoss : skeletonLike(speciesById(ref));
      f = _skeleton = SwimmingFish(s, -size.x, hookY, 1, s.speed, size.x * 1.15)..wanderer = true;
      _skeletonFrom = Offset(-size.x * 0.7, size.y * 0.3);
      fishes.add(f);
      Feel.cry(bossCry(s));
      Feel.heavy();
    }
    final k = Curves.easeInCubic.transform(((_alertT - _alertTime) / _arrival).clamp(0.0, 1.0));
    final mouth = fishMouthOffset(f.s, f.len);
    final to = Offset(hookX - mouth.dx, hookY - mouth.dy);
    f.x = to.dx + (_skeletonFrom.dx - to.dx) * (1 - k);
    f.y = to.dy + _skeletonFrom.dy * (1 - k);
    f.wobble += dt * 9;
    if (_alertT < _alertTime + _arrival) return;
    _alertT = -1;
    _skeleton = null;
    _hookFish(f);
  }

  /// L'alerte plein écran : bandes rayées, voile rouge qui bat, et l'annonce.
  void _drawAlert(Canvas canvas, double w, double h) {
    final t = _alertT;
    final fade = min(1.0, t * 4) * (1 - ((t - _alertTime) / 0.4).clamp(0.0, 1.0));
    if (fade <= 0) return;
    final beat = Feel.calmEffects ? 0.5 : (sin(t * 10) + 1) / 2;
    canvas.drawRect(
        Offset.zero & Size(w, h),
        Paint()
          ..shader = Gradient.radial(Offset(w / 2, h / 2), h * 0.62,
              [const Color(0x00B00020), Color.fromRGBO(190, 0, 30, (0.25 + 0.4 * beat) * fade)], const [0.35, 1]));
    final mid = h * 0.24;
    canvas.drawRect(Rect.fromLTWH(0, mid - 70, w, 140), Paint()..color = Color.fromRGBO(20, 0, 4, 0.82 * fade));
    for (final (y, way) in [(mid - 88, 1.0), (mid + 70, -1.0)]) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, y, w, 18));
      canvas.drawRect(Rect.fromLTWH(0, y, w, 18), Paint()..color = Color.fromRGBO(20, 10, 10, fade));
      final slide = (t * 60 * way) % 36;
      for (var x = -54.0 + slide; x < w + 36; x += 36) {
        canvas.drawPath(
            Path()
              ..moveTo(x, y + 18)
              ..lineTo(x + 18, y)
              ..lineTo(x + 36, y)
              ..lineTo(x + 18, y + 18)
              ..close(),
            Paint()..color = Color.fromRGBO(255, 193, 7, fade));
      }
      canvas.restore();
    }
    // Couleurs fixes : chaque nuance serait un nouveau texte à mettre en page.
    if (fade < 0.5) return;
    _text(canvas, tr('⚠ ALERTE ⚠', '⚠ WARNING ⚠'), Offset(w / 2, mid - 58),
        size: 34, bold: true, center: true, outline: true, color: beat > 0.5 ? const Color(0xFFFF5252) : const Color(0xFFFFD166));
    _text(canvas, tr('BOSS ERRANT\nEN APPROCHE', 'ROAMING BOSS\nINCOMING'), Offset(w / 2, mid - 10),
        size: 25, bold: true, center: true, outline: true, maxWidth: w - 24);
  }

  /// Boss dont la profondeur est passée mais qui attendent la fin d'une accélération.
  final List<Species> _bossQueue = [];

  /// Explosions d'oursins : position et âge.
  final List<(double, double, double)> booms = [];

  // --- Pouvoir actif (carte équipée) ---
  late final List<PowerSlot> slots = [
    for (final (id, lv) in stats.cards.powers)
      if (cardById(id) != null)
        // Filet titan : un seul par plongée, les utilisations en plus ne comptent pas pour lui.
        PowerSlot(id, lv, cardById(id)!.usesAt(lv) + (id == titanNetId ? 0 : stats.cards.extraPowerUses), cardById(id)!.delay * stats.cards.powerDelayMult),
  ];
  bool shield = false;
  double shieldAir = 0;

  /// Cartes à utilisations limitées par plongée.
  late int secondChancesLeft = stats.cards.secondChances + (_combatAid ? stats.cards.combatChances : 0);
  late int cutsLeft = stats.cards.lineCuts;

  /// Hameçon verrouillé (carte de départ) : il n'accroche plus rien et rebondit sur les poissons.
  bool hookLocked = false;
  double _lockReadyAt = 0;
  Offset get lockButton => Offset(44, size.y * 0.64 - (powerRadius * 2 + 18));
  bool get _lockVisible => stats.cards.hookLock && phase == DivePhase.descending && _boss == null && !_reelTuto;
  late int ricochetsLeft = stats.cards.ricochets;
  late int freeHitsLeft = stats.cards.freeHits;
  double dashReadyAt = 0;

  /// Pouvoirs en attente du prochain poisson accroché.
  double _goldenNext = 0;
  int _twinNext = 0;
  double chestBonus = 1;

  /// Le combat final n'a jamais laissé filer le poisson (Expert du ferrage).
  bool _cleanReel = true;

  /// Doigt posé sur le bouton du pouvoir : il ne guide pas l'hameçon (même avec un autre doigt posé).
  int? _powerPointer;
  final Set<int> _pointers = {};

  double _tapAt = -1;
  Offset _tapFrom = Offset.zero;

  /// Le seul doigt qui guide l'hameçon : le premier posé.
  int? _primary;
  String? get power => slots.isEmpty ? null : slots.first.id;
  bool _powerOn(String id) => slots.any((p) => p.id == id && p.timer > 0) || remotePowers.any((p) => p.id == id && p.timer > 0);

  /// Après le turbo, on ralentit doucement en restant fantôme un instant.
  double turboTail = 0, _turboPace = 0;
  static const turboTailTime = 0.9;
  bool get _ghost => _powerOn('turbo') || turboTail > 0;
  /// Pendant un boost de vitesse (turbo, pilote auto, élan/courant/lave/grotte, descente rapide), les esquives ne comptent pas.
  bool get _speedBoosted => _ghost || _powerOn('pilote_auto') || boosts.busy || boosts.speedMult > 1.01 || _fastDropT < _fastDropDur;
  Offset get powerButton => Offset(size.x - 44, size.y * 0.64);
  Offset powerButtonOf(int i) => Offset(size.x - 44, size.y * 0.64 - i * (powerRadius * 2 + 18));
  Offset get cutButton => Offset(44, size.y * 0.64);
  bool get _cutVisible =>
      cutsLeft > 0 &&
      _doubling == null &&
      _offer == null &&
      _boss == null &&
      !_reelTuto &&
      !_netBag &&
      ((phase == DivePhase.descending && caughtFish.isNotEmpty) || (phase == DivePhase.reeling && hooked != null && !hooked!.s.boss));
  static const powerRadius = 32.0;

  /// Juste après une touche, on n'en accroche pas un deuxième dans la même seconde.
  double hookCooldown = 0;
  final List<Chest> chests = [];
  double _lastChestSfx = -9.0;
  double _chestPop = 0.0;
  double _bottlePop = 0.0;
  double nextSpawnY = 0;
  SwimmingFish? hooked;

  /// Filet titan : temps écoulé de l'animation (-1 : pas de filet), ce qu'il est en train de prendre, ses chances de
  /// donner une mutation et une variante, les poissons qui en ont reçu une, et « la prise est dans un filet »
  /// jusqu'à la fin de la plongée.
  double _netT = -1, _netMutation = 0, _netVariant = 0;
  final List<(SwimmingFish, Offset)> _netPrey = [];
  final Set<SwimmingFish> _netLucky = {};
  bool _netBag = false;

  /// Poissons déjà ferrés pendant cette plongée (plusieurs avec les cartes de crochets).
  final List<SwimmingFish> caughtFish = [];

  /// Carte « Ligne jumelle » : le deuxième hameçon porte le premier boss battu.
  SwimmingFish? _trophy;
  double _twinSide = 1;

  /// Quitte ou double : le boss proposé, puis celui qu'on est allé chercher.
  Species? _offer, _doubling;
  double _offerT = 0;
  BossResult? _firstResult;

  /// Appelé après chaque image, pour garder la pêche à l'abri d'un rechargement de page (voir [DiveResume]).
  void Function(DiveGame)? keeper;

  /// Un essai de boss : rien à gagner, donc pas de bulle.
  bool _trial = false;

  /// La bulle du boss : son rang (-1 : aucune), son âge, et jusqu'où ses sons ont été joués.
  int _bubble = -1;

  /// Le coup de pouce du tirage en cours (quitte ou double), pour les chances affichées.
  double _bubbleBoost = 1;
  double _bubbleAge = 0;
  double _bubbleHeard = -1;
  Offset get twinHook => Offset((hookX + 66 * _twinSide).clamp(10.0, size.x - 10.0), hookY + 34);
  bool get caught => caughtFish.isNotEmpty;
  bool secondChanceUsed = false;

  /// Combo d'esquive en cours, et petits textes qui s'envolent (« +1 »…).
  int combo = 0, perfectDodges = 0;

  /// Pour les conditions des skins : le ferrage et les bancs traversés.
  bool? reelPerfect;
  int schoolsCrossed = 0;
  double comboFlash = 0, lootMult = 1;

  /// Temps d'affichage restant du multiplicateur (il apparaît à chaque esquive, puis s'efface).
  double comboShow = 0;

  /// Le combo s'éteint après [comboLife] secondes sans nouveau poisson frôlé (il clignote avant).
  static const comboLife = 5.0;
  double comboTimer = 0;
  int comboCount = 0, bestCombo = 0;

  /// Paliers du combo : nom et couleur.
  static List<(int, String, Color)> get comboTiers => [
    (5, tr('Joli !', 'Nice!'), const Color(0xFF80DEEA)),
    (10, tr('Super !', 'Great!'), const Color(0xFFFFD166)),
    (20, tr('Génial !', 'Awesome!'), const Color(0xFFFF9E5E)),
    (30, tr('Incroyable !', 'Incredible!'), const Color(0xFFFF6BD6)),
  ];

  Color get comboColor {
    var c = const Color(0xFFB9F6CA);
    for (final (n, _, col) in comboTiers) {
      if (comboCount >= n) c = col;
    }
    return c;
  }
  final List<_Floater> _floaters = [];
  double lastTap = -1, flash = 0;
  bool _tutoHookShown = false, _splashed = false;

  /// Bulles qui montent depuis l'hameçon (x, y, âge).
  final List<(double, double, double)> bubbles = [];

  /// Gouttes d'eau de la gerbe finale : x, y, vx, vy, âge.
  final List<List<double>> splash = [];
  double _bubbleTimer = 0;
  final _trail = HookTrail();

  /// Le bateau tangue doucement ; le fil part du bout de la canne (monde : surface en y = 0).
  double get boatBob => sin(clock * 1.6) * 2 + _landDip;

  /// Le bateau est un peu à gauche, pour que la canne tombe au milieu de l'écran.
  double get boatX => size.x / 2 - (Sprites.boat != null ? 50 : 0);
  double get boatTilt => sin(clock * 1.1) * 0.03 + _landTilt;
  Offset get rodTip {
    final t = boatTilt;
    return Offset(boatX, boatBob) +
        Offset(boatRodTip.dx * cos(t) - boatRodTip.dy * sin(t), boatRodTip.dx * sin(t) + boatRodTip.dy * cos(t));
  }

  String? banner;
  double bannerTime = 0, bannerTotal = 1;
  Color bannerColor = const Color(0xFFFFFFFF);
  double endDelay = 0;

  // Mini-jeu de ferrage : positions en part de la barre (0..1).
  double reelFish = 0.5, reelTarget = 0.5, reelRetarget = 0;
  double reelZone = 0.35, reelProgress = 0.35;

  /// Barre de ferrage, en coordonnées écran.
  Rect get reelBar => Rect.fromLTWH(34, 136, size.x - 68, 34);
  double reelDifficulty = 1;

  /// Prise éclair : l'espèce est maîtrisée, un seul geste suffit. [_eclairFrom] : d'où part le doigt qui glisse.
  bool eclair = false;
  double _eclairTime = 0;
  Offset? _eclairFrom;

  /// Maîtrise montrée juste après la prise : l'espèce, ses prises avant et après, et le temps d'affichage.
  List<({Species s, int before, int after})>? _mastery;

  /// Retours du ferrage : niveau précédent de la barre, plus haut atteint, et prochaines vibration et battement.
  double _gaugeLast = 0, _gaugeTop = 0, _reelTick = 0, _beatTick = 0;
  double _masteryTime = 0;
  static const _masteryShow = 3.4;
  ReelStyle reelStyle = ReelStyle.simple;

  /// Petite pause au début du combat : on voit le poisson et la zone avant que ça parte.
  double reelStart = 0;

  /// Le combat attend le joueur : après 0,2 s, toucher l'écran ou bouger le doigt le lance.
  bool _reelWaitTap = false;
  double _reelWaitTime = 0, _reelWaitMoved = 0;

  /// Temps depuis l'entrée dans la région (fondu de son nom), négatif = rien à afficher.
  double zoneFade = -1;

  /// Première fois que la jauge de tension apparaît : le jeu s'arrête pour l'expliquer.
  bool _tensionTuto = false;
  double _tensionTutoTime = 0;

  /// Vrai une fois l'explication de la tension montrée (sauvegardé par l'écran d'accueil).
  bool tensionTutoSeen = false;

  /// Combat de boss évolué en cours (espadon, calmar géant, Léviathan).
  _Fight? _boss;
  _BossPose? _bossPose;
  bool _hideBoss = false;

  /// Après un boss, la remontée démarre en douceur : de 0 à 1.
  double _ascentEase = 1;

  /// Durée du combat de boss en cours, et ce qu'il a donné.
  double _bossSeconds = 0;
  BossResult? _bossResult;

  void _bossOver(SwimmingFish f, {required bool won, required int errors}) {
    CrashReport.event('fin du combat ${f.s.id}, ${won ? 'gagne' : 'perdu'}, erreurs $errors');
    // Il s'échappe en poussant son cri.
    if (!won && f.s.boss) Feel.cry(bossCry(f.s));
    if (!f.s.boss || f.wanderer) return;
    _bossResult = BossResult(f.s.id, won: won, errors: errors + (secondChanceUsed ? 1 : 0), seconds: _bossSeconds, apex: stats.apexMode, rescued: secondChanceUsed);
  }

  /// Le combat de boss en cours, avec ses erreurs et son temps jusqu'ici (étoiles de la pause). Rien hors combat,
  /// face au requin errant ou au prologue.
  BossResult? get bossNow {
    final f = hooked;
    if (phase != DivePhase.reeling || _boss == null || prologueEnd != null) return null;
    if (f == null || !f.s.boss || f.wanderer || f.s.id == skeletonId) return null;
    final done = _bossResult;
    if (done != null && done.won && done.id == f.s.id) return done;
    final errors = switch (_boss) { _BossFight b => b.errors, _HuntFight h => h.errors, _ => 0 };
    return BossResult(f.s.id, won: false, errors: errors + (secondChanceUsed ? 1 : 0), seconds: _bossSeconds, apex: stats.apexMode);
  }

  /// Mode Apex : temps restant de la scène où le boss s'énerve, avant le combat.
  double _rageIn = 0;
  bool _roared = false;

  /// Vrai une fois le tuto du combat de boss montré.
  bool bossTutoSeen = false, harpoonTutoSeen = false, brakeTutoSeen = false, starTutoSeen = false, predatorTutoSeen = false;
  final Set<String> _bossTutosTaught = {};
  _Brief? _brief;

  /// Frein volontaire : un 2e doigt bascule entre vitesse lente et normale.
  bool _slowMode = false;

  /// Requin géant de la fosse (-1 : pas là), et l'hameçon avalé.
  double _shark = -1;
  bool _hookEaten = false;
  bool _helpMissed = false;
  final Set<String> _diveNewVariants = {};
  final Set<String> _diveNewMutations = {};

  /// Ralenti des grosses prises (temps réel restant).
  double _slowMo = 0;
  static const _slowMoLen = 0.7;

  /// Tuto du frein : 0 pas encore, 1 affiché (jeu en pause), 2 fini.
  int _brakeTuto = 0;
  double _brakeTutoTime = 0;

  /// Tuto de la mer affiché (jeu en pause), ce qu'il éclaire, et depuis quand.
  SeaTuto? _seaTuto;
  Offset Function()? _seaTarget;
  double _seaTutoTime = 0, _seaTutoClosed = -1e9;

  /// Vitesse du poisson dans la barre, et petit tremblement qui annonce une saccade.
  double reelSpeed = 3.2, reelTell = 0, reelPending = 0.5;

  /// Feinte : le poisson part d'un côté puis repart brusquement de l'autre.
  bool reelFeint = false;
  double reelFrom = 0.5;

  /// Légendaire, deuxième phase : il tire par moments, et la tension du fil monte
  /// si on garde la zone sur lui pendant qu'il tire.
  bool reelPhase2 = false, _pullTaught = false;
  double tension = 0, pullTime = 0, pullCooldown = 0;
  bool get pulling => pullTime > 0;

  /// Mer préhistorique : ferrage inversé, le poisson veut entrer dans la zone verte et il faut l'en tenir à l'écart.
  bool _inverted = false;
  double _invT = 0;

  /// Bords électrifiés du mini-jeu : toucher un bord bloque la zone 0,5 s.
  double _shock = 0, _shockCd = 0;

  /// Déplace la zone vers le doigt, sauf pendant un choc. Touche un bord : électrocuté.
  void _moveZone(double dt, double want, double zw) {
    if (_shockCd > 0) _shockCd -= dt;
    if (_shock > 0) {
      _shock -= dt;
      if (_shock <= 0) _shockCd = 0.3;
      return;
    }
    reelZone += (want - reelZone) * min(1.0, dt * 18);
    // Bords électrifiés : seulement dans la mer préhistorique.
    if (prehistoric && _shockCd <= 0 && (reelZone <= 0.004 || reelZone >= 1 - zw - 0.004)) {
      _shock = 0.5;
      _cleanReel = false;
      bumpFlash = 0.3;
      Feel.heavy();
      Feel.play(Sfx.rebond, volume: 0.6);
      final bar = reelBar;
      _floaters.add(_Floater(tr('Bzzz !', 'Bzzz!'), bar.left + bar.width * (reelZone + zw / 2), camY + bar.bottom + 30, const Color(0xFFFFF176), big: true));
    }
  }

  /// Premier mini-jeu (de chaque monde) : on explique les règles avant de commencer.
  void _maybeReelRulesTuto() {
    if (!stats.cards.tensionTutorial) return;
    stats.cards.tensionTutorial = false;
    tensionTutoSeen = true;
    _tensionTuto = true;
    _tensionTutoTime = 0;
    _reelWaitTap = false;
    bannerTime = 0;
  }
  static const _tensionPhase = false;

  // --- Entrées transmises par le widget ---

  void pointerDown(Offset p, [int id = 0]) {
    _pointers.add(id);
    _touch = p;
    if (_rumble >= 0) {
      _showFinger = id;
      _tapRumble();
      return;
    }
    if (_bossShow >= 0) {
      _showFinger = id;
      // La première présentation d'un boss jamais pris ne se passe pas d'un appui accidentel.
      if (stats.cards.known.contains(_foe!.id) || _bossShow >= rareSkipAfter) _skipIntro();
      return;
    }
    if (_brief != null && _rageIn <= 0) {
      // Ce doigt n'entre pas dans le combat.
      _showFinger = id;
      _tapBrief(p);
      return;
    }
    if (_landing) {
      _skipLanding();
      return;
    }
    if (eclair && phase == DivePhase.reeling) {
      _primary ??= id;
      finger = true;
      targetX = p.dx;
      _eclairGo();
      return;
    }
    if (_rageIn > 0) {
      _skipRage();
      _primary ??= id;
      finger = true;
      targetX = p.dx;
      return;
    }
    if (_offer != null) return _tapOffer(p);
    if (_bubbleRunning && phase != DivePhase.descending && _boss == null) _skipBubble();
    if (_seaTuto == SeaTuto.elan && boosts.onElan(p)) {
      // Appuyer sur le bouton que le tuto montre : il se ferme et le plongeon part, sans second appui.
      _powerPointer = id;
      _closeSeaTuto(now: true);
      boosts.askPlunge(0);
      return;
    }
    if (_seaTuto != null) {
      // Le toucher ferme le tuto sans déplacer l'hameçon.
      _primary ??= id;
      finger = true;
      _closeSeaTuto();
      return;
    }
    if (_alertT >= 0) {
      _primary ??= id;
      finger = true;
      targetX = p.dx;
      return;
    }
    if (_boss != null) {
      _primary ??= id;
      finger = true;
      if (_takes('d', p, id)) _fightInput('', 'd', p);
      return;
    }
    if (phase == DivePhase.descending) {
      for (var i = 0; i < slots.length; i++) {
        if ((p - powerButtonOf(i)).distance < powerRadius + 10) {
          // Le doigt reste posé (la descente continue normalement) ; il guide à nouveau dès qu'il quitte le bouton.
          _powerPointer = id;
          _usePower(slots[i]);
          return;
        }
      }
    }
    if (phase == DivePhase.descending && boosts.elanReady && boosts.onElan(p)) {
      _powerPointer = id;
      boosts.askPlunge(0);
      return;
    }
    if (_lockVisible && (p - lockButton).distance < powerRadius + 10) {
      _powerPointer = id;
      _toggleLock();
      return;
    }
    if (_cutVisible && (p - cutButton).distance < powerRadius + 10) {
      _powerPointer = id;
      _cutLine();
      return;
    }
    if (_primary != null && _primary != id) {
      // Un 2e doigt ne guide jamais : pendant la descente, il bascule le frein.
      if (phase == DivePhase.descending) _toggleBrake();
      return;
    }
    _primary = id;
    finger = true;
    if (_brakeTuto == 1 && _brakeTutoTime > 4) {
      _brakeTuto = 2;
      brakeTutoSeen = true;
    }
    if (!boosts.inRoom && !boosts.orbiting && clock - lastTap < 0.3) boosts.cancelPlunge();
    _tapAt = clock;
    _tapFrom = p;
    boosts.lift('');
    targetX = p.dx;
    if (_reelTuto && _reelTutoTime > 0.8 && !_reelTutoNeedLift) _endReelTuto();
    if (_tensionTuto && _tensionTutoTime > 1.0) _tensionTuto = false;
    if (_reelWaitTap && !_reelTuto && phase == DivePhase.reeling && _reelWaitTime >= 0.2) _reelWaitTap = false;
    final doubleTap = phase == DivePhase.descending && clock - lastTap < 0.3;
    final readySlot = slots.where((s) => s.ready).firstOrNull;
    if (doubleTap && readySlot != null) {
      // Double tap n'importe où : déclenche le premier pouvoir prêt.
      _usePower(readySlot);
    }
    lastTap = clock;
  }

  void pointerMove(Offset p, [int id = 0]) {
    if (_rumble >= 0 || _bossShow >= 0 || (_brief != null && _rageIn <= 0) || id == _showFinger) return;
    _touch = p;
    // Un doigt resté posé pendant une pause ou un tuto : il compte de nouveau comme posé.
    if (_pointers.add(id) && _primary == null && id != _powerPointer) {
      _primary = id;
      finger = true;
    }
    if (_rageIn > 0) {
      if (id == _primary) targetX = p.dx;
      return;
    }
    if (eclair && phase == DivePhase.reeling) {
      // Le doigt est resté posé : un coup vers le haut ferre.
      final from = _eclairFrom ??= p;
      targetX = p.dx;
      if (from.dy - p.dy > 36) _eclairGo();
      if (p.dy > from.dy) _eclairFrom = p;
      return;
    }
    if (_boss != null) {
      if (_takes('m', p, id)) _fightInput('', 'm', p);
      return;
    }
    if (_seaTuto != null) return;
    if (_swipeTuto) {
      _swipeMoved += (p.dx - targetX).abs();
      if (_swipeMoved > 140) _swipeTuto = false;
    }
    if (id == _powerPointer) {
      if (Iterable.generate(slots.length).any((i) => (p - powerButtonOf(i)).distance < powerRadius + 30) ||
          (p - cutButton).distance < powerRadius + 30 ||
          (p - boosts.elanButton).distance < powerRadius + 30 ||
          boosts.onElan(p) ||
          (_lockVisible && (p - lockButton).distance < powerRadius + 30)) {
        return;
      }
      _powerPointer = null;
      if (_primary == null) {
        _primary = id;
        finger = true;
      }
    }
    if (id != _primary) return;
    boosts.finger(p);
    if ((p - _tapFrom).distance > 14) _tapAt = -1;
    // Combat en attente : bouger le doigt (après 0,2 s) le lance aussi.
    if (_reelWaitTap && !_reelTuto && phase == DivePhase.reeling && _reelWaitTime >= 0.2) {
      _reelWaitMoved += (p.dx - targetX).abs();
      if (_reelWaitMoved > 8) _reelWaitTap = false;
    }
    targetX = p.dx;

  }


  void _endReelTuto() {
    _reelTuto = false;
    _reelTutoDone = true;
    _reelWaitTap = false;
    Feel.select();
  }

  /// Sans [id] : tous les doigts sont levés (pause, sortie de l'appli).
  void pointerUp([int? id]) {
    _touch = null;
    if (id == null) {
      _pointers.clear();
    } else {
      _pointers.remove(id);
    }
    final skipper = id != null && id == _showFinger;
    if (id == null || skipper) _showFinger = null;
    if (_rageIn <= 0 && _bossShow < 0 && !skipper && _takes('u', Offset.zero, id)) _fightInput('', 'u', Offset.zero);
    if (id == null || id == _powerPointer) _powerPointer = null;
    if (id != null && id == _primary && phase == DivePhase.descending && _tapAt >= 0 && clock - _tapAt < 0.22) {
      // Appui bref : le plongeon. On attend un instant si un double tap peut lancer un pouvoir.
      boosts.askPlunge(slots.any((s) => s.ready) ? 0.3 : 0);
    }
    if (id == null || id == _primary) {
      _primary = null;
      finger = false;
      _slowMode = false;
    }
    if (_pointers.isEmpty) _reelTutoNeedLift = false;
  }

  bool _takes(String kind, Offset p, int? id) => switch (_boss) { final _HuntFight f => f.takes(kind, p, id), _ => true };

  void _toggleBrake() {
    _slowMode = !_slowMode;
    if (_brakeTuto == 1) {
      _brakeTuto = 2;
      brakeTutoSeen = true;
    }
    Feel.select();
    _floaters.add(_Floater(_slowMode ? tr('Frein', 'Brake') : tr('Vitesse normale', 'Normal speed'), hookX, hookY - 40,
        _slowMode ? const Color(0xFF80DEEA) : const Color(0xFFFFFFFF)));
  }

  @visibleForTesting
  void usePowerForTest(PowerSlot slot) => _usePower(slot);

  /// Déclenche un pouvoir emporté.
  void _usePower(PowerSlot slot) {
    if (!slot.ready || _netT >= 0) {
      Feel.light();
      return;
    }
    final id = slot.id;
    final v = slot.value;
    final btn = powerButtonOf(slots.indexOf(slot));
    void nothing(String text) => _floaters.add(_Floater(text, btn.dx - 40, camY + btn.dy - 50, const Color(0xFFFFFFFF)));
    double dur = 0;
    switch (id) {
      case 'gros_hamecon' || 'turbo' || 'ralenti' || 'pilote_auto' || 'repulsif' || 'sonar_flash' || 'souffle_profond' || 'gel':
        dur = v;
      case 'eclat_inedit':
        dur = v;
        for (final f in fishes) {
          if (!f.s.boss && !caughtFish.contains(f)) _forceNewTraits(f);
        }
        _showBanner(tr('Éclat inédit : nouvelles variantes et mutations !', 'Unseen Gleam: new variants and mutations!'), 2.0, const Color(0xFFFFD54F));
      case 'hamecon_collant':
        dur = 5;
      case 'leurre':
        dur = v;
        if (_lureTarget() == null) return nothing(tr('Aucun poisson à attirer', 'No fish to attract'));
      case 'coup_de_plomb':
        if (phase != DivePhase.descending) return nothing(tr('Seulement à la descente', 'Only on the way down'));
        if (!boosts.dive(v.toDouble())) return nothing(tr('Pas maintenant', 'Not now'));
      case 'bulle_air':
        timeLeft += v;
        _floaters.add(_Floater(tr('+${CardDef.fmt(v)} s d\'air', '+${CardDef.fmt(v)} s of air'), hookX, hookY - 24, const Color(0xFF80DEEA), big: true));
      case 'bouclier':
        shield = true;
        shieldAir = v;
      case titanNetId:
        if (phase != DivePhase.descending) return nothing(tr('Seulement à la descente', 'Only on the way down'));
        if (_doubling != null) return nothing(tr('Quitte ou double en cours', 'Double or nothing in progress'));
        if (boosts.busy || _alertT >= 0 || _shark >= 0 || _fastDropT < _fastDropDur) return nothing(tr('Pas maintenant', 'Not now'));
        if (!_castNet(v / 100, slot.card.wAt(slot.level) / 100)) return nothing(tr('Aucun poisson en vue', 'No fish in sight'));
      case 'coup_filet':
        var n = 0;
        for (final c in chests) {
          if (!c.taken && c.y > camY - 20 && c.y < camY + size.y + 20) {
            c.taken = true;
            n++;
          }
        }
        if (n == 0) return nothing(tr('Aucun coffre en vue', 'No chest in sight'));
        chestBonus = max(chestBonus, 1 + v / 100);
        Feel.play(Sfx.coffre);
        _showBanner(n > 1 ? tr('Coup de filet : $n coffres !', 'Net sweep: $n chests!') : tr('Coup de filet : un coffre !', 'Net sweep: one chest!'));
      case 'grappin':
        SwimmingFish? best;
        var bestD = v * ppm;
        for (final f in fishes) {
          if (caughtFish.contains(f) || f.s.boss) continue;
          final d = (Offset(f.x, f.y) - Offset(hookX, hookY)).distance;
          if (d < bestD) {
            bestD = d;
            best = f;
          }
        }
        if (best == null) return nothing(tr('Aucun poisson à portée', 'No fish in range'));
        _spend(slot, 0);
        _hookFish(best);
        return;
      case 'onde_choc':
        var n = 0;
        for (final hz in hazards) {
          if (hz.kind != Hazard.oursins && hz.kind != Hazard.meduses) continue;
          if ((Offset(hz.x, hz.y) - Offset(hookX, hookY)).distance < v * ppm) {
            booms.add((hz.x, hz.y, 0.0));
            hz.y = -1e6;
            n++;
          }
        }
        if (n == 0) return nothing(tr('Aucun danger autour', 'No danger nearby'));
        flash = 0.3;
        Feel.heavy();
      case 'appat_dore':
        _goldenNext = v / 100;
        _showBanner(tr('Appât doré : accroche vite un poisson !', 'Golden bait: quick, hook a fish!'), 1.6, const Color(0xFFFFD166));
      case 'jumeau':
        _twinNext = slot.level;
        _showBanner(tr('Jumeau : le prochain poisson compte double !', 'Twin: the next fish counts double!'), 1.6, const Color(0xFFFFD166));
      case 'remontee':
        if (_doubling != null) return nothing(tr('Quitte ou double en cours', 'Double or nothing in progress'));
        // Remontée express : on garde tout, sans combat, avec un bonus de butin.
        for (final f in caughtFish) {
          f.mult *= 1 + v / 100;
        }
        _spend(slot, 0);
        hooked = null;
        _showBanner(caught ? tr('Remontée express !', 'Express ascent!') : tr('Remontée express', 'Express ascent'), 1.6, const Color(0xFF80DEEA));
        phase = DivePhase.ascending;
        return;
      case 'banc_or':
        final pool = allSpecies.where((sp) => !sp.boss && sp.world == realm && hookY / ppm >= sp.minDepth && hookY / ppm <= sp.maxDepth).toList()
          ..sort((a, b) => a.rarity.index - b.rarity.index);
        if (pool.isEmpty) return nothing(tr('Pas de banc ici', 'No shoal here'));
        final sp = pool.first;
        final dir = rng.nextBool() ? 1.0 : -1.0;
        final x0 = size.x * (0.2 + 0.6 * rng.nextDouble());
        for (var i = 0; i < v.round(); i++) {
          final f = _makeFish(sp, x0 - dir * i * 22, hookY + size.y * 0.35 + (rng.nextDouble() - 0.5) * ppm * 2, dir, sp.speed * 0.8);
          f.variant = Variant.dore;
        }
        _showBanner(tr('Un banc d\'or !', 'A golden shoal!'), 1.8, const Color(0xFFFFD166));
    }
    _spend(slot, dur);
  }

  void _spend(PowerSlot slot, double dur) {
    slot.uses--;
    slot.timer = dur;
    slot.timerMax = max(dur, 0.001);
    slot.cooldown = slot.uses > 0 ? dur + slot.delay : 0;
    flash = 0.25;
    Feel.medium();
    Feel.play(Sfx.combo);
  }

  /// Coupe-fil : décroche un poisson et la plongée continue.
  void _toggleLock() {
    if (clock < _lockReadyAt) return;
    hookLocked = !hookLocked;
    _lockReadyAt = clock + stats.cards.hookLockDelay;
    Feel.select();
    Feel.play(Sfx.clic);
  }

  void _cutLine() {
    if (!_cutVisible) return;
    cutsLeft--;
    final SwimmingFish f;
    if (phase == DivePhase.reeling) {
      f = hooked!;
      hooked = null;
      reelProgress = 0.35;
      tension = 0;
      phase = DivePhase.descending;
      if (timeLeft < 2) timeLeft = 2;
    } else {
      f = caughtFish.last;
    }
    caughtFish.remove(f);
    _release(f);
    hookCooldown = 1;
    _showBanner(tr('Poisson décroché, la plongée continue', 'Fish released, the dive goes on'), 1.6, const Color(0xFF80DEEA));
    Feel.medium();
  }

  /// Le poisson le plus précieux à l'écran (pour le leurre).
  SwimmingFish? _lureTarget() {
    SwimmingFish? best;
    double score(SwimmingFish f) => variantValue(f.s, f.variant);
    for (final f in fishes) {
      if (caughtFish.contains(f) || f.y < camY + 40 || f.y > camY + size.y) continue;
      if (best == null || score(f) > score(best)) best = f;
    }
    return best;
  }

  SwimmingFish? _lured;

  /// Effets continus des pouvoirs à durée.
  void _updatePower(double dt) {
    if (turboTail > 0) turboTail -= dt;
    for (final p in slots) {
      if (p.cooldown > 0) p.cooldown -= dt;
      if (p.timer <= 0) continue;
      p.timer -= dt;
      if (p.timer <= 0 && p.id == 'turbo') turboTail = turboTailTime;
      if (p.timer <= 0 && p.id == 'leurre') _lured = null;
      _powerEffect(p.id, dt);
    }
  }

  void _powerEffect(String id, double dt) {
    switch (id) {
      case 'pilote_auto':
        // L'hameçon vise l'espace libre : il contourne le poisson qui arrive sous lui.
        for (final f in fishes) {
          if (caughtFish.contains(f)) continue;
          final dy = f.y - hookY;
          if (dy < -10 || dy > 110) continue;
          final half = f.len * 0.55 + 18;
          if ((f.x - hookX).abs() < half) {
            final left = f.x - half, right = f.x + half;
            final goRight = (right - hookX).abs() < (hookX - left).abs();
            var want = goRight ? right : left;
            if (want < 20 || want > size.x - 20) want = goRight ? left : right;
            targetX = want.clamp(14.0, size.x - 14.0);
            f.grazed = true;
            break;
          }
        }
      case 'repulsif':
        for (final f in fishes) {
          if (caughtFish.contains(f)) continue;
          final d = (Offset(f.x, f.y) - Offset(hookX, hookY)).distance;
          if (d < 180) {
            f.dir = f.x > hookX ? 1 : -1;
            f.fleeTimer = max(f.fleeTimer, 0.4);
          }
        }
      case 'leurre':
        _lured ??= _lureTarget();
        final f = _lured;
        if (f != null && !caughtFish.contains(f)) {
          // Il vient se placer bouche face à l'hameçon.
          f.dir = hookX > f.x ? 1 : -1;
          final want = Offset(hookX - f.dir * f.len * 0.45, hookY + 40);
          f.x += (want.dx - f.x) * min(1.0, dt * 1.6);
          f.y += (want.dy - f.y) * min(1.0, dt * 1.6);
        }
      default:
        break;
    }
  }


  // --- Boucle ---

  double _fastDropT = 0;
  double _fastDropDur = 0;

  /// D'où part et où arrive la descente accélérée (en pixels).
  double _dropFrom = 0, _dropTo = 0;

  void _init() {
    if (rumble != null && helpers.isEmpty && !spectating) _rumble = 0;
    hookX = rodTip.dx;
    targetX = hookX;
    _dropTo = stats.startDepth * ppm;
    if (stats.startDepth > 0) {
      hookY = 0;
      _fastDropT = 0;
      _fastDropDur = 2.0;
      maxDepthPx = 0;
      _prevDepth = 0;
      zone = Zone.at(0, realm);
    } else {
      hookY = 0;
      _fastDropT = 0;
      _fastDropDur = 0;
      maxDepthPx = 0;
      _prevDepth = 0;
      zone = Zone.at(0, realm);
    }
    timeLeft = stats.diveTime * (stats.curses.contains('pressionMortelle') ? 0.65 : 1.0);
    // Aucun poisson dans les premières secondes : on laisse le temps de comprendre.
    nextSpawnY = hookY + stats.descentSpeed * ppm * (stats.startDepth > 0 ? 0.6 : calmStart) + 30;
    if (stats.startDepth <= 0) nextSpawnY += startMargin * ppm;
    _seaStart = nextSpawnY;
    // Appel à l'aide : la mer est vide et seul le boss attend, qu'on l'ait déjà battu ou non.
    if (stats.helpBoss case final id?) {
      _bossSpawned.addAll([for (final b in _realmBosses) b.id]);
      _bossQueue.add(speciesById(id));
      nextSpawnY = double.infinity;
    }
    // Au départ, la surface est à 36 % de la hauteur de l'écran, comme sur l'accueil.
    final top = -size.y * 0.36;
    if (stats.startDepth <= 0) {
      for (final f in intro) {
        fishes.add(SwimmingFish(f.s, f.x, top + f.y, f.dir, f.speed, f.len)..wobble = rng.nextDouble() * 6);
      }
    }
    if (stats.cards.orderSpecies case final id?) {
      _showBanner(tr('Commande spéciale : ${speciesById(id).name} ×${CardDef.fmt(cardById('commande_speciale')!.vAt(stats.cards.levelOf('commande_speciale')))}', 'Special order: ${speciesById(id).name} ×${CardDef.fmt(cardById('commande_speciale')!.vAt(stats.cards.levelOf('commande_speciale')))}'), 3.5, const Color(0xFFFFD54F));
    }
    _ready = true;
  }

  /// Un à-coup en combat (image en retard de plus de 50 ms) : le jeu n'avance alors que d'une image normale, pour
  /// que l'aiguille ou l'anneau repartent d'où le joueur les voit, et un appui manqué juste à ce moment ne coûte rien.
  static const _lateFrame = 0.05, _forgive = 0.15;
  double _sinceHitch = 1e9;

  /// L'image d'avant était déjà en retard : un appareil lent en permanence n'est pas un à-coup, et n'a ni ralenti ni
  /// pardon (personne ne doit gagner à faire ramer son jeu).
  bool _wasLate = false;
  final Stopwatch _sinceUpdate = Stopwatch()..start();

  /// L'image est figée, ou vient de l'être. Seul à bord : à plusieurs, la mer ne s'arrête pour personne. L'horloge
  /// réelle (appui reçu avant que le jeu ait repris) n'est pas lue dans les essais, qui vont à leur propre rythme.
  bool get hitched => !sharedFight && (_sinceHitch < _forgive || (!kDebugMode && !_wasLate && _sinceUpdate.elapsedMilliseconds > _lateFrame * 1000));

  @override
  void update(double dt) {
    // Une erreur qui sort d'ici arrête la boucle du jeu pour de bon : l'écran se fige jusqu'à ce qu'on tue
    // l'appli. On la signale et on continue à l'image suivante. Les essais, eux, doivent toujours la voir.
    try {
      super.update(dt);
      _step(dt);
      _sinceUpdate.reset();
    } catch (e, stack) {
      if (kDebugMode) rethrow;
      CrashReport.error(e, stack, crashState);
    }
    keeper?.call(this);
  }

  void _step(double dt) {
    if (size.x == 0) return;
    if (spectating) {
      _watch(min(dt, 1 / 15));
      _frameDirty = true;
      return;
    }
    if (!_ready) {
      _init();
      _frameDirty = true;
      if (_share.start case final start?) _startHelperFight(start);
    } else {
      // Fluidité maximale : on suit chaque image de l'écran (60, 90 ou 120 par seconde). Comparer à 1/60 pile
      // en sautait, car deux images arrivent parfois un rien trop tôt.
      _frameAccum += dt;
      if (dt <= 0 || (Feel.targetFps < 60 && _frameAccum < 1 / 30 - 0.004)) return;
      final late = _frameAccum > _lateFrame;
      if (late && !_wasLate && phase == DivePhase.reeling && !sharedFight) {
        _sinceHitch = 0;
        dt = 1 / 60;
      } else {
        _sinceHitch += _frameAccum;
        dt = min(_frameAccum, 1 / 15);
      }
      _wasLate = late;
      _frameAccum = 0;
      _frameDirty = true;
    }
    if (_rumble >= 0) {
      _updateRumble(dt);
      return;
    }
    if (_bossShow >= 0) {
      _updateIntro(dt);
      return;
    }
    _updateIntroOut(dt);
    if (_brief != null && _rageIn <= 0) {
      _updateBrief(dt);
      return;
    }
    dt *= stats.gameSpeed;
    // Voie du Chasseur : les combats et le ferrage vont moins vite, sauf contre les boss Apex.
    if (!stats.apexMode && (phase == DivePhase.reeling || _boss != null)) dt *= stats.cards.miniGameSpeed;
    if (_boss != null && _combatAid) dt *= 1 - stats.cards.combatSlow;
    if (_boss != null && stats.bossSpeedMult != 1.0) dt *= stats.bossSpeedMult;
    // Ralenti des grosses prises : le temps du jeu passe au quart, puis revient en douceur.
    if (_slowMo > 0) {
      _slowMo = max(0.0, _slowMo - dt);
      dt *= 0.25 + 0.75 * pow(1 - _slowMo / _slowMoLen, 2).toDouble();
    }
    clock += dt;
    if (bannerTime > 0 && _rageIn <= 0) bannerTime -= dt;
    // Pendant l'arrivée de la prise, elle ne s'efface pas : elle reste lisible jusqu'au bout.
    if (_mastery != null && (_masteryTime = min(_masteryTime + dt, _landing ? _masteryShow - 0.3 : double.infinity)) > _masteryShow) _mastery = null;
    if (zoneFade >= 0) zoneFade = zoneFade > 4 ? -1 : zoneFade + dt;
    final nowEclipse = phase == DivePhase.descending && _boss == null && _fastDropT >= _fastDropDur && _inEclipse;
    if (nowEclipse && !_wasInEclipse) {
      _showBanner(tr('Éclipse ! Valeur ×2', 'Eclipse! Value ×2'), 1.8, const Color(0xFFB388FF));
      Feel.light();
    }
    _wasInEclipse = nowEclipse;
    final eclipseTarget = (phase == DivePhase.descending && _inEclipse) ? 1.0 : 0.0;
    _eclipseFade += (eclipseTarget - _eclipseFade) * min(1.0, dt * 3.0);
    if (eclipseTarget == 0 && _eclipseFade < 0.005) _eclipseFade = 0;

    switch (phase) {
      case DivePhase.descending:
        _updateDescent(dt);
      case DivePhase.reeling:
        _updateReel(dt);
        if (phase == DivePhase.reeling) _reelSounds(dt);
      case DivePhase.ascending:
        if (_shark >= 0) {
          _shark += dt;
          if (_shark > 2.2) _shark = -1;
        }
        _updateAscent(dt);
      case DivePhase.done:
        // Arrivé en haut avant la fin de la bulle (ligne très courte) : on la laisse finir.
        if (_bubble >= 0 && caught) _updateBubble(dt);
        if (!_bubbleRunning) endDelay -= dt;
        if (_landing) _updateLanding(dt);
        if (endDelay <= 0 && !_ended) {
          _ended = true;
          final taken = chests.where((c) => c.taken && !c.dropped).map((c) => ChestFound(c.tier, c.y / ppm)).toList();
          final keep = caught || stats.cards.keepChestsWithoutFish;
          onEnd(DiveOutcome(
            catches: [
              for (final f in caughtFish) ...[
                if (f.twin > 0 && f.s.boss)
                  HookedFish(f.s, f.variant, f.mutation, f.mult * twinBossGold(f.twin), f.mult * twinBossXp(f.twin))
                else
                  HookedFish(f.s, f.variant, f.mutation, f.mult),
                if (f.twin > 0 && !f.s.boss) HookedFish(f.s, f.variant, f.mutation, f.mult),
              ],
            ],
            chestBonus: chestBonus,
            seaBest: fixedSea ? _seaBest(stats.diveTime * stats.descentSpeed) : 0,
            wandererCaught: caughtFish.any((f) => f.wanderer),
            boss: _bossResult,
            firstBoss: _firstResult,
            bubble: caught ? _bubble : -1,
            doubled: _doubling != null && caughtFish.any((f) => f.s.id == _doubling!.id),
            chests: keep ? taken : const [],
            chestsLost: keep ? 0 : chests.where((c) => c.dropped).length,
            maxDepth: maxDepthPx / ppm,
            perfectDodges: perfectDodges,
            perfect: reelPerfect,
            together: helpers.isNotEmpty,
            team: 1 + helpers.length,
            schools: schoolsCrossed,
            bestCombo: bestCombo,
            lootMult: lootMult,
            tensionTaught: tensionTutoSeen,
            bossTaught: bossTutoSeen,
            harpoonTaught: harpoonTutoSeen,
            brakeTaught: brakeTutoSeen,
            starTaught: starTutoSeen,
            predatorTaught: predatorTutoSeen,
            bossTutosTaught: _bossTutosTaught,
            sharkAte: _hookEaten,
          ));
        }
    }

    // Un tuto de la mer ouvert à l'image même où la ligne se remplit resterait invisible derrière le ferrage,
    // et avalerait tous les touchers. Il reviendra à la prochaine occasion.
    if (_seaTuto != null && phase != DivePhase.descending) _dropSeaTuto();

    if (Feel.calmEffects) flash = min(flash, 0.12);
    if (flash > 0) flash -= dt;
    _updatePull(dt);
    // Le thème suit la scène : combat de boss, grands fonds, puis retour à la musique du monde.
    Feel.scene(boss: _boss != null, apex: _apexBoss, deep: hookY / ppm >= abyssDepth, thread: _boss is _LineFight);
    if (comboFlash > 0) comboFlash -= dt;
    if (comboShow > 0) comboShow -= dt;
    for (var i = _floaters.length - 1; i >= 0; i--) {
      final f = _floaters[i];
      f.age += dt;
      f.y -= 40 * dt;
      if (f.age > 1.1) {
        _floaters.removeAt(i);
        if (_floaterPool.length < _maxFloaterPool) _floaterPool.add(f);
      }
    }
    // Une rareté s'annonce par un éclat de lumière quand elle arrive en bas de l'écran.
    for (final f in fishes) {
      if (f.s.id == stats.cards.wanted && !f.wantedDone && f.y < camY + size.y + 20 && phase == DivePhase.descending) {
        f.wantedDone = true;
        if (!f.isAnnounced && Feel.announce('recherche')) {
          _showBanner(tr('Poisson recherché !', 'Wanted fish!'), 2, const Color(0xFFFFD166));
          Feel.select();
          Feel.play(Sfx.rarete);
        }
      }
      if ((f.isAnnounced || f.variant == Variant.argente) &&
          !f.announceDone &&
          f.y < camY + size.y * 1.6 &&
          phase == DivePhase.descending) {
        f.announceDone = true;
        // Le joueur choisit dans les réglages quelles annonces il veut voir.
        final kind = f.s.boss ? 'boss' : (f.variant != Variant.normal ? f.variant.name : 'legendaire');
        if (!Feel.announce(kind)) continue;
        flash = 0.6;
        _showBanner(
            f.s.boss
                ? tr('Un boss apparaît !', 'A boss appears!')
                : (f.variant.announced ? tr('Un poisson ${f.variant.label.toLowerCase()} approche !', 'A ${f.variant.label.toLowerCase()} fish is coming!') : tr('Un poisson légendaire approche !', 'A legendary fish is coming!')),
            2.4,
            f.s.boss ? const Color(0xFFFF8A65) : (f.variant.announced ? f.variant.color : f.s.rarity.color));
        Feel.medium();
        if (f.s.boss) {
          Feel.cry(bossCry(f.s), volume: 0.6);
        } else {
          Feel.rare(f.variant.name);
        }
      }
    }
    for (var i = booms.length - 1; i >= 0; i--) {
      final (bx, by, age) = booms[i];
      if (age > 0.6) {
        booms.removeAt(i);
      } else {
        booms[i] = (bx, by, age + dt);
      }
    }
    for (final d in splash) {
      d[0] += d[2] * dt;
      d[1] += d[3] * dt;
      d[3] += 520 * dt;
      d[4] += dt;
    }
    _bubbleTimer -= dt;
    // Pas de traînée pendant un boss : elle gênerait la lecture de ses attaques.
    _trail.update(dt, Offset(hookX, hookY), emit: hookY > ppm && _boss == null && !_hookEaten);
    if (_bubbleTimer <= 0 && hookY > ppm && (!_hookAway || prologueEnd != null) && (trailSkinName == 'classique' || _boss != null && trailSkinName != 'aucune')) {
      _bubbleTimer = 0.12 + rng.nextDouble() * 0.2;
      // Au prologue, l'hameçon est dans la gueule du monstre : les bulles en partent.
      final from = switch (_boss) { final _BossFight b => b.mouth + Offset(0, camY), _ => Offset(hookX, hookY) };
      bubbles.add((from.dx + (rng.nextDouble() - 0.5) * 8, from.dy - 6, 0));
    }
    for (var i = bubbles.length - 1; i >= 0; i--) {
      final (bx, by, age) = bubbles[i];
      if (age > 1.6) {
        bubbles.removeAt(i);
      } else {
        bubbles[i] = (bx + sin(age * 6 + by) * 24 * dt, by - 55 * dt, age + dt);
      }
    }
    final baseFishDt = _powerOn('gel') ? 0.0 : (_powerOn('ralenti') ? dt * 0.3 : dt);
    final fishDt = baseFishDt * (stats.curses.contains('eauxDechainees') ? 1.4 : 1.0);
    for (final f in fishes) {
      if (identical(f, hooked) || caughtFish.contains(f) || _inNet(f)) continue;
      _updateFish(f, fishDt);
    }
    if (lively) encounters.animate(fishDt);
    _updateCarried(dt);
    // On recycle les poissons loin de l'écran (au-dessus, très en dessous ou partis sur les côtés).
    for (var i = fishes.length - 1; i >= 0; i--) {
      final f = fishes[i];
      if (!identical(f, hooked) &&
          !caughtFish.contains(f) &&
          !(stats.helpBoss != null && f.s.boss) &&
          (f.y < camY - 300 || (!f.s.boss && (f.y > camY + size.y * 3 || f.x < -size.x || f.x > size.x * 2)))) {
        fishes.removeAt(i);
        if (f.s.id == platformSpecies) {
          for (final o in fishes) {
            if (identical(o.carrier, f)) o.carrier = null;
          }
        }
        if (!f.s.boss && !identical(_lured, f) && _fishPool.length < _maxFishPool) {
          _fishPool.add(f);
        }
      }
    }
    chests.removeWhere((c) => !c.taken && c.y < camY - 300);

    // La caméra garde l'hameçon au tiers haut de l'écran (pendant un boss, elle suit avec retard).
    if (_boss == null) camY = hookY - size.y * 0.36;
  }

  void _updateDescent(double dt) {
    if (_alertT >= 0) return _updateAlert(dt);
    // Le filet géant se referme : rien d'autre ne bouge, et l'air ne baisse pas.
    if (_netT >= 0) return _updateNet(dt);
    if (_lureDue) {
      _lureDue = false;
      _lureRare();
    }
    if (stats.wandererId != null &&
        !_wandererDone &&
        _doubling == null &&
        _fastDropT >= _fastDropDur &&
        hookY / ppm >= stats.wandererDepth - _alertLead &&
        !boosts.holdsBoss &&
        !boosts._bossNear &&
        _bossQueue.isEmpty &&
        _shark < 0) {
      return _startAlert();
    }
    // Descente accélérée fluide (2 s) pour les départs en profondeur :
    // aucune capture, aucun boss et aucune perte d'air pendant la transition.
    if (_fastDropT < _fastDropDur) {
      _fastDropT = min(_fastDropDur, _fastDropT + dt);
      final k = Curves.easeInOutCubic.transform(_fastDropT / _fastDropDur);
      hookY = _dropFrom + (_dropTo - _dropFrom) * k;
      camY = hookY - size.y * 0.42;
      _prevDepth = hookY / ppm;
      maxDepthPx = max(maxDepthPx, hookY);
      if (_fastDropT >= _fastDropDur) {
        hookY = _dropTo;
        _prevDepth = _dropTo / ppm;
        maxDepthPx = max(maxDepthPx, hookY);
        zone = Zone.at(_prevDepth, realm);
        if (stats.helpBoss == null) nextSpawnY = hookY + stats.descentSpeed * ppm * 0.6 + 30;
      }
      return;
    }
    // Tuto du frein : il arrive après quelques secondes de descente et met le jeu en pause.
    // Première variante nouvelle à l'écran : on explique l'étoile.
    if (stats.cards.starTutorial && stats.cards.sonarLevel >= 2 && !starTutoSeen && phase == DivePhase.descending) {
      for (final f in fishes) {
        if (_isNewVariant(f) && f.y > camY + 40 && f.y < camY + size.y - 40) {
          starTutoSeen = true;
          _showBanner(tr('L\'étoile : une variante que tu n\'as pas encore. Attrape-la !', 'The star: a variant you don\'t have yet. Catch it!'), 3.5, const Color(0xFFFFD54F));
          break;
        }
      }
    }
    if (_brakeTuto == 0 && stats.cards.brakeTutorial && !brakeTutoSeen && clock > 3 && !_swipeTuto && _seaTuto == null) _brakeTuto = 1;
    if (_brakeTuto == 1) {
      _brakeTutoTime += dt;
      return;
    }
    if (_seaTuto != null) {
      _seaTutoTime += dt;
      return;
    }
    if (maxDepthPx / ppm > 900 && (!stats.hull || !stats.abyssOpen)) Sprites.loadShark();
    // Sous 1200 m sans coque renforcée (ou 2000 m sans Abysses) : le requin squelette géant avale l'hameçon,
    // et la remontée démarre dès que la moitié du requin atteint l'hameçon (0,95 s).
    if (_shark >= 0) {
      _shark += dt;
      if (_shark >= 0.95 && !_hookEaten) {
        _hookEaten = true;
        flash = 0.65;
        Feel.heavy();
        Feel.play(Sfx.echappe);
        _showBanner(
            _helpMissed
                ? tr('Boss raté : le requin squelette a avalé l\'hameçon !', 'Boss missed: the Skeleton Shark swallowed the hook!')
                : (caught ? tr('Trop profond ! Tu gardes tes prises.', 'Too deep! You keep your catches.') : tr('Trop profond pour ta coque !', 'Too deep for your hull!')),
            2.4,
            const Color(0xFFFF8A65));
        phase = DivePhase.ascending;
      }
      return;
    }
    if (!stats.hull && hookY / ppm >= trenchDepth) {
      _shark = 0;
      _showBanner(tr('Quelque chose d\'énorme approche…', 'Something huge is coming…'), 2, const Color(0xFFFF8A65));
      Feel.medium();
      return;
    }
    if (!stats.abyssOpen && hookY / ppm >= abyssDepth) {
      _shark = 0;
      _showBanner(tr('Quelque chose d\'abyssal approche…', 'Something abyssal is coming…'), 2.2, const Color(0xFFFF8A65));
      Feel.medium();
      return;
    }
    if (boosts.update(dt)) {
      if (bumpFlash > 0) bumpFlash -= dt;
      if (_bottlePop > 0) _bottlePop = max(0.0, _bottlePop - dt * 3.8);
      _spawnAhead();
      hazards.removeWhere((hz) => hz.y < camY - 300);
      return;
    }
    // La pression de la fosse (et la pression abyssale progressive sous 2000 m) : l'air baisse plus vite.
    if (!_powerOn('souffle_profond')) {
      final depthM = hookY / ppm;
      final pressMult = depthM >= abyssDepth
          ? DiveStats.abyssPressureMult(depthM, stats.pressureResist)
          : (zone.hazard == Hazard.pression ? 1 + 0.3 * (1 - stats.pressureResist) : 1.0);
      if (_friendAir > 0) {
        timeLeft += _friendAir;
        _floaters.add(_Floater(tr('+${CardDef.fmt(_friendAir)} s d\'air', '+${CardDef.fmt(_friendAir)} s of air'), hookX, hookY - 24, const Color(0xFF80DEEA), big: true));
        _friendAir = 0;
      }
      timeLeft -= dt * boosts.airMult * pressMult * (depthM > 400 ? 1 - stats.cards.deepAir : 1);
    }
    if (timeLeft <= 0) {
      timeLeft = 0;
      if (_doubling != null) {
        _forceDouble();
      } else if (caught) {
        _startFinalReel();
      } else {
        _showBanner(tr('Plus d\'air…', 'Out of air…'));
        phase = DivePhase.ascending;
      }
      return;
    }

    if (bumpTimer > 0) bumpTimer -= dt;
    if (bumpFlash > 0) bumpFlash -= dt;
    if (stunTimer > 0) stunTimer -= dt;
    if (hookCooldown > 0) hookCooldown -= dt;
    _updateCombo(dt);
    _updatePower(dt);
    _updateZone();
    // Frein : sans doigt sur l'écran, l'hameçon descend beaucoup plus lentement.
    final turbo = _powerOn('turbo');
    // Le Turbo file [DiveBoosts.reach] mètres sur sa durée, puis ralentit en douceur.
    if (turbo) {
      final seconds = slots.firstWhere((s) => s.id == 'turbo' && s.timer > 0).value;
      _turboPace = max(stats.descentSpeed * 3, DiveBoosts.reach * (1 + stats.hydro) / seconds);
    }
    final turboPart = turbo ? 1.0 : max(0.0, turboTail / turboTailTime);
    final brake = (steering && !_slowMode) || _ghost ? 1.0 : brakeFactor;
    final held = bumpTimer > 0 || stunTimer > 0 ? 0.0 : 1.0;
    final speed = stats.descentSpeed * ppm * held * boosts.speedMult * brake;
    // Ce que le Turbo ajoute s'arrête aux limites, et devant un boss déjà là.
    final rush = turboPart > 0 ? max(0.0, _turboPace * ppm * held * turboPart - speed) : 0.0;
    // Après un rebond, l'hameçon remonte un peu puis repart.
    final pushed = rush > 0 ? min(rush * dt, boosts.turboRoom) : 0.0;
    hookY = max(0, hookY + (speed + bounceVy) * dt + pushed);
    final decay = exp(-5 * dt);
    bounceVy *= decay;
    bounceVx *= decay;
    maxDepthPx = max(maxDepthPx, hookY);
    if (!_splashed && hookY > ppm * 0.3) {
      _splashed = true;
      Feel.play(Sfx.plouf, volume: 0.7);
    }

    final prevX = hookX;
    hookX += (aim - hookX) * min(1.0, stats.follow * dt * (bumpTimer > 0 ? 0.3 : 1) * (stunTimer > 0 ? 0 : 1)) + bounceVx * dt;
    _updateHazards(_powerOn('gel') ? 0.0 : (_powerOn('ralenti') ? dt * 0.3 : dt));
    hookX = boosts.hold(hookX.clamp(14.0, size.x - 14.0));
    hookVx = (hookX - prevX) / dt;
    if (lively) encounters.update(dt);

    if (_swipeTuto && hookY > ppm * 25) _swipeTuto = false;
    if (tutorial && !_tutoHookShown && fishes.any((f) => (f.y - hookY).abs() < size.y * 0.45)) {
      _tutoHookShown = true;
      _showBanner(tr('Place l\'hameçon DANS LA BOUCHE du poisson !', 'Place the hook IN THE fish\'s MOUTH!'), 4.5, const Color(0xFFFFD54F));
    }

    _spawnAhead();
    _updateTwin(dt);

    if (_chestPop > 0) _chestPop = max(0.0, _chestPop - dt * 3.8);
    if (_bottlePop > 0) _bottlePop = max(0.0, _bottlePop - dt * 3.8);

    // Coffres : on les ramasse en passant dessus (l'aimant les attire ; auto-collecte après 3 s en turbo).
    for (final c in chests) {
      if (c.taken) continue;
      final d = (Offset(c.x, c.y) - Offset(hookX, hookY)).distance;
      if (stats.cards.magnet && c.tier != ChestTier.nid && d < stats.cards.magnetRange * ppm) {
        c.pullAge += dt;
        c.x += (hookX - c.x) * min(1.0, dt * 3.8);
        c.y += (hookY - c.y) * min(1.0, dt * 3.8);
      }
      if (d < 30 || (c.pullAge >= 3.0 && c.tier != ChestTier.nid)) {
        c.taken = true;
        if (c.tier.small) {
          _bottlePop = 1.0;
        } else {
          _chestPop = 1.0;
        }
        // Anti-spam sonore : évite le crash quand plusieurs coffres arrivent d'un coup en mode turbo.
        if (clock - _lastChestSfx >= 0.14) {
          _lastChestSfx = clock;
          Feel.select();
          Feel.play(Sfx.coffre);
        }
        final text = c.tier == ChestTier.nid ? tr('Œufs de géant : de l\'or au retour !', 'Giant eggs: gold when you get back!') : c.tier.label;
        _floaters.add(_Floater(text, hookX, hookY - 30, const Color(0xFFFFD166)));
      }
    }

    for (final f in fishes) {
      if (caughtFish.contains(f) || f.mount) continue;
      // Un banc ne s'accroche pas : on le traverse.
      if (f.swarm?.school ?? false) continue;
      // Descente accélérée : seuls un boss ou une rareté annoncée se touchent encore.
      if (boosts.busy && !f.s.boss && !f.isAnnounced) continue;
      // Combo d'esquive : un poisson frôlé puis dépassé sans le toucher (jamais pendant un boost de vitesse).
      if (f.grazed && !f.touched && !f.comboCounted && f.y + f.h < hookY - 8) {
        f.comboCounted = true;
        if (!_speedBoosted) _addCombo(f);
      }
      // Fosse infinie uniquement : impossible de louper le boss du palier.
      if (stats.pitMode && !hookLocked && stats.helpBoss == null && f.s.boss && !f.wanderer && _boss == null && _shark < 0 && !caughtFish.any((x) => x.s.boss) && f.y < hookY) {
        _hookFish(f);
        return;
      }
      // Rescousse : si le joueur passe 50 m sous le boss sans l'attraper, le requin squelette avale l'hameçon.
      if (stats.helpBoss != null && f.s.boss && _boss == null && _shark < 0 && !caughtFish.any((x) => x.s.boss) && f.y < hookY) {
        Sprites.loadShark();
        if (hookY - f.y >= 50 * ppm) {
          _helpMissed = true;
          _shark = 0;
          _showBanner(tr('Trop tard : le requin squelette arrive !', 'Too late: the Skeleton Shark is coming!'), 2, const Color(0xFFFF8A65));
          Feel.medium();
          return;
        }
      }
      if ((f.y - hookY).abs() > 120) {
        f.tapping = false;
        continue;
      }
      final ex = (hookX - f.x) / (f.len * 0.48), ey = (hookY - f.y) / (f.h * 0.5);
      // En boost de vitesse (turbo, pilote auto, élan/courant/lave/grotte…), aucune esquive ne compte.
      final grazeLim = 3.2 * stats.cards.grazeRangeMult * stats.cards.grazeRangeMult;
      if (!_speedBoosted && ex * ex + ey * ey < grazeLim) f.grazed = true;
      final big = _powerOn('gros_hamecon');
      final sticky = slots.where((p) => p.id == 'hamecon_collant' && p.timer > 0).firstOrNull;
      // La bouche d'un boss est plus grande, à sa taille.
      final reach = stats.mouthRadius * (big ? 2.4 : 1) * (sticky?.value ?? 1) * (f.s.boss ? 1.8 : 1);
      final mouthHit = (f.mouth - Offset(hookX, hookY)).distance < reach || f.tentacleTop(hookX, hookY, reach);
      // Un boss se combat dès qu'on le touche. Gros hameçon : n'importe quelle partie accroche.
      final anyPart = stats.cards.anyPartHooks || big || f.s.boss;
      if (prehistoric) {
        // Un prédateur qui fonce ne se laisse pas accrocher : il mord.
        if (f.charge > 0 || f.windup > 0) continue;
        final touching = mouthHit || f.bodyContains(hookX, hookY);
        // Tout contact avec la carapace est un coup, d'où qu'il vienne, coquille refermée ou non : jamais un choc.
        if (touching && !_ghost && f.shell > 0) {
          if (!f.tapping) {
            f.tapping = true;
            hookCooldown = max(hookCooldown, 0.25);
            bounceVy = -max(bounceSpeed * 0.85, speed * 1.25);
            bounceVx = (hookX < f.x ? -1 : 1) * 120;
            f.touched = true;
            f.shell--;
            f.crack = 0.4;
            if (f.shell == 0) {
              f.closedT = 0;
              _floaters.add(_Floater(tr('Carapace percée !', 'Shell broken!'), hookX, hookY - 28, const Color(0xFFFFF3E0), big: true));
              _shellEcho(f);
            } else {
              _floaters.add(_Floater(tr('Crac ! Encore ${f.shell}', 'Crack! ${f.shell} to go'), hookX, hookY - 24, const Color(0xFFFFF3E0)));
            }
            Feel.medium();
          }
          continue;
        }
        // Le contact du dernier coup dure encore : ni choc ni prise tant que l'hameçon n'est pas ressorti.
        if (!touching) f.tapping = false;
        if (f.tapping) continue;
      }
      // Juste après une prise, l'hameçon n'accroche pas encore le suivant ; un boss, si : sinon il rebondissait dessus.
      if (!hookLocked && (hookCooldown <= 0 || f.s.boss) && !_ghost && (mouthHit || (anyPart && f.bodyContains(hookX, hookY)))) {
        _hookFish(f);
        return;
      }
      if (bumpTimer <= 0 && !boosts.busy && f.bodyContains(hookX, hookY)) {
        // Turbo et pilote automatique : on traverse sans choc.
        if (_ghost || _powerOn('pilote_auto')) continue;
        if (_absorbHit()) {
          bumpTimer = 0.45;
          f.touched = true;
          Feel.light();
          continue;
        }
        // Toucher le corps ne ferre pas : l'hameçon rebondit, et on perd un peu d'air.
        f.touched = true;
        _breakCombo();
        bumpTimer = 0.45;
        bumpFlash = 0.35;
        bounceVy = -bounceSpeed;
        bounceVx = (hookX < f.x ? -1 : 1) * 140;
        targetX = (hookX + (hookX < f.x ? -1 : 1) * 30).clamp(14.0, size.x - 14.0);
        timeLeft = max(0.0, timeLeft - bounceTimeCost * stats.cards.hitCost * (hookY / ppm >= hadalDepth ? 2.0 : 1.0));
        Feel.light();
        Feel.play(Sfx.rebond);
      }
    }
  }

  void _spawnAhead() {
    while (nextSpawnY < hookY + size.y * 1.1) {
      if (fixedSea) {
        nextSpawnY = _spawnSlot(nextSpawnY, _slot++, fishes.length < 48);
        continue;
      }
      // Au-delà de 32 poissons actifs, on laisse l'écran respirer.
      if (fishes.length < 32 && !encounters.covers(nextSpawnY)) _spawn(nextSpawnY);
      nextSpawnY += _spawnGap(nextSpawnY / ppm) / stats.cards.fishDensity * (boosts.crowded(nextSpawnY) ? 0.55 : 1);
    }
  }

  /// Une apparition de la mer fixe ; rend la profondeur (pixels) de la suivante. L'écart se tire avant le reste,
  /// pour ne dépendre que du numéro de l'apparition.
  double _spawnSlot(double y, int slot, bool room) {
    final live = rng;
    rng = Random(_seaSeed! * 1009 + slot);
    final next = y + (_spawnGap(y / ppm) / 1.75) / stats.cards.fishDensity;
    if (room) _spawn(y);
    rng = live;
    return next;
  }

  /// La plus belle prise possible de la mer fixe : les meilleurs poissons jusqu'à [depth] mètres, un par crochet.
  /// Rejoue les apparitions depuis la surface, puis remet la scène comme elle était.
  int _seaBest(double depth) {
    final fish = fishes.length, traps = hazards.length, loot = chests.length, help = _lastHelp;
    final points = <int>[];
    var y = _seaStart;
    for (var slot = 0; y / ppm <= depth; slot++) {
      y = _spawnSlot(y, slot, true);
      points.addAll([for (final f in fishes.skip(fish)) rarePoints(f.s.rarity, f.variant, f.mutation)]);
      fishes.length = fish;
    }
    hazards.length = traps;
    chests.length = loot;
    _lastHelp = help;
    points.sort((a, b) => b - a);
    return points.take(stats.cards.hooks).fold(0, (a, b) => a + b);
  }

  /// Densité de poissons selon la profondeur (0 = eau vide, 1 = zone riche). Fixe pour une profondeur donnée.
  /// La plupart du temps l'eau est calme ; de temps en temps, une zone riche oblige à slalomer.
  /// Sous la surface, une densité égale : un banc à 0 m puis plus rien à 20 m déplaisait (joueur, 28/12).
  static double densityAt(double depth) {
    final wave = max(0.0, sin(depth / 16 + 1.5 * cos(depth / 43)));
    final rich = (0.2 + 0.8 * pow(wave, 4)).clamp(0.2, 1.0);
    final k = ((depth - 30) / 20).clamp(0.0, 1.0);
    return 0.55 + (rich - 0.55) * k;
  }

  /// Espace entre deux apparitions : légèrement élargi pour garder la scène lisible.
  double _spawnGap(double depth) => ppm * (2.3 + 4.6 * (1 - densityAt(depth))) * (0.75 + rng.nextDouble() * 0.6);

  Species? _pickSpecies(double depth) {
    final inAbyss = depth >= abyssDepth && stats.abyssOpen;
    final d = inAbyss ? min(depth, 4080.0) : min(depth, abyssDepth - 10);
    var pool = allSpecies
        .where((s) => !s.boss && s.world == realm && (inAbyss ? s.minDepth >= abyssDepth : s.minDepth < abyssDepth) && d >= s.minDepth && d <= s.maxDepth)
        .toList();
    if (pool.isEmpty && inAbyss) {
      pool = allSpecies.where((s) => !s.boss && s.world == realm && s.minDepth >= abyssDepth).toList();
    }
    if (stats.pitMode) {
      for (final s in allSpecies) {
        if (!s.boss && s.world == realm && s.rarity == Rarity.legendaire && !pool.contains(s)) {
          pool.add(s);
        }
      }
    }
    if (pool.isEmpty) return null;
    // Les appâts favorisent les raretés ou une espèce précise.
    final fx = stats.cards;
    double weight(Species s) =>
        s.rarity.weight *
        (s.rarity.index >= Rarity.rare.index ? fx.rareWeight : 1) *
        (stats.pitMode && s.rarity == Rarity.legendaire ? 3.5 : 1) *
        (s.id == fx.favoredSpecies ? fx.favoredWeight : 1) *
        (s.id == fx.wanted ? 1.5 : 1);
    final total = pool.fold<double>(0, (a, s) => a + weight(s));
    var r = rng.nextDouble() * total;
    for (final c in pool) {
      r -= weight(c);
      if (r <= 0) return c;
    }
    return pool.last;
  }

  final List<SwimmingFish> _fishPool = [];
  static const int _maxFishPool = 40;

  final List<_Floater> _floaterPool = [];
  static const int _maxFloaterPool = 30;

  void _spawnFloater(String text, double x, double y, Color color, {bool big = false}) {
    if (_floaterPool.isNotEmpty) {
      final fl = _floaterPool.removeLast()..reset(text, x, y, color, big: big);
      _floaters.add(fl);
    } else {
      _floaters.add(_Floater(text, x, y, color, big: big));
    }
  }

  int _starsOf(Species s) => masteryStars(s, stats.cards.catchCounts?[s.id] ?? 0);

  /// Les espèces bien maîtrisées apparaissent plus souvent mutées.
  double _mutationLuck(Species s) => stats.cards.mutationLuck * masteryMutationMult(s, stats.cards.catchCounts?[s.id] ?? 0);

  SwimmingFish _makeFish(Species s, double x, double y, double dir, double speed) {
    // Les boss n'ont ni variante ni mutation.
    final variant = s.boss ? Variant.normal : Variant.roll(rng, stats.cards.variantLuck * (stats.cards.masteredVariants.contains(s.id) ? 2 : 1));
    final mutation = s.boss ? Mutation.aucune : Mutation.roll(rng, _mutationLuck(s));
    final len = (s.length * fishScale * (0.85 + rng.nextDouble() * 0.3) * mutation.sizeMult).clamp(14.0, size.x * 0.45);
    final SwimmingFish f;
    if (_fishPool.isNotEmpty) {
      f = _fishPool.removeLast()
        ..reset(s, x, y, dir, speed, len, variant: variant, mutation: mutation)
        ..wobble = rng.nextDouble() * 6;
    } else {
      f = SwimmingFish(s, x, y, dir, speed, len, variant: variant, mutation: mutation)..wobble = rng.nextDouble() * 6;
    }
    if (prehistoric && !s.boss) _setupPrehistoric(f);
    if (_powerOn('eclat_inedit') && !s.boss) _forceNewTraits(f);
    fishes.add(f);
    return f;
  }

  /// Éclat inédit : donne une variante et une mutation encore jamais découvertes pour cette espèce.
  void _forceNewTraits(SwimmingFish f) {
    if (f.s.boss) return;
    final missV = [
      for (final v in Variant.values)
        if (v != Variant.normal &&
            !stats.cards.knownVariants.contains('${f.s.id}:${v.name}') &&
            !_diveNewVariants.contains('${f.s.id}:${v.name}'))
          v,
    ];
    if (missV.isNotEmpty) {
      final cur = '${f.s.id}:${f.variant.name}';
      if (f.variant == Variant.normal || stats.cards.knownVariants.contains(cur) || _diveNewVariants.contains(cur)) {
        f.variant = missV[rng.nextInt(missV.length)];
      }
    }
    final missM = [
      for (final m in Mutation.values)
        if (m != Mutation.aucune &&
            !stats.cards.knownMutations.contains('${f.s.id}:${m.name}') &&
            !_diveNewMutations.contains('${f.s.id}:${m.name}'))
          m,
    ];
    if (missM.isNotEmpty) {
      final cur = '${f.s.id}:${f.mutation.name}';
      if (f.mutation == Mutation.aucune || stats.cards.knownMutations.contains(cur) || _diveNewMutations.contains(cur)) {
        f.mutation = missM[rng.nextInt(missM.length)];
      }
    }
  }

  /// Mécaniques de la mer préhistorique, réglées à l'apparition.
  void _setupPrehistoric(SwimmingFish f) {
    final id = f.s.id;
    // Prédateurs moins fréquents pour laisser le joueur pêcher et esquiver.
    f.angry = angrySpecies.contains(id) && rng.nextDouble() < 0.06;
    f.calm = f.angry && rng.nextDouble() < stats.cards.truceChance;
    f.chargeCd = 2 + rng.nextDouble() * 3;
    f.shell = armoredSpecies.contains(id) ? stats.shellHits : 0;
    f.cocoon = bubbleSpecies.contains(id) && rng.nextDouble() < 0.11 ? 0 : null;
  }

  /// Le géant plateforme porte quelques petits poissons sur son dos, à cueillir un par un.
  void _spawnRiders(SwimmingFish giant) {
    final depth = giant.y / ppm;
    final pool = allSpecies
        .where((s) =>
            s.world == realm &&
            !s.boss &&
            s.rarity.index <= Rarity.rare.index &&
            s.id != platformSpecies &&
            !angrySpecies.contains(s.id) &&
            !armoredSpecies.contains(s.id) &&
            s.length < 120 &&
            depth >= s.minDepth - 120 &&
            depth <= s.maxDepth + 120)
        .toList();
    if (pool.isEmpty) return;
    final n = 3 + rng.nextInt(3);
    for (var i = 0; i < n; i++) {
      final sp = pool[rng.nextInt(pool.length)];
      final r = _makeFish(sp, giant.x, giant.y, giant.dir, 0);
      r
        ..carrier = giant
        ..len = max(r.len, 36)
        ..cocoon = null
        ..rideDx = giant.len * (-0.32 + 0.6 * (i + 0.5) / n);
    }
  }

  void _spawn(double y) {
    final depth = y / ppm;
    final s = _pickSpecies(depth);
    if (s == null) return;
    final span = size.x * (1 + 2 * roamOutside);
    // La plupart apparaissent dans le champ, quelques-uns arrivent de l'extérieur.
    final x0 = rng.nextDouble() < 0.75 ? size.x * (0.05 + 0.9 * rng.nextDouble()) : -size.x * roamOutside + rng.nextDouble() * span;
    final dir = rng.nextBool() ? 1.0 : -1.0;
    final speed = s.speed * (0.8 + rng.nextDouble() * 0.4) * (fixedSea ? 1.85 : 1.0);

    // Dans les zones riches, les poissons communs nagent souvent en banc.
    final school = s.rarity.index <= Rarity.peuCommun.index && densityAt(depth) > 0.6 && rng.nextDouble() < 0.3;
    final count = school ? ((3 + rng.nextInt(4)) * (1 + stats.cards.schoolBonus)).round() : 1;
    SwimmingFish? f;
    for (var i = 0; i < count; i++) {
      f = _makeFish(
        s,
        x0 - dir * i * (18 + rng.nextDouble() * 16),
        y + (rng.nextDouble() - 0.5) * (school ? ppm * 2.2 : 0),
        dir,
        speed,
      );
    }
    // Une rareté apparaît toujours dans le champ, pour que le joueur la voie, mais plus bas : on a le temps de la voir venir.
    if (f!.isAnnounced) {
      f.x = size.x * (0.15 + 0.7 * rng.nextDouble());
      f.y += size.y * 0.5;
    }
    if (prehistoric && s.id == platformSpecies) {
      // Le géant passe lentement dans le champ, ses passagers sur le dos.
      f.x = f.dir > 0 ? -f.len * 0.3 : size.x + f.len * 0.3;
      f.speed = min(f.speed, 30);
      f.len = size.x * 0.85;
      _spawnRiders(f);
    }

    if (!boosts.covers(y) && !encounters.quiet(y)) _spawnHazard(y);

    // Coffres et bouteilles, plus gros en profondeur.
    // Les bouteilles sont fréquentes ; un vrai coffre est dix fois plus rare, et vaut dix fois plus.
    if (rng.nextDouble() < 0.035 * stats.cards.chestChance) {
      final better = stats.cards.betterChests ? 1.6 : 1.0;
      var tier = ChestTier.bouteille;
      if (depth >= ChestTier.grosCoffre.minDepth && rng.nextDouble() < 0.25 * better) {
        tier = ChestTier.grosCoffre;
      } else if (depth >= ChestTier.coffre.minDepth && rng.nextDouble() < 0.5 * better) {
        tier = ChestTier.coffre;
      }
      if (tier == ChestTier.bouteille || rng.nextDouble() < ChestTier.rarity) {
        chests.add(Chest(tier, 30 + rng.nextDouble() * (size.x - 60), y + ppm * 0.7));
      }
    }
  }

  /// Les poissons ferrés et les coffres suivent l'hameçon.
  void _updateCarried(double dt) {
    for (var i = 0; i < caughtFish.length; i++) {
      final f = caughtFish[i];
      f.wobble += dt * 10;
      f.x = hookX;
      f.y = hookY + 20 + i * 30;
    }
    var j = 0;
    final dropAll = phase == DivePhase.ascending && !caught && !stats.cards.keepChestsWithoutFish;
    for (final c in chests) {
      c.bob += dt * 3;
      if (!c.taken) continue;
      if (dropAll && !c.dropped) {
        // Sans poisson, les trésors se décrochent : on voit qu'on remonte bredouille.
        c.dropped = true;
        c.vy = -60;
        _floaters.add(_Floater(tr('Décroché !', 'Unhooked!'), c.x, c.y - 10, const Color(0xFFFF8A65)));
      }
      if (c.dropped) {
        c.vy += 520 * dt;
        c.y += c.vy * dt;
        c.spin += dt * 2.5;
        continue;
      }
      // Accrochés au fil, juste au-dessus de l'hameçon.
      c.x = hookX + 14;
      c.y = hookY - 22 - j * 24;
      j++;
    }
  }

  void _updateFish(SwimmingFish f, double dt) {
    // Un banc ou une escorte se déplace d'un seul bloc (voir [DiveEncounters]).
    if (f.swarm != null) return;
    if (prehistoric && _updatePrehistoric(f, dt)) return;
    f.wobble += dt * (4 + f.speed / 30);
    var speed = f.speed * (f.cocoon != null ? 0.35 : 1) * (f.closedT > 0 ? 0.25 : 1);
    if (f.fleeTimer > 0) {
      f.fleeTimer -= dt;
      speed *= 2.2;
    }
    // Les poissons rares fuient un hameçon qui arrive trop vite.
    if (phase == DivePhase.descending &&
        f.s.rarity.index >= Rarity.rare.index &&
        f.fleeTimer <= 0 &&
        (Offset(f.x, f.y) - Offset(hookX, hookY)).distance < 130 &&
        hookVx.abs() > 380) {
      f.dir = f.x > hookX ? 1 : -1;
      f.fleeTimer = 0.8;
    }
    if (f.s.erratic) {
      f.turnTimer -= dt;
      if (f.turnTimer <= 0) {
        if (rng.nextDouble() < 0.5) f.dir = -f.dir;
        f.turnTimer = 0.6 + rng.nextDouble() * 1.6;
      }
    }
    final ash = f.ashX;
    if (ash != null) {
      f.x += f.dir * 10 * dt;
      if ((f.x - ash).abs() > 26) f.dir = f.x > ash ? -1 : 1;
      return;
    }
    f.x += f.dir * speed * dt;
    // Ils sortent du champ, puis finissent par faire demi-tour et revenir.
    final out = f.isAnnounced ? -f.len * 0.6 : size.x * roamOutside;
    if (f.x < -out && f.dir < 0) f.dir = 1;
    if (f.x > size.x + out && f.dir > 0) f.dir = -1;
  }

  // --- Mer préhistorique ---

  /// Pour les tests : fait apparaître une espèce près de l'hameçon.
  @visibleForTesting
  SwimmingFish debugSpawn(Species s, double dx, double dy) {
    final f = _makeFish(s, hookX + dx, hookY + dy, 1, 0);
    if (s.id == platformSpecies) {
      f.len = size.x * 0.85;
      _spawnRiders(f);
    }
    return f;
  }

  /// Combat en cours, pour les essais automatiques : où mettre le doigt, s'il faut taper,
  /// ou taper en rythme (l'endroit est donné [_ForgeFight.lead] secondes à l'avance), et la barre de capture.
  @visibleForTesting
  ({Offset? at, bool tap, bool beat, double capture})? get debugFight => switch (_boss) {
        final _BossFight b => (at: b.ideal(), tap: true, beat: false, capture: b.capture),
        final _LandFight b => (at: null, tap: false, beat: false, capture: b.capture),
        final _HuntFight b => (at: b.ideal(), tap: b is _BlindFight || b is _ChimneyFight, beat: b is _HammerFight || b is _HeartFight || b is _VolcanicPulseRingFight || b is _VolcanicReverseRingFight, capture: b.capture),
        _ => null,
      };

  /// Résultat du dernier combat de boss (mesure des temps des étoiles).
  @visibleForTesting
  void debugReel() => _startFinalReel();

  @visibleForTesting
  void debugShark() {
    phase = DivePhase.ascending;
    _shark = 0;
    Sprites.loadShark();
  }

  @visibleForTesting
  BossResult? get debugResult => _bossResult;

  /// Lance tout de suite le combat contre ce boss (essai depuis les réglages, tests).
  void startBossTrial(Species s) {
    if (!_ready) _init();
    _trial = true;
    hookY = s.minDepth * ppm;
    camY = hookY - size.y * 0.36;
    final f = SwimmingFish(s, hookX, hookY + 30, 1, s.speed * 0.5, min(s.length * 0.75, size.x * 0.62));
    fishes.add(f);
    _hookFish(f);
  }

  /// Renvoie true si le poisson a déjà bougé (porté, attiré, en colère).
  bool _updatePrehistoric(SwimmingFish f, double dt) {
    if (f.crack > 0) f.crack -= dt;
    // Passager du géant plateforme : il suit son dos.
    final c = f.carrier;
    if (c != null) {
      if (!fishes.contains(c) || caughtFish.contains(c)) {
        f.carrier = null;
        f.speed = 40 + rng.nextDouble() * 30;
      } else {
        f.dir = c.dir;
        f.x = c.x + c.dir * f.rideDx;
        f.y = c.y - c.h * 0.5 - f.h * 0.3;
        f.wobble += dt * 2;
        return true;
      }
    }
    final toHook = Offset(hookX - f.x, hookY - f.y);
    final dist = toHook.distance;
    final descending = phase == DivePhase.descending;
    // L'ammonite rentre dans sa coquille quand l'hameçon arrive par devant.
    if (shellSpecies.contains(f.s.id)) {
      if (f.closedT > 0) f.closedT -= dt;
      // Coquille percée, elle ne se referme plus : sa bouche est devant, on ne pourrait jamais l'accrocher.
      if (f.shell > 0 && descending && toHook.dx * f.dir > 0 && dist < f.len * 0.5 + 70) f.closedT = 1.1;
    }
    // La première carapace : elle est expliquée avant que l'hameçon l'atteigne.
    if (f.shell > 0 && descending && f.y > hookY + 40 && f.y - camY < size.y * 0.8) {
      seaTuto(SeaTuto.carapace, () => Offset(f.x, f.y - camY));
    }
    // Un poisson qui a déjà une variante et une mutation n'a jamais de cocon : il n'aurait plus rien à y gagner.
    if (f.variant != Variant.normal && f.mutation != Mutation.aucune) f.cocoon = null;
    // Cocon : il éclot si l'hameçon reste près de lui (le frein aide).
    if (f.cocoon != null) {
      final near = descending && dist < f.len * 0.5 + 75;
      f.cocoon = (f.cocoon! + (near ? dt * stats.cards.catalyst / 3.2 : -dt * 0.08)).clamp(0.0, 1.0);
      if (f.cocoon! >= 1) _hatch(f);
    }
    // Écho d'une carapace percée : les poissons voisins viennent voir.
    if (f.lureT > 0) {
      f.lureT -= dt;
      final d = Offset(f.lureX - f.x, f.lureY - f.y);
      if (d.distance > 6) {
        final v = d / d.distance * 110;
        f.x += v.dx * dt;
        f.y += v.dy * dt;
        f.dir = d.dx >= 0 ? 1 : -1;
      }
      f.wobble += dt * 8;
      return true;
    }
    // Prédateur en colère : il repère l'hameçon chargé, se fâche, puis fonce en ligne droite (esquivable).
    if (!f.angry || f.calm || !descending) return false;
    if (f.chargeCd > 0) f.chargeCd -= dt;
    if (f.charge > 0) {
      f.charge -= dt;
      f.x += f.chargeVx * dt;
      f.y += f.chargeVy * dt;
      f.dir = f.chargeVx >= 0 ? 1 : -1;
      f.wobble += dt * 14;
      if ((f.mouth - Offset(hookX, hookY)).distance < 22) {
        _predatorBite(f);
        return true;
      }
      // Trop haut, trop loin ou attaque ratée : il abandonne définitivement et s'en va.
      if (f.y < camY + 36 || f.y < hookY - 75 || dist > 250 || f.charge <= 0) {
        f
          ..angry = false
          ..charge = 0
          ..fleeTimer = 2.0
          ..dir = f.x >= hookX ? 1 : -1;
        // Esquivé de justesse : l'Élan se remplit d'un coup.
        final close = dist < 110;
        _spawnFloater(close ? tr('Esquivé de justesse !', 'Close call!') : tr('Esquivé !', 'Dodged!'), hookX, hookY - 30, const Color(0xFF80DEEA), big: close);
        if (close) boosts.addElan(1);
        Feel.light();
      }
      return true;
    }
    if (f.windup > 0) {
      f.windup -= dt;
      f.dir = toHook.dx >= 0 ? 1 : -1;
      f.wobble += dt * 10;
      if (f.windup <= 0) {
        final d = max(1.0, dist);
        final spd = 155 + f.speed * 0.6;
        f
          ..charge = 0.95
          ..chargeVx = toHook.dx / d * spd
          ..chargeVy = toHook.dy / d * spd;
      }
      return true;
    }
    final otherAttacking = fishes.any((o) => !identical(o, f) && (o.windup > 0 || o.charge > 0));
    if (!otherAttacking && f.chargeCd <= 0 && dist < 170 && f.y > camY + 50 && !boosts.busy && !f.mount) {
      f.windup = 0.65;
      if (stats.cards.predatorTutorial && !predatorTutoSeen && seaTuto(SeaTuto.predateur, () => Offset(f.x, f.y - camY))) {
        predatorTutoSeen = true;
      }
      Feel.light();
      return true;
    }
    return false;
  }

  /// Un prédateur mord l'hameçon : de l'air et de l'Élan perdus (sauf si la cage tient), puis il s'en va.
  void _predatorBite(SwimmingFish f) {
    f
      ..angry = false
      ..charge = 0
      ..chargeCd = 7
      ..dir = -f.dir
      ..fleeTimer = 2.0;
    if (rng.nextDouble() < stats.cageChance) {
      _spawnFloater(tr('La cage tient !', 'The cage holds!'), hookX, hookY - 30, const Color(0xFF80DEEA), big: true);
      Feel.medium();
      return;
    }
    if (_absorbHit()) return;
    timeLeft = max(0.0, timeLeft - 2.0 * stats.cards.hitCost);
    boosts.elan = 0;
    _breakCombo();
    bumpFlash = 0.4;
    flash = max(flash, 0.2);
    _spawnFloater(tr('Mordu !', 'Bitten!'), hookX, hookY - 30, const Color(0xFFFF5252), big: true);
    Feel.heavy();
    Feel.play(Sfx.rebond);
  }

  /// Carapace percée : avec l'Écho de coquille, les poissons voisins viennent vers l'hameçon.
  void _shellEcho(SwimmingFish f) {
    final r = stats.cards.echoRange * ppm;
    if (r <= 0) return;
    var n = 0;
    for (final o in fishes) {
      if (identical(o, f) || o.s.boss || caughtFish.contains(o) || o.carrier != null) continue;
      if ((Offset(o.x, o.y) - Offset(f.x, f.y)).distance > r) continue;
      o
        ..lureT = 2.5
        ..lureX = f.x + (rng.nextDouble() - 0.5) * 40
        ..lureY = f.y + (rng.nextDouble() - 0.5) * 30;
      n++;
    }
    if (n > 0) _floaters.add(_Floater(tr('Écho !', 'Echo!'), f.x, f.y - 40, const Color(0xFFB2EBF2)));
  }

  /// Le cocon s'ouvre : le poisson garde son espèce et gagne ce qui lui manque, variante ou mutation (l'une des deux au
  /// hasard s'il n'a ni l'une ni l'autre ; les cartes de cocon peuvent ajouter l'autre). Avec l'Évolution légendaire,
  /// il peut devenir un boss.
  void _hatch(SwimmingFish f) {
    f.cocoon = null;
    final fx = stats.cards;
    if (fx.bossEvolve > 0 && fx.bosses && rng.nextDouble() < fx.bossEvolve) {
      final bosses = bossLadderOf(realm)
          .where((b) => (stats.apexMode ? !stats.apexBossesBeaten.contains(b.id) : !fx.bossesBeaten.contains(b.id)) && !_bossSpawned.contains(b.id))
          .toList();
      if (bosses.isNotEmpty) {
        final b = bosses[rng.nextInt(bosses.length)];
        _bossSpawned.add(b.id);
        f
          ..s = b
          ..len = min(b.length * 0.75, size.x * 0.62)
          ..variant = Variant.normal
          ..angry = false
          ..shell = 0
          ..wobble = 0;
        flash = max(flash, 0.5);
        _floaters.add(_Floater(tr('Évolution légendaire ! ${b.name}', 'Legendary evolution! ${b.name}'), f.x, f.y - 40, const Color(0xFFFFD166), big: true));
        Feel.heavy();
        return;
      }
    }
    var variant = f.variant, mutation = f.mutation;
    if (variant == Variant.normal && (mutation != Mutation.aucune || rng.nextBool())) {
      variant = Variant.rollSure(rng);
    } else if (mutation == Mutation.aucune) {
      mutation = Mutation.rollSure(rng);
    }
    if (mutation == Mutation.aucune && rng.nextDouble() < fx.sizeCocoon) {
      mutation = rng.nextBool() ? Mutation.geant : Mutation.minuscule;
    }
    if (variant == Variant.normal && rng.nextDouble() < fx.mutantCocoon) {
      variant = Variant.values[1 + rng.nextInt(Variant.values.length - 1)];
    }
    final gained = [if (mutation != f.mutation) mutation.label, if (variant != f.variant) variant.label].join(' ');
    final color = variant != f.variant ? variant.color : const Color(0xFFC5E1A5);
    if (mutation != f.mutation) f.len = (f.len * mutation.sizeMult).clamp(14.0, size.x * 0.6);
    f
      ..variant = variant
      ..mutation = mutation;
    flash = max(flash, 0.25);
    _floaters.add(_Floater(tr('$gained !', '$gained!'), f.x, f.y - 40, color, big: true));
    Feel.medium();
  }

  /// Profondeur à partir de laquelle Sang de magma agit.
  static const magmaDepth = 700.0;

  /// Mer d'éclipse : 5 s de lumière, puis le noir, plus long avec le Prisme astral.
  /// Un poisson accroché dans le noir vaut le double.
  late final double _eclipseShift = rng.nextDouble() * 5;
  bool _wasInEclipse = false;
  double _eclipseFade = 0;

  double get _eclipseLen => 5 * stats.astralWindow;
  double get _eclipseCycle => 5 + _eclipseLen;

  bool get _inEclipse {
    if (realm != 3 || zone.hazard != Hazard.eclipse) return false;
    // La première éclipse n'arrive pas toujours au même moment.
    return (clock + _eclipseShift) % _eclipseCycle >= 5;
  }

  /// Secondes restantes dans l'éclipse en cours (0 hors éclipse).
  double get _eclipseLeft {
    if (!_inEclipse) return 0;
    return max(0.0, _eclipseCycle - ((clock + _eclipseShift) % _eclipseCycle));
  }

  /// Un météore vient d'être frôlé (carte Comète dorée) : le prochain poisson accroché vaut plus.
  bool _meteorGold = false;

  // --- Ferrage ---

  /// Met un poisson sur la ligne, avec sa valeur. [quiet] : sans les textes qui s'envolent (le filet en prend trop).
  void _take(SwimmingFish f, {bool quiet = false}) {
    caughtFish.add(f);
    if (_powerOn('eclat_inedit') && !f.s.boss) _forceNewTraits(f);
    if (!f.s.boss) {
      if (f.variant != Variant.normal) _diveNewVariants.add('${f.s.id}:${f.variant.name}');
      if (f.mutation != Mutation.aucune) _diveNewMutations.add('${f.s.id}:${f.mutation.name}');
    }
    if (_goldenNext > 0) {
      if (!f.s.boss && f.variant.index < Variant.dore.index && rng.nextDouble() < _goldenNext) {
        f.variant = Variant.dore;
        _floaters.add(_Floater(tr('Doré !', 'Golden!'), hookX, hookY - 40, const Color(0xFFFFD166), big: true));
      }
      _goldenNext = 0;
    }
    if (_twinNext > 0) {
      f.twin = _twinNext;
      _twinNext = 0;
      _floaters.add(_Floater('×2 !', hookX, hookY - 40, const Color(0xFFFFD166), big: true));
    }
    // Sous 2000 m (Abysses / monde étendu) : bonus de profondeur mesuré.
    final below = max(0.0, f.y / ppm - abyssDepth);
    final abyssMult = below > 0 ? 1.0 + 0.08 * (below / 100) : 1.0;
    f.mult = lootMult * abyssMult * (f.wanderer ? wandererLoot : 1);
    // Harpon d'os, niveaux 4 et 5 : les carapacés rapportent plus.
    if (armoredSpecies.contains(f.s.id)) f.mult *= stats.shellLootMult;
    if (realm == 2 && f.y / ppm >= magmaDepth) f.mult *= stats.cards.magmaMult;
    if (_inEclipse) {
      f.mult *= 2 * (1 + stats.cards.eclipseGold);
      if (!quiet) _floaters.add(_Floater(tr('Éclipse ! Valeur ×2', 'Eclipse! Value ×2'), hookX, hookY - 58, const Color(0xFFB388FF), big: true));
    }
    if (_meteorGold && !f.s.boss) {
      _meteorGold = false;
      f.mult *= 1 + stats.cards.meteorGold;
      _floaters.add(_Floater(tr('Comète dorée !', 'Golden comet!'), hookX, hookY - 76, const Color(0xFFFFD166), big: true));
    }
  }

  /// Un poisson mord : il reste accroché, et on continue de descendre tant qu'il reste des crochets.
  /// Le ferrage se fait une seule fois, quand les crochets sont pleins ou que l'air manque.
  void _hookFish(SwimmingFish f) {
    // Quitte ou double : on ne pêche plus que le boss annoncé.
    if (_doubling != null && !f.s.boss) return;
    _take(f);
    hookCooldown = 0.8;
    // Pas pour un boss : figé par sa présentation et sa consigne, le zoom partait quand on les touchait (Romain, 27/12).
    if ((!f.s.boss || prologueEnd != null) && (f.s.boss || f.s.rarity.index >= Rarity.epique.index || f.variant.announced)) {
      _slowMo = _slowMoLen;
      flash = max(flash, 0.35);
    }
    if (f.s.boss) {
      // Un boss se combat tout de suite, quels que soient les crochets restants.
      Feel.play(Sfx.accroche);
      Feel.heavy();
      _startFinalReel();
      return;
    }
    Feel.medium();
    Feel.play(Sfx.accroche);
    final left = stats.cards.hooks - caughtFish.length;
    if (left > 0 && timeLeft > 1) {
      _showBanner(tr('Accroché ! Encore $left crochet${left > 1 ? 's' : ''}', 'Hooked! $left hook${left > 1 ? 's' : ''} left'));
      bumpTimer = 0.4;
    } else {
      _startFinalReel();
    }
  }

  /// Le plus coriace des poissons accrochés : c'est lui qu'il faut ferrer.
  /// Variante encore jamais attrapée d'une espèce connue (marquée d'une étoile).
  bool _isNewVariant(SwimmingFish f) =>
      spectating ? liveStar.contains(f.uid) : _isMyNewVariant(f);

  bool _isMyNewVariant(SwimmingFish f) =>
      f.variant != Variant.normal &&
      stats.cards.known.contains(f.s.id) &&
      !stats.cards.knownVariants.contains('${f.s.id}:${f.variant.name}');

  /// Une variante passe toujours devant un poisson normal (plus rare), puis la difficulté départage.
  SwimmingFish get _hardest => caughtFish.where((f) => f != _trophy).reduce((a, b) {
        // Un boss accroché passe toujours en premier : c'est lui qu'on combat.
        if (a.s.boss != b.s.boss) return b.s.boss ? b : a;
        if (a.variant.index != b.variant.index) return b.variant.index > a.variant.index ? b : a;
        return _difficultyOf(b) > _difficultyOf(a) ? b : a;
      });

  /// Difficulté du combat : rareté, variante, profondeur et taille. Elle joue sur la vitesse
  /// et la nervosité du poisson dans la barre, pas sur la vitesse de remplissage de la jauge.
  double _difficultyOf(SwimmingFish f) {
    final depth = (f.y / ppm).clamp(0.0, 1000.0);
    final size = (log(f.s.sizeCm * f.mutation.sizeMult / 40) / ln10).clamp(-0.5, 1.5);
    // Une variante compte comme des rangs de rareté en plus : argenté +1, doré +2, arc-en-ciel +3...
    final rank = f.s.rarity.index + f.variant.index;
    final rarityDiff = rank < Rarity.values.length
        ? Rarity.values[rank].difficulty
        : Rarity.legendaire.difficulty * pow(1.3, rank - Rarity.values.length + 1);
    return rarityDiff *
        (f.mutation == Mutation.aucune ? 1 : 1.08) *
        (1 + 0.5 * depth / 1000) *
        (1 + 0.22 * size) *
        (f.s.boss ? 1.6 : 1);
  }

  // --- Zones, boss et dangers ---

  late final List<Species> _realmBosses = bossLadderOf(realm);

  /// Combien de mètres avant sa profondeur un boss est lancé.
  double get _bossLead => size.y * 0.99 / ppm;
  double _prevDepth = 0;
  static final Paint _wandererGlow = Paint()
    ..color = const Color(0x77FFC83D)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);

  void _updateZone() {
    final depth = hookY / ppm;
    final prev = _prevDepth;
    _prevDepth = depth;
    final z = Zone.at(depth, realm);
    if (z != zone) {
      zone = z;
      // Nom de la région : un fondu discret, à part des annonces.
      zoneFade = 0;
    }
    // Chaque boss attend à sa profondeur, une fois par plongée (fenêtre vérifiée sur l'intervalle parcouru).
    for (final b in _realmBosses) {
      // Il est lancé assez tôt pour arriver de sous l'écran et être rencontré à sa profondeur affichée.
      if ((b.minDepth >= abyssDepth && !stats.abyssOpen) || _bossSpawned.contains(b.id) || prev >= b.minDepth || depth < b.minDepth - _bossLead) continue;
      _bossSpawned.add(b.id);
      // En mode normal : le boss ne revient plus après victoire. En mode Apex : il revient une 2e fois puis reste vaincu.
      final alreadyBeaten = stats.apexMode ? stats.apexBossesBeaten.contains(b.id) : stats.cards.bossesBeaten.contains(b.id);
      if (stats.cards.bosses && !alreadyBeaten) _bossQueue.add(b);
    }
    // Passé pendant une accélération, il n'arrive qu'après elle.
    if (_bossQueue.isNotEmpty && !boosts.holdsBoss && !boosts._bossNear) {
      final s = _bossQueue.removeAt(0);
      // Aucun passage ne reste posé sous lui.
      boosts.paths.removeWhere((p) => p.top > camY + size.y);
      final len = min(s.length * 0.75, size.x * 0.62);
      // Il arrive d'en dessous, hors de l'écran : l'annonce laisse le temps de se préparer.
      final y = max(s.minDepth * ppm, camY + size.y * 1.1);
      // Un boss peut porter une mutation : elle reste cachée pendant le combat et se révèle à la capture.
      final f = SwimmingFish(s, size.x * (0.3 + 0.4 * rng.nextDouble()), y, rng.nextBool() ? 1 : -1,
          s.speed * (stats.apexMode ? 1.0 : 0.5), len,
          mutation: Mutation.roll(rng, _mutationLuck(s)))
        ..wobble = 0;
      if (stats.apexMode) {
        _floaters.add(_Floater(tr('Boss Apex : ${s.name} !', 'Apex boss: ${s.name}!'), size.x / 2, camY + size.y * 0.35, const Color(0xFFFFD166), big: true));
      }
      fishes.add(f);
    }
  }

  /// Dernière bulle d'air ou dernière algue posée (mètres).
  double _lastHelp = 0;

  void _spawnHazard(double y) {
    final depth = y / ppm;
    final z = Zone.at(depth, realm);
    // Un peu d'eau libre entre les dangers de deux zones.
    if (z.top > 0 && depth - z.top < 25) return;
    final w = size.x;
    switch (z.hazard) {
      case Hazard.aucun:
      case Hazard.pression:
        break;
      case Hazard.cendres:
        if (rng.nextDouble() < 0.08) {
          // Le nuage cache un poisson rare, qui y reste presque immobile.
          final x = 90 + rng.nextDouble() * (w - 180), cy = y + size.y * 0.15;
          hazards.add(HazardObj(Hazard.cendres, x, cy));
          final pool = allSpecies
              .where((s) => !s.boss && s.world == realm && s.rarity.index >= Rarity.rare.index && depth >= s.minDepth && depth <= s.maxDepth)
              .toList();
          if (pool.isNotEmpty) _makeFish(pool[rng.nextInt(pool.length)], x, cy, rng.nextBool() ? 1 : -1, 6).ashX = x;
        }
      case Hazard.lave:
        if (rng.nextDouble() < 0.18) {
          final left = boosts.side('boule');
          hazards.add(HazardObj(Hazard.lave, left ? 18 + rng.nextDouble() * 34 : w - 18 - rng.nextDouble() * 34, y));
        }
      case Hazard.meteores:
        if (rng.nextDouble() < 0.18) {
          final dir = boosts.side('meteore') ? 1.0 : -1.0;
          hazards.add(HazardObj(Hazard.meteores, dir > 0 ? -30 : w + 30, y, vx: dir * 135, dir: dir));
        }
      case Hazard.portails:
        // Au hasard, seulement des portails or : les boosts ont leur tour (voir [DiveBoosts]).
        if (!stats.gauntlet && y > boosts.freeY && rng.nextDouble() < 0.003) boosts._addPortal(y, gold: true);
      case Hazard.eclipse:
      case Hazard.trouNoir:
        break;
      case Hazard.oursins:
        if (rng.nextDouble() < 0.4) {
          final left = boosts.side('oursin');
          hazards.add(HazardObj(Hazard.oursins, left ? 14 + rng.nextDouble() * 30 : w - 14 - rng.nextDouble() * 30, y));
        }
      case Hazard.courants:
        break; // Les courants plongeants sont placés par [boosts].
      case Hazard.meduses:
        if (rng.nextDouble() < 0.2) {
          hazards.add(HazardObj(Hazard.meduses, 30 + rng.nextDouble() * (w - 60), y, vx: (rng.nextDouble() - 0.5) * 30)
            ..phase = rng.nextDouble() * 6);
        }
      case Hazard.anguilles:
        if (rng.nextDouble() < 0.14) {
          final dir = boosts.side('anguille') ? 1.0 : -1.0;
          hazards.add(HazardObj(Hazard.anguilles, dir > 0 ? -40 : w + 40, y, vx: dir * (120 + rng.nextDouble() * 60), dir: dir));
        }
      case Hazard.bulles:
        // Une bulle d'air à attraper : 2 s de plus.
        // Jamais 300 m sans en voir dans leurs zones.
        if (rng.nextDouble() < 0.02 || depth - max(_lastHelp, z.top) > 300) {
          _lastHelp = depth;
          hazards.add(HazardObj(Hazard.bulles, 30 + rng.nextDouble() * (w - 60), y)..phase = rng.nextDouble() * 6);
        }
      case Hazard.algues:
        // Nappe d'algues flottantes : une cachette contre les prédateurs.
        if (rng.nextDouble() < 0.10 || depth - max(_lastHelp, z.top) > 300) {
          _lastHelp = depth;
          hazards.add(HazardObj(Hazard.algues, 40 + rng.nextDouble() * (w - 80), y)..phase = rng.nextDouble() * 6);
        }
    }
  }

  void _updateHazards(double dt) {
    final w = size.x;
    for (final hz in hazards.toList()) {
      hz.phase += dt * 3;
      if (hz.cooldown > 0) hz.cooldown -= dt;
      switch (hz.kind) {
        case Hazard.meduses:
          hz.x += hz.vx * dt;
          hz.y += sin(hz.phase * 0.7) * 10 * dt;
          if (hz.x < 20 || hz.x > w - 20) hz.vx = -hz.vx;
        case Hazard.anguilles:
          hz.x += hz.vx * dt;
          if ((hz.x < -140 && hz.vx < 0) || (hz.x > w + 140 && hz.vx > 0)) {
            hz.vx = -hz.vx;
            hz.dir = -hz.dir;
          }
        case Hazard.bulles:
          hz.y -= 18 * dt;
        case Hazard.algues:
          hz.x += sin(hz.phase * 0.4) * 6 * dt;
        default:
          break;
      }
      if (!boosts.works(hz)) continue;
      if (hz.kind == Hazard.trouNoir) {
        final toX = hz.x - hookX;
        final toY = hz.y - hookY;
        final d = sqrt(toX * toX + toY * toY);
        const radius = 210.0;
        if (d < radius && !_ghost && hz.cooldown <= 0) {
          final safeD = max(14.0, d);
          final falloff = 0.35 + 0.65 * (1 - d / radius);
          final strength = (1 - stats.gravityControl * 0.45) * falloff;
          final pull = 460 * strength;
          final dx = (toX / safeD) * pull * dt;
          final dy = (toY / safeD) * pull * 0.35 * dt;
          hookX = (hookX + dx).clamp(14.0, w - 14.0);
          hookY += dy;
          // Tire aussi targetX pour que le suivi rapide de la canne n'annule pas l'attraction.
          targetX = (targetX + dx * 0.85).clamp(14.0, w - 14.0);
          // Trop près : l'hameçon se met en orbite, à toi de tourner.
          if (d < 96 && boosts.enterHole(hz)) return;
        }
        continue;
      }
      if (hz.kind == Hazard.meteores && !_ghost && boosts.grabMeteor(hz)) return;
      if (hz.kind == Hazard.meteores && stats.cards.meteorGold > 0 && !_meteorGold && !_ghost) {
        final d = (Offset(hookX, hookY) - Offset(hz.x, hz.y)).distance;
        if (d >= 24 && d < 58 && hz.cooldown <= 0) {
          _meteorGold = true;
          _spawnFloater(tr('Comète dorée prête', 'Golden comet ready'), hookX, hookY - 24, const Color(0xFFFFD166));
        }
      }
      if (!hz.inside(hookX, hookY)) continue;
      // Bulles et algues ne blessent pas : pas de bouclier ni de ricochet.
      if (hz.kind == Hazard.bulles) {
        if (hz.cooldown > 0) continue;
        hz.cooldown = 99;
        hz.y = -1e6; // ramassée
        timeLeft += 2;
        _spawnFloater(tr('+2 s d\'air', '+2 s of air'), hookX, hookY - 24, const Color(0xFF80DEEA), big: true);
        Feel.light();
        Feel.play(Sfx.combo);
        continue;
      }
      if (hz.kind == Hazard.algues) {
        // Cachette : un prédateur qui fonçait nous perd de vue.
        for (final f in fishes) {
          if (!f.angry || (f.windup <= 0 && f.charge <= 0)) continue;
          f
            ..angry = false
            ..windup = 0
            ..charge = 0
            ..fleeTimer = 2;
          _spawnFloater(tr('Perdu de vue !', 'Lost sight of you!'), hookX, hookY - 30, const Color(0xFFAED581), big: true);
        }
        continue;
      }
      // Turbo (mode fantôme) : on traverse oursins, méduses et anguilles sans rien sentir.
      if (_ghost && hz.kind != Hazard.courants && hz.kind != Hazard.portails) continue;
      if (hz.kind == Hazard.oursins && hz.cooldown <= 0 && ricochetsLeft > 0) {
        // Ricochet : on rebondit sur l'oursin sans le faire exploser.
        ricochetsLeft--;
        hz.cooldown = 1.2;
        bounceVy = -bounceSpeed * 1.5;
        bounceVx = (hookX < hz.x ? -1 : 1) * 160;
        _floaters.add(_Floater(tr('Ricochet !', 'Ricochet!'), hookX, hookY - 24, const Color(0xFF80DEEA)));
        Feel.light();
        continue;
      }
      // Un portail n'est pas un choc : le bouclier ne doit ni le bloquer ni s'y user.
      // La cendre ne fait que cacher : le bouclier ne s'y use pas non plus.
      const harmless = {Hazard.courants, Hazard.portails, Hazard.cendres};
      if (!harmless.contains(hz.kind) && hz.cooldown <= 0 && _absorbHit()) {
        hz.cooldown = 1.5;
        Feel.light();
        continue;
      }
      switch (hz.kind) {
        case Hazard.cendres:
          break;
        case Hazard.lave:
          if (hz.cooldown <= 0) {
            hz.cooldown = 1.2;
            timeLeft = max(0.0, timeLeft - 1.1 * (1 - stats.heatResist) * stats.cards.hitCost);
            bumpFlash = 0.4;
            Feel.medium();
            Feel.play(Sfx.rebond);
          }
        case Hazard.meteores:
          if (hz.cooldown <= 0) {
            hz.cooldown = 1.2;
            _breakCombo();
            timeLeft = max(0.0, timeLeft - 1.0 * stats.cards.hitCost);
            stunTimer = 0.45;
            bumpFlash = 0.4;
            Feel.heavy();
            Feel.play(Sfx.rebond);
          }
        case Hazard.portails:
          if (hz.cooldown <= 0) {
            boosts.enterPortal(hz);
            return;
          }
        case Hazard.eclipse:
          break;
        case Hazard.trouNoir:
          break;
        case Hazard.courants:
          break;
        case Hazard.oursins:
          // L'oursin explose : l'hameçon est projeté vers le haut et reste sonné un instant.
          if (hz.cooldown > 0) break;
          hz.cooldown = 99;
          hz.y = -1e6; // retiré
          booms.add((hookX, hookY, 0.0));
          _breakCombo();
          timeLeft = max(0.0, timeLeft - 1 * stats.cards.hitCost);
          bounceVy = -bounceSpeed * 3;
          bounceVx = (hookX < w / 2 ? 1 : -1) * 160;
          stunTimer = 0.55;
          bumpFlash = 0.5;
          flash = 0.3;
          Feel.play(Sfx.rebond);
          Feel.heavy();
        case Hazard.meduses:
          if (hz.cooldown > 0) break;
          hz.cooldown = 1.2;
          _breakCombo();
          timeLeft = max(0.0, timeLeft - 1.5 * stats.cards.hitCost);
          bumpFlash = 0.35;
          Feel.play(Sfx.rebond);
          Feel.medium();
        case Hazard.anguilles:
          if (hz.cooldown > 0) break;
          hz.cooldown = 2;
          _breakCombo();
          stunTimer = 1;
          bumpFlash = 0.5;
          _floaters.add(_Floater(tr('Bzzz !', 'Bzzz!'), hookX, hookY - 24, const Color(0xFFFFF176)));
          Feel.play(Sfx.rebond, rate: 1.85);
          Feel.heavy();
        case Hazard.aucun:
        case Hazard.pression:
        case Hazard.bulles:
        case Hazard.algues:
          break;
      }
    }
    hazards.removeWhere((hz) => hz.y < camY - 300);
  }

  /// Dessine un danger avec son image 3D s'il en a une. Renvoie false sinon.
  bool _drawHazardSprite(Canvas canvas, HazardObj hz) {
    final id = switch (hz.kind) {
      Hazard.oursins => 'oursin',
      Hazard.meduses => 'meduse',
      Hazard.anguilles => 'anguille',
      _ => null,
    };
    final img = id == null ? null : Sprites.hazards[id];
    if (img == null) return false;
    final (wd, sx, sy) = switch (hz.kind) {
      Hazard.oursins => (40.0, 1.0, 1.0),
      Hazard.meduses => (36.0, 1 + sin(hz.phase) * 0.08, 1 - sin(hz.phase) * 0.08),
      _ => (84.0, 1.0, 1.0),
    };
    final ht = wd * img.height / img.width;
    canvas.save();
    // L'anguille a la tête à droite : on la place derrière sa tête, le haut du corps sur la zone de contact,
    // et on la retourne selon sa direction.
    final c = hz.kind == Hazard.anguilles ? Offset(hz.x - hz.dir * wd / 2, hz.y + ht * 0.22) : Offset(hz.x, hz.y);
    canvas.translate(c.dx, c.dy);
    if (hz.kind == Hazard.anguilles) canvas.rotate(sin(hz.phase * 2) * 0.06);
    canvas.scale((hz.kind == Hazard.anguilles ? hz.dir : 1) * sx, sy);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: wd, height: ht), Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    if (hz.kind == Hazard.anguilles) {
      // Les décharges qui crépitent le long du corps.
      final a = 0.25 + 0.4 * sin(hz.phase * 4).abs();
      canvas.drawCircle(c, 14, Paint()
        ..color = Color.fromRGBO(255, 241, 118, a * 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
    return true;
  }

  void _drawHazards(Canvas canvas, double w, double h) {
    for (final hz in hazards) {
      if (hz.y < camY - 80 || hz.y > camY + h + 80 || !boosts.works(hz)) continue;
      if (_drawHazardSprite(canvas, hz)) continue;
      switch (hz.kind) {
        case Hazard.cendres:
          break; // Dessinées par-dessus les poissons qu'elles cachent.
        case Hazard.lave:
          final p = Offset(hz.x, hz.y);
          canvas.drawCircle(p, 34, Paint()..shader = Gradient.radial(p, 34, const [Color(0xAAFF5722), Color(0x00FF5722)]));
          drawFxAt(canvas, 'boule_lave', p, 42 + sin(clock * 4 + hz.y) * 2, angle: sin(clock * 1.3 + hz.y) * 0.4);
        case Hazard.meteores:
          _drawMeteor(canvas, hz);
        case Hazard.portails:
          boosts.drawPortal(canvas, hz);
        case Hazard.eclipse:
          break;
        case Hazard.trouNoir:
          boosts.drawHole(canvas, hz);
        case Hazard.oursins:
          final p = Offset(hz.x, hz.y);
          final spike = Paint()
            ..color = const Color(0xFF1B1024)
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round;
          for (var i = 0; i < 16; i++) {
            final a = i * pi / 8 + sin(clock + i) * 0.05;
            canvas.drawLine(p, p + Offset(cos(a), sin(a)) * 19, spike);
          }
          canvas.drawCircle(p, 10, Paint()..color = const Color(0xFF3A1F4A));
          canvas.drawCircle(p - const Offset(3, 3), 3, Paint()..color = const Color(0x55FFFFFF));
        case Hazard.meduses:
          final p = Offset(hz.x, hz.y);
          final pulse = 1 + sin(hz.phase) * 0.12;
          final tent = Paint()
            ..color = const Color(0x88F8A5D8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4;
          for (var i = -2; i <= 2; i++) {
            final path = Path()..moveTo(p.dx + i * 5, p.dy + 4);
            for (var k = 1; k <= 6; k++) {
              path.lineTo(p.dx + i * 5 + sin(hz.phase + k + i) * 3, p.dy + 4 + k * 5);
            }
            canvas.drawPath(path, tent);
          }
          canvas.drawArc(Rect.fromCenter(center: p, width: 34 * pulse, height: 26 / pulse), pi, pi, true,
              Paint()..color = const Color(0xAAF48FC8));
          canvas.drawArc(Rect.fromCenter(center: p - const Offset(0, 3), width: 18 * pulse, height: 12), pi, pi, true,
              Paint()..color = const Color(0x55FFFFFF));
        case Hazard.anguilles:
          final body = Path()..moveTo(hz.x, hz.y);
          for (var i = 1; i <= 18; i++) {
            final x = hz.x - hz.dir * i * 5;
            body.lineTo(x, hz.y + sin(hz.phase * 2 + i * 0.6) * 5 * (i / 18));
          }
          canvas.drawPath(
              body,
              Paint()
                ..color = const Color(0xFF2E3A1E)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 8
                ..strokeCap = StrokeCap.round);
          canvas.drawPath(
              body,
              Paint()
                ..color = Color.fromRGBO(255, 241, 118, 0.35 + 0.35 * sin(hz.phase * 4).abs())
                ..style = PaintingStyle.stroke
                ..strokeWidth = 2);
          canvas.drawCircle(Offset(hz.x + hz.dir * 2, hz.y - 2), 1.8, Paint()..color = const Color(0xFFFFF176));
        case Hazard.courants:
          break;
        case Hazard.bulles:
          // Une grosse bulle d'air à attraper, avec sa grappe de petites.
          final p = Offset(hz.x + sin(hz.phase * 0.6) * 5, hz.y + sin(clock * 3) * 2);
          drawFxAt(canvas, 'bulle', p, 62 + 2 * sin(clock * 5));
          _text(canvas, '+2 s', p - const Offset(3, 9), size: 13, bold: true, center: true, outline: true);
        case Hazard.algues:
          // Trois touffes qui ondulent, avec un halo très discret pour les fondre dans l'eau.
          final halfH = ppm * 3.2;
          canvas.drawOval(
            Rect.fromCenter(center: Offset(hz.x, hz.y), width: 118, height: halfH * 2.0),
            Paint()
              ..shader = Gradient.radial(
                Offset(hz.x, hz.y),
                max(59.0, halfH),
                const [Color(0x1E6B8E23), Color(0x006B8E23)],
              ),
          );
          for (final (name, dx, dy, wd, flip) in const [('algue_2', 6.0, -28.0, 56.0, -1.0), ('algue_1', -24.0, 14.0, 70.0, 1.0), ('algue_2', 27.0, 22.0, 62.0, 1.0)]) {
            canvas.save();
            canvas.translate(hz.x + dx, hz.y + dy);
            canvas.scale(flip, 1);
            // Le pied reste en place, la tête balance.
            canvas.skew(sin(hz.phase + dx) * 0.09, 0);
            drawFxAt(canvas, name, Offset.zero, wd, alpha: 0.82);
            canvas.restore();
          }
        case Hazard.pression:
        case Hazard.aucun:
          break;
      }
    }
  }

  /// Météore : la tête pique, la longue queue s'attrape.
  void _drawMeteor(Canvas canvas, HazardObj hz) =>
      _drawObject(canvas, 'meteore', Offset(hz.x, hz.y), 112, anchor: const Offset(0.77, 0.6), flip: hz.dir);

  /// Nuages de cendre, par-dessus le poisson rare qu'ils cachent ; ils s'écartent autour de l'hameçon.
  void _drawAsh(Canvas canvas, double h) {
    for (final hz in hazards) {
      if (hz.kind != Hazard.cendres || hz.y < camY - 120 || hz.y > camY + h + 120) continue;
      final d = (Offset(hookX, hookY) - Offset(hz.x, hz.y)).distance;
      final a = ((d - 40) / 110).clamp(0.25, 1.0) * (1 - stats.cards.ashGuard);
      for (final (dx, dy, wd) in const [(-44.0, 8.0, 110.0), (46.0, -10.0, 116.0), (2.0, 2.0, 158.0)]) {
        drawFxAt(canvas, 'cendre', Offset(hz.x + dx + sin(clock * 0.6 + dx) * 5, hz.y + dy), wd, alpha: a.clamp(0.0, 1.0));
      }
    }
  }

  /// Halo du cocon, sous le poisson (dégradé radial sans flou GPU).
  void _drawCocoonGlow(Canvas canvas, SwimmingFish f) {
    final pulse = 0.5 + 0.5 * sin(clock * 4 + f.x);
    final r = max(f.len * 0.65, f.h);
    final c = Offset(f.x, f.y);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = Gradient.radial(c, r, [
          Color.fromRGBO(197, 225, 165, 0.32 + 0.18 * pulse),
          const Color(0x00C5E1A5),
        ]),
    );
  }

  final Map<int, TextPainter> _shellTp = {};

  /// Cocon, carapace et colère : les signes des mécaniques de la mer préhistorique.
  void _drawPrehistoricMarks(Canvas canvas, SwimmingFish f) {
    final top = Offset(f.x, f.y - f.h * 0.6 - 12);
    if (f.cocoon != null) {
      // Enveloppe translucide et anneau de progression.
      final rect = Rect.fromCenter(center: Offset(f.x, f.y), width: f.len * 1.1, height: f.h * 1.6 + 8);
      canvas.drawOval(rect, Paint()..color = const Color(0x40E6EE9C));
      canvas.drawOval(
          rect,
          Paint()
            ..color = const Color(0xAAF0F4C3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
      final ring = Rect.fromCircle(center: top, radius: 9);
      canvas.drawCircle(top, 9, Paint()..color = const Color(0x88213A1F));
      canvas.drawArc(
          ring,
          -pi / 2,
          2 * pi * f.cocoon!,
          false,
          Paint()
            ..color = const Color(0xFFC5E1A5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round);
    }
    final hookNear = (Offset(f.x, f.y) - Offset(hookX, hookY)).distance < 230;
    if (f.shell > 0 && (hookNear || f.shell < stats.shellHits)) {
      // Pastille couleur os : coups de harpon restants.
      final p = top + Offset(f.cocoon != null ? 22 : 0, 0);
      canvas.drawCircle(p, 9, Paint()..color = const Color(0xFFF3E5C8));
      canvas.drawCircle(
          p,
          9,
          Paint()
            ..color = const Color(0xFF6D4C41)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
      final tp = _shellTp.putIfAbsent(
        f.shell,
        () => TextPainter(
            text: TextSpan(text: '${f.shell}', style: const TextStyle(color: Color(0xFF4E342E), fontSize: 11, fontWeight: FontWeight.w900)),
            textDirection: TextDirection.ltr)
          ..layout(),
      );
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    if (f.crack > 0) {
      canvas.drawCircle(Offset(f.x, f.y), f.h * 0.6 + 6,
          Paint()..color = Color.fromRGBO(255, 255, 255, f.crack * 0.85));
    }
    // Symbole de colère : quand le prédateur repère un hameçon chargé, se fâche ou fonce.
    final near = (Offset(f.x, f.y) - Offset(hookX, hookY)).distance < 260 && caughtFish.isNotEmpty;
    if (f.angry && !f.calm && (f.windup > 0 || f.charge > 0 || near)) {
      final head = Offset(f.x + f.dir * f.len * 0.25, f.y - f.h * 0.6 - 14);
      final k = f.windup > 0 ? 1.25 + 0.25 * sin(clock * 30) : (f.charge > 0 ? 1.2 : 0.9);
      drawAnger(canvas, head, 13 * k);
    }
  }

  /// Le « 💢 » des dessins animés : quatre crochets rouges en croix.
  static void drawAnger(Canvas canvas, Offset c, double r) {
    final paint = Paint()
      ..color = const Color(0xFFE53935)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.34
      ..strokeCap = StrokeCap.round;
    final halo = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.34 + 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final a = pi / 4 + i * pi / 2;
      final dir = Offset(cos(a), sin(a));
      final perp = Offset(-dir.dy, dir.dx);
      final mid = c + dir * r * 0.75;
      final path = Path()
        ..moveTo((mid + perp * r * 0.45).dx, (mid + perp * r * 0.45).dy)
        ..quadraticBezierTo((c + dir * r * 0.25).dx, (c + dir * r * 0.25).dy, (mid - perp * r * 0.45).dx, (mid - perp * r * 0.45).dy);
      canvas.drawPath(path, halo);
      canvas.drawPath(path, paint);
    }
  }

  /// Un choc est absorbé par le bouclier ou par un choc gratuit (la soigneuse).
  bool _absorbHit() {
    if (shield) {
      shield = false;
      if (shieldAir > 0) timeLeft += shieldAir;
      _floaters.add(_Floater(shieldAir > 0 ? tr('Bouclier ! +${CardDef.fmt(shieldAir)} s', 'Shield! +${CardDef.fmt(shieldAir)} s') : tr('Bouclier !', 'Shield!'), hookX, hookY - 24, const Color(0xFF80DEEA)));
      return true;
    }
    if (freeHitsLeft > 0) {
      freeHitsLeft--;
      _floaters.add(_Floater(tr('Choc évité', 'Hit avoided'), hookX, hookY - 24, const Color(0xFF80DEEA)));
      return true;
    }
    return false;
  }

  /// Le deuxième hameçon se range du côté où il y a de la place.
  void _updateTwin(double dt) {
    if (stats.cards.twinBoost <= 0) return;
    final side = hookX < size.x * 0.4 ? 1.0 : (hookX > size.x * 0.6 ? -1.0 : _twinSide.sign);
    _twinSide += (side - _twinSide) * min(1.0, dt * 6);
  }

  void _drawTwin(Canvas canvas) {
    if (stats.cards.twinBoost <= 0) return;
    final f = _trophy;
    // Pendant la prise d'un boss, c'est l'animation qui le dessine.
    final hung = f != null && _boss is! _LandFight && caughtFish.contains(f) && !_inBubble(f);
    // À l'arrivée sur le bateau aussi : sans quoi il resterait en double à l'hameçon. Le sac du Filet titan ne le
    // contient pas : il n'en sort que si c'est la belle prise.
    final carried = _landing && hung && (!_netBag || _landStar >= 0 && caughtFish[_landStar] == f);
    // L'hameçon s'efface au décollage, comme le premier.
    if (_landing && _landT >= Landing._jump && (!hung || carried)) return;
    final at = twinHook;
    // À moitié effacé tant qu'aucun boss n'y pend.
    canvas.drawLine(Offset(hookX, hookY - 26), Offset(at.dx, at.dy - 14),
        Paint()..color = Color(hung ? 0x99FFE9A8 : 0x40FFE9A8)..strokeWidth = 1.2);
    _drawHook(canvas, at, alpha: hung ? 0.85 : 0.35);
    if (hung && !carried) _drawHung(canvas, f, at, _trophyLength);
  }

  /// Attend la prochaine image : le combo est compté pendant qu'on parcourt les poissons.
  bool _lureDue = false;

  /// Carte « Frôleur » : un poisson rare de cette profondeur arrive sous l'hameçon.
  void _lureRare() {
    final y = hookY + size.y * 0.55, depth = min(y / ppm, abyssDepth - 10);
    final pool = allSpecies.where((s) => !s.boss && s.world == realm && s.minDepth < abyssDepth && s.rarity.index >= Rarity.rare.index && depth >= s.minDepth).toList();
    if (pool.isEmpty) return;
    // Les plus profonds des rares ouverts ici : ils n'ont pas l'air d'arriver d'en haut.
    pool.sort((a, b) => b.minDepth.compareTo(a.minDepth));
    final s = pool[rng.nextInt(min(4, pool.length))];
    final dir = rng.nextBool() ? 1.0 : -1.0;
    _makeFish(s, size.x * (0.2 + 0.6 * rng.nextDouble()), y, dir, s.speed);
    _floaters.add(_Floater(tr('Un rare arrive !', 'A rare one is coming!'), hookX, hookY - 48, const Color(0xFF4FC3F7), big: true));
  }

  void _addCombo(SwimmingFish f) {
    if (_speedBoosted) return;
    final step = max(1, stats.cards.dodgeCountMult.round());
    perfectDodges += step;
    comboCount += step;
    bestCombo = max(bestCombo, comboCount);
    comboTimer = comboLife;
    boosts.addElan(stats.cards.elanChargeMult / DiveBoosts.grazesToFill);
    lootMult = min(stats.dodgeCap, lootMult + stats.dodgeStep * stats.cards.comboSpeed * step);
    comboFlash = 0.35;
    comboShow = 1.4;
    if (stats.cards.grazeAir > 0 && phase == DivePhase.descending) timeLeft += stats.cards.grazeAir;
    if (stats.cards.grazeRare > 0 && phase == DivePhase.descending && comboCount % stats.cards.grazeRare == 0) _lureDue = true;
    for (final (n, name, col) in comboTiers) {
      if (comboCount == n) _floaters.add(_Floater(name, hookX, hookY - 40, col, big: true));
    }
    Feel.select();
    if (comboCount % 10 == 0) {
      Feel.play(Sfx.esquive);
    } else {
      Feel.play(Sfx.combo, rate: 0.9 + min(comboCount, 20) * 0.03);
    }
  }

  /// Le combo n'a plus de limite de temps : seul un choc (poisson, danger) le fait retomber.
  void _updateCombo(double dt) {}

  /// Un choc (corps d'un poisson, oursin, méduse, anguille) fait retomber le combo.
  void _breakCombo() {
    boosts.hit();
    if (lootMult <= 1.001) return;
    lootMult = 1 + (lootMult - 1) * (1 - stats.cards.comboLoss);
    comboCount = 0;
    comboShow = 1.4;
  }

  /// Tuto du frein : un doigt posé, un 2e doigt qui touche.
  void _drawBrakeTuto(Canvas canvas, double w, double h) {
    canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = const Color(0x66000000));
    final box = Rect.fromLTWH(20, h * 0.22, w - 40, 132);
    final rr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(rr.shift(const Offset(0, 4)), Paint()..color = const Color(0x44000000));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(rr.deflate(1.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFF20C3B5));
    _text(canvas, tr('Le frein', 'The brake'), Offset(box.center.dx, box.top + 12), size: 17, bold: true, center: true, color: const Color(0xFF11998D), shadow: false);
    _text(canvas, tr('Garde un doigt posé pour guider.\nTouche avec un 2e doigt : tu ralentis.\nTouche encore : tu repars à pleine vitesse.', 'Keep one finger down to steer.\nTap with a 2nd finger: you slow down.\nTap again: back to full speed.'),
        Offset(box.center.dx, box.top + 40), size: 13, center: true, color: const Color(0xFF123C4C), shadow: false);
    // Deux mains : celle qui guide reste posée, l'autre tapote.
    TextPainter hand(double size) => TextPainter(
          text: TextSpan(
            text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
            style: TextStyle(fontFamily: 'MaterialIcons', fontSize: size, color: const Color(0xFFFFFFFF),
                shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
    final y = h * 0.62;
    hand(54).paint(canvas, Offset(w * 0.3 - 22, y));
    final tap = (sin(_brakeTutoTime * 6) + 1) / 2;
    hand(54).paint(canvas, Offset(w * 0.66 - 22, y - 10 + 10 * tap));
    if (tap > 0.85) {
      canvas.drawCircle(Offset(w * 0.66, y + 4), 18, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xAAFFFFFF));
    }
    if (_brakeTutoTime > 4) {
      final blink = (sin(_brakeTutoTime * 5) + 1) / 2;
      _text(canvas, tr('Ou touche l\'écran pour continuer', 'Or tap the screen to continue'), Offset(w / 2, box.bottom + 10), size: 14, outline: true, center: true,
          color: Color.fromRGBO(255, 209, 102, 0.5 + 0.5 * blink));
    }
  }

  /// Au départ de la plongée : la planche du record, au même endroit que sur l'accueil.
  void _drawRecordSign(Canvas canvas, double w) {
    final record = stats.cards.recordDepth;
    if (record < 5 || 7 * ppm > camY + size.y + 120) return;
    drawRecordSign(canvas, w, 0, record, clock);
  }

  /// Les records de l'équipage : un tiret à leur profondeur, avec le pseudo.
  void _drawMateRecords(Canvas canvas, double w, double h) {
    final records = stats.cards.mateRecords;
    if (records.isEmpty) return;
    final own = stats.cards.recordDepth;
    for (final (name, depth, y) in mateRecordLabels(records, ppm, own > 5 ? own * ppm - 18 : null)) {
      final line = depth * ppm;
      // Une étiquette poussée plus bas reste dessinée tant qu'elle est à l'écran.
      if (max(y + 16, line) < camY || min(y, line) > camY + h) continue;
      final dash = Paint()..color = const Color(0x99B2EBF2)..strokeWidth = 1.5;
      for (double x = w - 46; x < w; x += 14) {
        canvas.drawLine(Offset(x, line), Offset(x + 8, line), dash);
      }
      _text(canvas, '$name $depth m', Offset(w - 10, y), size: 11, alignRight: true, outline: true, color: const Color(0xFFB2EBF2));
    }
  }

  /// La lumière de la lanterne : un grand cercle chaud et doux autour de l'hameçon.
  void _drawLanternLight(Canvas canvas, Offset c, double r, double dark) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = Gradient.radial(c, r, [
          Color.fromRGBO(255, 214, 140, 0.30 * dark),
          Color.fromRGBO(255, 190, 110, 0.12 * dark),
          Color.fromRGBO(255, 170, 90, 0.04 * dark),
          const Color(0x00000000),
        ], [0, 0.25, 0.6, 1]),
    );
  }

  /// Étoile dorée bordée, qui scintille.
  void _drawNewStar(Canvas canvas, Offset c) {
    final s = Sprites.fx['etoile_variante'];
    if (s != null) {
      final sz = 18 + 2.5 * sin(clock * 6);
      canvas.drawImageRect(
        s,
        Offset.zero & Size(s.width.toDouble(), s.height.toDouble()),
        Rect.fromCenter(center: c, width: sz, height: sz),
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }
    final r = 7 + 1.2 * sin(clock * 6);
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5;
      final rr = i.isEven ? r : r * 0.45;
      final p = c + Offset(cos(a) * rr, sin(a) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF0B2B36)..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round);
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFD166));
  }

  /// Doigt qui glisse à gauche puis à droite : les seuls gestes du jeu.
  void _drawSwipeTuto(Canvas canvas) {
    final cy = hookY - camY + 90;
    final dx = sin(clock * 2.6) * 70;
    final cx = size.x / 2 + dx;
    final arrow = Paint()
      ..color = const Color(0xAAFFFFFF)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final side in [-1.0, 1.0]) {
      final x = size.x / 2 + side * 110;
      canvas.drawPath(
          Path()
            ..moveTo(x - side * 10, cy - 14)
            ..lineTo(x, cy)
            ..lineTo(x - side * 10, cy + 14),
          arrow);
    }
    canvas.drawLine(Offset(size.x / 2 - 85, cy), Offset(size.x / 2 + 85, cy), arrow..color = const Color(0x44FFFFFF));
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
        style: const TextStyle(fontFamily: 'MaterialIcons', fontSize: 56, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    icon.paint(canvas, Offset(cx - icon.width * 0.42, cy - 8));
  }

  /// Multiplicateur à côté de l'hameçon, à la couleur du palier : il surgit à chaque esquive puis s'efface,
  /// comme un combo (la valeur reste et continue de monter).
  void _drawCombo(Canvas canvas) {
    if (lootMult <= 1.001 || phase != DivePhase.descending || comboShow <= 0) return;
    final pop = comboFlash > 0 ? 1 + comboFlash * 0.8 : 1.0;
    final fade = (comboShow / 0.4).clamp(0.0, 1.0);
    final c = Offset(hookX + 34, hookY - camY - 30 - 8 * (1 - fade));
    _text(canvas, '×${_fmtMult(lootMult)}', c - Offset(0, 10 * pop), size: 17 * pop, outline: true, center: true,
        color: comboColor.withValues(alpha: fade));
  }

  static String _fmtMult(double m) => m.toStringAsFixed(2).dec;

  Species? _foe;

  /// Ce que voient les équipiers : la profondeur, et le boss affronté.
  /// Un équipier qui regarde m'encourage. Renvoie ce qu'il faut afficher, ou null si rien ne change
  /// (déjà reçu pendant cette plongée, ou plongée finie).
  String? receiveCheer(String from, {required bool air}) {
    if (phase == DivePhase.done) return null;
    if (!air) return _cheeredBy.add(from) ? tr('$from : bravo !', '$from: well done!') : null;
    if (fixedSea || friendBubbleUsed || phase == DivePhase.ascending) return null;
    friendBubbleUsed = true;
    _friendAir = stats.diveTime * friendBubbleShare;
    return tr('$from t\'envoie une bulle d\'air', '$from sends you an air bubble');
  }

  /// La situation du moment, pour le rapport de plantage.
  String get crashState {
    final b = _boss;
    final fight = b == null
        ? ''
        : ', combat ${_foe?.id} (${b.runtimeType}), barre ${(b.capture * 100).round()} %'
            '${b is _HuntFight ? ', phase ${b._currentPhase}' : b is _BossFight ? ', phase ${b.phase}' : ''}';
    return 'Plongee : monde ${realm + 1}, ${(hookY / ppm).round()} m, ${phase.name}, ${caughtFish.length} prises'
        '${stats.apexMode ? ', Apex' : ''}$fight';
  }

  ({int depth, String? boss}) get report => (depth: max(0, (hookY / ppm).round()), boss: _bossOn ? _foe?.id : null);

  /// Le boss se présente avant le combat (voir [BossIntro]) : seulement à l'écran de plongée, ni au prologue ni
  /// dans les essais.
  bool bossIntros = false;
  double _bossShow = -1;

  /// Fondu de sortie de la présentation : depuis quand (-1 : aucun), et à quel moment on l'a quittée.
  double _introOut = -1, _introLeft = 0;

  /// Le temps de la scène du grondement (voir [RumbleIntro]), -1 quand elle ne joue pas. Demandée par [rumble].
  double _rumble = -1;
  void Function()? rumble;

  /// Le doigt qui a passé la présentation : il ne compte pas dans le combat.
  int? _showFinger;

  /// Temps de la scène de la prise qui arrive (-1 : pas de scène), voir [Landing].
  double _land = -1;

  /// La prise qui mérite de grandir jusqu'à son écran, et sa place dans [caughtFish] (-1 : aucune).
  bool Function(SwimmingFish)? grows;
  int _landStar = -1;

  /// Combat d'un boss : une mécanique par palier de chaque monde.
  void _startBoss(SwimmingFish f) {
    _foe = f.s;
    CrashReport.event('combat ${f.s.id}${f.wanderer ? ' errant' : ''} (${(hookY / ppm).round()} m)');
    // Seul à bord : chez un ami ou avec des invités, personne n'attend.
    if (bossIntros && prologueEnd == null && helpers.isEmpty && _share.start == null && !spectating) {
      _startIntro();
    } else {
      Feel.cry(bossCry(f.s));
    }
    _bossSeconds = 0;
    _inverted = false;
    // Même règle que la présentation : à plusieurs, au prologue ou en direct, la consigne s'affiche sans rien arrêter.
    if (bossIntros && prologueEnd == null && helpers.isEmpty && _share.start == null && !spectating) _openBrief(f.s);
    final tier = bossTier(f.s);
    // Prologue : le combat le plus simple, un cercle à la fois, quel que soit le monstre.
    if (prologueEnd != null) {
      _boss = _BossFight(this, f, -1, tutorial: false);
      return;
    }
    if (f.s.id == skeletonId) {
      _boss = _SkeletonFight(this, f);
      _showBanner(tr('Combat de boss !', 'Boss fight!'), 1.6, const Color(0xFFFF8A65));
      return;
    }
    _boss = switch ((realm, tier)) {
      (0, <= 2) => _BossFight(this, f, tier - 1, tutorial: stats.cards.bossTutorial && !bossTutoSeen, harpoonTutorial: stats.cards.harpoonTutorial && !harpoonTutoSeen),
      (0, 3) => _BlindFight(this, f),
      (0, _) => _StrokeFight(this, f),
      (1, 0) => _RedZoneFight(this, f),
      (1, 1) => _LaneFight(this, f),
      (1, 2) => _TrackerFight(this, f),
      (1, 3) => _EyesFight(this, f),
      (1, _) => _JawsFight(this, f),
      (2, 0) => _HammerFight(this, f),
      (2, 1) => _VolcanicPulseRingFight(this, f),
      (2, 2) => _VolcanicReverseRingFight(this, f),
      (2, 3) => _ChimneyFight(this, f),
      (2, _) => _HeartFight(this, f),
      (_, 0) => _DriftFight(this, f),
      (_, 1) => _AstralEclipseFight(this, f),
      // Monde 4 : la fronde (_SlingFight) et le bras de fer (_WinchFight) restent dans star_fights.dart, sans boss.
      (_, 2) => _TraceFight(this, f),
      (_, 3) => _MemoryFight(this, f),
      _ => switch (bossRank(f.s)) {
          13 => _RockFight(this, f),
          14 => _BreakerFight(this, f),
          _ => _DuelFight(this, f),
        },
    };
    _showBanner(realm == 1 ? tr('Il te chasse !', 'It hunts you!') : tr('Combat de boss !', 'Boss fight!'), 1.6, const Color(0xFFFF8A65));
  }

  void _startFinalReel() {
    _cleanReel = true;
    final f = _hardest;
    hooked = f;
    _newFight();
    phase = DivePhase.reeling;
    eclair = false;
    _mastery = null;
    _gaugeLast = _gaugeTop = _reelTick = _beatTick = 0;
    if (_apexBoss) _startRage();
    if (f.s.boss) {
      _startBoss(f);
      return _readyBrief();
    }
    eclair = _starsOf(f.s) >= eclairStars;
    if (eclair) {
      _inverted = false;
      _eclairTime = 0;
      _eclairFrom = null;
      reelPhase2 = false;
      _reelWaitTap = false;
      bannerTime = 0;
      return;
    }
    _inverted = prehistoric;
    if (realm == 2) {
      _boss = _ThermalForgeFight(this, f);
      _showBanner(tr('Forge thermique : maintiens et relâche dans la zone dorée !', 'Thermal forge: hold, then release in the golden zone!'), 2.2, const Color(0xFFFFD54F));
      return;
    }
    if (realm == 3) {
      _boss = _ConstellationFight(this, f);
      _showBanner(tr('Constellation : relie les étoiles dans l\'ordre (1, 2, 3…) !', 'Constellation: link the stars in order (1, 2, 3…)!'), 2.2, const Color(0xFF80D8FF));
      return;
    }
    // Plus la grappe est grosse, plus le combat est dur (+10 % par poisson en plus).
    // Le filet en remonte des dizaines : la grappe ne pèse pas plus que six poissons.
    reelDifficulty = _difficultyOf(f) * (1 + 0.1 * min(caughtFish.length - 1, _netBag ? 5 : 999));
    reelStyle = ReelStyle.of(f.s);
    reelStart = 0;
    _reelWaitTap = true;
    _reelWaitTime = 0;
    _reelWaitMoved = 0;
    reelFish = 0.5;
    reelTarget = 0.5;
    reelRetarget = 0.6;
    reelSpeed = 3.2;
    reelTell = 0;
    reelFeint = false;
    reelPhase2 = false;
    tension = 0;
    pullTime = 0;
    pullCooldown = 1.2;
    reelZone = ((aim - reelBar.left) / reelBar.width - stats.reelZone / 2).clamp(0.0, 1 - stats.reelZone);
    reelProgress = 0.35;
    _shock = 0;
    _shockCd = 0.6;
    if (_inverted) {
      // Il part d'un bord, la zone de l'autre.
      reelFish = reelZone + stats.reelZone / 2 < 0.5 ? 0.92 : 0.08;
      reelSpeed = 1;
      _invT = 0;
      _showBanner(tr('Il te chasse ! Garde-le hors de la zone !', 'It hunts you! Keep it out of the zone!'), 2, const Color(0xFFFF8A65));
      _maybeReelRulesTuto();
      return;
    }
    if (reelTutorial && !_reelTutoDone) {
      _reelTuto = true;
      _reelTutoTime = 0;
      // Le doigt est sans doute encore posé (on guidait l'hameçon) : il faut le lever puis toucher.
      _reelTutoNeedLift = finger;
      bannerTime = 0;
      return;
    }
    _maybeReelRulesTuto();
    if (_tensionTuto) return;
    // La feinte se comprend toute seule : pas de texte pour elle.
    if (caughtFish.length > 1 || reelStyle != ReelStyle.feinte) {
      _showBanner(caughtFish.length > 1 ? tr('Ferre le plus coriace !', 'Reel in the toughest one!') : reelStyle.intro, 2);
    }
  }

  /// Comportement du poisson dans la barre : chaque rareté a sa personnalité.
  void _moveReelFish(double dt) {
    // Légendaire (sans jauge de tension) : feintes, puis à partir de la moitié, feintes et saccades mêlées.
    final legend = reelStyle == ReelStyle.legende;
    final style = legend
        ? (reelProgress >= 0.5 && rng.nextDouble() < 0.5 ? ReelStyle.saccades : ReelStyle.feinte)
        : reelStyle;
    final d = reelDifficulty;

    if (reelTell > 0) {
      // Il se prépare : petit tremblement, puis il part d'un coup.
      reelTell -= dt;
      if (reelTell <= 0) {
        reelTarget = reelPending;
        reelSpeed = min(18.0, 9 + 3 * d);
      }
    }

    reelRetarget -= dt;
    if (reelRetarget <= 0 && reelTell <= 0) {
      switch (style) {
        case ReelStyle.simple:
          final jump = 0.3 + 0.4 * min(1.0, d / 2);
          reelTarget = (reelFish + (rng.nextDouble() * 2 - 1) * jump * 1.6).clamp(0.03, 0.97);
          reelSpeed = min(10.0, 3.2 * d);
          reelRetarget = (0.35 + rng.nextDouble() * 0.8) / d;
        case ReelStyle.nerveux:
          // Petits bonds vifs et fréquents.
          reelTarget = (reelFish + (rng.nextDouble() * 2 - 1) * (0.12 + 0.1 * min(1.0, d / 2))).clamp(0.03, 0.97);
          reelSpeed = min(14.0, 6.5 * d);
          reelRetarget = (0.18 + rng.nextDouble() * 0.3) / sqrt(d);
        case ReelStyle.lent:
          // Lent, mais il change de direction sans arrêt.
          reelTarget = (reelFish + (rng.nextDouble() * 2 - 1) * (0.25 + 0.15 * min(1.0, d / 2))).clamp(0.03, 0.97);
          reelSpeed = min(4.0, 1.1 * d);
          reelRetarget = (0.25 + rng.nextDouble() * 0.35) / sqrt(d);
        case ReelStyle.saccades:
          if (rng.nextDouble() < 0.55) {
            // Saccade : un bond rapide, annoncé par un tremblement.
            final dir = reelFish < 0.3 ? 1 : (reelFish > 0.7 ? -1 : (rng.nextBool() ? 1 : -1));
            reelPending = (reelFish + dir * (0.3 + rng.nextDouble() * 0.3)).clamp(0.03, 0.97);
            reelTell = max(0.16, 0.32 - 0.05 * d);
            reelRetarget = 0.9 + rng.nextDouble() * 0.5;
          } else {
            // Entre deux saccades, il dérive doucement.
            reelTarget = (reelFish + (rng.nextDouble() - 0.5) * 0.16).clamp(0.03, 0.97);
            reelSpeed = 1.6;
            reelRetarget = 0.5 + rng.nextDouble() * 0.4;
          }
        case ReelStyle.feinte:
        case ReelStyle.legende:
          reelFrom = reelFish;
          reelTarget = (reelFish + (rng.nextBool() ? 1 : -1) * (0.25 + rng.nextDouble() * 0.35)).clamp(0.03, 0.97);
          reelSpeed = min(legend ? 11.0 : 9.0, (legend ? 3.2 : 2.6) * d);
          reelFeint = rng.nextDouble() < (legend ? 0.7 : 0.5);
          reelRetarget = (legend ? 0.45 + rng.nextDouble() * 0.5 : 0.6 + rng.nextDouble() * 0.7) / sqrt(d);
      }
    }

    // Feinte : à mi-chemin, il fait volte-face.
    if (reelFeint && (reelFish - reelFrom).abs() > (reelTarget - reelFrom).abs() * 0.45) {
      reelFeint = false;
      reelTarget = (reelFish - (reelTarget - reelFrom) * (legend ? 1.5 : 1.3)).clamp(0.03, 0.97);
      reelSpeed = min(legend ? 14.0 : 12.0, (legend ? 5.2 : 4.2) * d);
    }

    reelFish += (reelTarget - reelFish) * min(1.0, dt * reelSpeed);
  }

  void _updateReel(double dt) {
    if (_rageIn > 0) {
      _updateRage(dt);
      return;
    }
    if (helper) {
      // Le combat de l'invité n'avance qu'avec ce que l'hôte a joué.
      _replay(dt);
      return;
    }
    if (_boss != null) {
      _bossSeconds += dt;
      if (prologueEnd case final end?) {
        final fight = _boss! as _BossFight;
        // Presque pris : la ligne casse. Et la barre ne se vide jamais tout à fait.
        if (fight.capture >= 0.85) {
          if (!_prologueOver) {
            _prologueOver = true;
            fight.snap();
            end();
          }
          fight.update(dt);
          return;
        }
        fight.capture = max(fight.capture, 0.15);
      }
      _fightUpdate(dt);
      return;
    }
    for (final f in caughtFish) {
      f.wobble += dt * 16; // Ils se débattent au bout de la ligne.
    }
    if (eclair) {
      // Rien ne presse : le poisson attend le geste.
      _eclairTime += dt;
      return;
    }
    if (_reelTuto) {
      // Démonstration : le poisson va et vient, la zone le suit comme si un doigt la guidait.
      _reelTutoTime += dt;
      final prev = reelFish;
      reelFish = 0.5 + 0.28 * sin(_reelTutoTime * 1.6);
      reelTarget = reelFish + (reelFish - prev);
      reelZone = (reelFish - stats.reelZone / 2 + 0.04 * sin(_reelTutoTime * 1.6 - 0.9)).clamp(0.0, 1 - stats.reelZone);
      return;
    }

    final bar0 = reelBar;
    final want0 = ((aim - bar0.left) / bar0.width - stats.reelZone / 2).clamp(0.0, 1 - stats.reelZone);
    if (_reelWaitTap) {
      // Le combat attend le joueur (toucher ou bouger le doigt) : le poisson attend, la jauge ne bouge pas.
      _reelWaitTime += dt;
      reelZone += (want0 - reelZone) * min(1.0, dt * 18);
      return;
    }
    if (_tensionTuto) {
      // Première jauge de tension : tout s'arrête le temps de l'expliquer.
      _tensionTutoTime += dt;
      return;
    }

    if (_inverted) {
      _updateInvertedReel(dt);
      return;
    }

    // Deuxième phase (il tire, jauge de tension) : retirée, Romain la trouvait incompréhensible.
    if (_tensionPhase && reelStyle == ReelStyle.legende && !reelPhase2 && reelProgress >= 0.6) {
      reelPhase2 = true;
      pullCooldown = 0.8;
      flash = 0.4;
      Feel.heavy();
      if (stats.cards.tensionTutorial) {
        stats.cards.tensionTutorial = false;
        _tensionTuto = true;
        _tensionTutoTime = 0;
        tensionTutoSeen = true;
      } else {
        _showBanner(tr('Il tire de toutes ses forces !', 'It pulls with all its strength!'), 1.8, const Color(0xFFFF8A65));
      }
    }
    if (reelPhase2) {
      if (pulling) {
        pullTime -= dt;
        // Il fonce vers un bord : il faut le laisser filer.
        reelTarget = reelPending;
        reelSpeed = 2.4;
      } else {
        pullCooldown -= dt;
        if (pullCooldown <= 0) {
          pullTime = 1.1;
          pullCooldown = 1.8 + rng.nextDouble() * 1.4;
          reelPending = reelFish < 0.5 ? 0.97 : 0.03;
          reelTell = 0;
          Feel.medium();
          if (!_pullTaught) {
            _pullTaught = true;
            _showBanner(tr('Il tire ! Laisse-le filer', 'It pulls! Let it run'), 1.6);
          }
        }
      }
    }

    if (pulling) {
      reelFish += (reelTarget - reelFish) * min(1.0, dt * reelSpeed);
    } else {
      _moveReelFish(dt);
    }

    // La zone suit le doigt : on glisse à gauche ou à droite pour garder le poisson dedans.
    final bar = reelBar;
    final want = ((aim - bar.left) / bar.width - stats.reelZone / 2).clamp(0.0, 1 - stats.reelZone);
    _moveZone(dt, want, stats.reelZone);

    final inside = reelFish >= reelZone && reelFish <= reelZone + stats.reelZone;
    if (pulling) {
      // Le retenir pendant qu'il tire tend le fil ; le laisser filer le détend.
      tension = (tension + dt * (inside ? 1.5 : -0.6)).clamp(0.0, 1.0);
    } else {
      tension = max(0.0, tension - dt * 0.25);
      // La jauge se remplit toujours au même rythme : la difficulté vient des mouvements du poisson.
      // Légendaire : la barre jaune monte plus lentement et redescend plus vite.
      if (!inside) _cleanReel = false;
      final fill = 1 / (1 - stats.cards.reelShorter);
      reelProgress += dt * (inside ? (reelStyle == ReelStyle.legende ? 0.19 : 0.3) * fill : (reelStyle == ReelStyle.legende ? -0.24 : -0.18));
    }

    if (reelProgress >= 1) {
      _reelSuccess();
    } else if (reelProgress <= 0 || tension >= 1) {
      _reelFailed(lineBroke: tension >= 1);
    }
  }

  /// Ferrage inversé : le poisson fonce vers la zone, on la déplace pour l'esquiver.
  /// La jauge monte tant qu'il reste dehors, et descend dès qu'il y entre.
  void _updateInvertedReel(double dt) {
    _invT += dt;
    // Boss : progressif, tranquille au début puis de plus en plus déchaîné (jusqu'à ×2).
    final d = reelDifficulty * (hooked?.s.boss ?? false ? 1 + min(1.0, _invT / 25) : 1);
    final zw = stats.reelZone;
    final bar = reelBar;
    final want = ((aim - bar.left) / bar.width - zw / 2).clamp(0.0, 1 - zw);
    _moveZone(dt, want, zw);
    final center = reelZone + zw / 2;
    // Il vise la zone avec un temps de retard, et bondit de temps en temps.
    reelRetarget -= dt;
    if (reelTell > 0) {
      reelTell -= dt;
      if (reelTell <= 0) reelSpeed = 2.8;
    }
    if (reelRetarget <= 0 && reelTell <= 0) {
      reelTarget = center;
      reelRetarget = max(0.12, 0.45 - 0.06 * d) * (0.7 + rng.nextDouble() * 0.6);
      if (reelSpeed > 1.5) {
        reelSpeed = 1;
      } else if (rng.nextDouble() < min(0.5, 0.18 + 0.06 * d)) {
        reelTell = max(0.18, 0.34 - 0.04 * d);
      }
    }
    final vmax = min(1.7, 0.32 + 0.2 * d) * reelSpeed;
    final step = (reelTarget - reelFish).clamp(-vmax * dt, vmax * dt);
    reelFish = (reelFish + step).clamp(0.02, 0.98);
    final inside = reelFish >= reelZone && reelFish <= reelZone + zw;
    if (inside) _cleanReel = false;
    final fill = 1 / (1 - stats.cards.reelShorter);
    reelProgress += dt * (inside ? -0.32 : 0.24 * fill);
    if (reelProgress >= 1) {
      _reelSuccess();
    } else if (reelProgress <= 0) {
      _reelFailed();
    }
  }

  void _eclairGo() {
    // Un court instant avant d'accepter le geste : il ne doit pas partir sans qu'on l'ait vu.
    if (_eclairTime < 0.25) return;
    _cleanReel = true; // La carte « Sans faute » compte aussi pour une prise éclair.
    _reelSuccess();
  }

  void _reelSuccess() {
    final flashCatch = eclair;
    eclair = false;
    // Une prise éclair n'est parfaite qu'à partir de la maîtrise voulue.
    final perfect = flashCatch ? hooked != null && _starsOf(hooked!.s) >= eclairPerfectStars : _cleanReel;
    reelPerfect = perfect;
    if (perfect) _perfectCatch();
    if (_cleanReel && stats.cards.cleanReelBonus > 0) {
      for (final f in caughtFish) {
        f.mult *= 1 + stats.cards.cleanReelBonus;
      }
      _floaters.add(_Floater(tr('Sans faute ! +${(stats.cards.cleanReelBonus * 100).round()} %', 'Flawless! +${(stats.cards.cleanReelBonus * 100).round()}%'), hookX, hookY - 50, const Color(0xFFFFD166), big: true));
    }
    if (hooked case final f?) _showMastery(f.s);
    hooked = null;
    Feel.heavy();
    Feel.play(Sfx.ferre);
    _showBanner(flashCatch
        ? tr('Prise éclair !', 'Flash catch!')
        : (caughtFish.length > 1 ? tr('${caughtFish.length} poissons ferrés !', '${caughtFish.length} fish caught!') : tr('Ferré !', 'Caught!')));
    phase = DivePhase.ascending;
  }

  /// Toute la grappe vaut plus d'or, avec un éclat et un son.
  void _perfectCatch() {
    for (final f in caughtFish) {
      f.mult *= 1 + perfectReelBonus;
    }
    final pct = (perfectReelBonus * 100).round();
    _floaters.add(_Floater(tr('Prise parfaite ! +$pct % d\'or', 'Perfect catch! +$pct% gold'), size.x / 2, hookY - 78, const Color(0xFF7CFC9A), big: true));
    flash = max(flash, 0.3);
    Feel.play(Sfx.parfait);
  }

  /// Le ferrage qui s'entend et se sent : le moulinet monte dans les aigus quand la barre se remplit,
  /// et un cœur bat quand elle est presque vide. Vaut pour la barre comme pour les jauges des combats.
  void _reelSounds(double dt) {
    final gauge = _boss?.capture ?? reelProgress;
    final waiting = eclair || _reelWaitTap || _reelTuto || _tensionTuto || _rageIn > 0;
    final rising = !waiting && gauge > _gaugeLast + 1e-4;
    _gaugeLast = gauge;
    _gaugeTop = max(_gaugeTop, gauge);
    _reelTick -= dt;
    _beatTick -= dt;
    // Pas de cliquetis pendant que la barre monte (il fatiguait) : seulement une vibration légère, espacée.
    if (rising) {
      if (_reelTick <= 0) {
        Feel.select();
        _reelTick = 0.4 - 0.16 * gauge.clamp(0.0, 1.0);
      }
    } else {
      // Un gain d'un coup (combats) se sent tout de suite.
      _reelTick = min(_reelTick, 0);
    }
    // Le cœur seulement quand la barre est redescendue : pas au départ d'un combat qui commence vide.
    if (!waiting && gauge < 0.22 && _gaugeTop - gauge > 0.08 && _beatTick <= 0) {
      // Doux : à plein volume, ce battement gênait (Romain, 27/12).
      Feel.play(Sfx.coeur, volume: 0.35);
      Feel.medium();
      _beatTick = gauge < 0.1 ? 0.5 : 0.75;
    }
  }

  /// La carte de maîtrise après la prise : une ligne par espèce remontée, [first] (celle qu'on a ferrée) en tête.
  void _showMastery(Species first) {
    final counts = stats.cards.catchCounts;
    if (counts == null) return;
    final got = <Species, int>{};
    for (final f in [...caughtFish.where((f) => f.s.id == first.id), ...caughtFish]) {
      if (!f.s.boss) got[f.s] = 0;
    }
    if (got.isEmpty) return;
    for (final f in caughtFish) {
      if (!f.s.boss) got[f.s] = got[f.s]! + (f.twin > 0 ? 2 : 1);
    }
    _mastery = [for (final MapEntry(key: s, value: n) in got.entries) (s: s, before: counts[s.id] ?? 0, after: (counts[s.id] ?? 0) + n)];
    _masteryTime = 0;
  }

  void _reelFailed({bool lineBroke = false}) {
    // Filet titan : raté, tout est perdu, sans seconde chance ni épuisette.
    if (secondChancesLeft > 0 && !_netBag) {
      secondChancesLeft--;
      secondChanceUsed = true;
      if (caughtFish.length > 1) {
        // Seconde chance avec une grappe : seul le plus coriace s'échappe.
        final f = hooked!;
        caughtFish.remove(f);
        _release(f);
        hooked = null;
        _showBanner(tr('Le plus coriace s\'échappe, tu gardes les autres !', 'The toughest one gets away, you keep the others!'), 2);
        phase = DivePhase.ascending;
        return;
      }
      reelProgress = 0.35;
      tension = 0;
      pullTime = 0;
      _showBanner(tr('Seconde chance !', 'Second chance!'));
      return;
    }
    // Épuisette : chaque poisson a une petite chance d'être rattrapé.
    final saved = [for (final f in caughtFish) if (!_netBag && !f.s.boss && rng.nextDouble() < stats.cards.netChance) f];
    if (saved.isNotEmpty) {
      for (final f in caughtFish.where((f) => !saved.contains(f)).toList()) {
        _release(f);
      }
      caughtFish
        ..clear()
        ..addAll(saved);
      hooked = null;
      _showBanner(saved.length > 1 ? tr('L\'épuisette en rattrape ${saved.length} !', 'The landing net saves ${saved.length}!') : tr('L\'épuisette en rattrape un !', 'The landing net saves one!'), 2);
      phase = DivePhase.ascending;
      return;
    }
    // Raté : tous les poissons accrochés s'échappent.
    for (final f in caughtFish) {
      _release(f);
    }
    final n = caughtFish.length;
    caughtFish.clear();
    _netBag = false;
    hooked = null;
    Feel.heavy();
    Feel.play(Sfx.echappe);
    _showBanner(lineBroke ? tr('Le fil a cassé…', 'The line snapped…') : (n > 1 ? tr('Ils se sont tous échappés…', 'They all got away…') : tr('Il s\'est échappé…', 'It got away…')));
    phase = DivePhase.ascending;
  }

  void _release(SwimmingFish f) {
    f.fleeTimer = 2;
    f.dir = rng.nextBool() ? 1 : -1;
    f.y = hookY + 20;
  }

  void _updateAscent(double dt) {
    if (_offer != null) {
      _offerT += dt;
      return;
    }
    _updateBubble(dt);
    _ascentEase = min(1.0, _ascentEase + dt / (stats.gauntlet ? 0.25 : 0.7));
    var speed = max(hookY / (stats.gauntlet ? 0.4 : 1.3), ppm * (stats.gauntlet ? 90 : 30));
    // Avec une bulle, la remontée dure aussi longtemps qu'elle : plus le rang est haut, plus c'est long.
    if (_bubbleRunning && !stats.gauntlet) speed = min(speed, hookY / max(0.05, bubbleTotal(_bubble) - _bubbleAge));
    speed *= _ascentEase;
    hookY = max(0, hookY - speed * dt);
    hookX += (rodTip.dx - hookX) * min(1.0, dt * (stats.gauntlet ? 5.0 : 2.5) * _ascentEase);
    if (hookY <= 0) {
      phase = DivePhase.done;
      endDelay = stats.gauntlet ? 0.15 : 0.35;
      if (caught) {
        // Gerbe d'eau quand la prise sort de l'eau.
        endDelay = stats.gauntlet ? 0.25 : (_bubble < 0 ? 0.9 : 0.6);
        Feel.heavy();
        Feel.play(Sfx.plouf);
        for (var i = 0; i < 26; i++) {
          final a = -pi / 2 + (rng.nextDouble() - 0.5) * 2.2;
          final v = 120 + rng.nextDouble() * 220;
          splash.add([hookX, 0, cos(a) * v, sin(a) * v, 0]);
        }
        // La scène de la prise : comme la présentation des boss, seulement à l'écran de plongée et seul à bord.
        if (bossIntros && prologueEnd == null && helpers.isEmpty && _share.start == null && !spectating && _bubble < 0 && caughtFish.isNotEmpty) {
          _startLanding();
        }
      }
    }
  }

  void _showBanner(String text, [double seconds = 1.6, Color color = const Color(0xFFFFFFFF)]) {
    banner = text;
    bannerTime = seconds;
    bannerTotal = seconds;
    bannerColor = color;
  }

  // --- Dessin ---

  static Color _waterAt(double depth, [int world = 0]) {
    const old = [
      (0.0, Color(0xFF2A9E8F)),
      (75.0, Color(0xFF1C6E62)),
      (240.0, Color(0xFF0F4740)),
      (500.0, Color(0xFF07261F)),
      (900.0, Color(0xFF020E0C)),
    ];
    const volc = [
      (0.0, Color(0xFFC97B2E)),
      (75.0, Color(0xFF9C4B26)),
      (240.0, Color(0xFF6B2D1F)),
      (500.0, Color(0xFF331410)),
      (900.0, Color(0xFF1A0706)),
    ];
    const astral = [
      (0.0, Color(0xFF3F51B5)),
      (75.0, Color(0xFF31358C)),
      (240.0, Color(0xFF4A2570)),
      (500.0, Color(0xFF150E36)),
      (900.0, Color(0xFF070516)),
    ];
    final stops = switch (world) {
      1 => old,
      2 => volc,
      3 => astral,
      _ => const [
          (0.0, Color(0xFF1E8FB5)),
          (75.0, Color(0xFF0E5C8C)),
          (240.0, Color(0xFF06345C)),
          (500.0, Color(0xFF021A33)),
          (900.0, Color(0xFF010A16)),
        ],
    };
    if (depth <= stops.first.$1) return stops.first.$2;
    for (var i = 1; i < stops.length; i++) {
      if (depth <= stops[i].$1) {
        final a = stops[i - 1], b = stops[i];
        return Color.lerp(a.$2, b.$2, (depth - a.$1) / (b.$1 - a.$1))!;
      }
    }
    return stops.last.$2;
  }

  /// Les calmars du monde 1, sombres et fins, se perdaient dans le noir (retour d'un joueur, 28/12).
  static const _dimSquids = {'calmar_luciole', 'vampire', 'calmar_magnapinna'};

  static double _darknessAt(double depth) => (depth / 520).clamp(0.0, 0.93);

  Picture? _cachedFrame;
  bool _frameDirty = true;
  double _frameAccum = 0;

  @override
  void onRemove() {
    _cachedFrame?.dispose();
    _cachedFrame = null;
    for (final p in _tpCache.values) {
      p.$1.dispose();
      p.$2?.dispose();
    }
    _tpCache.clear();
    for (final tp in _shellTp.values) {
      tp.dispose();
    }
    _shellTp.clear();
    super.onRemove();
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (!_ready || size.x == 0 || size.y == 0) return;
    if (_cachedFrame == null || _frameDirty) {
      _frameDirty = false;
      final rec = PictureRecorder();
      final c = Canvas(rec);
      // Grosse prise : léger zoom sur l'hameçon pendant le ralenti.
      final z = _slowMo > 0 ? sin(pi * (1 - _slowMo / _slowMoLen)) : 0.0;
      if (z <= 0) {
        _renderScene(c);
      } else {
        final center = Offset(hookX, (hookY - camY).clamp(0.0, size.y));
        c.save();
        c.translate(center.dx, center.dy);
        c.scale(1 + 0.12 * z);
        c.translate(-center.dx, -center.dy);
        _renderScene(c);
        c.restore();
      }
      _cachedFrame?.dispose();
      _cachedFrame = rec.endRecording();
    }
    canvas.drawPicture(_cachedFrame!);
  }

  void _renderScene(Canvas canvas) {
    final w = size.x, h = size.y;
    final screen = Rect.fromLTWH(0, 0, w, h);

    // Eau, plus sombre en profondeur.
    final topDepth = max(0.0, camY / ppm), bottomDepth = max(0.0, (camY + h) / ppm);
    canvas.drawRect(
      screen,
      Paint()..shader = Gradient.linear(Offset.zero, Offset(0, h), [_waterAt(topDepth, realm), _waterAt(bottomDepth, realm)]),
    );

    // Rayons de lumière près de la surface.
    final surfaceY = -camY;
    drawLightRays(canvas, Rect.fromLTWH(0, max(0.0, surfaceY), w, h), clock, (1 - topDepth / 60).clamp(0.0, 1.0));

    // Ciel, montagnes et bateau quand on est près de la surface.
    if (camY < 0) {
      final surface = surfaceY;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, w, surface));
      if (realm == 2) {
        drawVolcanicSky(canvas, w, surface, clock);
      } else if (realm == 3) {
        drawAstralSky(canvas, w, surface, clock);
      } else if (prehistoric) {
        drawPrehistoricSky(canvas, w, surface, clock);
      } else {
        drawSky(canvas, w, surface, clock);
      }
      canvas.restore();
      final wave = Path()..moveTo(0, surface);
      for (double x = 0; x <= w; x += 8) {
        wave.lineTo(x, surface + sin(x / 26 + clock * 2) * 2.5);
      }
      canvas.drawPath(
        wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x88E6F6FF),
      );
      rodBend = _landBend;
      drawBoat(canvas, Offset(boatX, surface + boatBob), tilt: boatTilt, time: clock * pi / 3);
      rodBend = 0;
    }

    drawZoneDecor(canvas, w, h, camY, clock, realm, ppm, seed: _sceneSeed);

    canvas.save();
    canvas.translate(0, -camY);

    // Neige marine : des particules fixes dans le monde, qui défilent quand on descend.
    final dot = Paint()..color = const Color(0x40FFFFFF);
    final startCell = (camY / 70).floor();
    for (var c = startCell; c < startCell + h / 70 + 2; c++) {
      if (c < 0) continue;
      final r1 = _hash(c), r2 = _hash(c * 7 + 3);
      canvas.drawCircle(Offset(r1 * w, c * 70 + r2 * 70), 1 + r2 * 1.5, dot);
    }

    // Repères de profondeur.
    final firstMark = max(1, (camY / ppm / 25).ceil());
    for (var m = firstMark; m * 25 * ppm < camY + h; m++) {
      final y = m * 25 * ppm;
      canvas.drawLine(Offset(0, y), Offset(18, y), Paint()..color = const Color(0x55FFFFFF)..strokeWidth = 1);
      _text(canvas, '${m * 25} m', Offset(22, y - 7), size: 11, color: const Color(0x88FFFFFF));
    }

    boosts.drawPaths(canvas, w, h);
    _drawHazards(canvas, w, h);

    // Record de profondeur : une ligne en pointillés.
    final rec = stats.cards.recordDepth * ppm;
    if (rec > ppm * 5 && rec > camY - 10 && rec < camY + h + 10) {
      for (double x = 0; x < w; x += 18) {
        canvas.drawLine(Offset(x, rec), Offset(x + 9, rec), Paint()..color = const Color(0x88FFD166)..strokeWidth = 1.5);
      }
      _text(canvas, 'Record ${stats.cards.recordDepth.round()} m', Offset(w - 10, rec - 18), size: 12, alignRight: true, outline: true,
          color: const Color(0xFFFFD166));
    }

    _drawRecordSign(canvas, w);
    _drawMateRecords(canvas, w, h);

    Chest? repChest;
    Chest? repBottle;
    Chest? repNest;
    var takenNests = 0;
    var takenChests = 0;
    var takenBottles = 0;
    for (final c in chests) {
      if (c.taken && !c.dropped) {
        if (c.tier == ChestTier.nid) {
          takenNests++;
          repNest ??= c;
        } else if (c.tier.small) {
          takenBottles++;
          repBottle ??= c;
        } else {
          takenChests++;
          if (repChest == null || c.tier == ChestTier.grosCoffre) repChest = c;
        }
        continue;
      }
      if (c.y < camY - 60 || c.y > camY + h + 60) continue;
      if (c.dropped) {
        canvas.save();
        canvas.translate(c.x, c.y);
        canvas.rotate(c.spin);
        canvas.translate(-c.x, -c.y);
        _drawChest(canvas, c);
        canvas.restore();
      } else {
        _drawChest(canvas, c);
      }
    }
    // Affichage regroupé près de l'hameçon : 1 coffre (petits + grands) et 1 bouteille avec ×N animé.
    var slotIdx = 0;
    void drawGroup(Chest rep, int count, double pop) {
      final gx = hookX + 28;
      final gy = hookY - 26 - slotIdx * 28;
      slotIdx++;
      final scale = 1.0 + pop * 0.42;
      final proxy = Chest(rep.tier, gx, gy)..bob = rep.bob;
      _drawChest(canvas, proxy);
      if (count > 1) {
        canvas.save();
        canvas.translate(gx + 16, gy - 6);
        canvas.scale(scale);
        _text(canvas, '×$count', Offset.zero, size: 13.5, outline: true, center: true, color: const Color(0xFFFFE082));
        canvas.restore();
      }
    }
    // Ils s'effacent avec l'hameçon quand la prise saute sur le bateau, au lieu de rester seuls en l'air.
    if (!_landing || _landT < Landing._jump) {
      if (repChest != null && takenChests > 0) drawGroup(repChest, takenChests, _chestPop);
      if (repBottle != null && takenBottles > 0) drawGroup(repBottle, takenBottles, _bottlePop);
      if (repNest != null) drawGroup(repNest, takenNests, _bottlePop);
    }

    final inBossFight = _boss != null;
    bool onScreen(SwimmingFish f) => f.y >= camY - 100 && f.y <= camY + h + 100;
    // Une couche transparente plein écran coûte cher : seulement s'il y a un poisson à y mettre.
    final bossLayer = inBossFight && fishes.any((f) => f != hooked && onScreen(f) && !caughtFish.contains(f));
    if (bossLayer) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, 0.2 + 0.8 * _landPull));
    }
    // Pendant une descente accélérée, les poissons ordinaires passent en arrière-plan.
    final calm = inBossFight ? 0.0 : boosts.calm;
    bool front(SwimmingFish f) => f.s.boss || f.mount || f.isAnnounced;
    bool faded(SwimmingFish f) => !front(f) && onScreen(f) && !caughtFish.contains(f);
    if (calm > 0.02 && boosts.path?.kind != PathKind.grotte && fishes.any(faded)) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, 1 - 0.8 * calm));
      for (final f in fishes) {
        if (!faded(f)) continue;
        drawFish(canvas, f.s, Offset(f.x, f.y), length: f.len, dir: f.dir, wobble: f.wobble, variant: f.variant, mutation: f.mutation);
      }
      canvas.restore();
    }
    for (final f in fishes) {
      if (caughtFish.contains(f)) continue;
      if (inBossFight && f == hooked) continue;
      if (calm > 0.02 && !front(f)) continue;
      if (!onScreen(f)) continue;
      final closed = f.closedT > 0;
      // Pas de halo doré autour des boss ; les variantes à sprite dessinent déjà leur halo dans _drawSprite.
      if (!inBossFight && !closed && f.isAnnounced && !f.s.boss && !(Sprites.fish[f.s.id] != null && f.variant != Variant.normal)) {
        drawFishGlow(canvas, f.s, Offset(f.x, f.y),
            length: f.len, dir: f.dir, color: f.sparkleColor, alpha: 0.55 + 0.3 * sin(clock * 3 + f.x));
      } else if (!inBossFight && f.variant != Variant.normal && Sprites.fish[f.s.id] == null) {
        drawFishGlow(canvas, f.s, Offset(f.x, f.y),
            length: f.len, dir: f.dir, color: f.sparkleColor, alpha: 0.55 + 0.3 * sin(clock * 3 + f.x));
      }
      if (f.cocoon != null) _drawCocoonGlow(canvas, f);
      if (f.wanderer) {
        final pulse = 0.95 + 0.1 * sin(clock * 4);
        canvas.drawCircle(Offset(f.x, f.y), f.len * 0.6 * pulse, _wandererGlow);
      }
      if (f.s.boss && stats.apexMode) {
        final pulse = 0.92 + 0.14 * sin(clock * 6 + f.x);
        final r = f.len * 0.56 * pulse;
        canvas.drawCircle(
          Offset(f.x, f.y),
          r,
          Paint()
            ..color = const Color(0x66FF1744)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
        );
        canvas.drawCircle(
          Offset(f.x, f.y),
          r * 0.72,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xCCFF5252),
        );
      }
      drawFish(canvas, f.s, Offset(f.x, f.y),
          length: f.len, dir: f.dir, wobble: f.wobble, closed: closed, variant: f.variant, mutation: f.s.boss ? Mutation.aucune : f.mutation);
      if (prehistoric && !inBossFight) _drawPrehistoricMarks(canvas, f);
      // Petite étoile : variante encore jamais attrapée d'une espèce connue.
      if (!inBossFight && (spectating ? liveSonar : stats.cards.sonarLevel) >= 2 && _isNewVariant(f)) {
        _drawNewStar(canvas, Offset(f.x + f.len * 0.35, f.y - f.h * 0.6 - 8));
      }
    }
    if (bossLayer) canvas.restore();
    boosts.drawGiantMark(canvas);
    _drawAsh(canvas, h);

    // Explosions d'oursins : boule de feu qui gonfle, puis anneau de fumée.
    for (final (bx, by, age) in booms) {
      final k = age / 0.6;
      canvas.drawCircle(Offset(bx, by), 20 + 70 * k,
          Paint()..color = Color.fromRGBO(255, 170, 60, 0.7 * (1 - k))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      canvas.drawCircle(Offset(bx, by), 10 + 40 * k, Paint()..color = Color.fromRGBO(255, 245, 200, 0.9 * (1 - k)));
      canvas.drawCircle(
          Offset(bx, by),
          30 + 90 * k,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6 * (1 - k)
            ..color = Color.fromRGBO(255, 255, 255, 0.5 * (1 - k)));
    }
    for (final d in splash) {
      canvas.drawCircle(Offset(d[0], d[1]), 3.2 - min(2.0, d[4] * 2), Paint()..color = Color.fromRGBO(225, 245, 255, max(0, 1 - d[4] * 1.2)));
    }

    // Bulles qui remontent de l'hameçon.
    for (final (bx, by, age) in bubbles) {
      canvas.drawCircle(
        Offset(bx, by),
        1.5 + age * 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Color.fromRGBO(255, 255, 255, 0.5 * (1 - age / 1.6)),
      );
    }

    _trail.paint(canvas);
    if (!_hookAway) _drawTwin(canvas);

    // Ligne et hameçon (pendant la prise d'un boss, c'est elle qui les dessine).
    if ((!_landing || _landT < Landing._jump) && _boss is! _LandFight && !_hookAway) {
      canvas.drawLine(
        rodTip + Offset(0, _landBend),
        Offset(hookX, hookY) + hookEye,
        Paint()
          ..color = const Color(0xCCFFFFFF)
          ..strokeWidth = 1.2,
      );
      if (_ghost) {
        // Turbo : l'hameçon devient fantôme (traverse tout), avec une traînée bleutée (sans saveLayer plein écran).
        final a = _powerOn('turbo') ? 1.0 : turboTail / turboTailTime;
        for (var k = 1; k <= 4; k++) {
          canvas.drawCircle(Offset(hookX, hookY - k * 16), 10 - k * 1.6,
              Paint()..color = const Color(0xFF80DEEA).withValues(alpha: 0.35 * a * (1 - k / 5)));
        }
        _drawHook(canvas, Offset(hookX, hookY), alpha: 1 - 0.5 * a);
      } else if (!_hookEaten) {
        _drawHook(canvas, Offset(hookX, hookY));
      }
    }

    if (!_landing) _drawCaught(canvas);
    if (bumpFlash > 0) {
      canvas.drawCircle(
        Offset(hookX, hookY),
        14 + (0.3 - bumpFlash) * 60,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Color.fromRGBO(255, 255, 255, bumpFlash * 2),
      );
    }
    canvas.restore();

    // Obscurité : dégradé radial direct percé autour de l'hameçon (sans saveLayer plein écran).
    final inEclipseZone = realm == 3 && zone.hazard == Hazard.eclipse;
    var baseDark = _darknessAt(hookY / ppm);
    if (inEclipseZone && !stats.curses.contains('nuitNoire')) {
      // Hors éclipse, la zone reste lisible pour que la plongée dans le noir se voie nettement.
      final calmDark = min(baseDark, 0.56);
      baseDark = calmDark + (0.94 - calmDark) * _eclipseFade;
    }
    if (stats.curses.contains('nuitNoire')) baseDark = max(0.88, baseDark);
    final dark = baseDark * (_powerOn('sonar_flash') ? 0.15 : 1);
    if (dark > 0.02) {
      final hookScreen = Offset(hookX, hookY - camY);
      final r = hookY / ppm >= abyssDepth
          ? stats.lightRadius * 0.6
          : stats.lightRadius * (1 + stats.cards.eclipseLight * _eclipseFade);
      canvas.drawRect(
        screen,
        Paint()
          ..shader = Gradient.radial(
            hookScreen,
            r * 1.6,
            [
              const Color(0x00020A1E),
              const Color(0x00020A1E),
              Color.fromRGBO(2, 10, 30, dark * 0.47),
              Color.fromRGBO(2, 10, 30, dark),
            ],
            [0, 0.5, 0.75, 1],
          ),
      );
      _drawLanternLight(canvas, hookScreen, r * 1.6, dark);
      if (_eclipseFade > 0.02 && inEclipseZone) {
        final pulse = 0.88 + 0.12 * sin(clock * 4);
        canvas.drawRect(
          screen,
          Paint()
            ..shader = Gradient.radial(
              Offset(w / 2, h * 0.45),
              max(w, h) * 0.72,
              [
                const Color(0x00000000),
                Color.fromRGBO(94, 42, 178, 0.16 * _eclipseFade * pulse),
                Color.fromRGBO(255, 209, 102, 0.20 * _eclipseFade * pulse),
                Color.fromRGBO(38, 12, 72, 0.34 * _eclipseFade),
              ],
              const [0.42, 0.74, 0.88, 1.0],
            ),
        );
      }
      // Plancton lumineux qui flotte dans le noir.
      final cell = 46.0;
      final first = (camY / cell).floor();
      for (var c = first; c < first + h / cell + 2; c++) {
        if (c < 0) continue;
        for (var k = 0; k < 2; k++) {
          final r1 = _hash(c * 3 + k * 101), r2 = _hash(c * 13 + k * 7 + 5);
          final tw = (sin(clock * (1 + r2 * 2) + r1 * 20) + 1) / 2;
          final p = Offset((r1 * w + sin(clock * 0.4 + r2 * 9) * 6) % w, c * cell + r2 * cell - camY);
          canvas.drawCircle(
            p,
            0.8 + r2 * 1.2,
            Paint()..color = Color.fromRGBO(140, 230, 255, dark * (0.15 + 0.45 * tw)),
          );
        }
      }

      // Ce qui brille quand même dans le noir (sauf avec le défi Nuit noire, où tout reste vraiment caché).
      final nuitNoire = stats.curses.contains('nuitNoire');
      if (!nuitNoire && !inBossFight) drawZoneDecor(canvas, w, h, camY, clock, realm, ppm, seed: _sceneSeed, dark: dark);
      canvas.save();
      canvas.translate(0, -camY);
      if (!nuitNoire && !inBossFight) {
        for (final f in fishes) {
          if (f.y < camY - 50 || f.y > camY + h + 50) continue;
          // Un poisson pris pend à l'hameçon, tête en haut : sa lueur se dessine avec lui, pas ici.
          if (caughtFish.contains(f)) continue;
          if (f.s.glows && Sprites.fish[f.s.id] != null) {
            // Dessin détaillé : la lueur épouse sa silhouette, au lieu de points placés à côté.
            drawFishGlow(canvas, f.s, Offset(f.x, f.y), length: f.len, dir: f.dir, color: f.s.belly, alpha: _dimSquids.contains(f.s.id) ? 0.68 : 0.45);
          } else if (f.s.glows) {
            final p = Paint()
              ..color = f.s.belly.withValues(alpha: 0.85)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
            for (var i = 0; i < 4; i++) {
              canvas.drawCircle(Offset(f.x + f.dir * (-f.len * 0.25 + i * f.len * 0.15), f.y + f.h * 0.28), 2.6, p);
            }
            canvas.drawCircle(Offset(f.x + f.dir * f.len * 0.3, f.y - f.h * 0.1), 2, Paint()..color = const Color(0xFFFFFFFF));
          }
          // Seule la mutation lumineuse révèle un petit éclat (on ne révèle plus la silhouette des shiny/dorés dans le noir).
          if (f.mutation == Mutation.lumineux && !f.s.boss) {
            final pulse = 0.7 + 0.3 * sin(clock * 3 + f.x);
            _drawSparkle(canvas, Offset(f.x, f.y), f.sparkleColor, dark * pulse * 0.65);
          }
        }
      }
      // Lave, courants, portails et trous noirs éclairent leurs alentours.
      boosts.drawPaths(canvas, w, h, dark * 0.55);
      boosts.drawGiantMark(canvas);
      for (final hz in hazards) {
        if (hz.y < camY - 140 || hz.y > camY + h + 140) continue;
        if (hz.kind == Hazard.portails && boosts.works(hz)) boosts.drawPortal(canvas, hz);
        if (hz.kind == Hazard.trouNoir && boosts.works(hz)) boosts.drawHole(canvas, hz);
        if (hz.kind == Hazard.meteores) _drawMeteor(canvas, hz);
      }
      if (boosts.active && _boss is! _LandFight) _drawHook(canvas, Offset(hookX, hookY));
      // Les méduses et les anguilles luisent un peu : on les voit venir dans le noir.
      for (final hz in hazards) {
        if (hz.y < camY - 50 || hz.y > camY + h + 50) continue;
        if (hz.kind == Hazard.meduses) _drawSparkle(canvas, Offset(hz.x, hz.y), const Color(0xFFF48FC8), dark * 0.8);
        if (hz.kind == Hazard.anguilles) _drawSparkle(canvas, Offset(hz.x - hz.dir * 40, hz.y), const Color(0xFFFFF176), dark * 0.6);
      }
      for (final c in chests) {
        if (c.taken || c.y < camY - 50 || c.y > camY + h + 50) continue;
        _drawSparkle(canvas, Offset(c.x, c.y), c.tier.color, dark * 0.8);
      }
      if (!nuitNoire) {
        for (final hz in encounters.spikes) {
          if (hz.y < camY - 50 || hz.y > camY + h + 50) continue;
          _drawSparkle(canvas, Offset(hz.x, hz.y), const Color(0xFFFF8A65), dark * 0.6);
        }
      }
      // Nos prises restent éclairées par la lanterne : on voit ce qu'on remonte.
      // Sauf à l'arrivée sur le bateau, qui la dessine déjà : sans quoi elle resterait en double à l'hameçon.
      if (!_landing && caughtFish.isNotEmpty) _drawCaught(canvas);
      canvas.restore();
    }

    // Les raretés annoncées scintillent près de la surface (pas à travers le noir).
    canvas.save();
    canvas.translate(0, -camY);
    for (final f in fishes) {
      if (!f.isAnnounced || caughtFish.contains(f) || f.y < camY - 50 || f.y > camY + h + 50) continue;
      if (dark > 0.4) continue;
      _drawSparkle(canvas, Offset(f.x, f.y), f.sparkleColor, 0.35);
    }
    // Le poisson recherché porte un repère doré au-dessus de lui, visible même dans le noir.
    final wanted = stats.cards.wanted, ordered = stats.cards.orderSpecies;
    if ((wanted != null || ordered != null || liveWanted.isNotEmpty) && phase == DivePhase.descending) {
      for (final f in fishes) {
        if ((f.s.id != wanted && f.s.id != ordered && !liveWanted.contains(f.uid)) || caughtFish.contains(f) || f.y < camY - 50 || f.y > camY + h + 50) continue;
        _drawWantedPin(canvas, Offset(f.x, f.y - f.h * 0.5 - 10));
      }
    }
    canvas.restore();

    boosts.drawSpeed(canvas, w, h);
    if (boosts.inRoom) {
      boosts.drawRoom(canvas, w, h);
      canvas.drawLine(Offset(hookX + hookEye.dx, 0), Offset(hookX, hookY - camY) + hookEye, Paint()..color = const Color(0xCCFFFFFF)..strokeWidth = 1.2);
      _drawHook(canvas, Offset(hookX, hookY - camY));
    }
    boosts.drawOrbit(canvas, w, h);
    if ((stats.cards.sonar || liveSonar > 0) && phase == DivePhase.descending && !boosts.active && _alertT < 0) _drawSonar(canvas, w, h);

    if (flash > 0) {
      canvas.drawRect(
        screen,
        Paint()
          ..shader = Gradient.linear(Offset(0, h * 0.5), Offset(0, h), [
            const Color(0x00FFF6C8),
            Color.fromRGBO(255, 246, 200, flash * 0.7),
          ]),
      );
    }

    if (tutorial && _rumble < 0 && phase == DivePhase.descending && caughtFish.isEmpty) {
      SwimmingFish? best;
      var bestD = double.infinity;
      for (final f in fishes) {
        if (f.y < camY + 60 || f.y > camY + h - 60) continue;
        final d = (f.y - hookY).abs();
        if (d < bestD) {
          bestD = d;
          best = f;
        }
      }
      if (best != null) {
        final mo = fishMouthOffset(best.s, best.len);
        final mp = Offset(best.x + best.dir * mo.dx, best.y - camY + mo.dy);
        final pulse = 1 + 0.18 * sin(clock * 10);
        canvas.drawCircle(mp, 19 * pulse, Paint()..color = const Color(0x44FFD54F));
        canvas.drawCircle(
          mp,
          17 * pulse,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFFFFD54F),
        );
        _text(canvas, tr('BOUCHE', 'MOUTH'), mp - const Offset(0, 28), size: 11, outline: true, center: true, color: const Color(0xFFFFD54F));
      }
    }
    if (_shark >= 0 && _shark <= 2.2) _drawShark(canvas, w, h);
    // Après le noir, pour rester lisible dans tous les mondes.
    _drawPull(canvas);
    _drawTitanNet(canvas, w, h);
    // Pendant le grondement, l'écran est à la scène : ni jauges ni boutons.
    if (_rumble >= 0) return _drawRumble(canvas, w, h);
    _drawHud(canvas, w, h);
    if (phase == DivePhase.descending) {
      for (var i = 0; i < slots.length; i++) {
        _drawPowerButton(canvas, slots[i], powerButtonOf(i));
      }
      for (var i = 0; i < remotePowers.length; i++) {
        _drawPowerButton(canvas, remotePowers[i], powerButtonOf(i));
      }
      _drawPowerAuras(canvas);
      boosts.drawElan(canvas);
    }
    if (_cutVisible) _drawCutButton(canvas);
    if (_lockVisible) _drawLockButton(canvas);
    if (phase == DivePhase.reeling) {
      if (_boss != null) {
        final fade = 1 - _landPull;
        canvas.drawRect(screen, Paint()..color = const Color(0xFF04101C).withValues(alpha: 0.4 * fade));
        if (_apexBoss) _drawRageAura(canvas, w, h, fade);
        // Rien du combat avant que l'écran de la consigne ne s'efface.
        if (_rageIn < 0.3 && (_brief == null || _brief!.live || _brief!.rise >= 0)) _boss!.render(canvas, w, h);
      } else {
        if (_apexBoss) _drawRageAura(canvas, w, h);
        if (_rageIn < 0.3) _drawReel(canvas, w, h);
      }
      if (_rageIn > 0) _drawRageIntro(canvas, w, h);
      if (_bossShow >= 0 && _boss != null) _drawIntro(canvas, w, h, _bossShow);
      if (_brief != null && _boss != null && _bossShow < 0 && _rageIn <= 0) _drawBrief(canvas, w, h);
      if (_introOut >= 0 && _bossShow < 0 && _boss != null) _drawIntroOut(canvas, w, h);
    }
    _drawBubble(canvas, w, h);
    if (_landing) _drawLanding(canvas, w, h);
    // La fenêtre de maîtrise au premier plan : devant le bateau, la prise qui arrive et le voile de fin.
    if (phase != DivePhase.reeling) _drawMastery(canvas, w, h);
    if (_offer != null) _drawOffer(canvas, w, h);
    if (helpers.isNotEmpty) marks = _helperMarks;
    _drawMarks(canvas);
  }

  void _drawChest(Canvas canvas, Chest c) {
    final p = Offset(c.x, c.y + (c.taken ? 0 : sin(c.bob) * 3));
    if (c.tier == ChestTier.piece) return boosts._coin(canvas, p, 10);
    void halo(double r, List<Color> colors) =>
        canvas.drawCircle(p, r, Paint()..shader = Gradient.radial(p, r, colors, colors.length == 3 ? const [0, 0.5, 1] : null));
    switch (c.tier) {
      case ChestTier.perleFeu:
        halo(22, const [Color(0xCCFFD54F), Color(0x00FF9800)]);
        _drawObject(canvas, 'perle', p, 30);
      case ChestTier.nid:
        if (!c.taken) halo(46, const [Color(0x99FFF3C4), Color(0x00FFF3C4)]);
        _drawObject(canvas, 'nid', p, 54);
      case ChestTier.bouteille:
        _drawObject(canvas, 'bouteille', p, 32, angle: sin(c.bob * 0.7) * 0.2);
      default:
        final big = c.tier == ChestTier.grosCoffre;
        // Un vrai coffre est rare : son halo doré se voit de loin.
        if (!c.taken) {
          halo((big ? 62.0 : 48.0) * (1 + 0.12 * sin(clock * 3 + c.bob)), const [Color(0xB3FFE082), Color(0x40FFC93C), Color(0x00FFC93C)]);
        }
        _drawObject(canvas, big ? 'groscoffre' : 'coffre', p, big ? 48 : 36);
    }
  }

  /// Un objet dessiné (assets/sprites/decor/5_…), large de [wd] ; [anchor] est le point de l'image posé en [p].
  void _drawObject(Canvas canvas, String name, Offset p, double wd,
      {Offset anchor = const Offset(0.5, 0.5), double angle = 0, double flip = 1, double stretch = 1}) {
    final img = Sprites.decor['5_$name'];
    if (img == null) return;
    final ht = wd * img.height / img.width;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(angle);
    canvas.scale(flip, stretch);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromLTWH(-wd * anchor.dx, -ht * anchor.dy, wd, ht), Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  /// Espèce encore jamais pêchée, ni accrochée pendant cette plongée.
  bool _isNewSpecies(SwimmingFish f) =>
      spectating ? liveNew.contains(f.uid) : _isMyNewSpecies(f);

  bool _isMyNewSpecies(SwimmingFish f) =>
      !f.s.boss && !f.mount && !stats.cards.known.contains(f.s.id) && !caughtFish.any((c) => c.s.id == f.s.id);

  /// Carte « Sonar » : une grosse flèche vers chaque espèce qui manque au bestiaire (la plus proche de chaque,
  /// deux au plus), et une pastille au-dessus du poisson quand il est là. Les variantes ont leur étoile.
  void _drawSonar(Canvas canvas, double w, double h) {
    final lv = spectating ? liveSonar : stats.cards.sonarLevel;
    final hook = Offset(hookX, hookY - camY);
    final range = lv >= 3 ? 1350.0 : 900.0;
    final nearest = <String, (SwimmingFish, double)>{};
    for (final f in fishes) {
      // Seulement ceux qu'on peut encore atteindre : l'hameçon ne remonte pas.
      if (!_isNewSpecies(f) || f.y < hookY - 30) continue;
      final d = (Offset(f.x, f.y - camY) - hook).distance;
      if (d > range) continue;
      final old = nearest[f.s.id];
      if (old == null || d < old.$2) nearest[f.s.id] = (f, d);
    }
    final targets = nearest.values.toList()..sort((a, b) => a.$2.compareTo(b.$2));
    for (final (i, (f, d)) in targets.take(2).indexed) {
      final p = Offset(f.x, f.y - camY);
      final color = lv >= 4 ? f.s.rarity.color : const Color(0xFFFFC83D);
      final onScreen = p.dx > 10 && p.dx < w - 10 && p.dy > 130 && p.dy < h - 20;
      if (onScreen && d < stats.lightRadius * 1.1) {
        _drawNewSpeciesTag(canvas, p - Offset(0, f.h * 0.5 + 20 + 4 * sin(clock * 6)), color, w);
      } else {
        _sonarArrow(canvas, hook, p, color, 34, i == 0 ? tr('Nouveau !', 'New!') : null, w, h);
      }
    }
    // Niveau 5 : quand aucune espèce nouvelle n'est à portée, une petite flèche vers la variante qui manque.
    // Jamais vers les coffres ni les bouteilles : une flèche annonce toujours une nouveauté (Romain, 23/12).
    if (lv >= 5 && targets.isEmpty) {
      SwimmingFish? best;
      var bestD = range;
      for (final f in fishes) {
        if (f.s.boss || f.mount || f.y < hookY - 30 || !_isNewVariant(f)) continue;
        if (caughtFish.any((c) => c.s.id == f.s.id && c.variant == f.variant)) continue;
        final d = (Offset(f.x, f.y - camY) - hook).distance;
        // Dans la lumière, son étoile suffit.
        if (d < stats.lightRadius || d > bestD) continue;
        best = f;
        bestD = d;
      }
      if (best != null) _sonarArrow(canvas, hook, Offset(best.x, best.y - camY), best.variant.color, 18, null, w, h);
    }
  }

  /// Flèche pleine, bordée de sombre, qui pousse vers sa cible.
  void _sonarArrow(Canvas canvas, Offset hook, Offset target, Color color, double size, String? label, double w, double h) {
    final d = (target - hook).distance;
    if (d < 1) return;
    final dirV = (target - hook) / d;
    final push = 7 * (0.5 + 0.5 * sin(clock * 8));
    var tip = hook + dirV * (min(d - 24, 118.0) + push);
    tip = Offset(tip.dx.clamp(size, w - size), tip.dy.clamp(150.0, h - 60));
    final side = Offset(-dirV.dy, dirV.dx);
    final back = tip - dirV * size;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((back + side * size * 0.62).dx, (back + side * size * 0.62).dy)
      ..lineTo((back + dirV * size * 0.26).dx, (back + dirV * size * 0.26).dy)
      ..lineTo((back - side * size * 0.62).dx, (back - side * size * 0.62).dy)
      ..close();
    final glow = 0.5 + 0.5 * sin(clock * 8);
    canvas.drawCircle(tip - dirV * size * 0.5, size * 0.95, Paint()..color = color.withValues(alpha: 0.18 + 0.14 * glow));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.26
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF0B2B36));
    canvas.drawPath(path, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.1
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFFFFF));
    canvas.drawPath(path, Paint()..color = color);
    if (label != null) {
      final at = back - dirV * 16;
      _text(canvas, label, Offset(at.dx.clamp(50.0, w - 50), at.dy - 10), size: 15, center: true, outline: true, color: color);
    }
  }

  /// Pastille « Nouvelle espèce » posée au-dessus du poisson.
  void _drawNewSpeciesTag(Canvas canvas, Offset p, Color color, double w) {
    final label = tr('Nouvelle espèce !', 'New species!');
    const bw = 128.0, bh = 26.0;
    final c = Offset(p.dx.clamp(bw / 2 + 6, w - bw / 2 - 6), p.dy);
    final box = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: bw, height: bh), const Radius.circular(13));
    final tailX = p.dx.clamp(c.dx - bw / 2 + 14, c.dx + bw / 2 - 14);
    final tail = Path()
      ..moveTo(tailX - 7, c.dy + bh / 2 - 1)
      ..lineTo(tailX, c.dy + bh / 2 + 9)
      ..lineTo(tailX + 7, c.dy + bh / 2 - 1)
      ..close();
    final edge = Paint()
      ..color = const Color(0xFF0B2B36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(tail, edge);
    canvas.drawRRect(box, edge);
    canvas.drawPath(tail, Paint()..color = color);
    canvas.drawRRect(box, Paint()..color = color);
    _text(canvas, label, Offset(c.dx, c.dy - 9), size: 13.5, bold: true, center: true, shadow: false, color: const Color(0xFF0B2B36));
  }

  void _drawSparkle(Canvas canvas, Offset p, Color color, double dark) {
    final t = (sin(clock * 3 + p.dx) + 1) / 2;
    final a = dark * (0.25 + 0.5 * t);
    final paint = Paint()
      ..color = color.withValues(alpha: a)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(p, 10 + 6 * t, paint);
    final star = Paint()
      ..color = const Color(0xFFFFFFFF).withValues(alpha: a)
      ..strokeWidth = 1.5;
    final r = 8 + 5 * t;
    canvas.drawLine(p - Offset(r, 0), p + Offset(r, 0), star);
    canvas.drawLine(p - Offset(0, r), p + Offset(0, r), star);
  }

  /// Les poissons ferrés pendent à l'hameçon, bouche accrochée, et se balancent.
  void _drawCaught(Canvas canvas) {
    if (_boss != null) return;
    _drawHanging(canvas, Offset(hookX, hookY));
    if (_trophy case final f? when caughtFish.contains(f) && !_inBubble(f)) _drawHung(canvas, f, twinHook, _trophyLength);
  }

  double get _landPull => switch (_boss) { final _LandFight f => f.pull, _ => 0 };

  // Un boss garde sa taille de combat : il pend presque à l'horizontale, la gueule vers l'hameçon.
  double _hangLength(SwimmingFish f) => f.s.boss ? min(size.x * 0.8, 300.0) : min(f.len, 60.0);
  double _hangAngle(SwimmingFish f) => f.s.boss ? -0.45 + sin(f.wobble * 0.3) * 0.08 : -pi / 2 + sin(f.wobble * 0.5) * 0.25;

  /// Où pend la gueule de la prise [index], depuis l'hameçon.
  Offset _hangOffset(int index) {
    var y = 2.0;
    for (var i = 0; i < index; i++) {
      final f = caughtFish[i];
      if (f == _trophy) continue;
      y += _hangLength(f) * (f.s.boss ? 0.4 : 0.85);
    }
    return Offset(index.isOdd ? 6 : 0, y);
  }

  void _drawHanging(Canvas canvas, Offset hook, {SwimmingFish? skip}) {
    if (_netBag) return _drawNetBag(canvas, hook, skip);
    for (var i = 0; i < caughtFish.length; i++) {
      final f = caughtFish[i];
      if (f == skip || f == _trophy) continue;
      // Le boss de la bulle est dessiné par elle, au milieu de l'écran.
      if (!_inBubble(f)) _drawHung(canvas, f, hook + _hangOffset(i), _hangLength(f));
    }
  }

  /// Un poisson pendu par la gueule en [at].
  void _drawHung(Canvas canvas, SwimmingFish f, Offset at, double len) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(_hangAngle(f));
    final m = fishMouthOffset(f.s, len);
    drawFish(canvas, f.s, Offset(-m.dx, -m.dy), length: len, wobble: f.wobble, variant: f.variant, mutation: f.mutation, showMouth: false);
    canvas.restore();
  }

  void _drawHook(Canvas canvas, Offset p, {double alpha = 1.0}) {
    final a = alpha.clamp(0.0, 1.0);
    canvas.drawCircle(
      p,
      16,
      Paint()
        ..color = Color.fromRGBO(255, 243, 196, 0.4 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    drawHook(canvas, p, alpha: a);
  }

  /// Bouton rond d'un pouvoir, avec ses utilisations restantes, sa durée qui s'écoule et son délai.
  void _drawPowerButton(Canvas canvas, PowerSlot slot, Offset c) {
    final ready = slot.ready;
    final active = slot.timer > 0;
    final waiting = !active && slot.cooldown > 0 && slot.uses > 0;
    final pulse = (sin(clock * 4) + 1) / 2;
    if (ready) {
      canvas.drawCircle(c, powerRadius + 4 + 3 * pulse,
          Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.25 + 0.2 * pulse)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    canvas.drawCircle(c, powerRadius, Paint()..color = ready || active ? const Color(0xE64A2E17) : const Color(0x994A2E17));
    canvas.drawCircle(
        c,
        powerRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = ready ? const Color(0xFFFFD166) : const Color(0x66FFFFFF));
    if (active) {
      // Arc qui se vide pendant que le pouvoir agit.
      canvas.drawArc(Rect.fromCircle(center: c, radius: powerRadius + 5), -pi / 2, 2 * pi * (slot.timer / slot.timerMax), false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xFF80DEEA));
    } else if (waiting && slot.delay > 0) {
      // Délai avant la prochaine utilisation : un arc qui se remplit.
      canvas.drawArc(Rect.fromCircle(center: c, radius: powerRadius + 5), -pi / 2, 2 * pi * (1 - slot.cooldown / slot.delay).clamp(0.0, 1.0),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = const Color(0x99FFD166));
    }
    final art = powerArt[slot.id];
    if (!_drawArt(canvas, art, c, 44, alpha: ready || active ? 1 : 0.4)) {
      final tp = _icon(powerIcons[slot.id] ?? Icons.bolt_rounded, 34, ready || active ? const Color(0xFFFFFFFF) : const Color(0x66FFFFFF));
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    // Pastille : utilisations restantes.
    final b = c + const Offset(powerRadius * 0.72, -powerRadius * 0.72);
    canvas.drawCircle(b, 11, Paint()..color = slot.uses > 0 ? const Color(0xFFFFD166) : const Color(0xFF555555));
    _text(canvas, '${slot.uses}', b - const Offset(0, 9), size: 13, bold: true, center: true, color: const Color(0xFF4A2E17));
  }

  /// Halos des pouvoirs actifs autour de l'hameçon, et le bouclier.
  void _drawPowerAuras(Canvas canvas) {
    final pulse = (sin(clock * 4) + 1) / 2;
    final hook = Offset(hookX, hookY - camY);
    if (_powerOn('gros_hamecon')) {
      canvas.drawCircle(hook, stats.mouthRadius * 2.4, Paint()..color = Color.fromRGBO(255, 209, 102, 0.18 + 0.1 * pulse));
    }
    final sticky = [...slots, ...remotePowers].where((p) => p.id == 'hamecon_collant' && p.timer > 0).firstOrNull;
    if (sticky != null) {
      canvas.drawCircle(hook, stats.mouthRadius * sticky.value, Paint()..color = Color.fromRGBO(128, 222, 234, 0.18 + 0.1 * pulse));
    }
    if (shield) {
      canvas.drawCircle(hook, 20,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = const Color(0xAA80DEEA));
    }
  }

  /// Bouton de l'hameçon verrouillé (à gauche, au-dessus du Coupe-fil) : cadenas fermé quand il est allumé.
  void _drawLockButton(Canvas canvas) {
    final c = lockButton;
    final on = hookLocked;
    canvas.drawCircle(c, powerRadius, Paint()..color = on ? const Color(0xE6C0392B) : const Color(0xE60B2B36));
    canvas.drawCircle(
        c,
        powerRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = on ? const Color(0xFFFFD166) : const Color(0xFF8FDCD3));
    // Le cadenas dessiné est toujours fermé : ouvert, il reste le pictogramme.
    if (!on || !_drawArt(canvas, 'coop_cadenas', c, 38)) {
      final tp = _icon(on ? Icons.lock_rounded : Icons.lock_open_rounded, 30);
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    // Attente avant le prochain changement : un arc qui se vide.
    final wait = _lockReadyAt - clock;
    if (wait > 0 && stats.cards.hookLockDelay > 0) {
      canvas.drawCircle(c, powerRadius, Paint()..color = const Color(0x66000000));
      canvas.drawArc(
          Rect.fromCircle(center: c, radius: powerRadius - 4),
          -pi / 2,
          2 * pi * wait / stats.cards.hookLockDelay,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = const Color(0xFFFFFFFF));
    }
  }

  /// Bouton du Coupe-fil (à gauche) : décroche un poisson, la plongée continue.
  void _drawCutButton(Canvas canvas) {
    final c = cutButton;
    canvas.drawCircle(c, powerRadius, Paint()..color = const Color(0xE64A2E17));
    canvas.drawCircle(
        c,
        powerRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFFF8A65));
    if (!_drawArt(canvas, 'ciseaux', c, 40)) {
      final tp = _icon(Icons.content_cut_rounded, 30);
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }
    final b = c + const Offset(powerRadius * 0.72, -powerRadius * 0.72);
    canvas.drawCircle(b, 11, Paint()..color = const Color(0xFFFF8A65));
    _text(canvas, '$cutsLeft', b - const Offset(0, 9), size: 13, bold: true, center: true, color: const Color(0xFF4A2E17));
  }

  (Zone, bool)? _countedZone;
  (int, int) _zoneCount = (0, 0);

  /// Espèces connues et espèces en tout dans la région : comptées en y entrant, pas à chaque image.
  (int, int) _zoneSpecies(bool abyss) {
    if (_countedZone != (zone, abyss)) {
      _countedZone = (zone, abyss);
      final fish = allSpecies.where((s) =>
          !s.boss && s.world == realm && (abyss ? s.minDepth >= abyssDepth : s.minDepth < abyssDepth) && s.minDepth <= zone.bottom && s.maxDepth >= zone.top);
      _zoneCount = (fish.where((s) => stats.cards.known.contains(s.id)).length, fish.length);
    }
    return _zoneCount;
  }

  void _drawHud(Canvas canvas, double w, double h) {
    final depth = (hookY / ppm).round();
    _text(canvas, '$depth m', Offset(w - 66, 40), size: 26, outline: true, alignRight: true);
    _text(canvas, zone.label, Offset(w - 66, 74), size: 12, outline: true, alignRight: true, color: const Color(0xFFB2EBF2));
    final (fishCaught, fishTotal) = _zoneSpecies(depth >= abyssDepth && stats.abyssOpen);
    // Le bestiaire du spectateur ne dit rien sur la plongée qu'il regarde.
    if (!spectating) {
      _text(
      canvas,
      tr('$fishCaught/$fishTotal espèces', '$fishCaught/$fishTotal species'),
      Offset(w - 66, 91),
      size: 11,
      outline: true,
      alignRight: true,
      color: const Color(0xFFE0F7FA),
    );
    }

    // Jauge d'air : pastille crème bordée, une bulle au bout.
    final ratio = (timeLeft / stats.diveTime).clamp(0.0, 1.0);
    final frame = Rect.fromLTWH(14, 40, w * 0.5 + 16, 26);
    final frr = RRect.fromRectAndRadius(frame, const Radius.circular(13));
    canvas.drawRRect(frr.shift(const Offset(0, 3)), Paint()..color = const Color(0x44000000));
    canvas.drawRRect(frr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(
        frr.deflate(1.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF8FDCD3));
    final bar = Rect.fromLTWH(frame.left + 28, frame.top + 7, frame.width - 36, 12);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(6)), Paint()..color = const Color(0xFFD8EEF0));
    final low = ratio < 0.25 && sin(clock * 10) > 0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height), const Radius.circular(6)),
      Paint()..color = low ? const Color(0xFFFF5252) : Color.lerp(const Color(0xFFFF7A59), const Color(0xFF20C3B5), ratio)!,
    );
    // Bulle d'air.
    final bc = Offset(frame.left + 15, frame.center.dy);
    canvas.drawCircle(bc, 8, Paint()..color = const Color(0xFF8BE9FD));
    canvas.drawCircle(bc, 8, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFF0F8EA0));
    canvas.drawCircle(bc + const Offset(-2.5, -2.5), 2.4, Paint()..color = const Color(0xFFFFFFFF));
    if (_netBag) {
      _text(canvas, tr('Filet ${caughtFish.length}', 'Net ${caughtFish.length}'), Offset(18, 72), size: 13, outline: true);
    } else if (stats.cards.hooks > 1) {
      _text(canvas, tr('Crochets ${caughtFish.length}/${stats.cards.hooks}', 'Hooks ${caughtFish.length}/${stats.cards.hooks}'), Offset(18, 72), size: 13, outline: true);
    }
    if (phase == DivePhase.descending && comboCount > 0) {
      final cy = _netBag || stats.cards.hooks > 1 ? 92.0 : 72.0;
      _text(canvas, 'Combo ×$comboCount', Offset(18, cy), size: 13, outline: true, color: comboColor);
    }
    _drawCombo(canvas);
    // Une rareté annoncée arrive d'en dessous : un chevron pulsant au bas de l'écran indique où.
    if (phase == DivePhase.descending) {
      for (final f in fishes) {
        if (!f.announceDone || f.y < camY + h + 10 || f.y > camY + h * 1.8) continue;
        final col = f.s.boss ? const Color(0xFFFF8A65) : (f.variant.announced ? f.variant.color : f.s.rarity.color);
        final x = f.x.clamp(30.0, w - 30);
        final bob = 5 * sin(clock * 7);
        final y = h - 40 + bob;
        final path = Path()
          ..moveTo(x - 14, y - 8)
          ..lineTo(x, y + 6)
          ..lineTo(x + 14, y - 8);
        canvas.drawPath(path, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF0B2B36));
        canvas.drawPath(path, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = col);
      }
    }
    if (_swipeTuto && phase == DivePhase.descending) _drawSwipeTuto(canvas);
    if (_brakeTuto == 1) _drawBrakeTuto(canvas, w, h);
    for (final f in _floaters) {
      // Trois tailles et huit transparences seulement : chaque nouvelle valeur remet le texte en page et dessine
      // de nouvelles lettres, ce qui figeait l'image juste après un appui.
      final a = (((1 - f.age / 1.1) * 1.6).clamp(0.0, 1.0) * 8).ceil() / 8;
      final pop = f.age < 0.05 ? 0.8 : (f.age < 0.1 ? 0.9 : 1.0);
      if (a <= 0) continue;
      _text(canvas, f.text, Offset(f.x, f.y - camY), size: (f.big ? 20 : 15) * pop, center: true, outline: true,
          color: f.color.withValues(alpha: a));
    }

    if (zoneFade >= 0 && phase == DivePhase.descending) {
      // Fondu doux en haut de l'écran, au-dessus des annonces (poisson doré, légendaire…).
      final a = zoneFade < 0.8 ? zoneFade / 0.8 : (zoneFade < 2.6 ? 1.0 : max(0.0, 1 - (zoneFade - 2.6) / 1.4));
      final zy = h * 0.2 - 50;
      _text(canvas, zone.label, Offset(w / 2, zy + 6 * (1 - a)), size: 22, center: true, outline: true,
          color: Color.fromRGBO(236, 250, 252, 0.9 * a));
      canvas.drawLine(Offset(w / 2 - 60 * a, zy + 32), Offset(w / 2 + 60 * a, zy + 32),
          Paint()..color = Color.fromRGBO(220, 245, 250, 0.6 * a)..strokeWidth = 1.5);
    }
    if (bannerTime > 0 && _rageIn <= 0 && banner != null && _bubble < 0) _drawBanner(canvas, w, phase == DivePhase.reeling ? 250 : h * 0.2);
    if (phase == DivePhase.descending && _boss == null && _eclipseFade > 0.04 && realm == 3 && zone.hazard == Hazard.eclipse) {
      _drawEclipseBadge(canvas, w);
    }
    if (_seaTuto != null && phase == DivePhase.descending) _drawSeaTuto(canvas, w, h);
    if (_alertT >= 0 && phase == DivePhase.descending) _drawAlert(canvas, w, h);
  }

  /// Pastille compacte d'éclipse : lune éclipsée avec couronne dorée, « ×2 » et barre du temps restant.
  void _drawEclipseBadge(Canvas canvas, double w) {
    final a = _eclipseFade.clamp(0.0, 1.0);
    final pill = Rect.fromLTWH(w - 134, 110, 120, 29);
    final rr = RRect.fromRectAndRadius(pill, const Radius.circular(14.5));
    canvas.drawRRect(rr.shift(const Offset(0, 2)), Paint()..color = Color.fromRGBO(0, 0, 0, 0.32 * a));
    canvas.drawRRect(rr, Paint()..color = Color.fromRGBO(24, 13, 52, 0.88 * a));
    canvas.drawRRect(
      rr.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = Color.lerp(const Color(0xFFB388FF), const Color(0xFFFFD166), 0.5 + 0.5 * sin(clock * 5))!.withValues(alpha: 0.9 * a),
    );
    // Petite lune éclipsée entourée d'une couronne dorée.
    final mc = Offset(pill.left + 16, pill.top + 12.5);
    canvas.drawCircle(
      mc,
      9,
      Paint()
        ..color = Color.fromRGBO(255, 209, 102, 0.42 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(mc, 6.2, Paint()..color = Color.fromRGBO(255, 214, 112, 0.95 * a));
    canvas.drawCircle(mc.translate(-2.0, -0.6), 5.6, Paint()..color = Color.fromRGBO(20, 11, 44, a));
    // Libellé compact.
    _text(
      canvas,
      tr('Éclipse ×2', 'Eclipse ×2'),
      Offset(pill.left + 29, pill.top + 4.5),
      size: 11.5,
      bold: true,
      color: Color.fromRGBO(255, 224, 130, a),
    );
    // Barre de compte à rebours intégrée en bas de la pastille.
    final ratio = _eclipseLen > 0 ? (_eclipseLeft / _eclipseLen).clamp(0.0, 1.0) : 0.0;
    final bar = Rect.fromLTWH(pill.left + 29, pill.bottom - 7.5, pill.width - 39, 3.8);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)), Paint()..color = Color.fromRGBO(255, 255, 255, 0.16 * a));
    if (ratio > 0) {
      final fill = Rect.fromLTWH(bar.left, bar.top, bar.width * ratio, bar.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(fill, const Radius.circular(2)),
        Paint()
          ..shader = Gradient.linear(
            bar.centerLeft,
            bar.centerRight,
            [Color.fromRGBO(179, 136, 255, a), Color.fromRGBO(255, 209, 102, a)],
          ),
      );
    }
  }

  /// Le requin squelette géant : l'écran s'assombrit, le monstre traverse de la tête à la queue et avale l'hameçon.
  void _drawShark(Canvas canvas, double w, double h) {
    final t = _shark;
    // L'ombre monte fortement puis se dissipe une fois le monstre passé.
    final dark = (t < 1.25 ? (t / 0.45).clamp(0.0, 1.0) : max(0.0, 1 - (t - 1.25) / 0.85)) * 0.72;
    canvas.drawRect(Offset.zero & Size(w, h), Paint()..color = Color.fromRGBO(0, 0, 0, dark));
    final art = Sprites.shark;
    if (art == null) return;
    final (left, right) = art;
    // Repères de l'image entière : 5800 de large, la gueule en (4886, 1135).
    final k = w * 7.2 / 5800;
    final mouth = Offset(w * 0.5 + w * 7.6 * (t - 0.95), h * 0.5 + sin(t * 9) * 5);
    final at = mouth - const Offset(4886, 1135) * k;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final (img, x) in [(left, 0), (right, 2899)]) {
      // Taille d'origine d'une moitié, quelle que soit la définition chargée.
      final dst = Rect.fromLTWH(at.dx + x * k, at.dy, 2901 * k, 2153 * k);
      if (dst.right < 0 || dst.left > w) continue;
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, paint);
    }
  }

  /// Les petites étoiles centrées : la maîtrise d'une espèce ([max] : 5 pour un poisson, 3 pour un boss).
  void _drawStars(Canvas canvas, Offset center, int stars, {required int max, double r = 9, double pop = 1}) {
    for (var i = 0; i < max; i++) {
      final c = center + Offset((i - (max - 1) / 2) * r * 2.5, 0);
      final k = i == stars - 1 ? pop : 1.0;
      final path = Path();
      for (var j = 0; j < 10; j++) {
        final a = -pi / 2 + j * pi / 5;
        final d = (j.isEven ? r : r * 0.45) * k;
        final p = c + Offset(cos(a) * d, sin(a) * d);
        j == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = i < stars ? const Color(0xFFFFC02E) : const Color(0xFFCFE0E2));
    }
  }

  /// Ouvre ce qu'un `restore` refermera : un calque pour un fondu, et rien de coûteux à pleine opacité.
  void _fadeLayer(Canvas canvas, Rect bounds, double alpha) {
    if (alpha >= 1) {
      canvas.save();
    } else {
      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    }
  }

  void _drawCreamPanel(Canvas canvas, Rect panel) {
    final rr = RRect.fromRectAndRadius(panel, const Radius.circular(20));
    canvas.drawRRect(rr.shift(const Offset(0, 5)), Paint()..color = const Color(0x44000000));
    canvas.drawRRect(rr, Paint()..color = const Color(0xF2FFFDF7));
    canvas.drawRRect(
        rr.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF8FDCD3));
  }

  /// La maîtrise qui avance, juste après la prise : une petite carte qui ne demande rien.
  void _drawMastery(Canvas canvas, double w, double h) {
    final list = _mastery;
    if (list == null) return;
    // Le filet remonte bien plus d'espèces que l'écran n'en tient : les huit premières.
    if (list.length > 1) return _drawMasteryList(canvas, w, h, list.take(8).toList());
    final m = list.first;
    final t = _masteryTime;
    final alpha = min(1.0, min(t / 0.2, (_masteryShow - t) / 0.3)).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    // Sous le bandeau « Ferré ! ».
    final panel = Rect.fromLTWH(w / 2 - 120, h * 0.2 + 46, 240, 78);
    _fadeLayer(canvas, panel.inflate(10), alpha);
    _drawCreamPanel(canvas, panel);
    final k = Curves.easeInOut.transform(((t - 0.35) / 0.9).clamp(0.0, 1.0));
    final count = m.before + (m.after - m.before) * k;
    final steps = masteryStepsOf(m.s);
    final stars = masteryStars(m.s, count.floor());
    final gained = stars > masteryStars(m.s, m.before);
    _text(canvas, m.s.name, Offset(w / 2, panel.top + 7), size: 14, bold: true, center: true, shadow: false, color: const Color(0xFF123C4C), maxWidth: 220);
    _drawStars(canvas, Offset(w / 2, panel.top + 36), stars, max: steps.length, pop: gained ? 1 + 0.6 * (1 - ((t - 1.25) / 0.4).clamp(0.0, 1.0)) : 1);
    final maxed = stars >= steps.length;
    final from = stars == 0 ? 0 : steps[stars - 1];
    final to = maxed ? from : steps[stars];
    final bar = Rect.fromLTWH(panel.left + 24, panel.top + 50, panel.width - 48, 6);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(3)), Paint()..color = const Color(0x33004050));
    final part = maxed ? 1.0 : ((count - from) / (to - from)).clamp(0.0, 1.0);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * part, bar.height), const Radius.circular(3)),
        Paint()..color = const Color(0xFFFFC02E));
    final unlocked = gained && masteryStars(m.s, m.before) < eclairStars && stars >= eclairStars;
    _text(
        canvas,
        unlocked
            ? tr('Prise éclair débloquée !', 'Flash catch unlocked!')
            : gained
                ? tr('Une étoile de plus !', 'One more star!')
                : (maxed ? tr('Maîtrise complète', 'Fully mastered') : tr('${count.floor()} / $to prises', '${count.floor()} / $to catches')),
        Offset(w / 2, panel.top + 59),
        size: 11,
        bold: true,
        center: true,
        shadow: false,
        color: gained ? const Color(0xFFE0573A) : const Color(0xFF4A7A88));
    canvas.restore();
  }

  /// Plusieurs espèces remontées : chacune sa ligne, avec ses étoiles et son propre compteur.
  void _drawMasteryList(Canvas canvas, double w, double h, List<({Species s, int before, int after})> list) {
    final t = _masteryTime;
    final alpha = min(1.0, min(t / 0.2, (_masteryShow - t) / 0.3)).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    final panel = Rect.fromLTWH(w / 2 - 140, h * 0.2 + 46, 280, 16 + 30.0 * list.length);
    _fadeLayer(canvas, panel.inflate(10), alpha);
    _drawCreamPanel(canvas, panel);
    final k = Curves.easeInOut.transform(((t - 0.35) / 0.9).clamp(0.0, 1.0));
    for (final (i, m) in list.indexed) {
      final count = m.before + (m.after - m.before) * k;
      final steps = masteryStepsOf(m.s);
      final stars = masteryStars(m.s, count.floor());
      final gained = stars > masteryStars(m.s, m.before);
      final maxed = stars >= steps.length;
      final from = stars == 0 ? 0 : steps[stars - 1];
      final to = maxed ? from : steps[stars];
      final y = panel.top + 8 + 30.0 * i;
      _text(canvas, m.s.name, Offset(panel.left + 14, y + 5), size: 12, bold: true, shadow: false, color: const Color(0xFF123C4C));
      _drawStars(canvas, Offset(panel.right - 106, y + 12), stars, max: steps.length, r: 5, pop: gained ? 1 + 0.6 * (1 - ((t - 1.25) / 0.4).clamp(0.0, 1.0)) : 1);
      final part = maxed ? 1.0 : ((count - from) / (to - from)).clamp(0.0, 1.0);
      final bar = Rect.fromLTWH(panel.right - 137, y + 21, 62, 4);
      canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(2)), Paint()..color = const Color(0x33004050));
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * part, bar.height), const Radius.circular(2)),
          Paint()..color = const Color(0xFFFFC02E));
      _text(canvas, maxed ? tr('Maîtrisé', 'Mastered') : '${count.floor()} / $to', Offset(panel.right - 14, y + 6),
          size: 11, bold: true, alignRight: true, shadow: false, color: gained ? const Color(0xFFE0573A) : const Color(0xFF4A7A88));
    }
    canvas.restore();
  }

  /// Prise éclair : le poisson attend, un seul geste suffit.
  void _drawEclair(Canvas canvas, double w, double h) {
    final f = hooked!;
    final panel = Rect.fromLTWH(w / 2 - 130, 84, 260, 112);
    _drawCreamPanel(canvas, panel);
    _text(canvas, f.s.name, Offset(w / 2, panel.top + 9), size: 17, outline: true, center: true, maxWidth: 240,
        color: f.variant != Variant.normal ? f.variant.color : f.s.rarity.color);
    _drawStars(canvas, Offset(w / 2, panel.top + 45), _starsOf(f.s), max: masteryStepsOf(f.s).length);
    drawFish(canvas, f.s, Offset(w / 2 + sin(clock * 12) * 6, panel.top + 79), length: 46, wobble: clock * 14, showMouth: false, variant: f.variant);
    _text(canvas, _starsOf(f.s) >= eclairPerfectStars ? tr('PRISE ÉCLAIR PARFAITE', 'PERFECT FLASH CATCH') : tr('PRISE ÉCLAIR', 'FLASH CATCH'), Offset(w / 2, panel.top + 93), size: 11, bold: true, center: true, shadow: false, color: const Color(0xFF0F8EA0));
    if (_eclairTime >= 0.25) {
      final bounce = sin(clock * 7) * 6;
      _text(canvas, finger ? tr('Glisse vers le haut !', 'Flick up!') : tr('Touche l\'écran !', 'Tap the screen!'), Offset(w / 2, h * 0.5 - 20 + bounce),
          size: 26, outline: true, center: true, color: const Color(0xFFFFE082));
    }
  }

  void _drawReel(Canvas canvas, double w, double h) {
    if (eclair) return _drawEclair(canvas, w, h);
    final panel = Rect.fromLTWH(16, 84, w - 32, 150);
    // Panneau crème bordé de lagon, comme l'interface.
    final prr = RRect.fromRectAndRadius(panel, const Radius.circular(20));
    canvas.drawRRect(prr.shift(const Offset(0, 5)), Paint()..color = const Color(0x44000000));
    canvas.drawRRect(prr, Paint()..color = const Color(0xF2FFFDF7));
    canvas.drawRRect(
        prr.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF8FDCD3));
    final f = hooked!;
    final extra = [
      if (f.variant != Variant.normal) f.variant.label,
      if (f.mutation != Mutation.aucune) f.mutation.label,
    ].join(', ');
    final name = f.s.name;
    _text(canvas, name, Offset(panel.center.dx, panel.top + 10),
        size: 17, outline: true, center: true, maxWidth: panel.width - 20, color: f.variant != Variant.normal ? f.variant.color : f.s.rarity.color);
    _text(canvas, extra.isEmpty ? f.s.rarity.label : '${f.s.rarity.label}, ${extra.toLowerCase()}', Offset(panel.center.dx, panel.top + 34),
        size: 12, bold: true, center: true, shadow: false, color: const Color(0xFF4A7A88));

    final bar = reelBar;
    canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(17)), Paint()..color = const Color(0xFF16324F));
    if (pulling) {
      // Il tire : la barre clignote en rouge.
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar.inflate(3), const Radius.circular(20)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Color.fromRGBO(255, 82, 82, 0.6 + 0.4 * sin(clock * 30)),
      );
    }
    final zone = Rect.fromLTWH(bar.left + bar.width * reelZone, bar.top, bar.width * stats.reelZone, bar.height);
    final inside = reelFish >= reelZone && reelFish <= reelZone + stats.reelZone;
    canvas.drawRRect(
      RRect.fromRectAndRadius(zone, const Radius.circular(17)),
      Paint()
        ..color = _inverted
            ? (inside ? Color.fromRGBO(255, 82, 82, 0.6 + 0.3 * sin(clock * 25)) : const Color(0xCC7CFC9A))
            : (inside ? const Color(0xCC7CFC9A) : const Color(0x997CB8FC)),
    );
    if (prehistoric) _drawElectricEdges(canvas, bar);
    if (_shock > 0) {
      // Électrocuté : la zone grésille, bloquée.
      canvas.drawRRect(
          RRect.fromRectAndRadius(zone.inflate(2), const Radius.circular(18)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = Color.fromRGBO(255, 241, 118, 0.6 + 0.4 * sin(clock * 60)));
    }
    // Avant une saccade, il tremble : c'est le signal pour se préparer.
    final shake = reelTell > 0 ? sin(clock * 90) * 3 : 0.0;
    drawFish(canvas, f.s, Offset(bar.left + bar.width * reelFish + shake, bar.center.dy),
        length: 30, dir: reelTarget >= reelFish ? 1 : -1, wobble: clock * (pulling ? 30 : 12), showMouth: false, variant: f.variant);
    if (reelStyle == ReelStyle.legende && reelPhase2) {
      // Jauge de tension du fil : pleine, le fil casse.
      final t = Rect.fromLTWH(bar.left, bar.top - 16, bar.width, 6);
      canvas.drawRRect(RRect.fromRectAndRadius(t, const Radius.circular(3)), Paint()..color = const Color(0x55000000));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(t.left, t.top, t.width * tension, t.height), const Radius.circular(3)),
        Paint()..color = Color.lerp(const Color(0xFFFFE082), const Color(0xFFFF5252), tension)!,
      );
    }

    final prog = Rect.fromLTWH(bar.left, bar.bottom + 14, bar.width, 10);
    canvas.drawRRect(RRect.fromRectAndRadius(prog, const Radius.circular(5)), Paint()..color = const Color(0xFF16324F));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(prog.left, prog.top, prog.width * reelProgress.clamp(0, 1), prog.height),
          const Radius.circular(5)),
      Paint()..color = const Color(0xFFFFD54F),
    );
    _text(
        canvas,
        pulling
            ? tr('Il tire : laisse-le filer, sinon le fil casse !', 'It pulls: let it run or the line snaps!')
            : (_inverted ? tr('Il te chasse : garde-le hors de la zone verte !', 'It hunts you: keep it out of the green zone!') : tr('Glisse le doigt pour garder le poisson dans la zone', 'Slide your finger to keep the fish in the zone')),
        Offset(panel.center.dx, prog.bottom + 8),
        size: 11,
        center: true,
        bold: pulling,
        color: pulling ? const Color(0xFFE0573A) : const Color(0xFF4A7A88),
        shadow: false);
    if (_reelWaitTap && !_reelTuto && _reelWaitTime >= 0.2) {
      // Au milieu de l'écran : ce qu'il faut faire pour lancer le combat.
      final blink = 0.65 + 0.35 * (sin(clock * 5) + 1) / 2;
      _text(canvas, finger ? tr('Glisse le doigt', 'Slide your finger') : tr('Touche l\'écran', 'Tap the screen'), Offset(w / 2, h * 0.5 - 20),
          size: 24, outline: true, center: true, color: Color.fromRGBO(255, 255, 255, blink));
    }
    if (_reelTuto) _renderReelTuto(canvas, panel, bar);
    if (_tensionTuto) _renderTensionTuto(canvas, panel, bar);
  }

  /// Bords électrifiés de la barre : petits éclairs jaunes qui crépitent.
  void _drawElectricEdges(Canvas canvas, Rect bar) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = Color.fromRGBO(255, 241, 118, 0.55 + 0.45 * sin(clock * 23).abs());
    for (final side in [-1.0, 1.0]) {
      final x = side < 0 ? bar.left + 3 : bar.right - 3;
      final path = Path()..moveTo(x, bar.top + 2);
      for (var i = 1; i <= 5; i++) {
        final jitter = sin(clock * 40 + i * 2.1 + side) * 4;
        path.lineTo(x - side * (4 + jitter.abs()) * (i.isOdd ? 1 : 0.2), bar.top + 2 + i * (bar.height - 4) / 5);
      }
      canvas.drawPath(path, paint);
    }
  }

  /// Le doigt qui montre le geste du mini-jeu, façon tutoriel de jeu de pêche.
  void _renderReelTuto(Canvas canvas, Rect panel, Rect bar) {
    final zoneCenter = bar.left + bar.width * (reelZone + stats.reelZone / 2);
    final top = _tutoTop(bar) + 30;
    // Fond pour lire le texte.
    final box = Rect.fromLTWH(bar.left - 8, top - 6, bar.width + 16, 128);
    final brr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(brr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(
        brr.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFF20C3B5));
    _text(canvas, tr('Garde le poisson dans la zone verte', 'Keep the fish in the green zone'), Offset(box.center.dx, top + 4), size: 16, bold: true, center: true,
        color: const Color(0xFF0F8EA0), shadow: false);
    _text(canvas, tr('Glisse le doigt à gauche et à droite.\nLa barre jaune se remplit : le poisson est ferré !', 'Slide your finger left and right.\nThe yellow bar fills up: the fish is caught!'),
        Offset(box.center.dx, top + 28), size: 13, center: true, color: const Color(0xFF123C4C), shadow: false);
    final blink = (sin(_reelTutoTime * 5) + 1) / 2;
    _text(canvas, tr('Touche l\'écran pour commencer', 'Tap the screen to start'), Offset(box.center.dx, top + 92),
        size: 13, bold: true, center: true, color: Color.fromRGBO(224, 87, 58, 0.5 + 0.5 * blink), shadow: false);
    // Le doigt sous la barre, qui suit la zone.
    final icon = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(Icons.touch_app_rounded.codePoint),
        style: const TextStyle(
            fontFamily: 'MaterialIcons', fontSize: 54, color: Color(0xFFFFFFFF), shadows: [Shadow(color: Color(0xCC000000), blurRadius: 8)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    icon.paint(canvas, Offset(zoneCenter - icon.width * 0.42, bar.top + 6));
  }

  double _tutoTop(Rect bar) => bar.bottom + 14 + 10 + 22;

  /// Explication de la jauge de tension, la première fois qu'un poisson de légende tire.
  void _renderTensionTuto(Canvas canvas, Rect panel, Rect bar) {
    final top = _tutoTop(bar) + 30;
    final box = Rect.fromLTWH(bar.left - 8, top - 6, bar.width + 16, 150);
    final rr = RRect.fromRectAndRadius(box, const Radius.circular(16));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    canvas.drawRRect(
        rr.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFE0573A));
    // Les deux bords électrifiés clignotent.
    for (final x in [bar.left, bar.right]) {
      canvas.drawCircle(Offset(x, bar.center.dy), 24,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = Color.fromRGBO(255, 241, 118, 0.5 + 0.5 * sin(clock * 8)));
    }
    _text(canvas, tr('Le mini-jeu', 'The mini-game'), Offset(box.center.dx, top + 6), size: 17, bold: true, center: true,
        color: const Color(0xFFE0573A), shadow: false);
    _text(
        canvas,
        _inverted
            ? tr('Ici, il te chasse : garde le poisson HORS\nde la zone verte pour remplir la jauge.\nLes bords sont électrifiés : les toucher\nte bloque une demi-seconde !', 'Here, it hunts you: keep the fish OUT\nof the green zone to fill the gauge.\nThe edges are electrified: touching them\nstuns you for half a second!')
            : tr('Garde le poisson DANS la zone verte\npour remplir la jauge jaune.\nLes bords sont électrifiés : les toucher\nte bloque une demi-seconde !', 'Keep the fish IN the green zone\nto fill the yellow gauge.\nThe edges are electrified: touching them\nstuns you for half a second!'),
        Offset(box.center.dx, top + 30),
        size: 13,
        center: true,
        color: const Color(0xFF123C4C),
        shadow: false);
    if (_tensionTutoTime > 1.0) {
      final blink = (sin(_tensionTutoTime * 5) + 1) / 2;
      _text(canvas, tr('Touche l\'écran pour continuer', 'Tap the screen to continue'), Offset(box.center.dx, top + 118),
          size: 13, bold: true, center: true, color: Color.fromRGBO(224, 87, 58, 0.5 + 0.5 * blink), shadow: false);
    }
  }

  /// Repère du poisson recherché : une flèche dorée qui rebondit.
  void _drawWantedPin(Canvas canvas, Offset at) {
    final y = at.dy - 6 - 4 * sin(clock * 6).abs();
    final path = Path()
      ..moveTo(at.dx, y)
      ..lineTo(at.dx - 8, y - 11)
      ..lineTo(at.dx + 8, y - 11)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF000000).withValues(alpha: 0.5)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFD166));
    canvas.drawCircle(Offset(at.dx, y - 17), 5, Paint()..color = const Color(0xFFFFD166));
  }

  static double _hash(int n) {
    final x = sin(n * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  final Map<String, (TextPainter, TextPainter?)> _tpCache = {};
  static const int _maxTpCache = 120;

  /// Texte déjà mis en page : [make] n'est appelé que s'il ne l'a pas encore été, car la mise en page coûte cher.
  (TextPainter, TextPainter?) _laidOut(String key, (TextPainter, TextPainter?) Function() make) {
    // Ce qui vient de servir repasse en fin de file : le chrono, qui change dix fois par seconde, chassait sinon les
    // textes fixes, remis en page en boucle.
    final known = _tpCache.remove(key);
    if (known != null) return _tpCache[key] = known;
    if (_tpCache.length >= _maxTpCache) {
      final oldest = _tpCache.remove(_tpCache.keys.first);
      oldest?.$1.dispose();
      oldest?.$2?.dispose();
    }
    return _tpCache[key] = make();
  }

  /// Pose un dessin de [Sprites.icons] centré en [c] ; faux s'il n'est pas chargé.
  bool _drawArt(Canvas canvas, String? name, Offset c, double size, {double alpha = 1, double squash = 1}) {
    final img = Sprites.icons[name];
    if (img == null) return false;
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromCenter(center: c, width: size * squash, height: size),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, alpha));
    return true;
  }

  /// Icône d'un bouton, prête à dessiner.
  TextPainter _icon(IconData icon, double size, [Color color = const Color(0xFFFFFFFF)]) => _laidOut(
      'icone|${icon.codePoint}|$size|${color.toARGB32()}',
      () => (
            TextPainter(
              text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, fontSize: size, color: color)),
              textDirection: TextDirection.ltr,
            )..layout(),
            null
          )).$1;

  /// Texte du jeu. [outline] : contour épais sombre, façon jeu (lisible sur tous les fonds).
  void _text(Canvas canvas, String s, Offset at,
      {double size = 14,
      Color color = const Color(0xFFFFFFFF),
      bool bold = false,
      bool center = false,
      bool alignRight = false,
      double? maxWidth,
      bool outline = false,
      bool shadow = true}) {
    final alpha = color.a;
    final key = '$s|$size|${color.toARGB32()}|$bold|$center|$alignRight|$maxWidth|$outline|$shadow';
    final (tp, o) = _laidOut(key, () {
      TextPainter make(TextStyle st) => TextPainter(
            textAlign: center ? TextAlign.center : TextAlign.left,
            text: TextSpan(text: s, style: st),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: maxWidth ?? double.infinity);
      final base = TextStyle(
        fontSize: size,
        fontWeight: bold || outline ? FontWeight.w900 : FontWeight.w400,
        letterSpacing: outline ? 0.3 : null,
      );
      final tp = make(base.copyWith(
        color: color,
        shadows: shadow && !outline ? const [Shadow(color: Color(0x88000000), blurRadius: 4)] : null,
      ));
      TextPainter? o;
      if (outline) {
        o = make(base.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = max(3.0, size * 0.2)
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFF0B2B36).withValues(alpha: alpha),
          shadows: [Shadow(color: const Color(0xFF000000).withValues(alpha: 0.35 * alpha), offset: const Offset(0, 2), blurRadius: 2)],
        ));
      }
      return (tp, o);
    });
    var dx = at.dx;
    if (center) dx -= tp.width / 2;
    if (alignRight) dx -= tp.width;
    o?.paint(canvas, Offset(dx, at.dy));
    tp.paint(canvas, Offset(dx, at.dy));
  }

  /// Bandeau d'annonce : pastille crème bordée de la couleur de l'annonce, qui apparaît en rebondissant.
  void _drawBanner(Canvas canvas, double w, double y) {
    final a = min(1.0, bannerTime * 2.5);
    final age = bannerTotal - bannerTime;
    final pop = age < 0.25 ? Curves.easeOutBack.transform((age / 0.25).clamp(0.0, 1.0)) : 1.0;
    final accent = bannerColor == const Color(0xFFFFFFFF) ? const Color(0xFF20C3B5) : bannerColor;
    final (tp, _) = _laidOut(
        'annonce|$banner|$w',
        () => (
              TextPainter(
                textAlign: TextAlign.center,
                text: TextSpan(
                    text: banner,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF123C4C), letterSpacing: 0.2)),
                textDirection: TextDirection.ltr,
              )..layout(maxWidth: w - 80),
              null
            ));
    final r = Rect.fromCenter(center: Offset(w / 2, y + tp.height / 2 + 10), width: tp.width + 36, height: tp.height + 20);
    canvas.save();
    canvas.translate(r.center.dx, r.center.dy);
    canvas.scale(0.6 + 0.4 * pop);
    canvas.translate(-r.center.dx, -r.center.dy);
    final rr = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    _fadeLayer(canvas, r.inflate(12), a);
    canvas.drawRRect(rr.shift(const Offset(0, 4)), Paint()..color = const Color(0x55000000));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFFFFDF7));
    // Liseré de couleur (rareté, variante…) et petit reflet.
    canvas.drawRRect(
        rr.deflate(1.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accent);
    tp.paint(canvas, Offset(r.center.dx - tp.width / 2, r.top + 10));
    canvas.restore();
    canvas.restore();
  }
}

/// Un danger de zone : oursin, méduse, anguille électrique ou courant.
class HazardObj {
  HazardObj(this.kind, this.x, this.y, {this.vx = 0, this.dir = 1});
  final Hazard kind;
  final int uid = ++_liveIds;
  double x, y, vx, dir;
  double cooldown = 0, phase = 0;

  /// Rayon de contact (les courants sont des bandes, voir [inside]).
  double get r => switch (kind) {
        Hazard.oursins => 13,
        Hazard.meduses => 16,
        Hazard.anguilles => 10,
        _ => 0,
      };

  bool inside(double px, double py) {
    switch (kind) {
      case Hazard.courants:
        return (py - y).abs() < ppm * 1.6;
      case Hazard.bulles:
        return (px - x).abs() < 32 && (py - y).abs() < 34;
      case Hazard.algues:
        return (px - x).abs() < 35 && (py - y).abs() < ppm * 2.5;
      case Hazard.anguilles:
        // Corps allongé : un segment de 90 px derrière la tête.
        final tail = x - dir * 90;
        final lo = min(x, tail), hi = max(x, tail);
        return px > lo - 8 && px < hi + 8 && (py - y - sin(phase + (px - x) / 20) * 5).abs() < 10;
      case Hazard.portails:
        // Tout l'anneau dessiné emmène, pas seulement son centre.
        final dx = (px - x) / 34, dy = (py - y) / 40;
        return dx * dx + dy * dy < 1;
      // La lave et la tête du météore touchent dès qu'on les frôle.
      case Hazard.lave || Hazard.meteores:
        return (Offset(px, py) - Offset(x, y)).distance < 24;
      default:
        return (Offset(px, py) - Offset(x, y)).distance < r + 6;
    }
  }
}

/// Petit texte qui s'envole au-dessus de l'hameçon.
class _Floater {
  _Floater(this.text, this.x, this.y, this.color, {this.big = false});
  String text;
  double x, y;
  Color color;
  bool big;
  double age = 0;

  /// Déjà annoncé aux spectateurs.
  bool told = false;

  void reset(String text, double x, double y, Color color, {bool big = false}) {
    this.text = text;
    this.x = x;
    this.y = y;
    this.color = color;
    this.big = big;
    age = 0;
    told = false;
  }
}


/// Où écrire les records de l'équipage, du moins profond au plus profond : juste au-dessus de leur tiret, et plus bas
/// s'ils sont trop près les uns des autres ou de mon propre record ([own], haut de mon étiquette).
List<(String, int, double)> mateRecordLabels(List<(String, int)> records, double ppm, [double? own]) {
  const gap = 15.0;
  final sorted = [...records]..sort((a, b) => a.$2.compareTo(b.$2));
  final out = <(String, int, double)>[];
  var free = double.negativeInfinity;
  for (final (name, depth) in sorted) {
    var y = max(depth * ppm - 16, free);
    if (own != null && (y - own).abs() < gap) y = own + gap;
    out.add((name, depth, y));
    free = y + gap;
  }
  return out;
}

/// Les textes de la planche, mis en page une seule fois : elle est redessinée à chaque image sur l'accueil.
final _signTexts = <String, TextPainter>{};

/// La planche du record : pendue par une corde à la surface ([surfaceY]), à 7 m dessous, à 80 % de la largeur.
/// Dessinée pareil sur l'accueil et en plongée, pour qu'il n'y ait pas de faux raccord.
void drawRecordSign(Canvas canvas, double w, double surfaceY, double record, double clock) {
  final y = surfaceY + 7 * ppm;
  final x = w * 0.8 + sin(clock * 0.8) * 3;
  final sway = sin(clock * 1.1) * 0.05;
  canvas.drawLine(Offset(w * 0.8, surfaceY), Offset(x, y - 26), Paint()..color = const Color(0xCCD7C29A)..strokeWidth = 2);
  if (Sprites.buoy case final img?) {
    // La ligne de flottaison est tout en bas du dessin.
    const h = 62.0;
    final bw = h * img.width / img.height;
    canvas.save();
    canvas.translate(w * 0.8, surfaceY + sin(clock * 1.6 + 1) * 2);
    canvas.rotate(sin(clock * 1.1 + 1) * 0.07);
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(-bw / 2, -h * 0.9, bw, h),
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }
  canvas.save();
  canvas.translate(x, y);
  canvas.rotate(sway);
  final plank = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 96, height: 52), const Radius.circular(8));
  canvas.drawRRect(plank.shift(const Offset(0, 4)), Paint()..color = const Color(0x55000000));
  canvas.drawRRect(
      plank,
      Paint()..shader = Gradient.linear(const Offset(0, -26), const Offset(0, 26), [const Color(0xFFC8925A), const Color(0xFF9A6634)]));
  final grain = Paint()..color = const Color(0x33000000)..strokeWidth = 1.2;
  for (final gy in [-14.0, 2.0, 16.0]) {
    canvas.drawLine(Offset(-40, gy), Offset(40, gy + 1.5), grain);
  }
  canvas.drawRRect(plank, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = const Color(0xFF5C3A1B));
  for (final nx in [-38.0, 38.0]) {
    canvas.drawCircle(Offset(nx, -18), 2.6, Paint()..color = const Color(0xFF5C3A1B));
  }
  void label(String text, double dy, double size, Color color) {
    final tp = _signTexts[text] ??= TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(-tp.width / 2, dy));
  }

  label('RECORD', -20, 11, const Color(0xFFFFF1D6));
  label('${record.round()} m', -6, 20, const Color(0xFF3B2410));
  canvas.restore();
}
