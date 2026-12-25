// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two accounts in one business, each on a page of its own. The partner joins with a code, records a payment and stays
// on the page of requests; the owner stands on the same page, sees the request arrive and accepts it; the partner sees
// that, and what was paid counts. Where the server sends live updates, nobody loads a page again to see it.
import { createBusiness, open, signIn, startOver } from '../ways.mjs';

const BUSINESS = 'Atelier Commun';

// One payment of 250.00. It carries no VAT and nothing else is recorded, so every page has to say this same figure.
const PAID = '250.00';
const PAID_CENTS = 25000;
// The app names the credit by this note, and only once the payment counts: the request itself does not show it.
const NOTE = 'Transfer for the first month';

// How long what one person does may take to reach the page of the other.
const ARRIVES = { timeout: 30000 };

/** The name the app gives a person who has stated none: their address up to the "@". */
const nameOf = (person) => person.email.split('@')[0];

/** What the page of requests says of the payment of [person], up to its amount. */
const paymentOf = (person, t) => t('eventPaymentSubmitted', { actor: nameOf(person), amount: '' }).trim();

/** Waits until the page no longer says [words]. */
async function gone(app, words, { timeout = 20000 } = {}) {
  const end = Date.now() + timeout;
  while (await app.see(words, { timeout: 0 }).then(() => true, () => false)) {
    if (Date.now() >= end) throw new Error('the page still says "' + words + '"');
    await app.sleep(250);
  }
}

/** Opens the page of requests from the bar at the top, whose button also counts what is new: "Events — 0 new …". */
async function openRequests(person, t) {
  await person.step('opens the page of requests', async (app) => {
    await app.tap(t('titleDashDetail', { first: t('tabEvents'), second: '' }).trim());
    await app.see(t('inboxMessengerDoor')); // only this page has the door to the messenger
  });
}

/**
 * Lets [person], who stands on the page of requests, hear of what the other one just did. With live updates that takes
 * nothing: the next step waits for it on the untouched page. Without them the page has to be loaded again.
 */
async function hears(person, live, t) {
  if (live) return;
  await startOver(person, t);
  await openRequests(person, t);
}

/** Opens the person's own payments, where only what counts is listed. */
async function openPayments(app, t) {
  await app.tap(t('tabMoney'));
  await app.idle();
  await app.tap(t('invoicePdfPayments'));
  await app.see(t('moneyRecordPayment'));
}

/**
 * Gives the administrators what the partner needs: the requests, the calendar they stand in, and the own account. A new
 * business gives them none of these. The finances and the members they do have, until the first right is ticked here;
 * then only what is ticked counts (#5490), so these are asked for as well. Without the members a request says how many
 * people it waits for, but not who they are.
 */
async function equipAdministrators(owner, t) {
  await owner.step('opens the rights of the administrators', async (app) => {
    await open(app, [t('uxNavPeople'), t('navLevelSetup')], t('rolesTitle'));
    await app.tap(t('roleAdmin'));
    // The page opens on the owner, who has every right: a box ticked there would prove nothing.
    await gone(app, t('rolesYourRole'));
  });
  for (const right of ['permUseMessages', 'permViewCalendar', 'permViewMyMoney', 'permViewFinances',
    'permViewDirectory']) {
    await owner.step('gives them "' + t(right) + '"', (app) => app.set(t(right), true));
  }
}

/** Makes an invitation for one administrator and answers its code. */
async function inviteAdministrator(owner, t) {
  return owner.step('invites an administrator', async (app) => {
    await app.tap(t('settingsTitle'));
    await app.idle();
    if (await app.has(t('uxSettingsSpace'))) await app.tap(t('uxSettingsSpace'));
    await app.tap(t('workspaceCodeTitle'));
    await app.idle();
    await app.tap(t('inviteRoleAdmin'));
    // Until this is said the page shows the code for members, which looks the same.
    await app.see(t('inviteAdminExplainer'));
    await app.idle();
    const words = (await app.words()).join('\n');
    // The name of the picture holds the whole link and says whom the code is for; the code alone also stands beside it.
    const code = /role=admin&code=([A-HJ-NP-Z2-9]{10})\b/.exec(words) ?? /\b([A-HJ-NP-Z2-9]{10})\b/.exec(words);
    if (!code) throw new Error('the page shows no code of ten letters and digits');
    return code[1];
  });
}

/** Joins the business with [code]; that alone lets nobody in. */
async function join(partner, t, code) {
  const typeCode = async (app) => {
    await app.tap(t('meInvitationTitle'));
    await app.fill(t('workspaceInviteCodeLabel'), code);
  };
  await partner.measure('Join with a code', { fill: typeCode, button: t('invitationReviewButton') });
  await partner.step('types the code', async (app) => {
    await typeCode(app);
    await app.tap(t('invitationReviewButton'));
    await app.see(t('invitationReviewTitle'));
    await app.see(BUSINESS);
    await app.see(t('invitationRoleAdmin'));
  });
  await partner.step('joins and waits to be let in', async (app) => {
    await app.tap(t('invitationJoinButton'));
    await app.see(t('pendingApprovalTitle'));
  });
}

/** Accepts the one request that waits, and sees that none is left. */
async function accept(owner, t) {
  await owner.step('accepts it', async (app) => {
    await app.tap(t('eventAccept'));
    await app.see(t('eventDecidedAccepted', { what: '' }).trim());
  });
  await seesNothingWaiting(owner, t);
}

/** Sees that no request waits for this person's decision. */
async function seesNothingWaiting(person, t) {
  await person.step('sees that nothing waits for a decision', async (app) => {
    await app.see(t('inboxMessengerDoor')); // still on the page of requests, which would say so
    await gone(app, t('eventsPendingHeader'));
  });
}

/** Records the payment, which counts only when somebody else has accepted it. */
async function recordPayment(partner, t) {
  const typePayment = async (app) => {
    await openPayments(app, t);
    await app.tap(t('moneyRecordPayment'));
    await app.fill(t('moneyAmountLabel'), PAID);
    await app.fill(t('moneyNoteLabel'), NOTE);
  };
  await partner.measure('Payment', { fill: typePayment, button: t('moneySubmitPayment') });
  await partner.step('records a payment', async (app) => {
    await typePayment(app);
    await app.tap(t('moneySubmitPayment'));
    await app.see(t('moneyPaymentPending'));
  });
  await partner.step('sees that the payment does not count yet', async (app) => {
    await app.see(t('moneyRecordPayment'));
    await gone(app, NOTE);
  });
}

export default {
  name: 'approve',
  people: ['owner', 'partner'],
  async run({ owner, partner, live, t }) {
    await signIn(owner, t);
    // With the coworking space came everything these two use; nothing is left to switch on.
    await createBusiness(owner, t, BUSINESS, {
      country: 'countryNameFR', kind: 'businessKindDescCoworking', plan: 'onboardingStartEmpty',
    });
    await signIn(partner, t);
    await equipAdministrators(owner, t);
    const code = await inviteAdministrator(owner, t);

    await openRequests(owner, t);
    await seesNothingWaiting(owner, t);
    await join(partner, t, code);
    await hears(owner, live, t);
    await owner.step('sees that somebody wants to join', (app) => app.see(t('eventsPendingHeader'), ARRIVES));
    await accept(owner, t);
    // The waiting page may leave by itself once the person is let in, or not: loading it again is the same either way.
    await startOver(partner, t);
    partner.place = 'business';

    // From here on the owner stands on the page of requests and, with live updates, touches nothing until one arrives.
    await recordPayment(partner, t);
    await openRequests(partner, t);
    // What waits for somebody else stands folded on that page.
    await partner.step('unfolds what waits for others', (app) => app.tap(t('eventsWaitingForOthers', { count: 1 })));
    await partner.expectAmount(paymentOf(partner, t), PAID_CENTS);
    const waiting = t('decideWaitingFor', { who: nameOf(owner) });
    await partner.step('sees whom the payment waits for', (app) => app.see(waiting));

    await hears(owner, live, t);
    await owner.step('sees the payment arrive', async (app) => {
      await app.see(paymentOf(partner, t), ARRIVES);
      await app.see(t('eventsPendingHeader'));
    });
    await owner.expectAmount(paymentOf(partner, t), PAID_CENTS);
    await accept(owner, t);

    await hears(partner, live, t);
    // The owner's name also stands at the joining, decided earlier, so what proves the decision is that nobody is
    // waited for any more.
    await partner.step('sees that the payment waits for nobody any more', async (app) => {
      await app.see(paymentOf(partner, t));
      await gone(app, waiting, ARRIVES);
    });
    await partner.expectAmount(paymentOf(partner, t), PAID_CENTS);
    // With live updates this page was read before the owner accepted, and nobody loaded it again since.
    await partner.step('opens the own payments', (app) => openPayments(app, t));
    await partner.expectAmount(NOTE, PAID_CENTS);
  },
};
