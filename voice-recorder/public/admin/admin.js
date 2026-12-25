import {lines, retired} from '../lines.js';

const $ = id => document.getElementById(id);
// Everything people typed is set as text, never as HTML.
function make(tag, props = {}, ...children) { const node = Object.assign(document.createElement(tag), props); node.append(...children); return node; }

function person({id, name, email, x, clips, said, received}) {
  const sent = lines.filter(line => clips.includes(line.id)).length, date = received && new Date(received).toLocaleString([], {dateStyle:'medium', timeStyle:'short'});
  const list = make('ol');
  const row = make('details', {},
    make('summary', {}, make('span', {className:'who'}, make('strong', {textContent:name || 'No name'}), make('span', {textContent:date || ''})),
      make('span', {className:sent === lines.length ? 'count full' : 'count', textContent:sent === lines.length ? `All ${sent}` : `${sent} of ${lines.length}`})),
    make('div', {className:'contact'}, ...(email ? [make('a', {href:`mailto:${email}`, textContent:email})] : []),
      ...(x ? [make('a', {href:`https://x.com/${encodeURIComponent(x)}`, target:'_blank', rel:'noopener noreferrer', textContent:`@${x}`})] : []),
      make('span', {textContent:`Code ${id.slice(0, 8)}`})), list);
  // Built when opened, so a long list of people stays quick.
  row.addEventListener('toggle', () => {
    if (!row.open || list.childElementCount) return;
    for (const line of [...lines, ...retired]) if (clips.includes(line.id)) list.append(make('li', {}, make('p', {lang:'ne', textContent:line.text}),
      ...(said[line.id] ? [make('p', {className:'said', textContent:said[line.id]})] : []),
      make('audio', {controls:true, preload:'none', src:`/api/admin/clip/${id}/${line.id}`})));
  });
  return row;
}
// One recording at a time.
document.addEventListener('play', event => { for (const audio of document.querySelectorAll('audio')) if (audio !== event.target) audio.pause(); }, true);

async function load() {
  const response = await fetch('/api/admin/people');
  $('lock').hidden = response.status !== 401; $('list').hidden = response.status === 401;
  if (response.status === 401) return $('passcode').focus();
  if (!response.ok) { $('summary').textContent = response.status === 503 ? 'The passcode is not set up on this site yet.' : 'Could not load the recordings. Reload to try again.'; return; }
  const {people} = await response.json();
  $('summary').textContent = people.length ? `${people.length} ${people.length === 1 ? 'person' : 'people'}, ${people.reduce((sum, {clips}) => sum + clips.length, 0)} recordings` : 'No recordings yet.';
  $('people').replaceChildren(...people.map(person));
}
const problem = () => { $('list').hidden = false; $('summary').textContent = 'Could not load the recordings. Reload to try again.'; };
$('sign-in').addEventListener('submit', async event => {
  event.preventDefault(); $('open').disabled = true; $('lock-status').textContent = '';
  try {
    const {status} = await fetch('/api/admin/sign-in', {method:'POST', headers:{'content-type':'application/json'}, body:JSON.stringify({passcode:$('passcode').value})});
    if (status === 200) { $('passcode').value = ''; await load(); }
    else { $('lock-status').textContent = {401:'Wrong passcode.', 429:'Too many wrong passcodes today. Try again tomorrow, or use Netlify.', 503:'The passcode is not set up on this site yet.'}[status] || 'Something went wrong. Try again.'; $('passcode').select(); }
  } catch { $('lock-status').textContent = 'No connection. Try again.'; }
  $('open').disabled = false;
});
load().catch(problem);
