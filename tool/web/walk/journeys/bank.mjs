// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money comes in through the bank in five ways: a payment that settles an invoice whole, one that settles part of an
// invoice, one that pays two invoices, one that nobody can place, and a refund that leaves the account again. At the
// end the app says what was received this month.
import { amountText } from '../../app_driver.mjs';
import { fixedWords } from '../guard.mjs';
import {
  addBankAccount, addCustomer, createBusiness, invoiceByQuote, invoiceNumber, MORE, nameColumns, open, readStatement,
  reference, registerForVat, SAVE, signIn, startOver, switchOn, typeBankAccount,
} from '../ways.mjs';

const RIVOLI = 'Coworking Rivoli';
const SILLAGE = 'Librairie Sillage';

// Prices are before VAT; each invoice has one line at 20 %.
const INVOICES = [
  // 2 × 615.00 = 1,230.00, VAT 246.00
  { customer: RIVOLI, line: { text: 'Sit-stand desk', quantity: '2', price: '615.00' }, total: 147600 },
  // 12 × 120.00 = 1,440.00, VAT 288.00
  { customer: RIVOLI, line: { text: 'Acoustic panel', quantity: '12', price: '120.00' }, total: 172800 },
  // 6 × 74.00 = 444.00, VAT 88.80
  { customer: SILLAGE, line: { text: 'Ergonomic chair', quantity: '6', price: '74.00' }, total: 53280 },
  // 1 × 1,119.86, VAT 223.97 (223.972 rounded)
  { customer: SILLAGE, line: { text: 'Fitting out of the shop', quantity: '1', price: '1119.86' }, total: 134383 },
];
const [WHOLE, PARTLY, FIRST_OF_TWO, SECOND_OF_TWO] = INVOICES.map((_, i) => invoiceNumber(i + 1));

const PART = 100000;
// 1,728.00 − 1,000.00 = 728.00 stays owed.
const STILL_OWED = 72800;
// 532.80 + 1,343.83 = 1,876.63 comes as one payment.
const BOTH = 187663;
const UNKNOWN = 3750;
// 1,476.00 + 1,000.00 + 1,876.63 = 4,352.63. The 37.50 that nobody can place does not count.
const RECEIVED = 435263;

// One of the two desks comes back: 615.00 + 123.00 VAT = 738.00. The app counts what came in and does not take a refund
// off it, so 4,352.63 stands after the refund too; what is left on the account is not this figure.
const REFUND = 73800;
const CREDIT_NOTE = invoiceNumber(INVOICES.length + 1); // credit notes are numbered along with the invoices

/** [cents] as the app shows them: "€1,476.00". */
const euros = (cents) => '€' + amountText(cents);

/** [cents] as a bank writes them: "1476.00". */
const plain = (cents) => amountText(cents).replaceAll(',', '');

/** The business, its two customers and their four invoices. */
async function sell(owner, t) {
  // Quotes do not bring the list of customers with them, so that is switched on by itself.
  await switchOn(owner, t, ['featureBillingCustomersTitle', 'featureCustomerQuotesTitle',
    'featureInvoiceCreditNotesTitle', 'featureVatManagementTitle', 'featureBankImportTitle']);
  await registerForVat(owner, t);
  await addCustomer(owner, t, {
    name: RIVOLI, street: '5 rue de Rivoli', postalCode: '75004', city: 'Paris', vatId: 'FR96552100554',
  });
  await addCustomer(owner, t, {
    name: SILLAGE, street: '8 quai des Bateliers', postalCode: '67000', city: 'Strasbourg', vatId: 'FR82542065479',
  });
  for (const { customer, line, total } of INVOICES) {
    await invoiceByQuote(owner, t, { customer, lines: [line], total });
  }
}

/** Opens the movement of [cents] on the page of the bank; its row starts with the amount and the day. */
const openMovement = (app, cents) => app.tap(euros(cents) + ' ·');

/** The four payments of the statement, each decided on the page of the bank. */
async function takePayments(owner, t) {
  await owner.measure('Bank account', { fill: (app) => typeBankAccount(app, t), button: SAVE });
  await addBankAccount(owner, t);
  await startOver(owner, t); // the page of the bank does not know the invoices yet
  const statement = [
    { amount: plain(INVOICES[0].total), text: WHOLE + ' ' + reference(WHOLE) },
    { amount: plain(PART), text: 'First part of ' + PARTLY },
    { amount: plain(BOTH), text: FIRST_OF_TWO + ' and ' + SECOND_OF_TWO },
    { amount: plain(UNKNOWN), text: 'Thank you' },
  ];
  await owner.measure('Columns of a statement', {
    fill: (app) => nameColumns(app, t, statement), button: t('bankFormatRead'),
  });
  await readStatement(owner, t, statement);
  await owner.step('confirms the payment that names its invoice and has its amount', async (app) => {
    const confirm = t('bankConfirmReferences', { count: 1 }); // the other three wait for a decision of their own
    await app.tap(confirm);
    await app.see(t('bankBatchTitle'));
    await app.tap(confirm); // the question's own button says the same
    await app.see(t('bankLineMatched', { number: WHOLE }));
  });
  // the second window has not read the statement in itself, so it picks it from the list, with [left] movements to do
  const openStatement = async (app, left) => {
    await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
    await app.tap(t('bankStatementCounts', { count: 4, open: left }));
  };
  const takePart = async (app) => {
    await openMovement(app, PART);
    await app.tap(PARTLY + ' · ' + euros(INVOICES[1].total));
    await app.see(t('invoiceMatchUnder', { missing: euros(STILL_OWED) }));
    await app.fill(t('invoiceMatchNoteLabel'), 'The rest comes next month');
  };
  await owner.measure('Payment of part of an invoice', {
    fill: async (app) => { await openStatement(app, 3); await takePart(app); }, button: t('bankMatchConfirm'),
  });
  await owner.step('accepts a payment of part of an invoice', async (app) => {
    await takePart(app);
    await app.tap(t('bankMatchConfirm'));
    await app.see(t('bankLineMatched', { number: PARTLY }));
  });
  // The page of the bank gives a payment to one invoice only; what is more than that stays as credit of the customer.
  await owner.step('settles the first of two invoices with the payment for both', async (app) => {
    await openMovement(app, BOTH);
    await app.tap(FIRST_OF_TWO + ' · ' + euros(INVOICES[2].total));
    await app.see(t('invoiceMatchOver', { excess: euros(INVOICES[3].total) }));
    await app.tap(t('bankMatchConfirm'));
    await app.see(t('bankLineAllocated', {
      count: 1, allocated: euros(INVOICES[2].total), credit: euros(INVOICES[3].total),
    }));
  });
  const sayWhyAside = async (app) => {
    await openMovement(app, UNKNOWN);
    await app.tap(t('bankSetAsideAction'));
    await app.see(t('bankSetAsideTitle'));
    await app.choose(t('bankSetAsideKindLabel'), t('bankSetAsideKindOther'));
    await app.fill(t('bankSetAsideNoteLabel'), 'Sender unknown and the bank is asked');
  };
  await owner.measure('Payment set aside', {
    fill: async (app) => { await openStatement(app, 1); await sayWhyAside(app); }, button: t('bankSetAsideAction'),
  });
  await owner.step('sets the payment aside that nobody can place', async (app) => {
    await sayWhyAside(app);
    await app.tap(t('bankSetAsideAction'));
    await app.see(t('bankLineSetAside', { kind: t('bankSetAsideKindOther') }));
  });
}

/** The credit left from the payment for both settles the second invoice, and the bank's page says that one paid two. */
async function settleSecond(owner, t) {
  await startOver(owner, t);
  await owner.step('settles the second invoice with the rest of that payment', async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.tap(t('invoicingActionMatch'), { beside: SILLAGE });
    await app.see(t('paymentMatchTitle'));
    await app.tap(t('paymentMatchCandidate', { number: SECOND_OF_TWO, amount: euros(INVOICES[3].total) }));
    await app.see(t('paymentMatchEmpty'));
  });
  await startOver(owner, t); // that list lies over the whole page, the menu too
  await owner.step('sees that one payment paid two invoices and nothing is left to do', async (app) => {
    await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
    await app.tap(t('bankStatementCounts', { count: 4, open: 0 }));
    await app.see(t('bankLineAllocated', { count: 2, allocated: euros(BOTH), credit: euros(0) }));
  });
}

/**
 * Reads on the page of the invoices what came in this month and what is still owed, [when]. The label and the figure of
 * the month are not joined, and the invoiced figure stands beside them: each is looked for by itself. No other figure
 * of that page is 4,352.63.
 */
async function expectReceived(owner, t, when) {
  await startOver(owner, t);
  await owner.step('reads what was received this month, ' + when, async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.see(fixedWords(t('invoicingReceivedIn')));
    await app.see(euros(RECEIVED));
    await app.see(euros(STILL_OWED));
  });
}

/** One desk comes back: the credit note, the refund, and the movement on the bank account that paid it. */
async function refund(owner, t) {
  const { text } = INVOICES[0].line;
  await owner.step('opens the invoice that was paid whole', async (app) => {
    await app.tap(MORE);
    await app.tap(t('invoicingMorePaid'));
    await app.tap(WHOLE);
    await app.see(t('invoicePagePaidInFull'));
  });
  await owner.step('credits one "' + text + '"', async (app) => {
    await app.tap(MORE, { nth: -1 }); // the list of invoices beside it has one of its own, further up
    await app.tap(t('invoiceCreditNoteAction'));
    await app.fill(text + ':', '1'); // "Sit-stand desk: up to 2"
    await app.tap(t('invoiceCreditNoteSubmit'));
    await app.see(t('invoiceCreditNoteIssued', { number: CREDIT_NOTE }));
  });
  await owner.step('records that the customer got the money back', async (app) => {
    await app.tap(CREDIT_NOTE);
    await app.see(t('invoicePageNowRefund'));
    await app.tap(t('invoicePageRefund'));
    await app.see(t('invoiceRefundExplain').split('{amount}')[0] + euros(REFUND));
    await app.tap(t('invoiceRefundButton')); // the question's own button says the same
    await app.see(t('invoiceRefunded'));
  });
  await readStatement(owner, t, [{ amount: plain(-REFUND), text: 'Refund ' + CREDIT_NOTE }]);
  await owner.step('finds the refund on the bank account', async (app) => {
    await openMovement(app, REFUND);
    await app.see(t('bankOutTitle'));
    await app.tap(RIVOLI + ' · ' + euros(REFUND));
    await app.tap(t('bankMatchConfirm'));
    await app.see(t('bankLineRefund', { number: CREDIT_NOTE }));
  });
}

export default {
  name: 'bank',
  people: ['owner'],
  // From the second invoice on, the page of an invoice just issued looks for it in the list read before and says "This
  // invoice can no longer be read." Without live updates it stays so until the page is loaded again.
  expectedToFail: 5432,
  failsAt: 'reads "open of"',
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, 'Atelier du Quai', { country: t('countryNameFR') });
    await sell(owner, t);
    await takePayments(owner, t);
    await settleSecond(owner, t);
    await expectReceived(owner, t, 'before the refund');
    await refund(owner, t);
    await expectReceived(owner, t, 'after the refund');
  },
};
