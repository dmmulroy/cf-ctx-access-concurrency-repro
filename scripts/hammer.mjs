// node scripts/hammer.mjs <url> [requests=300] [concurrency=20]
//
// Sends service-token requests through Cloudflare Access to the Worker and counts how many arrive
// with Access's JWT but without `ctx.access`. Credentials come from the environment:
// ACCESS_CLIENT_ID and ACCESS_CLIENT_SECRET (an Access service token the application allows).
const [url, requests = "300", concurrency = "20"] = process.argv.slice(2);
if (!url || !process.env.ACCESS_CLIENT_ID || !process.env.ACCESS_CLIENT_SECRET) {
  console.error("Usage: ACCESS_CLIENT_ID=… ACCESS_CLIENT_SECRET=… node scripts/hammer.mjs <url> [requests] [concurrency]");
  process.exit(2);
}
const headers = {
  "cf-access-client-id": process.env.ACCESS_CLIENT_ID,
  "cf-access-client-secret": process.env.ACCESS_CLIENT_SECRET,
};
let next = 0;
const tally = { withAccess: 0, jwtButNoCtxAccess: 0, other: 0 };
const missingRays = [];
const worker = async () => {
  while (next < Number(requests)) {
    next++;
    const response = await fetch(url, { headers, redirect: "manual" });
    const body = response.headers.get("content-type")?.includes("json") ? await response.json() : await response.text();
    if (response.status === 200 && body.ctxAccess) tally.withAccess++;
    else if (response.status === 401 && body.jwtAssertionHeader && !body.ctxAccess) {
      tally.jwtButNoCtxAccess++;
      missingRays.push(body.ray);
    } else tally.other++;
  }
};
await Promise.all(Array.from({ length: Number(concurrency) }, worker));
console.log(JSON.stringify({ url, requests: Number(requests), concurrency: Number(concurrency), ...tally, missingRaysSample: missingRays.slice(0, 10) }, null, 2));
process.exit(tally.jwtButNoCtxAccess > 0 ? 1 : 0);
