// Receives the voice recordings people make on the recorder page. Each clip is stored with only the fields
// below; the sender's IP address and browser details are never kept.
import {agreement, lines} from './public/lines.js';

export const maxAudioBytes = 4_000_000; // 30 s at 48 kHz is 2.9 MB; the function limit is about 4.5 MB.
const session = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const kinds = new Map(lines.map(line => [line.id, line.kind]));
const answer = (status, body) => Response.json(body, {status, headers:{'Cache-Control':'no-store'}});
const isWav = bytes => bytes.length > 44 && Buffer.from(bytes.subarray(0, 4)).toString('latin1') === 'RIFF' && Buffer.from(bytes.subarray(8, 12)).toString('latin1') === 'WAVE';

export async function handleRecording(request, {save, now = () => new Date()}) {
  if (request.method !== 'POST') return answer(405, {error:'method'});
  const [id, clip] = new URL(request.url).pathname.split('/').slice(-2);
  if (!session.test(id) || !kinds.has(clip)) return answer(404, {error:'clip'});
  // Nothing is stored without the agreement shown on the first screen.
  if (request.headers.get('x-agreement') !== agreement) return answer(403, {error:'agreement'});
  if (Number(request.headers.get('content-length')) > maxAudioBytes) return answer(413, {error:'size'});
  // Neither type can be posted from another website without a CORS check, which is never granted.
  const type = (request.headers.get('content-type') || '').split(';')[0].trim().toLowerCase();
  const details = {agreement, received:now().toISOString()};
  let key, body;
  if (type === 'audio/wav') {
    body = new Uint8Array(await request.arrayBuffer());
    if (body.length > maxAudioBytes) return answer(413, {error:'size'});
    if (!isWav(body)) return answer(400, {error:'audio'});
    key = `${id}/${clip}.wav`;
  } else if (type === 'application/json' && kinds.get(clip) === 'own') {
    let said;
    try { ({said} = await request.json()); } catch { return answer(400, {error:'json'}); }
    if (typeof said !== 'string') return answer(400, {error:'text'});
    said = [...said.normalize('NFC').replace(/[\u0000-\u001f\u007f]/g, ' ').trim()].slice(0, 300).join('');
    if (!said) return answer(400, {error:'text'});
    key = `${id}/${clip}.txt`; body = new TextEncoder().encode(said);
  } else return answer(415, {error:'type'});
  try { await save(key, body, details); } catch { return answer(503, {error:'storage'}); }
  return answer(200, {ok:true});
}
