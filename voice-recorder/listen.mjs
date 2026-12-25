// Makes a page for listening to downloaded recordings: node listen.mjs <folder>, then open <folder>/index.html.
// It holds names and emails, so keep the folder private and outside Git.
import {readdir, readFile, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
import {lines, retired} from './public/lines.js';

const escape = text => String(text).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
export async function listenPage(folder) {
  const read = async (...name) => { try { return await readFile(path.join(folder, ...name), 'utf8'); } catch { return ''; } };
  const people = [];
  for (const entry of await readdir(folder, {withFileTypes:true})) {
    if (!entry.isDirectory()) continue;
    const id = entry.name, files = new Set(await readdir(path.join(folder, id)));
    const {name = 'No name', email = ''} = JSON.parse(await read(id, 'person.json') || '{}'), clips = [];
    for (const line of [...lines, ...retired]) if (files.has(`${line.id}.wav`)) clips.push(`<li><p>${escape(line.text)}</p>${files.has(`${line.id}.txt`) ? `<p class="said">${escape(await read(id, `${line.id}.txt`))}</p>` : ''}<audio controls preload="none" src="${escape(id)}/${line.id}.wav"></audio></li>`);
    people.push(`<section><h2>${escape(name)}</h2><p class="about">${escape(email)} · ${lines.filter(line => files.has(`${line.id}.wav`)).length} of ${lines.length} · code ${escape(id.slice(0, 8))}</p><ol>${clips.join('')}</ol></section>`);
  }
  await writeFile(path.join(folder, 'index.html'), `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Voice recordings</title>
<style>:root{color-scheme:dark}body{max-width:760px;margin:auto;padding:32px 20px;background:#1c1c1b;color:#e8e8e8;font:17px/1.6 system-ui,sans-serif}section{margin:40px 0}h1,h2,p{margin:0}.about{color:#a9a9a6}.said{color:#5c9dff}ol{list-style:none;padding:0}li{padding:14px 0;border-top:1px solid #3b3b39}audio{width:100%;height:40px;margin-top:8px}</style>
<h1>Voice recordings</h1>${people.join('') || '<p>No recordings yet.</p>'}</html>`);
  return people.length;
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const folder = process.argv[2];
  if (!folder) { console.error('Name the folder that holds the recordings.'); process.exit(1); }
  console.log(`${await listenPage(folder)} people. Open ${path.join(folder, 'index.html')} to listen.`);
}
