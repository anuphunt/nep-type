// Download the private recordings: NETLIFY_SITE_ID=… NETLIFY_AUTH_TOKEN=… node download.mjs <folder> [--preview]
import {getStore} from '@netlify/blobs';
import {mkdir, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {listenPage} from './listen.mjs';

const {NETLIFY_SITE_ID:siteID, NETLIFY_AUTH_TOKEN:token} = process.env, folder = process.argv.slice(2).find(value => !value.startsWith('--'));
if (!siteID || !token || !folder) { console.error('Set NETLIFY_SITE_ID and NETLIFY_AUTH_TOKEN, and name a folder outside Git.'); process.exit(1); }
const store = getStore({name:process.argv.includes('--preview') ? 'voice-recordings-preview' : 'voice-recordings', siteID, token});
const {blobs} = await store.list();
for (const {key} of blobs) {
  const {data, metadata} = await store.getWithMetadata(key, {type:'arrayBuffer'}), file = path.join(folder, key);
  await mkdir(path.dirname(file), {recursive:true});
  await writeFile(file, Buffer.from(data)); await writeFile(file + '.json', JSON.stringify(metadata));
}
console.log(`${await listenPage(folder)} people. Open ${path.join(folder, 'index.html')} to listen.`);
