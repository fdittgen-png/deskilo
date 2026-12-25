// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server that is away and one that is slow, on purpose. A customer is typed in; the first attempt to save them is
// refused with 503: the page says so and keeps what was typed. The second is answered after 30 seconds: until then the
// page shows that it is saving and keeps what was typed, then the customer is in the list.
import { createBusiness, open, signIn } from '../ways.mjs';

const SAVING = /\/rpc\/billing_customer_create_once$/;
const LATE = 30000;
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
    await createBusiness(seller, t, 'Atelier des Bateliers', { country: 'countryNameFR', kind: 'businessKindDescService' });
    // With the service business came its customers.
    await seller.step('types a customer', async (app) => {
      await open(app, [t('uxNavSales')], t('billingCustomersTitle'));
      await app.tap(t('billingCustomersAdd'));
      for (const [field, value] of Object.entries(CUSTOMER)) await app.fill(t(field), value);
    });
    await seller.step('is told that it is not known whether the customer was saved, and keeps what was typed', async (app) => {
      const away = await seller.meet(SAVING, { status: 503 });
      await app.tap(t('commonSave'));
      await app.see(t('failureServerNoAnswer'));
      await keeps(app, t);
      await away.over();
    });
    await seller.step('sees that the page is still saving, keeps what was typed, and finds the customer once the answer is there', async (app) => {
      const slow = await seller.meet(SAVING, { late: LATE });
      const from = Date.now();
      await app.tap(t('commonSave'));
      await app.sleep(1000);
      // asked soon and late: a page that gives up halfway has stopped by the last time
      for (const after of [2000, 12000, 24000]) {
        await app.sleep(Math.max(0, from + after - Date.now()));
        if (!await app.busy(t('commonCancel'))) throw new Error('the page does not show that it is still saving after ' + after / 1000 + ' s');
        await keeps(app, t);
      }
      await app.see(t('billingCustomersAdd'), { timeout: LATE }); // the list: the form has closed
      await app.see(CUSTOMER.billingCustomerCompany);
      await slow.over();
    });
  },
};
