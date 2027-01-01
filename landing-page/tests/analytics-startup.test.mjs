import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {build} from 'esbuild';

// Execute the real entry point with a small DOM and provider fixture. No network.
const bundled = await build({entryPoints:[new URL('../analytics.mjs',import.meta.url).pathname],bundle:true,write:false,format:'iife',define:{
  __POSTHOG_KEY__:'"fixture"',__POSTHOG_HOST__:'"https://events.invalid"',__GA_MEASUREMENT_ID__:'"G-TEST000001"',__PRODUCTION__:'true',__PUBLIC_PATHS__:'["/"]'
},plugins:[{name:'provider-fixture',setup(build){
  build.onResolve({filter:/^posthog-js$/},()=>({path:'posthog',namespace:'fixture'}));
  build.onLoad({filter:/.*/,namespace:'fixture'},()=>({contents:'globalThis.providerLoads=(globalThis.providerLoads||0)+1;export default globalThis.provider'}));
}}]});
const settle=async()=>{for(let i=0;i<3;i++)await new Promise(resolve=>setImmediate(resolve));};
async function boot({preference,legacy,dnt,gpc,blocked=false,testMode=false}={}) {
  const saved=new Map();if(preference)saved.set('neptype-analytics-consent-v1',preference);if(legacy)saved.set('neptype-analytics-opt-out','true');
  const created=[],scripts=[],events=[],listeners={};let stops=0,inits=0;
  function element(tag){
    const children=new Map(),handlers={};
    const el={tag,handlers,hidden:false,open:false,setAttribute(){},addEventListener(name,fn){handlers[name]=fn;},append(){},showModal(){el.open=true;},close(){el.open=false;},querySelector(selector){if(!children.has(selector))children.set(selector,element('control'));return children.get(selector);}};
    return el;
  }
  const doc={documentElement:{lang:'en'},referrer:'https://google.com/search?q=PRIVATE',readyState:'interactive',body:element('body'),head:{append(script){scripts.push(script);script.onload();}},
    createElement(tag){const el=element(tag);created.push(el);return el;},querySelector(){return element('footer');},getElementById(){return null;},addEventListener(){},set cookie(_){} };
  const win={location:{hostname:'neptype.com'},addEventListener(name,fn){listeners[name]=fn;}};
  Object.defineProperty(win,'localStorage',{get(){if(blocked)throw Error('Blocked');return {getItem:k=>saved.get(k)??null,setItem:(k,v)=>saved.set(k,v),removeItem:k=>saved.delete(k)};}});
  const provider={init(){inits++;},capture(name){events.push(name);},opt_in_capturing(){},opt_out_capturing(){stops++;}};
  const context={window:win,document:doc,navigator:{doNotTrack:dnt,globalPrivacyControl:gpc},location:{href:'https://neptype.com/?q=PRIVATE',search:testMode?'?analytics_test=1':''},URL,URLSearchParams,provider};
  vm.runInNewContext(bundled.outputFiles[0].text,context);
  await settle();
  return {created,scripts,events,win,saved,listeners,context,get stops(){return stops;},get inits(){return inits;},
    get providerLoads(){return context.providerLoads??0;},dialog:created.find(el=>el.tag==='dialog'),settle,
    async load(){listeners.load?.();await settle();}};
}
test('page load defers the analytics library and records one page view',async()=>{
  const state=await boot();
  assert.equal(state.providerLoads,0);assert.equal(state.scripts.length,0);assert.deepEqual(state.events,[]);
  state.listeners.load();state.listeners.load();await state.settle();
  assert.equal(state.providerLoads,1);assert.equal(state.inits,1);assert.equal(state.scripts.length,1);assert.deepEqual(state.events,['neptype_pageview']);
  assert.equal(state.win.dataLayer.filter(x=>x[0]==='config').length,1);assert.equal(state.win.dataLayer.filter(x=>x[0]==='event').length,0);
});
test('new visits start measurement automatically after load without a prompt or recording fake consent',async()=>{
  const state=await boot();
  await state.load();
  assert.equal(state.scripts.length,1);assert.deepEqual(state.events,['neptype_pageview']);
  assert.equal(state.created.some(el=>el.tag==='section'),false);assert.equal(state.dialog.open,false);
  assert.equal(state.saved.size,0);
  assert.equal(state.win.dataLayer.filter(x=>x[0]==='config').length,1);assert.equal(state.win.dataLayer.filter(x=>x[0]==='event').length,0);
  assert.equal(JSON.stringify(state.win.dataLayer).includes('PRIVATE'),false);
});
test('previous opt-outs, DNT, GPC and test visits suppress all measurement and library loading',async()=>{
  for(const settings of [{preference:'denied'},{legacy:true},{preference:'granted',legacy:true},{dnt:'1'},{gpc:true},{testMode:true}]){
    const state=await boot(settings);await state.load();
    assert.equal(state.providerLoads,0,JSON.stringify(settings));assert.equal(state.scripts.length,0,JSON.stringify(settings));assert.deepEqual(state.events,[]);assert.ok(!state.dialog?.open);
  }
});
test('opted-out visits load analytics libraries only after analytics is turned on',async()=>{
  const state=await boot({preference:'denied'});await state.load();
  assert.equal(state.providerLoads,0);assert.equal(state.scripts.length,0);assert.deepEqual(state.events,[]);
  state.created.find(el=>el.className==='analytics-settings-link').handlers.click();
  state.dialog.handlers.click({target:{closest:selector=>selector==='[data-choice]'?{dataset:{choice:'granted'}}:null}});
  await state.settle();
  assert.equal(state.providerLoads,1);assert.equal(state.inits,1);assert.equal(state.scripts.length,1);assert.deepEqual(state.events,['neptype_pageview']);
  assert.equal(state.win.dataLayer.filter(x=>x[0]==='config').length,1);
});
test('manual settings stop measurement without storage; opening is always user initiated',async()=>{
  const state=await boot({blocked:true});await state.load();assert.equal(state.events.length,1);
  state.created.find(el=>el.className==='analytics-settings-link').handlers.click();assert.equal(state.dialog.open,true);
  state.dialog.handlers.click({target:{closest:selector=>selector==='[data-revoke]'?{}:null}});
  assert.equal(state.dialog.open,false);assert.equal(state.stops,1);assert.equal(state.win['ga-disable-G-TEST000001'],true);
  state.win.NepTypeAnalytics.capture('neptype_tool_used');assert.equal(state.events.length,1);
});
test('cross-tab preferences stop and resume without duplicating default-on pageviews',async()=>{
  const state=await boot();await state.load();const key='neptype-analytics-consent-v1';
  assert.deepEqual(state.events,['neptype_pageview']);
  state.saved.set(key,'granted');state.listeners.storage({key});assert.equal(state.events.length,1);
  state.saved.set(key,'denied');state.listeners.storage({key});assert.equal(state.stops,1);
  state.saved.set(key,'granted');state.listeners.storage({key});await state.settle();
  assert.equal(state.events.length,2);assert.equal(state.providerLoads,1);assert.equal(state.inits,1);
});
