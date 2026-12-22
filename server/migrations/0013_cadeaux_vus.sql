-- L'appareil qui a pris un cadeau, tant qu'il ne l'a pas affiché. claimed_at n'est alors rempli qu'une fois le
-- message vu à l'écran : le tableau de bord dit « reçu » à ce moment-là seulement.
ALTER TABLE gifts ADD COLUMN taken_by TEXT;
