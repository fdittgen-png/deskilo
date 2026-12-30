// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bill of a member's month. A month can be billed only once, so a pass that is paid on the day it is sold must not be
// billed on that day: the pass is a charge of its month, its payment is read in and stays "To match", and the bill of the
// month at its end has the pass and everything else in it. Then the payment settles its part of that bill.
//
// Where a month was billed early all the same, the book says so under earlyBill, and what the member has to pay at the
// end of it goes onto an invoice of its own.
import { open, startOver } from '../walk/ways.mjs';
import { personCalled } from './people.mjs';
import { billOfMember, manageMember, passOf, sellPass } from './passes.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, euros, invoice, payment } from './trade.mjs';

/** The bill is issued, and the app asks for its sending as an e-invoice, whose function this server does not run. */
const NO_SENDING = { status: 503, path: /\/send-e-invoice$/ };

/** The words of a bill of a month in the scenario: "Desk 210 + parking 20 × 2 + kiosk 12". */
const MONTH = /^Desk \d+ \+ parking (\d+) × \d+ \+ kiosk \d+$/;

/** Under which ID the book says that the month of [date] was billed to [who] before it was over. */
export const earlyBill = (plan, who, date) => 'month/' + plan.id + '/' + who.id + '/' + date.slice(0, 7);

/** Puts the pass that [line] sells onto the month of the member; the bill comes at the end of the month. */
export async function chargePass(context, { line, plan, all }) {
  await sellPass(context, { line: passOf(all, line), plan });
  await context.book.once(line.id, { look: async () => null, act: async () => ({ onMonth: line.date.slice(0, 7) }) });
}

/** Whether [line] bills what a member had in a month. */
export function billsMonth({ file }, { line, plan }) {
  const doc = documentOf(file, line);
  return doc?.Seller === plan.id && doc.CCY === 'EUR' && MONTH.test(doc.Description);
}

/** The passes on the month of [line] that no bill has yet, each with its document and the line that matches its payment. */
export function passesOnMonth({ book, file }, { line, plan }) {
  const rows = file.Calendar[1].map((row) => Object.fromEntries(file.Calendar[0].map((name, i) => [name, row[i]])));
  return rows.filter((row) => row.Space === plan.id && row.Action === 'Document' && row.Party === line.party
      && book.of(row.ID)?.gave?.onMonth === line.date.slice(0, 7))
    .map((row) => ({
      id: row.ID, doc: documentOf(file, { detail: row.Detail }),
      match: rows.find((one) => one.Action === 'Bank match' && one.Space === plan.id && one.Detail.split(' ')[0] === row.Detail.split(' ')[0])?.ID,
    }));
}

/** Bills the month of a member with all that is on it, and then settles what was paid for its passes. */
export async function billMonth(context, { line, plan }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const who = personCalled(file, plan.id, line.party);
  if (book.of(earlyBill(plan, who, line.date))) return invoice(context, { line, plan });
  const passes = passesOnMonth(context, { line, plan });
  const cents = [doc, ...passes.map((pass) => pass.doc)].reduce((sum, one) => sum + Math.round(Number(one.EUR) * 100), 0);
  await addParking(context, { line, plan, who, times: Number(MONTH.exec(doc.Description)[1]) });
  const owner = await ownerOf(context, plan);
  const { number } = await book.once(line.id, {
    look: () => owner.step('looks whether the month of "' + who.name + '" is billed', async (app) => {
      await open(app, [t('uxNavSales')], t('featureInvoicing'));
      return billOfMember(app, t, who.name, cents);
    }),
    act: () => owner.step('bills the month of "' + who.name + '" (' + doc.ID + ')', async (app) => {
      await app.press('Escape');
      await open(app, [t('uxNavSales')], t('featureInvoicing'));
      await app.idle();
      if (await app.has(t('invoiceCreate'))) await app.tap(t('invoiceCreate'));
      else await app.tap(t('customerFiguresNew'), { exact: true });
      await app.idle();
      if (await app.has(t('invoiceNewMemberMonth'))) await app.tap(t('invoiceNewMemberMonth'));
      await app.choose(t('invoiceMemberLabel'), who.name);
      if (!await app.has(t('invoiceRunningMonth'))) await app.tap('Next month'); // it proposes the month before
      await app.see(t('invoiceRunningMonth'));
      await app.tap(t('invoiceIssueAmount', { amount: euros(cents) }));
      await app.idle();
      const bill = await billOfMember(app, t, who.name, cents); // the app goes back to the list, which names no number
      if (!bill) throw new Error('the list does not have the bill of "' + who.name + '"');
      return bill;
    }, { announce: [NO_SENDING] }),
  });
  for (const pass of passes) {
    if (pass.match) await settlePart(context, { plan, pass, number, party: line.party });
    book.write(pass.id, { state: 'done', gave: { onMonth: line.date.slice(0, 7), number } }); // last: until then the pass is found again
  }
}

/** Records the parking of the month for [who] as a service and accepts it, where the bill has any. */
async function addParking(context, { line, plan, who, times }) {
  const { book, t } = context;
  if (!times) return;
  const service = plan.outfit.rules.parking;
  if (!service) throw new Error(line.id + ': the plan of ' + plan.id + ' names no service for parking');
  const owner = await ownerOf(context, plan);
  await book.once(line.id + '/parking', {
    look: async () => { throw new Error(line.id + ': it is not known whether the parking is on the month; look by hand'); },
    act: () => owner.step('puts ' + times + ' × "' + service + '" on the month of "' + who.name + '"', async (app) => {
      await manageMember(app, t, who.name);
      await app.tap(t('memberPageAddService'));
      await app.choose('Service', service);
      for (let i = 1; i < times; i++) await app.tap(t('a11yIncrease'));
      await app.tap(t('consumptionAddFor', { price: '' }).trim());
      await app.see(t('consumptionRecorded'));
      await app.tap(t('tabEvents'));
      await app.tap(t('eventAccept'), { nth: 0 });
      await app.idle();
      return { times };
    }),
  });
}

/** Matches the payment that waits for [pass] with the bill [number]: it settles its part, the rest stays open. */
async function settlePart(context, { plan, pass, number, party }) {
  const { book, t } = context;
  const owner = await ownerOf(context, plan);
  await book.once(pass.match, {
    look: async () => { throw new Error(pass.match + ': it is not known whether this was matched; look by hand'); },
    act: async () => {
      await startOver(owner, t); // the page of the bank does not know the new bill yet
      return owner.step('matches the payment of "' + party + '" with ' + number, async (app) => {
        await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
        await app.idle();
        const waits = payment(pass.doc, party);
        const statements = (await app.words()).filter((words) => /^button: .*, [1-9]\d* to do$/s.test(words)).map((words) => words.slice(8));
        for (const one of statements) {
          if (await app.has(waits)) break; // the page has every statement as a button, and the movements of the one that is chosen
          await app.tap(one);
          await app.idle();
        }
        await app.tap(waits);
        await app.tap(number);
        await app.tap(t('bankReviewConfirmPartial', { amount: euros(Math.round(Number(pass.doc.EUR) * 100)) }));
        await app.idle();
        return { by: number };
      });
    },
  });
}
