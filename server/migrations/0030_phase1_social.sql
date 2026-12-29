-- Retire Snibaw de tous les « premiers du jeu » sauf les exploits 100 % (bestiary, collection, success).
DELETE FROM firsts
WHERE player_id IN (SELECT id FROM players WHERE name_key = 'snibaw')
  AND key NOT IN ('bestiary', 'collection', 'success');

-- Ajoute la table des candidatures d'équipage (mode « sur candidature », open = 2) et le classement de la plongée de la semaine.
CREATE TABLE IF NOT EXISTS crew_requests (
  crew_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (crew_id, player_id)
);

CREATE TABLE IF NOT EXISTS weekly_scores (
  week INTEGER NOT NULL,
  player_id TEXT NOT NULL,
  score INTEGER NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (week, player_id)
);
CREATE INDEX IF NOT EXISTS idx_weekly_scores_rank ON weekly_scores(week, score DESC, at ASC);
