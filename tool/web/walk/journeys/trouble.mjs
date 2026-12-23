// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server that is away and one that is slow, on purpose. A customer is typed in; the first attempt to save them is
// refused with 503, the second is answered after 30 seconds. Each time the page says so and keeps what was typed.
import { createBusiness, open, signIn, switchOn } from '../ways.mjs';

const SAVING = /\/rpc\/billing_customer_create_once$/;
const LATE = 30000;
// The app waits 20 seconds for any answer (NetTimeouts.request), so it gives this one up before it comes. The server has
// made the customer by then: saving again sends the same request once more, and the server answers with that customer.
const GIVES_UP = 20000;
const CUSTOMER = { billingCustomerCompany: 'Studio Lumen', billingCustomerStreet: '3 quai des Bateliers', billingCustomerCity: 'Strasbourg' };

/** Fails unless every field of the customer still holds what was typed into it. */
async function keeps(app, t) {
  for (const [field, value] of Object.entries(CUSTOMER)) {
    const seen = await app.typedIn(t(field));
    if (seen !== value) throw Object.assign(new Error('the field "' + t(field) + '" no longer holds what was typed'), { expected: value, seen });
  }
}

export default {
  name: 'trouble',
  people: ['seller'],
  async run({ seller, t }) {
    await signIn(seller, t);
    await createBusiness(seller, t, 'Atelier des Bateliers', { country: t('countryNameFR') });
    await switchOn(seller, t, ['featureBillingCustomersTitle']);
    await seller.step('types a customer', async (app) => {
      await open(app, [t('uxNavSales')], t('billingCustomersTitle'));
      await app.tap(t('billingCustomersAdd'));
      for (const [field, value] of Object.entries(CUSTOMER)) await app.fill(t(field), value);
    });
    await seller.step('is told that the customer was not saved, and keeps what was typed', async (app) => {
      const away = await seller.meet(SAVING, { status: 503 });
      await app.tap(t('commonSave'));
      await app.see(t('billingCustomerSaveFailed'));
      await keeps(app, t);
      await away.over();
    });
    await seller.step('sees that the page is still saving, is told that no answer came, and keeps what was typed', async (app) => {
      const slow = await seller.meet(SAVING, { late: LATE });
      const from = Date.now();
      await app.tap(t('commonSave'));
      await app.sleep(1000);
      // asked twice, soon and late: a page that gives up halfway has stopped by the second time
      for (const after of [2000, 12000]) {
        await app.sleep(Math.max(0, from + after - Date.now()));
        if (!await app.busy(t('commonCancel'))) throw new Error('the page does not show that it is still saving after ' + after / 1000 + ' s');
        await keeps(app, t);
      }
      await app.see(t('billingCustomerSaveFailed'), { timeout: GIVES_UP });
      if (Date.now() - from >= LATE) throw new Error('the page said so only when the answer had come');
      await keeps(app, t);
      await slow.over();
    });
    await seller.step('saves the customer when the server is well again', async (app) => {
      await app.tap(t('commonSave'));
      await app.see(t('billingCustomersAdd')); // the list: the form has closed
      await app.see(CUSTOMER.billingCustomerCompany);
    });
  },
};
