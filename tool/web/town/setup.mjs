// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sets the town up before its first day: the accounts of the people, their businesses with the functions they need, and
// the chosen date. What each business is comes from a private file beside the scenario, never from here:
//
//   {"businesses": [{"id": "BA", "owner": "P001", "country": "countryNameFR", "kind": "businessKindDescShop",
//     "answers": {}, "plan": null, "functions": ["featureSystemDateTitle"], "members": ["P002"], "date": "2031-01-01", "minute": 10, "outfit": {}}]}
//
// The country, the kind, the answers, the plan and the functions are named by the keys of the app's texts, as in
// tool/web/walk/ways.mjs; what "outfit" holds stands in outfit.mjs. The name of the business and the address of its owner come from the scenario.
import { checkBusiness, describeBusiness, findFeature, MORE, openSetting, pickTime, typedDate } from '../walk/ways.mjs';
import { assertTestBusiness, assertTestName } from './guard.mjs';
import { startProjects } from './hours.mjs';
import { makeShelves } from './shelves.mjs';
import { fitOut, outfitOf } from './outfit.mjs';
import { gather, peopleOf } from './people.mjs';
import { table } from './reader.mjs';
import { drawPlaces } from './places.mjs';
import { setRules } from './rules.mjs';
import { setOpenings } from './openings.mjs';
import { ownerOf } from './standing.mjs';
import { addTill } from './till.mjs';

/** Whether the page says [words] now. */
export const says = (app, words) => app.see(words, { timeout: 0 }).then(() => true, () => false);

/** What the page says, line by line, without what kind of control says it. */
const lines = async (app) => (await app.words()).map((line) => line.replace(/^[a-z]+: /, ''));

/** The people and businesses of [scenario] that [plan], the private file, sets up, those of [only] when it is given. */
export function plannedBusinesses(scenario, plan, only) {
  const people = peopleOf(scenario);
  const businesses = new Map(table(scenario, 'Workspaces').map((w) => [w.ID, w]));
  return plan.businesses.filter((b) => !only || only.includes(b.id)).map((b) => {
    const owner = people.get(b.owner);
    if (!businesses.has(b.id) || !owner) throw new Error('the scenario knows no business ' + b.id + ' or no person ' + b.owner);
    return { ...b, known: people, ...(b.outfit ? { outfit: outfitOf(scenario, b) } : {}), name: assertTestName(businesses.get(b.id).Business), owner, members: (b.members ?? []).map((id) => {
      if (!people.has(id)) throw new Error('the scenario knows no person ' + id);
      return people.get(id);
    }) };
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
  if (person.place === 'out') {
    // the account is made, and a run that was stopped kept no sign-in
    await person.step('signs in again', async (app) => {
      const inside = async () => {
        const words = await lines(app);
        return [t('spaceBackToMe'), t('businessesSummarySubtitle'), t('meRunASpace')].some((each) => words.includes(each));
      };
      // a window that was closed in the middle of it may stand inside already, and a busy computer shows its page late
      let left = 2; // the sign-ins it may try
      for (const end = Date.now() + 90000; Date.now() < end; await app.sleep(700)) {
        if (await inside()) return;
        if (left === 0 || !await app.hasField(t('authEmailLabel'))) continue;
        left--;
        await signIn(app, t, person);
        await app.idle();
      }
      throw new Error('the page still asks for the sign-in');
    });
    person.place = 'me';
  }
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

/**
 * Who comes back to a window in which the business still has the day before is told so, and the app reads the date and its
 * page again (DKT03): a day of the town begins like that for whoever stood there the evening before.
 */
export const DATE_MOVED = { status: 409, path: /\/rpc\//, says: 'the date of this business was changed meanwhile: look at it again' };

/** Goes into the business [name] from wherever [person] is, and asks the page whether it is that one. */
export async function enter(person, context, name) {
  const { t } = context;
  await person.step('goes into "' + name + '"', async (app) => {
    let looked = 0; // how often the list of places was there without this one
    let signedIn = 0;
    for (const end = Date.now() + 60000; Date.now() < end; await app.idle()) {
      const words = await lines(app);
      if (words.includes(t('authPasswordLabel')) && words.includes(t('authSignInButton'))) {
        // a run that was ended in the middle of it kept a sign-in that the server has replaced by another one
        if (signedIn++ === 2) throw new Error('the page still asks for the sign-in');
        await signIn(app, t, person);
      } else if (words.includes(t('pendingApprovalTitle'))) {
        await app.tap(t('invoiceIssueCheckAgain')); // they were let in meanwhile
      } else if (words.includes(t('spaceBackToMe'))) {
        if (words.includes(name)) return; // the app opens the business one was in last time by itself
        await app.tap(t('spaceBackToMe'));
      } else if (words.includes(t('businessesSummarySubtitle'))) {
        await app.tap(name, { timeout: 5000 }).catch(() => {}); // who has several businesses starts on their summary, whose rows open them
      } else if (words.includes(t('meCalendarAllBusinesses'))) {
        await app.tap(t('meMySpaces'), { timeout: 5000 }).catch(() => {}); // the person's own calendar names each business as a filter only
      } else if (words.some((line) => line === name || line.startsWith(name + ' '))) { // the row says it with the role
        // the list of all places has a button for it, the person's own page opens it by its row
        // the cards stand beside each other with a button of the same words each, in the order of their menus
        const menu = (of) => t('spaceOptions', { name: of });
        if (words.includes(t('mySpacesOpenTest'))) await app.tap(t('mySpacesOpenTest'), { nth: words.filter((line) => line.startsWith(menu(''))).indexOf(menu(name)), timeout: 5000 }).catch(() => {}); // as below
        else await app.tap(name, { timeout: 5000 }).catch(() => {}); // the app may have opened the last business by itself meanwhile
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
  }, { announce: [DATE_MOVED, { status: 400, path: /\/token$/ }] }).catch((failure) => {
    // A fault of the app that lets the person in all the same; the guard below still asks whether it is the right one.
    if (!failure.message.endsWith('page error: Error')) throw failure;
    context.fault(person.who + ' goes from one business into "' + name + '" and the page reports an error');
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
      if (await says(person.app, t('spaceBackToMe'))) await person.app.tap(t('spaceBackToMe'));
      await person.app.idle();
      if (await says(person.app, t('mySpacesAll'))) await person.app.tap(t('mySpacesAll'));
      await person.app.idle();
      return await says(person.app, plan.name) ? { name: plan.name } : null;
    },
    act: async () => {
      // a window opened just now shows for a moment neither the business one was in last time nor one's own page
      await until(person.app, async () => await says(person.app, t('spaceBackToMe')) || await says(person.app, t('meRunASpace')) || await says(person.app, MORE), 'the page of ' + person.who + ' does not open');
      if (await says(person.app, t('spaceBackToMe'))) await person.step('goes back to their own page', (app) => app.tap(t('spaceBackToMe')));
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

/** Switches on what the business of [plan] needs, each function once; one that came with the kind of business stays on. */
export async function addFunctions({ book, t }, person, plan) {
  for (const title of plan.functions ?? []) {
    await book.once('setup/' + plan.id + '/function/' + title, {
      look: async () => null,
      act: () => person.step('has "' + t(title) + '"', async (app) => {
        await findFeature(app, t, t(title));
        await app.tap(t('recordsMoreActions'), { beside: t(title) });
        await app.idle();
        if (!await app.has(t('processSwitchOn'))) return void await app.press('Escape'); // it is on already
        await app.tap(t('processSwitchOn'));
        await app.idle();
        // what the function needs besides is named and asked about, with a button of the same words
        if (await app.has(t('processSwitchOn'))) await app.tap(t('processSwitchOn'), { exact: true });
        await app.idle();
      }),
    });
  }
}

/**
 * Has the owner choose the day and the minute on which the business of [plan] stands, on the page for it, and loads every
 * open window again; the owner stands in the business afterwards.
 */
export async function chooseDate(context, person, plan, { date, minute, id = 'setup/' + plan.id + '/date' }) {
  const { book, t } = context;
  await book.once(id, {
    look: async () => null, // the same moment chosen twice changes nothing
    act: async () => {
      await person.step('chooses ' + date, async (app) => {
        await openDatePage(app, t);
        if (await waitingDays(app, t)) { // a run that was ended while the days ran left them waiting, and the page takes no new date before
          await app.tap(t('systemDateGoOn'));
          await until(app, async () => !await waitingDays(app, t), 'days still wait before ' + date + ' can be chosen');
          await app.idle();
        }
        await app.fill(t('systemDateNew'), typedDate(date));
        await app.press('Tab');
        const time = (await app.words()).map((line) => /^(?:button: )?(\d\d?:\d\d(?: [AP]M)?)$/.exec(line)?.[1]).find(Boolean); // it says only the time
        if (!time) throw new Error('the page has no button for the time');
        await app.tap(time, { exact: true });
        await pickTime(app, minute);
        await app.set(t('systemDateRunsOn'), false); // the time stands still until the next step moves it
        await app.tap(t('systemDateApply'));
        await app.idle();
        // a jump over several days runs every one of them, and the page has the new date only then
        await until(app, async () => !await waitingDays(app, t) && await standsAt(app, date), 'the business does not stand on ' + date + ' after it was chosen');
      });
      return { minute };
    },
  });
  // Outside the entry of the book: a window that is opened by a later run is new and has the date already.
  await context.windows.loadAgain();
  await enter(person, context, plan.name);
}

/** Opens the page on which the owner chooses the date of the business. */
async function openDatePage(app, t) {
  await openSetting(app, t, t('workspaceSettingsTitle'));
  await app.tap(t('systemDatePageTitle'));
  await app.see(t('systemDateInForce'));
  await app.idle();
}

/** Looks every half second whether [there] holds, and throws [otherwise] when it does not within a minute. */
async function until(app, there, otherwise) {
  for (const end = Date.now() + 60000; !await there(); await app.sleep(500)) if (Date.now() >= end) throw new Error(otherwise);
}

/** What the page of the date says of days that were not run yet, "2 days wait", or undefined when none waits. */
const waitingDays = async (app, t) =>
  (await lines(app)).find((line) => line === t('systemDateWaiting', { count: 1 }) || /^\d+ days wait$/.test(line));

/** Whether the page says that the business stands on [date], as "13 Jan 2027, 11:00 · Europe/Paris" in a line of its own. */
const standsAt = async (app, date) => {
  const [year, month, day] = date.split('-').map(Number), name = new Date(Date.UTC(year, month - 1, day)).toLocaleString('en-US', { month: 'short', timeZone: 'UTC' });
  return (await lines(app)).some((line) => line.startsWith(day + ' ' + name + ' ' + year + ', '));
};

/**
 * Sets up the businesses of [plans], one after the other, each through its owner. Before each of them, and between two of
 * the people who join one, the robot makes way for whoever waits for memory, once this run has done something itself.
 */
export async function setUp(context, plans) {
  const before = context.book.entries.size;
  const started = { ...context, giveWay: async () => { if (context.book.entries.size > before) await context.giveWay(); } };
  for (const plan of plans) {
    await started.giveWay();
    await context.windows.only(plan.owner.id);
    const person = await openAccount(started, plan.owner);
    await openBusiness(started, person, plan);
    await enter(person, started, plan.name);
    await addFunctions(started, person, plan);
    if (plan.date) await chooseDate(started, person, plan, { date: plan.date, minute: plan.minute ?? 0 });
    if (plan.outfit) await fitOut(started, person, plan);
    if (plan.outfit?.till) await addTill(started, person, 'setup/' + plan.id, plan.outfit.till);
    if (plan.outfit?.rules) await setRules(started, person, 'setup/' + plan.id, plan.outfit.rules);
    if (plan.outfit?.rules) await setOpenings(started, person, plan);
    if (plan.outfit?.places) await drawPlaces(started, person, plan);
    await gather(started, person, plan);
    // the window of the owner may have been closed while the others joined
    if (plan.outfit?.shelves) await makeShelves(started, await ownerOf(started, plan), plan);
    if (plan.outfit?.projects) await startProjects(started, await ownerOf(started, plan), plan);
    context.log(plan.id + ' is set up');
  }
}
