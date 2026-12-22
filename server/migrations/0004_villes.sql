-- Ce que les autres joueurs voient en visitant un port : lieux et niveaux, bateau, poisson préféré, titre, trophées.
-- Pas de ligne quand le joueur a fermé son port aux visites.
CREATE TABLE towns (
  player_id TEXT PRIMARY KEY REFERENCES players (id) ON DELETE CASCADE,
  at INTEGER NOT NULL,
  data TEXT NOT NULL
);
