-- Comptes qui peuvent essayer tous les boss depuis les réglages, sans récompense. Posé une fois ici, jamais par le jeu.
ALTER TABLE players ADD COLUMN tester INTEGER NOT NULL DEFAULT 0;
UPDATE players SET tester = 1 WHERE name_key = 'snibaw';
