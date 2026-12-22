-- Inviter par un lien : un lien par équipage à la fois. Il vaut 7 jours, tant que celui qui l'a créé est à bord.
CREATE TABLE crew_links (
  crew_id TEXT PRIMARY KEY REFERENCES crews (id) ON DELETE CASCADE,
  code TEXT NOT NULL UNIQUE,
  by_id TEXT NOT NULL,
  at INTEGER NOT NULL
);
