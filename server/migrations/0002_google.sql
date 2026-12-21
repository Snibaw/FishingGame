-- Connexion Google facultative : seulement l'empreinte de l'identifiant anonyme donné par Google.
ALTER TABLE players ADD COLUMN google_hash TEXT;
CREATE UNIQUE INDEX players_google ON players (google_hash);
