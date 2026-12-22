// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A workshop rents space out to another business: a parking place by the month and a room by the hour. Both come on one
// invoice, once.
import { fixedWords } from '../guard.mjs';
import {
  addCustomer, createBusiness, invoiceNumber, open, registerForVat, signIn, startOver, switchOn,
} from '../ways.mjs';

const TENANT = 'Atelier Plume';

// Every new business starts with this room. The parking place is a level of its own: an area for parking is drawn on
// the plan with the mouse held down, which the walk cannot do, and a level is priced and rented out the same way.
const PARKING = 'Parking place 12';
const ROOM = 'Ground floor › Main room';

// A rental price has 20 % VAT in it. The parking place: 1 month × 90.00 = 90.00, which is 75.00 + 15.00.
const PARKING_PRICE = '90.00';
const PARKING_RENT = 9000;
// The room: 2 hours × 24.00 = 48.00, which is 40.00 + 8.00.
const ROOM_PRICE = '24.00';
const ROOM_RENT = 4800;
// Together 90.00 + 48.00 = 138.00: 75.00 + 40.00 = 115.00 before VAT and 15.00 + 8.00 = 23.00 VAT.
const NET = 11500;
const VAT = 2300;
const INVOICE = 13800;

const RENTS_ROOM = 'chooses two hours in the room for the customer';
// What the invoices are to say of rent that is on no invoice yet: "Atelier Plume · 2 rentals · €138.00 incl. VAT".
const OPEN_RENT = '2 rentals';

/** Adds the parking place to the plan, which opens from the page where places are booked. */
async function addParking(owner, t) {
  await owner.step('adds the parking place to the plan', async (app) => {
    await app.tap(t('shellReserveButton'));
    await app.idle();
    await app.tap(t('editorOpenTooltip'));
    await app.tap(t('editorAddLevel'));
    await app.fill(t('editorLevelNameLabel'), PARKING);
    await app.tap(t('commonSave'));
    await app.see(PARKING);
  });
}

/** Gives [place] its one price: [price] for each [unit], VAT included. */
async function setPrice(owner, t, { place, unit, price }) {
  await owner.step('asks ' + price + ' per ' + unit + ' for "' + place + '"', async (app) => {
    await app.tap(place);
    await app.tap(t('spaceRentalAddLine'));
    await app.choose(t('standaloneInvoiceLineUnit'), unit); // a new line is by the day
    await app.fill(t('servicesPrice'), price);
    await app.tap(t('commonSave'));
    await app.see(t('spaceRentalFeesSaved'));
    await app.see(unit + ' ' + t('spaceRentalBandFrom', { from: 1 }) + ': €' + price); // "month from 1: €90.00 each"
  });
}

/**
 * Rents [place] to the customer for [count] times [unit] and compares the rent with [rent] before agreeing to it. The
 * start stays as offered, an hour from now, and the length is set in the form: so it works at any hour, past midnight
 * too. [words] name the step that asks the server for the price, which it does as soon as the form opens.
 */
async function rentOut(owner, t, { place, unit, count, rent, words }) {
  await owner.step(words, async (app) => {
    await app.choose(t('spaceRentalPlaceToRent'), place);
    await app.tap(t('spaceRentalRentOut'));
    await app.see(t('planUntilLabel')); // the sheet with the time is open
    await app.tap(t('planReserveButton'), { nth: -1 }); // the menu has a "Reserve" of its own, further up
    await app.see(t('spaceRentalTaskTitle', { place }));
    await app.idle(); // the customers are read meanwhile
    await app.choose(t('billingCustomersTitle'), TENANT);
    await app.choose(t('spaceRentalLength'), unit);
    await app.fill(t('spaceRentalLengthCount'), String(count));
    await app.see(count + ' × ' + unit);
  });
  await owner.expectAmount(fixedWords(t('spaceRentalCharged')), rent); // "Charged €90.00: 1 × month · €90.00"
  await owner.step('rents out "' + place + '"', async (app) => {
    await app.tap(t('spaceRentalRentOut'), { nth: -1 }); // the page behind the form has the same button
    await app.see(t('spaceRentalDone', { customer: TENANT }));
  });
}

/** Makes one invoice of all the rent the customer owes, and sees that none is left to invoice. */
async function invoiceRent(owner, t) {
  await startOver(owner, t); // the invoices may have been read before the rent was charged
  const invoices = (app) => open(app, [t('uxNavSales')], t('featureInvoicing'));
  await owner.step('finds the rent that is not invoiced yet', async (app) => {
    await invoices(app);
    await app.see(OPEN_RENT);
  });
  await owner.expectAmount(OPEN_RENT, INVOICE);
  await owner.step('makes one invoice of it', async (app) => {
    await app.tap(t('invoicingColInvoice'), { beside: OPEN_RENT });
    await app.see(t('standaloneInvoicePreviewNet'));
  });
  await owner.expectAmount(t('standaloneInvoicePreviewNet'), NET);
  await owner.expectAmount(t('standaloneInvoicePreviewTax'), VAT);
  await owner.step('issues the invoice of the rent', async (app) => {
    await app.tap(t('standaloneInvoiceIssue'));
    await app.see(invoiceNumber(1));
  });
  await owner.expectAmount(fixedWords(t('invoicePageOpenOf')), INVOICE);
  await owner.step('sees that no rent is left to invoice', async (app) => {
    await invoices(app);
    await app.see(TENANT);
    if ((await app.words()).some((line) => line.includes(OPEN_RENT))) throw new Error('the rent can be invoiced twice');
  });
}

export default {
  name: 'rent',
  people: ['owner'],
  // The price by the hour is not found for anybody who is signed in; by the month it is.
  expectedToFail: 5462,
  failsAt: RENTS_ROOM,
  async run({ owner, t }) {
    const month = t('spaceRentalUnitMonth');
    const hour = t('roomOfferUnitHour');
    await signIn(owner, t);
    await createBusiness(owner, t, 'Atelier Nord', { country: t('countryNameFR') });
    await switchOn(owner, t, ['featureBillingCustomersTitle', 'featureSpaceRentalTitle',
      'featureStandaloneInvoicingTitle', 'featureVatManagementTitle']);
    await registerForVat(owner, t);
    await addCustomer(owner, t, {
      name: TENANT, street: '5 rue de Rivoli', postalCode: '75004', city: 'Paris', vatId: 'FR96552100554',
    });
    await addParking(owner, t);
    await owner.step('opens the rental prices', async (app) => {
      await open(app, [t('uxNavSales'), t('navLevelSetup')], t('spaceRentalFeesTitle'));
      await app.see(PARKING);
    });
    await setPrice(owner, t, { place: PARKING, unit: month, price: PARKING_PRICE });
    await setPrice(owner, t, { place: ROOM, unit: hour, price: ROOM_PRICE });
    await owner.step('goes on to renting out', async (app) => {
      await app.tap(t('spaceRentalRentOut'));
      await app.see(t('spaceRentalPlaceToRent'));
    });
    await rentOut(owner, t, {
      place: PARKING, unit: month, count: 1, rent: PARKING_RENT,
      words: 'chooses a month on the parking place for the customer',
    });
    await rentOut(owner, t, { place: ROOM, unit: hour, count: 2, rent: ROOM_RENT, words: RENTS_ROOM });
    await invoiceRent(owner, t);
  },
};
