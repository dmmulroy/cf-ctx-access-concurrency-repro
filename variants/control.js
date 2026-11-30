// Control: identical to src/worker.js without the startup work. Under the same load it reads
// ctx.access on every request.
export default {
  async fetch(request, env, ctx) {
    const access = ctx.access;
    return Response.json(
      {
        ctxAccess: access !== undefined,
        aud: access?.aud ?? null,
        jwtAssertionHeader: request.headers.has("cf-access-jwt-assertion"),
        ray: request.headers.get("cf-ray"),
      },
      { status: access === undefined ? 401 : 200 },
    );
  },
};
