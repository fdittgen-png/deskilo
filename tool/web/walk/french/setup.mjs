// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French month: the business of docs/testing/FRENCH_MONTH.md is made on the screens and put at its first day. Every
// later piece of the month finds it as setUp leaves it.
import { chooseDay, createBusiness, open, registerForVat, signIn, switchOn } from '../ways.mjs';

export const BUSINESS = 'Atelier des Deux Rives';

/** Day [day] of the month, as chooseDay takes it: february(1) is "2027-02-01". */
export const february = (day) => '2027-02-' + String(day).padStart(2, '0');

// Made up: no business is at this address or has this number, whose check digits are right.
const ADDRESS = { vatId: 'FR53999999915', street: '3 quai des Tanneurs', postalCode: '69001', city: 'Lyon' };

/**
 * Refuses a walk on the real day [today], such as "2027-03-02", once the month has begun: a business made then is younger
 * than the days it is put at, and its figures would say nothing.
 */
export function refuseOnceBegun(today) {
  if (today > february(1)) throw new Error('the French month is February 2027 and can be walked until ' + february(1) + '; today is ' + today + ', so its days have to be moved to a later year first');
}

/**
 * Makes the business in the app, a coworking space with a room, switches on what the month needs, puts it at 1 February
 * and states its identity and its VAT number.
 */
export async function setUp(owner, t) {
  await signIn(owner, t);
  await createBusiness(owner, t, BUSINESS, {
    country: 'countryNameFR', kind: 'businessKindDescCoworking', plan: 'templateTinyName', notice: 'setupGoalReady',
  });
  // a coworking space begins with invoices without a month switched on
  await switchOn(owner, t, ['featureSystemDateTitle']);
  await chooseDay(owner, t, february(1));
  await registerForVat(owner, t, ADDRESS);
  await owner.step('states its legal form and its registration number, which its invoices and its accounting file need', async (app) => {
    await open(app, [t('uxNavFinance'), t('navLevelSetup')], t('legalIdentityTitle'));
    await app.fill(t('legalIdentityLegalIdNamed', { name: 'SIREN' }), ADDRESS.vatId.slice(4));
    await app.choose(t('invoiceLegalFormPick'), 'EI — Entreprise individuelle');
    await app.tap(t('commonSave'));
    await app.see(t('legalIdentitySaved'));
  });
}
