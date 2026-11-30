#!/usr/bin/env bash
# Deploys variants/control.js, then src/worker.js, letting each settle before measuring (a fresh
# deployment briefly drops ctx.access on any Worker, which would muddy the comparison), and runs
# scripts/hammer.mjs against each. Needs WORKER_URL and the .env setup-access.sh wrote.
set -euo pipefail
settle=${SETTLE_SECONDS:-150}
set -a; . ./.env; set +a
for variant in variants/control.js src/worker.js; do
  cp "$variant" .deploy-entry.js
  npx wrangler deploy .deploy-entry.js > /dev/null
  echo "Deployed $variant; waiting ${settle}s for it to settle."
  sleep "$settle"
  echo "== $variant"
  node scripts/hammer.mjs "$WORKER_URL" 600 50 || true
done
rm -f .deploy-entry.js
