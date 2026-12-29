-- Réinitialisation des classements Combo (esquives) et Défilé des boss :
-- les nouveaux clients utilisent rank_combo_v2 et rank_gauntlet_v2, donc
-- les anciens clients ne peuvent plus repolluer les classements réinitialisés.
DELETE FROM scores WHERE board IN ('rank_combo', 'rank_gauntlet');
