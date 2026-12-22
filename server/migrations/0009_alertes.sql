-- Suspicions de triche déjà jugées normales sur le tableau de bord. Elles reviennent seulement si value augmente.
CREATE TABLE flags_seen (
  player_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  value INTEGER NOT NULL,
  PRIMARY KEY (player_id, kind)
);
