// Drive every step's build() and check() against a minimal DOM, so a
// ReferenceError like `avail` fails HERE rather than on the published page.
import fs from 'fs';

// web/setup.html is 1 000 lines of dense JavaScript with no build step and
// no runtime anywhere in CI — so a plain ReferenceError in one step's
// build() ships, and the step renders NOTHING. That is not theoretical:
// `avail` did exactly that to step 2 (Features) on the published page,
// and because render() threw before drawing the navigation, the wizard
// became a dead end with no message.
//
// This drives every step's build() and check() against a minimal DOM, in
// each of the five languages the page speaks (#1366). It is not a UI test.
// It asks three questions:
//
//  1. does this code run — in every language?
//  2. does the language change what the page SAYS (lang, title, chrome) and
//     never leave French on a page that is not French?
//  3. does it never change what the page EXPORTS — the same answers give
//     byte-identical XML in all five languages?
const html = fs.readFileSync(new URL('../../web/setup.html', import.meta.url), 'utf8');
const l10nSource = fs.readFileSync(new URL('../../web/setup_l10n.js', import.meta.url), 'utf8');
const catalogueSource = fs.readFileSync(new URL('../../web/setup_catalogue.js', import.meta.url), 'utf8');
const webmcpSource = fs.readFileSync(new URL('../../web/webmcp.js', import.meta.url), 'utf8');
const setupWebmcpSource = fs.readFileSync(new URL('../../web/setup_webmcp.js', import.meta.url), 'utf8');
// #2926 — the page's own code: the files it is split into (setup_main.js,
// setup_params.js, setup_steps.js, setup_xml.js, #3915), in the page's
// order, as ONE source — classic scripts share one global scope in the
// browser. The generated resources and the WebMCP files load on their own.
const SHARED = new Set(['setup_catalogue.js', 'setup_l10n.js', 'webmcp.js', 'setup_webmcp.js']);
const pageScripts = [...html.matchAll(/<script(?: src="([^"]+)")?>([\s\S]*?)<\/script>/g)].filter((m) => !SHARED.has(m[1]));
const src = pageScripts.map((m) => (m[1] ? fs.readFileSync(new URL(`../../web/${m[1]}`, import.meta.url), 'utf8') : m[2])).join('\n');
// #2925 — files a page before the <answers> tree wrote, with the state each
// loads to (read here: load() replaces URL with a stub).
const FIXTURES = new URL('./fixtures/', import.meta.url);
const fixtures = Object.fromEntries(fs.readdirSync(FIXTURES).map((f) => [f, fs.readFileSync(new URL(f, FIXTURES), 'utf8')]));
const fixture = (name) => fixtures[name];
const fixtureNames = Object.keys(fixtures).filter((f) => f.endsWith('.xml')).map((f) => f.slice(0, -4)).sort();
// #2926 — the WebMCP tools' names, annotations and input schemas (words
// aside), pinned: moving the page's code must not change what agents see.
const toolPin = fs.readFileSync(new URL('./webmcp_tools.json', import.meta.url), 'utf8');
const LOCALES = ['en', 'fr', 'de', 'es', 'it'];

let created = [];
const mk = (tag) => {
  const e = {
    tagName:(tag||'').toUpperCase(), children:[], attrs:{}, style:{}, classList:{
      _s:new Set(), add(...c){c.forEach(x=>this._s.add(x))}, remove(...c){c.forEach(x=>this._s.delete(x))},
      toggle(c,on){on?this._s.add(c):this._s.delete(c)}, contains(c){return this._s.has(c)} },
    append(...k){k.forEach(x=>{if(x!=null)this.children.push(x)})},
    setAttribute(k,v){this.attrs[k]=v}, getAttribute(k){return this.attrs[k]??null},
    insertBefore(n){this.children.unshift(n)}, remove(){}, click(){}, addEventListener(){},
    querySelector(sel){ const want = sel.replace(/^span\s*/,'').trim();
      const walk=(n)=>{ for(const c of (n.children||[])){
        if(typeof c!=='object') continue;
        if(want==='input'&&c.tagName==='INPUT') return c;
        if(want==='h2'&&c.tagName==='H2') return c;
        if((want==='span'||sel==='span')&&c.tagName==='SPAN') return c;
        if(want==='div'&&c.tagName==='DIV') return c;
        const r=walk(c); if(r) return r; } return null};
      return walk(this) },
    querySelectorAll(){return []},
    get firstChild(){return this.children[0]},
    set textContent(v){this.children.length=0; this._text=String(v)}, get textContent(){return ''},
    set innerHTML(v){this._html=String(v)}, set value(v){this._v=v}, get value(){return this._v??this.attrs.value??''},
    set checked(v){this._c=v}, get checked(){return !!this._c},
    set disabled(v){this._d=v}, get disabled(){return !!this._d},
    set title(v){this.attrs.title=v}, set onclick(f){}, set oninput(f){}, set onchange(f){},
    get options(){return this.children.filter(c=>typeof c==='object'&&c.tagName==='OPTION')}, scrollTo(){},
  };
  created.push(e);
  return e;
};

// The static chrome as the page marks it up: every data-t / data-th element.
const marked = (attr) => [...html.matchAll(new RegExp(`${attr}="(\\w+)"`, 'g'))].map(m => m[1]);

// A full set of answers, with every feature on so every step asks everything.
// ASCII on purpose: anything accented on a non-French page must come from
// the page, not from these answers.
const everyFeature = (features) => Object.fromEntries(features.map(f => [f[0], true]));
const answers = (features) => ({
  name:'Harness Space', country:'FR', currency:'EUR', timezone:'Europe/Paris', environment:'prod', language:'de', brandColor:'#1f3a5f',
  address:'1 Harness Road', whatsapp:'https://chat.whatsapp.com/harness',
  weekdays:['1','2','3','4','5','6'], granularity:'hours', dayStart:'07:30', boundary:'12:30', dayEnd:'19:00',
  closures:['2026-12-25'], halfDayHours:'4', fullDayHours:'9', deskOpacity:'80',
  horizonDays:'365', minDuration:'60', maxDuration:'720',
  policies:{allowPast:true,adminCheckout:true,outsideHours:'walkup_only',simultaneous:'2'},
  invites:{fr:'Bonjour {firstName}',en:'Hello {firstName}',de:'',es:'',it:''},
  einvoice:{url:'https://einvoice.example/upload',token:'tok',header:'Authorization',field:'file',uatUrl:'',uatToken:'',devUrl:'',devToken:'',
    customerUrl:'https://customer.example/in',customerToken:'ctok',customerHeader:'',customerField:''},
  vatPeriod:'month',
  features:everyFeature(features),
  sites:[{name:'North',street:'2 North Street',postal:'1000',city:'Northtown',legalId:'123'}],
  // An unnamed level and an empty seat prefix take the export's fallback names.
  levels:[{name:'Ground',site:'North',bookable:true,offices:[{name:'Main room',bookable:true,price:'40',desks:[{name:'Long desk',seats:6,prefix:'Seat'},{name:'Corner',seats:'',prefix:''}]}]},
    {name:'',offices:[{name:'Loft',bookable:false,price:'',desks:[{name:'D1',seats:3,prefix:''}]}]}],
  accessories:[{name:'Screen',supp:'2.5'}], services:[{name:'Locker',price:'10',vat:'20'}],
  tiers:[{from:0,to:50,fee:'150',over:'20'},{from:50,to:100,fee:'250',over:'18'}], subLevels:['50','100'], freeLevel:false,
  packages:[{name:'Ten days',days:'10',price:'200'}],
  pay:{iban:'FR7630006000011234567890189',paypal_me:'harness',wero:'',lydia:'',wise:'',reference:'Name and month',bank_name:'Bank',account_number:'',bank_code:'',bic:'AGRIFRPP'},
  org:'company', vatRegime:'registered', vatExigibility:'payment',
  numbering:{prefix:'F-',datePart:'year_month',digits:'5',reset:'monthly'}, memberNumbering:{prefix:'M-',digits:'3'},
  regNumber:'RCS 123', vatId:'FR12345678901', exemption:'', street:'1 Harness Road', postal:'34000', city:'Montpellier',
  vatRates:[{label:'Standard',percent:'20',group:'standard',validFrom:'2024-01-01'},{label:'Reduced',percent:'5.5',group:'reduced',validFrom:''}],
  mentions:{legalForm:'SAS',register:'',terms:'30 days',penalty:'',recovery:'40',escompte:'',insurance:'',special:''},
  reminders:{levels:3,firstDays:10,betweenDays:7,automatic:false},
  validation:{required:2,ownerSignOff:true},
  // 'service' is the page's key for the service_charge event type, and
  // 'named' a scope the server does not know (#2331): both must arrive in
  // the server's own words.
  domains:{payment:{on:true,required:2,ownerSignOff:true,validators:'members'},reservation_delete:{on:true,required:1,ownerSignOff:false},
    service:{on:true,required:3,ownerSignOff:false},
    price_negotiation:{on:true,required:1,ownerSignOff:false,validators:'named'}},
  autoValidate:{admin:true,owner:false},
  members:[{name:'Ada',email:'ada@example.com',role:'admin',pct:'100',overage:'packages',wholeSpaces:true,simultaneous:'3',limit:'5'},
    {name:'Bob',email:'bob@example.com',role:'member',pct:'50',overage:'payg',wholeSpaces:false,simultaneous:'',limit:''}],
});

// One page load: fresh globals, the resource, the script. `locale` is the
// ?lang= parameter (null for none); the browser says `browser`; `remembered`
// is the language this page stored on an earlier visit.
function load(locale, stored, { browser = 'fr-FR', remembered = null, modelContext = null, search = '', patch = (s) => s } = {}) {
  created = [];
  const byId = {};
  for (const id of ['form','bar','rail','nav','saved','allmode','expertview','expertwrap','allwrap','primary','legend','stepno','lang']) byId[id]=mk('div');
  const chrome = { 'data-t': marked('data-t').map(k => ({k, e: mk('span')})), 'data-th': marked('data-th').map(k => ({k, e: mk('p')})) };
  for (const list of Object.values(chrome)) for (const x of list) x.e.setAttribute(list === chrome['data-t'] ? 'data-t' : 'data-th', x.k);
  const store = stored ? { 'deskilo-setup-v1': JSON.stringify(stored) } : {};
  if (remembered) store['deskilo-setup-v1-lang'] = remembered;
  globalThis.document = {
    createElement: mk, getElementById:(id)=>byId[id]||mk('div'), documentElement:{lang:''}, title:'', ...(modelContext ? { modelContext } : {}),
    querySelectorAll:(sel)=>sel==='[data-t]'?chrome['data-t'].map(x=>x.e):sel==='[data-th]'?chrome['data-th'].map(x=>x.e):[],
  };
  globalThis.window = { scrollTo(){} };
  globalThis.location = { search: (locale ? `?lang=${locale}` : '') + (search ? (locale ? '&' : '?') + search : '') };
  Object.defineProperty(globalThis, 'navigator', { value:{ language:browser }, configurable:true, writable:true });
  globalThis.localStorage = { getItem:(k)=>store[k]??null, setItem:(k,v)=>{store[k]=v}, removeItem:(k)=>{delete store[k]} };
  globalThis.confirm = ()=>true;
  globalThis.alert = ()=>{};
  let xml = null;
  globalThis.Blob = class { constructor(parts){ xml = parts.join(''); } };
  globalThis.URL = { createObjectURL:()=>'blob:', revokeObjectURL(){} };
  globalThis.DOMParser = class { parseFromString(){ return {querySelector:()=>null, querySelectorAll:()=>[]} } };
  // The repository's own three files, evaluated the way the browser would.
  eval(catalogueSource);
  eval(l10nSource);
  eval(patch(src) + `
;globalThis.__STEPS=STEPS; globalThis.__FEATURES=FEATURES; globalThis.__exportXml=exportXml; globalThis.__S=S;
globalThis.__chooseLevel=applyLevel; globalThis.__applyLevels=applyLevels; globalThis.__recommend=recommendLevels; globalThis.__answer=answerQuestion; globalThis.__levelsNow=levelsNow; globalThis.__parseBack=parseBack; globalThis.__applyPreset=applyPreset; globalThis.__additionState=additionState;
globalThis.__applicable=()=>applicable().map(st=>st.id); globalThis.__go=go; globalThis.__setExpert=setExpert; globalThis.__cur=()=>cur;
globalThis.__setMode=setMode; globalThis.__migrate=migrate; globalThis.__shown=shownAnswers; globalThis.__unknown=markUnknown; globalThis.__note=unknownNote;
`);
  // The shared module and the questionnaire's tools, as the page loads them
  // after its own script (#2501).
  eval(webmcpSource);
  eval(setupWebmcpSource);
  return { byId, chrome, store, exportXml: () => { globalThis.__exportXml(); return xml; } };
}

// `--export-xml=<mode>` prints ONE real page export on stdout and stops.
// It is how a Dart test reads what the page ACTUALLY produces (#1559):
// the old contract test asserted against a hand-written fixture, which
// could not notice that the page had stopped putting the working day and
// the booking policies into the <configuration> the app consumes.
//
//   answered     every question answered, every feature on
//   policies-off the same answers with bookingPolicies OFF — the export
//                must then carry the feature's documented off-values,
//                not the owner's answers
//   defaults     a first visit that only names the space and turns the
//                configuration transfer on
//   transfer-off a first visit that switches the configuration transfer
//                OFF — the file must carry the configuration all the same
//                (#2331), the app asks before applying it
const EXPORT_MODES = {
  answered: (features) => answers(features),
  'policies-off': (features) => {
    const a = answers(features);
    return { ...a, features: { ...a.features, bookingPolicies: false } };
  },
  defaults: () => ({ name: 'Defaults Space', features: { configurationTransfer: true } }),
  'transfer-off': () => ({ name: 'Transfer Off Space', features: { configurationTransfer: false } }),
  // #2868 — a first visit that answers the plain questions below: the file
  // carries a <profile> the app's import keeps as the setup journey.
  profile: () => ({ name: 'Profile Space' }),
};
const EXPORT_ANSWERS = { profile: ['association', 'issue_invoices', 'vat_registered', 'door_tablet'] };
const exportFlag = process.argv.find((a) => a.startsWith('--export-xml'));
if (exportFlag) {
  const mode = exportFlag.split('=')[1] || 'answered';
  const build = EXPORT_MODES[mode];
  if (!build) { console.error(`unknown --export-xml mode "${mode}"`); process.exit(2); }
  load('en', null); // one plain load, only to learn FEATURES
  const page = load('en', build(globalThis.__FEATURES));
  for (const q of EXPORT_ANSWERS[mode] || []) globalThis.__answer(q, true);
  process.stdout.write(page.exportXml());
  process.exit(0);
}

// #2868 — `--recommend-all` answers every combination of the plain
// questions, in order, on a fresh page, and prints what the page then
// recommends and which switches it ticked: setup_levels_web_test compares
// both with setup_levels.dart, so the page cannot drift from the app.
if (process.argv.includes('--recommend-all')) {
  load('en', null);
  const P = globalThis.window.__setup;
  const questions = globalThis.window.SETUP_LEVELS.questions;
  const ticked = () => Object.entries(P.S.features).filter(([, v]) => v).map(([k]) => k).sort();
  // #3702 — `--no-places` starts from a business that books no places (its
  // bookings level is none), without choosing that level by hand.
  if (process.argv.includes('--no-places')) globalThis.__applyLevels([['bookings', 'none']]);
  // `--partial-places`: place booking is on and one feature of the first
  // bookings level is off, so the level is not "reached" but the business books.
  if (process.argv.includes('--partial-places')) P.S.features.placeFeedback = false;
  const out = { country: P.S.country, initial: ticked(), initialLevels: globalThis.__levelsNow(), booksPlaces: !!P.S.features.placeBooking, combos: [] };
  // Answering touches only the switches and the journey: putting those two
  // back is a fresh page, without drawing it 4096 times.
  const fresh = JSON.stringify({ features: P.S.features, journey: P.S.journey });
  for (let bits = 0; bits < 1 << questions.length; bits++) {
    Object.assign(P.S, JSON.parse(fresh));
    questions.forEach((q, i) => globalThis.__answer(q, (bits & (1 << i)) !== 0));
    const rec = globalThis.__recommend(P.S.journey.answers, out.booksPlaces);
    out.combos.push({ bits, recommended: Object.fromEntries(Object.entries(rec).map(([p, r]) => [p, `${r.level}/${r.reason}`])),
      levels: globalThis.__levelsNow(), on: ticked() });
  }
  // A pipe takes the text in chunks: exit only once it is all written.
  await new Promise((done) => process.stdout.write(JSON.stringify(out), done));
  process.exit(0);
}

// A small XML reader for the page's own export: elements, attributes, text,
// `a > b` and descendant selectors — what parseBack asks of DOMParser.
function miniXml(text) {
  const unescape = (v) => v.replace(/&#(\d+);/g, (m, n) => String.fromCharCode(Number(n))).replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');
  const node = (tagName, attrs, parent) => ({ tagName, attrs, parent, children: [], text: '',
    get textContent() { return this.text + this.children.map((c) => c.textContent).join(''); },
    getElementsByTagName(tag) { return this.querySelectorAll(tag); },
    getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }, hasAttribute(k) { return k in this.attrs; },
    querySelectorAll(sel) {
      const steps = sel.split('>').map((x) => x.trim());
      const all = []; const walk = (n) => { for (const c of n.children) { all.push(c); walk(c); } }; walk(this);
      return all.filter((e) => { let cur = e; for (let i = steps.length - 1; i >= 0; i--) { if (!cur || cur.tagName !== steps[i]) return false; if (i > 0) cur = cur.parent; if (cur === this && i > 0) return false; } return true; });
    },
    querySelector(sel) { return this.querySelectorAll(sel)[0] ?? null; } });
  const doc = node('#document', {}, null);
  let cur = doc;
  let at = 0;
  for (const m of text.matchAll(/<(\/?)([\w-]+)((?:\s+[\w-]+="[^"]*")*)\s*(\/?)>/g)) {
    cur.text += unescape(text.slice(at, m.index).replace(/<\?[^>]*\?>/g, ''));
    at = m.index + m[0].length;
    if (m[1]) { cur = cur.parent; continue; }
    const attrs = {}; for (const a of m[3].matchAll(/([\w-]+)="([^"]*)"/g)) attrs[a[1]] = unescape(a[2]);
    const e = node(m[2], attrs, cur); cur.children.push(e);
    if (!m[4]) cur = e;
  }
  doc.documentElement = doc.children[0];
  return doc;
}

// Every string the page put on screen: text children, text set directly,
// trusted markup, and the title/placeholder attributes.
function renderedText() {
  const out = [];
  for (const e of created) {
    for (const c of e.children) if (typeof c === 'string') out.push(c);
    if (e._text) out.push(e._text);
    if (e._html) out.push(e._html);
    if (e.attrs.title) out.push(String(e.attrs.title));
    if (e.attrs.placeholder) out.push(String(e.attrs.placeholder));
  }
  return out.join('\n');
}

let failed = 0;
const fail = (msg) => { failed++; console.log('FAIL ' + msg); };
const runSteps = (locale, label) => {
  for (const st of globalThis.__STEPS) {
    for (const fn of ['build','check']) {
      if (typeof st[fn] !== 'function') continue;
      try { st[fn](); }
      catch (e) { fail(`[${locale}${label}] ${st.id}.${fn}: ${e.constructor.name}: ${e.message}`); }
    }
  }
};

const xmls = {};
let resource = null;
for (const locale of LOCALES) {
  // The defaults, as a first visit sees them.
  load(locale, null);
  resource = globalThis.window.SETUP_L10N;
  runSteps(locale, '');
  // Every question asked, then exported.
  const page = load(locale, answers(globalThis.__FEATURES));
  runSteps(locale, ' answered');
  try { xmls[locale] = page.exportXml(); }
  catch (e) { fail(`[${locale}] exportXml: ${e.constructor.name}: ${e.message}`); }

  const s = resource[locale].s;
  if (globalThis.document.documentElement.lang !== locale) fail(`[${locale}] <html lang> is "${globalThis.document.documentElement.lang}"`);
  if (globalThis.document.title !== s.setupTitle) fail(`[${locale}] title is "${globalThis.document.title}"`);
  for (const { k, e } of page.chrome['data-t']) if (e._text !== s[k]) fail(`[${locale}] data-t="${k}" reads "${e._text}"`);
  for (const { k, e } of page.chrome['data-th']) if (!e._html || !e._html.startsWith(s[k].split('{')[0])) fail(`[${locale}] data-th="${k}" not filled`);

  const text = renderedText();
  if (!text.includes(resource[locale].feature.calendarTab[0])) fail(`[${locale}] the features step does not show the ${locale} feature names`);
  if (locale !== 'fr') {
    // Each language's own name is the one thing every page shows as-is, and so is a national legal form
    // (#4535: "SARL — Société à responsabilité limitée" is the register's term in every language, as invoices print it).
    const legalForms = Object.values(globalThis.window.SETUP_REGISTRY.legalForms || {}).flat().map(e => `${e[1]} — ${e[2]}`);
    const shown = ['Français', 'Español', ...legalForms].reduce((t, n) => t.split(n).join(''), text);
    const fr = resource.fr;
    const leaks = [];
    // French text is the French value where it differs from English (a
    // string both share — "Admin", "WhatsApp" — is nobody's leak). Copied
    // verbatim into another locale, it still counts.
    const probe = (frValue, enValue, key) => {
      if (frValue === enValue) return;
      const longest = frValue.split(/\{\w+\}|<[^>]+>/).reduce((a, b) => b.length > a.length ? b : a, '');
      if (longest.trim().length >= 12 && shown.includes(longest)) leaks.push(`${key}: ${longest}`);
    };
    const en = resource.en;
    for (const [k, v] of Object.entries(fr.s)) probe(v, en.s[k], k);
    for (const [k, v] of Object.entries(fr.feature)) { probe(v[0], en.feature[k][0], k); probe(v[1], en.feature[k][1], k + 'Desc'); }
    if (leaks.length) fail(`[${locale}] French text rendered:\n  ${leaks.slice(0, 10).join('\n  ')}`);
    if (locale === 'en') {
      const accented = shown.split('\n').filter(l => /[àâçéèêîôûùœ«»]/i.test(l));
      if (accented.length) fail(`[en] accented French-looking text rendered:\n  ${accented.slice(0, 10).join('\n  ')}`);
    }
  }
}

// Which language a visitor gets: ?lang= wins, then the one chosen here
// before, then the browser's, then English.
for (const [expected, locale, opts] of [
  ['it', 'it', { browser:'de-DE', remembered:'es' }],
  ['es', null, { browser:'de-DE', remembered:'es' }],
  ['de', null, { browser:'de-AT' }],
  ['en', null, { browser:'pt-BR' }],
  ['en', 'xx', { browser:'ja' }],
]) {
  load(locale, null, opts);
  const got = globalThis.document.documentElement.lang;
  if (got !== expected) fail(`?lang=${locale} browser=${opts.browser} remembered=${opts.remembered}: got ${got}, want ${expected}`);
}

const reference = xmls.en;
if (!reference || !reference.includes('<deskilo-workspace version="3">')) fail('no XML exported');
for (const locale of LOCALES) if (xmls[locale] !== reference) fail(`[${locale}] exported XML differs from en`);

// #1330 — the features step shows every switch exactly once, under its
// process; the harness would still pass with an empty catalogue otherwise.
{
  load('en', null);
  const step = globalThis.__STEPS.find(s => s.id === 'features');
  const shown = [];
  const walk = (n) => { for (const c of (n.children || [])) { if (typeof c !== 'object') continue; if (c.tagName === 'INPUT') shown.push(c); walk(c); } };
  for (const k of step.build()) walk(k);
  if (shown.length !== globalThis.__FEATURES.length) fail(`the features step shows ${shown.length} switches for ${globalThis.__FEATURES.length} features`);
  const processes = globalThis.window.SETUP_PROCESSES.length;
  if (!processes) fail('the process catalogue is empty');
  console.log('processes:', processes);
}

// #3075 — every text input, select and textarea a step draws has a name a
// screen reader can announce: an aria-label, or a label around it.
{
  load('en', { name: 'Names Space' });
  const unnamed = [];
  const walk = (step, n, inLabel) => { for (const c of (n.children || [])) {
    if (typeof c !== 'object') continue;
    const control = ['SELECT', 'TEXTAREA'].includes(c.tagName)
      || (c.tagName === 'INPUT' && !['checkbox', 'radio', 'hidden'].includes(c.attrs.type));
    if (control && !inLabel && !c.attrs['aria-label'] && !c.attrs['aria-labelledby']) unnamed.push(step.id);
    const text = (n) => (n.children || []).map((k) => (typeof k === 'object' ? text(k) : String(k))).join('') + (n._text || '');
    if (c.tagName === 'BUTTON' && !/[\p{L}\p{N}]/u.test(text(c)) && !c.attrs['aria-label']) unnamed.push(step.id + ':button');
    walk(step, c, inLabel || c.tagName === 'LABEL'); } };
  for (const step of globalThis.__STEPS) for (const k of step.build()) if (k && typeof k === 'object') { if (k.tagName === 'LABEL') walk(step, k, true); walk(step, k, k.tagName === 'LABEL'); }
  const byStep = unnamed.reduce((m, id) => ({ ...m, [id]: (m[id] || 0) + 1 }), {});
  console.log('names: controls without a name per step:', JSON.stringify(byStep));
  if (unnamed.length) fail(`names: ${unnamed.length} controls have no accessible name (${JSON.stringify(byStep)})`);
  else console.log('names: every control is named');
}

// #3075 — touch targets: on a coarse pointer the chips, buttons, selects,
// inputs and the help symbols are at least 44 px.
{
  const rule = /@media\(pointer:coarse\)\{([^@]*?)\}\}/.exec(html);
  if (!rule || !/min-height:44px/.test(rule[1])) fail('targets: no 44 px minimum on a coarse pointer');
  else for (const sel of ['.step', '.chip', '.help', 'select', 'button']) if (!rule[1].split('{')[0].includes(sel)) fail(`targets: ${sel} is not in the 44 px rule`);
  // #3075 — the help links and the links of the intro keep their look and
  // gain the hit area: the ? link (16 px) through a 14 px halo, the text
  // links through padding their negative margin takes back.
  if (rule && !/\.helpq::after\{[^}]*inset:-14px/.test(rule[1])) fail('targets: the ? help link has no 44 px hit area');
  if (rule && !/\[data-th\] a\{[^}]*padding:12px 0;margin:-12px 0/.test(rule[1])) fail('targets: the intro links have no 44 px hit area');
  console.log('targets: a coarse pointer gets 44 px targets');
}

// #3075 — the identity step asks for who the space is, not for server
// settings: at most nine controls outside the Avancé disclosure (#3549: the
// kind of business joined them, it is who the space is), and the server and
// network parameters inside it.
{
  load('en', { name: 'Advanced Space' });
  const step = globalThis.__STEPS.find((st) => st.id === 'identity');
  const isControl = (c) => ['SELECT', 'TEXTAREA'].includes(c.tagName) || (c.tagName === 'INPUT' && !['checkbox', 'radio', 'hidden'].includes(c.attrs.type));
  let outside = 0, inside = 0;
  const walk = (n, inDetails) => { for (const c of (n.children || [])) { if (typeof c !== 'object') continue; if (isControl(c)) (inDetails ? inside++ : outside++); walk(c, inDetails || c.tagName === 'DETAILS'); } };
  for (const k of step.build()) if (k && typeof k === 'object') { if (isControl(k)) outside++; walk(k, k.tagName === 'DETAILS'); }
  if (outside > 9) fail(`advanced: ${outside} controls on the identity step outside the Avancé disclosure (budget 9)`);
  if (inside < 8) fail(`advanced: only ${inside} controls inside the Avancé disclosure`);
  console.log(`advanced: identity shows ${outside} controls, ${inside} more behind Avancé`);
}

// #3075 — a finding that lives inside the Avancé disclosure never hides in a
// closed one: the findings of the network fields exist only for a workspace
// host, and for a host the disclosure is open.
{
  const advanced = (stored) => {
    load('en', stored);
    const step = globalThis.__STEPS.find((st) => st.id === 'identity');
    const find = (n) => { for (const c of (n.children || [])) { if (typeof c !== 'object') continue; if (c.tagName === 'DETAILS') return c; const r = find(c); if (r) return r; } return null; };
    let details = null;
    for (const k of step.build()) if (k && typeof k === 'object') { if (k.tagName === 'DETAILS') details = k; else details = details || find(k); }
    return { open: details ? 'open' in details.attrs : null, errors: step.check().filter((x) => x.lvl === 'err').map((x) => x.t) };
  };
  const host = advanced({ name: 'Host Space', network: { roles: 'workspace_host', homeUrl: 'http://not-https', homeKey: '' } });
  const plain = advanced({ name: 'Plain Space', network: { roles: 'combined', homeUrl: 'http://not-https', homeKey: '' } });
  if (host.open === null || plain.open === null) fail('advanced: the identity step has no disclosure');
  if (!host.errors.length) fail('advanced: a host with a bad home URL has no finding');
  if (host.errors.length && !host.open) fail('advanced: a finding inside the disclosure and the disclosure is closed');
  if (plain.errors.length) fail('advanced: a network finding exists without a workspace host: ' + plain.errors.join(' | '));
  if (plain.open) fail('advanced: the disclosure is open by default');
  console.log('advanced: a finding inside the disclosure always opens it');
}

// #2501 — the WebMCP tools, against a fake modelContext. An agent here is a
// function that calls the tools the page registered.
const fakeContext = () => {
  const tools = new Map();
  const ctx = { tools, registered: 0, aborted: 0,
    registerTool(def, { signal } = {}) {
      ctx.registered++;
      tools.set(def.name, def);
      signal?.addEventListener('abort', () => { ctx.aborted++; if (tools.get(def.name) === def) tools.delete(def.name); });
      return Promise.resolve();
    },
    call: async (name, input = {}) => tools.get(name).execute(input, {}) };
  return ctx;
};
{
  const eq = (a, b, what) => { if (JSON.stringify(a) !== JSON.stringify(b)) fail(`webmcp: ${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`); };
  const toolNames = ['list_parameters', 'get_answers', 'set_answer', 'set_answers', 'explain_parameter', 'diff_with_default', 'export_configuration', 'reset', 'seed_vat_rates'];

  // Registration happens once, with the nine tools.
  let ctx = fakeContext();
  load('en', null, { modelContext: ctx });
  eq([...ctx.tools.keys()], toolNames, 'registered tools');
  const wordless = (v) => Array.isArray(v) ? v.map(wordless) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).filter(([k]) => k !== 'description').map(([k, x]) => [k, wordless(x)])) : v;
  eq([...ctx.tools.values()].map(({ name, annotations, inputSchema }) => ({ name, annotations: annotations || null, inputSchema: wordless(inputSchema) })), JSON.parse(toolPin), 'the tools and their schemas (tool/setup/webmcp_tools.json)');
  eq(ctx.registered, toolNames.length, 'registerTool calls');
  const P = globalThis.window.__setup;

  // Unsupported environment: no throw, nothing registered, the page lives.
  load('en', null);
  eq(globalThis.window.WebMcp.register([]).supported, false, 'unsupported reports supported:false');
  eq(typeof globalThis.window.__setup.buildXml, 'function', 'page still exposes its surface');
  // A modelContext that throws never reaches the page.
  load('en', null, { modelContext: { registerTool() { throw new Error('boom'); } } });

  // The tool list and the page agree on every parameter, both ways.
  ctx = fakeContext();
  load('en', null, { modelContext: ctx });
  {
    const Pg = globalThis.window.__setup;
    const listed = (await ctx.call('list_parameters')).data.parameters.map(p => p.key);
    const leaves = [];
    const walk = (o, path) => {
      for (const [k, v] of Object.entries(o)) {
        const key = path ? `${path}.${k}` : k;
        if (key in Pg.PARAM_EXCLUDED) continue;
        if (v && typeof v === 'object' && !Array.isArray(v)) walk(v, key); else leaves.push(key);
      }
    };
    walk(Pg.DEFAULTS, '');
    const features = Pg.FEATURES.map(f => 'features.' + f[0]);
    const missing = leaves.filter(k => !listed.includes(k));
    if (missing.length) fail(`webmcp: answers in the page but not in list_parameters: ${missing.join(', ')} (add a PARAM_META row or a PARAM_EXCLUDED reason)`);
    const extra = listed.filter(k => !leaves.includes(k) && !features.includes(k));
    if (extra.length) fail(`webmcp: list_parameters offers answers the page does not have: ${extra.join(', ')}`);
    const lacking = features.filter(k => !listed.includes(k));
    if (lacking.length) fail(`webmcp: features missing from list_parameters: ${lacking.join(', ')}`);
    const noWords = Pg.PARAM_META.filter(m => !(m[1] in globalThis.window.SETUP_L10N.en.s)).map(m => m[0]);
    if (noWords.length) fail(`webmcp: PARAM_META rows whose label key is not in the l10n resource: ${noWords.join(', ')}`);
    console.log('webmcp parameters:', listed.length, '(' + features.length + ' features)');

    // set_answer validates like the UI.
    let r = await ctx.call('set_answer', { key: 'granularity', value: 'quarterly' });
    if (r.ok || r.error.code !== 'validation_error' || !r.error.allowed?.includes('half_day')) fail('webmcp: invalid granularity is not a validation_error with the allowed set');
    r = await ctx.call('set_answer', { key: 'brandColor', value: 'blue' });
    if (r.ok) fail('webmcp: brandColor "blue" accepted');
    r = await ctx.call('set_answer', { key: 'nope', value: 1 });
    if (r.ok || r.error.code !== 'not_found') fail('webmcp: unknown key is not not_found');
    r = await ctx.call('set_answer', { key: 'sites', value: [] });
    if (r.ok || r.error.code !== 'unsupported') fail('webmcp: a collection is not refused as unsupported');

    // A REQUIRES violation names the parent.
    await ctx.call('set_answer', { key: 'features.bookingPolicies', value: false });
    r = await ctx.call('set_answer', { key: 'policies.allowPast', value: true });
    if (r.ok || r.error.code !== 'requires_feature' || r.error.requires !== 'features.bookingPolicies' || !r.error.message.includes(Pg.featureTitle('bookingPolicies'))) fail('webmcp: a gated question does not name its feature');
    r = await ctx.call('set_answer', { key: 'features.bookingPolicies', value: true });
    r = await ctx.call('set_answer', { key: 'policies.allowPast', value: true });
    if (!r.ok || Pg.S.policies.allowPast !== true) fail('webmcp: a gated question is refused with its feature on');

    // A switch turns its parents on and says so.
    await ctx.call('reset');
    r = await ctx.call('set_answer', { key: 'features.vatReport', value: true });
    if (!r.ok || !('features.vatDeclarations' in r.data.also_changed || 'features.vatManagement' in r.data.also_changed) && Pg.REQUIRES.vatReport) fail('webmcp: a switch does not report the parents it enabled');
    await ctx.call('reset');

    // set_answers is atomic.
    const before = JSON.stringify(Pg.S);
    r = await ctx.call('set_answers', { answers: { name: 'Atomic', country: 'ZZ', dayStart: 'noon' } });
    if (r.ok || r.error.errors?.length !== 2) fail('webmcp: set_answers does not list one error per refused key');
    eq(JSON.stringify(Pg.S), before, 'a refused set_answers leaves the state untouched');

    // Secrets are masked.
    await ctx.call('set_answer', { key: 'einvoice.token', value: 'sekret' });
    const got = (await ctx.call('get_answers')).data.answers['einvoice.token'];
    if (got === 'sekret') fail('webmcp: a secret is returned by get_answers');
    await ctx.call('reset');
    eq((await ctx.call('diff_with_default')).data.differences, [], 'no difference after reset');
  }

  // The representative questionnaire: the tools and the UI give one export.
  {
    const run = async () => {
      const c = fakeContext();
      const page = load('en', null, { modelContext: c });
      const rates = globalThis.window.__setup.VAT_RATES.FR.map(([label, percent]) => ({ label, percent }));
      const r1 = await c.call('set_answers', { answers: {
        name: 'Agent Space', country: 'FR', vatRegime: 'registered', vatId: 'FR12345678901', regNumber: 'RCS 1', street: '1 Rue', postal: '34000', city: 'Montpellier',
        'features.moneyTab': false, 'features.services': false, 'features.workingHours': true, 'features.bookingPolicies': true, 'features.kioskMode': true, 'policies.allowPast': true } });
      if (!r1.ok) fail('webmcp: representative answers refused: ' + JSON.stringify(r1.error));
      const r2 = await c.call('seed_vat_rates');
      if (!r2.ok) fail('webmcp: seed_vat_rates refused');
      // #4497 — the rates the agent seeded carry their own keys, what a service names
      else if (!(r2.data.rates || []).length || (r2.data.rates || []).some((r) => !/^vat-\d+$/.test(r.key || ''))) fail('webmcp: seeded rates without their keys: ' + JSON.stringify(r2.data.rates));
      const exported = await c.call('export_configuration', { format: 'xml' });
      return { exported, rates, page };
    };
    const { exported, rates } = await run();
    if (!exported.ok) fail('webmcp: export refused: ' + JSON.stringify(exported.error));
    else {
      // What clicking the same answers leaves in storage, loaded as a visit.
      const ui = load('en', { name: 'Agent Space', country: 'FR', vatRegime: 'registered', vatId: 'FR12345678901', regNumber: 'RCS 1', street: '1 Rue', postal: '34000', city: 'Montpellier',
        features: { moneyTab: false, services: false, workingHours: true, bookingPolicies: true, kioskMode: true }, policies: { allowPast: true }, vatRates: rates });
      eq(exported.data.text, ui.exportXml(), 'the tools export equals the UI export for the same answers');
    }
    // The export refuses while a blocking finding remains.
    const c = fakeContext();
    load('en', null, { modelContext: c });
    const blocked = await c.call('export_configuration');
    if (blocked.ok || blocked.error.code !== 'blocked') fail('webmcp: export of an unnamed space is not blocked');
  }

  // A language switch re-registers with the new words.
  {
    const c = fakeContext();
    load('en', null, { modelContext: c });
    const english = c.tools.get('get_answers').description;
    globalThis.window.__setup.setLang('de');
    eq(c.registered, 2 * toolNames.length, 'registerTool calls after a language switch');
    eq(c.aborted, toolNames.length, 'tools unregistered by the language switch');
    eq([...c.tools.keys()], toolNames, 'tools after a language switch');
    if (c.tools.get('get_answers').description === english) fail('webmcp: the description did not follow the language');
    if (c.tools.get('get_answers').description !== globalThis.window.SETUP_L10N.de.s.webmcpGetAnswers) fail('webmcp: the German description is not the German string');
  }
}
// #2868 — the questions step round-trips: the answers and the levels the
// switches reach come back from the file the page exported, and a file
// made without the step carries no profile.
{
  const page = load('en', { name: 'Profile Space' });
  if (page.exportXml().includes('<profile')) fail('profile: exported although no question was answered');
  globalThis.__answer('issue_invoices', true);
  globalThis.__answer('vat_registered', true);
  globalThis.__answer('door_tablet', true);
  const P = globalThis.window.__setup;
  const levels = JSON.stringify(globalThis.__levelsNow());
  const answers = JSON.stringify(P.S.journey.answers);
  const first = page.exportXml();
  // #3703 — an answer the owner gave says so (source="owner")
  if (!first.includes('<answer question="vat_registered" value="true" source="owner"/>') || !first.includes('<level of="tax" value="vat"/>')) fail('profile: the export lacks the answers or the levels');
  P.reset();
  globalThis.DOMParser = class { parseFromString(text) { return miniXml(text); } };
  globalThis.__parseBack(first);
  if (JSON.stringify(globalThis.__levelsNow()) !== levels) fail(`profile: levels after import ${JSON.stringify(globalThis.__levelsNow())}, want ${levels}`);
  const back = Object.fromEntries(Object.entries(P.S.journey.answers).filter(([, v]) => v));
  if (JSON.stringify(back) !== answers) fail(`profile: answers after import ${JSON.stringify(back)}, want ${answers}`);
  if (page.exportXml() !== first) fail('profile: the re-exported file differs from the imported one');
  else console.log('profile: round-trips');
  // #3703 — a file's own source text is never written back: only a source the page knows travels on.
  P.reset();
  globalThis.__parseBack(first.replace('source="owner"', 'source="owner&quot;/&gt;&lt;evil/&gt;"'));
  if (/evil/.test(page.exportXml())) fail('profile: a crafted answer source travelled into the export');
  // With the guide switched off the page is as before: no questions step.
  load('en', { name: 'Off Space', features: { setupGuide: false } });
  if (globalThis.__STEPS.find((st) => st.id === 'levels').applies()) fail('profile: the questions step shows with setupGuide off');
}
// #3704 — a preset keeps the additions its levels carried: Complet switches on the tablet at the door, the reminders
// and the stock as it always did; the export names each addition and says catalogue 2.
{
  const page = load('en', { name: 'Preset Space' });
  globalThis.__answer('issue_invoices', true);
  globalThis.__applyPreset('complet');
  const F = globalThis.window.__setup.S.features;
  for (const k of ['kioskMode', 'dunning', 'paymentReminders', 'carnets', 'reportLayouts']) if (!F[k]) fail(`additions: Complet left ${k} off`);
  const xml = page.exportXml();
  if (!xml.includes('<profile catalogue="2"') || !xml.includes('<addition id="door_tablet" value="on"/>')) fail('additions: the export lacks catalogue 2 or the door tablet');
  else console.log('additions: Complet keeps its additions; the export names them');
}
// #2868 — the switches are the expert view: the questions are the way
// through, and every way to the features step still arrives there.
{
  const steps = () => globalThis.__applicable();
  const page = load('en', { name: 'Expert Space' });
  if (steps().includes('features') || !steps().includes('levels')) fail(`expert: the default path is ${steps().join(',')}`);
  if (!page.byId.expertview || page.byId.expertview.checked) fail('expert: the expert switch is on by default');
  const levels = globalThis.__STEPS.find((st) => st.id === 'levels');
  const next = steps()[steps().indexOf('levels') + 1];
  if (next === 'features') fail('expert: the questions lead to the switches');
  // A "needs the feature" note, a finding, the rail: they all go() there.
  globalThis.__go('features');
  if (globalThis.__cur() !== 'features' || !steps().includes('features')) fail('expert: following a link to the features step does not open it');
  if (!page.byId.expertview.checked) fail('expert: the switch does not show the expert view open');
  globalThis.__setExpert(false);
  if (steps().includes('features') || globalThis.__cur() !== 'levels') fail(`expert: closing the expert view leaves ${globalThis.__cur()}`);
  // The levels step offers it too.
  const shown = [];
  const walk = (n) => { for (const c of (n.children || [])) { if (typeof c !== 'object') continue; if (c.tagName === 'BUTTON') shown.push(c); walk(c); } };
  for (const k of levels.build()) if (k && typeof k === 'object') { if (k.tagName === 'BUTTON') shown.push(k); walk(k); }
  if (!shown.some((b) => b._text === globalThis.window.SETUP_L10N.en.s.levelsExpertOpen || b.children.includes(globalThis.window.SETUP_L10N.en.s.levelsExpertOpen))) fail('expert: the questions step does not offer the expert view');
  // A link straight to the step (the guide, a colleague) opens it.
  load('en', { name: 'Linked Space' }, { search: 'step=features' });
  if (globalThis.__cur() !== 'features' || !steps().includes('features')) fail('expert: ?step=features does not open the expert view');
  // With the guide off, the switches are the way through, as before.
  const off = load('en', { name: 'Off Space', features: { setupGuide: false } });
  if (!steps().includes('features')) fail('expert: the features step is hidden with setupGuide off');
  if (off.byId.expertwrap.style.display !== 'none') fail('expert: the expert switch shows with setupGuide off');
  console.log('expert: the switches are the expert view; links open it');
}
// #3075 — the first screen asks the business question: the questions come
// before the identity, the explanation of the file and the badge legend sit
// behind a disclosure, the expert checkboxes wait for the second step, and
// the sticky bar's primary action is the next step — the export appears at
// the last one.
{
  const page = load('en', { name: 'Entry Space' });
  const ids = globalThis.__applicable();
  if (ids[0] !== 'levels' || ids[1] !== 'identity') fail(`entry: the steps start ${ids.slice(0, 3).join(',')}`);
  const s = globalThis.window.SETUP_L10N.en.s;
  const drawn = (n) => (n.children || []).some((c) => typeof c === 'object' && (c.attrs?.class === 'legend' || drawn(c)));
  if (drawn(page.byId.form)) fail('entry: the badge legend is drawn inside the first step');
  if (page.byId.expertwrap.style.display !== 'none' || page.byId.allwrap.style.display !== 'none') fail('entry: the expert checkboxes show on the first step');
  if (page.byId.primary._text !== s.setupNext + ' ›') fail(`entry: the first step's primary action reads "${page.byId.primary._text}"`);
  globalThis.__go('identity');
  if (page.byId.expertwrap.style.display === 'none' || page.byId.allwrap.style.display === 'none') fail('entry: the expert checkboxes never show');
  globalThis.__go(ids[ids.length - 1]);
  if (!(page.byId.primary._text || '').includes(s.setupExportXml)) fail(`entry: the last step's primary action reads "${page.byId.primary._text}"`);
  // The explanation of the file is a disclosure, not the page's opening.
  const header = html.slice(html.indexOf('<header>'), html.indexOf('</header>'));
  const how = header.indexOf('<details');
  if (how < 0 || ['setupIntroHtml', 'setupGuideHtml', 'setupSecretsHtml', 'setupDemoHtml', 'id="legend"'].some((k) => header.indexOf(k) < how)) fail('entry: the file explanation and the legend are not behind the header disclosure');
  console.log('entry: questions first, the explanation behind a disclosure, next as the primary action');
}
// #3076 — the questions open from what the space already does, and "not
// sure yet" is a third answer that keeps the safe level and says what stays
// there; answering for real replaces it.
{
  const lv = globalThis.window?.SETUP_LEVELS;
  const features = {};
  const upTo = (process, id) => { const pr = lv.processes.find((x) => x.key === process); for (const l of pr.levels) { l.features.forEach((k) => { features[k] = true; }); if (l.id === id) break; } };
  upTo('money', 'invoices'); upTo('tax', 'vat'); upTo('bookings', 'resources');
  load('en', { name: 'Prefilled Space', features });
  const asked = () => Object.entries(globalThis.__shown()).filter(([, v]) => v).map(([q]) => q).sort().join(',');
  const want = 'issue_invoices,members_owe_money,several_rooms_or_sites,vat_registered';
  if (asked() !== want) fail(`prefill: a configured space opens with "${asked()}", not "${want}"`);
  const before = JSON.stringify(globalThis.__levelsNow());
  globalThis.__unknown('pay_online');
  const note = globalThis.__note('pay_online');
  const s = globalThis.window.SETUP_L10N.en;
  if (note !== s.journey.s.setupChoicesNeedsDecision) fail(`unknown: the note reads "${note}"`);
  if (!globalThis.window.__setup.findings().some(x=>x.lvl==='err'&&x.t===note)) fail('unknown: export must be blocked until resolved');
  if (JSON.stringify(globalThis.__levelsNow()) !== before) fail('unknown: "not sure yet" moved a level the space has');
  globalThis.__answer('pay_online', true);
  if (globalThis.__note('pay_online') !== '') fail('unknown: answering for real leaves the note');
  globalThis.__unknown('pay_online');
  if (!globalThis.__shown().pay_online) fail('unknown: uncertainty changed an existing yes to no');
  globalThis.__answer('pay_online', true);
  globalThis.__chooseLevel('bookings','resources');
  globalThis.__answer('approve_bookings', false);
  if (globalThis.__levelsNow().bookings !== 'resources') fail('manual: another answer discarded a deliberate level');
  console.log('prefill: uncertainty preserves the answer and blocks export; deliberate levels survive other answers');
}
// #3075 — one stepper: the rail draws the steps that apply, in the order the
// counter counts them, on every step.
{
  const page = load('en', { name: 'Stepper Space' });
  const ids = globalThis.__applicable();
  for (const id of ids) {
    globalThis.__go(id);
    const chips = page.byId.rail.children.filter((c) => typeof c === 'object');
    if (chips.length !== ids.length) fail(`stepper: ${chips.length} chips for ${ids.length} steps at ${id}`);
  }
  console.log('stepper: the rail and the counter list the same steps');
}
// #2924 — one pure normalize() repairs the answers on every save and every
// load; drawing a step never writes. So the WebMCP tools, which compute
// their blocking findings without drawing anything, see what the screen
// shows once drawn, and a stored answer is repaired before any step runs.
{
  const same = (a, b, what) => { if (JSON.stringify(a) !== JSON.stringify(b)) fail(`normalize: ${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`); };
  const c = fakeContext();
  load('en', { name: 'Normal Space', domains: { payment: { on: true, required: '0', ownerSignOff: false } } }, { modelContext: c });
  const P = globalThis.window.__setup;
  const domainErr = globalThis.window.SETUP_L10N.en.s.rolesErrDomain.split('{')[0];
  const errs = () => P.findings().filter((x) => x.lvl === 'err').map((x) => x.t);
  if (!errs().some((t) => t.startsWith(domainErr))) fail('normalize: the fixture lacks its blocking domain finding');
  const r = await c.call('set_answers', { answers: { 'features.moneyTab': false } });
  if (!r.ok) fail('normalize: set_answers refused: ' + JSON.stringify(r.error));
  const tools = r.data.blocking_findings;
  globalThis.__setMode(true); // every step drawn, as the screen shows them
  same(tools, errs(), 'blocking_findings after set_answers vs the drawn screen');
  if (tools.some((t) => t.startsWith(domainErr))) fail('normalize: a card whose switch is off still blocks');
  // A reset that cannot follow the number's date, repaired on load.
  load('en', { name: 'Numbered Space', numbering: { prefix: 'F-', datePart: 'none', digits: '4', reset: 'monthly' } });
  const Q = globalThis.window.__setup;
  if (globalThis.__cur() === 'legal') fail('normalize: the legal step was drawn');
  same(Q.S.numbering.reset, 'never', 'numbering.reset after load');
  // Pure: the answers handed in are not touched.
  const given = { ...Q.S, numbering: { ...Q.S.numbering, datePart: 'year', reset: 'monthly' } };
  const out = Q.normalize(given);
  same([given.numbering.reset, out.numbering.reset], ['monthly', 'yearly'], 'normalize copies, never mutates');
  console.log('normalize: the tools and the screen read the same answers');
}
// #2925 — the page's own round trip is its answers, written once as a typed
// tree and read back by readTree(): every answer set exports, loads and
// exports again to the same bytes.
{
  // load() puts the stub DOMParser back; the reader goes in after it.
  const reads = () => { globalThis.DOMParser = class { parseFromString(t) { return miniXml(t); } }; };
  const sets = { ...EXPORT_MODES, harness: EXPORT_MODES.answered };
  for (const [mode, build] of Object.entries(sets)) {
    const page = load('en', build(globalThis.__FEATURES));
    for (const q of EXPORT_ANSWERS[mode] || []) globalThis.__answer(q, true);
    const first = page.exportXml();
    globalThis.window.__setup.reset();
    reads();
    globalThis.__parseBack(first);
    if (page.exportXml() !== first) fail(`answers: ${mode}: export -> load -> export differs`);
  }
  // A new scalar answer is a DEFAULTS entry and a PARAM_META row, and
  // travels with no export or import line of its own.
  const patch = (s) => s.replace('const DEFAULTS={\n', "const DEFAULTS={\n synthetic:'',\n")
    .replace('const PARAM_META=[\n', "const PARAM_META=[\n ['synthetic','identityName','text'],\n");
  const page = load('en', { name: 'Synthetic Space', synthetic: 'kept' }, { patch });
  const P = globalThis.window.__setup;
  if (!('synthetic' in P.DEFAULTS)) fail('answers: the synthetic parameter was not patched in');
  const first = page.exportXml();
  P.reset();
  reads();
  if (P.S.synthetic !== '') fail('answers: reset kept the synthetic answer');
  globalThis.__parseBack(first);
  if (P.S.synthetic !== 'kept') fail(`answers: the synthetic answer came back as ${JSON.stringify(P.S.synthetic)}`);
  if (page.exportXml() !== first) fail('answers: the synthetic answer does not round-trip');
  // Each rule of migrate(), on answers as a page before it stored them.
  const m = globalThis.__migrate({ policies: { gridHours: true }, perms: { admin: ['manageMembers'] }, vatExigibility: 'payment', vatPeriod: 'biennial' });
  if (m.policies.outsideHours !== 'walkup_only' || 'gridHours' in m.policies) fail('migrate: gridHours');
  if (!m.perms.admin.includes('viewAnalytics') || m.permsV !== 2) fail('migrate: the permissions added by #2331');
  if (m.vatExigibility !== 'cash' || m.vatPeriod !== 'quarter') fail('migrate: the tax point or the period');
  // Files written before #2925: every legacy shape loads, through the
  // frozen parseLegacySetup and migrate(), to the state the page's own
  // parseBack reached before (pinned as JSON from that page). A key the
  // pin lacks is a later default and may be added.
  // #4497: a service's VAT percentage reads as the key of the first rate with it
  // (the pins say vatKey: 'vat-1', the Standard 20 % rate).
  const within = (got, want, at) => {
    if (want && typeof want === 'object') {
      if (!got || typeof got !== 'object' || Array.isArray(want) !== Array.isArray(got)) return [at];
      if (Array.isArray(want) && want.length !== got.length) return [at + '.length'];
      return Object.keys(want).flatMap((k) => within(got[k], want[k], at + '.' + k));
    }
    return got === want ? [] : [`${at}: ${JSON.stringify(got)} != ${JSON.stringify(want)}`];
  };
  const shapes = fixtureNames;
  for (const name of shapes) {
    load('en', null);
    globalThis.window.__setup.reset();
    reads();
    globalThis.__parseBack(fixture(name + '.xml'));
    const off = within(globalThis.window.__setup.S, JSON.parse(fixture(name + '.json')), name);
    if (off.length) fail(`answers: ${name} loads differently:\n  ${off.slice(0, 8).join('\n  ')}`);
  }
  if (shapes.length < 5) fail(`answers: ${shapes.length} legacy fixtures`);
  console.log(`answers: round-trip; ${shapes.length} legacy files load as before`);
}
// #3904 — the e-invoice tokens stay in the tab: the browser's storage never
// holds one (nor keeps one an earlier page stored), the agent's export names
// them masked, and the page's own download carries them.
{
  const c = fakeContext();
  const page = load('en', { name: 'Token Space', features: { invoicing: true }, einvoice: { url: 'https://pa.example/api', token: 'T-OLD-STORED' } }, { modelContext: c });
  const P = globalThis.window.__setup;
  const kept = () => page.store['deskilo-setup-v1'] || '';
  if (kept().includes('T-OLD-STORED')) fail('secrets: a token an earlier page stored is still in storage');
  if (P.S.einvoice.token) fail('secrets: a stored token came back after a reload');
  P.set('einvoice.token', 'T-TYPED-NOW');
  P.set('einvoice.customerToken', 'T-CUSTOMER');
  P.save();
  if (P.S.einvoice.token !== 'T-TYPED-NOW') fail('secrets: the typed token is not kept for the session');
  if (kept().includes('T-TYPED-NOW') || kept().includes('T-CUSTOMER')) fail('secrets: a typed token reached storage');
  if (!kept().includes('pa.example')) fail('secrets: the answers around the token were not stored');
  const r = await c.call('export_configuration', {});
  if (!r.ok) fail('secrets: the agent export refused: ' + JSON.stringify(r.error));
  else {
    if (r.data.text.includes('T-TYPED-NOW') || r.data.text.includes('T-CUSTOMER')) fail('secrets: the agent export carries a token');
    if (!r.data.text.includes('***')) fail('secrets: the agent export does not show the masked token');
    if (JSON.stringify(r.data.masked) !== JSON.stringify(['einvoice.token', 'einvoice.customerToken'])) fail('secrets: masked lists ' + JSON.stringify(r.data.masked));
  }
  if (P.S.einvoice.token !== 'T-TYPED-NOW') fail('secrets: the agent export changed the answer');
  if (!page.exportXml().includes('T-TYPED-NOW')) fail('secrets: the download lacks the token');
  console.log('secrets: tokens stay in the tab; the agent export masks them');
}
// #3889 — the payment term is the business's own only when somebody wrote it,
// whatever the number: the starting value typed stays stated after a reload
// from the browser's storage and through the answers file; an untouched
// starting value is left out of the export.
{
  const exportsTerm = (xml) => /name="first_after_days"/.test(xml || '');
  const reads = () => { globalThis.DOMParser = class { parseFromString(t) { return miniXml(t); } }; };
  const start = (stated) => {
    const base = EXPORT_MODES.answered(globalThis.__FEATURES);
    return { ...base, reminders: { ...base.reminders, firstDays: 0, firstDaysStated: stated } };
  };
  // the page's own starting value, as a fresh page shows it
  load('en', { name: 'Term Space' });
  const startingDays = globalThis.window.__setup.DEFAULTS.reminders.firstDays;
  const at = (stated) => { const s = start(stated); s.reminders.firstDays = startingDays; if (!stated) delete s.reminders.firstDaysStated; return s; };
  let page = load('en', at(false));
  if (exportsTerm(page.exportXml())) fail('term: an untouched starting value was exported as the business\'s term');
  page = load('en', at(true));
  if (!exportsTerm(page.exportXml())) fail('term: the starting value typed was not exported');
  globalThis.window.__setup.save();
  const kept = JSON.parse(page.store['deskilo-setup-v1']);
  page = load('en', kept);
  if (globalThis.window.__setup.S.reminders.firstDaysStated !== true) fail('term: the statement did not survive a reload');
  const file = page.exportXml();
  if (!exportsTerm(file)) fail('term: after a reload the typed starting value was not exported');
  globalThis.window.__setup.reset();
  reads();
  globalThis.__parseBack(file);
  if (!exportsTerm(page.exportXml())) fail('term: the statement did not survive the answers file');
  console.log('term: a typed starting value stays stated through a reload and the answers file; an untouched one is left out');
}
// #4497 — a service keeps the VAT rate it was given, by the rate's own key: two 0 % rates (one zero-rated, one
// exempt for a reason of the list) and a service on each export each service on its own rate with its own
// treatment, and come back so from the answers file; a service whose rate was removed, a 0 % rate without its
// treatment, and an exempt rate without its reason block the export, naming the service or the rate.
{
  const reads = () => { globalThis.DOMParser = class { parseFromString(t) { return miniXml(t); } }; };
  const answers = () => {
    const base = EXPORT_MODES.answered(globalThis.__FEATURES);
    return { ...base, language: 'fr',
      vatRates: [{ key: 'vat-1', label: 'Standard', percent: '20', group: 'standard', validFrom: '' },
        { key: 'vat-2', label: 'Zero-rated', percent: '0', group: 'standard', validFrom: '', category: 'Z', reason: '' },
        { key: 'vat-3', label: 'Exempt', percent: '0', group: 'standard', validFrom: '', category: 'E', reason: 'VATEX-EU-132' }],
      services: [{ name: 'Export desk', price: '10', vatKey: 'vat-2', supply: 'property' },
        { name: 'Training', price: '20', vatKey: 'vat-3', supply: 'property' }] };
  };
  // what the configuration (the app's import) says: each service's rate, each rate's category and reason
  const configured = (xml) => {
    const cfg = String(xml || '').split('<setup>')[0];
    const services = cfg.slice(cfg.indexOf('<field name="services" type="array">'));
    const svc = {};
    for (const m of services.matchAll(/<field name="name" type="string" value="([^"]*)"\/>[\s\S]*?<field name="vat_rate" type="(?:string" value="([^"]*)"|null)/g)) if (!(m[1] in svc)) svc[m[1]] = m[2] ?? null;
    const rates = {};
    for (const m of cfg.matchAll(/<field name="category" type="string" value="(\w)"\/>\s*<field name="exemption_reason" type="string" value="([^"]*)"\/>[\s\S]*?<field name="label" type="string" value="([^"]*)"/g)) rates[m[3]] = [m[1], m[2]];
    return { svc, rates };
  };
  const blockers = () => globalThis.window.__setup.findings().filter((x) => x.lvl === 'err').map((x) => x.t);
  let page = load('en', answers());
  const first = page.exportXml();
  let got = configured(first);
  if (got.svc['Export desk'] !== 'Zero-rated' || got.svc['Training'] !== 'Exempt') fail('vat identity: a service is exported on another rate: ' + JSON.stringify(got.svc));
  if (got.rates['Zero-rated']?.[0] !== 'Z' || got.rates['Zero-rated']?.[1] !== '') fail('vat identity: the zero-rated rate: ' + JSON.stringify(got.rates['Zero-rated']));
  if (got.rates['Exempt']?.[0] !== 'E' || got.rates['Exempt']?.[1] !== globalThis.window.__setup.L10N_TEXT('fr', 'vatex132Text')) fail('vat identity: the exempt rate and its reason in the business\'s language: ' + JSON.stringify(got.rates['Exempt']));
  if (got.rates['Standard']?.[0] !== 'S') fail('vat identity: a positive rate is not standard');
  globalThis.window.__setup.reset();
  reads();
  globalThis.__parseBack(first);
  got = configured(page.exportXml());
  if (got.svc['Export desk'] !== 'Zero-rated' || got.svc['Training'] !== 'Exempt') fail('vat identity: the answers file loses a service\'s rate: ' + JSON.stringify(got.svc));
  // a rate removed: the export is refused, naming the service
  const removed = answers();
  removed.vatRates = removed.vatRates.filter((r) => r.key !== 'vat-3');
  load('en', removed);
  const named = blockers().filter((t) => t.includes('Training'));
  if (!named.length) fail('vat identity: a service whose rate was removed does not block the export by its name: ' + blockers().join(' | '));
  if (blockers().some((t) => t.includes('Export desk'))) fail('vat identity: a service on its rate is blocked');
  // a 0 % rate without its treatment, an exempt one without its reason
  const open = answers();
  open.vatRates[1].category = ''; open.vatRates[2].reason = '';
  load('en', open);
  if (!blockers().some((t) => t.includes('Zero-rated'))) fail('vat identity: a 0 % rate without its treatment does not block, by its name');
  if (!blockers().some((t) => t.includes('Exempt'))) fail('vat identity: an exempt rate without its reason does not block, by its name');
  // a reason of another category is not kept, and a positive rate takes none
  const odd = answers();
  odd.vatRates[2].reason = 'VATEX-EU-O'; odd.vatRates[0].category = 'E'; odd.vatRates[0].reason = 'VATEX-EU-132';
  load('en', odd);
  const S = globalThis.window.__setup.S;
  if (S.vatRates[2].reason !== '' || S.vatRates[0].category !== 'S' || S.vatRates[0].reason !== '') fail('vat identity: a reason outside its category\'s list was kept: ' + JSON.stringify(S.vatRates));
  console.log('vat identity: each service keeps its own rate through the export and the answers file; a missing rate, treatment or reason blocks by name');
}
// #3075 — a fresh page with only the name typed produces no blocker: a
// default is not an answer, and blocks nothing until the owner changes it.
{
  load('en', { name: 'Fresh Space' });
  const blockers = globalThis.window.__setup.findings().filter((x) => x.lvl === 'err').map((x) => x.t);
  if (blockers.length) fail('defaults: a fresh page with a name has blockers: ' + blockers.join(' | '));
  console.log('defaults: a fresh page with only a name has 0 blockers');
}
console.log('steps:', globalThis.__STEPS.length, '| features:', globalThis.__FEATURES.length);
console.log('locales:', LOCALES.join(','));
if (failed) { console.log(`\n${failed} failure(s)`); process.exit(1); }
console.log(`xml: byte-identical in ${LOCALES.length} locales (${reference.length} bytes)`);
console.log('every step build() and check() ran clean');
