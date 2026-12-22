---
name: voir-le-jeu
description: Photographie un écran ou une plongée du jeu en PNG, sans build ni émulateur. À utiliser après avoir modifié un menu, un dessin, une animation ou un texte affiché, et quand Romain demande à voir un écran.
---

# Voir le jeu

`ecran_test.dart` affiche un vrai écran du jeu avec une partie avancée et l'enregistre en PNG :

```bash
ECRAN=ameliorations flutter test --update-goldens .claude/skills/voir-le-jeu/ecran_test.dart
```

L'image arrive dans `/tmp/<ECRAN>.png` : l'ouvrir et la regarder vraiment.

| Variable | Rôle | Par défaut |
| --- | --- | --- |
| `ECRAN` | `accueil`, `plongee`, ou un menu de la table `_menus` du script | `accueil` |
| `MONDE` | 1 à 4 | 1 |
| `NIVEAU` | niveau du joueur | 40 |
| `LANGUE` | `fr` ou `en` | `fr` |
| `LARGEUR`, `HAUTEUR` | taille de l'écran | 400, 860 |
| `SECONDES` | temps de jeu avant la photo | 3 |
| `PROFONDEUR`, `GRAINE` | départ de la plongée, hasard | 30, 1 |
| `HAMECON` | nom d'un `HookSkin`, avec `ECRAN=plongee` | `classique` |
| `TRAINEE` | nom d'un `TrailSkin`, avec `ECRAN=plongee` | `classique` |
| `BOSS` | identifiant d'un boss de `species.dart`, avec `ECRAN=plongee` | aucun |
| `ACCEL` | descente accélérée à montrer : `plongeon`, `courant`, `grotte`, `lave`, `geant`, `meteore`, `trou`, `portail`, `tresor` | aucune |
| `AMIS`, `RECORD` | records d'équipiers (`32,33,40`) et le mien, avec `ECRAN=plongee` | aucun |
| `ECLAIR` | prises déjà faites : un ferrage de sardine (prise éclair à partir de 25), avec `ECRAN=plongee` | aucune |
| `FERRAGE` | comme `ECLAIR`, puis le geste : la carte de maîtrise (`SECONDES=1.6`) | aucune |
| `REQUIN` | `1` : le requin squelette qui traverse (`SECONDES=0.9` au milieu), avec `ECRAN=plongee` | aucun |
| `SORTIE` | chemin absolu du PNG | `/tmp/<ECRAN>.png` |

Si l'écran modifié manque, l'ajouter à `_menus`. Un texte change de longueur d'une langue à l'autre : regarder les deux.

Limites de la photo :

- Certains textes (boutons, textes dessinés pendant la plongée) sortent en rectangles pleins. C'est la police des tests,
  pas un défaut du jeu, et ces rectangles sont plus larges que le vrai texte.
- « A RenderFlex overflowed » signale un contenu qui déborde. C'est un vrai défaut, sauf s'il vient d'un de ces rectangles.
- Ni son, ni fluidité, ni toucher : seul Romain peut les juger, le lui dire.

Dans un conteneur sans Flutter, installer la version stable dans `/opt/flutter` :

```bash
base=https://storage.googleapis.com/flutter_infra_release/releases
archive=$(curl -s $base/releases_linux.json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(next(r["archive"] for r in d["releases"] if r["hash"]==d["current_release"]["stable"]))')
curl -s $base/$archive | tar xJ -C /opt && git config --global --add safe.directory /opt/flutter
export PATH=/opt/flutter/bin:$PATH
```
