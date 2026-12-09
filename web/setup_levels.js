// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup questionnaire's levels (#2868, #2926): the plain questions, the
// level of each process, the quick starts and the rules that turn answers
// into levels, with what the law of a country asks. Loaded before the steps
// that draw them (setup_steps.js), after the page's own script, whose state
// and helpers it uses; it never writes but through set()/setMany().
'use strict';
// The level of each process, the quick starts
// and the rules that turn answers into levels: generated from the app's
// setup_levels.dart (setup_catalogue.js), so this page recommends exactly
// what the app's levels screen does; the words are the app's own. What the
// law of a country asks comes from the bundled tax reference rows.
const LEVELS=window.SETUP_LEVELS||{questions:[],processes:[],presets:{},rules:{},evidence:{}};
const OBLIGATIONS=window.SETUP_OBLIGATIONS||{};
const jw=(group,key)=>L10N[LANG]?.journey?.[group]?.[key]??L10N.en?.journey?.[group]?.[key]??key;
const JT=(key,params)=>{const s=jw('s',key);return params?s.replace(/\{(\w+)\}/g,(m,k)=>k in params?String(params[k]):m):s};
const VAT_NOTES={US:'vatNoteUS',CA:'vatNoteCA',CH:'vatNoteCH'};
// ------------------------------------------------------------------ levels (#2868)
const levelIds=p=>(LEVELS.processes.find(x=>x.key===p)?.levels||[]).map(l=>l.id);
const levelRank=(p,id)=>levelIds(p).indexOf(id);
// The first rule of each process that holds: a rule without questions
// always does — recommendSetupLevels, read from the same rules.
// A rule may hold only for a business that books places (places:true) or books
// none (places:false) — recommendSetupLevels(booksPlaces:) (#3702).
function recommendLevels(answers,booksPlaces=!!S.features.placeBooking){const out={};for(const[p,rules]of Object.entries(LEVELS.rules)){const r=rules.find(x=>(x.places===undefined||x.places===booksPlaces)&&(!x.any.length||x.any.some(q=>answers[q]===true)));out[p]={level:r.level,reason:r.reason}}return out}
// The processes whose rules name a question: one answer recomputes only these.
const processesNaming=q=>new Set(Object.entries(LEVELS.rules).filter(([,rules])=>rules.some(r=>r.any.includes(q))).map(([p])=>p));
// Each process's level as the switches say: the highest whose switches and
// every lower level's are all ticked — currentSetupLevels.
function levelsNow(){const out={};for(const pr of LEVELS.processes){let reached=pr.levels[0].id;for(const l of pr.levels){if(!l.features.every(k=>S.features[k]||!availableHere(k)))break;reached=l.id}out[pr.key]=reached}return out}
// #3300 — a switch the country does not offer is neither ticked nor
// unticked by a level and never holds one back.
// A level ticks its switches and every lower level's, and unticks the
// higher ones' — setupFeatureDelta. The expert view keeps every switch.
// applyLevels sets the switches of each [process, level] pair in a copy of
// them and writes it once, with `also`.
function applyLevels(pairs,also=[]){const f={...S.features};let used=false;
 for(const[p,id]of pairs){const pr=LEVELS.processes.find(x=>x.key===p);if(!pr)continue;const r=levelRank(p,id);pr.levels.forEach((l,i)=>l.features.forEach(k=>{if(k in f&&availableHere(k))f[k]=i<=r}));used=true}
 setMany([...also,['features',f],...(used?[['journey.used',true]]:[])])}
const chosenLevels=new Map();
function applyLevel(p,id){chosenLevels.set(p,id);applyLevels([[p,id]])}
// #3076 — the questions open from what the space already does: a question
// is yes where its evidence level is reached (setupQuestionEvidence) until
// the owner has answered; unresolved choices preserve the previous value.
function answersFromLevels(now){const out={};for(const q of LEVELS.questions){const e=LEVELS.evidence[q];out[q]=!!e&&levelRank(e.process,now[e.process])>=levelRank(e.process,e.level)}return out}
const shownAnswers=()=>S.journey.used?S.journey.answers:answersFromLevels(levelsNow());
const unknownQs=new Set();
function markUnknown(q){unknownQs.add(q)}
function unknownNote(q){return unknownQs.has(q)?JT('setupChoicesNeedsDecision'):''}
// #3703 — where an answer came from (ADR 0054): the owner's, assumed from what the space already does (before any
// answer), or given before answers kept their source (earlier); the profile writes it, the app offers it to confirm.
const ANSWER_SOURCES=['owner','kind','inferred','earlier'];
function answerSourceOf(q){if(unknownQs.has(q))return 'undecided';
 if(!S.journey.used)return shownAnswers()[q]===true&&LEVELS.evidence[q]?'inferred':'';
 const s=(S.journey.sources||{})[q];if(ANSWER_SOURCES.includes(s))return s;
 return S.journey.answers[q]===true?'earlier':''}
function sourceNote(q){const s=answerSourceOf(q);return s==='inferred'?JT('setupAnswerSourceInferred'):s==='earlier'?JT('setupAnswerSourceEarlier'):''}
const questionGroups=[
 ['bookings','setupChoicesBookings',['approve_bookings','several_rooms_or_sites','public_page']],
 ['money','setupChoicesMoney',['members_owe_money','issue_invoices','pay_online','vat_registered']],
 ['operations','setupChoicesOperations',['association','keep_books','tracks_purchases','door_tablet','organised']]
];
const openQuestionGroups=new Set(['bookings']);
function questionRows(){return questionGroups.map(([id,title,questions])=>{
 const d=h('details',{class:'adv',...(openQuestionGroups.has(id)?{open:''}:{})},h('summary',{},JT(title)),
 ...questions.flatMap(q=>[checkbox(jw('question',q),null,shownAnswers()[q]===true,v=>answerQuestion(q,v)),
 chip(JT('setupAnswerUnknown'),unknownQs.has(q),o=>{if(o)markUnknown(q);else unknownQs.delete(q)}),
 ...(unknownQs.has(q)?[h('p',{class:'hint'},unknownNote(q))]:sourceNote(q)?[h('p',{class:'hint'},sourceNote(q))]:[])]));
 d.ontoggle=()=>{d.open?openQuestionGroups.add(id):openQuestionGroups.delete(id)};return d})}
let levelsAdvancedOpen=false;
function advancedLevels(now,rec,preset){const d=h('details',{class:'adv',...(levelsAdvancedOpen?{open:''}:{})},h('summary',{},JT('setupChoicesAdvanced')),
 h('p',{},JT('setupLevelsPresets')),
 h('div',{class:'chips'},...Object.keys(LEVELS.presets).map(n=>chip(jw('preset',n),n===preset,()=>applyPreset(n)))),
 ...(chosenLevels.size?[h('p',{class:'hint'},JT('setupChoicesManual')),h('button',{class:'btn ghost',type:'button',onclick:()=>{chosenLevels.clear();applyLevels(Object.entries(recommendLevels(shownAnswers())).map(([p,r])=>[p,r.level]));render()}},JT('setupChoicesReset'))]:[]),
 ...LEVELS.processes.flatMap(pr=>[levelSelect(pr,now,rec),...additionRows(pr.key)]));
 d.ontoggle=()=>{levelsAdvancedOpen=d.open};return d}
// A recomputed level is never set below what a level that stays needs
// (holdRecomputedAtNeeds): money is not lowered under invoices while tax stays at vat.
function holdAtNeeds(pairs,named){const vec={...levelsNow()};pairs.forEach(([p,l])=>{vec[p]=l});
 for(const pr of LEVELS.processes){if(named.has(pr.key))continue;pr.levels.slice(0,levelRank(pr.key,vec[pr.key])+1).forEach(l=>{for(const[np,min]of Object.entries(l.needs||{}))if(named.has(np)&&levelRank(np,vec[np])<levelRank(np,min))vec[np]=min})}
 return pairs.map(([p])=>[p,vec[p]])}
function answerQuestion(q,v){unknownQs.delete(q);const a={...shownAnswers(),[q]:v},rec=recommendLevels(a);
 const named=processesNaming(q);applyLevels(holdAtNeeds(Object.entries(rec).filter(([p])=>named.has(p)).map(([p,r])=>[p,chosenLevels.get(p)??r.level]),named),[['journey.answers',Object.fromEntries(Object.entries(a).filter(([,x])=>x))],['journey.sources',{...(S.journey.sources||{}),[q]:'owner'}]])}
function applyPreset(name){chosenLevels.clear();for(const[p,l]of Object.entries(LEVELS.presets[name]||{}))chosenLevels.set(p,l);applyLevels([...chosenLevels]);
 // #3704 — a preset keeps the additions its levels carried, so it switches on what it always did
 for(const id of legacyAdditionsOf(LEVELS.presets[name]||{}))setAddition(id,true)}
// #3704 — the additions beside the levels: each on, off or custom ('partial') as the switches say; switched whole
const ADDITIONS=LEVELS.additions||[];
function additionState(a){const fs=a.features.filter(k=>k in S.features&&availableHere(k)),on=fs.filter(k=>S.features[k]).length;return !fs.length||on===0?'off':on===fs.length?'on':'partial'}
function setAddition(id,v){const a=ADDITIONS.find(x=>x.id===id);if(!a)return;for(const k of a.features)if(k in S.features&&availableHere(k))S.features[k]=v}
function legacyAdditionsOf(vec){const out=[];for(const[p,byLevel]of Object.entries(LEVELS.legacyAdditions||{}))for(const[l,ids]of Object.entries(byLevel))if(vec[p]&&levelRank(p,vec[p])>=levelRank(p,l))out.push(...ids);return out}
const ADDITION_WORDS={door_tablet:'DoorTablet',payment_reminders:'PaymentReminders',carnets:'Carnets',guest_passes:'GuestPasses',report_design:'ReportDesign',stock:'Stock'};
function additionRows(p){return ADDITIONS.filter(a=>a.process===p&&ADDITION_WORDS[a.id]).map(a=>{const st=additionState(a),w=ADDITION_WORDS[a.id];
 return checkbox(JT('setupAddition'+w),JT('setupAddition'+w+'Desc')+(st==='partial'?' '+JT('setupAdditionCustom'):''),st==='on',v=>{setAddition(a.id,v);save()})})}
const presetOf=now=>Object.keys(LEVELS.presets).find(n=>LEVELS.processes.every(pr=>LEVELS.presets[n][pr.key]===now[pr.key]))||'';
// What a vector lacks: each chosen level (and those below it) whose needs
// another process does not meet — setupVectorGaps.
function levelGaps(now){const out=[];for(const pr of LEVELS.processes){pr.levels.slice(0,levelRank(pr.key,now[pr.key])+1).forEach(l=>{for(const[np,min]of Object.entries(l.needs||{}))if(levelRank(np,now[np]??'')<levelRank(np,min))out.push(JT('setupLevelsGap',{level:jw('process',pr.key)+': '+jw('level',pr.key+'_'+l.id),needed:jw('process',np)+': '+jw('level',np+'_'+min)}))})}return out}
function obligationText(o){
 if(o.kind==='vatThreshold'){let limit=String(o.cents/100);try{limit=new Intl.NumberFormat(LANG,{style:'currency',currency:o.currency}).format(o.cents/100)}catch(e){limit=String(o.cents/100)}
  const s=L10N[LANG]?.journey?.threshold?.[o.detail]??jw('threshold','other');return s.replace(/\{limit\}/g,limit)}
 let date=o.from;try{date=new Intl.DateTimeFormat(LANG,{year:'numeric',month:'short',day:'numeric',timeZone:'UTC'}).format(new Date(o.from+'T00:00:00Z'))}catch(e){date=o.from}
 return JT(o.from<=new Date().toISOString().slice(0,10)?'eInvoiceMandateSince':'eInvoiceMandateFrom',{date,duty:jw('duty',o.detail)})}
// What the law of the country asks, from the reviewed reference rows; a
// row nobody confirmed, or no row, says to ask an accountant.
function obligationsCard(lbl){const rows=OBLIGATIONS[S.country]||[];
 const kids=[lbl(JT('setupObligationsTitle',{country:countryName(S.country)}))];
 if(!rows.length)kids.push(h('p',{class:'hint'},JT('setupObligationNone')));
 for(const o of rows)kids.push(h('p',{},obligationText(o)),h('p',{class:'hint'},(o.confirmed?'':JT('setupObligationUnconfirmed')+' ')+JT('setupObligationSource',{source:o.source})));
 return h('div',{class:'card'},...kids)}
function levelSelect(pr,now,rec){const s=h('select');for(const l of pr.levels)s.append(h('option',{value:l.id},jw('level',pr.key+'_'+l.id)));s.value=now[pr.key];
 s.onchange=()=>{applyLevel(pr.key,s.value);render()};s.setAttribute('aria-label',jw('process',pr.key));
 const why=S.journey.used&&rec[pr.key]&&rec[pr.key].level===now[pr.key]?jw('reason',rec[pr.key].reason):'';
 return h('div',{},h('label',{},jw('process',pr.key)),s,h('p',{class:'hint'},jw('outcome',pr.key+'_'+now[pr.key])),why?h('p',{class:'hint'},why):null)}

