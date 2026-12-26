-- Équipages ouverts : le chef choisit si on entre sans invitation. Ceux d'avant restent sur invitation.
ALTER TABLE crews ADD COLUMN open INTEGER NOT NULL DEFAULT 0;

-- Les membres retirés par le chef : un équipage ouvert ne les reprend pas, sauf nouvelle invitation.
CREATE TABLE crew_kicked (
  crew_id TEXT NOT NULL,
  player_id TEXT NOT NULL,
  PRIMARY KEY (crew_id, player_id)
);
