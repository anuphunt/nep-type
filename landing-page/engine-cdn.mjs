// Serves the large engine files from Cloudflare R2 so they don't count against Netlify bandwidth (issue 17).
// With ENGINE_CDN_BASE unset (local builds, tests), the files stay same-origin as before.
import {createHash, createHmac} from 'node:crypto';

export const engineFiles = {
  wasm: {name: 'neptype_engine_bg.wasm', type: 'application/wasm'},
  compressed: {name: 'neptype_engine_bg.wasm.bin', type: 'application/octet-stream'},
};
export const immutableCache = 'public, max-age=31536000, immutable';

const trimSlash = value => value.replace(/\/+$/, '');

// Settings come from the environment; returns null when the CDN is off, throws when it is half set up.
export function cdnSettings(env = process.env) {
  const base = env.ENGINE_CDN_BASE?.trim();
  if (!base) return null;
  if (!/^https:\/\/[^/]+/.test(base)) throw Error('ENGINE_CDN_BASE must be an https:// URL');
  const missing = ['R2_ACCOUNT_ID', 'R2_ACCESS_KEY_ID', 'R2_SECRET_ACCESS_KEY', 'R2_BUCKET'].filter(key => !env[key]?.trim());
  if (missing.length) throw Error(`ENGINE_CDN_BASE is set but ${missing.join(', ')} ${missing.length > 1 ? 'are' : 'is'} missing`);
  return {
    base: trimSlash(base),
    accountId: env.R2_ACCOUNT_ID.trim(),
    accessKeyId: env.R2_ACCESS_KEY_ID.trim(),
    secretAccessKey: env.R2_SECRET_ACCESS_KEY.trim(),
    bucket: env.R2_BUCKET.trim(),
  };
}

// The worker imports neptype_engine.js as a module, so it always stays on the site's own origin.
export function engineConfig({assetPath, cdnBase, wasmSha256, wasmBytes, compressedSha256, compressedBytes, dictionaryId}) {
  const fileBase = (cdnBase ? trimSlash(cdnBase) : '') + assetPath;
  return {
    module: `${assetPath}/neptype_engine.js`,
    wasm: `${fileBase}/${engineFiles.wasm.name}`,
    compressed: `${fileBase}/${engineFiles.compressed.name}`,
    wasmSha256, wasmBytes, compressedBytes, compressedSha256, dictionaryId,
  };
}

const sha256 = data => createHash('sha256').update(data).digest('hex');
const hmac = (key, data) => createHmac('sha256', key).update(data).digest();
const encodeKey = key => key.split('/').map(encodeURIComponent).join('/');

// AWS Signature Version 4 for one S3 request. R2 uses region "auto" and service "s3".
export function signS3Request({method, url, headers = {}, payloadHash, accessKeyId, secretAccessKey, region = 'auto', date = new Date()}) {
  const target = new URL(url);
  const amzDate = date.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
  const day = amzDate.slice(0, 8);
  const all = {...headers, host: target.host, 'x-amz-content-sha256': payloadHash, 'x-amz-date': amzDate};
  const names = Object.keys(all).map(name => name.toLowerCase()).sort();
  const lower = Object.fromEntries(Object.entries(all).map(([name, value]) => [name.toLowerCase(), String(value).trim()]));
  const signedHeaders = names.join(';');
  const query = [...target.searchParams].map(([k, v]) => `${rfc3986(k)}=${rfc3986(v)}`).sort().join('&');
  const canonical = [method, target.pathname, query, names.map(name => `${name}:${lower[name]}\n`).join(''), signedHeaders, payloadHash].join('\n');
  const scope = `${day}/${region}/s3/aws4_request`;
  const stringToSign = ['AWS4-HMAC-SHA256', amzDate, scope, sha256(canonical)].join('\n');
  const signingKey = hmac(hmac(hmac(hmac(`AWS4${secretAccessKey}`, day), region), 's3'), 'aws4_request');
  const signature = createHmac('sha256', signingKey).update(stringToSign).digest('hex');
  const {host: _host, ...sent} = lower;
  return {...sent, authorization: `AWS4-HMAC-SHA256 Credential=${accessKeyId}/${scope}, SignedHeaders=${signedHeaders}, Signature=${signature}`};
}

// Uploads one content-addressed object unless an object of the same size is already there.
export async function uploadObject({settings, key, body, contentType, fetchImpl = fetch, log = console.log}) {
  const url = `${bucketUrl(settings)}/${encodeKey(key)}`;
  const credentials = {accessKeyId: settings.accessKeyId, secretAccessKey: settings.secretAccessKey};
  const emptyHash = sha256('');
  const head = await fetchImpl(url, {method: 'HEAD', headers: signS3Request({method: 'HEAD', url, payloadHash: emptyHash, ...credentials})});
  if (head.ok && Number(head.headers.get('content-length')) === body.length) {
    log(`engine CDN: ${key} already uploaded`);
    return 'exists';
  }
  if (!head.ok && head.status !== 404) throw Error(`engine CDN: checking ${key} failed with HTTP ${head.status}`);
  const headers = {'content-type': contentType, 'cache-control': immutableCache};
  const put = await fetchImpl(url, {method: 'PUT', body, headers: signS3Request({method: 'PUT', url, headers, payloadHash: sha256(body), ...credentials})});
  if (!put.ok) throw Error(`engine CDN: uploading ${key} failed with HTTP ${put.status}: ${(await put.text()).slice(0, 300)}`);
  log(`engine CDN: uploaded ${key} (${body.length} bytes)`);
  return 'uploaded';
}

export async function uploadEngine({settings, assetPath, wasm, compressed, fetchImpl, log}) {
  const prefix = assetPath.replace(/^\/+/, '');
  for (const [file, body] of [[engineFiles.wasm, wasm], [engineFiles.compressed, compressed]]) {
    await uploadObject({settings, key: `${prefix}/${file.name}`, body, contentType: file.type, fetchImpl, log});
  }
}

const bucketUrl = settings => `https://${settings.accountId}.r2.cloudflarestorage.com/${encodeURIComponent(settings.bucket)}`;
const rfc3986 = value => encodeURIComponent(value).replace(/[!'()*]/g, c => '%' + c.charCodeAt(0).toString(16).toUpperCase());

// Lists every object under engine/ (ListObjectsV2, 1000 keys per page).
export async function listEngineObjects({settings, fetchImpl = fetch}) {
  const credentials = {accessKeyId: settings.accessKeyId, secretAccessKey: settings.secretAccessKey};
  const objects = [];
  let token;
  do {
    const params = {'list-type': '2', prefix: 'engine/', ...(token ? {'continuation-token': token} : {})};
    const query = Object.keys(params).sort().map(key => `${rfc3986(key)}=${rfc3986(params[key])}`).join('&');
    const url = `${bucketUrl(settings)}?${query}`;
    const response = await fetchImpl(url, {headers: signS3Request({method: 'GET', url, payloadHash: sha256(''), ...credentials})});
    if (!response.ok) throw Error(`engine CDN: listing failed with HTTP ${response.status}`);
    const xml = await response.text();
    for (const [, body] of xml.matchAll(/<Contents>([\s\S]*?)<\/Contents>/g)) {
      const key = body.match(/<Key>([^<]+)<\/Key>/)?.[1];
      const modified = body.match(/<LastModified>([^<]+)<\/LastModified>/)?.[1];
      if (key) objects.push({key: key.replace(/&amp;/g, '&'), modified: new Date(modified)});
    }
    token = /<IsTruncated>true<\/IsTruncated>/.test(xml) ? xml.match(/<NextContinuationToken>([^<]+)<\/NextContinuationToken>/)?.[1] : undefined;
  } while (token);
  return objects;
}

// Asks the live site which engine it uses. Returns null when that can't be read for certain.
export async function liveEnginePath({origin, fetchImpl = fetch, log = console.log}) {
  try {
    const response = await fetchImpl(`${origin}/engine-config.json`, {headers: {'cache-control': 'no-cache'}, signal: AbortSignal.timeout(15000)});
    if (!response.ok) throw Error(`HTTP ${response.status}`);
    const config = await response.json();
    const paths = new Set([config.wasm, config.compressed].map(url => String(url).match(/\/engine\/[0-9a-f]{64}(?=\/)/)?.[0]));
    const [livePath] = paths;
    if (paths.size !== 1 || !livePath) throw Error('no engine version in engine-config.json');
    return livePath;
  } catch (error) {
    log(`engine CDN: could not read the live engine version (${error.message})`);
    return null;
  }
}

// Pruning runs before the new deploy is published, so visitors still depend on the engine the live
// site uses now, and keep depending on it if this build fails or is cancelled. Skip the cleanup when
// that version is unknown: extra files cost little, a missing engine takes the typing pad down.
export async function pruneExceptLive({origin, keepAssetPaths = [], fetchImpl = fetch, log = console.log, ...options}) {
  const livePath = await liveEnginePath({origin, fetchImpl, log});
  if (!livePath) {
    log('engine CDN: skipped deleting old engines');
    return [];
  }
  return pruneEngine({...options, keepAssetPaths: [...keepAssetPaths, livePath], fetchImpl, log});
}

// Deletes engine versions last uploaded more than keepDays ago, never the version being deployed
// or any in keepAssetPaths (the version engine/data/runtime-source.json pins for clean checkouts).
// Age-based R2 lifecycle rules can't do this safely: they would also delete a live engine that
// simply hasn't changed in a while. Recent versions stay so visitors mid-load on an older deploy
// (and deploy previews) keep working.
export async function pruneEngine({settings, currentAssetPath, keepAssetPaths = [], keepDays = 7, now = new Date(), fetchImpl = fetch, log = console.log}) {
  const keep = new Set([currentAssetPath, ...keepAssetPaths].map(assetPath => assetPath.replace(/^\/+/, '') + '/'));
  const cutoff = now.getTime() - keepDays * 86400000;
  const versions = new Map();
  for (const object of await listEngineObjects({settings, fetchImpl})) {
    const version = object.key.match(/^engine\/[^/]+\//)?.[0];
    if (!version) continue;
    const entry = versions.get(version) ?? {newest: 0, keys: []};
    entry.newest = Math.max(entry.newest, object.modified.getTime());
    entry.keys.push(object.key);
    versions.set(version, entry);
  }
  const credentials = {accessKeyId: settings.accessKeyId, secretAccessKey: settings.secretAccessKey};
  const deleted = [];
  for (const [version, {newest, keys}] of versions) {
    if (keep.has(version) || newest >= cutoff) continue;
    for (const key of keys) {
      const url = `${bucketUrl(settings)}/${encodeKey(key)}`;
      const response = await fetchImpl(url, {method: 'DELETE', headers: signS3Request({method: 'DELETE', url, payloadHash: sha256(''), ...credentials})});
      if (!response.ok && response.status !== 404) throw Error(`engine CDN: deleting ${key} failed with HTTP ${response.status}`);
      deleted.push(key);
    }
  }
  log(`engine CDN: kept ${versions.size - new Set(deleted.map(key => key.match(/^engine\/[^/]+\//)[0])).size} version(s), deleted ${deleted.length} old object(s)`);
  return deleted;
}
