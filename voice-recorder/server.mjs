// Receives what people send from the recorder page: who they are, then each clip. Only the fields
// below are stored, always privately; the sender's IP address and browser details are never kept.
import {agreement, lines, retired} from './public/lines.js';
import {isEmail, xHandle} from './public/person.js';

export const maxAudioBytes = 4_000_000; // 30 s at 48 kHz is 2.9 MB; the function limit is about 4.5 MB.
const session = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const kinds = new Map([...lines, ...retired].map(line => [line.id, line.kind]));
const tidy = (value, limit) => typeof value === 'string' ? [...value.normalize('NFC').replace(/[\u0000-\u001f\u007f]/g, ' ').trim()].slice(0, limit).join('') : '';
const answer = (status, body) => Response.json(body, {status, headers:{'Cache-Control':'no-store'}});
const isWav = bytes => bytes.length > 44 && Buffer.from(bytes.subarray(0, 4)).toString('latin1') === 'RIFF' && Buffer.from(bytes.subarray(8, 12)).toString('latin1') === 'WAVE';

export async function handleRecording(request, {save, now = () => new Date()}) {
  if (request.method !== 'POST') return answer(405, {error:'method'});
  const [id, clip] = new URL(request.url).pathname.split('/').slice(-2);
  if (!session.test(id) || clip !== 'person' && !kinds.has(clip)) return answer(404, {error:'clip'});
  // Nothing is stored without the agreement shown on the first screen.
  if (request.headers.get('x-agreement') !== agreement) return answer(403, {error:'agreement'});
  if (Number(request.headers.get('content-length')) > maxAudioBytes) return answer(413, {error:'size'});
  // Neither type can be posted from another website without a CORS check, which is never granted.
  const type = (request.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
  const details = {agreement, received:now().toISOString()};
  let key, body;
  if (type === 'audio/wav' && kinds.has(clip)) {
    body = new Uint8Array(await request.arrayBuffer());
    if (body.length > maxAudioBytes) return answer(413, {error:'size'});
    if (!isWav(body)) return answer(400, {error:'audio'});
    key = `${id}/${clip}.wav`;
  } else if (type === 'application/json' && (clip === 'person' || kinds.get(clip) === 'own')) {
    let input;
    try { input = await request.json(); } catch { return answer(400, {error:'json'}); }
    if (clip === 'person') {
      const name = tidy(input?.name, 80), email = tidy(input?.email, 254), x = xHandle(tidy(input?.x, 60));
      if (!name || !isEmail(email) || x === null) return answer(400, {error:'person'});
      key = `${id}/person.json`; body = new TextEncoder().encode(JSON.stringify({name, email, ...(x && {x})}));
    } else {
      const said = tidy(input?.said, 300);
      if (!said) return answer(400, {error:'text'});
      key = `${id}/${clip}.txt`; body = new TextEncoder().encode(said);
    }
  } else return answer(415, {error:'type'});
  try { await save(key, body, details); } catch { return answer(503, {error:'storage'}); }
  return answer(200, {ok:true});
}
