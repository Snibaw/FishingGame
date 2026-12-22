-- Coup de pouce en visite : un par jour et par visiteur. claimed : le jeu de celui qui le reçoit l'a pris.
CREATE TABLE boosts (
  from_id TEXT NOT NULL,
  day INTEGER NOT NULL,
  to_id TEXT NOT NULL,
  from_name TEXT NOT NULL,
  what TEXT NOT NULL,
  claimed INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (from_id, day)
);
CREATE INDEX boosts_to ON boosts (to_id, claimed);
