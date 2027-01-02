// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules by which a business of the town asks for its money, from "rules" of its outfit in the plan:
//
//   {"termDays": 7, "reminders": {"first": 7, "between": 5}, "passes": [{"name": "10 half-days", "halfDays": "10", "price": "120"}],
//    "services": [{"name": "Oven", "price": "2.00"}]}
//
// "automaticBills": false is for a business whose scenario bills by hand: a new business issues the subscriptions of the next
// month by itself, three days before it begins, and the use of a month after it.
//
// A service is what the owner puts on the month of a member beside the things of the stock.
// The series of its credit notes is saved in any case: until then a credit note takes a number of the invoices.
import { open, openSetting } from '../walk/ways.mjs';
import { soon } from './classes.mjs';
import { setBands } from './fees.mjs';

/** Gives the business [id] its rules through [person], who owns it and stands in it. */
export async function setRules({ book, t }, person, id, { termDays, reminders, passes = [], services = [], feeBands, membersBook, automaticBills }) {
  const once = (what, words, act) => book.once(id + '/' + what, { look: async () => null, act: () => person.step(words, act) });
  await once('series', 'gives the credit notes a series of their own', async (app) => {
    await openSetting(app, t, t('numberSequencesTitle'));
    await app.tap(t('commonSave'), { nth: 1 }); // the invoices stand first and have theirs
    await app.idle();
    const first = (await app.words()).find((line) => line.includes('Next number once saved') && line.includes('Credit'));
    if (first) throw new Error('the credit notes have no series of their own yet');
  });
  if (membersBook) await once('members book', 'lets members book', (app) => letMembersBook(app, t));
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
      // the app offers some numbers of days only, and one that it does not offer has to stop here: "6" would be found in "60"
      for (const [label, days] of [['dunningFirstAfterDays', reminders.first], ['dunningBetweenDays', reminders.between]]) {
        await app.tap(t(label));
        await app.sleep(500);
        await app.tap(String(days), { exact: true });
      }
      await app.set(t('dunningAutomatic'), false); // each reminder of the scenario is sent by its person
      await app.tap(t('commonSave'));
      await app.see(t('dunningSaved'));
    });
  }
  if (automaticBills === false) {
    await once('automatic bills switched off', 'switches the automatic bills off', async (app) => {
      await openSetting(app, t, t('workspaceSettingsTitle'));
      await app.tap(t('workspacePaymentsBillingTitle'));
      await app.idle();
      // the schedule is there only with the functions that bill by themselves: without them there is nothing to switch off
      // (its row says more than its title, so the title is looked for in its words)
      if (!await soon(app, (words) => words.some((one) => one.includes(t('billingRulesTitle'))))) return { schedule: 'none' };
      await app.tap(t('billingRulesTitle'));
      await app.idle();
      await app.set(t('billingSubscriptionAuto'), false, { nth: 0 });
      await app.set(t('billingUsageAuto'), false, { nth: 1 }); // both switches have the same words
      await app.tap(t('commonSave'));
      await app.idle();
    });
  }
  if (feeBands) await setBands({ book, t }, person, id, feeBands);
  for (const { name, price } of services) {
    await once('service/' + name, 'offers the service "' + name + '"', async (app) => {
      await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
      if (await app.has(name)) return; // a stopped run made it
      await app.tap(t('servicesNew'));
      await app.fill(t('servicesName'), name);
      await app.fill(t('servicesPrice'), price);
      await app.tap(t('commonSave'));
      await app.see(name);
    });
  }
  for (const { name, halfDays, price, months } of passes) {
    await once('pass/' + name, 'offers the pass "' + name + '"', async (app) => {
      await openSetting(app, t, t('billingTitle'));
      await app.tap(t('carnetAdd'));
      await app.fill(t('carnetName'), name);
      await app.fill(t('carnetHalfDays'), halfDays);
      if (months) await app.fill(t('carnetValidity'), months);
      await app.fill(t('servicesPrice'), price);
      await app.tap(t('carnetAdd'), { nth: -1 }); // the button of the form says the same as the one that opened it
      await app.see(name);
    });
  }
}

/**
 * Lets the members of a business book, see the calendar and their own account: a new business gives them none of it, and
 * its guide for the setup has the step only under "Later". The time on projects is a right of its own and not part of it.
 */
export async function letMembersBook(app, t) {
  await openSetting(app, t, t('configureWorkspaceTitle'));
  const later = (await app.words()).find((words) => /^button: Later \(\d+\)/.test(words));
  if (later) await app.tap(later.slice('button: '.length));
  await app.tap(t('setupStepTitleMemberRights'));
  await app.tap(t('readinessGrantMembers'));
  await app.see(t('readinessGrantMembersDone'));
}
