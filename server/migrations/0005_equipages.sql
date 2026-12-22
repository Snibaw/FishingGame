-- Équipages : jusqu'à 20 joueurs qui font monter ensemble leur niveau. flag : le fanion dessiné par le chef.
CREATE TABLE crews (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  name_key TEXT NOT NULL UNIQUE,
  points INTEGER NOT NULL DEFAULT 0,
  flag TEXT,
  created_at INTEGER NOT NULL
);

-- Un seul équipage à la fois : le joueur est la clé.
CREATE TABLE crew_members (
  player_id TEXT PRIMARY KEY REFERENCES players (id) ON DELETE CASCADE,
  crew_id TEXT NOT NULL REFERENCES crews (id) ON DELETE CASCADE,
  chief INTEGER NOT NULL DEFAULT 0,
  points INTEGER NOT NULL DEFAULT 0,
  joined_at INTEGER NOT NULL
);
CREATE INDEX crew_members_crew ON crew_members (crew_id);

CREATE TABLE crew_invites (
  player_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  crew_id TEXT NOT NULL REFERENCES crews (id) ON DELETE CASCADE,
  by_name TEXT NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (player_id, crew_id)
);
CREATE INDEX crew_invites_crew ON crew_invites (crew_id);

-- Missions déjà comptées : jamais deux fois la même, même en changeant d'équipage. period : « d20444 » ou « w2921 ».
CREATE TABLE crew_missions (
  player_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  period TEXT NOT NULL,
  slot INTEGER NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (player_id, period, slot)
);

-- Dernier signe de vie, et ce que le joueur est en train de faire. Pas de ligne quand il se rend invisible.
CREATE TABLE presence (
  player_id TEXT PRIMARY KEY REFERENCES players (id) ON DELETE CASCADE,
  at INTEGER NOT NULL,
  state TEXT NOT NULL
);

-- Petits signes entre équipiers, effacés dès qu'ils sont lus.
CREATE TABLE crew_signs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  to_id TEXT NOT NULL REFERENCES players (id) ON DELETE CASCADE,
  from_name TEXT NOT NULL,
  kind INTEGER NOT NULL,
  at INTEGER NOT NULL
);
CREATE INDEX crew_signs_to ON crew_signs (to_id);

-- Profil public : ce que le joueur envoie avec sa partie. look : son personnage et son niveau, montrés aux équipiers.
CREATE TABLE profiles (
  player_id TEXT PRIMARY KEY REFERENCES players (id) ON DELETE CASCADE,
  at INTEGER NOT NULL,
  look TEXT NOT NULL,
  data TEXT NOT NULL
);
