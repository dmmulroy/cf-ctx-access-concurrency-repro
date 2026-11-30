# `ctx.access` concurrency repro

A Worker behind Cloudflare Access sometimes gets `ctx.access === undefined` for a request Access
admitted (`Cf-Access-Jwt-Assertion` is present), when the Worker's script is slow to start and
requests arrive concurrently. The full report, with results and what was ruled out, is in
[`ISSUE.md`](ISSUE.md), filed as [cloudflare/workerd#8997](https://github.com/cloudflare/workerd/issues/8997).

| File | What it is |
| --- | --- |
| [`src/worker.js`](src/worker.js) | The repro: no dependencies, startup work, `ctx.access` read on the first line of `fetch` |
| [`variants/control.js`](variants/control.js) | The same Worker without the startup work |
| [`scripts/setup-access.sh`](scripts/setup-access.sh) | Creates a service token and a self-hosted Access application for the Worker's hostname; writes `.env` |
| [`scripts/hammer.mjs`](scripts/hammer.mjs) | Sends concurrent service-token requests; counts requests with the JWT but no `ctx.access`; exits 1 when it finds any |
| [`scripts/compare.sh`](scripts/compare.sh) | Deploys the control, then the repro, lets each settle, and hammers each |
| [`scripts/teardown-access.sh`](scripts/teardown-access.sh) | Deletes what `setup-access.sh` created |

## Run it

Needs an account with Zero Trust, and an API token with Workers Scripts Edit, Access: Apps and
Policies Edit, and Access: Service Tokens Edit.

```sh
npm install
export CLOUDFLARE_API_TOKEN=… CLOUDFLARE_ACCOUNT_ID=…
npx wrangler deploy                                        # note the workers.dev URL
WORKER_HOSTNAME=ctx-access-concurrency-repro.<subdomain>.workers.dev ./scripts/setup-access.sh
sleep 30                                                   # let the Access application propagate
WORKER_URL=https://ctx-access-concurrency-repro.<subdomain>.workers.dev/ ./scripts/compare.sh
./scripts/teardown-access.sh && npx wrangler delete
```

Expected output: the control reports `"jwtButNoCtxAccess": 0`; `src/worker.js` reports a few
percent of 600 requests, with their ray IDs.
