// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sets the town up before its first day: the accounts of the people, their businesses with the functions they need, and
// the chosen date. What each business is comes from a private file beside the scenario, never from here:
//
//   {"businesses": [{"id": "BA", "owner": "P001", "country": "countryNameFR", "kind": "businessKindDescShop",
//     "answers": {}, "plan": null, "functions": ["featureSystemDateTitle"], "date": "2031-01-01", "minute": 10}]}
//
// The country, the kind, the answers, the plan and the functions are named by the keys of the app's texts, as in
// tool/web/walk/ways.mjs; the name of the business and the address of its owner come from the scenario.
import { checkBusiness, describeBusiness, openSetting, pickTime, switchOn, typedDate } from '../walk/ways.mjs';
import { assertTestBusiness, assertTestName } from './guard.mjs';
import { table } from './reader.mjs';

/** Whether the page says [words] now. */
const says = (app, words) => app.see(words, { timeout: 0 }).then(() => true, () => false);

/** What the page says, line by line, without what kind of control says it. */
const lines = async (app) => (await app.words()).map((line) => line.replace(/^[a-z]+: /, ''));

/** The people and businesses of [scenario] that [plan], the private file, sets up, those of [only] when it is given. */
export function plannedBusinesses(scenario, plan, only) {
  const people = new Map(table(scenario, 'People').map((p) => [p.ID, p]));
  const businesses = new Map(table(scenario, 'Workspaces').map((w) => [w.ID, w]));
  return plan.businesses.filter((b) => !only || only.includes(b.id)).map((b) => {
    const owner = people.get(b.owner);
    if (!businesses.has(b.id) || !owner) throw new Error('the scenario knows no business ' + b.id + ' or no person ' + b.owner);
    return { ...b, name: assertTestName(businesses.get(b.id).Business), owner: { id: b.owner, name: owner.Name, email: owner['Test email'] } };
  });
}

/** Fills in the page for signing in. */
async function signIn(app, t, person) {
  await app.fill(t('authEmailLabel'), person.email);
  await app.fill(t('authPasswordLabel'), person.password);
  await app.tap(t('authSignInButton'));
}

/**
 * Makes the account of [owner] on the page for it and accepts the notice about privacy. The server of the town sends no
 * mail, so the account is open at once.
 */
export async function openAccount({ book, windows, t }, owner) {
  const person = await windows.of(owner.id, owner.email);
  await book.once('setup/' + owner.id + '/account', {
    look: async () => {
      if (person.place !== 'out') return { email: owner.email };
      await person.step('tries to sign in', (app) => signIn(app, t, person), { announce: [{ status: 400, path: /\/token$/ }] });
      return await says(person.app, t('consentAccept')) ? finish() : null;
    },
    act: async () => {
      await person.step('makes an account', async (app) => {
        await app.tap(t('authToggleToSignUp'));
        await app.fill(t('authDisplayNameLabel'), owner.name);
        await app.fill(t('authEmailLabel'), owner.email);
        await app.fill(t('authPasswordLabel'), person.password);
        await app.tap(t('authSignUpButton'));
        await app.see(t('consentAccept'), { timeout: 20000 });
      });
      return finish();
    },
  });
  async function finish() {
    await person.step('accepts the privacy notice', async (app) => {
      await app.tap(t('consentCheckbox'));
      await app.tap(t('consentAccept'));
      await app.see(t('meRunASpace'), { timeout: 20000 });
    });
    person.place = 'me';
    return { email: owner.email };
  }
  return person;
}

/** Asks the page of [person] whether it stands in the test business [name] on this machine; throws when it does not. */
export async function guard(person, { t, windows }, name) {
  const words = await lines(person.app);
  assertTestBusiness({ api: await windows.server(person.who), words, name, mark: t('uxTestSpaceHint') });
}

/** Goes into the business [name] from wherever [person] is, and asks the page whether it is that one. */
export async function enter(person, context, name) {
  const { t } = context;
  await person.step('goes into "' + name + '"', async (app) => {
    let looked = 0; // how often the list of places was there without this one
    for (const end = Date.now() + 60000; Date.now() < end; await app.idle()) {
      const words = await lines(app);
      if (words.includes(t('spaceBackToMe'))) {
        if (words.includes(name)) return; // the app opens the business one was in last time by itself
        await app.tap(t('spaceBackToMe'));
      } else if (words.includes(name)) {
        await app.tap(t('mySpacesOpenTest'), { beside: name });
      } else if (words.includes(t('mySpacesAll'))) {
        await app.tap(t('mySpacesAll'));
      } else if (words.includes(t('mySpacesDiscover')) || words.some((line) => line.startsWith(t('mySpacesFilterHistory')))) {
        if (++looked === 2) {
          // The server of the town has no live updates; what a person made themselves should be there all the same.
          context.fault(person.who + ' does not find "' + name + '" among their places until the page is loaded again');
          await app.reload();
        }
      }
    }
    throw new Error('there is no way into it');
  });
  person.place = 'business';
  await guard(person, context, name);
  person.inside = name;
}

/** Creates the business of [plan] as one test business, after the last page of the creation has said that it is one. */
export async function openBusiness(context, person, plan) {
  const { book, t } = context;
  await book.once('setup/' + plan.id + '/business', {
    look: async () => {
      if (await says(person.app, t('mySpacesAll'))) await person.app.tap(t('mySpacesAll'));
      await person.app.idle();
      return await says(person.app, plan.name) ? { name: plan.name } : null;
    },
    act: async () => {
      await person.step('creates "' + plan.name + '"', async (app) => {
        const { country, kind, answers = {}, plan: from = null } = plan;
        await describeBusiness(app, t, plan.name, { country, kind, answers, plan: from });
        await checkBusiness(app, t);
        await app.see(t('onboardingSummaryBillingOff')); // "documents are marked as a test"
        await app.tap(t('onboardingCreateButton'));
        await app.see(plan.name, { timeout: 60000 });
      });
      person.inside = plan.name; // the creation ends in the new business
      return { name: plan.name };
    },
  });
}

/** Switches on what the business of [plan] needs, each function once. */
export async function addFunctions({ book, t }, person, plan) {
  for (const key of plan.functions ?? []) {
    await book.once('setup/' + plan.id + '/function/' + key, { look: async () => null, act: () => switchOn(person, t, [key]) });
  }
}

/** Has the owner choose the day and the minute on which the business of [plan] stands, on the page for it. */
export async function chooseDate(context, person, plan, { date, minute, id = 'setup/' + plan.id + '/date' }) {
  const { book, t, fault } = context;
  await seeSwitchedOn(context, person, plan.name);
  await book.once(id, {
    // the days of an earlier run may still wait; the same moment chosen twice changes nothing
    look: async () => {
      await person.step('looks at the date', (app) => openDatePage(app, t));
      return await waitingDays(person.app, t) ? {} : null;
    },
    act: () => person.step('chooses ' + date, async (app) => {
      await openDatePage(app, t);
      await app.fill(t('systemDateNew'), typedDate(date));
      await app.press('Tab');
      const time = (await app.words()).map((line) => /^(?:button: )?(\d\d?:\d\d(?: [AP]M)?)$/.exec(line)?.[1]).find(Boolean); // it says only the time
      if (!time) throw new Error('the page has no button for the time');
      await app.tap(time, { exact: true });
      await pickTime(app, minute);
      await app.set(t('systemDateRunsOn'), false); // the time stands still until the next step moves it
      await app.tap(t('systemDateApply'));
      await app.idle();
    }, { announce: [{ status: 409, path: /\/rpc\/(workspace_day_run_v1|workspace_clock_days_v1)$/, says: OLD_DATE }] }),
  });
  await runWaitingDays({ t, fault }, person, date);
}

/**
 * Has the page of the date know that the function is on. It keeps what it read before that was switched on, and says that
 * it is off until the page is loaded again; that is written down as a fault of the app.
 */
async function seeSwitchedOn(context, person, name) {
  const { t, fault } = context;
  let off = false;
  await person.step('looks whether a date can be chosen', async (app) => {
    await openDatePage(app, t);
    off = (await lines(app)).includes(t('refusalClockOff'));
  });
  if (!off) return;
  fault(person.who + ' switched the choice of a date on, and its page says it is off until it is loaded again');
  await person.step('loads the page again', (app) => app.reload());
  await enter(person, context, name);
}

/** Opens the page on which the owner chooses the date of the business. */
async function openDatePage(app, t) {
  await openSetting(app, t, t('workspaceSettingsTitle'));
  await app.tap(t('systemDatePageTitle'));
  await app.see(t('systemDateInForce'));
  await app.idle();
}

/** What the page of the date says of days that were not run yet, "2 days wait", or undefined when none waits. */
const waitingDays = async (app, t) =>
  (await lines(app)).find((line) => line === t('systemDateWaiting', { count: 1 }) || /^\d+ days wait$/.test(line));

/** What the server says to a call that was made with an older date of the business in view. */
const OLD_DATE = 'the date of this business was changed meanwhile: look at it again';

/**
 * Presses "Go on" while days wait on the page of the date. All of them should have run at once: each time the button is
 * needed is written down as a fault of the app. It ends when a press no longer brings the business a day further.
 */
async function runWaitingDays({ t, fault }, person, date) {
  for (let before = null, now = await waitingDays(person.app, t); now; before = now, now = await waitingDays(person.app, t)) {
    if (now === before) throw new Error('"' + t('systemDateGoOn') + '" brings no day further: ' + now);
    fault(person.who + ' chose ' + date + ' and the days stopped on the way: ' + now);
    await person.step('goes on with the days', async (app) => {
      await app.tap(t('systemDateGoOn'), { exact: true });
      await app.idle();
    }, { announce: [{ status: 409, path: /\/rpc\/(workspace_day_run_v1|workspace_clock_days_v1)$/, says: OLD_DATE }] });
  }
}

/** Sets up the businesses of [plans], one after the other, each through its owner. */
export async function setUp(context, plans) {
  for (const plan of plans) {
    const person = await openAccount(context, plan.owner);
    await openBusiness(context, person, plan);
    await enter(person, context, plan.name);
    await addFunctions(context, person, plan);
    if (plan.date) await chooseDate(context, person, plan, { date: plan.date, minute: plan.minute ?? 0 });
    context.log(plan.id + ' is set up');
  }
}
