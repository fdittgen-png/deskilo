// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new person signs in, accepts the privacy notice, creates a business and follows its setup guide to the first class
// they can offer. It is a studio that also books places, because that one passes through every screen of the creation.
import { checkBusiness, createBusiness, describeBusiness, SAVE, signIn, typeLogin } from '../ways.mjs';

const CLASS = 'Yin yoga';
const TEACHER = 'Mila Soler';

/** Opens the page of the step that the guide shows beside its list; the step is done on that page. */
async function openStep(owner, t, title) {
  await owner.step('opens the next step of the guide', async (app) => {
    await app.see(title);
    await app.tap(t('setupStepOpenScreen'));
    await app.idle();
  });
}

/** Comes back to the guide by the bar at the foot of the page and finds [done] of its two steps done. */
async function backToGuide(owner, t, done) {
  await owner.step('comes back to the guide', async (app) => {
    await app.tap(t('setupGuideReturn'));
    await app.idle();
    await app.see(t('setupFirstGoalCount', { done, total: 2 }));
  });
}

export default {
  name: 'start',
  people: ['owner'],
  async run({ owner, t }) {
    const business = 'Atelier Nord';
    await owner.measure('Sign in', { fill: (app) => typeLogin(app, t, owner), button: t('authSignInButton') });
    await signIn(owner, t);
    const studio = {
      country: 'countryNameFR', kind: 'businessKindDescStudio', answers: { 'setupQuestionBooksPlaces': true },
      plan: 'templateTinyName', notice: 'configurationStillToDo', // a class is still missing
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
    // A new business opens on its guide: the first goal, how far it is, and the step to do now.
    await owner.step('sees the first goal of the business', async (app) => {
      await app.see(t('setupGuideTitle'));
      await app.see(t('setupGoalNameClass'));
      await app.see(t('setupFirstGoalCount', { done: 0, total: 2 }));
      await app.see(business);
    });
    await owner.task('I give yoga classes.', async () => {
      await openStep(owner, t, t('setupStepTitleSessionServices'));
      await owner.step('offers "' + CLASS + '" as a class', async (app) => {
        await app.tap(t('servicesNew'));
        await app.fill(t('servicesName'), CLASS);
        await app.choose(t('servicesOfferedAs'), t('servicesOfferedClass'));
        await app.fill(t('servicesPrice'), '20.00');
        await app.fill(t('servicesDuration'), '60');
        await app.fill(t('servicesUsualCapacity'), '12');
        await app.tap(t('commonSave'));
        await app.see(CLASS);
      });
      await backToGuide(owner, t, 1);
    });
    // The timetable waits for whoever gives the classes, so the guide asks for them first and says what for.
    await owner.task('Mila teaches them.', async () => {
      await openStep(owner, t, t('setupStepNeededFor', { step: t('setupStepTitleSessionTimetable') }));
      await owner.step('adds the teacher "' + TEACHER + '"', async (app) => {
        await app.tap(t('sessionPractitionerAdd'));
        await app.fill(t('sessionPractitionerName'), TEACHER);
        await app.tap(CLASS);
        await app.tap(SAVE);
        await app.see(TEACHER);
      });
      await backToGuide(owner, t, 1);
    });
  },
};
