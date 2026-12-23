// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new person signs in, accepts the privacy notice, creates a business and sees its overview.
import { createBusiness, signIn } from '../ways.mjs';

export default {
  name: 'start',
  people: ['owner'],
  async run({ owner, t }) {
    const business = 'Atelier Nord';
    await signIn(owner, t);
    await createBusiness(owner, t, business);
    // A new business opens on its status: what is set up and what comes next.
    await owner.step('sees its overview', async (app) => {
      await app.see(t('setupOverviewTitle'));
      await app.see(business);
    });
  },
};
