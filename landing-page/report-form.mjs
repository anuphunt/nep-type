// The "Wrong word?" form. Nothing is sent until the person presses Send, and then only what it shows.
const copy = {
  en: {
    title:'Wrong word?', intro:'Help us improve NepType. Tell us what it got wrong.', typed:'You typed', gave:'NepType gave',
    expected:'What should it be?', optional:'Optional', none:'None of these', expectedHint:'Type the right word',
    add:'Add the sentence I was typing', sentence:'Your sentence', remove:'Remove', comment:'Anything else?', commentHint:'Tell us more, in Nepali or English',
    otherTitle:'Report a problem', otherIntro:'Tell us what went wrong with NepType.', problem:'What happened?',
    privacy:'Only what you see here is sent, with the app and word list versions, platform and typing mode. No name, no account.',
    send:'Send report', sending:'Sending…', cancel:'Cancel', toOther:'Not about a word? Report another problem', toWord:'Report a wrong word instead',
    thanks:'धन्यवाद!', done:'Thank you! We got your report.', wordDone:'Thank you! We’ll fix this word in the next release.', close:'Done',
    failed:'Your report was not sent. Check your connection and try again.', busy:'Too many reports at once. Try again in a minute.'
  },
  ne: {
    title:'शब्द मिलेन?', intro:'NepType सुधार्न मद्दत गर्नुहोस्। के मिलेन, हामीलाई भन्नुहोस्।', typed:'तपाईंले लेखेको', gave:'NepType ले दिएको',
    expected:'कुन शब्द हुनुपर्थ्यो?', optional:'ऐच्छिक', none:'यीमध्ये कुनै होइन', expectedHint:'सही शब्द लेख्नुहोस्',
    add:'मैले लेखिरहेको वाक्य थप्नुहोस्', sentence:'तपाईंको वाक्य', remove:'हटाउनुहोस्', comment:'अरू केही?', commentHint:'नेपाली वा अंग्रेजीमा लेख्नुहोस्',
    otherTitle:'समस्या पठाउनुहोस्', otherIntro:'NepType मा के समस्या आयो, हामीलाई भन्नुहोस्।', problem:'के भयो?',
    privacy:'यहाँ देखिएको कुरा, एप र शब्द सूचीको संस्करण, प्लेटफर्म र लेखाइको मोड मात्र पठाइन्छ। नाम वा खाता चाहिँदैन।',
    send:'पठाउनुहोस्', sending:'पठाउँदै…', cancel:'रद्द गर्नुहोस्', toOther:'शब्दको कुरा होइन? अर्को समस्या पठाउनुहोस्', toWord:'नमिलेको शब्द पठाउनुहोस्',
    thanks:'धन्यवाद!', done:'तपाईंको रिपोर्ट आइपुग्यो।', close:'ठिक छ',
    failed:'रिपोर्ट पठाउन सकिएन। इन्टरनेट जाँचेर फेरि प्रयास गर्नुहोस्।', busy:'एकैपटक धेरै रिपोर्ट आए। एक मिनेटपछि फेरि प्रयास गर्नुहोस्।'
  }
};

/** Details another NepType app puts after # in a /report/ link. Browsers never send that part to a server. */
export function reportFromHash(hash) {
  const values = new URLSearchParams(String(hash).replace(/^#/, ''));
  const read = name => (values.get(name) || '').trim();
  return {
    typed:read('typed').slice(0, 64), gave:read('gave').slice(0, 64), sentence:read('sentence').slice(0, 300),
    choices:values.getAll('choice').map(value => value.trim().slice(0, 64)).filter(Boolean).slice(0, 5),
    platform:read('platform') || 'web', mode:read('mode'), version:read('version'),
    // The app's word update; the server drops anything that is not one.
    ...(/^\d{1,9}$/.test(read('words')) ? {words:Number(read('words'))} : {})
  };
}

/** What Send posts: what the form shows, with where it happened. */
export function reportToSend(kind, details, values, website) {
  return {kind, platform:details.platform || 'web', mode:details.mode, version:details.version, words:details.words, website,
    ...(kind === 'word' ? values : {comment:values.comment})};
}

/** The sentence around a word in the Nepali output, so a long draft is never offered whole. */
export function sentenceAround(text, start, end) {
  const before = text.slice(0, start), after = text.slice(end);
  const from = Math.max(...['।', '?', '!', '\n', '. '].map(mark => { const at = before.lastIndexOf(mark); return at < 0 ? 0 : at + mark.length; }));
  const stop = after.search(/[।?!\n]|\.(\s|$)/);
  const sentence = text.slice(from, stop < 0 ? text.length : end + stop).trim();
  return [...sentence].length <= 300 ? sentence : '';
}

function element(tag, properties = {}, ...children) {
  const node = Object.assign(document.createElement(tag), properties);
  node.append(...children.filter(child => child !== null && child !== undefined));
  return node;
}

let forms = 0;
export function mountReport(container, details, {onClose, send = fetch} = {}) {
  const words = copy[document.documentElement.lang === 'ne' ? 'ne' : 'en'], id = `report-${++forms}`;
  const heading = container.dataset.heading || 'h2';
  const choices = [...new Set(details.choices || [])].filter(value => value && value !== details.gave && value !== details.typed).slice(0, 5);
  const nepali = value => /[ऀ-ॿ]/u.test(value) ? 'ne' : 'en';
  // Kept while switching between the two kinds of report, so nothing typed is lost.
  const values = {typed:details.typed || '', gave:details.gave || '', expected:'', sentence:'', comment:''};
  let kind = 'word', typing = !choices.length;

  const field = (name, label, {optional, hint = '', rows, limit, lang} = {}) => {
    const input = element(rows ? 'textarea' : 'input', {id:`${id}-${name}`, value:values[name], placeholder:hint, maxLength:limit, autocomplete:'off', spellcheck:false, ...(rows ? {rows} : {type:'text'}), ...(lang ? {lang} : {})});
    input.addEventListener('input', () => { values[name] = input.value; });
    return element('div', {className:'report-field'}, element('label', {htmlFor:input.id}, label, optional ? element('span', {}, ` ${words.optional}`) : null), input);
  };
  const button = (text, className, action) => { const node = element('button', {type:'button', className}, text); node.addEventListener('click', action); return node; };

  function wordFields() {
    const pair = details.typed
      ? element('dl', {className:'report-pair'},
        element('div', {}, element('dt', {}, words.typed), element('dd', {lang:nepali(details.typed)}, details.typed)),
        element('div', {}, element('dt', {}, words.gave), element('dd', {lang:nepali(details.gave || '')}, details.gave || '—')))
      : element('div', {className:'report-two'}, field('typed', words.typed, {limit:64}), field('gave', words.gave, {limit:64, optional:true, lang:'ne'}));
    const own = element('div', {hidden:!typing}), input = element('input', {type:'text', id:`${id}-expected`, placeholder:words.expectedHint, maxLength:64, autocomplete:'off', spellcheck:false, value:typing ? values.expected : ''});
    input.setAttribute('aria-labelledby', `${id}-expected-label`);
    input.addEventListener('input', () => { values.expected = input.value; });
    own.append(input);
    const options = choices.map(value => {
      const option = button(value, 'report-choice', () => {
        // Pressing the chosen word again clears it: an answer is never required.
        values.expected = !typing && values.expected === value ? '' : value; typing = false; show();
      });
      option.lang = nepali(value); return option;
    });
    const none = choices.length ? button(words.none, 'report-choice', () => {
      typing = !typing; values.expected = ''; input.value = ''; show(); if (typing) input.focus();
    }) : null;
    function show() {
      own.hidden = !typing;
      options.forEach((option, index) => option.setAttribute('aria-pressed', String(!typing && values.expected === choices[index])));
      none?.setAttribute('aria-pressed', String(typing));
    }
    show();
    const expected = element('div', {className:'report-field', role:'group'},
      element('span', {id:`${id}-expected-label`, className:'report-label'}, words.expected, element('span', {}, ` ${words.optional}`)),
      choices.length ? element('div', {className:'report-choices'}, ...options, none) : null, own);
    expected.setAttribute('aria-labelledby', `${id}-expected-label`);
    return [pair, expected, details.sentence ? sentencePart() : null, field('comment', words.comment, {optional:true, hint:words.commentHint, rows:2, limit:1000})];
  }

  function sentencePart() {
    const part = element('div', {className:'report-sentence'});
    function show(focus) {
      if (!values.sentence) part.replaceChildren(button(`+ ${words.add}`, 'report-add', () => { values.sentence = details.sentence; show(true); }));
      else {
        const box = field('sentence', words.sentence, {rows:2, limit:300, lang:'ne'});
        box.prepend(button(words.remove, 'report-remove', () => { values.sentence = ''; show(true); }));
        part.replaceChildren(box);
      }
      if (focus) part.querySelector('textarea, .report-add').focus();
    }
    show(); return part;
  }

  function finish() {
    const close = button(words.close, 'report-secondary', () => onClose ? onClose() : draw());
    // Only a report about a word promises a fix for that word.
    const done = kind === 'word' && words.wordDone || words.done;
    Object.assign(values, {expected:'', sentence:'', comment:''}); typing = !choices.length; kind = 'word';
    container.replaceChildren(element('div', {className:'report-thanks', role:'status'}, element(heading, {}, words.thanks), element('p', {}, done), close));
    close.focus();
  }

  function draw() {
    const error = element('p', {className:'report-error', hidden:true}); error.setAttribute('role', 'alert');
    const submit = element('button', {type:'submit', className:'report-send'}, words.send);
    const trap = element('input', {type:'text', name:'website', tabIndex:-1, autocomplete:'off'});
    const hidden = element('div', {className:'report-trap'}, trap); hidden.setAttribute('aria-hidden', 'true');
    const form = element('form', {className:'report-form ph-no-capture ph-no-record'},
      element('div', {}, element(heading, {}, kind === 'word' ? words.title : words.otherTitle), element('p', {}, kind === 'word' ? words.intro : words.otherIntro)),
      ...(kind === 'word' ? wordFields() : [field('comment', words.problem, {hint:words.commentHint, rows:4, limit:1000})]),
      hidden, element('p', {className:'report-privacy'}, words.privacy), error,
      element('div', {className:'report-actions'}, onClose ? button(words.cancel, 'report-secondary', onClose) : null, submit),
      button(kind === 'word' ? words.toOther : words.toWord, 'report-switch', () => { kind = kind === 'word' ? 'other' : 'word'; draw(); container.querySelector('input:not([tabindex]), textarea')?.focus(); }));
    const required = form.querySelector(`#${id}-${kind === 'other' ? 'comment' : 'typed'}`);
    if (required) required.required = true;
    form.addEventListener('submit', async event => {
      event.preventDefault();
      if (submit.disabled) return;
      submit.disabled = true; submit.textContent = words.sending; error.hidden = true;
      const report = reportToSend(kind, details, values, trap.value);
      let status = 0;
      try { status = (await send('/api/report', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(report), credentials:'omit', referrerPolicy:'no-referrer'})).status; } catch {}
      if (status === 200) return finish();
      submit.disabled = false; submit.textContent = words.send;
      error.textContent = status === 429 ? words.busy : words.failed; error.hidden = false;
    });
    container.replaceChildren(form);
  }
  draw();
}

const page = globalThis.document?.getElementById('report-page');
if (page) {
  const details = reportFromHash(location.hash);
  // Keep the word out of the address bar and browser history.
  if (location.hash) history.replaceState(null, '', location.pathname);
  mountReport(page, details);
}
