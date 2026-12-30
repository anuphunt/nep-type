import {WebEngine} from './web-engine.mjs';
import {usesNumberSuggestions, candidateIndex, suggestionPageStarts} from './suggestion-shortcuts.mjs';
import {mountReport, sentenceAround} from './report-form.mjs';

const pad = document.getElementById('web-pad');
if (pad) {
  const input = pad.querySelector('#web-input'), output = pad.querySelector('#web-output');
  const status = pad.querySelector('#web-status'), suggestions = pad.querySelector('#web-suggestions');
  const copy = pad.querySelector('#web-copy'), share = pad.querySelector('#web-share'), mode = pad.querySelector('#web-mode');
  const digits = pad.querySelector('#web-digits'), purnabiram = pad.querySelector('#web-purnabiram');
  // Share appears only where the browser has a native share sheet (iPhone, Android, Mac Safari).
  const canShare = typeof navigator.share === 'function';
  if (share && canShare) share.hidden = false;
  let copiedTimer;
  function setOutputActions(enabled) { copy.disabled = !enabled; if (share) share.disabled = !enabled; }
  const ne = document.documentElement.lang === 'ne';
  const mac = /Mac|iPhone|iPad/i.test(navigator.userAgentData?.platform || navigator.platform);
  const numberSuggestions = usesNumberSuggestions(navigator, window.matchMedia('(pointer: coarse)').matches);
  const shortcut = number => numberSuggestions ? String(number) : mac ? `⌥${number}` : `Alt+${number}`;
  const shortcutHelp = document.getElementById('web-shortcut-help');
  if (numberSuggestions && shortcutHelp) shortcutHelp.textContent = ne
    ? 'शब्द छानेर सुझाव थिच्नुहोस् वा त्यसको नम्बर टाइप गर्नुहोस्। अङ्क नै लेख्न पहिले स्पेस थिच्नुहोस्।'
    : 'Tap a suggestion or type its number for the active word. To enter a number as text, type a space first.';
  const words = {
    ready: ne ? 'तयार छ — नेपाली लेख्न सुरु गर्नुहोस्।' : 'Ready to type — start writing in Nepali.',
    loading: ne ? 'टाइपिङ तयार हुँदैछ…' : 'Getting the editor ready…',
    loadingHint: ne ? 'अहिले लेख्न सक्नुहुन्छ; तयार भएपछि नेपाली पाठ देखिनेछ।' : 'You can type now; Nepali output will appear when it’s ready.',
    error: ne ? 'प्याड लोड भएन। फेरि प्रयास गर्न यहाँ क्लिक गर्नुहोस्।' : 'The pad couldn’t load. Click here to retry.',
    copied: ne ? 'कपी भयो।' : 'Copied.',
    copyFailed: ne ? 'पाठ छानेर कपी गर्नुहोस्।' : 'Select the output and copy it.',
    pick: ne ? 'शब्द छानेर हिज्जे रोज्नुहोस्।' : 'Select a word to see other spellings.',
    asTyped: ne ? 'रोमनमै' : 'as typed',
    asTypedLong: ne ? 'टाइप गरेजस्तै रोमनमै राख्नुहोस्' : 'keep it as typed'
  };
  // `first` is the first alternative in view; pages are refitted to the row's width (like the Mac pad).
  let engine, loading, used = false, revision = 0, first = 0, starts = [0], pageWord = '', lastKey = '';
  let current = {source:'', rendered:{text:'',words:[]}, active:null, candidates:[]};
  // "Nepali digits (१२३)": each mode has its own choice. Until the person flips the switch in a mode,
  // the engine's default for that mode applies; once flipped, the choice is saved for that mode only.
  const digitsKeys = {0:'neptype-nepali-digits-mixed-v1', 2:'neptype-nepali-digits-v1'}, digitsChoices = {};
  try { for (const [of,key] of Object.entries(digitsKeys)) { const saved = window.localStorage.getItem(key); if (saved === 'on' || saved === 'off') digitsChoices[of] = saved === 'on'; } } catch { /* Storage may be blocked. */ }
  const engineMode = () => mode.value === 'all' ? 2 : 0;
  const nepaliDigits = (of = engineMode()) => digitsChoices[of] ?? engine?.nepaliDigitsDefault?.(of) ?? false;
  function syncDigits() { if (digits) digits.checked = nepaliDigits(); }
  syncDigits();
  // "Space before ।": off until the person turns it on, in both modes.
  const purnabiramKey = 'neptype-purnabiram-space-v1';
  let purnabiramSpace = false;
  try { purnabiramSpace = window.localStorage.getItem(purnabiramKey) === 'on'; } catch { /* Storage may be blocked. */ }
  if (purnabiram) purnabiram.checked = purnabiramSpace;
  const track = (name, properties = {}) => window.NepTypeAnalytics?.capture(name, {mode:mode.value,...properties});
  function setStatus(state, text) {
    status.dataset.state = state;
    status.textContent = text;
  }
  function showLoading(percent) {
    setStatus('loading', `${words.loading}${Number.isFinite(percent) ? ` ${percent}%` : ''} ${words.loadingHint}`);
  }
  async function load() {
    if (engine) return engine;
    if (loading) return loading;
    showLoading();
    loading = WebEngine.load(showLoading).then(value => {
      engine = value; pad.dataset.dictionaryId = value.dictionaryId; syncDigits(); setStatus('ready', words.ready); return value;
    }).catch(error => { loading = null; setStatus('error', words.error); throw error; });
    return loading;
  }
  // Number keys reach 1–5 on phones; desktop Alt/Option shortcuts reach 1–9.
  const perPage = (numberSuggestions ? 5 : 9) - 1;
  const pageIndex = () => Math.max(0, starts.findLastIndex(start => start <= first));
  function visibleCandidates() {
    if (!current.active) return [];
    const alternatives = current.candidates.filter(value => value !== current.active.text), page = pageIndex();
    return [...alternatives.slice(starts[page], starts[page+1]), current.active.text];
  }
  function turnPage(delta) {
    const page = Math.max(0, Math.min(starts.length-1, pageIndex()+delta));
    first = starts[page]; drawSuggestions();
  }
  function suggestionButton(value, index, word, selected) {
    const button = document.createElement('button'); button.type = 'button'; button.textContent = value;
    // The word exactly as typed: label it so it reads as "keep this", not another spelling (#26).
    const original = value === word.text;
    if (original) { const tag = document.createElement('span'); tag.className = 'suggestion-original'; tag.textContent = words.asTyped; button.append(tag); }
    const hint = document.createElement('kbd'); hint.textContent = shortcut(index+1); hint.setAttribute('aria-hidden','true');
    if (numberSuggestions) { hint.className = 'suggestion-number'; button.prepend(hint); } else button.append(hint);
    button.setAttribute('aria-pressed',String(value===selected)); button.setAttribute('aria-keyshortcuts',numberSuggestions ? String(index+1) : `Alt+${index+1}`);
    const named = original ? `${value} (${words.asTypedLong})` : value;
    button.title = numberSuggestions ? `${index+1} · ${named}` : `${named} · ${mac?'Option':'Alt'} + ${index+1}`; button.setAttribute('aria-label',button.title);
    if (/[\u0900-\u097f]/u.test(value)) button.lang = 'ne';
    button.addEventListener('mousedown',event=>event.preventDefault()); button.addEventListener('click',()=>choose(value));
    return button;
  }
  function pageButtons(pages, page) {
    const items = [];
    for (const [delta,text] of [[-1,ne?'अघिल्लो':'Previous'],[1,ne?'अर्को':'Next']]) {
      const button = document.createElement('button'); button.type='button'; button.textContent=text;
      button.disabled=page+delta<0||page+delta>=pages; button.setAttribute('aria-label',`${text} ${ne?'सुझाव':'suggestions'}`);
      button.addEventListener('mousedown',event=>event.preventDefault()); button.addEventListener('click',()=>turnPage(delta)); items.push(button);
    }
    const counter=document.createElement('span'); counter.textContent=`${page+1} / ${pages}`; items.push(counter);
    return items;
  }
  const widthOf = element => Math.ceil(element.getBoundingClientRect?.().width ?? 0);
  // Lay every choice out once, measure it, then keep only the page that fits the row.
  function fitPages(label, alternatives, word, selected) {
    const available = suggestions.clientWidth, style = window.getComputedStyle?.(suggestions);
    // The phone row scrolls sideways instead of wrapping: keep its fixed pages of 4 alternatives.
    if (!available || (style && style.overflowX !== 'visible')) return alternatives.map((_,i)=>i).filter(i=>i%4===0).concat(alternatives.length ? [] : [0]);
    const gap = parseFloat(style?.columnGap) || 0;
    const buttons = alternatives.map((value,index)=>suggestionButton(value,Math.min(index,perPage-1),word,selected));
    const original = suggestionButton(word.text,perPage,word,selected), nav = pageButtons(99,1);
    suggestions.append(...buttons, original, ...nav);
    const widths = buttons.map(widthOf), originalWidth = widthOf(original);
    const navWidth = nav.reduce((sum,item)=>sum+widthOf(item)+gap,0);
    // 1px slack per row so rounding never wraps a row that measured as fitting.
    return suggestionPageStarts(widths, originalWidth, available-widthOf(label)-gap-1, navWidth, gap, perPage);
  }
  function drawSuggestions() {
    // Redrawing (a page turn, a resize, a font load) must not drop keyboard focus from the row.
    const focused = suggestions.contains?.(document.activeElement) ? document.activeElement.getAttribute('aria-label') : null;
    drawSuggestionRow();
    if (!focused) return;
    const items = [...suggestions.querySelectorAll('button')];
    (items.find(item=>item.getAttribute('aria-label')===focused&&!item.disabled) ?? items.find(item=>!item.disabled))?.focus({preventScroll:true});
  }
  function drawSuggestionRow() {
    suggestions.replaceChildren();
    if (!current.active || current.source !== input.value) { const hint = document.createElement('span'); hint.textContent = words.pick; suggestions.append(hint); return; }
    const word = current.active, identity = `${word.start}:${word.text}`;
    if (identity !== pageWord) { pageWord = identity; first = 0; suggestions.scrollLeft = 0; }
    const label = document.createElement('span'); label.textContent = word.text; label.className = 'suggestion-source'; suggestions.append(label);
    const selected = current.rendered.words.find(value=>value.start===word.start)?.value;
    const alternatives = current.candidates.filter(value=>value!==word.text);
    starts = fitPages(label, alternatives, word, selected);
    suggestions.replaceChildren(label);
    // Keep the same words in view when a resize refits the pages.
    const page = pageIndex(); first = starts[page];
    for (const [index,value] of visibleCandidates().entries()) suggestions.append(suggestionButton(value,index,word,selected));
    if (starts.length>1) suggestions.append(...pageButtons(starts.length,page));
  }
  if ('ResizeObserver' in window) {
    let fittedWidth = suggestions.clientWidth;
    new ResizeObserver(()=>{ if (suggestions.clientWidth!==fittedWidth) { fittedWidth=suggestions.clientWidth; drawSuggestions(); } }).observe(suggestions);
  }
  // Devanagari web fonts change the button widths once they load.
  document.fonts?.addEventListener?.('loadingdone',()=>drawSuggestions());
  // Phones (#24): the layout alone keeps input, output and suggestions short enough to fit above
  // the keyboard. This only helps if the browser's own focus scroll left the bottom of them hidden.
  const editors = pad.querySelector('.web-editors');
  function revealEditors() {
    if (!editors || !window.matchMedia('(max-width: 600px)').matches) return;
    setTimeout(() => {
      const visible = window.visualViewport ? window.visualViewport.height : window.innerHeight;
      const box = editors.getBoundingClientRect();
      if (box.bottom > visible || box.top < 0) editors.scrollIntoView({block:'start', behavior:'smooth'});
    }, 400);
  }
  function sourceCaret(editor = document.activeElement) {
    if (editor !== output) return input.selectionStart;
    const word = current.rendered.words.find(w=>output.selectionStart>=w.outputStart&&output.selectionStart<=w.outputEnd);
    return word ? word.start : input.value.length+1;
  }
  async function update(entry = 'typing', extra = {}, beforeApply = () => {}) {
    const source = input.value, caret = extra.caret ?? sourceCaret();
    const key = JSON.stringify([source,mode.value,caret,nepaliDigits(),purnabiramSpace]);
    if (key===lastKey&&!extra.choice&&!extra.operation) return;
    lastKey=key; const generation=++revision;
    try {
      await load(); if (generation!==revision) return;
      // The mode's digit default is known only once the engine has loaded: key what is actually sent.
      const digitsOn = nepaliDigits(); lastKey = JSON.stringify([source,mode.value,caret,digitsOn,purnabiramSpace]);
      let value = await engine.compose({source,caret,mode:engineMode(),nepaliDigits:digitsOn,purnabiramSpace,...extra});
      if (extra.operation) {
        // Undo and redo can bring back the other mode, whose digits choice may differ from the one sent.
        const restored = value.mode===2 ? 2 : 0, digitsThere = nepaliDigits(restored);
        if (digitsThere!==digitsOn) {
          // A newer request is already with the engine: composing this older text would be a new edit and clear redo.
          if (generation!==revision || input.value!==source) return;
          value = await engine.compose({source:value.source,caret,mode:restored,nepaliDigits:digitsThere,purnabiramSpace});
        }
      }
      if (generation!==revision || input.value!==source) return;
      current=value;
      // Before the text changes, so a choice can still see whether the caret moved while it waited.
      beforeApply(value);
      if (extra.operation) { input.value=value.source; mode.value=value.mode===2?'all':'mixed'; syncDigits(); input.setSelectionRange(Math.min(caret,input.value.length),Math.min(caret,input.value.length)); lastKey=JSON.stringify([input.value,mode.value,input.selectionStart,nepaliDigits(),purnabiramSpace]); }
      // A pick at the end of a word writes its space, and a mark typed after it takes that space.
      else if (value.source!==input.value) {
        input.value=value.source;
        const at=Math.min(value.caret ?? input.value.length,input.value.length);
        if (document.activeElement===input) input.setSelectionRange(at,at);
        lastKey='';
      }
      output.value=value.rendered.text; setOutputActions(!!output.value); setStatus('ready', words.ready); drawSuggestions();
      // Typing at the end: keep the newest Nepali in view in the short phone output box (#24).
      if (document.activeElement===input && input.selectionStart>=input.value.length) output.scrollTop=output.scrollHeight;
      if (!used&&input.value.trim()) { used=true;track('neptype_tool_used',{entry_method:entry}); }
      return true;
    } catch { if (generation===revision) {lastKey='';setStatus('error', words.error);} }
  }
  async function choose(value) {
    if (!current.active || current.source!==input.value || !current.candidates.includes(value)) return;
    const editor=document.activeElement===output?output:input, start=editor.selectionStart, end=editor.selectionEnd;
    const selected=current.active, focused=document.activeElement;
    let restoreSelection = false, spaced = null;
    // The real caret decides whether the choice writes a space at the end of the word.
    const applied = await update('typing',{choice:value,token:selected},result=>{
      restoreSelection = document.activeElement === focused && editor.selectionStart === start && editor.selectionEnd === end;
      if (editor===input && result.source!==input.value) spaced = Math.min(result.caret ?? result.source.length, result.source.length);
    });
    // Back to the editor: after the space the choice wrote, also when a suggestion button had focus.
    if (applied && restoreSelection) { editor.focus({preventScroll:true});editor.setSelectionRange(spaced ?? start,spaced ?? end); }
    if (applied) track('neptype_tool_word_selected');
  }
  function chooseNumber(digit, editor) {
    const index = candidateIndex(digit);
    if (index < 0 || !numberSuggestions || !current.active || current.source !== input.value ||
        editor.selectionStart !== editor.selectionEnd) return false;
    const caret = sourceCaret(editor), word = current.active;
    // Never eat a digit after whitespace, during pending composition, or on a stale word.
    if (word.literal || caret < word.start || caret > word.end) return false;
    const value = visibleCandidates()[index];
    if (value === undefined) return false;
    choose(value);
    return true;
  }
  input.addEventListener('beforeinput', event => {
    // Soft keyboards often provide no useful keydown.code. Paste, replacement text,
    // IME composition and non-cancelable input must keep their normal behavior.
    if (event.cancelable && !event.isComposing && event.inputType === 'insertText' && chooseNumber(event.data, input)) event.preventDefault();
  });
  input.addEventListener('focus',()=>{ load().catch(()=>{}); revealEditors(); });
  input.addEventListener('input',event=>{if(!event.isComposing)update();}); input.addEventListener('compositionend',()=>update());
  for (const editor of [input,output]) {
    for (const event of ['click','keyup','select']) editor.addEventListener(event,()=>{if(engine)update('typing',{caret:sourceCaret(editor)});});
    editor.addEventListener('keydown',event=>{
      if (event.isComposing || event.getModifierState('AltGraph')) return;
      if ((event.metaKey||event.ctrlKey)&&!event.altKey&&(event.code==='KeyZ'||event.code==='KeyY')) {
        event.preventDefault(); update('typing',{operation:event.shiftKey||event.code==='KeyY'?'redo':'undo'}); return;
      }
      if ((event.metaKey||event.ctrlKey)&&event.altKey&&!event.shiftKey&&['BracketLeft','BracketRight'].includes(event.code)) {
        event.preventDefault();turnPage(event.code==='BracketLeft'?-1:1);return;
      }
      if (!event.altKey && !event.ctrlKey && !event.metaKey && !event.shiftKey && chooseNumber(event.key, editor)) {
        event.preventDefault(); return;
      }
      if (!event.altKey||event.ctrlKey||event.metaKey||event.shiftKey) return;
      const match=/^Digit([1-9])$/.exec(event.code), value=match&&visibleCandidates()[Number(match[1])-1];
      if (value!==undefined&&current.source===input.value) {event.preventDefault();choose(value);}
    });
  }
  mode.addEventListener('change',async()=>{syncDigits();await update();track('neptype_tool_mode_changed');});
  digits?.addEventListener('change',()=>{
    digitsChoices[engineMode()] = digits.checked;
    try { window.localStorage.setItem(digitsKeys[engineMode()], digits.checked ? 'on' : 'off'); } catch { /* Holds for this visit only. */ }
    update();
  });
  purnabiram?.addEventListener('change',()=>{
    purnabiramSpace = purnabiram.checked;
    try { window.localStorage.setItem(purnabiramKey, purnabiramSpace ? 'on' : 'off'); } catch { /* Holds for this visit only. */ }
    update();
  });
  pad.querySelector('#web-example').addEventListener('click',()=>{input.value=input.placeholder;input.setSelectionRange(input.value.length-1,input.value.length-1);update('example');});
  pad.querySelector('#web-clear').addEventListener('click',()=>{input.value='';output.value='';setOutputActions(false);first=0;starts=[0];pageWord='';suggestions.replaceChildren();lastKey='';input.focus();update();});
  copy.addEventListener('click',async()=>{
    try {
      await navigator.clipboard.writeText(output.value);setStatus('ready', words.copied);track('neptype_tool_output_copied');
      copy.classList.add('copied'); clearTimeout(copiedTimer); copiedTimer=setTimeout(()=>copy.classList.remove('copied'),1500);
    }
    catch {output.focus();output.select();setStatus('error', words.copyFailed);}
  });
  share?.addEventListener('click',async()=>{
    if (!canShare || !output.value) return;
    try { await navigator.share({text:output.value}); } catch { return; } // Closing the share sheet rejects; nothing to do or count.
    track('neptype_tool_output_shared');
  });
  const reportButton = pad.querySelector('#web-report'), reportForm = pad.querySelector('#web-report-form');
  function closeReport() {
    reportForm.hidden = true; reportForm.replaceChildren();
    reportButton.setAttribute('aria-expanded','false'); reportButton.focus();
  }
  reportButton?.addEventListener('click',()=>{
    if (!reportForm.hidden) { closeReport(); return; }
    // Copy the word now: the form keeps showing it even if the person goes on typing.
    const word = current.source === input.value ? current.active : null;
    const shown = word && current.rendered.words.find(item=>item.start===word.start);
    mountReport(reportForm,{
      typed:word?.text, gave:shown?.value, choices:word ? current.candidates : [], mode:mode.value, platform:'web',
      sentence:shown ? sentenceAround(current.rendered.text,shown.outputStart,shown.outputEnd) : ''
    },{onClose:closeReport});
    reportForm.hidden = false; reportButton.setAttribute('aria-expanded','true');
    reportForm.scrollIntoView({block:'nearest',behavior:'smooth'});
  });
  status.addEventListener('click',()=>{if(!engine){lastKey='';update();}});
  if ('IntersectionObserver' in window) {const observer=new IntersectionObserver(entries=>{if(entries.some(entry=>entry.isIntersecting)){load().catch(()=>{});observer.disconnect();}},{rootMargin:'150px'});observer.observe(pad);}
}
