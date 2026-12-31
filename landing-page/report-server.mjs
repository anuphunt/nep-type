// Receives a report someone chose to send. Only the fields below are kept; anything else in the
// request (including the sender's IP address and browser details) is never stored.
const platforms = new Set(['web', 'ios', 'android', 'mac', 'windows', 'linux']);
const modes = new Set(['mixed', 'all', 'english']);
const limits = {typed:64, gave:64, expected:64, sentence:300, comment:1000};
export const maxBytes = 8192;

function clean(value, limit) {
  if (typeof value !== 'string') return '';
  // Control characters go, but the joiners Nepali spelling needs (ZWJ, ZWNJ) stay.
  return [...value.normalize('NFC').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').trim()].slice(0, limit).join('');
}

/** The report to store, or null when there is nothing useful in it. */
export function reportFrom(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return null;
  const kind = input.kind === 'other' ? 'other' : 'word';
  const report = {kind, platform:platforms.has(input.platform) ? input.platform : 'unknown'};
  if (modes.has(input.mode)) report.mode = input.mode;
  if (typeof input.version === 'string' && /^[0-9A-Za-z.+-]{1,32}$/.test(input.version)) report.version = input.version;
  if (Number.isInteger(input.words) && input.words >= 0 && input.words <= 999999999) report.words = input.words;
  for (const name of kind === 'word' ? Object.keys(limits) : ['comment']) {
    const value = clean(input[name], limits[name]);
    if (value) report[name] = value;
  }
  return (kind === 'word' ? report.typed : report.comment) ? report : null;
}

const answer = (status, body) => Response.json(body, {status, headers:{'Cache-Control':'no-store'}});

export async function handleReport(request, {save, file, now = () => new Date(), id = () => crypto.randomUUID()}) {
  if (request.method !== 'POST') return answer(405, {error:'method'});
  // JSON cannot be posted from another website without a CORS check, which this endpoint never grants.
  if (!/^application\/json\b/i.test(request.headers.get('content-type') || '')) return answer(415, {error:'type'});
  if (Number(request.headers.get('content-length')) > maxBytes) return answer(413, {error:'size'});
  let input;
  try {
    const body = await request.text();
    if (new TextEncoder().encode(body).length > maxBytes) return answer(413, {error:'size'});
    input = JSON.parse(body);
  } catch { return answer(400, {error:'json'}); }
  // People never see this field, so only a bot fills it in. Answer as if it worked.
  if (input?.website) return answer(200, {ok:true});
  const report = reportFrom(input);
  if (!report) return answer(400, {error:'empty'});
  const received = now().toISOString(), stored = {...report, received};
  try { await save(`${received.slice(0, 10)}/${id()}`, stored); }
  catch { return answer(503, {error:'storage'}); }
  // The report is already safe, so a GitHub problem is logged (without the person's text), not shown.
  if (file) try { await file(stored); } catch (error) { console.error('Report not filed on GitHub:', error.message); }
  return answer(200, {ok:true});
}
