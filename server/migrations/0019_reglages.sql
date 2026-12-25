-- Réglages qui se changent en ligne sans reconstruire le jeu. « demenagement » = « 1 » : les navigateurs venus sur
-- l'ancienne adresse (snibawfishing.pages.dev) sont menés, avec leur partie, à fishing.snibaw.com (web/index.html).
CREATE TABLE IF NOT EXISTS reglages (
  cle TEXT PRIMARY KEY,
  valeur TEXT NOT NULL
);
