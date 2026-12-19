---
description: Règles de travail pour Fishing Evolved (workflow, communication, CI)
---

# Règles de travail — Fishing Evolved

## Communication
- Tout se parle en français (messages, notes de version, textes du jeu).
- **Toujours répondre aux questions avant de travailler** : si l'utilisateur pose une question (même en cours de tâche ou avec une demande d'action), répondre d'abord clairement et complètement à la question avant de modifier des fichiers ou lancer du travail.

## Build et CI
- **Aucun build local** (pas de `flutter build`, pas de `flutter run`, pas d'émulateur). En local, lancer uniquement `flutter analyze` et `flutter test`.
- **Ne jamais vérifier ni surveiller la CI** : après les vérifications locales, commiter et pousser sur `main` pour lancer le build GitHub Actions (`android-apk.yml`), puis **s'arrêter là**. Ne jamais exécuter `gh run watch`, `gh run list` ou `gh run view` après un push, sauf demande explicite de l'utilisateur.
- Le message de commit sur `main` sert de notes de version Obtainium : l'écrire en français, lisible par un joueur.

## Référence projet
- Voir `CLAUDE.md` et `docs/DESIGN.md` pour l'architecture, la signature et la compatibilité des sauvegardes (`save_v1`).
