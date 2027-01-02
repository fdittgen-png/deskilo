// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A coworking space on its first day: two members join, one of them on a phone. Both want the same seat on the same
// morning, one gets it, the other is told; the seat comes free and the other takes it. Then one service is charged and the
// month is billed, each time with the answer of the server lost on the way: nothing is charged or billed twice. The bill is
// the same figure for the owner, for the member and in the list for the accountant.
import { inflateRawSync } from 'node:zlib';
import {
  chooseDay, clock, createBusiness, enterBusiness, invoiceNumber, money, open, own, registerForVat, shownDay,
  signIn, startOver, switchOn,
} from '../ways.mjs';

const BUSINESS = 'Coworking du Canal';
const SEAT = 'A1';
const PHONE = { width: 390, height: 844 };

// The plan that came with the plan of the tiny space, and a locker, both with 20 % VAT in the price.
const MONTH = 25000;
const LOCKER = { name: 'Locker for a month', price: '12.00', cents: 1200 };
const BILL = MONTH + LOCKER.cents;

const BOOKS = /\/rpc\/create_reservation_once$/;
const CHARGES = /\/rpc\/record_service_charge_v1$/;
const ISSUES = /\/rpc\/\w*issue\w*$/;

// How long what one person does may take to reach the page of the other, where the server sends live updates.
const ARRIVES = { timeout: 30000 };

/** The first day of the month after [date], such as "2027-02-01" for "2027-01-31": its bill holds a whole month. */
export function firstOfNextMonth(date) {
  const [year, month] = date.split('-').map(Number);
  return (month === 12 ? year + 1 : year) + '-' + String(month % 12 + 1).padStart(2, '0') + '-01';
}

/** The first Tuesday after the first of the month [first], a day every space of this kind is open. */
export function tuesdayAfter(first) {
  const day = new Date(first + 'T12:00:00Z');
  do day.setUTCDate(day.getUTCDate() + 1); while (day.getUTCDay() !== 2);
  return day;
}

/** The name the app gives a person who has stated none: their address up to the "@". */
const nameOf = (person) => person.email.split('@')[0];

/** Gives the members what they need here; a new space gives them nothing. */
async function equipMembers(owner, t) {
  await owner.step('opens the rights of the members', async (app) => {
    await open(app, [t('uxNavPeople'), t('navLevelSetup')], t('rolesTitle'));
    await app.tap(t('baseRoleUser'));
    await app.idle();
  });
  for (const right of ['permMakeReservations', 'permUseMessages', 'permViewCalendar', 'permViewMyMoney', 'permViewDirectory']) {
    await owner.step('gives them "' + t(right) + '"', (app) => app.set(t(right), true));
  }
}

/** The code with which a member joins. */
const memberCode = (owner, t) => owner.step('reads the code for members', async (app) => {
  await app.tap(t('settingsTitle'));
  await app.idle();
  if (await app.has(t('uxSettingsSpace'))) await app.tap(t('uxSettingsSpace'));
  await app.tap(t('workspaceCodeTitle'));
  await app.idle();
  const code = /role=user&code=([A-HJ-NP-Z2-9]{10})\b/.exec((await app.words()).join('\n'));
  if (!code) throw new Error('the page shows no code of ten letters and digits');
  return code[1];
});

/** A new person joins with [code] and waits to be let in. */
async function join(person, t, code) {
  await signIn(person, t);
  await person.step('joins with the code', async (app) => {
    await app.tap(t('meInvitationTitle'));
    await app.fill(t('workspaceInviteCodeLabel'), code);
    await app.tap(t('invitationReviewButton'));
    await app.see(BUSINESS);
    await app.tap(t('invitationJoinButton'));
    await app.see(t('pendingApprovalTitle'));
  });
}

/** Opens the page of requests from the bar at the top. */
async function openRequests(app, t) {
  await app.tap(t('titleDashDetail', { first: t('tabEvents'), second: '' }).trim());
  await app.see(t('inboxMessengerDoor'));
}

/** How many half-days the plan includes in the month of [date]: two for every day from Monday to Friday. */
export function halfDaysIn(date) {
  const day = new Date(date.slice(0, 8) + '01T12:00:00Z');
  const month = day.getUTCMonth();
  let count = 0;
  for (; day.getUTCMonth() === month; day.setUTCDate(day.getUTCDate() + 1)) if (day.getUTCDay() % 6) count += 2;
  return count;
}

/** The text of the first file in the archive [bytes], which the app packs beside its report. */
export function firstFileIn(bytes) {
  if (bytes.readUInt32LE(0) !== 0x04034b50) throw new Error('the file is no archive');
  const from = 30 + bytes.readUInt16LE(26) + bytes.readUInt16LE(28);
  const packed = bytes.subarray(from, from + bytes.readUInt32LE(18));
  return (bytes.readUInt16LE(8) ? inflateRawSync(packed) : packed).toString('utf8');
}

/** Comes back to the plan, which is the first page of a member, and looks at [day]; [first] is the day it opens at. */
const openPlan = (person, t, first, day) => person.step('looks at the plan for that Tuesday', async (app) => {
  await app.reload();
  await enterBusiness(app, t);
  await app.idle();
  await app.tap(shownDay(first).replace(/ \d{4}$/, '')); // the day is written without this year
  await app.tap(day.toLocaleDateString('en-US', { timeZone: 'UTC', dateStyle: 'full' }));
  await app.tap(t('commonOk'), { exact: true });
  await app.see(SEAT + ' · ' + t('a11ySeatFree'));
});

/** Opens the sheet of the seat, which says what the booking uses of the plan. */
const openSeat = (person, t, included) => person.step('opens the seat', async (app) => {
  await app.tap(SEAT);
  await app.see(t('bookingUsePlan', { used: 1, included }));
});

const reserve = (app, t) => app.tap(t('planReserveButton'), { exact: true, nth: -1 });
const isMine = (app, t) => app.see(SEAT + ' · ' + t('a11ySeatMine'));

/** Two members want the same seat; the second one is told and sees it as taken, and gets it once it is free again. */
async function wantTheSameSeat({ ana, ben, live, t }, first) {
  const day = tuesdayAfter(first);
  const included = halfDaysIn(first);
  await ana.step('takes the phone', (app) => app.resize(PHONE));
  for (const person of [ana, ben]) await openPlan(person, t, first, day);
  for (const person of [ana, ben]) await openSeat(person, t, included); // both look at the free seat
  await ana.step('books it', async (app) => {
    await reserve(app, t);
    await isMine(app, t);
  });
  await ben.step('is told that it has just been taken, and sees by whom', async (app) => {
    await reserve(app, t);
    await app.see(t('reserveBookingFailed'));
    await app.see(SEAT + ' · ' + t('a11ySeatReserved') + ' · ' + nameOf(ana)); // nobody loaded the page again
  }, { announce: [{ status: 400, path: BOOKS }] });
  await ana.step('cancels her booking', async (app) => {
    await app.tap(SEAT + ' · ' + t('a11ySeatMine'));
    await app.tap(t('planCancelReservationButton'));
    await app.see(SEAT + '?'); // it asks first, and its button has the same name
    await app.tap(t('planCancelReservationButton'));
    await app.see(SEAT + ' · ' + t('a11ySeatFree'));
  });
  if (!live) await openPlan(ben, t, first, day);
  await ben.step('sees the seat free again and books it', async (app) => {
    await app.see(SEAT + ' · ' + t('a11ySeatFree'), ARRIVES);
    await app.tap(SEAT);
    await reserve(app, t);
    await isMine(app, t);
  });
}

/** Charges the locker to [member], once, although the first answer is lost; the member then accepts it. */
async function chargeOnce(owner, member, t) {
  await owner.step('offers a locker', async (app) => {
    await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
    await app.tap(t('servicesNew'));
    await app.fill(t('servicesName'), LOCKER.name);
    await app.fill(t('servicesPrice'), LOCKER.price);
    await app.tap(t('commonSave'));
    await app.see(LOCKER.name);
  });
  const add = t('consumptionAddFor', { price: money(LOCKER.cents) });
  await owner.step('charges it, and is told that it may be recorded although no answer came', async (app) => {
    await open(app, [t('uxNavPeople')], t('membersTitle'));
    await app.tap(nameOf(member), { as: null, nth: 0 }); // the row is no button
    await app.tap(t('memberPageAddService'));
    await app.choose(t('eventTypeServiceCharge'), LOCKER.name);
    const broken = await owner.meet(CHARGES, { lost: true });
    await app.tap(add);
    await app.see(t('requestUnanswered'), { timeout: 60000 });
    await broken.over();
  });
  await owner.step('sends it again as it is', async (app) => {
    await app.tap(add);
    await app.see(t('consumptionRecorded'));
    await app.tap(t('commonClose')); // the page of the member has invoices of its own
    await app.idle();
  });
  await member.step('accepts it', async (app) => {
    await app.reload();
    await enterBusiness(app, t);
    await app.idle();
    await openRequests(app, t);
    await app.tap(t('eventAccept'));
    await app.see(t('eventDecidedAccepted', { what: '' }).trim());
  });
}

/** Bills the month that runs to [member], once, although the answer is lost. */
async function billOnce(owner, member, t) {
  await startOver(owner, t);
  const issue = t('invoiceIssueAmount', { amount: money(BILL) });
  await owner.step('issues the bill of the month, and is told that it is not known whether it exists', async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.tap(t('invoiceCreate'));
    await app.tap(t('invoiceNewMemberMonth'));
    await app.choose(t('invoiceMemberLabel'), nameOf(member));
    await app.tap(t('sessionFeesNextMonth')); // the page begins with the month that is over
    await app.see(issue);
    const broken = await owner.meet(ISSUES, { lost: true });
    await app.tap(issue);
    await app.see(t('invoiceIssueUnknownTitle'), { timeout: 60000 });
    await broken.over();
  });
  await owner.step('looks for it, and finds the one invoice', async (app) => {
    await app.tap(t('invoiceIssueCheckAgain'));
    await app.see(nameOf(member));
  });
  await owner.expectAmount(t('invoicingOwed').toUpperCase(), BILL);
}

/** The bill is the same figure for the member and in the list for the accountant. */
async function compareBill(owner, member, t) {
  await member.step('opens the own invoices', async (app) => {
    await app.reload();
    await enterBusiness(app, t);
    await app.idle();
    await app.tap(own(t, 'menu'));
    await app.tap(t('tabMoney'));
    await app.tap(t('featureInvoicing'));
    await app.see(invoiceNumber(1, t));
    await app.see(money(BILL));
  });
  await owner.step('reads the same bill in the list for the accountant', async (app) => {
    await app.tap(t('featureMore'), { nth: 0 });
    await app.tap(t('invoicingMoreRegister'));
    await app.tap(t('invoiceAccountingExport'));
    await app.tap(t('invoiceExportAccountantCsv'));
    const { bytes } = await app.download(t('handoffSave'));
    const list = firstFileIn(bytes);
    if (list.split(invoiceNumber(1, t)).length !== 2) throw new Error('the list does not hold the one invoice: ' + list);
    if (!/\b262[.,]00\b/.test(list)) throw Object.assign(new Error('the list does not hold the amount'), { expected: '262.00', seen: list });
  });
}

export default {
  name: 'coworking',
  people: ['owner', 'ana', 'ben'],
  async run({ owner, ana, ben, live, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, BUSINESS, {
      country: 'countryNameFR', kind: 'businessKindDescCoworking', plan: 'templateTinyName',
    });
    await switchOn(owner, t, ['featureSystemDateTitle']);
    const first = firstOfNextMonth(clock().date);
    await chooseDay(owner, t, first);
    await registerForVat(owner, t);
    await equipMembers(owner, t);
    const code = await memberCode(owner, t);
    for (const person of [ana, ben]) {
      await join(person, t, code);
      await startOver(owner, t);
      await owner.step('lets them in', async (app) => {
        await openRequests(app, t);
        await app.tap(t('eventAccept'));
        await app.see(t('eventDecidedAccepted', { what: '' }).trim());
      });
      person.place = 'business';
    }
    await wantTheSameSeat({ ana, ben, live, t }, first);
    await chargeOnce(owner, ana, t);
    await billOnce(owner, ana, t);
    await compareBill(owner, ana, t);
  },
};
