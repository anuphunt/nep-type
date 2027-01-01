import {cp, readdir, readFile} from 'node:fs/promises';
import path from 'node:path';

/** Publishes the signed word updates that apps download, from data/word-updates to /updates/words. */
export async function copyWordUpdates(source, output) {
  const folders = await readdir(source, {withFileTypes:true}).catch(error => {
    if (error.code === 'ENOENT') return []; // nothing is published yet
    throw error;
  });
  for (const {name} of folders.filter(entry => entry.isDirectory() && /^v[1-9]\d*$/.test(entry.name))) {
    const files = await readdir(path.join(source, name));
    if (!files.includes('latest.json')) throw Error(`data/word-updates/${name} has no latest.json`);
    const {revision} = JSON.parse(await readFile(path.join(source, name, 'latest.json'), 'utf8'));
    // Revision 0 tells apps that there is nothing new, before the first word file.
    const none = revision === 0 && !files.some(file => file.startsWith('words-'));
    if (!none && !files.includes(`words-${revision}.txt`)) throw Error(`data/word-updates/${name}/latest.json names revision ${revision}, but words-${revision}.txt is missing`);
    for (const file of files.filter(file => file === 'latest.json' || /^words-[1-9]\d*\.txt$/.test(file)))
      await cp(path.join(source, name, file), path.join(output, 'updates/words', name, file));
  }
}
