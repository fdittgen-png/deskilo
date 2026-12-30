// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes of half-days that a business sells to its members. The app charges a pass on the bill of the month; one that
// is paid on the day it is sold needs that bill at once, so the owner issues the bill of the running month. A month can
// be billed only once: a second pass of the same person in one month could not be billed on its day.
import { open } from '../walk/ways.mjs';
import { personCalled } from './people.mjs';
import { ownerOf } from './standing.mjs';
import { documentOf, euros, numberShown } from './trade.mjs';

/** Opens what the owner may do for the member called [name]: their page, from the list of the members. */
async function manageMember(app, t, name) {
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
    look: async () => { throw new Error(line.id + ': it is not known whether the month of "' + who.name + '" was billed; look by hand'); },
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
      return { number: await numberShown(app, t) };
    }),
  });
}
