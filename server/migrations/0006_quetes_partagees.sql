-- Niveaux de coop réussis par jour : la première réussite d'un niveau vaut le double pour l'équipage.
CREATE TABLE coop_wins (player_id TEXT NOT NULL, day INTEGER NOT NULL, level INTEGER NOT NULL, PRIMARY KEY (player_id, day, level));

-- Quêtes partagées de la semaine : ce que chacun a apporté, et ce qui est déjà payé.
CREATE TABLE crew_shared (crew_id TEXT NOT NULL, week INTEGER NOT NULL, kind TEXT NOT NULL, player_id TEXT NOT NULL, n INTEGER NOT NULL, PRIMARY KEY (crew_id, week, kind, player_id));
CREATE TABLE crew_shared_done (crew_id TEXT NOT NULL, week INTEGER NOT NULL, kind TEXT NOT NULL, PRIMARY KEY (crew_id, week, kind));
