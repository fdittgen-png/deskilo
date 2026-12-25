// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new person signs in, accepts the privacy notice, creates a business and sees its overview. It is a studio that also
// books places, because that one passes through every screen of the creation.
import { checkBusiness, createBusiness, describeBusiness, signIn, typeLogin } from '../ways.mjs';

export default {
  name: 'start',
  people: ['owner'],
  async run({ owner, t }) {
    const business = 'Atelier Nord';
    await owner.measure('Sign in', { fill: (app) => typeLogin(app, t, owner), button: t('authSignInButton') });
    await signIn(owner, t);
    const studio = {
      country: 'countryNameFR', kind: 'businessKindDescStudio', answers: { 'setupQuestionBooksPlaces': true },
      plan: 'templateTinyName',
    };
    const { country, kind, answers } = studio;
    for (const [screen, says] of [
      ['its name', {}], ['its country', { country }], ['what it does', { country, kind }],
      ['how it works', { country, kind, answers }], ['its plan', studio],
    ]) {
      await owner.measure('New business, ' + screen, {
        fill: (app) => describeBusiness(app, t, business, says), button: t('wizardNext'),
      });
    }
    await owner.measure('New business, the check', {
      fill: async (app) => { await describeBusiness(app, t, business, studio); await checkBusiness(app, t); },
      button: t('onboardingCreateButton'),
    });
    await createBusiness(owner, t, business, studio);
    // A new business opens on its status: what is set up and what comes next.
    await owner.step('sees its overview', async (app) => {
      await app.see(t('setupOverviewTitle'));
      await app.see(business);
    });
  },
};
