import {agreement, lines, maxSeconds} from './lines.js';
import {wav} from './wav.js';

const $ = id => document.getElementById(id);
const digits = value => String(value).replace(/\d/g, digit => '०१२३४५६७८९'[digit]);
const icons = {record:'M12 15a3.5 3.5 0 0 0 3.5-3.5v-6a3.5 3.5 0 0 0-7 0v6A3.5 3.5 0 0 0 12 15Zm6.5-3.5h-2a4.5 4.5 0 0 1-9 0h-2a6.5 6.5 0 0 0 5.5 6.4V21h2v-3.1a6.5 6.5 0 0 0 5.5-6.4Z', stop:'M6 6h12v12H6Z', next:'M13.2 5.2 11.8 6.6l4.4 4.4H4v2h12.2l-4.4 4.4 1.4 1.4L20 12Z'};
const names = {record:'Record गर्ने', stop:'रोक्ने', next:'अर्को'};

// Only a random code and which clips arrived are kept here, so a reload carries on where it stopped.
const storageKey = 'neptype-voice-recorder';
let session;
try { session = JSON.parse(localStorage.getItem(storageKey)); } catch {}
if (session?.agreement !== agreement) session = {id:crypto.randomUUID(), agreement, sent:[]};
const remember = () => { try { localStorage.setItem(storageKey, JSON.stringify(session)); } catch {} };

let index = 0, state = 'record', busy = false, microphone, chunks = [], samples = 0, peak = 0, clip, player, timer;
const waiting = new Map(), sending = new Set();

const bars = Array.from({length:32}, () => $('wave').appendChild(document.createElement('i')));
const levels = bars.map(() => 0);

function show(id) { for (const screen of ['start', 'speak', 'done']) $(screen).hidden = screen !== id; }
function setState(next, status = '') {
  state = next;
  $('speak').className = {record:'', stop:'recording', next:'recorded'}[next];
  $('main').querySelector('path').setAttribute('d', icons[next]);
  $('main').setAttribute('aria-label', names[next]);
  $('said').hidden = next !== 'next' || lines[index].kind !== 'own';
  $('status').textContent = status;
}
function showLine() {
  const {kind, text} = lines[index];
  $('hint').textContent = kind === 'own' ? 'आफ्नै एक वाक्यमा भन्नुस्, English मिसाएर। नाम, number नभन्नुस् है।' : 'यो पढ्नुस्';
  // English words are blue, as on the invitation.
  $('line').replaceChildren(...text.split(/([A-Za-z]+)/).map((part, i) => {
    if (i % 2 === 0) return part;
    const word = document.createElement('b'); word.lang = 'en'; word.textContent = part; return word;
  }));
  $('said').value = '';
  $('progress').hidden = false;
  $('progress').setAttribute('aria-valuemax', lines.length); $('progress').setAttribute('aria-valuenow', index);
  $('progress').firstElementChild.style.width = `${index / lines.length * 100}%`;
  show('speak'); setState('record', index === 0 ? 'थिचेर बोल्नुस्, सकिएपछि फेरि थिच्नुस्' : '');
  $('line').focus({preventScroll:true});
}

async function openMicrophone() {
  if (microphone) { await microphone.context.resume(); return; }
  // Phone cleanup is off: the test needs the voice as the keyboard would hear it.
  const stream = await navigator.mediaDevices.getUserMedia({audio:{channelCount:1, echoCancellation:false, noiseSuppression:false, autoGainControl:false}});
  const context = new AudioContext();
  try {
    await context.audioWorklet.addModule('/tap.js');
    await context.resume();
    const tap = new AudioWorkletNode(context, 'tap', {channelCount:1, channelCountMode:'explicit'});
    tap.port.onmessage = ({data}) => hear(data);
    context.createMediaStreamSource(stream).connect(tap).connect(context.destination);
  } catch (error) { stream.getTracks().forEach(track => track.stop()); context.close(); throw error; }
  stream.getTracks()[0].addEventListener('ended', () => { closeMicrophone(); if (state === 'stop') setState('record', 'Mic बन्द भयो, फेरि record गर्नुस्'); });
  microphone = {stream, context};
}
function closeMicrophone() {
  if (!microphone) return;
  microphone.stream.getTracks().forEach(track => track.stop()); microphone.context.close(); microphone = undefined;
}
let level = 0;
function hear(chunk) {
  if (state !== 'stop') return;
  chunks.push(chunk); samples += chunk.length;
  for (const sample of chunk) level = Math.max(level, Math.abs(sample));
  peak = Math.max(peak, level);
}
function draw() {
  if (state !== 'stop') return;
  levels.push(level); levels.shift(); level = 0;
  bars.forEach((bar, i) => { bar.style.transform = `scaleY(${Math.max(.06, Math.min(1, Math.sqrt(levels[i]) * 1.15))})`; });
  setTimeout(draw, 60);
}

async function record() {
  busy = true; $('main').disabled = true; stopPlaying();
  setState('record', microphone ? '' : 'Mic चलाउन दिनुस् है…');
  try { await openMicrophone(); }
  catch (error) {
    setState('record', error.name === 'NotAllowedError' ? 'Mic चलाउन दिनुस् (browser को settings मा), अनि फेरि थिच्नुस्' : 'Mic खुलेन। अर्को app ले चलाइरहेको छ कि?');
    return;
  } finally { busy = false; $('main').disabled = false; }
  chunks = []; samples = 0; peak = 0; level = 0; levels.fill(0); clip = undefined;
  setState('stop', 'बोल्नुस्…'); draw();
  timer = setTimeout(finish, maxSeconds * 1000);
}
async function finish() {
  if (busy || state !== 'stop') return;
  busy = true; clearTimeout(timer);
  // People tap as they finish the last word, so keep a moment more.
  await new Promise(done => setTimeout(done, 250));
  busy = false;
  if (state !== 'stop') return;
  const rate = microphone.context.sampleRate;
  if (samples / rate < .7) return setState('record', 'छोटो भयो, फेरि भन्नुस् न');
  if (peak < .01) return setState('record', 'आवाज सुनिएन, अलि नजिक बसेर फेरि भन्नुस् न');
  clip = wav(chunks, rate); chunks = [];
  setState('next'); play();
}
// Plays by itself after each recording, so people hear a problem before moving on.
function play() {
  stopPlaying();
  const audio = player = new Audio(URL.createObjectURL(clip)), ready = () => { if (player === audio) $('status').textContent = 'ठीक छ? अर्कोमा जाऔँ'; };
  $('status').textContent = 'सुन्नुस् त…';
  audio.addEventListener('ended', ready);
  // Some browsers refuse sound that did not come straight from a tap; the button still works.
  audio.play().catch(ready);
}
function stopPlaying() { if (player) { player.pause(); URL.revokeObjectURL(player.src); player = undefined; } }

async function send(id) {
  if (sending.has(id)) return;
  sending.add(id);
  const {audio, said} = waiting.get(id), url = `/api/recording/${session.id}/${id}`;
  const post = async (type, body) => {
    const response = await fetch(url, {method:'POST', headers:{'content-type':type, 'x-agreement':agreement}, body});
    if (!response.ok) throw Error(response.status);
  };
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      await post('audio/wav', audio);
      if (said) await post('application/json', JSON.stringify({said}));
      waiting.delete(id); session.sent.push(id); remember(); break;
    } catch { await new Promise(done => setTimeout(done, 1500 * (attempt + 1))); }
  }
  sending.delete(id);
  if (!$('done').hidden) showDone();
}
function showDone() {
  const left = waiting.size, trying = sending.size;
  show('done'); $('progress').firstElementChild.style.width = '100%';
  $('progress').setAttribute('aria-valuenow', lines.length);
  $('done-title').textContent = !left ? 'भयो, धन्यवाद है!' : trying ? 'पठाउँदै छौँ…' : 'केही पठाउन सकिएन';
  $('done-text').textContent = !left ? 'सबै recording आइपुग्यो। अब यो page बन्द गरे हुन्छ।' : trying ? 'एकछिन, page बन्द नगर्नुस् है।' : 'Internet हेरेर फेरि पठाउनुस्। Page बन्द गर्नुभयो भने ती recording हराउँछन्।';
  $('retry').hidden = !left || trying > 0;
  $('code').textContent = left ? '' : `पछि मेटाउन मन लागे यो code पठाउनुस्: ${session.id.slice(0, 8)}`;
}
function advance() {
  // A finished clip stays finished after a reload, so skip to the next one that never arrived.
  while (index < lines.length && (session.sent.includes(lines[index].id) || waiting.has(lines[index].id))) index++;
  if (index < lines.length) return showLine();
  closeMicrophone(); showDone(); $('done-title').focus({preventScroll:true});
}

// Someone who already said who they are goes straight on after a reload.
for (const id of ['name', 'email']) $(id).hidden = Boolean(session.known);
$('person').addEventListener('submit', async event => {
  event.preventDefault();
  if (session.known) return advance();
  const name = $('name').value.trim(), email = $('email').value.trim(), say = text => { $('person-status').textContent = text; };
  if (!name) { say('नाम लेख्नुस् न'); return $('name').focus(); }
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) { say('Email मिलेन जस्तो छ, एक चोटि हेर्नुस् न'); return $('email').focus(); }
  $('begin').disabled = true; say('');
  try {
    // Only the server keeps the name and email; this browser remembers just that they were sent.
    const response = await fetch(`/api/recording/${session.id}/person`, {method:'POST', headers:{'content-type':'application/json', 'x-agreement':agreement}, body:JSON.stringify({name, email})});
    if (!response.ok) throw Error(response.status);
    session.known = true; remember(); advance();
  } catch { say('पठाउन सकिएन। Internet हेरेर फेरि थिच्नुस्।'); }
  $('begin').disabled = false;
});
$('main').addEventListener('click', () => {
  if (busy) return;
  if (state === 'record') record();
  else if (state === 'stop') finish();
  else {
    stopPlaying();
    const {id} = lines[index];
    waiting.set(id, {audio:clip, said:$('said').value.trim()}); send(id); advance();
  }
});
$('play').addEventListener('click', play);
$('again').addEventListener('click', () => { if (!busy) record(); });
$('retry').addEventListener('click', () => { for (const id of waiting.keys()) send(id); showDone(); });
addEventListener('beforeunload', event => { if (waiting.size) event.preventDefault(); });
// Never leave the microphone open behind another app.
document.addEventListener('visibilitychange', () => {
  if (!document.hidden) return;
  clearTimeout(timer); stopPlaying(); closeMicrophone();
  if (state === 'stop') setState('record', 'रोकियो, फेरि record गर्नुस्');
});
