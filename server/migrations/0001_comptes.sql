-- Joueurs : un pseudo et l'empreinte du code secret. Ni e-mail, ni mot de passe.
CREATE TABLE players (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL UNIQUE,
  code_hash TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
);
CREATE INDEX players_created ON players (created_at);

-- Un jeton par appareil connecté.
CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  player_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  device TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE INDEX sessions_player ON sessions (player_id);

-- La partie. rev augmente à chaque envoi : un appareil en retard ne peut rien écraser.
-- push : numéro tiré par l'appareil pour cet envoi. Si la réponse se perd, il reconnaît sa propre partie.
-- data est gardé en texte, tel quel : le relire en JSON ici abîmerait les très grands nombres.
CREATE TABLE saves (
  player_id TEXT PRIMARY KEY REFERENCES players (id) ON DELETE CASCADE,
  rev INTEGER NOT NULL,
  fmt INTEGER NOT NULL,
  at INTEGER NOT NULL,
  device TEXT NOT NULL,
  level INTEGER NOT NULL,
  gold REAL NOT NULL,
  ascensions INTEGER NOT NULL,
  push TEXT NOT NULL,
  data TEXT NOT NULL
);

-- Anciennes parties : une par jour et à chaque changement d'appareil, les 10 dernières.
CREATE TABLE old_saves (
  player_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  rev INTEGER NOT NULL,
  fmt INTEGER NOT NULL,
  at INTEGER NOT NULL,
  device TEXT NOT NULL,
  level INTEGER NOT NULL,
  gold REAL NOT NULL,
  ascensions INTEGER NOT NULL,
  push TEXT NOT NULL,
  data TEXT NOT NULL,
  PRIMARY KEY (player_id, rev)
);

CREATE TABLE scores (
  board TEXT NOT NULL,
  player_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  value REAL NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (board, player_id)
);
CREATE INDEX scores_rank ON scores (board, value DESC, at);
CREATE INDEX scores_player ON scores (player_id);
