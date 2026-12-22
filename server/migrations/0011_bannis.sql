-- Joueur banni depuis le tableau de bord : plus de messages, de classements ni de jeu en ligne. Sa partie reste.
ALTER TABLE players ADD COLUMN banned INTEGER NOT NULL DEFAULT 0;
