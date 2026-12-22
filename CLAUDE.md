# Fishing Evolved

Jeu de pêche en Flutter + Flame, pour Android et navigateur, jouable hors ligne. La conception est dans `docs/DESIGN.md` :
en lire « État du jeu » et « Règles à tenir » avant de toucher au gameplay ou à l'équilibrage.

## Romain

- Romain ne code pas et ne dessine pas : il installe l'APK via Obtainium, joue, puis fait ses retours. Lui parler
  en français, simplement, de ce qui change dans le jeu et pas dans le code.
- S'il pose une question, y répondre avant de se mettre au travail : la réponse peut changer ce qu'il demande.
- Il attend des propositions : idées de gameplay, écarts avec la conception. Les donner à la fin du compte rendu.

## Vérifier et publier

- **Règle de Romain (22/12) : ne pas lancer de tests, d'analyse ni de photos d'écran sauf s'il le demande** (trop long).
  Dire ce qui n'a pas été testé. Les commandes ci-dessous servent quand il le demande.
- Aucun build ni émulateur en local, le PC de Romain chauffe : pas de `flutter build` ni de `flutter run`, la CI construit.
- Vérifier avec `flutter analyze --no-fatal-infos` et `flutter test`, comme la CI. Pendant le travail, ne lancer que
  les tests concernés, puis la suite complète une fois à la fin. Ne pas relancer ce qui est déjà passé si rien n'a changé.
  Creuser davantage pour ce qui touche à la sauvegarde.
- Serveur : `cd server && npm ci && npm test`.
- Un écran ou un dessin modifié se regarde avant d'être livré : skill `voir-le-jeu`.
- On pousse sur `main`. Cela publie l'APK (Release `build-N`) et le site https://snibawfishing.pages.dev. Le message
  du commit devient les notes de version, lues par les joueurs : l'écrire en français, sur ce qui change dans le jeu.
- Après le push, s'arrêter là : ne regarder la CI que si Romain le demande.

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

## Hors du dépôt

- Le dépôt est public. La clé de signature n'existe que dans les secrets GitHub et dans
  `D:\Github_Projects\FishingGame-signature\` : ne jamais la copier ici ni la remplacer. Sans elle, les joueurs devraient
  désinstaller le jeu et perdraient leur partie.
- Le compte Cloudflare porte d'autres projets de Romain : ne toucher qu'au projet Pages `snibawfishing` et à la base
  `fishing-evolved`.
