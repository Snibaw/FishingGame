# Fishing Evolved

Jeu de pêche en Flutter + Flame, pour Android et navigateur, jouable hors ligne. La conception est dans `docs/DESIGN.md` :
en lire « État du jeu » et « Règles à tenir » avant de toucher au gameplay ou à l'équilibrage.

## Romain

- Romain ne code pas et ne dessine pas : il installe l'APK via Obtainium, joue, puis fait ses retours. Lui parler
  en français, simplement, de ce qui change dans le jeu et pas dans le code.
- S'il pose une question, y répondre avant de se mettre au travail : la réponse peut changer ce qu'il demande.
- Il attend des propositions : idées de gameplay, écarts avec la conception. Les donner à la fin du compte rendu.

## Vérifier et publier

- Aucun build ni émulateur en local, le PC de Romain chauffe : pas de `flutter build` ni de `flutter run`, la CI construit.
- **Ne rien tester sauf si Romain le demande** (sa règle du 22/12, les essais prennent trop de temps) : ni `flutter analyze`,
  ni `flutter test`, ni les essais du serveur, ni capture d'écran. Dire simplement ce qui n'a pas été essayé. La CI
  vérifie avant de publier.
- Seule exception : une analyse unique (`flutter analyze` et un contrôle rapide de `server/`, sans les tests) une fois
  tous les fils finis, lancée par le coordinateur.
- On pousse sur `main`. **Un push ne construit plus rien** (demande de Romain, 23/12 : une seule version pour tout un
  groupe de demandes, donc un seul mail). Un fil de travail pousse et s'arrête là : il ne lance pas de version.
- **Lancer la version**, une seule fois, quand le coordinateur dit que tout est fini : modifier `livraison.txt` sur `main`.
  Cela construit ensemble l'APK (Release `build-N`) et le site https://snibawfishing.pages.dev, et envoie la version en
  production sur Google Play (`play.yml`). Dans le même commit, réécrire `play/fr-FR.txt` et `play/en-US.txt` : les
  nouveautés affichées sur le Play Store, 500 caractères au plus chacune, sans emoji. Elles couvrent tout depuis la
  dernière version réellement en ligne chez Google, qui peut être bien plus ancienne que la dernière construite (envoi
  raté ou examen en cours) : en cas de doute, demander à Romain quel numéro le Play Store propose. Le message de ce commit
  devient les notes de version, lues par les joueurs : l'écrire en français, sur tout ce qui change depuis la dernière
  version (`git log` depuis le dernier changement de `livraison.txt`). Depuis un `main` à jour :

  ```sh
  date -u +"%F %H:%M" > livraison.txt
  git add livraison.txt play && git commit -F notes.txt && git push origin HEAD:main
  gh api "repos/Snibaw/FishingGame/actions/runs?head_sha=$(git rev-parse HEAD)" --jq '.workflow_runs[] | "\(.name) : \(.run_number)"'
  ```

  La dernière ligne donne les numéros à annoncer à Romain (Android N, site web-M), quelques secondes après le push.
- Play Store : aucune clé, GitHub s'identifie par Workload Identity Federation (`tool/play_acces.sh`). Un échec ne
  touche ni l'APK ni le site. Renvoyer une version sans la reconstruire : `gh api -X POST
  repos/Snibaw/FishingGame/actions/workflows/play.yml/dispatches -f ref=main -f "inputs[build]=N"`.
- **Pendant qu'une version se construit (10 à 15 minutes), ne rien pousser qui touche `.github/workflows/`** : GitHub
  refuse alors de créer la Release (erreur 403, build-335). Relancer le seul APK après un échec : `gh api -X POST
  repos/Snibaw/FishingGame/actions/workflows/android-apk.yml/dispatches -f ref=main`.
- Quand la version est sortie, Romain reçoit un mail (Worker `snibaw-alertes`, `alertes/sortie.js` du dépôt
  `Snibaw/dashboard`) : ne rien surveiller. Après le push, s'arrêter là : ne regarder la CI que si Romain le demande.

## Pièges du code

- **Sauvegarde** (`lib/state/player.dart`, clé `save_v1`) : garder la lecture des anciens formats, car une mise à jour ne
  doit jamais faire perdre une partie. Une information ajoutée à `_toJson` oblige à augmenter `Player.saveFormat`.
- **Textes** : le jeu est en français et en anglais. Écrire `tr('Le port', 'The Port')`, ou `Tr('…', '…')` dans une table
  `const` ; `$pct` pour les pourcentages, `.dec` pour les décimales (`lib/lang.dart`). Messages du serveur :
  `server/src/messages.js`.
- **Équilibrage** : il se règle dans les tables de `lib/data/`, pas dans la logique.
- **Material** s'importe depuis `package:material_ui/material_ui.dart`, pas depuis `package:flutter/material.dart`.
- **Doigt** : `DiveScreen` transmet les touchers à `DiveGame`, qui n'utilise pas l'API d'entrée de Flame.
- **Base D1** : un changement de table est un nouveau fichier dans `server/migrations/`. Les anciens sont déjà appliqués
  en ligne, les modifier n'aurait aucun effet.
- **Musique** : Safari ne lit pas les `.ogg`. Quand un morceau de `assets/music` change, refaire son `.mp3` dans `web/music`
  avec ffmpeg.
- **Interface** : mode portrait, jouable à une main.
- **Poids du jeu** : images en WebP compressé (`cwebp -q 90 -m 6 -alpha_q 100 -sharp_yuv`, choix de Romain le 27/12 ;
  pas de PNG dans `assets/`), bruitages en FLAC. Partir de l'image d'origine et ne la compresser qu'une fois.
- **Essais** : ils doivent tenir en 5 minutes (demande de Romain, 23/12). Un essai qui joue des parties entières
  s'arrête dès que la réponse est connue.

## Hors du dépôt

- Adresses : fishing.snibaw.com et snibawfishing.pages.dev servent le même site. Ne jamais retirer l'ancienne : l'APK,
  l'API et les icônes d'écran d'accueil s'en servent. Le passage des navigateurs vers la nouvelle (`web/index.html`) se
  coupe ou s'allume sans build : ligne `demenagement` de la table D1 `reglages` (`1` = allumé).
- Le dépôt est public. La clé de signature n'existe que dans les secrets GitHub et dans
  `D:\Github_Projects\FishingGame-signature\` : ne jamais la copier ici ni la remplacer. Sans elle, les joueurs devraient
  désinstaller le jeu et perdraient leur partie.
- Le compte Cloudflare porte d'autres projets de Romain : ne toucher qu'au projet Pages `snibawfishing` et à la base
  `fishing-evolved`.
