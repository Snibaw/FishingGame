-- Appel à l'aide contre un boss : un appel par joueur, valable une heure. « allies » : { pseudo: dernière fois vu sur
-- l'écran d'attente } ; « launched » : ceux que le combat a emmenés (NULL tant qu'il n'est pas lancé).
CREATE TABLE crew_help (
  player_id TEXT PRIMARY KEY,
  crew_id TEXT NOT NULL,
  message_id INTEGER NOT NULL,
  boss TEXT NOT NULL,
  world INTEGER NOT NULL,
  apex INTEGER NOT NULL,
  at INTEGER NOT NULL,
  allies TEXT NOT NULL DEFAULT '{}',
  launched TEXT
);
CREATE INDEX crew_help_crew ON crew_help (crew_id, at);
