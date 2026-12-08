// Cloudflare Worker that serves the web engine from the R2 bucket (issue 17).
// Deployed on workers.dev because neptype.com's DNS has to stay on Netlify.
// Bindings: ENGINE (R2 bucket "neptype-engine"). Free plan: 100K requests/day, no egress fees.
const allowedOrigin = origin =>
  /^https:\/\/(www\.)?neptype\.com$/.test(origin) ||
  /^https:\/\/([a-z0-9-]+--)?neptype-app\.netlify\.app$/.test(origin) ||
  /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);

// Only content-addressed engine files are served; nothing else in the bucket is reachable.
const enginePath = /^\/engine\/[0-9a-f]{64}\/neptype_engine_bg\.wasm(\.bin)?$/;

function corsHeaders(request) {
  const origin = request.headers.get('Origin');
  const headers = new Headers({Vary: 'Origin'});
  if (origin && allowedOrigin(origin)) {
    headers.set('Access-Control-Allow-Origin', origin);
    headers.set('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS');
    headers.set('Access-Control-Expose-Headers', 'Content-Length, ETag');
    headers.set('Access-Control-Max-Age', '86400');
  }
  return headers;
}

export default {
  async fetch(request, env) {
    const headers = corsHeaders(request);
    if (request.method === 'OPTIONS') return new Response(null, {status: 204, headers});
    if (request.method !== 'GET' && request.method !== 'HEAD') return new Response('Method not allowed', {status: 405, headers});
    const {pathname} = new URL(request.url);
    if (!enginePath.test(pathname)) return new Response('Not found', {status: 404, headers});
    const object = await env.ENGINE.get(pathname.slice(1), {onlyIf: request.headers});
    if (!object) return new Response('Not found', {status: 404, headers});
    object.writeHttpMetadata(headers);
    headers.set('ETag', object.httpEtag);
    if (!headers.has('Cache-Control')) headers.set('Cache-Control', 'public, max-age=31536000, immutable');
    // onlyIf matched an If-None-Match: the browser already has this exact file.
    if (!('body' in object) || !object.body) return new Response(null, {status: 304, headers});
    headers.set('Content-Length', String(object.size));
    return new Response(request.method === 'HEAD' ? null : object.body, {headers});
  },
};
