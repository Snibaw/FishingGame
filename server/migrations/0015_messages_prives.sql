-- Chat d'équipage : un message peut viser un seul équipier (to_id NULL : tout l'équipage).
ALTER TABLE crew_messages ADD COLUMN to_id TEXT;
CREATE INDEX crew_messages_to ON crew_messages (to_id, id);
