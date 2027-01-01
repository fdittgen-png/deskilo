// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invented French month of docs/testing/FRENCH_MONTH.md on paper: what "Atelier des Deux Rives" sells, buys and finds
// at the bank in February 2027, and what must come out. Nothing here is read from the app. Amounts are cents, a day is
// one of February, a line is [what, kind, VAT rate, amount before VAT].

const S = 'service';
const G = 'goods';

/** The invoices F1 to F10 and the credit notes A1 to A3. */
export const SALES = {
  F1: { day: 1, who: 'Ana Morel', lines: [['month, full', S, 20, 24000]] },
  F2: { day: 1, who: 'Basile Roche', lines: [['month, full', S, 20, 24000]] },
  F3: { day: 1, who: 'Chloé Vidal', lines: [['month, half', S, 20, 13000]] },
  F4: { day: 1, who: 'David Perrin', lines: [['month, full', S, 20, 24000]] },
  F5: { day: 5, who: 'Studio Halte', lines: [['room, 3 h at 25.00', S, 20, 7500]] },
  F6: { day: 9, who: 'Éditions Marge', lines: [['room, 4 h at 25.00', S, 20, 10000]] },
  F7: { day: 11, who: 'Ana Morel', lines: [['2 books at 20.00', G, 5.5, 4000], ['3 mugs at 10.00', G, 20, 3000]] },
  F8: { day: 13, who: 'Chloé Vidal', lines: [['room, 2 h at 25.00', S, 20, 5000]] },
  A1: { day: 14, who: 'Basile Roche', lines: [['half of the month back', S, 20, -12000]] },
  A2: { day: 15, who: 'Chloé Vidal', lines: [['room cancelled', S, 20, -5000]] },
  F9: { day: 16, who: 'Éditions Marge', lines: [['10 books at 20.00', G, 5.5, 20000], ['room, 1 h at 25.00', S, 20, 2500]] },
  A3: { day: 19, who: 'Éditions Marge', lines: [['4 books back', G, 5.5, -8000]] },
  F10: { day: 26, who: 'Chloé Vidal', lines: [['1 mug', G, 20, 1000]] },
};

/** What the suppliers charge; B3 is 5.00 above its order and B3c is their credit for it. */
export const BILLS = {
  B0: { day: 1, who: 'Immobilière du Pont', lines: [['rent', S, 20, 50000]] },
  B1: { day: 2, who: 'Livres du Quai', lines: [['10 books at 12.00', G, 5.5, 12000], ['10 mugs at 4.00', G, 20, 4000]] },
  B2: { day: 9, who: 'Livres du Quai', lines: [['10 books at 12.00', G, 5.5, 12000]] },
  B3: { day: 16, who: 'Livres du Quai', lines: [['5 books at 13.00, ordered at 12.00', G, 5.5, 6500]] },
  B3c: { day: 19, who: 'Livres du Quai', lines: [['credit for the price', G, 5.5, -500]] },
  B4: { day: 23, who: 'Livres du Quai', lines: [['5 mugs at 4.00', G, 20, 2000]] },
};

/** The bank account, movement by movement. [services] is what of it customers pay for services: its VAT falls due then. */
export const BANK = [
  { day: 1, text: 'own money put in', amount: 500000 },
  { day: 3, text: 'F1', amount: 28800, services: 28800 },
  { day: 4, text: 'F2', amount: 28800, services: 28800 },
  { day: 5, text: 'payout 1 of the provider: F3 less its fee', amount: 15341, services: 15600 },
  { day: 5, text: 'B0, the rent', amount: -60000 },
  { day: 9, text: 'B1', amount: -17460 },
  { day: 10, text: 'F4, a part', amount: 10000, services: 10000 },
  { day: 12, text: 'F5', amount: 9000, services: 9000 },
  { day: 16, text: 'payout 2 of the provider: F7 and F8 less the fees', amount: 13563, services: 6000 },
  { day: 16, text: 'A1 paid back', amount: -14400, services: -14400 },
  { day: 16, text: 'B2', amount: -12660 },
  { day: 18, text: 'F9', amount: 24100, services: 3000 },
  { day: 20, text: 'F4, another part; the last 5.00 are given up', amount: 18300, services: 18300 },
  { day: 20, text: 'the provider takes the refund of F8', amount: -6000, services: -6000 },
  { day: 22, text: 'A3 paid back, part 1', amount: -4000 },
  { day: 23, text: 'M. Lambert, whom nobody knows', amount: 4500 },
  { day: 23, text: 'B3 less its credit', amount: -6330 },
  { day: 24, text: 'F6, a part', amount: 4000, services: 4000 },
  { day: 25, text: 'A3 paid back, part 2', amount: -4440 },
  { day: 28, text: 'charges of the bank', amount: -1200 },
];

/** What a customer paid online, before the fee of the provider: 1.5 % and 0.25 each. */
export const ONLINE = { F3: 15600, F7: 7820, F8: 6000 };

/** What must come out, worked out by hand. workOut comes to the same figures from the lists above. */
export const RESULTS = {
  sales: { net: 113000, vat: 20280, gross: 133280 },
  bills: { net: 86000, vat: 12850, gross: 98850 },
  bank: 529914,
  fees: 516,
  vat: { services: 17184, goods: { 20: 800, 5.5: 880 }, deducted: 12850, toPay: 6014 },
};

/** What is left open, given up, in stock and unknown at the end of the month; the screens are compared with these too. */
export const LEFT = {
  customers: { F6: 8000, F10: 1200 }, givenUp: { F4: 500 }, suppliers: { B4: 2400 }, unknown: 4500,
  stock: { books: { count: 17, each: 1200 }, mugs: { count: 11, each: 400 }, value: 24800 },
};

const sum = (list) => list.reduce((all, one) => all + one, 0);

/** Rounds to a whole cent, half a cent away from zero, for a credit note as for an invoice. */
const cent = (value) => Math.sign(value) * Math.round(Math.abs(value));

/** The amounts of a document: before VAT, its VAT line by line, and both together. */
export function totalsOf({ lines }) {
  const net = sum(lines.map(([, , , amount]) => amount));
  const vat = sum(lines.map(([, , rate, amount]) => cent(amount * rate / 100)));
  return { net, vat, gross: net + vat };
}

/** The three amounts of all [documents] together. */
function totalsOfAll(documents) {
  const all = Object.values(documents).map(totalsOf);
  return Object.fromEntries(['net', 'vat', 'gross'].map((key) => [key, sum(all.map((one) => one[key]))]));
}

/** What the goods at [rate] come to before VAT, the ones that came back taken off. */
const goodsAt = (rate) => sum(Object.values(SALES).flatMap(({ lines }) => lines)
  .filter(([, kind, at]) => kind === G && at === rate).map(([, , , amount]) => amount));

/**
 * Works the results out from the lists: the VAT of services as their money comes, movement by movement, and that of
 * goods as they are delivered, which is the French rule for a business that did not choose to pay with its invoices.
 */
export function workOut() {
  const bills = totalsOfAll(BILLS);
  const services = sum(BANK.map((one) => cent((one.services ?? 0) / 6)));
  const goods = Object.fromEntries([20, 5.5].map((rate) => [rate, cent(goodsAt(rate) * rate / 100)]));
  return {
    sales: totalsOfAll(SALES), bills, bank: sum(BANK.map((one) => one.amount)),
    fees: sum(Object.values(ONLINE).map((paid) => cent(paid * 15 / 1000) + 25)),
    vat: { services, goods, deducted: bills.vat, toPay: services + sum(Object.values(goods)) - bills.vat },
  };
}
