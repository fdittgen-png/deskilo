// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A yoga studio sells two passes, a membership and a trial, is paid through the bank, reads its VAT, cancels a place
// too late and checks two clients in to a class that their pass and their trial pay. Before that somebody else starts a
// studio from the configuration that is ready-made for one, and finds what it holds.
import { fixedWords } from '../guard.mjs';
import {
  addBankAccount, becomeStudio, clock, createBusiness, expectVatReturn, invoiceNumber, open, pickTime, readStatement,
  reference, registerForVat, SAVE, signIn, startOver, switchOn,
} from '../ways.mjs';

const TEACHER = 'Mila Soler';
const ROOM = 'Garden room';
const FIRST = 'Yin yoga';
const SECOND = 'Vinyasa flow';
const LATER = 'Open practice';

const PASS = 'Pass 10 classes';
const TRIAL = 'Trial class';
const MEMBERSHIP = 'Monthly membership';

// The only four invoices are for these sales. A single class costs 20.00, but the first one has begun when it is put on
// the timetable, and only a class still to come takes the price of its service: walking in to it owes nothing.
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
// One class each, the second one, which has its price: 10 − 1 = 9 on the pass, 1 − 1 = 0 on the trial.
const LEFT = { pass: 9, trial: 0 };

const nameOf = (client) => client.first + ' ' + client.last;

/**
 * When the three classes start. People can be checked in from 30 minutes before a class until 30 minutes after its
 * end, and a place given back less than 12 hours before the start is given back late. So the first class is just over,
 * the second starts in some minutes and the third in three hours, tomorrow if need be. When they are put
 * on the timetable the first has to have begun, or its walk-ins would owe the single price, and the second must not
 * have begun, or it would have no price for a pass to pay.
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

/** What is offered, by whom, where and when. Answers the weekday of the third class. */
async function openStudio(owner, t) {
  const classes = [t('featureSessionsTitle')];
  const setup = [...classes, t('navLevelSetup')];
  const typeClass = async (app, name) => {
    await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
    await app.tap(t('servicesNew'));
    await app.fill(t('servicesName'), name);
    // The fields of a class unfold while the menu still lies over the form, and what stands below them keeps its old
    // place for whoever reads the page by its nodes: "Save" lay over the new fields. An empty field above them that
    // takes the cursor moves its label and has the form laid out anew. So price and duration come after the choice.
    await app.choose(t('servicesOfferedAs'), t('servicesOfferedClass'));
    await app.fill(t('servicesPrice'), name === LATER ? '0' : '20.00'); // a class with a price needs a pass to book
    await app.fill(t('servicesDuration'), '60');
    await app.fill(t('servicesUsualCapacity'), '12');
  };
  await owner.measure('Service', { fill: (app) => typeClass(app, FIRST), button: t('commonSave') });
  for (const name of [FIRST, SECOND, LATER]) {
    await owner.step('offers "' + name + '" as a class', async (app) => {
      await typeClass(app, name);
      await app.tap(t('commonSave'));
      await app.see(name);
    });
  }
  const typeTeacher = async (app) => {
    await open(app, setup, t('sessionPractitionersTitle'));
    await app.tap(t('sessionPractitionerAdd'));
    await app.fill(t('sessionPractitionerName'), TEACHER);
    for (const name of [FIRST, SECOND, LATER]) await app.tap(name);
  };
  await owner.measure('Teacher', { fill: typeTeacher, button: SAVE });
  await owner.step('adds a teacher', async (app) => {
    await typeTeacher(app);
    await app.tap(SAVE);
    await app.see(TEACHER);
  });
  const typeRoom = async (app) => {
    await open(app, setup, t('sessionRoomsTitle'));
    await app.tap(t('sessionRoomAdd'));
    await app.fill(t('servicesName'), ROOM);
    await app.fill(t('sessionRoomCapacity'), '12');
  };
  await owner.measure('Room', { fill: typeRoom, button: SAVE });
  await owner.step('adds a room', async (app) => {
    await typeRoom(app);
    await app.tap(SAVE);
    await app.see(ROOM);
  });
  const typeEntry = async (app, entry) => {
    await open(app, classes, t('sessionTimetableTitle'));
    await app.tap(t('sessionTimetableAdd'));
    await app.tap(entry.service);
    // the only teacher and the only room are chosen already; a tap on her name would find the buttons that move her or
    // take her out
    await app.see(TEACHER);
    await app.see(ROOM);
    await app.tap(entry.weekday);
    await app.tap(t('sessionTimetableStartTime'));
    await pickTime(app, entry.minute);
    await app.fill(t('sessionTimetableDuration'), entry.duration);
  };
  // before the hours of the three classes are worked out: from then on every minute counts
  await owner.measure('Entry of the timetable', { fill: (app) => typeEntry(app, timetable()[0]), button: SAVE });
  const plan = timetable();
  for (const entry of plan) {
    await owner.step('puts "' + entry.service + '" on the timetable', async (app) => {
      await typeEntry(app, entry);
      await app.tap(SAVE);
      await app.see('Saved: '); // "Saved: 8 sessions for the coming weeks."
    });
  }
  // A new product starts with the numbers of its kind; every number is typed all the same.
  const products = [
    { name: PASS, kind: 'sessionProductKindPass', sessions: '10', price: '160.00' },
    { name: MEMBERSHIP, kind: 'sessionProductKindMembership', price: '75.00' },
    { name: TRIAL, kind: 'sessionProductKindTrial', sessions: '1', price: '10.00' },
  ];
  const typeProduct = async (app, { name, kind, sessions, price }) => {
    await open(app, setup, t('sessionProductsTitle'));
    await app.tap(t('sessionProductAdd'));
    await app.tap(t(kind));
    await app.fill(t('servicesName'), name);
    if (sessions) {
      await app.fill(t('sessionProductSessions'), sessions);
      await app.fill(t('sessionProductValidity'), '180');
    }
    await app.fill(t('servicesPrice'), price);
  };
  await owner.measure('Pass', { fill: (app) => typeProduct(app, products[0]), button: SAVE });
  for (const product of products) {
    await owner.step('sells "' + product.name + '" from now on', async (app) => {
      await typeProduct(app, product);
      await app.tap(SAVE);
      await app.see(product.name);
    });
  }
  return plan.at(-1).weekday;
}

/**
 * Fills in that [client] walks in to the class [service]; [isNew] adds the person. A class of the
 * roster is a button named by its service, its start and its places, so it is opened by its name.
 */
async function typeWalkIn(app, t, service, client, isNew) {
  await open(app, [t('featureSessionsTitle')], t('sessionRosterTitle'));
  await app.tap(service);
  await app.tap(t('sessionAddClientAction'));
  await app.fill(t('sessionClientSearch'), client.first);
  if (isNew) {
    await app.tap(t('sessionClientNew'));
    await app.fill(t('personalInfoFirstName'), client.first);
    await app.fill(t('billingCustomerLastName'), client.last);
  } else {
    await app.tap(nameOf(client));
  }
}

/** Checks [client] in as typeWalkIn types it. */
async function walkIn(owner, t, service, client, isNew) {
  await owner.step('checks ' + nameOf(client) + ' in to "' + service + '"', async (app) => {
    await typeWalkIn(app, t, service, client, isNew);
    await app.tap(t('sessionWalkInSubmit'));
    await app.see(fixedWords(t('sessionWalkInDone')));
  });
}

/** Sells each client what they came for. The first class was their first visit: only who has visited can buy here. */
async function sellPasses(owner, t) {
  for (const client of SALES) await walkIn(owner, t, FIRST, client, true);
  // after the walk-ins, which the class takes only for half an hour; the form for one more person is the same
  await owner.measure('Walk-in of a new client', {
    fill: (app) => typeWalkIn(app, t, FIRST, { first: 'Ines', last: 'Caron' }, true), button: t('sessionWalkInSubmit'),
  });
  const chooseProduct = async (app, client) => {
    await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
    await app.tap(nameOf(client));
    // the page has a sale of its own at its head: this one is the client's, further down beside "Grant for free"
    await app.see(t('deskTaskGrant'));
    await app.tap(t('deskTaskSell'), { nth: -1 });
    await app.choose(t('deskTaskProduct'), client.product);
  };
  // the sheet's own button says the same as the one that opened it
  await owner.measure('Sale of a pass', { fill: (app) => chooseProduct(app, SALES[0]), button: t('deskTaskSell') });
  for (const client of SALES) {
    await owner.step('sells "' + client.product + '" to ' + nameOf(client), async (app) => {
      await chooseProduct(app, client);
      await app.tap(t('deskTaskSell')); // the sheet's own button says the same
      await app.see(t('deskTaskSold').split('{name}')[1].replace(/^\.\s*/, '')); // "The invoice has been issued."
    });
  }
}

/** The four invoices are paid into the bank; the statement comes as a spreadsheet, each line with its reference. */
async function bePaid(owner, t) {
  // The first invoices of a new business are numbered 0001 to 0004, in the order of the sales.
  const lines = SALES.map(({ price }, i) => {
    const number = invoiceNumber(i + 1);
    return { amount: price, text: number + ' ' + reference(number) };
  });
  await addBankAccount(owner, t);
  await startOver(owner, t); // the page of the bank does not know the invoices of the desk yet
  await readStatement(owner, t, lines);
  await owner.step('confirms that the four payments settle the four invoices', async (app) => {
    const confirm = t('bankSureConfirm', { count: 4, total: '€405.00' });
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

/** Only who booked can cancel late; what the desk cancels for a client never is. So the owner books a place. */
async function cancelLate(owner, t, laterDay) {
  const act = (key) => t('sessionActOn', { action: t(key), target: LATER }); // "Book: Open practice, Tue, …"
  await owner.step('books a place in a class of the next hours', async (app) => {
    await open(app, [t('featureSessionsTitle')], t('navBookClass'));
    // the page shows this week, and late on a Sunday the class in three hours is one of the next
    if (clock().weekday === 'Sunday' && laterDay === 'Monday') await app.tap(t('calendarNext'));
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

/**
 * [starter] creates a studio from the ready-made configuration, reads what is left to do and finds one of its classes on
 * the page of the services.
 */
async function startReadyMade(starter, t) {
  await signIn(starter, t);
  await createBusiness(starter, t, 'Studio Horizon', {
    country: 'countryNameFR', kind: 'businessKindDescStudio', plan: { name: 'Yoga and movement studio' },
  });
  // The configuration states no price, so a notice names what still needs one; it lies over the menu until it is read.
  await starter.step('reads what is left to do after the configuration', async (app) => {
    await app.see(t('configurationStillToDo'));
    await app.tap(t('commonOk'), { exact: true });
  });
  await starter.step('finds the Pilates class that came with the configuration', async (app) => {
    await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
    await app.see('Pilates class');
  });
}

export default {
  name: 'studio',
  people: ['starter', 'owner'],
  async run({ starter, owner, t }) {
    await startReadyMade(starter, t);
    await signIn(owner, t);
    // It begins as a service business: this is the one journey that changes the kind on the page of the settings.
    await createBusiness(owner, t, 'Yoga Lumen', { country: 'countryNameFR', kind: 'businessKindDescService' });
    await becomeStudio(owner, t);
    // With the service business came invoices and the VAT return, with the studio its classes and passes.
    await switchOn(owner, t, ['featureBankImportTitle']);
    await registerForVat(owner, t);
    const laterDay = await openStudio(owner, t);
    await sellPasses(owner, t);
    await bePaid(owner, t);
    // In France VAT on services falls due when they are paid: the return of this period holds the four sales.
    await expectVatReturn(owner, t, { net: NET, vat: VAT });
    await cancelLate(owner, t, laterDay);
    const [camille, , , theo] = SALES;
    await walkIn(owner, t, SECOND, camille, false);
    await walkIn(owner, t, SECOND, theo, false);
    await owner.step('reads what the pass and the trial still hold after one class', async (app) => {
      await open(app, [t('featureSessionsTitle')], t('deskCustomersTitle'));
      await app.see(t('deskCustomersSessionsLeft', { name: PASS, left: LEFT.pass }));
      await app.see(t('deskCustomersSessionsLeft', { name: TRIAL, left: LEFT.trial }));
    });
  },
};
