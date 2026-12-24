-- Notification d'un message ou d'un cadeau du tableau de bord : envoyée une seule fois (server/src/push.js).
ALTER TABLE gifts ADD COLUMN notified_at INTEGER;
-- Ceux d'avant ne sont pas annoncés.
UPDATE gifts SET notified_at = at;
