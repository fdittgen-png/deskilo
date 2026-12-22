// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new person signs in, accepts the privacy notice, creates a business and sees its overview.
export default {
  name: 'start',
  people: ['owner'],
  async run({ owner, t }) {
    const business = 'Atelier Nord';
    await owner.step('signs in', async (app) => {
      await app.see(t('authEmailLabel'));
      await app.fill(t('authEmailLabel'), owner.email);
      await app.fill(t('authPasswordLabel'), owner.password);
      await app.tap(t('authSignInButton'));
      await app.see(t('consentAccept'));
    });
    await owner.step('accepts the privacy notice', async (app) => {
      await app.tap(t('consentCheckbox'));
      await app.tap(t('consentAccept'));
      await app.see(t('meNoSpaceTitle'));
    });
    await owner.step('creates a business', async (app) => {
      await app.tap(t('meCreateSpace'));
      await app.see(t('onboardingTitle'));
      await app.fill(t('workspaceNameLabel'), business);
      await app.tap(t('onboardingUseSuggested'));
      await app.see(t('onboardingConfirmIntro'));
      await app.tap(t('onboardingCreateButton'));
      await app.see(business, { timeout: 40000 });
    });
    // A new business opens on its status: what is set up and what comes next.
    await owner.step('sees its overview', async (app) => {
      await app.see(t('setupOverviewTitle'));
      await app.see(business);
    });
  },
};
