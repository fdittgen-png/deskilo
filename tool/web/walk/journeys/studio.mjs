// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A yoga studio sells two passes, a membership and a trial, is paid through the bank, reads its VAT, cancels a place too
// late and checks two clients in to a class that their pass and their trial pay.
import { fixedWords } from '../guard.mjs';
import { becomeStudio, createBusiness, open, registerForVat, SAVE, signIn, switchOn } from '../ways.mjs';

const TEACHER = 'Mila Soler';
const ROOM = 'Garden room';
const FIRST = 'Yin yoga';
const SECOND = 'Vinyasa flow';
const LATER = 'Open practice';

const PASS = 'Pass 10 classes';
const TRIAL = 'Trial class';
const MEMBERSHIP = 'Monthly membership';

// The prices have 20 % VAT in them, and each sale is rounded by itself:
// 160.00 = 133.33 + 26.67, twice; 75.00 = 62.50 + 12.50; 10.00 = 8.33 + 1.67.
const SALES = [
  { first: 'Camille', last: 'Rivet', product: PASS, price: '160.00' },
  { first: 'Marc', last: 'Boismont', product: PASS, price: '160.00' },
  { first: 'Lena', last: 'Morel', product: MEMBERSHIP, price: '75.00' },
  { first: 'Theo', last: 'Garnier', product: TRIAL, price: '10.00' },
];
// 133.33 + 133.33 + 62.50 + 8.33 = 337.49 and 26.67 + 26.67 + 12.50 + 1.67 = 67.51; together the 405.00 that were paid.
const NET = 33749;
const VAT = 6751;
// One class each: 10 − 1 = 9 on the pass, 1 − 1 = 0 on the trial.
const LEFT = { pass: 9, trial: 0 };
const READS_LEFT = 'reads what the pass and the trial still hold after one class';

const BUSINESS = 'Yoga Lumen';

const nameOf = (client) => client.first + ' ' + client.last;

/** The clock of the business, which is in Paris wherever this runs: the date, the weekday and the minute of the day. */
function clock(at = new Date()) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit', weekday: 'long', hour: '2-digit',
    minute: '2-digit', hourCycle: 'h23',
  }).formatToParts(at).map((p) => [p.type, p.value]));
  return {
    date: parts.year + '-' + parts.month + '-' + parts.day, year: parts.year, weekday: parts.weekday,
    minute: Number(parts.hour) * 60 + Number(parts.minute),
  };
}

/**
 * When the three classes start. People can be checked in from 30 minutes before a class until 30 minutes after its
 * end, and a place given back less than 12 hours before the start is given back late. So the first class is just over,
 * the second starts in some minutes and the third in three hours, tomorrow if need be.
 */
function timetable() {
  const now = clock();
  const first = Math.max(0, now.minute - 20); // yesterday's class cannot be made any more
  const at = (minute) => ({
    minute: minute % 1440, weekday: minute < 1440 ? now.weekday : clock(new Date(Date.now() + 86400000)).weekday,
  });
  return [
    { service: FIRST, duration: '20', ...at(first) },
    { service: SECOND, duration: '60', ...at(first + 30) },
    { service: LATER, duration: '60', ...at(first + 200) },
  ];
}

/** Sets the open time picker to [minute] of the day; its words are Flutter's own. */
async function pickTime(app, minute) {
  await app.tap('Switch to text input mode');
  const hour = Math.floor(minute / 60);
  const twelve = await app.has('AM');
  await app.fill('Hour', String(twelve ? hour % 12 || 12 : hour));
  await app.fill('Minute', String(minute % 60).padStart(2, '0'));
  if (twelve) await app.tap(hour < 12 ? 'AM' : 'PM');
  await app.tap('OK');
}

/** The reference a bank takes along with the payment of invoice [number] (ISO 11649): "RF", two check digits, the number. */
function reference(number) {
  const body = number.replaceAll('-', '');
  const digits = [...body + 'RF00'].map((c) => parseInt(c, 36)).join('');
  return 'RF' + String(98n - BigInt(digits) % 97n).padStart(2, '0') + body;
}

/** What is offered, by whom, where and when. */
async function openStudio(owner, t) {
  const classes = [t('featureSessionsTitle')];
  const setup = [...classes, t('navLevelSetup')];
  for (const name of [FIRST, SECOND, LATER]) {
    await owner.step('offers "' + name + '" as a class', async (app) => {
      await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
      await app.tap(t('servicesNew'));
      await app.fill(t('servicesName'), name);
      await app.fill(t('servicesPrice'), name === LATER ? '0' : '20.00'); // the owner's own practice costs nothing
      await app.fill(t('servicesDuration'), '60');
      await app.choose(t('servicesOfferedAs'), t('servicesOfferedClass'));
      await app.fill(t('servicesUsualCapacity'), '12');
      await app.tap(t('commonSave'));
      await app.see(name);
    });
  }
  await owner.step('adds a teacher', async (app) => {
    await open(app, setup, t('sessionPractitionersTitle'));
    await app.tap(t('sessionPractitionerAdd'));
    await app.fill(t('sessionPractitionerName'), TEACHER);
    for (const name of [FIRST, SECOND, LATER]) await app.tap(name);
    await app.tap(SAVE);
    await app.see(TEACHER);
  });
  await owner.step('adds a room', async (app) => {
    await open(app, setup, t('sessionRoomsTitle'));
    await app.tap(t('sessionRoomAdd'));
    await app.fill(t('servicesName'), ROOM);
    await app.fill(t('sessionRoomCapacity'), '12');
    await app.tap(SAVE);
    await app.see(ROOM);
  });
  for (const entry of timetable()) {
    await owner.step('puts "' + entry.service + '" on the timetable', async (app) => {
      await open(app, classes, t('sessionTimetableTitle'));
      await app.tap(t('sessionTimetableAdd'));
      await app.tap(entry.service);
      await app.tap(TEACHER);
      await app.tap(ROOM);
      await app.tap(entry.weekday);
      await app.tap(fixedWords(t('sessionTimetableStarts')));
      await pickTime(app, entry.minute);
      await app.fill(t('sessionTimetableDuration'), entry.duration);
      await app.tap(SAVE);
      await app.see('Saved: '); // "Saved: 8 sessions for the coming weeks."
    });
  }
  // A new product starts from the last pass, so every number is typed.
  for (const { name, kind, sessions, price } of [
    { name: PASS, kind: 'sessionProductKindPass', sessions: '10', price: '160.00' },
    { name: MEMBERSHIP, kind: 'sessionProductKindMembership', price: '75.00' },
    { name: TRIAL, kind: 'sessionProductKindTrial', sessions: '1', price: '10.00' },
  ]) {
    await owner.step('sells "' + name + '" from now on', async (app) => {
      await open(app, setup, t('sessionProductsTitle'));
      await app.tap(t('sessionProductAdd'));
      await app.tap(t(kind));
      await app.fill(t('servicesName'), name);
      if (sessions) {
        await app.fill(t('sessionProductSessions'), sessions);
        await app.fill(t('sessionProductValidity'), '180');
      }
      await app.fill(t('servicesPrice'), price);
      await app.tap(SAVE);
      await app.see(name);
    });
  }
}

/**
 * Checks [client] in to the class [service] as somebody who walks in; [isNew] adds the person. At this width a class of
 * the roster says that it is a progress bar, not a button, so it is opened by a click on its words.
 */
async function walkIn(owner, t, service, client, isNew) {
  await owner.step('checks ' + nameOf(client) + ' in to "' + service + '"', async (app) => {
    await open(app, [t('featureSessionsTitle')], t('sessionRosterTitle'));
    await app.see(service);
    await app.click(service);
    await app.tap(t('sessionWalkInAction'));
    await app.fill(t('sessionClientSearch'), client.first);
    if (isNew) {
      await app.tap(t('sessionClientNew'));
      await app.fill(t('personalInfoFirstName'), client.first);
      await app.fill(t('billingCustomerLastName'), client.last);
    } else {
      await app.tap(nameOf(client));
    }
    await app.tap(t('sessionWalkInSubmit'));
    await app.see(fixedWords(t('sessionWalkInDone')));
  });
}

/** Sells each client what they came for. The first class was their first visit: only who has visited can buy here. */
async function sellPasses(owner, t) {
  for (const client of SALES) await walkIn(owner, t, FIRST, client, true);
  for (const client of SALES) {
    await owner.step('sells "' + client.product + '" to ' + nameOf(client), async (app) => {
      await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
      await app.tap(nameOf(client));
      await app.tap(t('deskTaskSell'));
      await app.choose(t('deskTaskProduct'), client.product);
      await app.tap(t('deskTaskSell')); // the sheet's own button says the same
      await app.see(t('deskTaskSold').split('{name}')[1].replace(/^\.\s*/, '')); // "The invoice has been issued."
    });
  }
}

/** The four invoices are paid into the bank; the statement comes as a spreadsheet, each line with its reference. */
async function bePaid(owner, t) {
  const money = [t('uxNavFinance')];
  const { date, year } = clock();
  // The first invoices of a new business are numbered 0001 to 0004, in the order of the sales.
  const lines = SALES.map(({ price }, i) => {
    const number = 'INV-' + year + '-000' + (i + 1);
    return [date, price, number + ' ' + reference(number)].join(',');
  });
  await owner.step('adds the bank account', async (app) => {
    await open(app, money, t('bankStatementsTitle'));
    await app.tap(t('bankAccountsTitle'));
    await app.tap(t('bankAccountAdd'));
    await app.fill(t('bankAccountName'), 'Current account');
    await app.tap(SAVE);
    await app.see('Current account');
  });
  await owner.step('reads the bank statement in', async (app) => {
    // the page of the bank hears of the invoices of the desk by a live update, and the local server sends none
    await app.reload();
    await app.click(BUSINESS + ' · '); // the app starts over at the person's own page: "Yoga Lumen · Test business"
    await app.idle();
    await open(app, money, t('bankStatementsTitle'));
    await app.upload(t('bankImportAction'), 'statement.csv', ['Date,Amount,Text', ...lines, ''].join('\n'));
    await app.tap(t('bankFormatCsv'));
    await app.tap(t('bankFormatRead'));
    await app.see(t('bankCsvTitle'));
    await app.choose(t('bankCsvDate'), 'Date');
    await app.choose(t('bankCsvAmount'), 'Amount');
    await app.choose(t('bankCsvRemittance'), 'Text');
    await app.tap(t('bankFormatRead'));
    await app.see(t('bankImported', { created: 4 }).split(',')[0]); // "Imported: 4 new entries"
  });
  await owner.step('confirms that the four payments settle the four invoices', async (app) => {
    const confirm = t('bankConfirmReferences', { count: 4 });
    await app.tap(confirm);
    await app.see(t('bankBatchTitle'));
    await app.tap(confirm); // the question's own button says the same
  });
  // Paid, the pass and the trial are open for use, whole.
  await owner.step('sees the pass and the trial ready for use', async (app) => {
    await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
    await app.see(t('deskCustomersSessionsLeft', { name: PASS, left: 10 }));
    await app.see(t('deskCustomersSessionsLeft', { name: TRIAL, left: 1 }));
  });
}

/** In France VAT on services falls due when they are paid: the return of this period holds the four sales. */
async function readVat(owner, t) {
  await owner.step('prepares the VAT return', async (app) => {
    await open(app, [t('uxNavFinance')], t('vatDeclTitle'));
    await app.tap(t('vatDeclGenerate'));
    await app.see(fixedWords(t('vatDeclNetAmount')));
  });
  const [net, vat] = t('vatDeclTotalsLine').split(/\{\w+\}/).map((s) => s.trim()); // "Totals:" and "· VAT"
  await owner.expectAmount(net, NET);
  await owner.expectAmount(vat, VAT);
}

/** Only who booked can cancel late; what the desk cancels for a client never is. So the owner books a place. */
async function cancelLate(owner, t) {
  const act = (key) => t('sessionActOn', { action: t(key), target: LATER }); // "Book: Open practice, Tue, …"
  await owner.step('books a place in a class of today', async (app) => {
    await open(app, [t('featureSessionsTitle')], t('navBookClass'));
    await app.tap(act('sessionBookingBook'), { nth: 0 });
    await app.see(act('sessionBookingCancel'));
  });
  await owner.step('gives the place back too late', async (app) => {
    await app.tap(act('sessionBookingCancel'), { nth: 0 });
    await app.see(t('sessionBookingLateTitle'));
    await app.tap(t('sessionBookingCancel'));
    await app.see(t('sessionBookingCancelledLate'));
  });
}

export default {
  name: 'studio',
  people: ['owner'],
  // A class of the timetable has no price yet, so nothing is taken from the pass that pays it.
  expectedToFail: 5459,
  failsAt: READS_LEFT,
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, BUSINESS, { country: t('countryNameFR') });
    await becomeStudio(owner, t);
    await switchOn(owner, t, ['featureStandaloneInvoicingTitle', 'featureVatDeclarationsTitle', 'featureBankImportTitle']);
    await registerForVat(owner, t);
    await openStudio(owner, t);
    await sellPasses(owner, t);
    await bePaid(owner, t);
    await readVat(owner, t);
    await cancelLate(owner, t);
    const [camille, , , theo] = SALES;
    await walkIn(owner, t, SECOND, camille, false);
    await walkIn(owner, t, SECOND, theo, false);
    await owner.step(READS_LEFT, async (app) => {
      await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
      await app.see(t('deskCustomersSessionsLeft', { name: PASS, left: LEFT.pass }));
      await app.see(t('deskCustomersSessionsLeft', { name: TRIAL, left: LEFT.trial }));
    });
  },
};
