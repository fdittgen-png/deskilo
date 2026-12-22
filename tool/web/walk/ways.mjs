// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ways through the app that several journeys take: signing in, creating a business, the menu, switching a feature on,
// and what a French business sets up before its first invoice.

// Words the app takes from Flutter itself; they are not in its own file of words.
export const SAVE = 'Save';
export const MORE = 'More';

/** A new person signs in and accepts the privacy notice. */
export async function signIn(person, t) {
  await person.step('signs in', async (app) => {
    await app.see(t('authEmailLabel'));
    await app.fill(t('authEmailLabel'), person.email);
    await app.fill(t('authPasswordLabel'), person.password);
    await app.tap(t('authSignInButton'));
    await app.see(t('consentAccept'));
  });
  await person.step('accepts the privacy notice', async (app) => {
    await app.tap(t('consentCheckbox'));
    await app.tap(t('consentAccept'));
    await app.see(t('meNoSpaceTitle'));
  });
}

/**
 * Creates [business] with what the app suggests, or in [country], a name as the app writes it. The app suggests the
 * country of the browser, which is the United States here.
 */
export async function createBusiness(person, t, business, { country } = {}) {
  await person.step('creates a business', async (app) => {
    await app.tap(t('meCreateSpace'));
    await app.see(t('onboardingTitle'));
    await app.fill(t('workspaceNameLabel'), business);
    if (country) {
      await app.tap(t('wizardNext'));
      await app.fill(t('workspaceCountryLabel'), country);
      // the field takes the typed name as it is; the currency and the time zone follow it
      await app.idle();
      await app.tap(t('wizardNext'));
      await app.see(t('onboardingStartFrom'));
      await app.idle();
      await app.tap(t('wizardNext'));
    } else {
      await app.tap(t('onboardingUseSuggested'));
    }
    await app.see(t('onboardingConfirmIntro'));
    await app.tap(t('onboardingCreateButton'));
    await app.see(business, { timeout: 40000 });
  });
}

/**
 * Opens a page from the menu at the left, in [group] or in its [fold]. The menu does not say which groups stand open:
 * the group of the page one is on does, and a tap folds it. So it is tapped until the page is there.
 */
export async function open(app, [group, fold], page) {
  await app.idle();
  for (let i = 0; i < 3 && !await app.has(page); i++) {
    if (fold && (i > 0 || await app.has(fold, { below: group }))) {
      await app.tap(fold, { below: group, timeout: 5000 }).catch(() => {}); // the group is folded
      await app.idle();
      if (await app.has(page)) break;
    }
    await app.tap(group);
    await app.idle();
  }
  await app.tap(page);
  await app.idle();
}

/**
 * Loads the page again and goes back into the business. A page hears of what was made on another one by a live update,
 * and the local server sends none, so it would go on without it. The app starts over at the person's own page.
 */
export async function startOver(person, t) {
  await person.step('loads the page again and enters the business', async (app) => {
    await app.reload();
    await app.tap(t('meTestBusiness')); // each of these businesses is one for practice
    await app.see(t('uxNavSales'));
  });
}

/** Opens [page] from the settings of the business. */
async function openSetting(app, t, page) {
  await app.tap(t('settingsTitle'));
  await app.idle();
  if (await app.has(t('uxSettingsSpace'))) await app.tap(t('uxSettingsSpace'));
  await app.tap(page);
  await app.idle();
}

/** Switches features on, each by the key of its name; what a feature needs is switched on with it. */
export async function switchOn(person, t, titles) {
  for (const title of titles.map((key) => t(key))) {
    await person.step('switches on "' + title + '"', async (app) => {
      // the page is opened anew each time: the filter is named only by its hint, and has no name once it is filled
      await openSetting(app, t, t('featuresTitle'));
      await app.fill(t('recordsFilter'), title);
      await app.tap(t('recordsMoreActions'), { beside: title });
      await app.tap(t('processSwitchOn'));
      await app.see(t('featureOptInTitle')); // these features are not marked stable, so the app asks
      await app.tap(t('featureOptInConfirm'));
    });
  }
}

/** Says that the business is a studio, and accepts its classes and passes, which are not marked stable. */
export async function becomeStudio(person, t) {
  await person.step('says that the business is a studio', async (app) => {
    await openSetting(app, t, t('workspaceSettingsTitle'));
    await app.tap(t('settingLabelBusinessKind'));
    await app.tap(t('businessKindDescStudio')); // the name "Studio" stands there twice, its description once
    for (const feature of ['featureSessionsTitle', 'featureSessionPassesTitle']) {
      await app.tap(t('featureOptInStage', { feature: t(feature), stage: '' }).trim());
    }
    await app.tap(t('commonSave'));
  });
}

/** The legal identity and the VAT rates of a French business: without them it issues no invoice with VAT. */
export async function registerForVat(person, t) {
  const money = [t('uxNavFinance'), t('navLevelSetup')];
  await person.step('states its legal identity', async (app) => {
    await open(app, money, t('legalIdentityTitle'));
    await app.choose(t('legalIdentityRegime'), t('legalIdentityRegimeVatRegistered'));
    await app.fill(t('legalIdentityVatId'), 'FR44732829320'); // 44 is the check of this number: (12 + 3 × (n mod 97)) mod 97
    await app.fill(t('siteStreet'), '12 rue des Ateliers');
    await app.fill(t('legalIdentityPostalCode'), '67000');
    await app.fill(t('legalIdentityCity'), 'Strasbourg');
    await app.tap(t('commonSave'));
    await app.see(t('legalIdentitySaved'));
  });
  // Standard 20 % comes first and so is the rate of a line that names none.
  await person.step('takes the usual VAT rates', async (app) => {
    await open(app, money, t('vatTitle'));
    await app.tap(t('vatSeed'));
    await app.tap(t('commonSave'));
    await app.see(t('vatSaved'));
  });
}
