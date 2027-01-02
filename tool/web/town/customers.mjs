// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the record of a customer needs before goods are sold to them: the app asks for the country, because it decides the VAT of goods.
import { open } from '../walk/ways.mjs';

/**
 * Writes the country of the business of [plan] into the record of the customer [name], once under [id] in the book, with the [city] and the
 * [postalCode] where the scenario has them. The caller answers for the country: a business of the same town, or somebody who comes to the counter.
 */
export async function giveCountry({ book, t }, owner, plan, { id, name, city, postalCode }) {
  await book.once('setup/' + plan.id + '/country/' + id, {
    look: async () => null, // the same country once more changes nothing
    act: () => owner.step('writes down the country of "' + name + '"', async (app) => {
      await open(app, [t('uxNavSales')], t('billingCustomersTitle'));
      await app.idle();
      if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), name); // a long list holds only the rows in view
      await app.tap(name);
      await app.idle();
      await app.tap(t('taskWizardEdit'));
      await app.sleep(1000);
      if (postalCode) await app.fill(t('personalInfoPostalCode'), postalCode);
      await app.fill(t('billingCustomerCity'), city ?? '');
      // from there, and picked from the list: while the page gives its words to a screen reader, an empty field for a country
      // loses the cursor when its list opens, so nothing can be typed into it
      await app.press('Tab');
      await app.tap(t(plan.country) + ' · ' + plan.country.slice(-2));
      await app.tap(t('commonSave'));
      await app.idle();
      return { country: plan.country };
    }),
  });
}
