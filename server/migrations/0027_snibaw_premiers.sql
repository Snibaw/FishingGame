-- Remet Snibaw (et les comptes admin) dans la course aux « premiers du jeu ».
UPDATE players SET no_firsts = 0 WHERE name_key = 'snibaw' OR google_hash IN (SELECT google_hash FROM admins);
