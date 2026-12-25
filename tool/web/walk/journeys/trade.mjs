// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A shop for tableware buys three goods a second time and sells them. Six things its owner does every day are counted on
// the way (Person.task): what each asks them to type, to choose and to press, and which pages and sheets it opens. What
// comes before a task is set-up and counts for nothing: the business, the goods, two of which come from a file of the old
// system, and a first order at the supplier, on which the prices are typed once.
import { fixedWords } from '../guard.mjs';
import { addCustomer, addItem, addSupplier, createBusiness, open, registerForVat, signIn } from '../ways.mjs';

const SUPPLIER = 'Verrerie Bellevue';
const CUSTOMER = 'Table Saint-Paul';

// The list price has 20 % VAT in it: 8.00, 19.20 and 25.00 before VAT. The cost is before VAT. The goods with a number of
// the old system are brought from a file.
const GOODS = [
  { old: '2101', name: 'Tea cup', list: '9.60', cost: '4.00', first: '10', again: '6', sold: '3' },
  { old: '2102', name: 'Glass carafe', list: '23.04', cost: '9.00', first: '10', again: '4', sold: '2' },
  { name: 'Serving tray', list: '30.00', cost: '12.00', first: '10', again: '2', sold: '1' },
];
// The second order: 6 × 4.00 = 24.00, 4 × 9.00 = 36.00, 2 × 12.00 = 24.00. 84.00 before VAT, VAT 16.80, together 100.80.
const BILL = 10080;
// Sold: 3 × 8.00 = 24.00, 2 × 19.20 = 38.40, 1 × 25.00 = 25.00. 87.40 before VAT, VAT 17.48, together 104.88.
const NET = 8740;
const INVOICE = 10488;

/** Opens the form of a new purchase order and picks the supplier. */
async function startOrder(app, t) {
  await app.tap(t('purchaseOrderNew'));
  await app.choose(t('purchaseOrderSupplier'), SUPPLIER);
}

/** Adds [quantity] of the item [name] as the line at place [nth] of the open purchase order. */
async function orderItem(app, t, nth, { name }, quantity) {
  if (nth > 0) await app.tap(t('purchaseOrderAddLine'));
  await app.choose(t('purchaseOrderItem'), name, { nth: -1 });
  await app.fill(t('purchasesQuantity'), quantity, { nth: -1 });
}

/**
 * Brings [items] from a file: from the empty list of the items to the same list with them in it. An item is {old, name,
 * list}: its number in the old system, its name and its price with 20 % VAT in it. The columns are named and the unit is
 * written as the app names them, which is how the template has them.
 */
export async function bringItems(owner, t, items) {
  const columns = ['takeOnColumnKey', 'exportColumnNameName', 'standaloneInvoiceLineUnit', 'servicesPrice', 'standaloneInvoiceLineRate'];
  const rows = items.map(({ old, name, list }) => [old, name, t('standaloneUnitPiece'), list, '20']);
  const text = [columns.map((key) => t(key)), ...rows].map((row) => row.join(',') + '\n').join('');
  const many = { kind: 'items', count: items.length, shown: items.length };
  await owner.step('brings a file with ' + items.length + ' items and has it checked', async (app) => {
    await open(app, [t('permModuleStock')], t('stockItemsTitle'));
    await app.tap(t('featureDataTakeOnTitle')); // the empty list offers it
    // every card has the button
    await app.upload(t('takeOnChoose'), 'items.csv', text, { under: t('takeOnKindItems') });
    await app.tap(t('takeOnCheckLines', many));
    await app.see(t('takeOnCanAdd', many));
    await app.see(t('takeOnNotYet'));
  });
  await owner.step('adds the items of the file', async (app) => {
    await app.tap(t('takeOnAdd', many));
    await app.see(t('takeOnAdded', many));
    await app.tap(t('takeOnShow', { kind: 'items' }));
    await app.see(t('stockItemAddButton')); // only the list has it: the page of the file names the items as well
    for (const { name } of items) await app.see(name);
  });
}

/** The goods, whom they are bought from and sold to, and the first order: its goods are in the shop already. */
async function openShop(owner, t) {
  // With the shop came its stock, purchase orders, goods received and VAT on both sides; with two answers quotes, orders and
  // delivery.
  await registerForVat(owner, t);
  await addCustomer(owner, t, { name: CUSTOMER, street: '3 place Saint-Paul', postalCode: '69005', city: 'Lyon' });
  await addSupplier(owner, t, SUPPLIER);
  await bringItems(owner, t, GOODS.filter((item) => item.old));
  for (const item of GOODS.filter((item) => !item.old)) await addItem(owner, t, item);
  await owner.step('starts the first order', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle'));
    await startOrder(app, t);
  });
  for (const [i, item] of GOODS.entries()) {
    await owner.step('orders "' + item.name + '" at ' + item.cost, async (app) => {
      await orderItem(app, t, i, item, item.first);
      await app.fill(t('purchaseOrderColumnPrice'), item.cost, { nth: -1 });
    });
  }
  await owner.step('records that these goods are here already', async (app) => {
    await app.tap(t('purchaseOrderAlreadyHere'));
    await app.tap(t('purchaseOrderReceiveSubmit'));
    await app.see(t('purchaseOrderStateReceived'));
  });
}

/** Buys the same goods again: the order, the delivery, and the supplier's bill until it is paid. */
async function buy(owner, t) {
  await owner.step('goes back to the orders', (app) => open(app, [t('navPurchasesGroup')], t('purchaseOrdersTitle')));
  await owner.task('I bought these three items from them.', async () => {
    await owner.step('starts an order', (app) => startOrder(app, t));
    for (const [i, item] of GOODS.entries()) {
      await owner.step('orders "' + item.name + '"', (app) => orderItem(app, t, i, item, item.again));
    }
    await owner.step('saves the order and marks it as sent', async (app) => {
      await app.tap(t('purchaseOrderSaveSent'));
      await app.see(t('purchaseOrderReceive'));
      await app.see('€100.80'); // the prices and the VAT rate came by themselves
    });
  });
  await owner.task('The goods arrived.', () => owner.step('records the delivery', async (app) => {
    await app.tap(t('purchaseOrderReceive'));
    await app.tap(t('purchaseOrderReceiveSubmit'));
    await app.see(t('bankOutRecordBill'));
  }));
  await owner.task('This bill is right, and it is paid.', async () => {
    await owner.step('records the supplier\'s bill', async (app) => {
      await app.tap(t('bankOutRecordBill'));
      await app.fill(t('purchasesReference'), 'VB-2026-118');
      await app.tap(t('purchasesSave'));
      await app.see(t('purchaseOrderStateReceived')); // the open form hides the order under it
    });
    await owner.step('opens the bill from the order', async (app) => {
      await app.tap('VB-2026-118');
      await app.see(t('purchasesSubmitAction'));
    });
    await owner.expectAmount(t('purchasesTotal') + ':', BILL);
    await owner.step('sends the bill for approval', async (app) => {
      await app.tap(t('purchasesSubmitAction'));
      await app.see(t('purchasesStatePending'));
    });
    // Nobody else can decide here, so the person who typed the bill may, and the button says so.
    await owner.step('approves the bill alone', async (app) => {
      await app.tap(t('decideAloneAction', { action: t('purchasesApproveAction') }));
      await app.see(t('purchasesStateApproved'));
    });
    await owner.step('records that it is paid', async (app) => {
      await app.tap(t('purchasesPayAction'));
      await app.see(t('purchasesPayTitle'));
      await app.tap(t('purchasesPayAction'), { nth: -1 }); // the sheet's own button says the same
      await app.see(t('purchasesPaySaved'));
    });
  });
}

/** Sells some of them: a quote that is left and taken up again, its answer, and the delivery with its invoice. */
async function sell(owner, t) {
  await owner.step('starts a quote', async (app) => {
    await open(app, [t('uxNavSales')], t('quotesTitle'));
    await app.tap(t('quotesNew'));
    await app.choose(t('invoicingColCustomer'), CUSTOMER);
  });
  await owner.task('I\'ll finish this quote later.', () => owner.step('keeps the quote as a draft', async (app) => {
    await app.tap(t('quoteSaveDraft'));
    await app.see(t('quoteDraftSaved'));
  }));
  await owner.step('comes back to the draft', async (app) => {
    await app.tap(t('directoryClose'));
    await app.tap(t('quoteEditDraft'));
    await app.see(t('standaloneInvoiceAddLine'));
  });
  await owner.task('Three stock items for this customer.', async () => {
    for (const [i, item] of GOODS.entries()) {
      await owner.step('offers "' + item.name + '"', async (app) => {
        if (i > 0) await app.tap(t('standaloneInvoiceAddLine'));
        await app.choose(t('standaloneInvoiceLineGoods'), item.name, { nth: -1 });
        await app.fill(t('standaloneInvoiceLineQuantity'), item.sold, { nth: -1 });
      });
    }
    await owner.step('sends the quote', async (app) => {
      await app.tap(t('quoteSend'));
      await app.see(t('quoteRecordAnswer'));
    });
  });
  await owner.expectAmount(fixedWords(t('quoteNetSoFar')), NET);
  await owner.task('The customer said yes. Deliver and invoice it.', async () => {
    await owner.step('records that the customer accepted', async (app) => {
      await app.tap(t('quoteRecordAnswer'));
      await app.see(t('quoteAnswerAccepted'));
      await app.tap(t('quoteRecordAnswer')); // the sheet's own button says the same
      await app.see(t('quoteStatusAccepted'));
    });
    await owner.step('delivers everything and invoices it', async (app) => {
      await app.tap(t('salesAtOnce'));
      await app.sleep(1500); // the sheet that opens has a button of the same name
      await app.tap(t('salesAtOnce'), { nth: -1 });
      await app.see(t('salesAtOnceDone'));
    });
  });
  // the order is the page one comes back to, and it says what its invoice still asks for
  await owner.expectAmount(fixedWords(t('orderPaymentUnpaid')), INVOICE);
}

export default {
  name: 'trade',
  people: ['owner'],
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, 'Maison Lorentz', {
      country: 'countryNameFR', kind: 'businessKindDescShop',
      answers: { 'setupQuestionMakesQuotes': true, 'setupQuestionTakesOrders': true },
    });
    await openShop(owner, t);
    await buy(owner, t);
    await sell(owner, t);
  },
};
