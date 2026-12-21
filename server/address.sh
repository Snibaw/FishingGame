#!/usr/bin/env bash
# Affiche l'adresse publique du jeu, sans aucun réglage à recopier.
set -euo pipefail
sub=$(curl -sSf --retry 5 --retry-all-errors --max-time 20 \
  -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/workers/subdomain" | jq -re .result.subdomain)
echo "https://fishing-evolved.$sub.workers.dev/"
