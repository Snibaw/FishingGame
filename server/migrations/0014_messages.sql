-- Chat d'équipage : les messages, qui a bloqué qui, et qui a déjà signalé quoi.
CREATE TABLE crew_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  crew_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  text TEXT NOT NULL,
  at INTEGER NOT NULL
);
CREATE INDEX crew_messages_crew ON crew_messages (crew_id, id);

CREATE TABLE crew_blocks (
  player_id TEXT NOT NULL,
  blocked_id TEXT NOT NULL,
  PRIMARY KEY (player_id, blocked_id)
);

CREATE TABLE crew_reports (
  message_id INTEGER NOT NULL,
  reporter_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  PRIMARY KEY (message_id, reporter_id)
);
