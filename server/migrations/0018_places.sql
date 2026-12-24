-- Places des personnages sur les bateaux, choisies par l'administrateur dans le jeu (« Déplacer les personnages »).
CREATE TABLE places (
  boat TEXT PRIMARY KEY,
  seats TEXT NOT NULL,
  at INTEGER NOT NULL
);
