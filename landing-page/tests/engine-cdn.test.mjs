import test from 'node:test';
import assert from 'node:assert/strict';
import {cdnSettings, engineConfig, signS3Request, uploadEngine, pruneEngine, pruneExceptLive, immutableCache} from '../engine-cdn.mjs';

const facts = {assetPath: '/engine/abc', wasmSha256: 'abc', wasmBytes: 10, compressedSha256: 'def', compressedBytes: 4, dictionaryId: 'dict-1'};
const env = {ENGINE_CDN_BASE: 'https://engine.neptype.com/', R2_ACCOUNT_ID: 'acct', R2_ACCESS_KEY_ID: 'key', R2_SECRET_ACCESS_KEY: 'secret', R2_BUCKET: 'neptype-engine'};

test('engine files stay same-origin without ENGINE_CDN_BASE', () => {
  assert.equal(cdnSettings({}), null);
  const config = engineConfig(facts);
  assert.equal(config.wasm, '/engine/abc/neptype_engine_bg.wasm');
  assert.equal(config.compressed, '/engine/abc/neptype_engine_bg.wasm.bin');
  assert.equal(config.module, '/engine/abc/neptype_engine.js');
});

test('engine-config.json points the wasm files at ENGINE_CDN_BASE but keeps the module local', () => {
  const settings = cdnSettings(env);
  const config = engineConfig({...facts, cdnBase: settings.base});
  assert.equal(config.wasm, 'https://engine.neptype.com/engine/abc/neptype_engine_bg.wasm');
  assert.equal(config.compressed, 'https://engine.neptype.com/engine/abc/neptype_engine_bg.wasm.bin');
  assert.equal(config.module, '/engine/abc/neptype_engine.js');
  assert.equal(config.compressedSha256, 'def');
  assert.equal(config.dictionaryId, 'dict-1');
});

test('a half-configured CDN fails the build', () => {
  assert.throws(() => cdnSettings({...env, R2_SECRET_ACCESS_KEY: ''}), /R2_SECRET_ACCESS_KEY is missing/);
  assert.throws(() => cdnSettings({...env, ENGINE_CDN_BASE: 'http://engine.neptype.com'}), /https/);
});

test('request signing matches the AWS Signature V4 GET Object example', () => {
  const headers = signS3Request({
    method: 'GET', url: 'https://examplebucket.s3.amazonaws.com/test.txt', headers: {range: 'bytes=0-9'},
    payloadHash: 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    accessKeyId: 'AKIAIOSFODNN7EXAMPLE', secretAccessKey: 'wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY',
    region: 'us-east-1', date: new Date('2013-05-24T00:00:00Z'),
  });
  assert.equal(headers.authorization, 'AWS4-HMAC-SHA256 Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41');
  assert.equal(headers.host, undefined);
});

function fakeR2(existing = {}) {
  const calls = [];
  const fetchImpl = async (url, init) => {
    calls.push({url, ...init});
    if (init.method === 'HEAD') return existing[url] ? new Response(null, {status: 200, headers: {'content-length': String(existing[url])}}) : new Response(null, {status: 404});
    return new Response('', {status: 200});
  };
  return {calls, fetchImpl};
}

test('uploads both engine files to R2 with immutable caching', async () => {
  const r2 = fakeR2();
  await uploadEngine({settings: cdnSettings(env), assetPath: '/engine/abc', wasm: Buffer.from('wasm-bytes'), compressed: Buffer.from('gzip'), fetchImpl: r2.fetchImpl, log: () => {}});
  const puts = r2.calls.filter(call => call.method === 'PUT');
  assert.deepEqual(puts.map(call => call.url), [
    'https://acct.r2.cloudflarestorage.com/neptype-engine/engine/abc/neptype_engine_bg.wasm',
    'https://acct.r2.cloudflarestorage.com/neptype-engine/engine/abc/neptype_engine_bg.wasm.bin',
  ]);
  assert.equal(puts[0].headers['content-type'], 'application/wasm');
  assert.equal(puts[1].headers['content-type'], 'application/octet-stream');
  assert.equal(puts[0].headers['cache-control'], immutableCache);
  assert.match(puts[0].headers.authorization, /^AWS4-HMAC-SHA256 Credential=key\/\d{8}\/auto\/s3\/aws4_request/);
});

test('skips files already in R2 and fails loudly on upload errors', async () => {
  const base = 'https://acct.r2.cloudflarestorage.com/neptype-engine/engine/abc/';
  const r2 = fakeR2({[base + 'neptype_engine_bg.wasm']: 10, [base + 'neptype_engine_bg.wasm.bin']: 4});
  await uploadEngine({settings: cdnSettings(env), assetPath: '/engine/abc', wasm: Buffer.from('wasm-bytes'), compressed: Buffer.from('gzip'), fetchImpl: r2.fetchImpl, log: () => {}});
  assert.equal(r2.calls.filter(call => call.method === 'PUT').length, 0);

  const failing = async (url, init) => init.method === 'HEAD' ? new Response(null, {status: 404}) : new Response('AccessDenied', {status: 403});
  await assert.rejects(uploadEngine({settings: cdnSettings(env), assetPath: '/engine/abc', wasm: Buffer.from('x'), compressed: Buffer.from('y'), fetchImpl: failing, log: () => {}}), /HTTP 403/);
});

test('production pruning deletes only old versions and never the live one', async () => {
  const day = 86400000, now = new Date('2026-12-20T00:00:00Z');
  const old = 'a'.repeat(64), live = 'b'.repeat(64), recent = 'c'.repeat(64);
  const entry = (sha, file, age) => `<Contents><Key>engine/${sha}/${file}</Key><LastModified>${new Date(now - age * day).toISOString()}</LastModified></Contents>`;
  const page1 = `<ListBucketResult><IsTruncated>true</IsTruncated><NextContinuationToken>t/1+=</NextContinuationToken>${entry(old, 'neptype_engine_bg.wasm', 20)}${entry(old, 'neptype_engine_bg.wasm.bin', 20)}</ListBucketResult>`;
  const page2 = `<ListBucketResult><IsTruncated>false</IsTruncated>${entry(live, 'neptype_engine_bg.wasm', 30)}${entry(live, 'neptype_engine_bg.wasm.bin', 30)}${entry(recent, 'neptype_engine_bg.wasm.bin', 2)}</ListBucketResult>`;
  const calls = [];
  const fetchImpl = async (url, init = {}) => {
    calls.push({url, method: init.method ?? 'GET'});
    if ((init.method ?? 'GET') === 'GET') return new Response(url.includes('continuation-token') ? page2 : page1);
    return new Response(null, {status: 204});
  };
  const deleted = await pruneEngine({settings: cdnSettings(env), currentAssetPath: `/engine/${live}`, now, fetchImpl, log: () => {}});
  assert.deepEqual(deleted, [`engine/${old}/neptype_engine_bg.wasm`, `engine/${old}/neptype_engine_bg.wasm.bin`]);
  assert.ok(calls.some(call => call.url.includes('continuation-token=t%2F1%2B%3D')));
  assert.equal(calls.filter(call => call.method === 'DELETE').length, 2);
});

test('pruning also keeps the engine pinned by runtime-source.json', async () => {
  const day = 86400000, now = new Date('2026-12-20T00:00:00Z');
  const pinned = 'd'.repeat(64), live = 'e'.repeat(64);
  const entry = (sha, age) => `<Contents><Key>engine/${sha}/neptype_engine_bg.wasm.bin</Key><LastModified>${new Date(now - age * day).toISOString()}</LastModified></Contents>`;
  const fetchImpl = async (url, init = {}) => (init.method ?? 'GET') === 'GET'
    ? new Response(`<ListBucketResult><IsTruncated>false</IsTruncated>${entry(pinned, 40)}${entry(live, 1)}</ListBucketResult>`)
    : new Response(null, {status: 204});
  const deleted = await pruneEngine({settings: cdnSettings(env), currentAssetPath: `/engine/${live}`, keepAssetPaths: [`/engine/${pinned}`], now, fetchImpl, log: () => {}});
  assert.deepEqual(deleted, []);
});

// A bucket holding only engines older than the cutoff, plus a live site answering engine-config.json.
function siteAndBucket(shas, liveConfig) {
  const calls = [];
  const fetchImpl = async (url, init = {}) => {
    const method = init.method ?? 'GET';
    calls.push({url, method});
    if (url === 'https://neptype.com/engine-config.json') return liveConfig();
    if (method === 'DELETE') return new Response(null, {status: 204});
    return new Response(`<ListBucketResult><IsTruncated>false</IsTruncated>${shas.map(sha => `<Contents><Key>engine/${sha}/neptype_engine_bg.wasm.bin</Key><LastModified>2026-11-01T00:00:00Z</LastModified></Contents>`).join('')}</ListBucketResult>`);
  };
  return {calls, fetchImpl};
}
const [liveSha, nextSha, pinnedSha, oldSha] = ['1', '2', '3', '4'].map(digit => digit.repeat(64));
const pruneOptions = {origin: 'https://neptype.com', settings: cdnSettings(env), currentAssetPath: `/engine/${nextSha}`, keepAssetPaths: [`/engine/${pinnedSha}`], now: new Date('2026-12-20T00:00:00Z'), log: () => {}};

test('a production build keeps the engine the live site still uses, however old it is', async () => {
  const config = engineConfig({...facts, assetPath: `/engine/${liveSha}`, cdnBase: 'https://engine.neptype.com'});
  const {fetchImpl} = siteAndBucket([liveSha, nextSha, pinnedSha, oldSha], () => Response.json(config));
  assert.deepEqual(await pruneExceptLive({...pruneOptions, fetchImpl}), [`engine/${oldSha}/neptype_engine_bg.wasm.bin`]);
});

test('nothing is deleted when the live engine version cannot be read', async () => {
  const mixed = {wasm: `https://engine.neptype.com/engine/${liveSha}/a`, compressed: `https://engine.neptype.com/engine/${oldSha}/b`};
  const answers = {
    'network error': () => { throw Error('offline'); },
    'HTTP error': () => new Response('down', {status: 503}),
    'not JSON': () => new Response('<html></html>'),
    'null config': () => Response.json(null),
    'no engine version': () => Response.json({}),
    'two different versions': () => Response.json(mixed),
  };
  for (const [name, answer] of Object.entries(answers)) {
    const {calls, fetchImpl} = siteAndBucket([liveSha, oldSha], answer);
    assert.deepEqual(await pruneExceptLive({...pruneOptions, fetchImpl}), [], name);
    assert.ok(!calls.some(call => call.method === 'DELETE'), name);
  }
});
