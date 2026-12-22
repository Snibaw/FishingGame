-- Cadeaux et messages envoyés depuis le tableau de bord. claimed_at : donné à un seul appareil, une seule fois.
CREATE TABLE gifts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  player_id TEXT NOT NULL,
  gold INTEGER NOT NULL,
  scales INTEGER NOT NULL,
  pearls INTEGER NOT NULL,
  nacre INTEGER NOT NULL,
  message TEXT NOT NULL,
  at INTEGER NOT NULL,
  claimed_at INTEGER
);
CREATE INDEX gifts_player ON gifts (player_id, claimed_at);
