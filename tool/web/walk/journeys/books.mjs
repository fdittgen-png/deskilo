// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The books of a French office with one site: its accounts, two invoices in the journal, their payment, the VAT return,
// and a supplier's bill typed by hand, whose VAT comes off what is due.
import {
  addBankAccount, addCustomer, clock, createBusiness, expectVatReturn, findFeature, invoiceByQuote, invoiceNumber, open,
  readStatement, reference, registerForVat, SAVE, signIn, startOver, switchOn, typeIdentity,
} from '../ways.mjs';

const BUSINESS = 'Cabinet Morel';
const CUSTOMER = 'Coworking Rivoli';
const SUPPLIER = 'Papeterie Kleber';

// Both at 20 % VAT. 6 × 74.00 = 444.00, VAT 88.80, together 532.80. 2 × 170.00 = 340.00, VAT 68.00, together 408.00.
const INVOICES = [
  { line: { text: 'Bookkeeping, one month', quantity: '6', price: '74.00' }, total: 53280, paid: '532.80' },
  { line: { text: 'Advice, half a day', quantity: '2', price: '170.00' }, total: 40800, paid: '408.00' },
];
// 444.00 + 340.00 = 784.00 and 88.80 + 68.00 = 156.80; together 940.80.
const NET = 78400;
const VAT = 15680;
// Not paid yet, the two invoices are the whole journal: the customer owes 940.80, against 784.00 of sales and 156.80 of
// VAT. Debit and credit are both 940.80.
const JOURNAL = 94080;
const OWED_BY_CUSTOMERS = '940.80';
const SALES = '784.00';
const VAT_ON_SALES = '156.80';

// The form counts in whole euros: 156.80 is 157 there.
const VAT_DUE = 15700;
// A bill of 120.00 with 20 % VAT in it: 100.00 + 20.00.
const BILL = { gross: '120.00', tax: '20.00', cents: 12000, deductible: 2000 };

// Lines 16 and 23 of the French return. The form is French in every language of the app.
const LINE_DUE = 'Total de la TVA brute due';
const LINE_DEDUCTIBLE = 'Total de la TVA déductible';

/** Takes the accounts the app suggests for France, and looks at them. */
async function keepBooks(owner, t) {
  await owner.step('says that the business keeps its own books', async (app) => {
    await open(app, [t('uxNavFinance'), t('navLevelSetup')], t('bookChartPageTitle'));
    await app.see(t('booksQuestion'));
    await app.tap(t('booksKeeperMe'));
    // the answer takes the suggested accounts over; no step is open then, and the page goes on to the last one
    await app.see(t('booksExportYear', { year: clock().year }));
  });
  await owner.step('sees that its one site issues the documents of these books', async (app) => {
    await app.tap(t('booksStepKeeper'));
    await app.see(BUSINESS + ' · EUR'); // the first site carries the name of the business
  });
  await owner.step('sees the French accounts', async (app) => {
    await app.tap(t('bookChartTabAccounts'));
    for (const code of ['401000', '411000', '445710', '512000']) await app.see(code);
  });
}

/** Reads the journal of the year in the trial balance, which needs no download. */
async function readJournal(owner, t) {
  await owner.step('opens the trial balance of the year', async (app) => {
    await app.tap(t('booksStepExport'));
    await app.tap(t('reportDocTrialBalance'));
    await app.tap(t('reportQuickView'));
    await app.see(t('bookReportGrandTotal'));
  });
  await owner.expectAmount(t('bookReportGrandTotal'), JOURNAL); // the debit, the first amount of the row
  // The balances of the three accounts say what the credit is: 784.00 + 156.80 = 940.80.
  await owner.step('sees debit equal to credit, account by account', async (app) => {
    const [debit, credit] = [t('bookReportDebitSide'), t('bookReportCreditSide')];
    await app.see(OWED_BY_CUSTOMERS + ' ' + debit);
    await app.see('706000'); // sales of services: a line typed by hand is no goods
    await app.see(SALES + ' ' + credit);
    await app.see(VAT_ON_SALES + ' ' + credit);
  });
  await owner.step('closes the trial balance', async (app) => {
    await app.tap(t('directoryClose'));
    await app.see(t('booksExportYear', { year: clock().year }));
  });
}

/** The customer pays both invoices into the bank, each with its reference. */
async function bePaid(owner, t) {
  const lines = INVOICES.map(({ paid }, i) => {
    const number = invoiceNumber(i + 1);
    return { amount: paid, text: number + ' ' + reference(number) };
  });
  await addBankAccount(owner, t);
  await startOver(owner, t);
  await readStatement(owner, t, lines);
  await owner.step('confirms that the two payments settle the two invoices', async (app) => {
    const confirm = t('bankConfirmReferences', { count: lines.length });
    await app.tap(confirm);
    await app.see(t('bankBatchTitle'));
    await app.tap(confirm); // the question's own button says the same
    await app.see(t('bankConfirmedReferences', { count: lines.length }));
  });
}

/** A supplier's bill with VAT, typed by hand and approved by the owner, who is alone and so may decide on their own. */
async function recordBill(owner, t) {
  await owner.step('adds the supplier', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('bookRoleSuppliers'));
    await app.tap(t('suppliersAdd'));
    await app.fill(t('billingCustomerCompany'), SUPPLIER); // the form of a customer asks for it by the same name
    await app.tap(SAVE);
    await app.see(t('suppliersSaved'));
  });
  await owner.step('records the supplier\'s bill', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.tap(t('purchaseEntryAdd'));
    await app.tap(t('purchaseEntryUnpaid'));
    await app.choose(t('purchaseBillOptional', { label: t('purchasesSupplier') }), SUPPLIER);
    // The day decides the period of its VAT. The calendar opens on today, and its words are Flutter's own; the first of
    // the two is the day of the bill, the second the day it is due.
    await app.tap('Select date', { nth: 0 });
    await app.tap('OK');
    await app.fill(t('purchasesGross'), BILL.gross);
    await app.fill(t('purchasesTaxField'), BILL.tax);
    await app.fill(t('purchasesDescription'), 'Paper and folders');
    await app.tap(t('purchasesSave'));
    // The list shows it with the sign of the euro, which no field of the form does: the form is closed by then.
    await app.see('€' + BILL.gross);
  });
  await owner.step('opens the bill', async (app) => {
    await app.tap(SUPPLIER);
    await app.see(t('purchasesSubmitAction'));
  });
  await owner.expectAmount(t('purchasesTotal') + ':', BILL.cents);
  await owner.step('sends the bill for approval', async (app) => {
    await app.tap(t('purchasesSubmitAction'));
    await app.see(t('purchasesStatePending'));
  });
  await owner.step('approves the bill alone', async (app) => {
    await app.tap(t('decideAloneAction', { action: t('purchasesApproveAction') }));
    await app.see(t('purchasesStateApproved')); // the notice at the foot lies under the bill, which stays open
  });
}

/** Prepares the return of the same period once more, now with the bill, and opens its form. */
async function openReturn(owner, t) {
  await owner.step('prepares the VAT return again', async (app) => {
    await open(app, [t('uxNavFinance')], t('vatDeclTitle'));
    await app.tap(t('vatDeclGenerate'));
    await app.see(t('vatReturnOpen'));
  });
  // A step of its own: the one before it ends only when the server has worked the return out.
  await owner.step('opens the form of the return', async (app) => {
    await app.tap(t('vatReturnOpen'));
    await app.see(LINE_DUE);
  });
}

export default {
  name: 'books',
  people: ['owner'],
  // The page of the second invoice, just issued, looks for it in the list read before and says that it can no longer be
  // read. Behind that waits 5440: the VAT of a supplier's bill typed by hand does not reach the return, whose line says
  // 0.00; the mark is then that number, with failsAt 'reads "' + LINE_DEDUCTIBLE + '"'.
  expectedToFail: 5432,
  failsAt: 'reads "open of"',
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, BUSINESS, { country: t('countryNameFR') });
    // each feature is switched on in the list itself, so this page has no button that ends it
    await owner.measure('Features', { fill: (app) => findFeature(app, t, t('featureInputVatTitle')) });
    // Without "Standalone invoices" an accepted quote cannot be invoiced, and only the sheet of that invoice says so.
    await switchOn(owner, t, ['featureBillingCustomersTitle', 'featureCustomerQuotesTitle',
      'featureStandaloneInvoicingTitle', 'featureInputVatTitle', 'featureAccountingBookTitle', 'featureBankImportTitle',
      'featurePurchasesTitle', 'featureSupplyExpensesTitle']);
    await owner.measure('Legal identity', { fill: (app) => typeIdentity(app, t), button: t('commonSave') });
    await registerForVat(owner, t);
    await addCustomer(owner, t, {
      name: CUSTOMER, street: '5 rue de Rivoli', postalCode: '75004', city: 'Paris', vatId: 'FR96552100554',
    });
    for (const { line, total } of INVOICES) {
      await invoiceByQuote(owner, t, { customer: CUSTOMER, lines: [line], total });
    }
    await startOver(owner, t); // the page of the books has not heard of the two invoices
    await keepBooks(owner, t);
    // Read before the payment, which adds entries of its own, and before the bill.
    await readJournal(owner, t);
    await bePaid(owner, t);
    // In France VAT on services falls due when they are paid, so the return holds both invoices only now.
    await expectVatReturn(owner, t, { net: NET, vat: VAT });
    await recordBill(owner, t);
    await startOver(owner, t); // the bill still lies open over the menu
    await openReturn(owner, t);
    await owner.expectAmount(LINE_DUE, VAT_DUE);
    await owner.expectAmount(LINE_DEDUCTIBLE, BILL.deductible);
  },
};
