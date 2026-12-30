import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import test from 'node:test';
import {suggestionPageStarts} from '../suggestion-shortcuts.mjs';
import {coarseProperties,safeEvents} from '../analytics-policy.mjs';

const moduleSource=fs.readFileSync(new URL('../web-tool.mjs',import.meta.url),'utf8').replace(/^import .*\n/gm,'');
const flush=()=>new Promise(resolve=>setImmediate(resolve));
async function setup({deferLoad=false,storage,share,capture}={}){
  let document;
  class Element{
    constructor(){this.value='';this.selectionStart=0;this.selectionEnd=0;this.handlers={};this.dataset={};}
    addEventListener(type,fn){(this.handlers[type]??=[]).push(fn);}
    fire(type,event={}){for(const fn of this.handlers[type]||[])fn(event);}
    setSelectionRange(start,end){this.selectionStart=start;this.selectionEnd=end;}
    focus(){document.activeElement=this;}
    get classList(){return {add(){},remove(){}};}
    replaceChildren(){} append(){} prepend(){} setAttribute(){}
  }
  const ids=['web-pad','web-input','web-output','web-status','web-suggestions','web-copy','web-share','web-mode','web-shortcut-help','web-example','web-clear','web-report','web-report-form','web-digits','web-purnabiram'];
  const elements=Object.fromEntries(ids.map(id=>[id,new Element()]));
  elements['web-pad'].querySelector=selector=>elements[selector.slice(1)];
  elements['web-mode'].value='mixed';
  const input=elements['web-input'];
  document={getElementById:id=>elements[id],documentElement:{lang:'en'},createElement:()=>new Element(),activeElement:input};
  const pending=[];
  const engine={compose:request=>new Promise(resolve=>pending.push({request,resolve})),nepaliDigitsDefault:mode=>mode===2};
  let resolveLoad,rejectLoad,progress;
  const load=onProgress=>{progress=onProgress;return deferLoad?new Promise((resolve,reject)=>{resolveLoad=resolve;rejectLoad=reject;}):Promise.resolve(engine);};
  vm.runInNewContext(moduleSource,{document,navigator:{platform:'iPhone',...(share?{share}:{})},window:{matchMedia:()=>({matches:true}),...(capture?{NepTypeAnalytics:{capture}}:{}),...(storage?{localStorage:storage}:{})},WebEngine:{load},usesNumberSuggestions:()=>true,candidateIndex:value=>/^[1-5]$/.test(value||'')?Number(value)-1:-1,suggestionPageStarts});
  const response=request=>({source:request.source,active:{start:0,end:4,text:'pani',literal:false},candidates:['पानी','पनि','pani'],rendered:{text:request.choice||'पानी',words:[{start:0,value:request.choice||'पानी',outputStart:0,outputEnd:4}]}});
  input.value='pani';input.setSelectionRange(4,4);input.fire('input');await flush();
  if(!deferLoad){const initial=pending.shift();initial.resolve(response(initial.request));await flush();}
  async function choose(){let prevented=false;input.fire('beforeinput',{cancelable:true,inputType:'insertText',data:'2',preventDefault(){prevented=true;}});assert.equal(prevented,true);await flush();return pending.shift();}
  async function resolve(item){item.resolve(response(item.request));await flush();}
  return {input,document,elements,pending,choose,resolve,progress:percent=>progress(percent),finishLoading:async()=>{resolveLoad(engine);await flush();},failLoading:async()=>{rejectLoad(Error("offline"));await flush();}};
}
test('superseded number choice does not restore stale caret or focus',async()=>{
  const h=await setup(),choice=await h.choose();h.input.setSelectionRange(1,1);h.input.fire('select');h.elements['web-mode'].focus();await flush();await h.resolve(choice);
  assert.equal(h.input.selectionStart,1);assert.equal(h.document.activeElement,h.elements['web-mode']);assert.equal(h.pending.length,1);
  await h.resolve(h.pending.shift());assert.equal(h.input.selectionStart,1);assert.equal(h.document.activeElement,h.elements['web-mode']);
});
test('applied number choice does not steal changed focus',async()=>{
  const h=await setup(),choice=await h.choose();h.elements['web-mode'].focus();await h.resolve(choice);assert.equal(h.document.activeElement,h.elements['web-mode']);
});
test('applied number choice preserves independently changed selection',async()=>{
  const h=await setup(),choice=await h.choose();h.input.setSelectionRange(1,1);await h.resolve(choice);assert.equal(h.input.selectionStart,1);
});
test('undisturbed number choice applies and preserves caret',async()=>{
  const h=await setup(),choice=await h.choose();await h.resolve(choice);assert.equal(h.elements['web-output'].value,'पनि');assert.equal(h.input.selectionStart,4);assert.equal(h.document.activeElement,h.input);
});
test('a choice takes the editor caret, not the start of the word',async()=>{
  const h=await setup(),choice=await h.choose();
  assert.equal(choice.request.caret,4);assert.equal(choice.request.choice,'पनि');
});
test('a choice at the end of the word writes its space and caret',async()=>{
  const h=await setup(),choice=await h.choose();
  choice.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  assert.equal(h.input.value,'pani ');assert.equal(h.input.selectionStart,5);assert.equal(h.elements['web-output'].value,'पनि ');
});
test('a choice made from a focused suggestion button puts the caret after its space in the input',async()=>{
  const h=await setup(),button=h.document.createElement('button');button.focus();
  const choice=await h.choose();assert.equal(choice.request.caret,4);
  choice.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  assert.equal(h.input.value,'pani ');assert.equal(h.document.activeElement,h.input);
  assert.equal(h.input.selectionStart,5);assert.equal(h.input.selectionEnd,5);
});
test('a choice before a new line puts the caret after its space, not at the end of the text',async()=>{
  const h=await setup();h.input.value='pani\nghar';h.input.setSelectionRange(4,4);
  const button=h.document.createElement('button');button.focus();
  // The text is the one the engine answered for; keep the choice valid for it.
  h.input.fire('input');await flush();const typed=h.pending.shift();
  typed.resolve({source:'pani\nghar',active:{start:0,end:4,text:'pani',literal:false},candidates:['पानी','पनि','pani'],rendered:{text:'पानी\nघर',words:[{start:0,value:'पानी',outputStart:0,outputEnd:4}]}});await flush();
  button.focus();const choice=await h.choose();
  choice.resolve({source:'pani \nghar',caret:5,active:null,candidates:[],rendered:{text:'पनि \nघर',words:[]}});await flush();
  assert.equal(h.input.value,'pani \nghar');assert.equal(h.document.activeElement,h.input);assert.equal(h.input.selectionStart,5);
});
test('a choice that writes its space does not steal focus moved while it waited',async()=>{
  const h=await setup(),choice=await h.choose();h.elements['web-mode'].focus();
  choice.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  assert.equal(h.document.activeElement,h.elements['web-mode']);
});
test('a space typed after the added space is not doubled',async()=>{
  const h=await setup(),choice=await h.choose();
  choice.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  h.input.value='pani  ';h.input.setSelectionRange(6,6);h.input.fire('input');await flush();
  const typed=h.pending.shift();
  assert.equal(typed.request.source,'pani  ');assert.equal(typed.request.caret,6);
  typed.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  assert.equal(h.input.value,'pani ');assert.equal(h.input.selectionStart,5);assert.equal(h.elements['web-output'].value,'पनि ');
});
test('a mark typed after the added space takes its place',async()=>{
  const h=await setup(),choice=await h.choose();
  choice.resolve({source:'pani ',caret:5,active:null,candidates:[],rendered:{text:'पनि ',words:[]}});await flush();
  h.input.value='pani .';h.input.setSelectionRange(6,6);h.input.fire('input');await flush();
  const typed=h.pending.shift();
  assert.equal(typed.request.source,'pani .');assert.equal(typed.request.caret,6);
  typed.resolve({source:'pani.',caret:5,active:null,candidates:[],rendered:{text:'पनि।',words:[]}});await flush();
  assert.equal(h.input.value,'pani.');assert.equal(h.input.selectionStart,5);assert.equal(h.elements['web-output'].value,'पनि।');
});

test('loading is visible until the engine is ready and queued text is rendered',async()=>{
  const h=await setup({deferLoad:true}),status=h.elements['web-status'];
  assert.equal(status.dataset.state,'loading');assert.match(status.textContent,/You can type now/);
  h.progress(37);assert.match(status.textContent,/37%/);
  assert.equal(h.elements['web-output'].value,'');assert.equal(h.input.value,'pani');
  await h.finishLoading();await h.resolve(h.pending.shift());
  assert.equal(status.dataset.state,'ready');assert.match(status.textContent,/Ready to type/);
  assert.equal(h.elements['web-output'].value,'पानी');
});
test('loading failure shows the error state and preserves input for retry',async()=>{
  const h=await setup({deferLoad:true});await h.failLoading();
  assert.equal(h.elements['web-status'].dataset.state,'error');
  assert.match(h.elements['web-status'].textContent,/retry/);assert.equal(h.input.value,'pani');
});

function memoryStorage(values={}){return {values,getItem:key=>values[key]??null,setItem(key,value){values[key]=String(value);}};}
async function switchMode(h,value){h.elements['web-mode'].value=value;h.elements['web-mode'].fire('change');await flush();const item=h.pending.shift();await h.resolve(item);return item.request;}
test('Nepali digits follow the engine default per mode until the person flips the switch',async()=>{
  const storage=memoryStorage(),h=await setup({storage}),digits=h.elements['web-digits'];
  assert.equal(digits.checked,false);assert.ok(!digits.disabled,'can be turned on in Nepali + EN');
  let request=await switchMode(h,'all');assert.equal(request.nepaliDigits,true);assert.equal(digits.checked,true);
  request=await switchMode(h,'mixed');assert.equal(request.nepaliDigits,false);assert.equal(digits.checked,false);
  assert.deepEqual(storage.values,{},'changing mode saves nothing');
});
test('a flipped Nepali digits switch is saved for its own mode only',async()=>{
  const storage=memoryStorage(),h=await setup({storage}),digits=h.elements['web-digits'];
  digits.checked=true;digits.fire('change');await flush();
  const on=h.pending.shift();assert.equal(on.request.nepaliDigits,true);assert.equal(on.request.mode,0);assert.equal(on.request.source,'pani','the Roman text stays');await h.resolve(on);
  assert.deepEqual(storage.values,{'neptype-nepali-digits-mixed-v1':'on'});
  let request=await switchMode(h,'all');assert.equal(request.nepaliDigits,true);
  digits.checked=false;digits.fire('change');await flush();
  const off=h.pending.shift();assert.equal(off.request.nepaliDigits,false);await h.resolve(off);
  assert.equal(storage.values['neptype-nepali-digits-v1'],'off');
  request=await switchMode(h,'mixed');assert.equal(request.nepaliDigits,true);assert.equal(digits.checked,true);
  request=await switchMode(h,'all');assert.equal(request.nepaliDigits,false);assert.equal(digits.checked,false);
  assert.equal((await setup({storage})).elements['web-digits'].checked,true,'kept in Nepali + EN on the next visit');
});
test('a choice saved before Nepali + EN had its own stays the All Nepali choice',async()=>{
  const h=await setup({storage:memoryStorage({'neptype-nepali-digits-v1':'on'})}),digits=h.elements['web-digits'];
  assert.equal(digits.checked,false);assert.equal((await switchMode(h,'all')).nepaliDigits,true);
});
test('undo and redo across a mode change show only text with the restored mode\'s digits',async()=>{
  const h=await setup({storage:memoryStorage()}),digits=h.elements['web-digits'],output=h.elements['web-output'];
  const reply=(mode,text)=>({source:'3 baje',mode,active:null,candidates:[],rendered:{text,words:[]}});
  await switchMode(h,'all');
  for(const [key,operation,mode,name,wrong,right] of [['z','undo',0,'mixed','३ बजे','3 बजे'],['y','redo',2,'all','3 बजे','३ बजे']]){
    const before=output.value;
    h.input.fire('keydown',{key,code:'Key'+key.toUpperCase(),metaKey:true,ctrlKey:true,getModifierState:()=>false,preventDefault(){}});await flush();
    const sent=h.pending.shift();assert.equal(sent.request.operation,operation);assert.equal(sent.request.nepaliDigits,mode!==2);
    sent.resolve(reply(mode,wrong));await flush();assert.equal(output.value,before,'the wrong digits are never shown');
    const again=h.pending.shift();
    assert.deepEqual([again.request.operation,again.request.source,again.request.mode,again.request.nepaliDigits],[undefined,'3 baje',mode,mode===2]);
    again.resolve(reply(mode,right));await flush();
    assert.equal(output.value,right);assert.equal(h.input.value,'3 baje');assert.equal(h.elements['web-mode'].value,name);assert.equal(digits.checked,mode===2);assert.equal(h.pending.length,0);
  }
});
test('a second undo sent before the first reply keeps the first from composing again',async()=>{
  const h=await setup({storage:memoryStorage()});await switchMode(h,'all');
  const undo=()=>h.input.fire('keydown',{key:'z',code:'KeyZ',metaKey:true,ctrlKey:true,getModifierState:()=>false,preventDefault(){}});
  undo();await flush();undo();await flush();
  const [first,second]=h.pending.splice(0);assert.equal(second.request.operation,'undo');
  first.resolve({source:'3 baje',mode:0,active:null,candidates:[],rendered:{text:'३ बजे',words:[]}});await flush();
  assert.equal(h.pending.length,0,'a late plain compose would be a new edit and clear redo');
});
test('a saved Nepali digits choice applies on the next visit, and blocked storage falls back to the default',async()=>{
  const saved=await setup({storage:memoryStorage({'neptype-nepali-digits-v1':'off'})});
  assert.equal(saved.elements['web-digits'].checked,false);
  assert.equal((await switchMode(saved,'all')).nepaliDigits,false);
  const blocked=await setup({storage:{getItem(){throw Error('blocked');},setItem(){throw Error('blocked');}}});
  assert.equal(blocked.elements['web-digits'].checked,false);assert.equal((await switchMode(blocked,'all')).nepaliDigits,true);
  blocked.elements['web-digits'].checked=false;blocked.elements['web-digits'].fire('change');await flush();
  assert.equal(blocked.pending.shift().request.nepaliDigits,false,'the choice still holds for this visit');
});
test('turning Nepali digits off right after the engine loads in All Nepali re-renders the text',async()=>{
  const h=await setup({deferLoad:true,storage:memoryStorage()}),digits=h.elements['web-digits'];
  h.elements['web-mode'].value='all';h.elements['web-mode'].fire('change');await flush();
  await h.finishLoading();assert.equal(digits.checked,true);
  const first=h.pending.shift();assert.equal(first.request.nepaliDigits,true);await h.resolve(first);
  digits.checked=false;digits.fire('change');await flush();
  assert.equal(h.pending.shift()?.request.nepaliDigits,false);
});

test('"Space before ।" is off until flipped, applies in both modes and re-renders at once',async()=>{
  const storage=memoryStorage(),h=await setup({storage}),space=h.elements['web-purnabiram'];
  assert.equal(space.checked,false);
  assert.equal((await switchMode(h,'all')).purnabiramSpace,false);assert.deepEqual(storage.values,{});
  space.checked=true;space.fire('change');await flush();
  const on=h.pending.shift();assert.equal(on.request.purnabiramSpace,true);assert.equal(on.request.source,'pani','the Roman text stays');await h.resolve(on);
  assert.deepEqual(storage.values,{'neptype-purnabiram-space-v1':'on'});
  assert.equal((await switchMode(h,'mixed')).purnabiramSpace,true);
  space.checked=false;space.fire('change');await flush();
  assert.equal(h.pending.shift().request.purnabiramSpace,false);assert.equal(storage.values['neptype-purnabiram-space-v1'],'off');
});
test('a saved "Space before ।" applies on the next visit, and blocked storage means off',async()=>{
  const saved=await setup({storage:memoryStorage({'neptype-purnabiram-space-v1':'on'})});
  assert.equal(saved.elements['web-purnabiram'].checked,true);assert.equal((await switchMode(saved,'all')).purnabiramSpace,true);
  const blocked=await setup({storage:{getItem(){throw Error('blocked');},setItem(){throw Error('blocked');}}}),space=blocked.elements['web-purnabiram'];
  assert.equal(space.checked,false);space.checked=true;space.fire('change');await flush();
  assert.equal(blocked.pending.shift().request.purnabiramSpace,true,'the choice still holds for this visit');
});
test('moving the caret key after undo asks the engine nothing new',async()=>{
  const h=await setup();
  h.input.fire('keydown',{key:'z',code:'KeyZ',metaKey:true,ctrlKey:true,getModifierState:()=>false,preventDefault(){}});await flush();
  const undo=h.pending.shift();assert.equal(undo.request.operation,'undo');
  undo.resolve({source:'pan',mode:1,active:null,candidates:[],rendered:{text:'पन',words:[]}});await flush();
  assert.equal(h.input.value,'pan');h.input.setSelectionRange(3,3);h.input.fire('keyup');await flush();
  assert.equal(h.pending.length,0);
});

test('a finished share is counted once without its text; a closed share sheet is not counted',async()=>{
  const events=[],shared=[];let closed=true;
  const share=async data=>{if(closed)throw Error('AbortError');shared.push(data.text);};
  const h=await setup({share,capture:(name,input)=>events.push([name,{...input}])});
  const shares=()=>events.filter(([name])=>name==='neptype_tool_output_shared');
  h.elements['web-share'].fire('click');await flush();assert.deepEqual(shares(),[]);
  closed=false;h.elements['web-share'].fire('click');await flush();
  assert.deepEqual(shared,['पानी']);assert.deepEqual(shares(),[['neptype_tool_output_shared',{mode:'mixed'}]]);
  assert.ok(safeEvents.has('neptype_tool_output_shared'),'the analytics allowlist must let it through');
  assert.deepEqual(coarseProperties({mode:'mixed',text:'पानी'}),{mode:'mixed'});
});
