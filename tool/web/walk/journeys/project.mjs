// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design consultancy runs a project for a customer: its dates and its budget, two days of a freelancer that are sold
// on, a workshop at a fixed price and the proofs of a printer. It reads the budget, invoices the project and compares
// the bills it expects from the two suppliers. Nothing asks it about VAT before the invoice, and there it answers.
import { fixedWords } from '../guard.mjs';
import {
  addCustomer, clock, createBusiness, open, registerWhileInvoicing, SAVE, signIn, switchOn, typeCustomer,
} from '../ways.mjs';

const CUSTOMER = 'Librairie Sillage';
const CATEGORY = 'Graphic design';
const FREELANCER = 'Lea Morvan';
const PRINTER = 'Imprimerie Dulac';

// Before VAT, as the form asks it. 24 hours are planned.
const PROJECT = { name: 'New visual identity', budget: '2000', hours: '24' };
// Two days of 8 hours, 16 × 60 = 960 minutes. The freelancer charges no VAT, so 52.50 is all an hour costs.
const TIME = { label: 'Illustration', minutes: '960', price: '80.00', cost: '52.50' };
const SALE = { label: 'Workshop day', price: '450.00' };
// 80.00 and 20 % VAT, 16.00. The form asks the sum of the two and has no field for the VAT.
const PURCHASE = { label: 'Proof prints', cost: '96.00' };

// 960 / 60 = 16 hours of the 24.
const HOURS_USED = '16.00 / 24';
// 16 × 80.00 = 1,280.00 and the workshop, 450.00: 1,730.00 of the 2,000. The purchase is not sold on, so not in it.
const BUDGET_USED = '1,730.00 / 2000';
// 20 % of 1,730.00 is 346.00, so the invoice is 2,076.00.
const NET = 173000;
const VAT = 34600;
const INVOICE = 207600;
// 16 × 52.50 = 840.00 for the freelancer; the printer's 96.00 as typed.
const FREELANCER_BILL = 84000;
const PRINTER_BILL = 9600;

const OPENS_BILL = 'opens the freelancer\'s bill from the project';

/** The date that lies [days] from today in Paris, "2026-12-22". */
const dayFromNow = (days) => clock(new Date(Date.now() + days * 86400000)).date;

/** [date] as it is typed in a French business: the day first. */
const typed = (date) => date.split('-').reverse().join('/');

/** The title of an entry on the page of the project: "Time · Illustration". */
const entry = (t, kind, { label }) => t('projectsEntryTitle', { kind: t(kind), label });

/**
 * What the consultancy needs before its first project: a customer, a category and two suppliers. It has no VAT rates
 * yet: prices are recorded before VAT, and the rate of a line is settled only when the invoice is checked.
 */
async function prepare(owner, t) {
  await switchOn(owner, t, [
    'featureBillingCustomersTitle', 'featureStandaloneInvoicingTitle', 'featureServiceCategoriesTitle',
    'featurePurchasesTitle', 'featureSupplyExpensesTitle',
  ]);
  const customer = { name: CUSTOMER, street: '8 quai des Bateliers', postalCode: '67000', city: 'Strasbourg' };
  await owner.measure('Customer', { fill: (app) => typeCustomer(app, t, customer), button: t('commonSave') });
  await addCustomer(owner, t, customer);
  const typeCategory = async (app) => {
    await open(app, [t('uxNavWorkspace')], t('deploymentKindMasterData'));
    await app.tap(t('serviceCategoriesTitle'));
    await app.tap(t('serviceCategoryAdd'));
    await app.fill(t('expenseCategoryName'), CATEGORY);
  };
  await owner.measure('Service category', { fill: typeCategory, button: SAVE });
  // The form of a project asks for a category and has no way to a new one, and a new business has none.
  await owner.step('adds a category', async (app) => {
    await typeCategory(app);
    await app.tap(SAVE);
    await app.see(CATEGORY);
  });
  const typeSupplier = async (app, name) => {
    await open(app, [t('navPurchasesGroup')], t('bookRoleSuppliers'));
    await app.tap(t('suppliersAdd'));
    await app.fill(t('billingCustomerCompany'), name); // the form of a customer asks for it by the same name
  };
  await owner.measure('Supplier', { fill: (app) => typeSupplier(app, FREELANCER), button: SAVE });
  for (const name of [FREELANCER, PRINTER]) {
    await owner.step('adds the supplier "' + name + '"', async (app) => {
      await typeSupplier(app, name);
      await app.tap(SAVE);
      await app.see(t('suppliersSaved'));
      await app.see(name);
    });
  }
}

/** Makes the project. It began ten days ago, so that work of today lies in it on any day of the year. */
async function startProject(owner, t) {
  const starts = dayFromNow(-10);
  const ends = dayFromNow(60);
  const openProjects = async (app) => {
    await open(app, [t('uxNavSales')], t('projectsMenu'));
    await app.see(t('projectsEmpty'));
  };
  const typeProject = async (app) => {
    await app.tap(t('projectsNew'));
    await app.fill(t('projectsFieldName'), PROJECT.name);
    await app.choose(t('servicesCategory'), CATEGORY);
    await app.choose(t('invoicingColCustomer'), CUSTOMER);
    await app.fill(t('projectsFieldBudget'), PROJECT.budget);
    await app.fill(t('projectsFieldDuration'), PROJECT.hours); // in hours, unless another unit is chosen
    // the start before the end: a new start empties the end
    await app.fill(t('sessionHoursExceptionDate'), typed(starts));
    await app.fill(t('projectsFieldEnd'), typed(ends));
  };
  // The form offers only the customers that were read when it opens, so it is opened in a step of its own.
  await owner.measure('Project', {
    fill: async (app) => { await openProjects(app); await app.idle(); await typeProject(app); }, button: t('commonSave'),
  });
  await owner.step('opens the projects', openProjects);
  await owner.step('makes a project with a budget', async (app) => {
    await typeProject(app);
    await app.tap(t('commonSave'));
    await app.see(t('projectsHeaderLine', { customer: CUSTOMER, category: CATEGORY, starts, ends }));
  });
}

/** Records the work, the workshop and the purchase, each of today as the form suggests, and reads the budget. */
async function recordWork(owner, t) {
  const add = (kind) => t('projectsAddKind', { kind: t(kind) }); // "+ Time"
  const typeTime = async (app) => {
    await app.tap(add('projectsKindTime'));
    await app.fill(t('projectsFieldWorkType'), TIME.label);
    await app.fill(t('projectsFieldMinutes'), TIME.minutes);
    await app.fill(t('projectsFieldSellHourly'), TIME.price);
    await app.choose(t('projectsFieldSupplier'), FREELANCER);
    await app.fill(t('projectsFieldCostHourly'), TIME.cost); // asked once a supplier is chosen
  };
  const typeSale = async (app) => {
    await app.tap(add('projectsKindSale'));
    await app.fill(t('projectsFieldName'), SALE.label);
    await app.fill(t('projectsFieldSell'), SALE.price);
  };
  const typePurchase = async (app) => {
    await app.tap(add('projectsKindPurchase'));
    await app.fill(t('projectsFieldName'), PURCHASE.label);
    await app.choose(t('projectsFieldSupplier'), PRINTER);
    await app.fill(t('projectsFieldCost'), PURCHASE.cost);
  };
  for (const [kind, one, fill] of [
    ['projectsKindTime', TIME, typeTime], ['projectsKindSale', SALE, typeSale], ['projectsKindPurchase', PURCHASE, typePurchase],
  ]) {
    await owner.measure('Project, ' + t(kind), {
      fill: async (app) => {
        await open(app, [t('uxNavSales')], t('projectsMenu'));
        await app.tap(PROJECT.name);
        await fill(app);
      },
      button: t('commonSave'),
    });
    await owner.step('records "' + one.label + '"', async (app) => {
      await fill(app);
      await app.tap(t('commonSave'));
      await app.see(entry(t, kind, one));
    });
  }
  // The page shows hours and sales against what was planned; it has no total of the costs.
  await owner.step('reads the hours and the budget against what was used', async (app) => {
    await app.see(HOURS_USED);
    await app.see(BUDGET_USED);
  });
}

/** Makes the bill of the purchase and the invoice of the project, which makes the bill of the freelancer too. */
async function invoiceProject(owner, t) {
  // Before the invoice no other entry has a bill, so its button shows that this one was made.
  await owner.step('makes a draft of the printer\'s bill', async (app) => {
    await app.tap(t('projectsCreateDraft'), { beside: entry(t, 'projectsKindPurchase', PURCHASE) });
    await app.see(t('projectsReviewBill'));
  });
  // The customer's name is missing on this page, but the customer is set, so the invoice can be checked.
  await owner.step('puts the time and the workshop on an invoice', async (app) => {
    await app.tap(t('projectsInvoice'));
    await app.see(t('standaloneInvoiceServiceDate')); // at the top of the page; its buttons are at the foot
  });
  await owner.step('checks the invoice and is told what it lacks', async (app) => {
    await app.tap(t('standaloneInvoicePreview'));
    await app.see(fixedWords(t('standaloneInvoiceMissing'))); // "To complete:"
    await app.see(t('sellerFactsEnter'));
  });
  await registerWhileInvoicing(owner, t);
  // The app checks the same draft again by itself once the facts are saved.
  await owner.step('sees the invoice checked', (app) => app.see(t('standaloneInvoicePreviewTotal')));
  await owner.expectAmount(t('standaloneInvoicePreviewNet'), NET);
  await owner.expectAmount(t('standaloneInvoicePreviewTax'), VAT);
  await owner.expectAmount(t('standaloneInvoicePreviewTotal'), INVOICE);
  await owner.step('issues the invoice', (app) => app.tap(t('standaloneInvoiceIssue')));
  await owner.expectAmount(fixedWords(t('invoicePageOpenOf')), INVOICE);
}

/** Finds the two bills among the purchases and compares what each supplier will ask. */
async function compareBills(owner, t) {
  for (const { supplier, label, total } of [
    { supplier: FREELANCER, label: TIME.label, total: FREELANCER_BILL },
    { supplier: PRINTER, label: PURCHASE.label, total: PRINTER_BILL },
  ]) {
    await owner.step('opens the bill of "' + supplier + '" among the purchases', async (app) => {
      await open(app, [t('navPurchasesGroup')], t('hubPurchasesTitle'));
      await app.tap(supplier);
      await app.see(PROJECT.name + ' · ' + label); // the line of the bill
    });
    await owner.expectAmount(t('purchasesTotal') + ':', total);
  }
}

export default {
  name: 'project',
  people: ['owner'],
  // The button changes the address, and in a wide window nothing of the bill is drawn.
  expectedToFail: 5445,
  failsAt: OPENS_BILL,
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, 'Numa Conseil', { country: t('countryNameFR') });
    await prepare(owner, t);
    await startProject(owner, t);
    await recordWork(owner, t);
    await invoiceProject(owner, t);
    await compareBills(owner, t);
    await owner.step('goes back to the project', async (app) => {
      await open(app, [t('uxNavSales')], t('projectsMenu'));
      await app.tap(PROJECT.name);
      await app.see(t('projectsReviewInvoice'));
    });
    await owner.step(OPENS_BILL, async (app) => {
      await app.tap(t('projectsReviewBill'), { beside: entry(t, 'projectsKindTime', TIME) });
      await app.see(t('purchasesSubmitAction'));
    });
  },
};
