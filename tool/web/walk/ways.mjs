// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ways through the app that several journeys take: signing in, creating a business, the menu, switching a feature on,
// what a French business sets up before its first invoice, a customer, a supplier, an item of the stock, an invoice made
// of a quote, the bank and the VAT return.
import { amountText } from '../app_driver.mjs';
import { fixedWords } from './guard.mjs';

// Words the app takes from Flutter itself; they are not in its own file of words.
export const SAVE = 'Save';
export const MORE = 'More';

// The same words by the language of a journey, with those of the clock that Flutter opens to choose a time.
const OWN = {
  en: { save: SAVE, more: MORE, digits: 'Switch to text input mode', hour: 'Hour', minute: 'Minute', menu: 'Open navigation menu' },
  fr: { save: 'Enregistrer', more: 'Plus', digits: 'Passer au mode de saisie au format texte', hour: 'Heure', minute: 'Minute', menu: 'Ouvrir le menu de navigation' },
};

/** The word [key] of Flutter in the language of [t], the words of the journey; without them in English. */
export const own = (t, key) => OWN[t?.language ?? 'en'][key];

/** Types the address and the password of [person] on the page for signing in. */
export async function typeLogin(app, t, person) {
  await app.see(t('authEmailLabel'));
  await app.fill(t('authEmailLabel'), person.email);
  await app.fill(t('authPasswordLabel'), person.password);
}

/** A new person signs in and accepts the privacy notice. */
export async function signIn(person, t) {
  await person.step('signs in', async (app) => {
    await typeLogin(app, t, person);
    await app.tap(t('authSignInButton'));
    await app.see(t('consentAccept'));
  });
  await person.step('accepts the privacy notice', async (app) => {
    await app.tap(t('consentCheckbox'));
    await app.tap(t('consentAccept'));
    await app.see(t('meRunASpace')); // the page of a person without a place
  });
  person.place = 'me';
}

/**
 * Brings a page that was just opened to where [person] is by now: to the sign-in page, to their own page or into the
 * business. The person has signed in before, in another window, so the notice about privacy does not come again.
 */
export async function arrive(app, t, person, { timeout = 60000 } = {}) {
  if (person.place === 'out') return void await app.see(t('authEmailLabel'));
  const says = (words) => app.see(words, { timeout: 0 }).then(() => true, () => false);
  let typed = false;
  for (const end = Date.now() + timeout; ; await app.sleep(500)) {
    if (!typed && await says(t('authEmailLabel'))) {
      await typeLogin(app, t, person);
      await app.tap(t('authSignInButton'));
      typed = true;
    }
    if (person.place === 'me' && await says(t('meRunASpace'))) return;
    if (person.place === 'business' && (await says(t('spaceBackToMe')) || await says(t('mySpacesAll')) || await says(t('mySpacesOpenTest')))) {
      await enterBusiness(app, t);
      return void await app.idle();
    }
    if (Date.now() >= end) throw new Error('the page does not come to where ' + person.who + ' is');
  }
}

/**
 * Opens the form for a new business and types its name. The page of a person without a place offers it at once; with
 * the first place it moves behind "More" on the page of all places.
 */
export async function nameBusiness(app, t, business) {
  if (await app.has(MORE) && !await app.has(t('meRunASpace'))) {
    await app.tap(MORE, { exact: true });
    await app.tap(t('meCreateSpace'));
  } else {
    await app.tap(t('meRunASpace'));
  }
  await app.see(t('onboardingTitle'));
  await app.fill(t('workspaceNameLabel'), business);
}

/**
 * Fills in the creation of [business], screen after screen, as far as [says] goes: without an answer to a screen it stops
 * on the one before it. Everything is named by the key of its text: the [country] by its name, the [kind] by its
 * description, because its name stands on the page twice, the questions of [answers] with a yes or a no each. What it
 * starts from, the [plan], is asked of a business with places and of every kind that has a ready-made configuration: the
 * key of a name, { name } for a configuration that brings its own words, or null to start empty, which is chosen already.
 * An empty {} of answers takes the usual ones.
 */
export async function describeBusiness(app, t, business, says) {
  await nameBusiness(app, t, business);
  const screens = {
    country: async (country) => {
      await app.fill(t('workspaceCountryLabel'), t(country));
      // the field takes the typed name as it is; the currency and the time zone follow it
      await app.idle();
    },
    kind: (kind) => app.tap(t(kind)),
    answers: async (answers) => {
      await app.see(t('onboardingWorkIntro'));
      for (const [question, yes] of Object.entries(answers)) await app.set(t(question), yes);
    },
    plan: async (plan) => {
      await app.see(t('onboardingStartFrom'));
      if (plan === null) return;
      const name = plan.name ?? t(plan);
      // Those made for the kind of the business stand there; the others come behind "Show all (8)", whatever their number.
      await app.tap(name, { timeout: 6000 }).catch(async () => {
        await app.tap(t('onboardingShowAllStarts', { count: 0 }).replace(/ \(0\)$/, ''));
        await app.tap(name);
      });
    },
  };
  for (const [screen, fill] of Object.entries(screens)) {
    if (says[screen] === undefined) return;
    await app.tap(t('wizardNext'));
    await fill(says[screen]);
  }
}

/** Goes on to the last screen of the creation, which says what is about to be made. */
export async function checkBusiness(app, t) {
  await app.tap(t('wizardNext'));
  await app.see(t('onboardingConfirmIntro'));
}

/**
 * Creates [business]; the options, each by the key of its text: describeBusiness. The [answers] are the unusual ones.
 * A business that starts from a plan or a configuration opens with a notice, which lies over the menu until it is read:
 * [notice] is what it has to say, such as what is still to be done.
 */
export async function createBusiness(person, t, business, { country, kind, answers = {}, plan = null, notice }) {
  await person.step('creates a business', async (app) => {
    await describeBusiness(app, t, business, { country, kind, answers, plan });
    await checkBusiness(app, t);
    await app.tap(t('onboardingCreateButton'));
    await app.see(business, { timeout: 40000 });
  });
  if (notice) {
    await person.step('reads the notice of the new business', async (app) => {
      await app.see(t(notice), { timeout: 40000 });
      await app.tap(t('commonOk'), { exact: true });
      await app.idle();
    });
  }
  person.place = 'business';
}

/**
 * Opens a page from the menu at the left, in [group] or in its [fold]. The menu does not say which groups stand open:
 * the group of the page one is on does, and a tap folds it. So it is tapped until the page is there.
 */
export async function open(app, [group, fold], page) {
  await app.idle();
  for (let i = 0; i < 3 && !await app.has(page, { opens: true }); i++) {
    if (fold && (i > 0 || await app.has(fold, { below: group }))) {
      await app.tap(fold, { below: group, timeout: 5000 }).catch(() => {}); // the group is folded
      await app.idle();
      if (await app.has(page, { opens: true })) break;
    }
    await app.tap(group);
    await app.idle();
  }
  await app.tap(page, { opens: true });
  await app.idle();
}

/**
 * Loads the page again and goes back into the business. A page hears of what was made on another one by a live update,
 * and the local server sends none, so it would go on without it.
 */
export async function startOver(person, t) {
  await person.step('loads the page again and enters the business', async (app) => {
    await app.reload();
    await enterBusiness(app, t);
    await app.see(t('uxNavSales'));
  });
}

/**
 * Enters the business after the page was loaded again. The app opens the address it was at: some pages come back inside
 * the business, others lead to the person's own page first. The way back to that one is only offered inside. Each of these
 * businesses is for practice, and such a one is entered from the page with all places.
 */
export async function enterBusiness(app, t, { timeout = 20000 } = {}) {
  const says = (words) => app.see(words, { timeout: 0 }).then(() => true, () => false);
  for (const end = Date.now() + timeout; ; await app.sleep(250)) {
    if (await says(t('spaceBackToMe'))) return;
    if (await says(t('mySpacesOpenTest'))) return app.tap(t('mySpacesOpenTest'));
    if (await says(t('mySpacesAll'))) {
      await app.tap(t('mySpacesAll'));
      return app.tap(t('mySpacesOpenTest'));
    }
    if (Date.now() >= end) throw new Error('the page shows neither the business nor the way into it');
  }
}

/** Opens [page] from the settings of the business. */
export async function openSetting(app, t, page) {
  await app.tap(t('settingsTitle'));
  await app.idle();
  if (await app.has(t('uxSettingsSpace'))) await app.tap(t('uxSettingsSpace'));
  await app.tap(page);
  await app.idle();
}

/** Looks for the feature named [title] on the page of the features. */
export async function findFeature(app, t, title) {
  // the page is opened anew each time: the filter is named only by its hint, and has no name once it is filled
  await openSetting(app, t, t('featuresTitle'));
  await app.fill(t('recordsFilter'), title);
}

/** Switches features on, each by the key of its name; what a feature needs is switched on with it. */
export async function switchOn(person, t, titles) {
  for (const title of titles.map((key) => t(key))) {
    await person.step('switches on "' + title + '"', async (app) => {
      await findFeature(app, t, title);
      await app.tap(t('recordsMoreActions'), { beside: title });
      await app.tap(t('processSwitchOn'));
      await app.idle(); // a function in beta carries its mark and asks nothing
    });
  }
}

/** Says that the business is a studio: one yes switches on its classes, its passes and all a studio needs. */
export async function becomeStudio(person, t) {
  await person.step('says that the business is a studio', async (app) => {
    await openSetting(app, t, t('workspaceSettingsTitle'));
    await app.tap(t('settingLabelBusinessKind'));
    await app.tap(t('businessKindDescStudio')); // the name "Studio" stands there twice, its description once
    await app.tap(t('businessKindUse'));
  });
}

// The identity every French business here states. 44 is the check of this number: (12 + 3 × (n mod 97)) mod 97.
const IDENTITY = { vatId: 'FR44732829320', street: '12 rue des Ateliers', postalCode: '67000', city: 'Strasbourg' };

/**
 * Opens the page with the legal identity of the business and fills it in. That it charges VAT was said when it was created;
 * the answer is tapped all the same, so that this works for a business that said no. [identity] is its street, postal code
 * and city where they are not the usual ones; one without a VAT number names the answer to be given instead:
 * {answer, street, postalCode, city}.
 */
export async function typeIdentity(app, t, identity) {
  await open(app, [t('uxNavFinance'), t('navLevelSetup')], t('legalIdentityTitle'));
  await app.tap(t(identity?.answer ?? 'vatAnswerCharges'));
  await fillIdentity(app, t, identity);
}

/** Fills in the VAT number and the address, on the page or the sheet that asks; both ask for the number under the answer
 * that the business charges VAT. The sheet asks only for what is missing, so it does not show an answer already given. */
async function fillIdentity(app, t, identity = {}) {
  const { vatId, street, postalCode, city } = identity.answer ? identity : { ...IDENTITY, ...identity };
  if (vatId) await app.fill(t('legalIdentityVatId'), vatId);
  await app.fill(t('siteStreet'), street);
  await app.fill(t('legalIdentityPostalCode'), postalCode);
  await app.fill(t('legalIdentityCity'), city);
}

/**
 * States the VAT number and the address of a French business before it invoices anything. That it charges VAT was said
 * when it was created, and the usual VAT rates came along: standard 20 % comes first and so is the rate of a line that
 * names none. [address] is the one of this business: typeIdentity.
 */
export async function registerForVat(person, t, address) {
  const money = [t('uxNavFinance'), t('navLevelSetup')];
  await person.step('states its legal identity', async (app) => {
    await typeIdentity(app, t, address);
    await app.tap(t('commonSave'));
    await app.see(t('legalIdentitySaved'));
  });
  await person.step('finds the usual VAT rates in place', async (app) => {
    await open(app, money, t('vatTitle'));
    await app.see(t('vatRateRowName', { name: 'Taux normal 20 %' }));
  });
}

/**
 * Enters the same facts in the sheet that a refused invoice offers. The invoice or quote that lacks them stays open
 * behind it: "Enter it now" is on the page when this is called, and the caller goes on with the document.
 */
export async function registerWhileInvoicing(person, t) {
  await person.step('enters what the invoice must state', async (app) => {
    await app.tap(t('sellerFactsEnter'));
    await app.see(t('sellerFactsTitle'));
    await fillIdentity(app, t);
    await app.tap(t('commonSave'), { nth: -1 });
    await app.idle();
    if ((await app.words()).some((line) => line.includes(t('sellerFactsIntro')))) throw new Error('the sheet is still open');
  });
}

/**
 * Types a customer with an address in France: a business named [name], with [vatId] where it has a VAT number, or a person
 * with [firstName] and [lastName]. They are no member and have no account. With [byLetters] the country is emptied and
 * typed anew, key by key.
 */
export async function typeCustomer(app, t, { name, firstName, lastName, street, postalCode, city, vatId, byLetters = false }) {
  await open(app, [t('uxNavSales')], t('billingCustomersTitle'));
  await app.tap(t('billingCustomersAdd'));
  if (name) await app.fill(t('billingCustomerCompany'), name);
  if (lastName) {
    await app.fill(t('personalInfoFirstName'), firstName);
    await app.fill(t('billingCustomerLastName'), lastName);
  }
  await app.fill(t('billingCustomerStreet'), street);
  await app.fill(t('personalInfoPostalCode'), postalCode);
  await app.fill(t('billingCustomerCity'), city);
  // The country is that of the business. What stands in a field can be read only while the cursor is in it, and a
  // click there would open the list.
  await app.press('Tab');
  const country = await app.held();
  if (!country.startsWith(t('countryNameFR'))) throw new Error('the country is "' + country + '", not that of the business');
  if (byLetters) await retypeCountry(app, t('countryNameFR'));
  if (vatId) await app.fill(t('billingCustomerVatId'), vatId);
}

/**
 * Empties the country the cursor is in and types [country] key by key, as a person does. The list opens beside the empty
 * field: the cursor has to stay in the field for that, or the letters arrive nowhere.
 */
async function retypeCountry(app, country) {
  for (const key of ['ControlOrMeta+A', 'Backspace', ...country]) await app.press(key);
  const typed = await app.held();
  if (typed !== country) throw new Error('of the country "' + country + '" the field holds "' + typed + '"');
  await app.press('Tab'); // takes the marked entry
}

/** Adds the customer that typeCustomer types. */
export async function addCustomer(person, t, customer) {
  const name = customer.name ?? customer.firstName + ' ' + customer.lastName;
  await person.step('adds the customer "' + name + '"', async (app) => {
    await typeCustomer(app, t, customer);
    await app.tap(t('commonSave'));
    await app.see(name);
  });
}

/** Types a supplier by the [name] alone, in the form that adds one. */
export async function typeSupplier(app, t, name) {
  await open(app, [t('navPurchasesGroup')], t('bookRoleSuppliers'));
  await app.tap(t('suppliersAdd'));
  await app.fill(t('billingCustomerCompany'), name); // the form of a customer asks for it by the same name
}

/** Adds the supplier that typeSupplier types. */
export async function addSupplier(person, t, name) {
  await person.step('adds the supplier "' + name + '"', async (app) => {
    await typeSupplier(app, t, name);
    await app.tap(own(t, 'save'));
    await app.see(t('suppliersSaved'));
    await app.see(name);
  });
}

/** Goes to the list of the items and types one there: newItem. */
export async function typeItem(app, t, item) {
  await open(app, [t('permModuleStock')], t('stockItemsTitle'));
  await newItem(app, t, item);
}

/** Opens the form of a new item from the list and types what every item asks for: its [name], and its [list] price with VAT in it. An item at another VAT rate than the usual one names its [rate]. */
export async function newItem(app, t, { name, list, rate }) {
  // The business has no service that could become an item, so there is nothing to choose: the form opens at once.
  await app.tap(t('stockItemAddButton'));
  await app.fill(t('stockItemNewName'), name);
  await app.fill(t('stockItemFormPriceVat', { currency: 'EUR' }), list);
  if (rate) await app.choose(t('vatServiceRate'), rate);
}

/** Adds the item that typeItem types. */
export async function addItem(person, t, item) {
  await person.step('adds the item "' + item.name + '"', async (app) => {
    await typeItem(app, t, item);
    await app.tap(t('stockEditSave'));
    await app.see(item.name);
  });
}

/** Opens the form of a new purchase order and picks the [supplier]. */
export async function startOrder(app, t, supplier) {
  await app.tap(t('purchaseOrderNew'));
  await app.choose(t('purchaseOrderSupplier'), supplier);
}

/** Adds [quantity] of the item [name] as the line at place [nth] of the open purchase order. */
export async function orderItem(app, t, nth, { name }, quantity) {
  if (nth > 0) await app.tap(t('purchaseOrderAddLine'));
  await app.choose(t('purchaseOrderItem'), name, { nth: -1 });
  await app.fill(t('purchasesQuantity'), quantity, { nth: -1 });
}

/**
 * Sends the supplier's bill that is open for approval and approves it. Nobody else can decide in these businesses, so the
 * person who typed the bill may, and the button says so. The bill stays open.
 */
export async function approveBill(person, t) {
  await person.step('sends the bill for approval', async (app) => {
    await app.tap(t('purchasesSubmitAction'));
    await app.see(t('purchasesStatePending'));
  });
  await person.step('approves the bill alone', async (app) => {
    await app.tap(t('decideAloneAction', { action: t('purchasesApproveAction') }));
    await app.see(t('purchasesStateApproved'));
  });
}

/** Says in the details of the last line that its price is before VAT; a line that was not opened yet has them closed. */
export async function priceBeforeVat(app, t) {
  await app.tap(t('lineMore'), { nth: -1 });
  await app.idle(); // until the details are open the last switch on the page is the one of the line above
  await app.set(t('standaloneInvoiceLineGross'), false, { nth: -1 });
}

/**
 * Types [lines] into the paper that is open. A line is {text, quantity, price}: so many pieces, or of the unit whose key it names as [unit], with the price before VAT
 * as the language of [t] writes it, at the usual rate. Goods name their item as [goods], which brings its unit and its rate. [verb] names the steps: "offers" for a quote, "writes" for an invoice.
 */
async function typeLines(person, t, lines, verb) {
  for (const [i, line] of lines.entries()) {
    await person.step(verb + ' "' + line.text + '"', async (app) => {
      if (i > 0) await app.tap(t('standaloneInvoiceAddLine'));
      await app.fill(t('standaloneInvoiceLineDescription'), line.text, { nth: -1 });
      await app.fill(t('standaloneInvoiceLineQuantity'), line.quantity, { nth: -1 });
      if (line.goods) {
        await app.tap(t('lineMore'), { nth: -1 });
        await app.choose(t('standaloneInvoiceLineGoods'), line.goods, { nth: -1 });
        await app.idle(); // the item fills its list price in, with VAT; the price typed next replaces it
        await app.set(t('standaloneInvoiceLineGross'), false, { nth: -1 });
        await app.fill(t('standaloneInvoiceLinePrice'), line.price, { nth: -1 });
        return;
      }
      await app.choose(t('standaloneInvoiceLineUnit'), t(line.unit ?? 'standaloneUnitPiece'), { nth: -1 });
      await app.fill(t('standaloneInvoiceLinePrice'), line.price, { nth: -1 });
      await priceBeforeVat(app, t);
    });
  }
}

/**
 * Issues an invoice of [lines] (typeLines) to [customer] without a quote or an order before it, and compares what it comes
 * to before VAT, its VAT and its total with [net], [vat] and [gross], all in cents. The invoice is to be the one numbered
 * [number]. The feature for such invoices is on. It ends on the page of the invoice.
 */
export async function invoiceDirectly(person, t, { customer, lines, net, vat, gross, number }) {
  await person.step('starts an invoice for "' + customer + '"', async (app) => {
    await open(app, [t('uxNavSales')], t('featureInvoicing'));
    await app.tap(own(t, 'more'), { exact: true });
    await app.tap(t('standaloneInvoiceMore'));
    await app.choose(t('invoicingColCustomer'), customer);
  });
  await typeLines(person, t, lines, 'writes');
  await person.step('checks the invoice', async (app) => {
    await app.tap(t('standaloneInvoicePreview'));
    await app.see(t('standaloneInvoicePreviewTotal'));
  });
  await person.expectAmount(t('standaloneInvoicePreviewNet'), net);
  // a customer's VAT number stands above the lines and is no amount: what follows the sum before VAT counts
  await person.expectAmount(t('standaloneInvoicePreviewTax'), vat, { after: t('standaloneInvoicePreviewNet') });
  // the lines above it have a column of the same name
  await person.expectAmount(t('standaloneInvoicePreviewTotal'), gross, { after: t('standaloneInvoicePreviewTax') });
  await person.step('issues the invoice', async (app) => {
    await app.tap(t('standaloneInvoiceIssue'));
    await app.see(number);
  });
  await person.expectAmount(fixedWords(t('invoicePageOpenOf')), gross);
}

/**
 * Offers [lines] to [customer], records that they accepted and issues the invoice of the quote, which is [total] cents.
 * The lines are those of typeLines. It is one way to an
 * invoice for a customer who is no member; the feature for customer quotes is on, the one for sales orders off. It ends
 * on the page of the invoice.
 */
export async function invoiceByQuote(person, t, { customer, lines, total }) {
  await person.step('starts a quote for "' + customer + '"', async (app) => {
    await open(app, [t('uxNavSales')], t('quotesTitle'));
    await app.tap(t('quotesNew'));
    await app.choose(t('invoicingColCustomer'), customer);
  });
  await typeLines(person, t, lines, 'offers');
  await person.step('sends the quote and records that the customer accepted', async (app) => {
    await app.tap(t('quoteSend'));
    await app.see(t('quoteRecordAnswer'));
    await app.tap(t('quoteRecordAnswer'));
    await app.see(t('quoteAnswerAccepted'));
    await app.tap(t('quoteRecordAnswer')); // the sheet's own button says the same
    await app.see(t('quoteStatusAccepted'));
  });
  await person.step('checks the invoice of the quote', async (app) => {
    await app.tap(t('quoteConvert'));
    await app.tap(t('quoteConvertCheck'));
  });
  await person.expectAmount(fixedWords(t('quoteConvertWouldBe')), total);
  await person.step('issues the invoice of the quote', async (app) => {
    await app.tap(t('quoteConvertIssue'));
    await app.tap(t('quoteConvertOpenInvoice'));
  });
  await person.expectAmount(fixedWords(t('invoicePageOpenOf')), total);
}

/**
 * Opens the form for a credit note on the invoice that is open, types [quantity] at the line [text] and says why: in the
 * words of [why], else that it was the wrong item. What follows is the check of its amounts.
 */
export async function typeCredit(app, t, { text, quantity, why }) {
  // the list beside it has a "More" of its own, and since #5831 one in every row
  await app.tap(own(t, 'more'), { beside: t('invoicePageTitle', { number: '' }) });
  await app.tap(t('invoiceCreditNoteAction'));
  await app.fill(t('invoiceCreditNoteLineLabel', { line: text, left: '' }).trim(), quantity); // "Ergonomic chair: up to 6 piece"
  await app.choose(t('creditReasonLabel'), t(why ? 'creditReasonOther' : 'creditReasonWrongItem'));
  if (why) await app.fill(t('creditReasonNote'), why);
}

/**
 * Credits [quantity] of the line [text] on the invoice that is open. The check says [cents] under [label], which is what
 * is to be paid back or still to be paid; then the credit note is issued, and the app says [issued]. [why] is the reason in
 * a person's own words; with [net] and [vat] the check's amounts before VAT and of VAT are compared as well.
 */
export async function creditInvoice(person, t, { text, quantity, why, net, vat, label, cents, issued }) {
  await person.step('checks a credit note for ' + quantity + ' of "' + text + '"', async (app) => {
    await typeCredit(app, t, { text, quantity, why });
    await app.tap(t('creditCheckAction'));
    await app.see(label);
  });
  if (net != null) await person.expectAmount(t('standaloneInvoicePreviewNet'), net);
  if (vat != null) await person.expectAmount(t('billingVatColumn'), vat);
  await person.expectAmount(label, cents);
  await person.step('issues the credit note', async (app) => {
    await app.tap(t('invoiceCreditNoteSubmit'));
    await app.see(issued);
  });
}

/**
 * Pays the customer back [cents] of what the credit note [number] still owes, which is [owed]: the whole of it unless
 * said otherwise, today or on the earlier [day], such as "2027-02-20". The invoice it belongs to is open.
 */
export async function payBack(person, t, { number, cents, owed = cents, day }) {
  const amount = money(cents, t.language);
  await person.step('pays the customer back, ' + (cents === owed ? 'all that is owed' : 'a part') + (day ? ' on ' + day : ' today'), async (app) => {
    await app.tap(number);
    await app.see(t('invoicePageNowRefund'));
    await app.tap(t('payBackAction'));
    await app.see(t('payBackIntro', { amount: money(owed, t.language) }));
    if (cents !== owed) await app.fill(t('payBackAmount'), (cents / 100).toFixed(2).replace('.', t.language === 'fr' ? ',' : '.'));
    if (day) await app.fill(t('payBackDay'), typedDate(day));
    await app.tap(t('payBackAction')); // the form's own button says the same
    await app.see(t('payBackDone', { amount }));
  });
}

/**
 * The clock of the business, which is in Paris wherever this runs: the date, the weekday and the minute of the day. A
 * business with a [chosen] day, such as "2027-02-01", is at that day; its minute goes on from the real one.
 */
export function clock(at = new Date(), chosen) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Europe/Paris', year: 'numeric', month: '2-digit', day: '2-digit', weekday: 'long', hour: '2-digit',
    minute: '2-digit', hourCycle: 'h23',
  }).formatToParts(at).map((p) => [p.type, p.value]));
  const real = {
    date: parts.year + '-' + parts.month + '-' + parts.day, year: parts.year, weekday: parts.weekday,
    minute: Number(parts.hour) * 60 + Number(parts.minute),
  };
  if (!chosen) return real;
  const weekday = noonOf(chosen).toLocaleDateString('en-GB', { timeZone: 'UTC', weekday: 'long' });
  return { ...real, date: chosen, year: chosen.slice(0, 4), weekday };
}

/** [cents] as the app shows them in [language]: "€1,476.00", in French "1 476,00 €" with the fixed spaces it uses. */
export const money = (cents, language = 'en') => (language === 'fr'
  ? new Intl.NumberFormat('fr-FR', { style: 'currency', currency: 'EUR' }).format(cents / 100) : '€' + amountText(cents));

/** Noon of the day [date], far from both of its ends. */
const noonOf = (date) => new Date(date + 'T12:00:00Z');

/** [date], such as "2027-02-01", as the app shows it in [language]: "1 févr. 2027", "1 Feb 2027" in a business in Europe. */
export const shownDay = (date, language = 'en') =>
  noonOf(date).toLocaleDateString(language === 'fr' ? 'fr-FR' : 'en-GB', { timeZone: 'UTC', dateStyle: 'medium' });

/**
 * Puts the business at the day [date], such as "2027-02-01", on its settings page, and waits until the page says that it is
 * there: the days on the way are gone through one by one, each with its jobs. From then on clock, invoiceNumber and
 * nameColumns take that day from [t]. The feature for it is on. A day that could not be finished fails the step.
 */
export async function chooseDay(person, t, date, { timeout = 300000 } = {}) {
  await person.step('puts the business at ' + date, async (app) => {
    await openSetting(app, t, t('workspaceSettingsTitle'));
    await app.tap(t('systemDatePageTitle'));
    await app.fill(t('systemDateNew'), typedDate(date));
    await app.tap(t('systemDateApply'));
    const [stop, stopEnd] = t('systemDateStopped').split(/\{\w+\}/).map((s) => s.trim());
    const [there] = t('systemDateBanner').split('{moment}'); // the banner on every page names the day in force
    for (const end = Date.now() + timeout; ; await app.sleep(500)) {
      const words = await app.words();
      const halted = words.find((line) => line.includes(stop) && line.includes(stopEnd));
      if (halted) throw new Error(halted);
      if (words.some((line) => line.includes(there + shownDay(date, t.language)))) break;
      if (Date.now() >= end) throw new Error('the business does not come to ' + date);
    }
    // the bar that asks to look again at what stood open; nothing did
    if (await app.has(t('systemDateLooked'))) await app.tap(t('systemDateLooked'));
  });
  t.day = date;
}

/** [date], such as "2026-12-22", as it is typed in a French business: the day first. */
export const typedDate = (date) => date.split('-').reverse().join('/');

/** Sets the open time picker to [minute] of the day; its words are Flutter's own, in the language of [t]. */
export async function pickTime(app, minute, t) {
  await app.tap(own(t, 'digits'));
  const hour = Math.floor(minute / 60);
  const twelve = await app.has('AM');
  await app.fill(own(t, 'hour'), String(twelve ? hour % 12 || 12 : hour));
  await app.fill(own(t, 'minute'), String(minute % 60).padStart(2, '0'));
  if (twelve) await app.tap(hour < 12 ? 'AM' : 'PM');
  await app.tap('OK');
}

/** The reference a bank takes along with the payment of invoice [number] (ISO 11649): "RF", two check digits, the number. */
export function reference(number) {
  const body = number.replaceAll('-', '');
  const digits = [...body + 'RF00'].map((c) => parseInt(c, 36)).join('');
  return 'RF' + String(98n - BigInt(digits) % 97n).padStart(2, '0') + body;
}

/**
 * The number of the invoice at place [nth] among those a new business issued this year: "INV-2026-0001". With the words
 * [t] of a journey whose business has a chosen day it is the year of that day.
 */
export const invoiceNumber = (nth, t) => 'INV-' + clock(undefined, t?.day).year + '-' + String(nth).padStart(4, '0');

/** Types the bank account of the business, called [name]. */
export async function typeBankAccount(app, t, name = 'Current account') {
  await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
  await app.tap(t('bankAccountsTitle'));
  await app.tap(t('bankAccountAdd'));
  await app.fill(t('bankAccountName'), name);
}

/** Adds the bank account of the business, which its statements are read into. */
export async function addBankAccount(person, t, name = 'Current account') {
  await person.step('adds the bank account', async (app) => {
    await typeBankAccount(app, t, name);
    await app.tap(own(t, 'save'));
    await app.see(name);
  });
}

/**
 * Hands over a bank statement, which comes as a spreadsheet, and says what its columns are. A line of [lines] is
 * {amount, text, date} of the day the business is at, or of its date; money that left the account has a minus.
 */
export async function nameColumns(app, t, lines) {
  await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
  const rows = lines.map(({ amount, text, date = clock(undefined, t.day).date }) => [date, amount, text].join(','));
  await app.upload(t('bankImportAction'), 'statement.csv', ['Date,Amount,Text', ...rows, ''].join('\n'));
  await app.tap(t('bankFormatCsv'));
  await app.tap(t('bankFormatRead'));
  await app.see(t('bankCsvTitle'));
  await app.choose(t('bankCsvDate'), 'Date');
  await app.choose(t('bankCsvAmount'), 'Amount');
  await app.choose(t('bankCsvRemittance'), 'Text');
}

/** Reads the bank statement of [lines] in. */
export async function readStatement(person, t, lines) {
  await person.step('reads the bank statement in', async (app) => {
    await nameColumns(app, t, lines);
    await app.tap(t('bankFormatRead'));
    await app.see(t('bankImported', { created: lines.length }).split(',')[0]); // "Imported: 4 new entries"
  });
}

/**
 * What [calls] asked of the server: how many they are, the seconds from the first one to the last answer, and what was
 * asked, the most often asked first.
 */
export function costOf(calls) {
  if (!calls.length) return { calls: 0, seconds: 0, asked: '' };
  const from = Math.min(...calls.map((c) => c.at));
  const to = Math.max(...calls.map((c) => c.at + c.ms));
  const times = new Map();
  for (const name of calls.map((c) => c.path.split('/').pop())) times.set(name, (times.get(name) ?? 0) + 1);
  const asked = [...times].sort(([a, n], [b, m]) => m - n || (a < b ? -1 : 1))
    .map(([name, n]) => (n > 1 ? n + ' ' : '') + name).join(', ');
  return { calls: calls.length, seconds: Math.round((to - from) / 100) / 10, asked };
}

/**
 * Opens the page with the figures of the business and tells what one visit costs. The page reads each figure once and
 * all its months in one call. It once read every month alone, made 214 calls and stood still after 29 seconds; from
 * [most] calls on it fails, which some more lists on the page do not reach and one call per month does.
 */
export async function visitOverview(person, t, { most = 100 } = {}) {
  const before = person.calls.length;
  // the step ends when no call is open any more, so what is counted is the whole visit
  await person.step('opens the Overview', async (app) => {
    await app.tap(t('overviewTitle'), { exact: true });
    await app.see(t('overviewAllIndicators'));
  });
  const { calls, seconds, asked } = costOf(person.calls.slice(before));
  console.log('     Overview: ' + calls + ' calls to the server, ' + seconds + ' s: ' + asked);
  await person.step('has its figures from a few calls', async () => {
    if (calls > 0 && calls < most) return;
    const cost = { expected: 'from 1 to ' + (most - 1) + ' calls', seen: calls + ' calls' };
    throw Object.assign(new Error('expected ' + cost.expected + ', seen ' + cost.seen), cost);
  });
}

/** Prepares the VAT return of this period and compares its two totals: [net] is what was sold before VAT, [vat] its VAT. */
export async function expectVatReturn(person, t, { net, vat }) {
  await person.step('prepares the VAT return', async (app) => {
    await open(app, [t('uxNavFinance')], t('vatDeclTitle'));
    await app.tap(t('vatDeclGenerate'));
    await app.see(fixedWords(t('vatDeclNetAmount')));
  });
  const [netLabel, vatLabel] = t('vatDeclTotalsLine').split(/\{\w+\}/).map((s) => s.trim()); // "Totals:" and "· VAT"
  await person.expectAmount(netLabel, net);
  await person.expectAmount(vatLabel, vat);
}
