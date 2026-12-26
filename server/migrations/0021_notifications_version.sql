-- Version des notifications que le jeu sait lire. Avant 2, il attend le nom de l'expéditeur sous « from », un nom que
-- Firebase refuse : ces téléphones ne reçoivent rien par Firebase tant que le jeu n'est pas mis à jour.
ALTER TABLE push_devices ADD COLUMN v INTEGER NOT NULL DEFAULT 1;
