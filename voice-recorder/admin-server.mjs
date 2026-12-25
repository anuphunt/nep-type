// The private page for listening to what people sent. Everything here needs the passcode, which
// lives only in the site's environment settings, never in this public repository.
import {createHmac, timingSafeEqual} from 'node:crypto';
import {lines, retired} from './public/lines.js';

export const maxWrong = 10; // Wrong passcodes a day, from everyone together. A short passcode needs this.
const hours = 12, cookie = 'recorder-admin';
const clips = new Set([...lines, ...retired].map(line => line.id)), session = /^[0-9a-f-]{36}$/;
const answer = (status, body, headers = {}) => Response.json(body, {status, headers:{'Cache-Control':'private, no-store', ...headers}});
const sign = (secret, text) => createHmac('sha256', secret).update(text).digest('base64url');
const same = (secret, a, b) => timingSafeEqual(Buffer.from(sign(secret, a)), Buffer.from(sign(secret, b)));

function signedIn(request, secret, now) {
  const value = (request.headers.get('cookie') || '').split(/;\s*/).find(part => part.startsWith(cookie + '='))?.slice(cookie.length + 1);
  const [until, signature = ''] = (value || '').split('.');
  return /^\d+$/.test(until) && Number(until) > now && same(secret, signature, sign(secret, until));
}
async function signIn(request, {passcode, secret, tries, now}) {
  if (!/^application\/json\b/i.test(request.headers.get('content-type') || '')) return answer(415, {error:'type'});
  let given;
  try { given = (await request.json())?.passcode; } catch { return answer(400, {error:'json'}); }
  if (typeof given !== 'string' || !given || given.length > 200) return answer(400, {error:'passcode'});
  // Take one of today's tries before looking at the passcode, so many guesses at once cannot get past the limit.
  const day = new Date(now).toISOString().slice(0, 10);
  let taken;
  for (let i = 0; i < maxWrong && !taken; i++) if (await tries.take(`${day}/${i}`)) taken = `${day}/${i}`;
  if (!taken) return answer(429, {error:'locked'});
  if (!same(secret, given, passcode)) return answer(401, {error:'passcode'});
  await tries.giveBack(taken);
  const until = String(now + hours * 3_600_000), secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
  return answer(200, {ok:true}, {'Set-Cookie':`${cookie}=${until}.${sign(secret, until)}; Path=/api/admin; Max-Age=${hours * 3600}; HttpOnly; SameSite=Strict${secure}`});
}
async function people({list, read}) {
  const found = new Map();
  for (const key of await list()) {
    const [id, file] = key.split('/');
    if (!session.test(id) || !file) continue;
    if (!found.has(id)) found.set(id, {id, clips:[], notes:[]});
    const [, clip, type] = file.match(/^(.+)\.(wav|txt)$/) || [];
    if (clips.has(clip)) found.get(id)[type === 'wav' ? 'clips' : 'notes'].push(clip);
  }
  const text = async key => { const file = await read(key); return file && {text:new TextDecoder().decode(file.bytes), received:file.details?.received}; };
  return Promise.all([...found.values()].map(async ({id, clips, notes}) => {
    const who = await text(`${id}/person.json`), {name = '', email = '', x = ''} = who ? JSON.parse(who.text) : {};
    const said = Object.fromEntries(await Promise.all(notes.map(async clip => [clip, (await text(`${id}/${clip}.txt`))?.text || ''])));
    return {id, name, email, x, clips, said, received:who?.received || ''};
  })).then(all => all.sort((a, b) => b.received.localeCompare(a.received)));
}
function audio(request, bytes) {
  const headers = {'Content-Type':'audio/wav', 'Cache-Control':'private, no-store', 'Accept-Ranges':'bytes'}, size = bytes.length;
  // Safari only plays audio from a server that can send part of a file.
  const [, from, to] = request.headers.get('range')?.match(/^bytes=(\d+)-(\d*)$/) || [];
  if (from === undefined) return new Response(bytes, {headers});
  const start = Number(from), end = Math.min(to ? Number(to) : size - 1, size - 1);
  if (start > end) return new Response(null, {status:416, headers:{'Content-Range':`bytes */${size}`}});
  return new Response(bytes.subarray(start, end + 1), {status:206, headers:{...headers, 'Content-Range':`bytes ${start}-${end}/${size}`}});
}

export async function handleAdmin(request, {passcode, secret, store, tries, now = Date.now()}) {
  if (!passcode || !secret) return answer(503, {error:'setup'});
  const parts = new URL(request.url).pathname.split('/').slice(3);
  if (parts[0] === 'sign-in') return request.method === 'POST' ? signIn(request, {passcode, secret, tries, now}) : answer(405, {error:'method'});
  if (request.method !== 'GET') return answer(405, {error:'method'});
  if (!signedIn(request, secret, now)) return answer(401, {error:'sign-in'});
  if (parts[0] === 'people') return answer(200, {people:await people(store)});
  if (parts[0] === 'clip' && session.test(parts[1]) && clips.has(parts[2])) {
    const file = await store.read(`${parts[1]}/${parts[2]}.wav`);
    if (file) return audio(request, file.bytes);
  }
  return answer(404, {error:'not found'});
}
