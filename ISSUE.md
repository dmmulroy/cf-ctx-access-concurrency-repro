# `ctx.access` is sometimes `undefined` for requests Access admitted, when the Worker's script is slow to start

Under concurrent load, a Worker behind Cloudflare Access sometimes receives a request that Access
admitted, with `Cf-Access-Jwt-Assertion` present, while `ctx.access` is `undefined` on the first
line of `fetch`. The rate depends on how long the Worker's script takes to evaluate: a minimal
Worker never loses it, the same Worker with startup work loses it on 3–4% of requests, and real
applications with ~1 MB bundles lose it on 10–24%.

## Expected and actual

```mermaid
sequenceDiagram
    participant C as Client (service token)
    participant A as Cloudflare Access
    participant W as Worker isolate
    C->>A: GET / (cf-access-client-id/secret)
    A->>W: request + Cf-Access-Jwt-Assertion
    Note over W: expected: ctx.access = { aud, getIdentity }
    Note over W: actual, some requests: ctx.access === undefined<br/>(JWT header still present)
```

## Repro

[`src/worker.js`](src/worker.js): no dependencies, `ctx.access` read on the first line of `fetch`.
[`variants/control.js`](variants/control.js) is the same Worker without the startup work:

```diff
+let spin = 0;
+for (let i = 0; i < 80_000_000; i++) spin = (spin + i * 31) % 1_000_003;
+
 export default {
   async fetch(request, env, ctx) {
     const access = ctx.access;
     return Response.json(
       { ctxAccess: access !== undefined, jwtAssertionHeader: request.headers.has("cf-access-jwt-assertion"), … },
       { status: access === undefined ? 401 : 200 },
     );
   },
 };
```

Behind a self-hosted (hostname-based) Access application whose only policy admits a service
token (`decision: non_identity`), 50 concurrent service-token requests at a time
([`scripts/hammer.mjs`](scripts/hammer.mjs)), each variant measured after its deployment settled:

| Worker | Hostname | Requests with JWT but no `ctx.access` |
| --- | --- | --- |
| control (no startup work) | `workers.dev` and Custom Domain | **0 / 600** per run; 0 / 4,800 over repeated runs |
| 40M-iteration startup work | Custom Domain | **18 / 600** (3.0%) |
| 80M-iteration startup work (`src/worker.js`) | Custom Domain | **22 / 600**, **27 / 600** (3.7–4.5%) |
| 80M-iteration startup work (`src/worker.js`) | `workers.dev` | **19 / 600**, **25 / 600** (3.2–4.2%) |
| Effect app, minimal Alchemy Worker (~1 MB bundle) | `workers.dev` | ~10% |
| Effect app with Workflows, D1, R2 (larger bundle) | Custom Domain | 21–24% |

In the larger app, the rate grows with concurrency: 0.5% at 1, 3.5% at 5, 10–12% at 20, 23.5% at 50.
Identity tokens (`cf-access-token` from `cloudflared access token`) are affected the same way as
service tokens.

Sample rays (2026-11-30, about 17:58 UTC, ATL), every one with `Cf-Access-Jwt-Assertion` present
and `ctx.access` undefined: `a62bbcd8391a0f57`, `a62bbcd8ed914987`, `a62bbcd8ccfff2ac` (`workers.dev`),
`a62bbce45bc9d3be`, `a62bbce46d220ce2`, `a62bbce50c8e1bdc` (Custom Domain).

### Steps

```sh
npm install
npx wrangler deploy                                   # workers.dev URL, or add a Custom Domain
CLOUDFLARE_API_TOKEN=… CLOUDFLARE_ACCOUNT_ID=… WORKER_HOSTNAME=<the Worker's hostname> \
  ./scripts/setup-access.sh                           # service token + Access application; writes .env
WORKER_URL=https://<the Worker's hostname>/ ./scripts/compare.sh   # control, then repro, each settled
./scripts/teardown-access.sh                          # removes the Access application and token
```

## What it is not

Each was ruled out with a probe or a variant:

- **Reading too late:** reading `ctx.access` on the very first line of `fetch`, synchronously,
  already returns `undefined` for the affected requests.
- **Another request's context:** `console.log` lines written at the read are attributed to the
  request's own invocation in Workers Logs (`$metadata.rayId` matches), and with two different
  callers interleaved no request was ever answered as the other caller.
- **A reused `ExecutionContext`:** each affected request's `ctx` was fresh (tagged on entry, never
  seen before).
- **Hostname or entrypoint style:** happens on `workers.dev` and Custom Domains, and with module
  syntax and `WorkerEntrypoint` classes.
- **Application code:** the repro has none; in the affected app, disabling all telemetry export
  did not change the rate.

Separately, for roughly the first minute after any deployment, even the control Worker loses
`ctx.access` on up to ~20% of requests, decaying to zero. That is why `compare.sh` waits before
measuring.

## Why this matters

`ctx.access` is the documented way for a Worker to learn who Access admitted ("no extra
configuration or JWT parsing is required"). A Worker that trusts it refuses legitimate requests,
answering 401 to users Access just signed in. Validating `Cf-Access-Jwt-Assertion` directly works
around it, since the header is present on every affected request.

workerd builds `ctx.access` from the current `IoContext`'s `AccessInfo`
(`ExecutionContext::getAccess` in `src/workerd/api/global-scope.c++`), so the affected requests
appear to reach the isolate without `AccessInfo` attached, more often when the isolate is still
starting.

## Environment

- Compatibility date `2026-11-15` (also seen with `2026-10-15` + `nodejs_compat`).
- Self-hosted (hostname-based) Access application, service-token and identity-token callers.
- Clients in the US (colo ATL), Node `fetch` over HTTP/1.1.
