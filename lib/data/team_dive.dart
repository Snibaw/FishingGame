/// La plongée à plusieurs : des équipiers rejoignent la vraie plongée d'un ami et dirigent avec lui.
/// (Le nombre d'invités acceptés est aussi vérifié par server/live/worker.js.)
const maxHelpers = 3;

/// Joueurs au plus dans une même plongée (MJ + 3 coéquipiers).
const diveMaxPlayers = maxHelpers + 1;

/// Ce que gagne un invité, en parts de sa meilleure plongée : [helpShare] quand l'ami descend aussi profond que
/// son record à lui, jamais moins de [helpLeast] ni plus de [helpMost].
const helpShare = 0.6, helpLeast = 0.15, helpMost = 3.0;

/// Plancher d'XP d'un invité, en part de son niveau en cours.
const helpXpFloor = 0.03;
