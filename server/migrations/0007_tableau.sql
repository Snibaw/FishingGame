-- Tableau de bord (dash/) : présence par tranche de 10 minutes, demandes envoyées depuis le jeu, accès administrateur.
CREATE TABLE activity (
  slot INTEGER NOT NULL,
  player_id TEXT NOT NULL,
  device TEXT NOT NULL,
  PRIMARY KEY (slot, player_id)
);
CREATE INDEX activity_player ON activity (player_id, slot);

CREATE TABLE requests (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player_id TEXT,
  message TEXT NOT NULL,
  version TEXT NOT NULL,
  device TEXT NOT NULL,
  at INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'new'
);

-- Un joueur retiré des classements (triche) n'y apparaît plus, sa partie reste.
ALTER TABLE players ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0;

-- Qui peut ouvrir le tableau de bord : le compte Google relié au pseudo de Snibaw le jour de cette mise à jour.
CREATE TABLE admins (google_hash TEXT PRIMARY KEY);
INSERT INTO admins SELECT google_hash FROM players WHERE name_key = 'snibaw' AND tester = 1 AND google_hash IS NOT NULL;
CREATE TABLE admin_sessions (token_hash TEXT PRIMARY KEY, expires INTEGER NOT NULL);
