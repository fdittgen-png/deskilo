// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A workshop rents space out to another business: a parking place by the month and a room by the hour. Both come on one
// invoice, once.
import { fixedWords } from '../guard.mjs';
import {
  addCustomer, clock, createBusiness, invoiceNumber, open, pickTime, registerForVat, signIn, startOver, switchOn, typedDate,
} from '../ways.mjs';

const TENANT = 'Atelier Plume';

// The plan "A tiny space" has this room. The parking place is a level of its own: an area for parking is drawn on
// the plan with the mouse held down, which the walk cannot do, and a level is priced and rented out the same way.
const PARKING = 'Parking place 12';
const ROOM = 'Ground floor › Main room';

// A rental price has 20 % VAT in it. The parking place: 1 month × 90.00 = 90.00, which is 75.00 + 15.00.
const PARKING_PRICE = '90.00';
const PARKING_RENT = 9000;
const PARKING_NET = 7500;
// The room: 2 hours × 24.00 = 48.00, which is 40.00 + 8.00.
const ROOM_PRICE = '24.00';
const ROOM_RENT = 4800;
const ROOM_NET = 4000;
// Together 90.00 + 48.00 = 138.00: 75.00 + 40.00 = 115.00 before VAT and 15.00 + 8.00 = 23.00 VAT.
const NET = 11500;
const VAT = 2300;
const INVOICE = 13800;

// What the invoices are to say of rent that is on no invoice yet: "Atelier Plume · 2 rentals · €138.00 incl. VAT".
const OPEN_RENT = '2 rentals';

/** Adds the parking place to the plan, which opens from the page where places are booked. */
async function addParking(owner, t) {
  const nameLevel = async (app) => {
    await app.tap(t('shellReserveButton'));
    await app.idle();
    await app.tap(t('editorOpenTooltip'));
    await app.tap(t('editorAddLevel'));
    await app.fill(t('editorLevelNameLabel'), PARKING);
  };
  await owner.measure('New level', { fill: nameLevel, button: t('commonSave') });
  await owner.step('adds the parking place to the plan', async (app) => {
    await nameLevel(app);
    await app.tap(t('commonSave'));
    await app.see(PARKING);
  });
}

/** Opens the page of rooms and rentals: the button to rent out, the rentals to come and the places with their prices. */
async function openRentals(app, t) {
  await open(app, [t('uxNavSales'), t('navLevelSetup')], t('spaceRentalPageTitle'));
  await app.see(PARKING); // the places come last on it
}

/** Types the one price of [place] on that page: [price] for each [unit], VAT included. */
async function typePrice(app, t, { place, unit, price }) {
  await app.tap(place);
  await app.tap(t('spaceRentalAddLine'));
  await app.choose(t('standaloneInvoiceLineUnit'), unit); // a new line is by the day
  await app.fill(t('servicesPrice'), price);
}

/** Gives [place] its price. */
async function setPrice(owner, t, { place, unit, price }) {
  await owner.step('asks ' + price + ' per ' + unit + ' for "' + place + '"', async (app) => {
    await typePrice(app, t, { place, unit, price });
    await app.tap(t('commonSave'));
    await app.see(t('spaceRentalFeesSaved'));
    await app.see(unit + ' ' + t('spaceRentalBandFrom', { from: 1 }) + ': €' + price); // "month from 1: €90.00 each"
  });
}

/**
 * Fills in, from the page of rooms and rentals, that the customer rents [place] for [count] times [unit]. [entry] is its
 * line in the form's list, which stands under the name of its floor. It starts with the hour that runs now: the form
 * offers the next one, which is tomorrow's late in the evening, and rent is invoiced from its first day on. The end is a
 * length, so it may lie past midnight.
 */
async function typeRental(app, t, { place, entry, unit, count }) {
  const now = clock();
  await app.tap(t('spaceRentalRentOut'));
  await app.see(t('spaceRentalPriceWaits'));
  await app.idle(); // the customers are read meanwhile
  await app.choose(t('invoicingColCustomer'), TENANT);
  await app.tap(t('spaceRentalPlaceToRent'));
  await app.see(t('placeSearch')); // the list has opened under the field
  await app.tap(entry, { exact: true }); // the page beside the form names the same place, with its floor before it
  await app.see(t('spaceRentalTaskTitle', { place }));
  await app.fill(t('appointmentDay'), typedDate(now.date));
  await app.tap(t('labelWithValue', { label: t('planFromLabel'), value: '' }).trim()); // "From: 3:00 PM"
  await pickTime(app, now.minute - now.minute % 60);
  await app.choose(t('spaceRentalLength'), unit);
  await app.fill(t('spaceRentalLengthCount'), String(count));
}

/**
 * Rents [place] out as typeRental types it, at [price], and compares the rent and what it is before VAT with [rent] and
 * [net] before agreeing to it.
 */
async function rentOut(owner, t, { place, entry, unit, count, price, rent, net }) {
  const counted = count + ' × ' + unit + ' · €' + price;
  await owner.step('chooses ' + count + ' × ' + unit + ' on "' + place + '" for the customer', async (app) => {
    await typeRental(app, t, { place, entry, unit, count });
    await app.see(counted);
  });
  // "2 × hour · €24.00 = €48.00 incl. VAT 20% (net €40.00)"
  await owner.expectAmount(counted + ' =', rent);
  await owner.expectAmount(t('spaceRentalAmountVat').split('{rate}')[1].split('{net}')[0].trim(), net);
  await owner.step('rents out "' + place + '"', async (app) => {
    await app.tap(t('spaceRentalRentOut'), { nth: -1 }); // the page beside the form has the same button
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
  async run({ owner, t }) {
    const month = t('spaceRentalUnitMonth');
    const hour = t('roomOfferUnitHour');
    await signIn(owner, t);
    await createBusiness(owner, t, 'Atelier Nord', {
      country: 'countryNameFR', kind: 'businessKindDescCoworking', plan: 'templateTinyName',
      notice: 'setupGoalReady', // the plan has places to book
    });
    // With the coworking space came customers, their invoices and VAT.
    await switchOn(owner, t, ['featureSpaceRentalTitle']);
    await registerForVat(owner, t);
    await addCustomer(owner, t, {
      name: TENANT, street: '5 rue de Rivoli', postalCode: '75004', city: 'Paris', vatId: 'FR96552100554',
    });
    await addParking(owner, t);
    const parking = { place: PARKING, unit: month, price: PARKING_PRICE };
    await owner.measure('Rental price', {
      fill: async (app) => { await openRentals(app, t); await typePrice(app, t, parking); }, button: t('commonSave'),
    });
    await owner.step('opens the page of rooms and rentals', (app) => openRentals(app, t));
    await setPrice(owner, t, parking);
    await setPrice(owner, t, { place: ROOM, unit: hour, price: ROOM_PRICE });
    const rental = { place: PARKING, entry: t('spaceRentalWholeFloor'), unit: month, count: 1 };
    await owner.measure('Rental', {
      fill: async (app) => { await openRentals(app, t); await typeRental(app, t, rental); },
      button: t('spaceRentalRentOut'), nth: -1,
    });
    await rentOut(owner, t, { ...rental, price: PARKING_PRICE, rent: PARKING_RENT, net: PARKING_NET });
    await rentOut(owner, t, {
      place: ROOM, entry: ROOM.split(' › ')[1], unit: hour, count: 2, price: ROOM_PRICE, rent: ROOM_RENT, net: ROOM_NET,
    });
    await invoiceRent(owner, t);
  },
};
