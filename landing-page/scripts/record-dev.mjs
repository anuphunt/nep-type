// Try the recorder on this computer: node scripts/record-dev.mjs
// Clips are saved in build/voice-recordings/ at the repository root, which Git ignores.
import {createServer} from 'node:http';
import {mkdir, readFile, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {handleRecording} from '../record-server.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const store = process.env.RECORDINGS_DIR || path.join(root, '../build/voice-recordings'), port = Number(process.env.PORT || 8781);
const types = {'.html':'text/html; charset=utf-8', '.js':'text/javascript', '.css':'text/css', '.woff2':'font/woff2', '.png':'image/png'};
async function save(key, bytes, details) {
  const file = path.join(store, key);
  await mkdir(path.dirname(file), {recursive:true});
  await writeFile(file, bytes); await writeFile(file + '.json', JSON.stringify(details));
}
createServer(async (incoming, outgoing) => {
  const url = new URL(incoming.url, `http://localhost:${port}`);
  if (url.pathname.startsWith('/api/recording/')) {
    const body = incoming.method === 'POST' ? incoming : undefined;
    const response = await handleRecording(new Request(url, {method:incoming.method, headers:incoming.headers, body, duplex:'half'}), {save});
    outgoing.writeHead(response.status, Object.fromEntries(response.headers)); return outgoing.end(await response.text());
  }
  const name = url.pathname === '/' || url.pathname === '/record/' ? '/record/index.html' : url.pathname;
  if (!/^\/(record|assets)\/[\w./-]+$/.test(name) || name.includes('..')) { outgoing.writeHead(404); return outgoing.end(); }
  try {
    const file = await readFile(path.join(root, name));
    outgoing.writeHead(200, {'content-type':types[path.extname(name)] || 'application/octet-stream', 'cache-control':'no-store'}); outgoing.end(file);
  } catch { outgoing.writeHead(404); outgoing.end(); }
}).listen(port, '127.0.0.1', () => console.log(`Recorder: http://localhost:${port}/record/`));
