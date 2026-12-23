-- Notifications Android : un téléphone par ligne, avec ce qu'il veut recevoir. session : déconnecté, il ne reçoit plus rien.
CREATE TABLE push_devices (
  token TEXT PRIMARY KEY,
  player_id TEXT NOT NULL,
  session TEXT NOT NULL,
  team INTEGER NOT NULL DEFAULT 1,
  dm INTEGER NOT NULL DEFAULT 1,
  invite INTEGER NOT NULL DEFAULT 1,
  lang TEXT NOT NULL DEFAULT 'fr',
  at INTEGER NOT NULL
);
CREATE INDEX push_devices_player ON push_devices (player_id);
