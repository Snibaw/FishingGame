import '../lang.dart';

/// Équipages : ce que rapportent les missions et les niveaux. On équilibre ici (points : aussi dans server/src/crews.js).
const crewSize = 20;
const dailyMissionPoints = 20, weeklyMissionPoints = 60;

/// XP de pêche en plus par niveau d'équipage, pour tous les membres.
const crewXpPerLevel = 0.10;

/// Points pour passer du niveau [level] au suivant : 200, 300, 400… (niveau 5 : 1 400 au total, niveau 10 : 5 400).
int crewCost(int level) => 100 + 100 * level;

/// Niveau, points dans ce niveau et points pour le finir.
(int, int, int) crewLevelOf(int points) {
  var level = 1, left = points;
  while (left >= crewCost(level)) {
    left -= crewCost(level);
    level++;
  }
  return (level, left, crewCost(level));
}

/// Bulle d'air envoyée par un équipier qui regarde : part de l'air de la plongée, une seule fois par plongée.
const friendBubbleShare = 0.1;

/// Niveaux qui ouvrent quelque chose. Les skins restent acquis en quittant l'équipage.
const crewFlagLevel = 3, crewTrailLevel = 5, crewChestLevel = 7, crewBoatLevel = 10, crewHookLevel = 15, crewBoat2Level = 20;

const crewGifts = <(int, String, Tr, Tr)>[
  (crewFlagLevel, 'flag', Tr('Votre fanion', 'Your pennant'), Tr('Dessiné par le chef, il flotte sur le bateau de tous les membres', 'Designed by the leader, it flies on every member\'s boat')),
  (crewTrailLevel, 'trail', Tr('Traînée : le sillage d\'équipage', 'Trail: the Crew Wake'), Tr('À équiper dans les Skins', 'Equip it in Skins')),
  (crewChestLevel, 'chest', Tr('Le coffre d\'équipage', 'The crew chest'), Tr('Un par semaine, meilleur à chaque niveau', 'One per week, better with every level')),
  (crewBoatLevel, 'skin_equipage', Tr('Bateau : le navire d\'équipage', 'Boat: the Crew Ship'), Tr('Votre fanion flotte au mât', 'Your pennant flies on the mast')),
  (crewHookLevel, 'hook', Tr('Hameçon : le cristal d\'équipage', 'Hook: the Crew Crystal'), Tr('À équiper dans les Skins', 'Equip it in Skins')),
  (crewBoat2Level, 'skin_amiral', Tr('Bateau : le vaisseau amiral', 'Boat: the Flagship'), Tr('Le plus beau skin d\'équipage', 'The finest crew skin')),
];

/// Coffre d'équipage de la semaine : or et écailles en « meilleures plongées », puis perles et part de nacre noire.
({double dives, double scales, double pearls, double nacre}) crewChest(int level) {
  final n = (level - crewChestLevel).clamp(0, 100);
  return (dives: 3 + 0.5 * n, scales: 2 + 0.3 * n, pearls: 100 + 25.0 * n, nacre: 0.02 + 0.004 * n);
}

// --- Missions ---

enum MissionKind { prises, coffres, plongees, rares, boss, profondeur, variantes }

class CrewMission {
  const CrewMission(this.kind, this.goal);
  final MissionKind kind;
  final int goal;

  String get label => switch (kind) {
        MissionKind.prises => tr('Pêche $goal poissons', 'Catch $goal fish'),
        MissionKind.coffres => tr('Rapporte $goal coffres ou bouteilles', 'Bring back $goal chests or bottles'),
        MissionKind.plongees => tr('Fais $goal plongées', 'Do $goal dives'),
        MissionKind.rares => tr('Pêche $goal poissons rares ou mieux', 'Catch $goal rare or better fish'),
        MissionKind.boss => tr('Bats $goal boss', 'Beat $goal bosses'),
        MissionKind.profondeur => tr('Descends $goal fois près de ton record', 'Dive close to your record $goal times'),
        MissionKind.variantes => tr('Trouve $goal variantes', 'Find $goal variants'),
      };
}

/// Part du record du monde en cours à atteindre pour une mission de profondeur : la même difficulté pour tous.
const missionDepthShare = 0.8;

// Des efforts proches d'une mission à l'autre ; les gros comptes (poissons) sont dans les quêtes partagées.
const _daily = [
  CrewMission(MissionKind.prises, 50),
  CrewMission(MissionKind.profondeur, 5),
  CrewMission(MissionKind.coffres, 20),
  CrewMission(MissionKind.rares, 10),
  CrewMission(MissionKind.plongees, 10),
  CrewMission(MissionKind.boss, 3),
];

const _weekly = [
  CrewMission(MissionKind.boss, 15),
  CrewMission(MissionKind.variantes, 8),
  CrewMission(MissionKind.coffres, 100),
  CrewMission(MissionKind.profondeur, 20),
  CrewMission(MissionKind.rares, 40),
  CrewMission(MissionKind.plongees, 40),
];

/// Ce que le jeu compte pour les quêtes partagées (buts et gains : server/src/crews.js).
const sharedKinds = [MissionKind.prises, MissionKind.boss, MissionKind.coffres];

// --- La pêche au gros ---

/// La quête partagée qui est un poisson géant (force et points : server/src/crews.js, « gros »).
const giantKind = 'gros';

/// Le géant de la semaine : des boss de la mer, à tour de rôle.
const _giants = ['boss_baleine', 'boss_kraken', 'boss_leviathan', 'boss_orque', 'boss_calmar', 'boss_espadon', 'boss_requin'];
String giantOf(int week) => _giants[week % _giants.length];

/// La force qu'une plongée arrache au géant : jusqu'à 100 en approchant son propre record (débutant ou vétéran,
/// chacun pèse pareil), et 50 de plus par boss rapporté. Rien sans poisson.
int giantHit({required int fish, required int bosses, required double depth, required double record}) =>
    fish == 0 ? 0 : (100 * (depth / (record < 30 ? 30 : record)).clamp(0.0, 1.0)).round() + 50 * bosses;

/// Butin d'un géant sorti de l'eau, comme [crewChest] : une fois par semaine, pour ceux qui ont tiré.
const giantLoot = (dives: 12.0, scales: 10.0, pearls: 300.0, nacre: 0.06);

/// Une quête partagée de la semaine, telle que le serveur la donne, avec la part de chacun.
typedef SharedQuest = ({String kind, int n, int goal, int points, bool done, List<(String, int)> by});

String sharedLabel(String kind, int goal) => switch (kind) {
      giantKind => tr('La pêche au gros', 'The big catch'),
      'prises' => tr('Pêchez $goal poissons', 'Catch $goal fish'),
      'boss' => tr('Battez $goal boss', 'Beat $goal bosses'),
      'coffres' => tr('Rapportez $goal coffres ou bouteilles', 'Bring back $goal chests or bottles'),
      'coop' => tr('Réussissez $goal niveaux de coop (un par joueur)', 'Clear $goal co-op levels (one per player)'),
      _ => tr('Quête d\'équipage', 'Crew quest'),
    };

/// Jour et semaine des missions, les mêmes pour tous : minuit, heure universelle, la semaine commence le lundi.
int missionDay([DateTime? now]) => (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 86400000;
int missionWeek(int day) => (day + 3) ~/ 7;

CrewMission dailyMission(int day) => _daily[day % _daily.length];

/// Trois missions différentes, qui tournent d'une semaine à l'autre.
List<CrewMission> weeklyMissions(int week) => [for (var i = 0; i < 3; i++) _weekly[(week * 3 + i) % _weekly.length]];

/// Ce qu'un équipier connecté est en train de faire.
enum MateDoing { home, menu, dive, boss, coop, watch }

// --- Petits signes ---

/// Numéro du signe qui invite en coop (même valeur dans server/src/crews.js).
const coopInviteSign = 4;

/// Le petit coffre de la carte « Trésor partagé » (même valeur dans server/src/crews.js).
const crewGiftSign = 5;

const crewSigns = [
  Tr('Bravo !', 'Well done!'),
  Tr('On y va ?', 'Shall we?'),
  Tr('Salut !', 'Hi!'),
  Tr('Bien joué !', 'Nice one!'),
  // L'invitation en coop s'ouvre au lieu de s'afficher. Les signes qu'on choisit sont avant elle.
  Tr('Viens jouer avec moi !', 'Come play with me!'),
  Tr('Je t\'offre un petit coffre !', 'I\'m sending you a small chest!'),
];
