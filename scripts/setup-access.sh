#!/usr/bin/env bash
# Creates what the repro needs in Cloudflare Access, through the REST API:
#   1. a service token, written to .env as ACCESS_CLIENT_ID / ACCESS_CLIENT_SECRET (git-ignored)
#   2. a self-hosted (hostname-based) Access application for the Worker's workers.dev hostname
#      whose only policy admits that service token (decision: non_identity, "Service Auth").
# Needs CLOUDFLARE_API_TOKEN (Access: Apps and Policies Edit, Access: Service Tokens Edit),
# CLOUDFLARE_ACCOUNT_ID, and WORKER_HOSTNAME (such as ctx-access-concurrency-repro.<subdomain>.workers.dev).
set -euo pipefail
api="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/access"
auth=(--header "Authorization: Bearer $CLOUDFLARE_API_TOKEN")

token=$(curl -sf "$api/service_tokens" "${auth[@]}" --json '{"name":"ctx-access-concurrency-repro","duration":"24h"}')
token_id=$(node -e 'const r=JSON.parse(process.argv[1]).result; console.log(r.id)' "$token")
node -e 'const r=JSON.parse(process.argv[1]).result; console.log(`ACCESS_CLIENT_ID=${r.client_id}\nACCESS_CLIENT_SECRET=${r.client_secret}\nACCESS_SERVICE_TOKEN_ID=${r.id}`)' "$token" > .env

app=$(curl -sf "$api/apps" "${auth[@]}" --json "$(cat <<JSON
{
  "type": "self_hosted",
  "name": "ctx-access-concurrency-repro",
  "domain": "$WORKER_HOSTNAME",
  "session_duration": "24h",
  "policies": [
    { "name": "repro service token", "decision": "non_identity",
      "include": [{ "service_token": { "token_id": "$token_id" } }] }
  ]
}
JSON
)")
app_id=$(node -e 'console.log(JSON.parse(process.argv[1]).result.id)' "$app")
echo "ACCESS_APP_ID=$app_id" >> .env
echo "Created service token $token_id and Access application $app_id for $WORKER_HOSTNAME; credentials are in .env."
