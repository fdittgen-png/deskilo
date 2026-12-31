// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: what the business sells. The amounts come from french_month.mjs, never from the app.
import { SALES, totalsOf } from '../french_month.mjs';
import { addCustomer, invoiceDirectly, invoiceNumber, shownDay } from '../ways.mjs';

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

/** The line of the paper list as it is typed: the hours of the room at their price, anything else as one piece. */
export function wordsOfLine([what, , , cents]) {
  const [, hours, price] = /^room, (\d+) h at ([\d.]+)$/.exec(what) ?? [];
  if (hours) return { text: 'Salle de réunion, à l’heure', quantity: hours, price: price.replace('.', ','), unit: 'standaloneUnitHour' };
  return { text: WORDS[what], quantity: '1', price: typedAmount(cents) };
}

/** Adds the people the first invoices go to. */
export async function addCoworkers(owner, t) {
  for (const customer of Object.values(COWORKERS)) await addCustomer(owner, t, customer);
}

/**
 * Issues the invoice [key] of french_month.mjs, such as "F1", as the [nth] of the business, on the day the business is at.
 * Net, VAT, total and the amount left open are compared with the paper, and the day on the invoice with that day.
 */
export async function issueSale(owner, t, key, nth) {
  const sale = SALES[key];
  await invoiceDirectly(owner, t, {
    customer: sale.who,
    lines: sale.lines.map(wordsOfLine),
    number: invoiceNumber(nth, t), ...totalsOf(sale),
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

/** 5 and 9 February: the room is invoiced to the business of [key], F5 or F6, whose customer is new; the [nth] invoice. */
export async function sellTheRoom(owner, t, key, nth) {
  await addCustomer(owner, t, ROOM_CUSTOMERS[key]);
  await issueSale(owner, t, key, nth);
}

/** 1 February: the invoices F1 to F4 for the month. */
export async function sellTheMonth(owner, t) {
  await addCoworkers(owner, t);
  for (const [i, key] of ['F1', 'F2', 'F3', 'F4'].entries()) await issueSale(owner, t, key, i + 1);
}
