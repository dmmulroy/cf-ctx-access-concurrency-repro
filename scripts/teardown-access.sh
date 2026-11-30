#!/usr/bin/env bash
# Deletes the Access application and service token setup-access.sh created (IDs from .env).
set -euo pipefail
set -a; . ./.env; set +a
api="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/access"
curl -sf -X DELETE "$api/apps/$ACCESS_APP_ID" --header "Authorization: Bearer $CLOUDFLARE_API_TOKEN" > /dev/null
curl -sf -X DELETE "$api/service_tokens/$ACCESS_SERVICE_TOKEN_ID" --header "Authorization: Bearer $CLOUDFLARE_API_TOKEN" > /dev/null
echo "Deleted Access application $ACCESS_APP_ID and service token $ACCESS_SERVICE_TOKEN_ID."
