// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How each kind of line of the scenario is done in the app, by the person it belongs to. An act gets the line and the
// plan of its business, and keeps what the app gave under the ID of the line in the book.
import { codeOf, join, joinRecords, letIn, personCalled } from './people.mjs';
import { ownerOf } from './standing.mjs';
import { recordHours, recordsHours } from './hours.mjs';
import { closeDay, closesTill, sell, sellsAtTill } from './till.mjs';
import { bill, documentOf, goodsOf, invoice, match, order, pays, receive, settle } from './trade.mjs';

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

/** Whether [line] is the bill of a supplier, of the business of [plan] or of one that is not in the town. */
const buys = ({ file }, { line, plan }) => documentOf(file, line)?.Buyer === plan.id;

/** Whether [line] sells what an invoice with a line of text can say: a pass and a class have a sale of their own. */
const invoices = ({ file }, { line, plan }) => {
  const doc = documentOf(file, line);
  return doc?.Seller === plan.id && doc.CCY === 'EUR' && /association dues|^Lease/.test(doc.Description);
};

/** What [context] can do for the line of [the], or null: a kind may have a way for some of its lines only. */
export function wayOf(context, the, acts = ACTS) {
  if (!Object.hasOwn(acts, the.line.kind)) return null;
  const way = acts[the.line.kind];
  return typeof way === 'function' ? way : way.find(({ can }) => can(context, the))?.act ?? null;
}

/** Each kind that has a way, with what is done for one of its lines: one act, or the first of several that can do it. */
export const ACTS = {
  PO: [{ can: ({ file }, { line }) => !!goodsOf(file, line), act: order }],
  // what a sale takes from the stock is no step of its own yet
  Stock: [{ can: ({ file }, { line }) => line.detail === 'Receipt' && !!goodsOf(file, line), act: receive }],
  Document: [{ can: buys, act: bill }, { can: invoices, act: invoice }, { can: closesTill, act: closeDay }],
  'Time entry': [{ can: recordsHours, act: recordHours }],
  Receipt: [{ can: sellsAtTill, act: sell }],
  'Supplier bill': [{ can: buys, act: bill }],
  Settlement: [{ can: pays, act: settle }],
  'Bank match': [{ can: pays, act: match }],

  /** The balance at the beginning came with the setup, as the first statement of the bank. */
  Opening: ({ book }, { line }) => book.once(line.id, {
    look: async () => null,
    act: async () => {
      if (book.of('setup/' + line.business + '/opening')?.state !== 'done') throw new Error('the setup has not brought the opening balance');
      return { by: 'setup' };
    },
  }),

  /** Somebody joins with the code, the owner lets them in, and their customer record becomes one with the new member. */
  Join: async (context, { line, plan }) => {
    const who = personCalled(context.file, plan.id, line.party);
    const code = await codeOf(context, await ownerOf(context, plan), plan);
    await join(context, who, plan.name, code, line.id);
    await letIn(context, await ownerOf(context, plan), plan, 1, line.id + '/in');
    if (plan.outfit.customers.some((c) => c.name === line.party)) {
      await joinRecords(context, await ownerOf(context, plan), plan, who, { called: line.party, id: line.id + '/one' });
    }
  },

  /** The owner sells the member the pass with as many half-days as the line says. */
  Pass: async (context, { line, plan }) => {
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
  },
};
