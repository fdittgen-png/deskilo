// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business of the town has to know before its first day: who it is, its account at the bank with what was on it,
// and its customers, suppliers and items. The names come from the lines of the scenario itself; the plan says under
// "outfit" what no line says:
//
//   {"identity": {"vatId": "FR…", "street": "…", "postalCode": "…", "city": "…"}, "bank": "Current account",
//    "leaveOut": ["Walk-ins"], "items": {"Lamp": "65"}}
//
// A business that charges no VAT has "answer" in its identity, the key of its answer on the page, and no "vatId".
// and for a business that gives classes, "on" being the hours of each one in the week:
//
//   {"studio": {"teacher": "Ada Moss", "room": "Studio", "places": "10",
//    "classes": [{"name": "Yoga", "price": "12.00", "minutes": "60", "on": [{"weekday": "Tuesday", "minute": 1110}]}],
//    "products": [{"name": "Month", "kind": "sessionProductKindMembership", "price": "70.00", "aMonth": "8"}]}}
//
// "substitutes" of the studio are others who may give its classes on a day, {"substitutes": ["Bo Hill"]}.
// A class that is held on one day besides, such as the one before a holiday, says so with "alsoOn": [{"date": "2031-01-08", "minute": 1110,
// "room": "Annexe"}]; the owner puts it on the timetable for that day when the first of its people books.
// A card of ten is {"name": "10-class card", "kind": "sessionProductKindPass", "sessions": "10", "days": "180", "price": "100.00"}; a class
// with an empty "on" stands on its single days only.
// "aMonth" is there when a membership has so many classes a month; without it there is no limit, and the app counts none.
// "leaveOut" are names that stand for no customer or supplier, "items" the price of each item with VAT in it. What the
// app can read from a file is handed over as one; a person with sixty customers would do the same.
import { open, pickTime, SAVE, readStatement, typeBankAccount, typeIdentity } from '../walk/ways.mjs';
import { personIn } from './people.mjs';
import { table } from './reader.mjs';

/** What the business [plan] is fitted out with: its outfit in the plan with the names that [scenario] has for it. */
export function outfitOf(scenario, { id, outfit }) {
  const businesses = new Map(table(scenario, 'Workspaces').map((w) => [w.ID, w]));
  const nameOf = (words) => businesses.get(words)?.Business ?? words;
  // what a later part of the scenario adds stands behind what was there before it: a business may have those records already
  const late = (d) => Number(d.ID.startsWith('X')), documents = [...table(scenario, 'Documents')].sort((a, b) => late(a) - late(b));
  const left = new Set(outfit.leaveOut ?? []);
  const names = (mine, other) => [...new Set(documents.filter((d) => d[mine] === id && !left.has(d[other])).map((d) => nameOf(d[other])))];
  return {
    ...outfit,
    opening: Number(businesses.get(id)['Opening EUR']),
    customers: names('Seller', 'Buyer').map((name) => {
      const person = personIn(scenario, id, name);
      return person ? { name, person } : { name };
    }),
    suppliers: names('Buyer', 'Seller').map((name) => ({ name })),
    items: Object.entries(outfit.items ?? {}).map(([name, price]) => ({ name, price })),
  };
}

/**
 * The kinds of records that come from a file: where the list of each stands in the menu, the heading of its card on the
 * page of the files, and its columns by the keys of their titles with what stands in them.
 */
const FILES = {
  customers: {
    menu: ['uxNavSales', 'billingCustomersTitle'], card: 'fecAccountCustomers',
    // a person is written down as one: the app joins the record of a person only with that of a person
    columns: {
      exportColumnNameCompany: (r) => (r.person ? '' : r.name),
      exportColumnNameFirstName: (r) => r.person?.name.split(' ')[0] ?? '',
      exportColumnNameLastName: (r) => r.person?.name.split(' ').slice(1).join(' ') ?? '',
    },
  },
  suppliers: {
    menu: ['navPurchasesGroup', 'bookRoleSuppliers'], card: 'bookRoleSuppliers',
    columns: { exportColumnNameName: (r) => r.name },
  },
  items: {
    menu: ['permModuleStock', 'stockItemsTitle'], card: 'takeOnKindItems',
    columns: { exportColumnNameName: (r) => r.name, standaloneInvoiceLineUnit: (r, t) => t('standaloneUnitPiece'), servicesPrice: (r) => r.price },
  },
};

/** The file of [records] of one [kind] of FILES, with the columns that they need, as a spreadsheet writes it; each has a number, which it is found by again; [before] of them came with an earlier file. */
export function fileOf(kind, records, t, before = 0) {
  // a column in which no record has anything is left out
  const columns = Object.fromEntries(Object.entries(FILES[kind].columns).filter(([, of]) => records.some((r) => of(r, t))));
  const cell = (words) => (/[",\n]/.test(words) ? '"' + words.replaceAll('"', '""') + '"' : words);
  const rows = records.map((r, i) => [kind[0].toUpperCase() + String(before + i + 1).padStart(3, '0'), ...Object.values(columns).map((of) => of(r, t))]);
  return [['takeOnColumnKey', ...Object.keys(columns)].map((key) => t(key)), ...rows].map((row) => row.map(cell).join(',') + '\n').join('');
}

/** Has [person] bring [all] records of one [kind] from a file, once, and those that the scenario has gained since from another one. */
export async function bring({ book, t }, person, id, kind, all) {
  const keyAfter = (count) => id + '/' + kind + (count ? ' from ' + (count + 1) : '');
  let before = 0;
  for (let came; (came = book.of(keyAfter(before))?.gave?.count); ) before += came;
  const records = all.slice(before), key = keyAfter(before);
  if (!records.length) return;
  const { menu, card } = FILES[kind];
  const many = { kind, count: records.length, shown: records.length };
  await book.once(key, {
    // the server knows the numbers in a file it has read, so the same file again adds nothing
    look: async () => null,
    act: async () => {
      await person.step('brings a file with ' + records.length + ' ' + kind + ' and has it checked', async (app) => {
        // the empty list of the kind offers the files; one with records in it does not, and the page of all lists has them
        if (before) await open(app, [t('uxNavWorkspace')], t('deploymentKindMasterData'));
        else await open(app, [t(menu[0])], t(menu[1]));
        await app.tap(t('featureDataTakeOnTitle'));
        await app.upload(t('takeOnChoose'), kind + '.csv', fileOf(kind, records, t, before), { under: t(card) });
        await app.tap(t('takeOnCheckLines', many));
        await app.see(t('takeOnCanAdd', many));
      });
      await person.step('adds the ' + kind + ' of the file', async (app) => {
        await app.tap(t('takeOnAdd', many));
        await app.see(t('takeOnAdded', many));
      });
      return { count: records.length };
    },
  });
}

/**
 * Gives the classes and the room, which came in with an earlier run, the price and the places that the plan has now.
 * A class that nobody is booked into follows the price by itself, but the places are said once more in its hours.
 */
async function correctStudio({ book, t }, id, once, { inSetup, room, places, classes }) {
  for (const { name, price } of classes) {
    await once('class/' + name + '/' + price + '/' + places, 'offers "' + name + '" for ' + price + ' and ' + places + ' people', async (app) => {
      await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
      await app.tap(name, { nth: 0 });
      await app.idle();
      await app.fill(t('servicesPrice'), price);
      await app.fill(t('servicesUsualCapacity'), places);
      await app.tap(t('commonSave'));
      await app.idle();
      await app.see(name);
    });
  }
  await once('room/' + room + '/' + places, 'has ' + places + ' places in "' + room + '"', async (app) => {
    await open(app, inSetup, t('sessionRoomsTitle'));
    await app.tap(room, { nth: 0 });
    await app.idle();
    await app.fill(t('sessionRoomCapacity'), places);
    await app.tap(SAVE);
    await app.idle();
    await app.see(room);
  });
  // an entry of the timetable keeps the places that it was made with
  for (const { name, on } of classes) {
    for (const { weekday, minute } of on) {
      if (book.of(id + '/hours/' + name + '/' + weekday + '/' + minute)?.state !== 'done') continue;
      await once('hours/' + name + '/' + weekday + '/' + minute + '/' + places, 'gives "' + name + '" of each ' + weekday + ' ' + places + ' places', async (app) => {
        await open(app, [t('featureSessionsTitle')], t('sessionTimetableTitle'));
        await app.tap(name + ', ' + weekday, { nth: 0 });
        await app.see(t('sessionTimetableEdit'));
        await app.idle();
        await app.fill(t('sessionTimetableCapacity'), places);
        await app.tap(SAVE);
        const said = await app.see('Saved');
        return { said: said.text };
      });
    }
  }
}

/** Sets up what a business with classes offers: the classes, who gives them and where, their hours, and what is sold for them. */
async function openStudio({ book, t }, person, id, { teacher, substitutes = [], room, otherRooms = [], places, classes, products = [] }) {
  const inClasses = [t('featureSessionsTitle')];
  const inSetup = [...inClasses, t('navLevelSetup')];
  const once = (what, words, act) => book.once(id + '/' + what, { look: async () => null, act: () => person.step(words, act) });
  const there = book.of(id + '/room')?.state === 'done'; // it came in with an earlier run, and the plan may say something else now
  const known = classes.filter(({ name }) => book.of(id + '/class/' + name)?.state === 'done');
  if (there) await correctStudio({ book, t }, id, once, { inSetup, room, places, classes: known });
  for (const one of classes) {
    await once('class/' + one.name, 'offers "' + one.name + '" as a class', async (app) => {
      await open(app, [t('uxNavSales'), t('navLevelSetup')], t('servicesTitle'));
      await app.tap(t('servicesNew'));
      await app.fill(t('servicesName'), one.name);
      // the choice before the numbers: the fields of a class unfold with it (walk/journeys/studio.mjs)
      await app.choose(t('servicesOfferedAs'), t('servicesOfferedClass'));
      await app.fill(t('servicesPrice'), one.price);
      await app.fill(t('servicesDuration'), one.minutes);
      await app.fill(t('servicesUsualCapacity'), places);
      await app.tap(t('commonSave'));
      await app.see(one.name);
    });
  }
  const addTeacher = (what, name) => once(what, 'adds the teacher "' + name + '"', async (app) => {
    await open(app, inSetup, t('sessionPractitionersTitle'));
    await app.tap(t('sessionPractitionerAdd'));
    await app.fill(t('sessionPractitionerName'), name);
    for (const one of classes) await app.tap(one.name);
    await app.tap(SAVE);
    await app.see(name);
  });
  await addTeacher('teacher', teacher);
  // a class that the plan got later is not among those which the teacher, who was there before, gives
  for (const { name } of there ? classes.filter((one) => !known.includes(one)) : []) {
    await once('teaches/' + name, 'has "' + teacher + '" give "' + name + '" too', async (app) => {
      await open(app, inSetup, t('sessionPractitionersTitle'));
      await app.tap(teacher, { nth: 0 });
      await app.idle();
      await app.tap(name, { nth: -1 });
      await app.tap(SAVE);
      await app.idle();
    });
  }
  const addRoom = (what, name) => once(what, 'adds the room "' + name + '"', async (app) => {
    await open(app, inSetup, t('sessionRoomsTitle'));
    await app.tap(t('sessionRoomAdd'));
    await app.fill(t('servicesName'), name);
    await app.fill(t('sessionRoomCapacity'), places);
    await app.tap(SAVE);
    await app.see(name);
  });
  await addRoom('room', room);
  for (const { name, kind, price, aMonth, sessions, days } of products) {
    await once('product/' + name, 'sells "' + name + '" from now on', async (app) => {
      await open(app, inSetup, t('sessionProductsTitle'));
      await app.tap(t('sessionProductAdd'));
      await app.tap(t(kind));
      await app.fill(t('servicesName'), name);
      await app.fill(t('servicesPrice'), price);
      if (aMonth) {
        await app.tap(t('sessionProductQuotaMonth'));
        await app.fill(t('sessionProductQuota'), aMonth);
      }
      if (sessions) await app.fill(t('sessionProductSessions'), sessions);
      if (days) await app.fill(t('sessionProductValidity'), days);
      await app.tap(SAVE);
      await app.see(name);
    });
  }
  for (const { name, minutes, on } of classes) {
    for (const { weekday, minute } of on) {
      await once('hours/' + name + '/' + weekday + '/' + minute, 'puts "' + name + '" on the timetable of each ' + weekday, async (app) => {
        await open(app, inClasses, t('sessionTimetableTitle'));
        await app.tap(t('sessionTimetableAdd'));
        await app.tap(name);
        await app.see(room); // the only teacher and the only room are chosen already
        await app.tap(weekday);
        await app.tap(t('sessionTimetableStartTime'));
        await pickTime(app, minute);
        await app.fill(t('sessionTimetableDuration'), minutes);
        await app.tap(SAVE);
        const said = await app.see('Saved: '); // "Saved: 8 sessions for the coming weeks."
        return { said: said.text };
      });
    }
  }
  // after the hours: as long as there is one room, the form of the timetable has it chosen already
  for (const name of otherRooms) await addRoom('another room/' + name, name);
  for (const name of substitutes) await addTeacher('substitute/' + name, name);
}

/** Gives each of the [items], which came in with an earlier run, the price that the plan has now; the app says no other price then. */
async function correctPrices({ book, t }, person, id, items) {
  for (const { name, price } of items) {
    await book.once(id + '/price/' + name + '/' + price, {
      look: async () => null, // the same price typed twice changes nothing
      act: () => person.step('sells "' + name + '" for ' + price, async (app) => {
        await open(app, [t('permModuleStock')], t('stockItemsTitle'));
        await app.tap(name, { nth: 0 });
        await app.idle();
        await app.tap(t('stockItemEditDetails'));
        await app.fill(t('servicesPrice'), price);
        await app.tap(SAVE);
        await app.idle();
        await app.see('€' + Number(price).toFixed(2));
      }),
    });
  }
}

/** Fits the business of [plan] out through [person], who owns it and stands in it. */
export async function fitOut(context, person, plan) {
  const { book, t } = context;
  const { identity, bank, opening, customers, suppliers, items, studio } = plan.outfit;
  const id = 'setup/' + plan.id;
  if (identity) {
    await book.once(id + '/identity', {
      look: async () => null,
      act: () => person.step('states the legal identity', async (app) => {
        await typeIdentity(app, t, identity);
        await app.tap(t('commonSave'));
        await app.see(t('legalIdentitySaved'));
      }),
    });
  }
  if (bank) {
    await book.once(id + '/bank', {
      look: async () => null,
      act: () => person.step('adds the bank account', async (app) => {
        await typeBankAccount(app, t, bank);
        await app.tap(SAVE);
        await app.see(bank);
      }),
    });
    await book.once(id + '/opening', {
      look: async () => null, // the app says of a statement it knows that it was imported before
      act: () => readStatement(person, t, [{ date: plan.date, amount: opening.toFixed(2), text: 'Opening balance' }]),
    });
  }
  await bring(context, person, id, 'customers', customers);
  await bring(context, person, id, 'suppliers', suppliers);
  const there = book.of(id + '/items')?.state === 'done';
  await bring(context, person, id, 'items', items);
  if (there) await correctPrices(context, person, id, items);
  if (studio) await openStudio(context, person, id, studio);
}
