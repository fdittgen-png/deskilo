// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: its end. What is given up, the VAT return and the accounting file, each compared with the paper.
import { BANK, LEFT, ONLINE, RESULTS, SALES } from '../french_month.mjs';
import { clock, expectVatReturn, money, open, own, startOver, switchOn } from '../ways.mjs';
import { expectReceived } from './bank.mjs';
import { checkFec, readFec } from './fec.mjs';
import { numberOf } from './sales.mjs';

const sum = (list) => list.reduce((all, one) => all + one, 0);

/** What the provider kept of the payment of [key]: 1.5 % and 0.25. */
const fee = (key) => Math.round(ONLINE[key] * 15 / 1000) + 25;

/**
 * What the VAT return says of the sales: services by the money that came, goods as delivered; before VAT together, and
 * their VAT by its rate. Services carry 20 %.
 */
export function outputOf() {
  const { services, goods } = RESULTS.vat;
  const delivered = sum(Object.values(SALES).flatMap(({ lines }) => lines).filter(([, kind]) => kind === 'goods').map(([, , , net]) => net));
  return { net: sum(BANK.map((one) => one.services ?? 0)) - services + delivered, vat: { 20: services + goods[20], 5.5: goods[5.5] } };
}

/** What is lost of the 5.00 given up, before VAT. */
const lost = Math.round(LEFT.givenUp.F4 / 1.2);

/**
 * What the accounts of the file come to. The 45.00 nobody knows are set aside at the bank, which books nothing; the
 * payout of F7 and F8 is set aside too, so the bank account holds their payments whole, without the fees. Of the 5.00
 * given up 4.17 are the loss: their 0.83 of VAT was due only with the money, so it is taken back and never owed.
 */
export const BOOKS = {
  sales: RESULTS.sales.net, vatOnSales: RESULTS.sales.vat - (LEFT.givenUp.F4 - lost), purchases: RESULTS.bills.net, vatDeducted: RESULTS.bills.vat,
  givenUp: lost, fees: fee('F3') + 1200,
  bank: RESULTS.bank - LEFT.unknown + fee('F7') + fee('F8'),
};

/** 28 February: gives up the last 5.00 of F4, which the owner, being alone, then accepts. */
export async function giveUpTheRest(owner, t) {
  await expectReceived(owner, t, 28);
  await owner.step('asks to give up what is left of F4', async (app) => {
    await app.tap(SALES.F4.who);
    await app.tap(numberOf('F4'));
    await app.tap(own(t, 'more'), { beside: t('invoicePageTitle', { number: numberOf('F4') }) }); // every row of the list has one too
    await app.tap(t('invoicePageMoreWriteOff'));
    await app.see(t('invoiceWriteoffExplain'));
    await app.fill(t('reservationDeleteReasonLabel'), 'Geste commercial');
  });
  await owner.expectAmount(t('writeoffAmountDue').split('{amount}')[0].trim(), LEFT.givenUp.F4);
  await owner.step('sends it off', async (app) => {
    await app.tap(t('reservationDeleteSubmit'));
    await app.see(t('invoiceWriteoffRequested'));
  });
  await startOver(owner, t);
  await owner.step('accepts it on the page of requests', async (app) => {
    await app.tap(t('titleDashDetail', { first: t('tabEvents'), second: '' }).trim());
    await app.see(numberOf('F4'));
    await app.tap(t('eventAccept'));
    await app.see(t('eventDecidedAccepted', { what: '' }).trim());
  });
}

/** Prepares the VAT return and compares its sales, their VAT by rate and what is to pay, which is less the VAT deducted. */
export async function expectReturn(owner, t) {
  const { net, vat } = outputOf();
  await expectVatReturn(owner, t, { net, vat: vat[20] });
  await owner.step('reads the VAT of the books, at the reduced rate', (app) => app.see(t('vatDeclVatAmount', { amount: money(vat[5.5], t.language) })));
  await owner.expectAmount(t('vatDeclPayable') + ':', RESULTS.vat.toPay);
}

/** Gives the charges of the bank an account of their own; without one they stand among all other costs. */
async function nameChargesAccount(owner, t) {
  await owner.step('adds the account for the charges of the bank', async (app) => {
    await app.tap(t('bookAccountAdd'));
    await app.fill(t('bookAccountCode'), '627000');
    await app.fill(t('bookAccountName'), 'Services bancaires');
    await app.choose(t('bookAccountType'), t('bookTypeExpense'));
    await app.tap(t('commonSave'));
    await app.see(t('bookAccountSaved'));
  });
  await owner.step('books them to it from the first day', async (app) => {
    await app.tap(t('bookChartTabAccounts'));
    await app.tap(t('bookChartTabEntries'));
    await app.tap(t('expenseCategoryBankCharges'), { as: null });
    await app.tap('627000', { as: null });
    await app.tap(t('commonSave'));
    await app.see(t('bookMappingSaved').split('{kind}')[1].split('{account}')[0].trim());
    await app.tap(t('booksStepExport'));
    await app.see(t('booksExportYear', { year: clock(undefined, t.day).year }));
  });
}

/** Has the app make the accounting file of the year, hands it to [keep], and compares its accounts with the paper. */
export async function expectAccountingFile(owner, t, keep) {
  await switchOn(owner, t, ['featureAccountingBookTitle']);
  await startOver(owner, t);
  await owner.step('says that the business keeps its own books', async (app) => {
    await open(app, [t('uxNavFinance'), t('navLevelSetup')], t('bookChartPageTitle'));
    await app.see(t('booksQuestion'));
    await app.tap(t('booksKeeperMe'));
    await app.see(t('booksExportYear', { year: clock(undefined, t.day).year }));
  });
  await nameChargesAccount(owner, t);
  let sums = {};
  await owner.step('has the accounting file made, in which every entry balances', async (app) => {
    const { name, text } = await app.download(t('invoiceExportFec'));
    keep(name, text);
    const { unbalanced, ...file } = checkFec(readFec(text));
    sums = file.sums;
    if (unbalanced.length) throw new Error('entries that do not balance: ' + unbalanced.join(', '));
  });
  for (const [what, expected] of Object.entries(BOOKS)) {
    await owner.step('compares "' + what + '" in the accounting file', async () => {
      const seen = sums[what];
      if (seen !== expected) throw Object.assign(new Error('expected ' + expected + ' cents, seen ' + seen), { expected: String(expected), seen: String(seen) });
    });
  }
}
