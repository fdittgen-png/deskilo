import * as ways from '../ways.mjs'; import * as su from './supply.mjs'; import * as st from './studio.mjs'; import { fixedWords } from '../guard.mjs';
const { signIn, createBusiness, switchOn, registerForVat, becomeStudio, open, SAVE, MORE } = ways;
export default { name: 'dpantry3', people: ['p'], async run({ p, t }) {
await signIn(p,t); await createBusiness(p,t,'Atelier Boismont',{country:t('countryNameFR')}); await switchOn(p,t,['featureInvoiceCreditNotesTitle','featureBillingCustomersTitle','featureVatManagementTitle']); await registerForVat(p,t); await su.addCustomer(p,t);
const choose=p.app.choose; p.app.choose=async(l,o,x)=>{ if(o!==su.CUSTOMER) return choose(l,o,x); await p.app.tap(l); await p.app.sleep(1000);
 const at=await p.page.evaluate(()=>{const e=[...document.querySelectorAll('[role=menuitem]')].find((e)=>!(e.getAttribute('aria-label')||e.textContent).trim());const r=e.getBoundingClientRect();return [r.x+200,r.y+r.height/2];}); await p.page.mouse.click(at[0],at[1]); await p.app.sleep(800); };
const read=p.expectAmount.bind(p); let first=true; p.expectAmount=async(...a)=>{ if(first){ first=false; const h=p.page.url().split('#')[1]; await ways.startOver(p,t); await p.page.evaluate((h)=>{location.hash='#'+h;},h); await p.app.idle(); } return read(...a); };
await su.invoicePantry(p,t); await su.credit(p,t,{text:su.PANTRY[0].text,quantity:'5',credited:su.PANTRY_CREDIT,owed:su.PANTRY_OWED});
} };
