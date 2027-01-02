// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: what the business sells. The amounts come from french_month.mjs, never from the app.
import { SALES, totalsOf } from '../french_month.mjs';
import { addCustomer, creditInvoice, invoiceDirectly, invoiceNumber, open, own, payBack, shownDay } from '../ways.mjs';
import { february } from './setup.mjs';

/**
 * What is bought and sold: the price with its VAT in it, the VAT rate, the cost in cents. The rate is always named: the
 * form of a new item begins with the rate of the item made last.
 */
export const GOODS = {
  book: { name: 'Livre Les quais de Lyon', list: '21,10', rate: 'Réduit 5,5 %', cost: 1200 },
  mug: { name: 'Tasse des Deux Rives', list: '12,00', rate: 'Standard 20 %', cost: 400 },
};

/** What is credited: the first line of the invoice [of], how much of it, and why, in the words the customer reads. */
export const CREDITS = {
  A1: { of: 'F2', quantity: '0,5', why: 'Départ le 14 février : la moitié du mois est rendue' },
  A2: { of: 'F8', quantity: '2', why: 'Réservation de la salle annulée' },
  A3: { of: 'F9', quantity: '4', why: 'Quatre livres rendus' },
};

/** The number of the paper [key], such as "A1". The app numbers credit notes along with the invoices, in the order of issue. */
export const numberOf = (key) => invoiceNumber(Object.keys(SALES).indexOf(key) + 1, { day: february(1) });

/** The amounts of the credit note [key] as its form says them, without a sign. */
export const creditOf = (key) => Object.fromEntries(Object.entries(totalsOf(SALES[key])).map(([what, cents]) => [what, -cents]));

/** The people who rent a place by the month, by the name french_month.mjs gives them. The addresses are made up. */
const COWORKERS = {
  'Ana Morel': { firstName: 'Ana', lastName: 'Morel', street: '8 rue des Canuts', postalCode: '69004', city: 'Lyon' },
  'Basile Roche': { firstName: 'Basile', lastName: 'Roche', street: '21 montée du Gourguillon', postalCode: '69005', city: 'Lyon' },
  'David Perrin': { firstName: 'David', lastName: 'Perrin', street: '15 rue Sainte-Catherine', postalCode: '69001', city: 'Lyon' },
  'Chloé Vidal': { firstName: 'Chloé', lastName: 'Vidal', street: '4 place des Tapis', postalCode: '69004', city: 'Lyon' },
};

/** The two businesses that rent the room. Their VAT numbers are made up; their check digits are right, so the app takes them. */
const ROOM_CUSTOMERS = {
  F5: { name: 'Studio Halte', street: '30 cours Gambetta', postalCode: '69007', city: 'Lyon', vatId: 'FR77999999923' },
  F6: { name: 'Éditions Marge', street: '2 rue Mercière', postalCode: '69002', city: 'Lyon', vatId: 'FR04999999931' },
};

/** What the invoice says for the line of the paper list. */
const WORDS = {
  'month, full': 'Place de travail, février 2027, temps plein',
  'month, half': 'Place de travail, février 2027, mi-temps',
};

/** [cents] as a person in France types them: 24000 is "240,00". */
export const typedAmount = (cents) => (cents / 100).toFixed(2).replace('.', ',');

/** The line of the paper list as it is typed: the hours of the room at their price, goods by the piece, anything else as one. */
export function wordsOfLine([what, , , cents]) {
  const [, hours, price] = /^room, (\d+) h at ([\d.]+)$/.exec(what) ?? [];
  if (hours) return { text: 'Salle de réunion, à l’heure', quantity: hours, price: price.replace('.', ','), unit: 'standaloneUnitHour' };
  const [, pieces, kind] = /^(\d+) (book|mug)s?\b/.exec(what) ?? [];
  if (kind) return { text: GOODS[kind].name, goods: GOODS[kind].name, quantity: pieces, price: typedAmount(cents / pieces) };
  return { text: WORDS[what], quantity: '1', price: typedAmount(cents) };
}

/** Adds the people the first invoices go to. */
export async function addCoworkers(owner, t) {
  for (const customer of Object.values(COWORKERS)) await addCustomer(owner, t, customer);
}

/**
 * Issues the invoice [key] of french_month.mjs, such as "F1", on the day the business is at, and expects the number it is to have.
 * Net, VAT, total and the amount left open are compared with the paper, and the day on the invoice with that day.
 */
export async function issueSale(owner, t, key) {
  const sale = SALES[key];
  await invoiceDirectly(owner, t, {
    customer: sale.who,
    lines: sale.lines.map(wordsOfLine),
    number: numberOf(key), ...totalsOf(sale),
  });
  await owner.step('sees on ' + key + ' the day the business is at', async (app) => {
    const day = shownDay(t.day, t.language).replace(/ \d{4}$/, ''); // the page says a day of this year without its year
    const banner = t('systemDateBanner').split('{moment}')[0]; // it names the day on every page, so it proves nothing here
    const words = (await app.words()).filter((line) => !line.includes(banner));
    if (words.some((line) => line.split(day).slice(0, -1).some((before) => !/\d$/.test(before)))) return; // 1 February is not the 11th
    const dates = words.join(' ').match(/\d{1,2} \p{L}+\./gu) ?? [];
    throw Object.assign(new Error('expected ' + day + ', seen ' + (dates.join(', ') || 'no date')), { expected: day, seen: dates.join(', ') });
  });
}

/** 5 and 9 February: the room is invoiced to the business of [key], F5 or F6, whose customer is new. */
export async function sellTheRoom(owner, t, key) {
  await addCustomer(owner, t, ROOM_CUSTOMERS[key]);
  await issueSale(owner, t, key);
}

/** 1 February: the invoices F1 to F4 for the month. */
export async function sellTheMonth(owner, t) {
  await addCoworkers(owner, t);
  for (const key of ['F1', 'F2', 'F3', 'F4']) await issueSale(owner, t, key);
}

/**
 * Records that the invoice [key], which is open, was paid online today. No provider is connected, so a person types it, as a
 * payment by card of the whole amount.
 */
export async function takeCard(owner, t, key) {
  await owner.step('records that ' + key + ' was paid by card', async (app) => {
    await app.tap(t('invoicePaymentReceived'));
    await app.see(t('invoicePaymentTitle', { number: numberOf(key) }));
    await app.tap(t('paymentMethodCard'), { exact: true });
    await app.see(t('invoicePaymentWillPayAll')); // it is called paid once it is saved
    await app.tap(t('commonSave'), { exact: true });
    await app.see(t('invoicePagePaidInFull'));
  });
}

/** Opens the invoice [key], which is paid, and waits until its page says [says]: paid ones are under "More" on the page of the invoices. */
async function openPaid(owner, t, key, says) {
  await owner.step('opens ' + key + ', which is paid', async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.tap(own(t, 'more'), { exact: true });
    await app.tap(t('invoicingMorePaid'));
    await app.tap(numberOf(key));
    await app.see(says);
  });
}

/** Issues the credit note [key] on its paid invoice and compares it with the paper: all of it is to be paid back. */
export async function creditSale(owner, t, key) {
  const { of, quantity, why } = CREDITS[key];
  const { net, vat, gross } = creditOf(key);
  await openPaid(owner, t, of, t('invoicePagePaidInFull'));
  await creditInvoice(owner, t, {
    text: wordsOfLine(SALES[of].lines[0]).text, quantity, why, net, vat, label: t('creditCheckPayBack'), cents: gross,
    issued: t('invoiceCreditNoteIssued', { number: numberOf(key) }),
  });
}

/**
 * Records that the customer got back what the credit note [key] owes: all of it today, or [cents] of what is still [owed] on
 * the earlier [day] of February.
 */
export async function payCreditBack(owner, t, key, { cents = creditOf(key).gross, owed = creditOf(key).gross, day } = {}) {
  await openPaid(owner, t, CREDITS[key].of, numberOf(key));
  await payBack(owner, t, { number: numberOf(key), cents, owed, day: day && february(day) });
}
