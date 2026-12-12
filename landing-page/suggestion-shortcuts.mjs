import {detectPlatform} from './platform.mjs';

// iPad desktop mode and touch-first tablets need the same labels as phones.
// A narrow desktop window alone must not change its keyboard shortcuts.
export function usesNumberSuggestions(device = {}, coarsePointer = false) {
  return ['iOS', 'Android'].includes(detectPlatform(device)) ||
    (device.maxTouchPoints > 0 && coarsePointer);
}

export function candidateIndex(value) {
  return /^[1-5]$/.test(value || '') ? Number(value) - 1 : -1;
}

// Start index of each page of alternatives for the suggestion row, same rule as the Mac pad.
// Every page also shows the word as typed, so its width is reserved. Paging controls appear only
// when the alternatives don't all fit, and then take `nav` of the row.
export function suggestionPageStarts(widths, original, available, nav, gap, perPage) {
  const fits = (from, to, room) => widths.slice(from, to).reduce((sum, width) => sum + width + gap, original) <= room;
  if (!widths.length || (widths.length <= perPage && fits(0, widths.length, available))) return [0];
  const room = available - nav, starts = [];
  for (let start = 0; start < widths.length;) {
    starts.push(start);
    let end = start + 1;
    while (end < widths.length && end - start < perPage && fits(start, end + 1, room)) end++;
    start = end;
  }
  return starts;
}
