// Files a stored report as an issue in a private repository. The same word reported again becomes a
// comment, so sorting issues by comments shows what people hit most.
const oneLine = value => value.replace(/\s+/g, ' ').trim();
// People's text goes in a code block: no mentions, links, images or references to other issues.
function block(value) {
  const fence = '`'.repeat(Math.max(3, ...[...value.matchAll(/`+/g)].map(([run]) => run.length + 1)));
  return `${fence}text\n${value}\n${fence}`;
}

export function issueFor(report, {preview = false} = {}) {
  const labels = [report.kind, report.platform, ...(preview ? ['preview'] : [])];
  const context = [report.platform, report.version, report.words === undefined ? '' : `word revision ${report.words}`, report.mode, report.received].filter(Boolean).join(' · ');
  const parts = report.kind === 'word'
    ? [['Typed', report.typed], ['NepType gave', report.gave], ['Should be', report.expected], ['Sentence', report.sentence], ['Comment', report.comment]]
    : [['What happened', report.comment]];
  const body = [...parts.filter(([, value]) => value).map(([name, value]) => `**${name}**\n${block(value)}`), context].join('\n\n');
  const title = report.kind === 'word'
    ? `${report.typed} → ${report.gave || '(nothing)'}${report.expected ? `, want ${report.expected}` : ''}`
    : [...report.comment].slice(0, 80).join('');
  return {title:oneLine(title), body, labels};
}

/** The same typed word and result is the same problem, whatever else the report says. */
export async function wordKey({typed, gave = ''}, {preview = false} = {}) {
  const bytes = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(JSON.stringify([preview, typed.toLowerCase(), gave])));
  return Buffer.from(bytes).toString('hex');
}

/** `issues` remembers which issue belongs to a word: get(key) and set(key, number). */
export async function fileIssue(report, {repo, token, issues, preview = false, request = fetch}) {
  const call = (path, body) => request(`https://api.github.com/repos/${repo}${path}`, {
    method:body ? 'POST' : 'GET', signal:AbortSignal.timeout(4000), ...(body ? {body:JSON.stringify(body)} : {}),
    headers:{Accept:'application/vnd.github+json', Authorization:`Bearer ${token}`, 'Content-Type':'application/json', 'User-Agent':'neptype-reports', 'X-GitHub-Api-Version':'2022-11-28'}
  });
  // Never file people's text in a repository anyone can read, even if a setting changes later.
  const info = await call('');
  if (!info.ok) throw Error(`GitHub answered ${info.status}`);
  if ((await info.json()).private !== true) throw Error('The reports repository is not private');
  const issue = issueFor(report, {preview}), key = report.kind === 'word' ? await wordKey(report, {preview}) : null;
  const known = key && await issues.get(key);
  if (known) {
    const comment = await call(`/issues/${known}/comments`, {body:issue.body});
    if (comment.ok) return Number(known);
    // The issue was deleted or moved: start a new one. Anything else is a real failure.
    if (![404, 410].includes(comment.status)) throw Error(`GitHub answered ${comment.status}`);
  }
  const created = await call('/issues', issue);
  if (!created.ok) throw Error(`GitHub answered ${created.status}`);
  const {number} = await created.json();
  if (key) await issues.set(key, String(number));
  return number;
}
