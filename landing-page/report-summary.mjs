// The most reported words first, then the problems that are not about a word.
export function summarize(reports) {
  const words = new Map(), others = [];
  for (const report of reports) {
    if (report.kind === 'other') { others.push(report); continue; }
    const key = `${report.typed.toLowerCase()} → ${report.gave || '(nothing)'}`;
    const entry = words.get(key) || {count:0, expected:new Map(), notes:[]};
    entry.count++;
    if (report.expected) entry.expected.set(report.expected, (entry.expected.get(report.expected) || 0) + 1);
    for (const text of [report.sentence, report.comment]) if (text) entry.notes.push(text);
    words.set(key, entry);
  }
  const lines = [...words].sort((a, b) => b[1].count - a[1].count).flatMap(([key, {count, expected, notes}]) => [
    `${count}×  ${key}${expected.size ? '   want ' + [...expected].sort((a, b) => b[1] - a[1]).map(([word, n]) => `${word} (${n})`).join(', ') : ''}`,
    ...notes.map(note => `      ${note.replaceAll('\n', ' ')}`)
  ]);
  if (others.length) lines.push('', 'Other problems', ...others.map(({platform, version, comment}) => `  [${[platform, version].filter(Boolean).join(' ')}] ${comment.replaceAll('\n', ' ')}`));
  return lines.join('\n') || 'No reports yet.';
}
