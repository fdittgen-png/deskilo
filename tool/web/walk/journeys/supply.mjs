// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A furniture maker sells from stock: a quote with a negotiated price, the order, the delivery, the invoice, two pieces
// back and the credit note. The customer, a business of its own, records that invoice as its supplier's bill. A second
// invoice, typed by hand, has two VAT rates and is corrected too.
import { fixedWords } from '../guard.mjs';
import {
  addCustomer, createBusiness, invoiceNumber, MORE, open, registerForVat, SAVE, signIn, switchOn,
} from '../ways.mjs';

const CUSTOMER = 'Coworking Rivoli';

// What is sold from stock. The list price has 20 % VAT in it: 79.00, 615.00 and 120.00 before VAT. The chairs go for
// 74.00 before VAT, the negotiated price.
const GOODS = [
  { name: 'Ergonomic chair', list: '94.80', onHand: '10', sold: '6', price: '74.00' },
  { name: 'Sit-stand desk', list: '738.00', onHand: '5', sold: '2', price: '615.00' },
  { name: 'Acoustic panel', list: '144.00', onHand: '20', sold: '12', price: '120.00' },
];

// 6 × 74.00 = 444.00, 2 × 615.00 = 1,230.00, 12 × 120.00 = 1,440.00: 3,114.00 before VAT.
// 20 % of it is 622.80, so the invoice is 3,736.80.
const NET = 311400;
const INVOICE = 373680;
// Two chairs back: 2 × 74.00 = 148.00, VAT 29.60, credit note 177.60. 3,736.80 − 177.60 = 3,559.20 stays owed.
const CREDIT = 17760;
const OWED = 355920;

const REDUCED = 'Réduit 5,5 %';
// The second invoice: 20 × 18.50 = 370.00 with 5.5 % = 20.35; 12 × 19.20 = 230.40 with 20 % = 46.08;
// 10 × 12.00 = 120.00 with 5.5 % = 6.60. Before VAT 720.40, VAT 73.03, together 793.43.
const PANTRY = [
  { text: 'Coffee beans 1 kg', quantity: '20', price: '18.50', rate: REDUCED },
  { text: 'Glass carafe', quantity: '12', price: '19.20' },
  { text: 'Herbal tea', quantity: '10', price: '12.00', rate: REDUCED },
];
const PANTRY_INVOICE = 79343;
// Five bags of coffee back: 5 × 18.50 = 92.50, VAT 5.09 (5.0875 rounded), credit note 97.59. 793.43 − 97.59 = 695.84.
const PANTRY_CREDIT = 9759;
const PANTRY_OWED = 69584;
const FINDS_PANTRY = 'finds the invoice it has just issued';

/** Opens the form for a credit note on the invoice that is open, and types [quantity] at the line [text]. */
async function typeCredit(app, t, { text, quantity }) {
  await app.tap(MORE, { nth: -1 }); // the list of invoices beside it has one of its own, further up
  await app.tap(t('invoiceCreditNoteAction'));
  await app.fill(text + ':', quantity); // "Ergonomic chair: up to 6 piece"
}

/** Credits [quantity] of the line [text] on the invoice that is open, and reads what that leaves. */
async function credit(seller, t, { text, quantity, credited, owed }) {
  await seller.step('credits ' + quantity + ' of "' + text + '"', async (app) => {
    await typeCredit(app, t, { text, quantity });
    await app.tap(t('invoiceCreditNoteSubmit'));
    await app.see(t('invoiceCreditNoteIssued').split('{number}')[1].trim()); // "Credit note INV-… issued."
  });
  // "€177.60 already settled, €3,559.20 still owed"
  const settled = fixedWords(t('invoicePagePartSettled'));
  await seller.expectAmount(settled, credited, { before: true });
  await seller.expectAmount(settled, owed);
}

/** The goods, their customer and what lies on the shelves before the first sale. */
async function openShop(seller, t) {
  await switchOn(seller, t, ['featureCustomerQuotesTitle', 'featureSalesOrdersTitle', 'featureGoodsDeliveryTitle',
    'featureStockCountsTitle', 'featureInvoiceCreditNotesTitle', 'featureVatManagementTitle']);
  await registerForVat(seller, t);
  await addCustomer(seller, t, {
    name: CUSTOMER, street: '5 rue de Rivoli', postalCode: '75004', city: 'Paris', vatId: 'FR96552100554',
  });
  const typeItem = async (app, item) => {
    await open(app, [t('permModuleStock')], t('stockItemsTitle'));
    await app.tap(t('stockItemAddButton'));
    await app.tap(t('stockItemNewOption'));
    await app.fill(t('stockItemNewName'), item.name);
    await app.fill(t('stockItemNewPrice', { currency: 'EUR' }), item.list);
  };
  await seller.measure('Stock item', { fill: (app) => typeItem(app, GOODS[0]), button: t('stockEditSave') });
  for (const item of GOODS) {
    await seller.step('adds the item "' + item.name + '"', async (app) => {
      await typeItem(app, item);
      await app.tap(t('stockEditSave'));
      await app.see(item.name);
    });
  }
  // There is no form for an opening stock: a count of what lies there is the way to it.
  const typeCount = async (app, item) => {
    await open(app, [t('permModuleStock')], t('stockCountsTitle'));
    await app.tap(t('stockCountsOpen'));
    await app.choose(t('stockCountsItem'), item.name);
    await app.choose(t('stockCountsPlace'), 'MAIN');
    await app.fill(fixedWords(t('stockCountsObserved')), item.onHand);
  };
  await seller.measure('Stock count', { fill: (app) => typeCount(app, GOODS[0]), button: t('stockCountsSubmit') });
  for (const item of GOODS) {
    await seller.step('counts "' + item.name + '" on the shelf', async (app) => {
      await typeCount(app, item);
      await app.tap(t('stockCountsSubmit'));
    });
    await seller.step('applies the count of "' + item.name + '"', (app) =>
      app.tap(t('stockCountsApply'), { beside: item.name }));
  }
}

/** Quote, answer, order, delivery and invoice, each made from the one before. */
async function sell(seller, t) {
  const start = async (app) => {
    await open(app, [t('uxNavSales')], t('quotesTitle'));
    await app.tap(t('quotesNew'));
    await app.choose(t('invoicingColCustomer'), CUSTOMER);
  };
  const pick = (app, item) => app.choose(t('standaloneInvoiceLineGoods'), item.name, { nth: -1 });
  const agree = async (app, item) => {
    await app.fill(t('standaloneInvoiceLineQuantity'), item.sold, { nth: -1 });
    await app.fill(t('standaloneInvoiceLinePrice'), item.price, { nth: -1 });
    await app.set(t('standaloneInvoiceLineGross'), false, { nth: -1 });
  };
  await seller.measure('Quote', {
    fill: async (app) => { await start(app); await pick(app, GOODS[0]); await app.idle(); await agree(app, GOODS[0]); },
    button: t('quoteSend'),
  });
  await seller.step('starts a quote', start);
  for (const [i, item] of GOODS.entries()) {
    // The item brings its list price, with VAT in it, a moment after it is picked: what is agreed is typed over it.
    await seller.step('picks "' + item.name + '" for the quote', async (app) => {
      if (i > 0) await app.tap(t('standaloneInvoiceAddLine'));
      await pick(app, item);
    });
    await seller.step('offers ' + item.sold + ' at ' + item.price + ' before VAT', (app) => agree(app, item));
  }
  await seller.step('sends the quote', async (app) => {
    await app.tap(t('quoteSend'));
    await app.see(t('quoteRecordAnswer'));
  });
  await seller.expectAmount(fixedWords(t('quoteNetSoFar')), NET);
  await seller.step('records that the customer accepted', async (app) => {
    await app.tap(t('quoteRecordAnswer'));
    await app.see(t('quoteAnswerAccepted'));
    await app.tap(t('quoteRecordAnswer')); // the sheet's own button says the same
    await app.see(t('quoteStatusAccepted'));
  });
  await seller.step('makes an order of the quote and confirms it', async (app) => {
    await app.tap(MORE);
    await app.tap(t('quoteMakeOrder'));
    await app.tap(t('orderConfirm'));
    await app.see(t('orderStatusConfirmed'));
  });
  await seller.step('delivers everything', async (app) => {
    await app.tap(t('goodsDeliverAction'), { exact: true }); // below the lines; the list has a filter "To deliver"
    await app.see(t('goodsDeliverSheetTitle')); // every line stands at what is left to deliver
    await app.tap(t('goodsDeliverAction'), { exact: true });
    await app.see(t('goodsLineDone'));
  });
  await seller.step('checks the invoice of the order', async (app) => {
    await app.tap(t('orderInvoice'));
    await app.tap(t('quoteConvertCheck'));
  });
  await seller.expectAmount(fixedWords(t('quoteConvertWouldBe')), INVOICE);
  await seller.step('issues the invoice', async (app) => {
    await app.tap(t('quoteConvertIssue'));
    await app.tap(t('quoteConvertOpenInvoice'));
  });
  await seller.expectAmount(fixedWords(t('invoicePageOpenOf')), INVOICE);
}

/** An invoice typed line by line, with two VAT rates and no goods of the stock. */
async function invoicePantry(seller, t) {
  const start = async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.tap(MORE);
    await app.tap(t('standaloneInvoiceMore'));
  };
  const typeLine = async (app, line) => {
    await app.fill(t('standaloneInvoiceLineDescription'), line.text, { nth: -1 });
    await app.fill(t('standaloneInvoiceLineQuantity'), line.quantity, { nth: -1 });
    await app.choose(t('standaloneInvoiceLineUnit'), t('standaloneUnitPiece'), { nth: -1 });
    await app.fill(t('standaloneInvoiceLinePrice'), line.price, { nth: -1 });
    if (line.rate) await app.choose(t('standaloneInvoiceLineRate'), line.rate, { nth: -1 });
  };
  const pickCustomer = (app) => app.choose(t('invoicingColCustomer'), CUSTOMER);
  await seller.measure('Invoice typed by hand', {
    fill: async (app) => { await start(app); await pickCustomer(app); await typeLine(app, PANTRY[0]); },
    button: t('standaloneInvoicePreview'),
  });
  await seller.step('starts an invoice by hand', start);
  await seller.step('picks the customer of the second invoice', pickCustomer);
  for (const [i, line] of PANTRY.entries()) {
    await seller.step('types the line "' + line.text + '"', async (app) => {
      if (i > 0) await app.tap(t('standaloneInvoiceAddLine'));
      await typeLine(app, line);
    });
  }
  await seller.step('checks and issues it', async (app) => {
    await app.tap(t('standaloneInvoicePreview'));
    await app.tap(t('standaloneInvoiceIssue'));
  });
  const openOf = fixedWords(t('invoicePageOpenOf'));
  await seller.step(FINDS_PANTRY, (app) => app.see(openOf)); // of its own: the amount of the first invoice is read alike
  await seller.expectAmount(openOf, PANTRY_INVOICE);
}

/** The customer types the invoice as a supplier's bill, sends it for approval and, being alone, approves it. */
async function recordBill(buyer, t) {
  await switchOn(buyer, t, ['featurePurchasesTitle', 'featureSupplyExpensesTitle']);
  await buyer.step('adds the supplier', async (app) => {
    await open(app, [t('navPurchasesGroup')], t('bookRoleSuppliers'));
    await app.tap(t('suppliersAdd'));
    await app.fill(t('billingCustomerCompany'), 'Atelier Boismont');
    await app.tap(SAVE);
    await app.see(t('suppliersSaved'));
  });
  const typeBill = async (app) => {
    await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
    await app.tap(t('purchaseEntryAdd'));
    await app.tap(t('purchaseEntryUnpaid'));
    await app.choose(t('purchaseBillOptional', { label: t('purchasesSupplier') }), 'Atelier Boismont');
    await app.fill(t('purchasesGross'), '3736.80');
    await app.fill(t('purchasesTaxField'), '622.80');
    await app.fill(t('purchasesDescription'), 'Chairs, desks and panels');
  };
  await buyer.measure('Supplier\'s bill', { fill: typeBill, button: t('purchasesSave') });
  await buyer.step('records the supplier\'s bill', async (app) => {
    await typeBill(app);
    await app.tap(t('purchasesSave'));
  });
  await buyer.step('opens the bill', async (app) => {
    await app.tap('Atelier Boismont');
    await app.see(t('purchasesSubmitAction'));
  });
  await buyer.expectAmount(t('purchasesTotal') + ':', INVOICE);
  await buyer.step('sends the bill for approval', async (app) => {
    await app.tap(t('purchasesSubmitAction'));
    await app.see(t('purchasesStatePending'));
  });
  // Nobody else can decide here, so the person who typed the bill may, and the button says so.
  await buyer.step('approves the bill alone', async (app) => {
    await app.tap(t('decideAloneAction', { action: t('purchasesApproveAction') }));
    await app.see(t('purchasesStateApproved'));
  });
}

export default {
  name: 'supply',
  people: ['seller', 'buyer'],
  // The page of the invoice typed by hand looks for it in the list read before, when the first one was credited, and says
  // "This invoice can no longer be read." Without live updates it stays so until the page is loaded again.
  expectedToFail: 5432,
  failsAt: FINDS_PANTRY,
  async run({ seller, buyer, t }) {
    await signIn(seller, t);
    await createBusiness(seller, t, 'Atelier Boismont', { country: t('countryNameFR') });
    await openShop(seller, t);
    await sell(seller, t);
    const returned = { text: GOODS[0].name, quantity: '2', credited: CREDIT, owed: OWED };
    await seller.measure('Credit note', {
      fill: async (app) => {
        await open(app, [t('uxNavSales')], t('featureInvoicing'));
        await app.tap(CUSTOMER);
        await app.tap(invoiceNumber(1));
        await typeCredit(app, t, returned);
      },
      button: t('invoiceCreditNoteSubmit'),
    });
    await credit(seller, t, returned);
    await signIn(buyer, t);
    await createBusiness(buyer, t, CUSTOMER, { country: t('countryNameFR') });
    await recordBill(buyer, t);
    await invoicePantry(seller, t);
    await credit(seller, t, { text: PANTRY[0].text, quantity: '5', credited: PANTRY_CREDIT, owed: PANTRY_OWED });
  },
};
