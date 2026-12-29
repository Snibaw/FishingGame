-- Assignation hebdomadaire d'un joueur à son équipage de la semaine (reset lundi).
CREATE TABLE IF NOT EXISTS crew_week_locks (
  player_id INTEGER NOT NULL,
  week INTEGER NOT NULL,
  crew_id INTEGER NOT NULL,
  PRIMARY KEY (player_id, week)
);

-- Votes de mutinerie lorsque le chef est inactif depuis plus de 7 jours.
CREATE TABLE IF NOT EXISTS crew_mutiny_votes (
  crew_id INTEGER NOT NULL,
  player_id INTEGER NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (crew_id, player_id)
);
