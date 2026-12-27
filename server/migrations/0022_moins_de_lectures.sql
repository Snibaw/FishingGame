-- Moins de lignes lues (le plan gratuit de Cloudflare en compte 5 millions par jour).
-- Non lus du chat : tout est dans l'index, sans lire les messages.
CREATE INDEX crew_messages_unread ON crew_messages (crew_id, to_id, id, player_id);
-- Les cadeaux à annoncer, cherchés chaque minute : seulement ceux qui attendent.
CREATE INDEX gifts_notify ON gifts (id) WHERE notified_at IS NULL;
CREATE INDEX players_banned ON players (id) WHERE banned = 1;
CREATE INDEX requests_at ON requests (at);
