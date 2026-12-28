#!/usr/bin/env bash
# À lancer UNE fois dans Google Cloud Shell (https://shell.cloud.google.com) pour laisser GitHub envoyer le jeu au
# Play Store, sans aucune clé. Peut être relancé sans risque. Il reste ensuite à inviter l'adresse affichée dans la
# Play Console, avec le seul droit de publier Fishing Evolved.
set -euo pipefail

REPO="Snibaw/FishingGame"
OWNER_ID="88341113"

PROJECT=$(gcloud projects list --filter='projectId:fe-play-* AND lifecycleState:ACTIVE' --format='value(projectId)' | head -n 1)
if [ -z "$PROJECT" ]; then
  PROJECT="fe-play-$(date +%s)"
  gcloud projects create "$PROJECT" --name="Fishing Evolved Play"
fi
gcloud services enable androidpublisher.googleapis.com iam.googleapis.com iamcredentials.googleapis.com \
  sts.googleapis.com --project "$PROJECT"
NUMBER=$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')
SA="play-publisher@$PROJECT.iam.gserviceaccount.com"

gcloud iam service-accounts describe "$SA" --project "$PROJECT" >/dev/null 2>&1 ||
  gcloud iam service-accounts create play-publisher --display-name="Envoi au Play Store" --project "$PROJECT"

# Juste après la création du projet ou du compte, Google refuse parfois (PERMISSION_DENIED, compte inconnu) le temps
# que les droits se propagent : on réessaie pendant quelques minutes.
reessayer() {
  local essai
  for essai in $(seq 1 12); do
    "$@" && return 0
    [ "$essai" = 12 ] || { echo "Google n'est pas encore prêt, nouvel essai dans 20 secondes..."; sleep 20; }
  done
  echo "Toujours refusé : envoie une capture de cet écran à Claude."
  return 1
}

reserve() {
  gcloud iam workload-identity-pools describe github --location=global --project "$PROJECT" >/dev/null 2>&1 ||
    gcloud iam workload-identity-pools create github --location=global --project "$PROJECT"
}

# Seule la branche main de ce dépôt est acceptée.
fournisseur() {
  gcloud iam workload-identity-pools providers describe github --workload-identity-pool=github --location=global \
    --project "$PROJECT" >/dev/null 2>&1 ||
    gcloud iam workload-identity-pools providers create-oidc github --workload-identity-pool=github --location=global \
      --project "$PROJECT" --issuer-uri="https://token.actions.githubusercontent.com" \
      --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository" \
      --attribute-condition="assertion.repository_owner_id == '$OWNER_ID' && assertion.repository == '$REPO' && assertion.ref == 'refs/heads/main'"
}

droit() {
  gcloud iam service-accounts add-iam-policy-binding "$SA" --project "$PROJECT" --role=roles/iam.workloadIdentityUser \
    --member="principalSet://iam.googleapis.com/projects/$NUMBER/locations/global/workloadIdentityPools/github/attribute.repository/$REPO" \
    >/dev/null
}

reessayer reserve
reessayer fournisseur
reessayer droit

printf '\n\n=== C%s ===\n\n1) Adresse à inviter dans la Play Console :\n%s\n\n2) Ligne à envoyer à Claude :\nACCES %s %s\n' \
  "'EST PRÊT" "$SA" "$NUMBER" "$PROJECT"
