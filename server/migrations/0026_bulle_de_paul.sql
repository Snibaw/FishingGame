-- Paul avait eu une bulle abyssale avant qu'elles soient comptées (Romain, 28/12) : elle entre au classement, et il est
-- le premier du jeu à l'avoir eue. Son compte, et lui seul. Le jeu la reprend ensuite du serveur (readSave).
INSERT OR REPLACE INTO scores (board, player_id, value, at)
  SELECT 'rank_bubble', id, 1, unixepoch() * 1000 FROM players WHERE id = 'a4b440ef-9a9f-4c9f-ab34-8cb79de7dff6';
INSERT OR IGNORE INTO firsts (key, player_id, at)
  SELECT 'bubble', id, unixepoch() * 1000 FROM players WHERE id = 'a4b440ef-9a9f-4c9f-ab34-8cb79de7dff6';
