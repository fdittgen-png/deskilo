// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the members of a business pay for its places. "rules" of its outfit in the plan say the fee of each band, and
// "shares" the share of each person by their ID; the app gives whoever joins the whole month otherwise:
//
//   {"rules": {"feeBands": [{"from": 25, "to": 50, "fee": "115"}]}, "shares": {"P004": 100, "P005": 0}}
import { openSetting, SAVE } from '../walk/ways.mjs';
import { personIn } from './people.mjs';

/** How the page writes the band from [from] to [to] percent, read out of [words], or undefined when it has none. */
export const bandIn = (words, from, to) => words.map((line) => new RegExp('(?<!\\d)' + from + '\\s?%\\D+?' + to + '\\s?%').exec(line)?.[0]).find(Boolean);

/** The line of [words] that is the choice of [share] percent and nothing else, or undefined. */
export const shareIn = (words, share) => words.find((line) => new RegExp('^([a-z]+: )?' + share + '\\s?%$').test(line));

/** The words of a line of the page without the kind of control in front, by which it is pressed. */
const said = (line) => line.replace(/^[a-z]+: /, '');

/** Gives each band of [bands] its fee, through [person], who owns the business [id] and stands in it. */
export async function setBands({ book, t }, person, id, bands) {
  await book.once(id + '/fee bands', {
    look: async () => null, // the same fees typed twice change nothing
    act: () => person.step('sets the fee of ' + bands.length + ' bands', async (app) => {
      await openSetting(app, t, t('billingTitle'));
      for (const { from, to, fee } of bands) {
        const band = bandIn(await app.words(), from, to);
        if (!band) throw new Error('the page has no band from ' + from + ' to ' + to + ' %');
        await app.tap(band, { exact: true }); // the button for more actions says it among other words
        await app.fill(t('billingBandFee'), fee);
        await app.tap(t('billingBandApply'));
        await app.idle();
      }
      await app.tap(SAVE);
      await app.see(t('billingSaved'));
    }),
  });
}

/** The share of the person [who] in the business of [plan], or undefined when the plan says nothing of them. */
export const shareOf = (plan, who) => (who ? plan.outfit?.shares?.[who.id] : undefined);

/** Whether the plan has a share for whoever joins with [line]. */
export const joinsWithShare = ({ file }, { line, plan }) =>
  !!plan.outfit?.shares && shareOf(plan, personIn(file, plan.id, line.party)) !== undefined;

/** Has [owner] give the member [who] the share of the plan, as the step [id]. [manage] opens what may be done for them. */
export async function setShare({ book, t }, owner, plan, who, id, manage) {
  const share = shareOf(plan, who);
  if (share === undefined) return;
  await book.once(id, {
    look: async () => null, // the same share chosen twice changes nothing
    act: () => owner.step('gives "' + who.name + '" a share of ' + share + ' %', async (app) => {
      await manage(app, t, who.name);
      await app.tap(t('memberSubscriptionLabel'));
      await app.see(t('memberSubscriptionCustom'));
      if (share === 0) {
        await app.tap(t('memberNoSubscription'), { exact: true });
      } else {
        const choice = shareIn(await app.words(), share);
        if (choice) {
          await app.tap(said(choice), { exact: true });
        } else {
          await app.fill(t('memberSubscriptionCustom'), String(share));
          await app.tap(SAVE);
        }
      }
      await app.idle();
      return { share };
    }),
  });
}
