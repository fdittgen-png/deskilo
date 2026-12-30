// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes of half-days that a business sells to its members. The app charges a pass on the bill of the month; one that
// is paid on the day it is sold needs that bill at once, so the owner issues the bill of the running month. A month can
// be billed only once: a second pass of the same person in one month could not be billed on its day, and neither could
// anything else they use later in the month.
//
// The way that leaves the month open, tried in a business of its own: sell the pass, read the payment in with the
// statement of its day and leave it "To match", bill the month at its end with the pass and everything else, and then
// match the payment, which settles its part and leaves the rest open. billPass does not go that way yet.
import { open } from '../walk/ways.mjs';
import { personCalled } from './people.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, euros, numberShown } from './trade.mjs';

/** The bill is issued, and the app asks for its sending as an e-invoice, whose function this server does not run. */
const NO_SENDING = { status: 503, path: /\/send-e-invoice$/ };

/** Opens what the owner may do for the member called [name]: their page, from the list of the members. */
export async function manageMember(app, t, name) {
  await app.press('Escape'); // a sheet of the line before may still be open
  await app.idle();
  await app.tap('Members', { exact: true }); // the menu names the list and its page with this word alone
  await app.idle();
  await app.tap(name);
  await app.see(t('memberPageManageHeading'));
  await app.tap(t('memberPageManageHeading'), { nth: -1 }); // the menu has a heading of the same word
  await app.idle();
}

/** Sells the member the pass with as many half-days as [line] says. */
export async function sellPass(context, { line, plan }) {
  const { book, t } = context;
  const pass = plan.outfit.rules.passes.find((p) => Number(p.halfDays) === Number(line.qty));
  if (!pass) throw new Error(line.id + ': no pass has ' + line.qty + ' half-days');
  const who = personCalled(context.file, plan.id, line.party);
  const owner = await ownerOf(context, plan);
  const left = t('carnetBalance', { count: Number(line.qty) });
  await book.once(line.id, {
    look: () => owner.step('looks whether "' + who.name + '" has a pass', async (app) => {
      await manageMember(app, t, who.name);
      return await app.has(left) ? { pass: pass.name } : null;
    }),
    act: () => owner.step('sells "' + pass.name + '" to "' + who.name + '"', async (app) => {
      await manageMember(app, t, who.name);
      await app.tap(t('carnetsTitle'));
      await app.see(t('carnetSell'));
      await app.tap(pass.name);
      await app.tap(t('carnetSellFor', { price: '' }).trim());
      await app.see(t('carnetSold'));
      return { pass: pass.name };
    }),
  });
}

/** The number of the bill over [cents] on the page of the customer [name], opened from the list of invoices, or null. */
async function billOfMember(app, t, name, cents) {
  await app.idle();
  if (!(await app.words()).some((words) => words.includes(name) && words.includes(euros(cents)))) return null;
  await app.tap(name);
  await app.idle();
  return { number: await numberShown(app, t) };
}

/** The line of [all] that sells the pass which [line] bills, or undefined. */
const passOf = (all, line) => all.find((l) => l.kind === 'Pass' && l.link === line.link);

/** Whether [line] bills a pass that is sold to a member on the same day. */
export const billsPass = ({ file }, { line, plan, all }) =>
  documentOf(file, line)?.Seller === plan.id && !!plan.outfit?.rules?.passes && !!passOf(all, line);

/** Sells the pass of [line] first and then issues the bill of the running month for it, whose number the book keeps. */
export async function billPass(context, { line, plan, all }) {
  const { book, t, file } = context;
  const doc = documentOf(file, line);
  const who = personCalled(file, plan.id, line.party);
  const cents = Math.round(Number(doc.EUR) * 100);
  await sellPass(context, { line: passOf(all, line), plan });
  const owner = await ownerOf(context, plan);
  await book.once(line.id, {
    look: () => owner.step('looks whether the month of "' + who.name + '" is billed', async (app) => {
      await open(app, [t('uxNavSales')], t('featureInvoicing'));
      return billOfMember(app, t, who.name, cents);
    }),
    act: () => owner.step('bills the month of "' + who.name + '" with the pass (' + doc.ID + ')', async (app) => {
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
}
