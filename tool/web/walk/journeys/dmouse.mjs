import * as ways from '../ways.mjs'; import * as su from './supply.mjs'; import * as st from './studio.mjs'; import { fixedWords } from '../guard.mjs';
const { signIn, createBusiness, switchOn, registerForVat, becomeStudio, open, SAVE, MORE } = ways;
export default { name: 'dmouse', people: ['p'], async run({ p, t }) {
await signIn(p,t); await createBusiness(p,t,'Atelier Boismont',{country:t('countryNameFR')}); await switchOn(p,t,['featureBillingCustomersTitle']);
await p.step('uses the mouse without the semantics', async () => { const base=p.page.url().split('#')[0]; const q=await p.page.context().newPage(); await q.goto(base); await q.waitForTimeout(9000);
 await q.mouse.click(1125,470); await q.waitForTimeout(5000); await q.evaluate(()=>{location.hash='#/money/customers';}); await q.waitForTimeout(5000);
 await q.mouse.click(1286,96); await q.waitForTimeout(1500); await q.mouse.click(1294,351); await q.waitForTimeout(400); await q.keyboard.type('Paris'); await q.waitForTimeout(500);
 await q.mouse.click(1204,400); await q.waitForTimeout(1200); await q.keyboard.type('FR',{delay:80}); await q.waitForTimeout(1500); throw new Error('look at the frames '+q.url()); });
} };
