// The repro: a Worker with no dependencies whose script takes real CPU time to evaluate, as a
// large bundle does. `ctx.access` is read on the first line of `fetch`. Under concurrent requests
// through Access, a few percent arrive with Access's JWT header but `ctx.access === undefined`.
// variants/control.js is the same Worker without the startup work; it never loses ctx.access.
//
// (Date.now() does not advance during synchronous execution on Workers, so the work is a fixed
// iteration count rather than a duration.)
let spin = 0;
for (let i = 0; i < 80_000_000; i++) spin = (spin + i * 31) % 1_000_003;

export default {
  async fetch(request, env, ctx) {
    const access = ctx.access;
    return Response.json(
      {
        ctxAccess: access !== undefined,
        aud: access?.aud ?? null,
        jwtAssertionHeader: request.headers.has("cf-access-jwt-assertion"),
        ray: request.headers.get("cf-ray"),
        spin,
      },
      { status: access === undefined ? 401 : 200 },
    );
  },
};
