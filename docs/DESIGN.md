# Fishing Evolved : document de conception

Fishing Evolved est un jeu de pêche mobile hors-ligne : un gameplay très simple au départ,
transformé par des cartes à collectionner, avec une canne à améliorer, une flotte qui pêche seule
et des ascensions qui accélèrent tout.

> Vision de départ, copiée du document Claude du 15/12/2026. Ce qui a changé depuis est à la fin, dans
> « État du jeu » et « Règles à tenir » : en cas de désaccord, ce sont ces deux parties qui ont raison.

## Cadre technique et livraison

- **Plateforme :** Android, jouable entièrement hors-ligne.
- **Technologie :** Flutter + Flame (Flame pour la scène de pêche, widgets Flutter pour menus, cartes, boutique, bestiaire, flotte).
- **Dépôt :** [Snibaw/FishingGame](https://github.com/Snibaw/FishingGame).
- **Build :** une GitHub Action compile un APK release à chaque push sur `main` et publie une release GitHub avec l'APK.
- **Installation :** Romain installe et met à jour l'APK via Obtainium depuis les releases du dépôt.
- **Signature :** une clé de signature fixe, dans les secrets GitHub et jamais dans le dépôt.
- **Sauvegarde :** locale sur le téléphone, avec calcul des gains de la flotte pendant l'absence.
- **Graphismes :** des images (`assets/`), avec un repli dessiné en code.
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
  Deux mythiques : Âme ancienne, et Filet titan (pouvoir, dès l'ascension 20 : un filet prend tous les poissons à l'écran,
  un seul filet par plongée,
  puis un seul ferrage ; raté, tout est perdu).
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

## État du jeu au 22/12/2026

Ce qui précède est la vision de départ. Là où elle diffère de cette partie, c'est cette partie qui a raison.

- **Mondes :** la mer, la mer préhistorique, les mers volcaniques, la mer astrale. Chacun a ses poissons, ses
  boss, sa canne et son or. Aucun autre monde n'est prévu. Après une ascension, les mondes 2, 3 et 4 se
  rouvrent aux niveaux 50, 100 et 250.
- **Cartes :** cinq niveaux au plus, montés avec des doublons et des perles. 10 emplacements, plus 2 par ascension, sans jamais dépasser le
  nombre de cartes qui peuvent servir en même temps (58, plus les cartes de coop possédées).
  Une carte de zone ou de famille sert dans les quatre mondes.
- **Maîtrise (`lib/data/daily.dart`) :** poisson, 5 étoiles à 3, 10, 25, 35 et 50 prises (+20 % d’or, +30 % de mutation,
  prise éclair, prise éclair parfaite, variantes ×2). Boss, 3 étoiles à 3, 10 et 30 prises (+20 % d’or, +30 % de mutation,
  +100 % d’XP).
- **Ferrage :** une espèce à 3 étoiles de maîtrise se ferre d’un seul geste (prise éclair). Sans sortir de la zone, prise parfaite :
  +25 % d’or sur toute la grappe. À 4 étoiles, la prise éclair est toujours parfaite. Après la plongée, le bilan complet (une fenêtre
  après l’autre). Le réglage « Bilan de plongée réduit » le remplace par un seul écran : prises qui défilent, niveau et gains
  fixes, « OK » (retour au bateau) puis « Replonger ».
- **Échangeur :** écailles vers or uniquement, ouvert quand toutes les améliorations achetables de la canne du monde en cours sont au maximum, au cours ×2,5. L'or échangé ne compte ni dans les records ni dans les quêtes.
- **Cadeau du jour (23/12) :** la série n'a plus de fin. Jours 1 à 7 inchangés ; ensuite des semaines de nouveaux cadeaux
  (carte rare, appâts, nacre noire, doublon, carte épique) qui grossissent de 10 % par semaine jusqu'à ×3, et de grands
  jours : 14, tous les 30 (carte légendaire), tous les 100 (mythique). Un grand jour ne se ramasse qu'une fois.
  Tables dans `StreakGift` (`lib/data/achievements.dart`).
- **Quêtes :** trois par jour plus un bonus ; elles remplacent aussi les contrats. Les récompenses suivent la
  meilleure plongée du cycle dans le monde en cours.
- **Voies (`Voie` de `lib/data/endgame.dart`) :** Marchand (or des poissons et nacre noire ×3 ; -30 % d'écailles et d'air,
  pas de départ différé), Explorateur (XP ×2, +25 % d'air, descente plus rapide ; -50 % d'or et d'écailles, -30 % de
  poissons), Chasseur (hameçons ×2, mini-jeux 10 % plus lents hors Apex, +50 % de variantes ; -50 % d'XP
  et d'or) ou aucune. Bonus et malus ne portent que sur la plongée. Choisie juste après l'ascension sur un écran plein et
  animé (`lib/ui/voie_screen.dart`) ; elle dure tout le cycle. Un cycle commencé sans voie en
  prend une plus tard (proposée au lancement, « Plus tard » possible). Les défis se cochent avant, sur l'écran d'ascension.
- **Bathyscaphe obligatoire :** pour passer de 19 à 20, 24 à 25, 29 à 30 et 34 à 35 ascensions, il faut le
  bathyscaphe au niveau 1, 2, 3 puis 4 (achetable dès 15, 20, 25, 30), pour éviter d'enchaîner les ascensions. Les ascensions déjà faites restent acquises. Tout ce qu'il coûte
  doit donc pouvoir s'obtenir sans ascension.
- **Défis d'ascension (dès la troisième) :** une à quatre contraintes au choix, cumulées pour tout un cycle (sans pouvoirs, 30 % d'air en moins
  sans départ différé, jeu 1,3 fois plus vite, 10 cartes). Le niveau atteint donne son rang à chaque défi : 100, 1 000, 5 000, 25 000, 100 000 (les bonus gagnés avec les anciens paliers restent acquis, sans dépasser le total du rang V).
  Un cycle peut valider plusieurs rangs, et chaque rang ajoute un bonus permanent.
- **Plongée de la semaine :** même mer et même canne pour tous, trois médailles.
- **Premier but (26/12) :** à la première plongée au niveau 2, une courte scène montre l'ombre du crabe géant au fond. Ensuite,
  et jusqu'à la première victoire, il attend à 50 m au lieu de 80 (mêmes gains) et l'accueil affiche « Trouve ce qui se cache
  à 50 m ».
- **Profondeur des boss :** on les rencontre à la profondeur affichée (ils sont lancés environ 36 m avant, sous l'écran).
- **Tuto de la carte des boss :** une fois le crabe géant battu, le doigt mène au bestiaire puis au globe, et le crabe et
  les deux boss suivants sont encadrés. Bestiaire pas encore débloqué : un seul tuto à son déblocage. Sinon après une
  plongée sans autre tuto. Une seule fois, jamais après une ascension.
- **Intro Snibaw (`lib/ui/intro.dart`, et `web/intro.js` sur le site, 26/12) :** à chaque lancement, le logo s'assemble avec son son (réglage des sons respecté), puis
  « snibaw.com », pendant que le jeu charge. S’il n’a pas fini, un rond tourne entre le nom et le lien sur ce même écran (plus d’écran
  Fishing Evolved au lancement). Un appui la passe, mais seulement une fois le jeu chargé (avant, il est ignoré). La musique ne commence qu’après. L’image attend son
  son un court instant. Sur le site, si le navigateur bloque le son (rafraîchissement), un premier appui le fait partir au bon endroit.
- **Animations qu'on passe :** les rares (grondement, prologue, boss jamais pris, nouveau monde, bâtiment, bathyscaphe,
  ascension) ignorent l'appui pendant au moins une seconde (`rareSkipAfter`) ; les quotidiennes se passent de suite.
- **Boss errant :** le requin squelette, dans les quatre mondes. Alerte plein écran « boss errant en approche » un peu avant sa profondeur. Très rare : il faut le bathyscaphe, et c'est 0,3 % des plongées qui passent 1000 m (plus avec Chasseur de boss et Chasseur de squelettes, 3 % au plus), entre 1030 et 1150 m, puis il vient mordre l'hameçon. Combat au trait en trois phases : os à trancher (pas les oursins), os à briser avant qu'ils le recomposent, crâne à fendre le long des fêlures. Butin ×50 (or, XP et écailles), plus 10 % du record d'or détenu dans ce monde et 1 % des perles détenues (au moins 500 perles, multipliées selon les ascensions). Un seul doigt tranche à la fois. Aucun essai possible. Le perdre ne fait pas perdre les prises déjà accrochées. La phase des os est en deux moitiés : la seconde va plus vite et mêle des oursins. Une fois battu, il a sa fiche au bestiaire et peut aller à l'aquarium. Au bestiaire, il est à part, sous la dernière région de chaque monde, hors du compte des espèces.
- **Branche Combat des constellations (30/12, Romain)** : elle remplace « Écailles & Trésors » (les écailles, les perles
  et le 2e appât sont passés dans la voie de l'or ; les étoiles dépensées sont rendues). Hors Apex seulement : plus de
  jauge sur une réussite, moins de perte sur erreur, fuite ralentie, une seconde chance, et sa clé de voûte ralentit le
  temps de 10 % pendant les boss.
- **Boss Extrême de La fosse infinie (30/12, Romain)** : « à poil », aucune carte ni amélioration qui facilite le combat
  (`DiveStats.bare`).
- **Succès « 100 % » (27/12, `completionAchievements`) :** rubrique à part, un succès par sujet (espèces non englouties,
  engloutis, variantes monde par monde puis toutes, port, bathyscaphe 4, compagnons, boss, Apex, maîtrise, mutations,
  étoiles des boss, défis au rang V, aquarium, monuments, constellations). « Monde N » ne compte pas les engloutis. Le
  boss errant est hors compte. La traînée confettis les demande tous ; qui l'avait avant la garde.
- **Récompenses en part du record (27/12, Romain) :** jamais moins que les montants fixes. Succès « 100 % » : 2 à 10 % du record
  d'écailles et de perles (`share`). Découverte d'une espèce : au moins un quart de la meilleure plongée du cycle en or et
  0,2 % du record d'écailles (25 au moins) ; coffre d'une région : au moins 2 %. La fiche du bestiaire montre les 5 mutations, eues ou non.
- **Apparences du bateau :** 30 succès, une ascension avec au moins un défi, une au niveau 4000 avec un défi, puis avec les quatre à la fois.
  Jamais vendues.
- **Profondeurs :** 4000 m. Boss normaux jusqu'à 2000 m, engloutis en dessous ; fosse à 1200 m, grands fonds à 2000 m
  (`trenchDepth`, `abyssDepth`). Un boss se classe par son rang (`bossRank`), jamais par sa profondeur.
- **Descentes accélérées (`lib/game/boosts.dart`) :** l'Élan et son plongeon partout ; courants et grottes en mer, géant à
  chevaucher en préhistoire, couloir de lave, trous noirs et portails dans l'espace. Chacune vaut 400 m (`DiveBoosts.reach`,
  Turbo compris ; Coup de plomb de 400 à 500 m ; 500 m au trou noir avec cinq tours), plus avec l'Hydrodynamisme. Seules la coque et
  la fosse les raccourcissent : un boss passé pendant une accélération arrive après elle (`holdsBoss`),
  et un portail ou un trou noir qui ne pourrait pas emmener ne se montre pas (`works`). Le bouclier n'arrête pas un portail.
  Courants, grottes et lave, qu'on ne peut pas vraiment contourner : **un seul par plongée, jamais avant 1000 m**, tiré
  dans l'une de trois tranches (1000-2000, 2000-3000, 3000-4000 m) sans qu'on sache laquelle (Romain, 26/12).
  Un débutant les découvre une par une (niveaux 2, 4, 7 et 9). Dès le niveau 6, la mer se sépare parfois en deux chemins :
  à gauche un passage plein de poissons, à droite un couloir étroit et rapide, sans aucun danger.
  Le géant nous prend quand on touche son dessin, avec une bonne marge (on peut passer à côté), puis il suffit de garder le doigt sur lui. Une paroi de lave touchée
  éteint le couloir (sauf bouclier), qui s'arrête juste sous l'écran ; le boss attend qu'il soit passé.
- **Mer vivante :** à l'arrière-plan, de grands paysages lointains et des animaux qui passent, tous les 200 à 500 m au hasard, jamais l'un des 2 derniers vus (`assets/sprites/decor`,
  `lib/game/zone_decor.dart`). Rien au second plan ni collé aux bords : Romain trouve ces morceaux petits, répétitifs et coupés, et pas de décor dessiné en code. En descendant, une fois sur deux un banc à traverser sans le toucher (chaque banc réussi attire un
  poisson rare), l'autre fois une rencontre à choix sans menu : trésor entouré d'oursins ou poisson rare escorté
  (`lib/game/encounters.dart`). Ni pendant une descente accélérée, ni près d'un boss, ni dans les premières plongées.
- **Aucun texte dans la mer (`lib/game/sea_tutos.dart`) :** ni nom, ni consigne au-dessus des choses, cela casse
  l'immersion (Romain). Ce qui ne se devine pas (banc, portails, trou noir, géant, lave, Élan, prédateur) a un tuto la
  première fois : écran noir, la chose éclairée, un doigt, une phrase, jamais deux coup sur coup. Ce qui se devine
  (courant, grotte, deux chemins, trésor) n'a rien.
- **Prologue (`lib/ui/prologue.dart`) :** une partie neuve commence par une cinématique d'environ 13 s vers le fond, puis un
  combat d'aperçu contre le Léviathan (un cercle à la fois, impossible à perdre) ; la ligne casse avant la prise. Rien
  n'est gagné ni compté. « Passer » est toujours là. Une partie déjà commencée ne le voit pas
  d’elle-même ; on le revoit depuis les réglages, sans rien changer à la partie.
- **Consigne avant un combat (`lib/game/boss_brief.dart`, 27/12) :** la première fois, écran noir
  avec une seule phrase (une dizaine de mots, le geste d'abord), puis au toucher la phrase monte sous la jauge de capture.
  Déjà lue : pas de noir (Romain : cela casse l'immersion), le jeu figé, la phrase sous la jauge et « Touche pour
  lancer ». Dans les deux cas rien n'avance avant le toucher. Elle remplace les cartes d'explication et le « appuie pour commencer » des combats. Contre les orques, la
  première fois (et à l'entraînement), trois essais sans danger pour reconnaître le leurre. À plusieurs, rien n'attend :
  la phrase est seulement sous la jauge.
- **Combats de boss :** cinq paliers par monde (`bossTier`), une mécanique par palier, une surprise par boss. Mer :
  `boss_fight.dart`, `sea_fights.dart` ; préhistoire : `prehistoric_fights.dart`, `chase_fights.dart` ; volcans :
  `volcanic_fights.dart`, `forge_fights.dart` ; espace : `astral_fights.dart`, `star_fights.dart`. `test/bosses_test.dart` y
  fait jouer un joueur automatique : un nouveau combat doit y dire où mettre le doigt (`ideal`).
  Dans l'espace : constellation qui dérive, éclipse, fil d'étoiles (un seul trait sans le recouper, entre des
  météores qui ne craignent que le doigt ; la Baleine Galactique le fait aller puis retour sans lever), constellation de
  mémoire. Là où l'on tire un fil, un seul doigt compte, un contact perdu moins d'une demi-seconde se rattrape, la faute
  reste montrée à sa place, et le thème Apex n'a pas son battement de cœur. Les trois derniers ont chacun le leur (`final_fights.dart`) : Cetus, des rochers
  à renvoyer dans sa gueule ; Hydrus, un casse-briques contre son corps ; Ouroboros, un duel de tir en quatre actes
  (salves, anneau à quitter, temps qui recule avec un double, moulinage).
  Pendant le combat, le boss n'a ni fil ni hameçon dans la gueule (sauf au prologue, où la ligne casse) : un seul
  hameçon à l'écran, celui de la prise puis de la remontée. Sa présentation couvre l'écran dès le contact.
  Un boss vaincu finit toujours par la prise (`boss_landing.dart`) : l'hameçon se plante dans sa gueule,
  sans coupure : il part de la dernière image du combat et finit sur la première de la remontée.
- **Durée des boss :** sans erreur, 15 à 35 s. Elle se règle par boss dans `bossStamina` (`lib/data/boss_stars.dart`), puis
  `bossPar` suit. Ni couleur ni surbrillance qui donne la réponse : à partir de Charybde, on cherche soi-même le prochain
  numéro, et toucher un mauvais numéro fait rater le trait.
- **Étoiles de boss (`lib/data/boss_stars.dart`) :** vaincu, sans erreur, assez vite (un seul temps par
  boss dans `bossPar`, le même en Apex). Payées une fois en perles, gardées à
  l'ascension. Un seul écran des boss (carte du bestiaire, port,
  route), une grande carte par boss avec sa tranche de profondeur : coche verte s'il est battu depuis la dernière
  ascension, rouge s'il l'est en Apex, ses trois étoiles, l'entraînement sans récompense d'un boss déjà rencontré, et le
  défilé en bas. Au défilé (sans Seconde chance), les étoiles des boss se gagnent et chaque boss battu paie, à chaque fois : or et écailles en part de la meilleure plongée du
  cycle (de ¼ pour le 1er boss du monde à 2,5 pour le 16e) et des perles ; un record ajoute, une seule fois, des perles
  et un peu de nacre noire (`gauntletShare`, `lib/data/endgame.dart`). Les deux compteurs du haut (sceaux vert et rouge) comptent les boss différents battus depuis
  toujours, en normal et en Apex ; seules les coches des cartes repartent à l'ascension.
- **Hameçons :** douze apparences, sans effet sur le jeu. Quatre viennent avec le bateau du même thème, six se gagnent en
  jouant (table `HookSkin` de `lib/data/endgame.dart`).
- **Cannes :** vingt-trois, sans effet sur le jeu, portées avec n'importe quel personnage et bateau : celles des thèmes
  viennent avec le bateau, les neuf libres se gagnent en jouant (table `RodSkin`).
- **Skins libres et du défilé :** bateaux, marins, hameçons et traînées en plus, chacun avec un objectif pris dans un coin
  différent du jeu (tables de `data/endgame.dart`, compteurs `skinCounts` de la sauvegarde). La galère, la championne, le
  trident et les lauriers récompensent le défilé des boss.
  La canne est une image à part (`assets/sprites/rods`), dessinée derrière les mains du personnage.
- **Traînées :** dix effets derrière l'hameçon, sans effet sur le jeu et absents pendant les boss (table `TrailSkin`).
  Du plus simple au plus dur : hameçon (normal), bateau (défis d'ascension), traînée (tout finir quelque part).
  Tous les skins, bateau, personnage, canne, hameçon et traînée, se choisissent dans un seul écran, le bouton
  Skins de l'accueil.
- **Skins du « 100 % » :** un skin par succès « 100 % » (5 bateaux, 5 personnages, 3 cannes, 4 hameçons, 2 traînées).
  Champ `cent` des tables de skins. Les confettis demandent 66 succès, n'importe lesquels.
- **Succès à skins (27/12, `skinAchievements`) :** un succès par skin, affiché avec sa progression et le skin à gagner.
  Ensembles complets (bateau, marin, canne, hameçon, traînée) : 100 combats de boss (roi guerrier), combo de 150
  (samouraï), niveau 100 000 (glaces), 64 boss Apex dans la même ascension (Souverain), et tous les autres succès
  (capitaine maudit, le skin final). Bateaux funs : 100 sardines (chat), 100 poissons pêchés en coop (loutre), jour 14 de la série
  (capybara), 20 retours bredouilles (requin), 10 plongées entre minuit et 5 h (ramen). Bredouilles, nuits et poissons en coop
  se comptent à partir de cette version.
- **Tout ouvrir aléatoirement :** quand plusieurs cartes attendent, un bouton discret sous le tirage les ouvre toutes,
  le hasard choisissant parmi ce que chaque tirage aurait proposé (mêmes raretés, doublons au choix compris). Quand tout
  est gagné, les tirages restants sont vidés contre la compensation habituelle en écailles. Absent au premier choix.
- **Route des récompenses :** une récompense tous les quelques niveaux, prise une seule fois, selon le plus haut niveau
  jamais atteint (`lib/data/road.dart`). Les tirages de carte des paliers reviennent, eux, à chaque ascension.
  Elle s'ouvre par le coffre de l'accueil et arrive sur le niveau du joueur. Les mondes engloutis y sont au niveau de
  l'ascension qui les ouvre (15, 20, 25, 30 : niveaux 1075, 1925, 3025, 4375).
  Chacun commence par un coffre englouti (carte légendaire garantie, nacre noire), puis donne de la nacre tous les 50 niveaux.
  Passé le niveau 1000, un grand coffre vaut 2 meilleures plongées d'or, 1 d'écailles et trois fois moins de perles
  (au lieu de 5, 3), et les perles de tous les 5 niveaux sont divisées par trois.
- **Fanions du port :** bronze, argent, or selon le total des niveaux d'un lieu (10, 60, 150 : table `TownFlag`).
- **Au quai :** le joueur ne choisit pas la région d'un bateau, il va de lui-même là où le poisson paie le plus. Toucher le
  bateau ou sa cale la vide ; la tête du marin ouvre le choix du marin.
- **Cales :** 2 h au départ, 12 h seulement pour le bateau le plus avancé au niveau maximum.
- **Port (`lib/data/town.dart`, `lib/state/town.dart`, `lib/ui/town.dart`) :** une ville de dix lieux, ouverts par le
  niveau puis par les ascensions, plus le podium des boss. L'ancien Domaine y est : monuments, constellations et
  compagnons ont leur bâtiment (dès 3 ascensions). L'aquarium (3 ascensions) n'est pas un lieu à construire : on le
  touche et on arrive sur ses bassins, sans or à récolter (Romain, 26/12 ; ceux qui avaient payé le bâtiment sont
  remboursés). Le bathyscaphe a son île (10 ascensions, tout en bas du port une fois ouvert) et un raccourci dans
  « Mondes » sur les abysses fermés. Une pastille rouge signale un bassin ou un bathyscaphe améliorable. Un lieu se paie en or, garde tout à l'ascension, a trois
  améliorations (plafond 10, plus 5 par ascension), et sa production suit les vingt dernières plongées. Une amélioration ou un marin ne changent que la suite : ce qui est déjà produit garde sa valeur. Un marin y donne
  au moins +50 %, le double dans son lieu préféré, et progresse dans son métier ; dix duos doublent la production.
  Cinq objectifs par lieu, puis un coffre. Une seule notification pour le port, quand tout est plein ; les autres préviennent d'un message ou d'une invitation
  en coop (envoi par le serveur, réglable dans Réglages > Notifications). Les îles sont des images
  (`assets/sprites/town/`, `lib/ui/town_painter.dart`).
- **Compagnons (`Mascot` de `lib/data/endgame.dart`) :** un à bord, deux dès 15 ascensions, trois dès 25, effets
  cumulés, 25 niveaux. Plus un compagnon arrive tard, plus il est fort (Romain, 24/12) : mouette XP ; phoque air et
  pression ; crabe or ; dragonnet variantes et mutations ; narval port et écailles ; pieuvre perles, butin des boss et
  prise en double ; cachalot nacre noire et port ; ophthalmosaure bulle des boss ; salamandre or et quitte ou double ×2 ;
  Ouroboros or, XP, écailles et nacre noire.
- **Marchand (`lib/state/town.dart`) :** dès le port, il demande une espèce déjà connue, à pêcher en plongée, et paie en
  or, écailles et perles. Il reste jusqu'à la livraison ou au refus, puis revient 6 h après.
- **Ma journée (`lib/ui/my_day.dart`) :** le bouton cible de l'accueil. Le prochain objectif, puis route, quêtes, carte du
  jour, port, mission d'équipage et plongée de la semaine, le reste à faire en premier.
- **Fiche des ressources (`lib/ui/resource_sheet.dart`) :** toucher une monnaie de l'accueil.
- **Points rouges :** seulement quand quelque chose est à récupérer.
- **Visites (`lib/state/visit.dart`, `lib/ui/visit.dart`) :** depuis le classement ou l'île des visites, on entre dans le port
  d'un autre joueur. Son port part avec la sauvegarde en ligne (table `towns`), et il peut le fermer. Il choisit le poisson et
  le titre qu'il montre (`lib/data/titles.dart`, gagnés en jouant, sans effet sur le jeu).
- **Équipages (`lib/data/crew.dart`, `lib/state/crew.dart`, `lib/ui/crew_*.dart`, `server/src/crews.js`) :** 20 joueurs au
  plus. Le chef choisit : sur invitation (d'office) ou équipage ouvert, qu'un joueur sans équipage voit dans une liste et
  rejoint en un appui. Un membre retiré par le chef ne revient que sur invitation. Les équipiers connectés sont sur le bateau de l'accueil (trois, puis « +X ») avec ce qu'ils font ;
  le jeu interroge le serveur toutes les 15 secondes. Des points viennent d'une mission par jour (20) et trois par semaine
  (60), chacun de son côté ; des quêtes partagées de la semaine (poissons, boss, coffres, niveaux de coop ; buts selon le
  nombre de joueurs actifs, `SHARED` dans `server/src/crews.js`) ; et de chaque niveau de coop réussi (10, puis 5 le même
  jour). Chaque niveau d'équipage donne 10 % d'XP en plus. Fanion au niveau 3, dessiné au doigt par le chef (`lib/ui/flag_studio.dart` ; au plus 6 000 octets, format dans
  `flag_painter.dart` ; les anciens fanions à logo restent tant qu'on n'en hisse pas un autre ; un fanion dessiné se
  signale en le touchant), traînée 5, coffre de la semaine 7, bateau 10,
  hameçon 15, second bateau 20. Quitter l'équipage fait perdre le bonus, pas les skins.
  Pêche au gros : un boss géant par semaine (quête partagée `gros`). La force à lui prendre vaut 80 % de ce que les membres
  actuels ont tiré la semaine d'avant (fin vers le week-end à rythme égal), avec au moins 2 000 par joueur actif, et 4 000
  sans semaine d'avant (`GIANT` dans `server/src/crews.js`, à partir du 4 janvier 2027). Une plongée avec au
  moins un poisson lui en prend jusqu'à 100 (part du record personnel) plus 50 par boss ; une fois pris, chaque équipier qui
  a tiré ouvre un butin. Elle a son onglet dans Équipage (« Au gros », `lib/ui/giant_tab.dart`).
  Tous les équipages et leurs membres se consultent (`lib/ui/crew_list.dart`).
  L'Abordage (`lib/data/abordage.dart`, `lib/ui/abordage_screen.dart`, `server/src/war.js`) : duel du lundi au dimanche
  contre un équipage actif de taille proche, sinon un équipage fantôme. Un défi par jour, 3 essais, la même canne et la
  même mer pour tous (sans pouvoirs, boosts ni rencontres), noté de 0 à 100 par rapport au maximum du défi ; chaque boss battu dans la journée ajoute 5 (5 de
  plus en Apex), une fois chacun, sans plafond. Journée d'équipage : total des points de ses membres (l'équipage fantôme pèse la moitié des membres),
  dimanche double. Coffre pour les participants, plein à 5 jours joués, double pour les vainqueurs avec une carte et un
  trophée.
  Chat (`lib/ui/crew_chat.dart`, `server/src/chat.js`) : texte libre entre membres (200 caractères, 100 derniers messages
  gardés). Sur l'accueil, une petite bulle sous le bouton Équipage l'ouvre directement, avec le nombre de messages non
  lus ; dans le chat, un repère « Nouveaux messages » marque où on s'était arrêté. Toucher un message : le signaler (il arrive sur le
  tableau de bord avec les messages « Nous écrire », au nom de son auteur) ou bloquer cette personne.
- **Sons :** un fond sous-marin par monde, un cri par famille de boss et par monde (`lib/data/boss_voices.dart`), une
  annonce par variante rare. Tout est synthétisé par `tool/make_sounds.py`.
- **Coop (`lib/data/coop.dart`, `lib/game/coop/`, `lib/state/coop.dart`, `lib/ui/coop_screen.dart`, `server/live/`) :** 2 à
  4 joueurs du même équipage, même hameçon, sans carte ni bonus. Vingt niveaux, quatre mondes de cinq : grand banc,
  descente, commande, lignes rouges, Espadons jumeaux ; corde, coffre lourd, Nautile-Forteresse ; lanterne, vannes, Ver
  de forge ; météores, signaux, Dévoreur d'étoiles (`stages.dart`, `team_stages.dart`, `boss_stages.dart`). Un touché et
  tout le groupe recommence, avec le nom du fautif. Chaque téléphone calcule le même niveau (même tirage, même horloge) ;
  le Worker « snibawfishing-live » transmet les hameçons et départage les prises. Tout ce qui doit être pareil chez tous
  passe par ces prises. Cinq cartes (`coop` dans `cards.dart`) se gagnent aux niveaux 2, 7, 10, 15 et 20 ; une fois
  débloquées, leurs doublons sortent dans les paquets et les boss de coop (jamais tirées avant). Elles aident la pêche en
  solo, pas contre les boss. Le niveau 20 donne aussi
  un bateau (dessin provisoire).
  Les récompenses suivent la meilleure plongée de chacun (×1 au niveau 1, ×3 au 10, ×5 au 20), en entier à la première
  victoire et trois fois par jour, au quart ensuite. `test/coop_bots_*_test.dart` font jouer un groupe automatique : un nouveau
  défi doit y dire où aller (`cost`).
- **Direct (`lib/game/live_view.dart`, `lib/state/live.dart`, `lib/ui/watch_screen.dart`, `server/live/`) :** depuis la
  fiche d'un équipier, « Regarder en direct » montre sa plongée (hameçon, poissons, dangers, prises, ferrage, ses skins)
  d'une plongée à l'autre ; le plongeur voit qui regarde. Il n'envoie huit photos de sa scène par seconde que tant que
  quelqu'un regarde. D'un combat de boss on voit le
  boss, le doigt et la barre de capture, pas ses attaques.
- **Salon (`lib/ui/coop_screen.dart`, `server/live/`) :** « Jouer à plusieurs » ouvre un groupe de 4 places avec deux
  onglets, Plongée (d'office) et Niveaux de coop, et le chat d'équipage. Le chef (marqué sous sa place) choisit l'onglet,
  lance, et peut nommer un autre chef ; s'il part, le suivant devient chef. « Lancer la plongée » : sa plongée commence
  dès que les autres sont entrés (10 s au plus), ils la rejoignent sans demande, et après le bilan tout le monde revient
  au salon.
- **Plongée à plusieurs (`lib/game/team_dive.dart`, `lib/data/team_dive.dart`) :** par le salon seulement. Depuis le
  direct on regarde et on encourage (Bravo, bulle d'air), sans pouvoir rejoindre ; la demande d'une ancienne version est
  refusée sans rien montrer au plongeur. Ceux du salon (3 invités au plus, donc 4 en tout) dirigent avec le chef :
  l'hameçon vise la moyenne des doigts posés. Canne, cartes et pouvoirs sont ceux de l'hôte.
  Après une coupure, l'invité retrouve sa place. Arrivé en retard, il entre par « Rejoindre la pêche ».
  Contre un boss, il n'y a qu'un combat, celui de l'hôte : l'invité le rejoue à l'identique (même hasard, puis chaque
  image et chaque toucher dans le même ordre). Une réussite vaut pour tous et on voit où les autres touchent.
  **À plusieurs, un geste raté ne coûte rien** (règle de Romain, `g.sharedFight`, le solo ne change pas) : à côté, trop
  tôt, trop tard, leurre, mauvais ordre, mauvais sens, trait coupé ou manche non finie à temps. Restent ce que le boss
  inflige (morsure, charge, jet, météore, oursin, éclipse, éruption) et les chronos qui font perdre le combat.
  Le toucher d'un invité arrive en retard chez l'hôte : les fenêtres et les zones sont élargies de `g.netSlack`.
  Un os, une fêlure ou une étoile se prend à plusieurs doigts (un trait par joueur, `g.fightWho`) ; les autres tracés et
  les gestes maintenus se font un joueur à la fois ; là où le doigt fuit un boss, l'hameçon suit la moyenne. **Toute mécanique de boss doit donc tirer son hasard
  dans `g.fightRng` et ne dépendre que de ses images et touchers** (ni horloge, ni doigt lu ailleurs).
  La plongée compte pour l'invité comme la sienne (poissons, variantes, mutations, boss, étoiles) avec son bilan ; or,
  XP et écailles sont calculés sur ses records et la profondeur atteinte (`Player.shareDive`), sans toucher à ses records
  de profondeur. Chacun gagne de l'XP d'équipage. Pas pendant la plongée de la semaine.
  **Réseau (`lib/game/live_delta.dart`) :** seul ce qui change part ; poissons et dangers avancent chez le spectateur à la
  vitesse annoncée, une photo complète part toutes les 3 s et à chaque arrivée. Le doigt de l'invité agit tout de suite
  sur son hameçon, l'hôte recale. Sons, vibrations et textes de l'hôte sont rejoués chez lui. **Tout nouvel élément
  d'écran de la plongée doit être ajouté à la photo (`_liveExtras`, `_place`).**
  À plusieurs, chaque réussite contre un boss remplit 25 % de plus ; quand un coup fait tout perdre, on nomme le joueur.
  Une flèche sur l'hameçon montre où le groupe tire (longue d'accord, courte si on s'oppose), avec un petit triangle
  à la couleur de chacun.
  Chacun voit les doigts de tous (nom et couleur). Les invités ont les boutons de l'hôte (pouvoirs, élan, coupe-fil, verrou : même réserve, même
  attente). Contre un boss, l'hôte reste seul maître : l'invité rejoue exactement ses images et ses touchers (`f` =
  image, `u` = doigt levé, `p` = position d'un doigt).

- **Profil (`lib/state/profile.dart`, `lib/ui/profile_sheet.dart`) :** le marin et le bateau portés (menu Skins, montrés
  ainsi partout chez les équipiers), titre, bateau, équipage, poisson préféré,
  bestiaire et statistiques. Il part avec la sauvegarde en ligne et s'ouvre depuis le classement, l'équipage et le port.
- **Bulle de boss :** quand un boss est ramené, une bulle grimpe de rang pendant la remontée (7 rangs, affichés ×2 à
  ×1000) et multiplie toute la pêche : or, écailles, et l'XP sans plafond (jamais sous le gain normal). Ni coffres, ni perles, ni nacre noire. Une
  seule bulle par pêche. Le vrai gain est le chiffre affiché divisé par 10 (demande de Romain, 24/12) ; les chances
  affichées sont les vraies : celles de tomber pile sur le rang, avec le coup de pouce du quitte ou double. Table dans
  `lib/data/bubble.dart` (moyenne ×1,72, au moins Épique après 10 bulles en dessous). Les références du port, de la
  flotte et de la coop sont prises sans la bulle. Essais de boss : pas de bulle.
  Animation « l'abîme » (`lib/game/bubble_scene.dart`, choix de Romain, 24/12) : la bulle est faite de coques qui
  cassent une à une, chacune plus longue à venir (`bubbleStep`), donc la remontée dure de 3 à 15 secondes selon le rang.
  Rien avant que la coque casse ou tienne ne dépend du rang. Un toucher passe à l'explosion. Sons :
  `tool/make_bubble_sounds.py` (`bulle_*.flac`, remplaçables un par un à durée égale).
- **Quitte ou double (carte Ligne jumelle) :** le boss battu passe sur le deuxième hameçon ; on remonte, ou on descend
  d'un trait vers le boss suivant avec l'air refait. S'il est perdu, toute la pêche l'est. Pas à plusieurs.
- **Échelle de l'or :** huit mondes dans l'ordre mer, préhistorique, volcans, astrale, puis les quatre engloutis
  (mondes 5 à 8). L'or des boss et des poissons monte avec la profondeur puis d'un monde au suivant, et un englouti vaut
  toujours plus que les quatre mondes normaux. Les poissons sont en plus multipliés selon leur difficulté, de ×1,5 en
  surface à ×0,2 à 3 000 m. Les boss ont ×1,5 en surface, qui revient à ×1 à 1 000 m, sans rien diviser
  (`lib/data/variants.dart`, décisions de Romain, 24/12).
- **Coffres :** rares (2 ou 3 par plongée avec toutes les cartes) et riches ; les bouteilles restent fréquentes.
- **Mouette de l'accueil** (à partir de 3 plongées) : rare (toutes les 4 à 6 min d'accueil) et généreuse, sa bouteille
  ajoute 15 % de la meilleure plongée du cycle en or et en écailles (Romain, 25/12).
- **Musique :** composée par `tool/make_music.py`, une ambiance par monde, une pour les abysses, une pour les boss (lente, façon monstre géant) et une pour les boss en Apex (compte à rebours).
- **Images :** les dessins sont des sprites (`assets/sprites/`, `assets/ui/`), avec un repli dessiné en code.

- **Appel à l'aide contre un boss (28/12, `lib/ui/help_screen.dart`, `server/src/help.js`) :** boss raté avec un
  équipage, on appelle : un message dans la discussion et une notification (Android). 4 alliés au plus rejoignent et
  attendent, le chef lance dès qu'il y en a un : la plongée file droit sur le boss, sans autre poisson. Le combat et les
  gains sont ceux d'une plongée à plusieurs. Appel valable une heure, dans le même monde et le même mode (Apex ou non).
- **Premiers du jeu (28/12, `lib/state/firsts.dart`, `server/src/firsts.js`) :** le nom du premier à réussir un exploit,
  dans les classements et sur les fiches, annoncé à l'accueil. Exploits : bulle abyssale, couleur alternative par poisson,
  mutation zébrée par boss, tous les boss Apex en une ascension, L'Abordage (1re et 10e victoire d'équipage), 30, 50 et
  100 ascensions, les 4 défis au niveau 100 000, bestiaire à 100 %, puis avec toutes les mutations et variantes, tous
  les succès. Le compte de Romain n'en prend aucun ; un banni ou un joueur caché libère sa place. Les prises rares et les
  bulles ne comptent que depuis le format 35 ; le classement « Bulles abyssales » aussi.

## Règles à tenir

- Ne jamais réduire les gains : rendre plus dur et mieux récompenser. Seule exception voulue par Romain : la bulle de
  boss, qui paie moins 7 fois sur 10 et beaucoup plus les autres fois.
- La nacre noire reste rare : un gain « en part de record » ne compte qu'une petite fraction du record (excursions 1/60,
  cale 1/15, le reste 1/30), sinon le stock se nourrit de lui-même. Pas de plafond fixe (demandes de Romain, 24/12).
- La difficulté d'un boss suit sa barre de capture, jamais le temps : presque vide c'est facile, presque pleine c'est dur.
  On a toujours une deuxième chance. Aucune carte ne le facilite.
- Un mini-jeu commencé se finit avant la capture ou le changement de phase. Barre encore pleine à la fin : il est pris.
  Une erreur la fait redescendre et le combat continue. Dans le code : `_midRound`, et `_ramp` pour tout ce qui durcit.
- Perte continue de la barre : nulle pour le requin grande-gueule, divisée par 3 pour les boss de mer qui le suivent.
- Mer préhistorique : un boss qui touche une fois l'emporte (la carte Seconde chance sauve encore, sauf en Apex, où ni elle ni aucune carte n'agit sur les combats de boss).
- Pendant une descente accélérée, aucun poisson ordinaire ne gêne.
- La descente varie sans enchaîner (Romain, 26/12) : jamais 3 fois de suite du même côté, toujours un peu d'eau entre deux
  événements, rien de dangereux à l'arrivée d'un boost.
- Un boost fait un quart du record du monde (200 à 800 m, le premier un peu plus long). Par plongée, un par tranche de
  1 000 m du record (arrondi au-dessus), environ tous les 1 000 m avec une pause ; aucun à moins de 100 m d'une barrière fermée ; un passage pas pris se coupe
  après 2 s. Coup de plomb et Turbo gardent leur longueur. Dans le code : `DiveBoosts`.
- Tous les menus sont grands, défilent et se ferment en touchant à côté.
- Monnaies : devant le voile noir d'un menu où l'on en dépense ou gagne, derrière lui sinon, jamais retirées ni décalées.
  Un nouveau menu passe par `showWoodSheet` (`wallet:`) ou pose un `WalletLayer`.
- Un niveau vendu a toujours un effet (vérifié par `test/progress_test.dart`).
- Le jeu suit le rythme de l'écran (60, 90 ou 120 images par seconde) : un mouvement se calcule avec le temps écoulé,
  jamais par image. La fluidité se mesure avec une partie de très haut niveau.
- Le site utilise le moteur rapide de Flutter (WebAssembly) sur Chrome et Edge, le classique ailleurs, dont l'iPhone.
  `web/_headers` lui permet de dessiner sur plusieurs cœurs : ne pas l'enlever.
- Une sauvegarde abîmée n'est jamais écrasée : copie de secours, copies des deux derniers jours, mise de côté.
- La clé de signature vit dans les secrets GitHub, jamais dans le dépôt, qui est public.
