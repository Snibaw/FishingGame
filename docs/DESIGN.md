# Fishing Evolved : document de conception

Fishing Evolved est un jeu de pêche mobile hors-ligne : un gameplay très simple au départ,
transformé par des cartes à collectionner, avec une canne à améliorer, une flotte qui pêche seule
et des ascensions qui accélèrent tout.

> Copie du document Claude du 15/12/2026. Les écarts décidés pendant le développement sont
> listés à la fin, dans « Écarts et propositions ».

## Cadre technique et livraison

- **Plateforme :** Android, jouable entièrement hors-ligne.
- **Technologie :** Flutter + Flame (Flame pour la scène de pêche, widgets Flutter pour menus, cartes, boutique, bestiaire, flotte).
- **Dépôt :** [Snibaw/FishingGame](https://github.com/Snibaw/FishingGame).
- **Build :** une GitHub Action compile un APK release à chaque push sur `main` et publie une release GitHub avec l'APK.
- **Installation :** Romain installe et met à jour l'APK via Obtainium depuis les releases du dépôt.
- **Signature :** une clé de signature fixe (voir les écarts : dans les secrets GitHub, pas dans le dépôt).
- **Sauvegarde :** locale sur le téléphone, avec calcul des gains de la flotte pendant l'absence.
- **Graphismes :** entièrement dessinés en code (formes, dégradés, lumière), aucun asset externe.
- **Rôle de Romain :** aucun travail de code ni de graphisme ; il teste les releases et donne ses retours.

## Boucle de jeu de base

1. Le joueur lance la ligne depuis son bateau.
2. L'hameçon descend tout seul ; le joueur le déplace à gauche et à droite en glissant le doigt.
3. La plongée est limitée par un **temps** (pas une longueur) : plus on descend vite et proprement, plus on va profond.
4. Plus on descend, plus les poissons sont rares et précieux, et plus il fait sombre (la lumière de l'hameçon éclaire autour de lui).
5. Toucher la **bouche** d'un poisson l'accroche. Il faut donc éviter les poissons communs pour aller plus bas.
6. Une fois accroché : mini-jeu de ferrage, barre horizontale façon Stardew Valley. Plus le poisson est rare, plus c'est dur.
7. Ferrage réussi : on remonte avec le poisson. Raté : il s'échappe et la plongée se termine sans prise.
8. À la surface : révélation de la prise (taille, variante), vente, XP, écailles et récompenses des coffres.

Par défaut une plongée rapporte un seul poisson. Les poissons rares sont plus rapides, changent de
direction et fuient un hameçon trop rapide.

## Poissons, variantes et coffres

- **Espèces :** réparties par zones de profondeur, chacune avec rareté, valeur, vitesse, comportement.
- **Variantes :** argenté, doré, arc-en-ciel, fantôme, couleur alternative très rare (façon shiny), multiplicateur de valeur par palier.
- **Mutations cumulables :** géant, minuscule, lumineux, à deux têtes, etc.
- **Annonce :** une rareté est annoncée par un éclat de lumière et un son avant d'être visible.
- **Bestiaire :** chaque espèce et chaque variante y sont enregistrées séparément.
- **Poisson du jour :** une espèce tirée chaque jour rapporte un bonus si elle est attrapée avant minuit.
- **Coffres et bouteilles à la mer :** ramassés en passant l'hameçon dessus, obtenus seulement si le poisson est ferré.
- **Appâts spéciaux :** seul consommable, acheté en écailles ; forte hausse des chances de rareté pendant une plongée.

## Ressources et progression

| Ressource | Comment on l'obtient | À quoi elle sert | Après une ascension |
| --- | --- | --- | --- |
| Or | Vente des poissons, flotte | Canne, bateau, flotte | Remis à zéro |
| XP / niveau | Chaque poisson pêché | Une carte à choisir à certains niveaux | Remis à zéro |
| Écailles | Pêche à la main, coffres (flotte : dérisoire) | Coffres de cartes, appâts, pièces de canne avancées | Conservées |
| Perles | Ascension, selon le niveau atteint | Améliorer les cartes | Conservées |

**Améliorations de la canne (or) :** temps sous l'eau, vitesse de descente, vitesse de remontée,
réactivité au doigt, lumière, ferrage, solidité de la ligne, zone qui accroche la bouche, chance de
rareté, sonar, prix de vente. Les niveaux avancés demandent aussi des écailles ou des matériaux.

**Bateau :** une petite barque au départ, améliorée en bateau de plus en plus grand.

## Cartes

Source principale de nouveauté et de hasard ; une carte obtenue est conservée pour toujours.

- **Première carte, vers 5 minutes :** choix entre 3 légendaires « Départ » : Double crochet (2 poissons
  par plongée), Deuxième bateau (un emplacement de flotte de plus), Œil du shiny (chance de variantes).
- **Paliers de niveau :** 1 carte parmi 3, environ 3 à 4 la première heure, puis plus lentement.
- **Coffres de cartes** en écailles, de plusieurs raretés.
- **Raretés :** commune, peu commune, rare, épique, légendaire, mythique.
- **Familles :** Gameplay (non améliorables), Bonus (améliorables en perles), Méta (agissent sur les cartes).
- **Emplacements :** on équipe ses cartes avant chaque plongée (ex. 1 ferrage, 1 accroche, plusieurs bonus).

| Carte | Famille | Rareté | Effet |
| --- | --- | --- | --- |
| Coup de plomb | Gameplay | Peu commune | Double tap : l'hameçon plonge d'un coup |
| Frein | Gameplay | Peu commune | Doigt appuyé : l'hameçon s'arrête un instant |
| Relâche | Gameplay | Rare | Décrocher un poisson et continuer, 1 fois par plongée |
| Hameçon total | Gameplay | Épique | Accrocher en touchant n'importe quelle partie du poisson |
| Chalut | Gameplay | Légendaire | Ferrer des poissons jusqu'à remplir tous les crochets |
| Ferrage en rythme | Gameplay | Rare | Ferrage remplacé par un mini-jeu de rythme |
| Bras de fer | Gameplay | Rare | Ferrage remplacé par une jauge de tension |
| Sonar | Gameplay | Épique | Indique la position des raretés proches |
| Crochet supplémentaire | Bonus | Épique | +1 crochet par niveau |
| Chance shiny | Bonus | Commune | +2,5 % de chance de variante, doublée à chaque amélioration |
| Poumons d'acier | Bonus | Commune | + temps sous l'eau |
| Sens du marché | Bonus | Commune | + prix de vente |
| Sagesse | Bonus | Rare | + XP gagnée |
| Armateur | Bonus | Rare | + production de la flotte |
| Collectionneur | Bonus | Épique | + écailles par poisson |
| Coffre chanceux | Bonus | Rare | + chance de coffre pendant les plongées |
| Relance | Méta | Rare | Relancer un tirage de cartes une fois |
| Quatrième choix | Méta | Épique | Choisir parmi 4 cartes au lieu de 3 |
| Main dorée | Méta | Légendaire | La rareté minimale des cartes proposées monte d'un cran |
| Étoile montante | Méta | Mythique | Multiplicateur d'XP permanent à chaque ascension |

## Flotte (idle)

Rapporte de l'or en continu, jeu fermé compris, mais la pêche à la main reste plus importante.
Débloquée vers 10 minutes. Barque qui ne pêche pas seule au départ, puis de plus en plus, puis 2, 3
bateaux. Visible autour du bateau du joueur. **Règle clé :** la flotte ne pêche que les espèces du
bestiaire. Gains hors-ligne plafonnés. Plus tard : expéditions.

## Ascension

Remise à zéro volontaire (modèle Tap Titans 2, les cartes jouant le rôle des grimoires).
Repart à zéro : or, niveau, XP, canne, bateau, flotte. Conservé : cartes, écailles, perles, bestiaire.
Gagné : des perles selon le niveau atteint et des multiplicateurs permanents d'XP et d'or (×1,5 à ×2).
La première ascension doit valoir le coup vers 1 heure de jeu.

## Ordre de développement

1. Plongée : descente au doigt, temps limité, poissons, accroche par la bouche. **Fait (build 1).**
2. Ferrage façon Stardew Valley, remontée, vente. **Fait (build 1).**
3. Améliorations de la canne, sauvegarde. **Fait (build 1)** ; bateau à venir.
4. Variantes, mutations, coffres sous l'eau, bestiaire (fait), poisson du jour.
5. XP (fait), niveaux (fait), cartes, emplacements, coffres de cartes en écailles.
6. Flotte et gains hors-ligne.
7. Ascension, perles, amélioration des cartes.

## Points ouverts

- [ ] Doublons de cartes : des fragments qui améliorent cette carte ?
- [ ] Nombre et types d'emplacements de cartes.
- [ ] Plafond des gains hors-ligne de la flotte.
- [ ] Valeurs d'équilibrage, à régler en jouant.

## Écarts et propositions

| Sujet | Document | Ce qui est fait | Pourquoi |
| --- | --- | --- | --- |
| Clé de signature | Versionnée dans le dépôt | Secrets GitHub + copie locale hors dépôt | Le dépôt est public : n'importe qui pourrait signer un faux APK |
| Toucher le corps | Ne fait rien | L'hameçon rebondit et ralentit 0,45 s | Donne un sens à « descendre proprement » ; facile à retirer si ça déplaît |
| Améliorations | 11 listées | 7 pour commencer (air, plomb, moulinet, lanterne, ferrage, hameçon, criée) | Les autres dépendent de systèmes pas encore faits |
| Annonce des raretés | Éclat + son | Éclat seulement, visible dans le noir | Pas encore de sons |