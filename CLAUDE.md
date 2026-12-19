# Fishing Evolved

Jeu de pêche mobile hors-ligne (Android), Flutter + Flame. Conception : `docs/DESIGN.md`
(source vivante : le document Claude « Fishing Evolved : document de conception »).

## Façon de travailler

- Romain ne code pas et ne dessine pas : il installe l'APK via Obtainium depuis les Releases GitHub,
  teste et fait ses retours. Tout se parle en français, textes du jeu compris.
- **Aucun build local** (pas d'émulateur, pas de `flutter build`, pas de `flutter run`) : le PC chauffe.
  En local, seulement `flutter analyze` (et `flutter test` si besoin, c'est léger).
- On pousse sur `main` ; la GitHub Action `android-apk.yml` analyse, teste, construit et publie
  une Release `build-N`. Le message du commit devient les notes de version : l'écrire en français,
  lisible par Romain (ce qui change dans le jeu, pas dans le code).
- **Ne jamais vérifier ni surveiller la CI** : pousser sur `main` pour lancer le build, puis s'arrêter là
  (ne lancer `gh run list` / `gh run view` que si Romain le demande explicitement).
- **Répondre toujours aux questions avant de travailler** : si Romain pose une question, y répondre d'abord
  avant de modifier du code ou d'exécuter une tâche.
- Être force de proposition : proposer des idées de gameplay, signaler les écarts avec le document.

## Code

- `lib/data/` : tables d'équilibrage (espèces, améliorations, variantes/mutations/coffres dans `variants.dart`,
  cartes et paliers de cartes dans `cards.dart`). On équilibre ici, pas dans la logique.
  Effets des cartes : `CardEffects` (cards.dart), branchés dans `DiveStats.cards`.
- `lib/state/player.dart` : progression + sauvegarde (`shared_preferences`, clé `save_v1`).
  Changer le format = garder la lecture de l'ancien, ne jamais faire perdre la sauvegarde.
- `lib/game/dive_game.dart` : la plongée (Flame). Dessin entièrement en code, aucun asset.
  Le widget `DiveScreen` transmet le doigt au jeu (pas d'API d'entrée Flame).
- `lib/ui/` : écrans Flutter (surface, boutique, bestiaire, révélation de prise).
- Flutter 3.50+ : Material s'importe via `package:material_ui/material_ui.dart`.
- Mode portrait, interface jouable à une main.

## Signature

Clé fixe dans les secrets GitHub (`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`), jamais
dans le dépôt (il est public). Copie locale : `D:\Github_Projects\FishingGame-signature\`.
Perdre cette clé = Romain doit désinstaller et réinstaller (sauvegarde perdue).
L'Action nettoie les secrets collés depuis Windows (BOM, retours chariot, en-têtes certutil)
et vérifie la clé avec keytool avant le build.
