// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules by which a business of the town asks for its money, from "rules" of its outfit in the plan:
//
//   {"termDays": 7, "reminders": {"first": 7, "between": 5}, "passes": [{"name": "10 half-days", "halfDays": "10", "price": "120"}]}
//
// The series of its credit notes is saved in any case: until then a credit note takes a number of the invoices.
import { open, openSetting } from '../walk/ways.mjs';
import { setBands } from './fees.mjs';

/** Gives the business [id] its rules through [person], who owns it and stands in it. */
export async function setRules({ book, t }, person, id, { termDays, reminders, passes = [], feeBands }) {
  const once = (what, words, act) => book.once(id + '/' + what, { look: async () => null, act: () => person.step(words, act) });
  await once('series', 'gives the credit notes a series of their own', async (app) => {
    await openSetting(app, t, t('numberSequencesTitle'));
    await app.tap(t('commonSave'), { nth: 1 }); // the invoices stand first and have theirs
    await app.idle();
    const first = (await app.words()).find((line) => line.includes('Next number once saved') && line.includes('Credit'));
    if (first) throw new Error('the credit notes have no series of their own yet');
  });
  if (termDays !== undefined) {
    await once('terms', 'gives customers ' + termDays + ' days to pay', async (app) => {
      await open(app, [t('uxNavWorkspace')], t('deploymentKindMasterData'));
      await app.tap(t('paymentTermProfilesTitle'));
      await app.tap(t('paymentTermProfileAdd'));
      await app.fill(t('expenseCategoryName'), termDays + ' days');
      await app.fill(t('paymentTermProfileDueDays'), String(termDays));
      await app.set(t('paymentTermProfileIsDefault'), true);
      await app.tap(t('commonSave'));
      await app.see(t('paymentTermProfileDefaultMark'));
    });
  }
  if (reminders) {
    await once('reminders', 'says when reminders are due', async (app) => {
      await openSetting(app, t, t('workspaceSettingsTitle'));
      await app.tap(t('workspacePaymentsBillingTitle'));
      await app.idle();
      await app.tap(t('dunningSettingsTitle'));
      await app.idle();
      await app.choose(t('dunningFirstAfterDays'), String(reminders.first));
      await app.choose(t('dunningBetweenDays'), String(reminders.between));
      await app.set(t('dunningAutomatic'), false); // each reminder of the scenario is sent by its person
      await app.tap(t('commonSave'));
      await app.see(t('dunningSaved'));
    });
  }
  if (feeBands) await setBands({ book, t }, person, id, feeBands);
  for (const { name, halfDays, price } of passes) {
    await once('pass/' + name, 'offers the pass "' + name + '"', async (app) => {
      await openSetting(app, t, t('billingTitle'));
      await app.tap(t('carnetAdd'));
      await app.fill(t('carnetName'), name);
      await app.fill(t('carnetHalfDays'), halfDays);
      await app.fill(t('servicesPrice'), price);
      await app.tap(t('carnetAdd'), { nth: -1 }); // the button of the form says the same as the one that opened it
      await app.see(name);
    });
  }
}
