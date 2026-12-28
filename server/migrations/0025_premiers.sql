-- Les « premiers du jeu » : le premier joueur à réussir un exploit, noté une fois. Les premiers d'équipage
-- (l'Abordage) ont une ligne par membre qui a joué.
CREATE TABLE firsts (
  key TEXT NOT NULL,
  player_id TEXT NOT NULL,
  crew_id TEXT,
  crew_name TEXT,
  at INTEGER NOT NULL,
  PRIMARY KEY (key, player_id)
);

-- Le compte du développeur ne prend aucun « premier ». Reconnu par son compte : changer de pseudo n'y change rien.
ALTER TABLE players ADD COLUMN no_firsts INTEGER NOT NULL DEFAULT 0;
UPDATE players SET no_firsts = 1 WHERE name_key = 'snibaw' OR google_hash IN (SELECT google_hash FROM admins);

-- Les points de la semaine, pour départager les équipages qui gagnent la même.
ALTER TABLE wars ADD COLUMN score INTEGER;
