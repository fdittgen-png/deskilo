// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design consultancy runs a project for a customer: its dates and its budget, two days of a freelancer that are sold
// on, a workshop at a fixed price and the proofs of a printer. It reads the budget, invoices the project and compares
// the bills it expects from the two suppliers. It charges VAT, as it said when it was created; its VAT number
// and its address are asked for by the first invoice.
import { fixedWords } from '../guard.mjs';
import {
  addCustomer, addSupplier, clock, createBusiness, open, registerWhileInvoicing, SAVE, signIn, typeCustomer,
  typedDate, typeSupplier,
} from '../ways.mjs';

const CUSTOMER = 'Librairie Sillage';
const CATEGORY = 'Graphic design';
const FREELANCER = 'Lea Morvan';
const PRINTER = 'Imprimerie Dulac';

// Before VAT, as the form asks it. 24 hours are planned.
const PROJECT = { name: 'New visual identity', budget: '2000', hours: '24' };
// Two days of 8 hours, 16 hours. Price and cost of an hour are before VAT.
const TIME = { label: 'Illustration', time: '2 d', price: '80.00', cost: '52.50' };
const SALE = { label: 'Workshop day', price: '450.00' };
// Before VAT, like every price and cost the form asks.
const PURCHASE = { label: 'Proof prints', cost: '80.00' };

/** What the overview says of the hours: 16 h of the 24 planned. */
const hoursUsed = (t) => [t('projectsHours', { hours: '16' }), t('projectsOfPlanned', { planned: t('projectsHours', { hours: '24' }) })];
// 16 × 80.00 = 1,280.00 and the workshop, 450.00: 1,730.00 of the 2,000. The purchase is not sold on, so not in it.
const budgetUsed = (t) => ['€1,730.00', t('projectsBudgetWithin', { budget: '€2,000.00' })];
// 16 × 52.50 = 840.00 for the freelancer and 80.00 for the printer: 920.00, which leaves 810.00 of the sales.
const marginLeft = (t) => ['€810.00', t('projectsEntryCost', { amount: '€920.00' })];
// 20 % of 1,730.00 is 346.00, so the invoice is 2,076.00.
const NET = 173000;
const VAT = 34600;
const INVOICE = 207600;
// 16 × 52.50 = 840.00 for the freelancer, and the printer's 80.00: a business that charges VAT expects 20 % on both bills.
const FREELANCER_BILL = 100800;
const PRINTER_BILL = 9600;

/** The date that lies [days] from today in Paris, "2026-12-22". */
const dayFromNow = (days) => clock(new Date(Date.now() + days * 86400000)).date;

/** [date], such as "2026-12-22", as the app shows it in English: "22 Dec 2026". */
const shownDate = (date) => new Intl.DateTimeFormat('en-GB', { timeZone: 'UTC', day: 'numeric', month: 'short', year: 'numeric' })
  .format(new Date(date + 'T00:00:00Z'));

/** The title of an entry on the page of the project: "Time · Illustration". */
const entry = (t, kind, { label }) => t('projectsEntryTitle', { kind: t(kind), label });

/**
 * What the consultancy needs before its first project: a customer, a category and two suppliers. Prices are recorded
 * before VAT, and the rate of a line is settled only when the invoice is checked.
 */
async function prepare(owner, t) {
  // With the freelancer came customers, invoices, categories, projects and purchases.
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
  // A project may go without a category; this one is grouped under one.
  await owner.step('adds a category', async (app) => {
    await typeCategory(app);
    await app.tap(SAVE);
    await app.see(CATEGORY);
  });
  await owner.measure('Supplier', { fill: (app) => typeSupplier(app, t, FREELANCER), button: SAVE });
  for (const name of [FREELANCER, PRINTER]) await addSupplier(owner, t, name);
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
    await app.choose(t('invoicingColCustomer'), CUSTOMER);
    await app.fill(t('projectsFieldStart'), typedDate(starts));
    await app.fill(t('projectsFieldEnd'), typedDate(ends));
    await app.fill(t('projectsFieldHours'), PROJECT.hours);
    await app.fill(t('projectsFieldBudget'), PROJECT.budget);
    await app.tap(t('projectsMore'));
    await app.choose(t('servicesCategory'), CATEGORY);
  };
  await owner.measure('Project', {
    fill: async (app) => { await openProjects(app); await app.idle(); await typeProject(app); }, button: t('commonSave'),
  });
  await owner.step('opens the projects', openProjects);
  await owner.step('makes a project with a budget', async (app) => {
    await typeProject(app);
    await app.tap(t('commonSave'));
    await app.see([CUSTOMER, CATEGORY].join(' · '));
    await app.see(t('projectsRunsUntil', { day: shownDate(ends) }));
  });
}

/** Records the work, the workshop and the purchase, each of today as the form suggests, and reads the budget. */
async function recordWork(owner, t) {
  const add = (kind) => t('projectsAddKind', { kind: t(kind) }); // "+ Time"
  const typeTime = async (app) => {
    await app.tap(add('projectsKindTime'));
    await app.fill(t('projectsFieldWorkType'), TIME.label);
    await app.fill(t('projectsFieldTime'), TIME.time);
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
        await app.tap(t('projectsTabWork'));
        await fill(app);
      },
      button: t('commonSave'),
    });
    await owner.step('records "' + one.label + '"', async (app) => {
      await app.tap(t('projectsTabWork'));
      await fill(app);
      await app.tap(t('commonSave'));
      await app.see(entry(t, kind, one));
    });
  }
  await owner.step('reads the hours, the budget, the cost and the margin', async (app) => {
    await app.tap(t('stockItemSectionOverview'));
    for (const words of [...hoursUsed(t), ...budgetUsed(t), ...marginLeft(t)]) await app.see(words);
  });
}

/** Makes the bill of the purchase and the invoice of the project, which makes the bill of the freelancer too. */
async function invoiceProject(owner, t) {
  // Before the invoice no other entry has a bill, so its button shows that this one was made.
  await owner.step('makes a draft of the printer\'s bill', async (app) => {
    await app.tap(t('projectsTabWork'));
    await app.tap(t('projectsCreateDraft'), { beside: entry(t, 'projectsKindPurchase', PURCHASE) });
    await app.see(t('projectsReviewBill'));
  });
  // The customer's name is missing on this page, but the customer is set, so the invoice can be checked.
  await owner.step('puts the time and the workshop on an invoice', async (app) => {
    await app.tap(t('stockItemSectionOverview'));
    await app.tap(t('projectsInvoice'));
    // everything ready up to today is ticked, and so is the bill of the freelancer
    await app.tap(t('projectsCreateDraft'));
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
  // the lines above it have a column of the same name
  await owner.expectAmount(t('standaloneInvoicePreviewTotal'), INVOICE, { after: t('standaloneInvoicePreviewTax') });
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
  async run({ owner, t }) {
    await signIn(owner, t);
    await createBusiness(owner, t, 'Numa Conseil', {
      country: 'countryNameFR', kind: 'businessKindDescFreelancer', answers: { 'setupQuestionVatRegistered': true },
    });
    await prepare(owner, t);
    await startProject(owner, t);
    await recordWork(owner, t);
    await invoiceProject(owner, t);
    await compareBills(owner, t);
    await owner.step('goes back to the project', async (app) => {
      await open(app, [t('uxNavSales')], t('projectsMenu'));
      await app.tap(PROJECT.name);
      await app.tap(t('projectsTabWork'));
      await app.see(t('projectsReviewInvoice'));
    });
    await owner.step('opens the freelancer\'s bill from the project', async (app) => {
      await app.tap(t('projectsReviewBill'), { beside: entry(t, 'projectsKindTime', TIME) });
      await app.see(t('purchasesSubmitAction'));
    });
  },
};
