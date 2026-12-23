/// La plongée à plusieurs : des équipiers rejoignent la vraie plongée d'un ami et dirigent avec lui.
/// (Le nombre d'invités acceptés est aussi vérifié par server/live/worker.js.)
const maxHelpers = 3;

/// Ce que vaut, sur la barre du boss, la réussite d'un invité : selon qu'ils sont 1, 2 ou 3 invités.
/// À plusieurs on va plus vite, sans que le boss devienne une formalité.
const helperGain = [0.6, 0.45, 0.35];

/// Ce que gagne un invité, en parts de sa meilleure plongée : [helpShare] quand l'ami descend aussi profond que
/// son record à lui, jamais moins de [helpLeast] ni plus de [helpMost].
const helpShare = 0.6, helpLeast = 0.15, helpMost = 3.0;

/// Plancher d'XP d'un invité, en part de son niveau en cours.
const helpXpFloor = 0.03;
