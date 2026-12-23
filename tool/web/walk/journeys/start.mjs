// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new person signs in, accepts the privacy notice, creates a business and sees its overview.
import { createBusiness, nameBusiness, nameCountry, signIn, typeLogin } from '../ways.mjs';

export default {
  name: 'start',
  people: ['owner'],
  async run({ owner, t }) {
    const business = 'Atelier Nord';
    await owner.measure('Sign in', { fill: (app) => typeLogin(app, t, owner), button: t('authSignInButton') });
    await signIn(owner, t);
    await owner.measure('New business, its name', {
      fill: (app) => nameBusiness(app, t, business), button: t('onboardingUseSuggested'),
    });
    await owner.measure('New business, its country', {
      fill: async (app) => { await nameBusiness(app, t, business); await nameCountry(app, t, t('countryNameFR')); },
      button: t('wizardNext'),
    });
    await createBusiness(owner, t, business);
    // A new business opens on its status: what is set up and what comes next.
    await owner.step('sees its overview', async (app) => {
      await app.see(t('setupOverviewTitle'));
      await app.see(business);
    });
  },
};
