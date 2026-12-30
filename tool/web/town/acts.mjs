// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How each kind of line of the scenario is done in the app, by the person it belongs to. An act gets the line and the
// plan of its business, and keeps what the app gave under the ID of the line in the book.
import { codeOf, join, joinRecords, letIn, personCalled } from './people.mjs';
import { enter, openAccount } from './setup.mjs';

/** The owner of the business of [plan], standing in it. */
export async function ownerOf(context, plan) {
  const person = await openAccount(context, plan.owner);
  if (person.inside !== plan.name) await enter(person, context, plan.name);
  return person;
}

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

/** Each kind that has a way, with what is done for one of its lines. */
export const ACTS = {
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
