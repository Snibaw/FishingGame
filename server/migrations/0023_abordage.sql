-- L'Abordage : le duel d'une semaine entre deux équipages. Une ligne par équipage et par semaine (rival_id vide :
-- l'équipage fantôme), « won » rempli une fois la semaine finie ; et la journée de chaque joueur.
CREATE TABLE wars (
  week INTEGER NOT NULL,
  crew_id TEXT NOT NULL,
  rival_id TEXT,
  won INTEGER,
  PRIMARY KEY (week, crew_id)
);
CREATE INDEX wars_crew ON wars (crew_id, won);

CREATE TABLE war_scores (
  crew_id TEXT NOT NULL,
  week INTEGER NOT NULL,
  day INTEGER NOT NULL,
  player_id TEXT NOT NULL,
  score INTEGER NOT NULL,
  bosses INTEGER NOT NULL,
  PRIMARY KEY (crew_id, week, day, player_id)
);
