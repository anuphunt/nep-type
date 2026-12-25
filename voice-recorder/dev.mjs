// Try the recorder on this computer: node dev.mjs
// The admin page is at /admin/; its passcode here is "local" unless ADMIN_PASSCODE is set.
// Clips are saved in build/voice-recordings/ at the repository root, which Git ignores.
import {createServer} from 'node:http';
import {mkdir, readdir, readFile, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {handleAdmin} from './admin-server.mjs';
import {handleRecording} from './server.mjs';

const root = path.dirname(fileURLToPath(import.meta.url));
const store = process.env.RECORDINGS_DIR || path.join(root, '../build/voice-recordings'), port = Number(process.env.PORT || 8781);
const types = {'.html':'text/html; charset=utf-8', '.js':'text/javascript', '.css':'text/css', '.woff2':'font/woff2', '.png':'image/png'};
async function save(key, bytes, details) {
  const file = path.join(store, key);
  await mkdir(path.dirname(file), {recursive:true});
  await writeFile(file, bytes); await writeFile(file + '.json', JSON.stringify(details));
}
const taken = new Set(), admin = {passcode:process.env.ADMIN_PASSCODE || 'local', secret:crypto.randomUUID(),
  store:{
    list:async () => (await readdir(store, {recursive:true}).catch(() => [])).filter(key => /\.(wav|txt)$|\/person\.json$/.test(key)),
    read:async key => { try { return {bytes:new Uint8Array(await readFile(path.join(store, key))), details:JSON.parse(await readFile(path.join(store, key + '.json'), 'utf8'))}; } catch { return null; } }
  },
  tries:{take:async key => !taken.has(key) && Boolean(taken.add(key)), giveBack:async key => taken.delete(key)}};
createServer(async (incoming, outgoing) => {
  const url = new URL(incoming.url, `http://localhost:${port}`);
  if (url.pathname.startsWith('/api/')) {
    const body = incoming.method === 'POST' ? incoming : undefined;
    const request = new Request(url, {method:incoming.method, headers:incoming.headers, body, duplex:'half'});
    const response = await (url.pathname.startsWith('/api/admin/') ? handleAdmin(request, admin) : handleRecording(request, {save}));
    outgoing.writeHead(response.status, Object.fromEntries(response.headers)); return outgoing.end(Buffer.from(await response.arrayBuffer()));
  }
  const name = url.pathname.replace(/\/admin$/, '/admin/').replace(/\/$/, '/index.html');
  if (!/^\/[\w./-]+$/.test(name) || name.includes('..')) { outgoing.writeHead(404); return outgoing.end(); }
  try {
    const file = await readFile(path.join(root, 'public', name));
    outgoing.writeHead(200, {'content-type':types[path.extname(name)] || 'application/octet-stream', 'cache-control':'no-store'}); outgoing.end(file);
  } catch { outgoing.writeHead(404); outgoing.end(); }
}).listen(port, '127.0.0.1', () => console.log(`Recorder: http://localhost:${port}/`));
