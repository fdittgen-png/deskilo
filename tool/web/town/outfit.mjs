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
// "leaveOut" are names that stand for no customer or supplier, "items" the price of each item with VAT in it. What the
// app can read from a file is handed over as one; a person with sixty customers would do the same.
import { open, SAVE, readStatement, typeBankAccount, typeIdentity } from '../walk/ways.mjs';
import { table } from './reader.mjs';

/** What the business [plan] is fitted out with: its outfit in the plan with the names that [scenario] has for it. */
export function outfitOf(scenario, { id, outfit }) {
  const businesses = new Map(table(scenario, 'Workspaces').map((w) => [w.ID, w]));
  const nameOf = (words) => businesses.get(words)?.Business ?? words;
  const documents = table(scenario, 'Documents');
  const left = new Set(outfit.leaveOut ?? []);
  const names = (mine, other) => [...new Set(documents.filter((d) => d[mine] === id && !left.has(d[other])).map((d) => nameOf(d[other])))];
  return {
    ...outfit,
    opening: Number(businesses.get(id)['Opening EUR']),
    customers: names('Seller', 'Buyer').map((name) => ({ name })),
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
    columns: { exportColumnNameCompany: (r) => r.name },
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

/** The file of [records] of one [kind] of FILES, as a spreadsheet writes it; each has a number, which it is found by again. */
export function fileOf(kind, records, t) {
  const { columns } = FILES[kind];
  const cell = (words) => (/[",\n]/.test(words) ? '"' + words.replaceAll('"', '""') + '"' : words);
  const rows = records.map((r, i) => [kind[0].toUpperCase() + String(i + 1).padStart(3, '0'), ...Object.values(columns).map((of) => of(r, t))]);
  return [['takeOnColumnKey', ...Object.keys(columns)].map((key) => t(key)), ...rows].map((row) => row.map(cell).join(',') + '\n').join('');
}

/** Has [person] bring [records] of one [kind] from a file, once. */
async function bring({ book, t }, person, id, kind, records) {
  if (!records.length) return;
  const { menu, card } = FILES[kind];
  const many = { kind, count: records.length, shown: records.length };
  await book.once(id + '/' + kind, {
    // the server knows the numbers in a file it has read, so the same file again adds nothing
    look: async () => null,
    act: async () => {
      await person.step('brings a file with ' + records.length + ' ' + kind + ' and has it checked', async (app) => {
        await open(app, [t(menu[0])], t(menu[1]));
        await app.tap(t('featureDataTakeOnTitle')); // the empty list offers it
        await app.upload(t('takeOnChoose'), kind + '.csv', fileOf(kind, records, t), { under: t(card) });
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

/** Fits the business of [plan] out through [person], who owns it and stands in it. */
export async function fitOut(context, person, plan) {
  const { book, t } = context;
  const { identity, bank, opening, customers, suppliers, items } = plan.outfit;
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
  await bring(context, person, id, 'items', items);
}
