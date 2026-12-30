// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Brings people into a business of the town: they join with its code, as anybody who was given it, and the owner lets
// them in. "members" of a business in the plan names those who are there before its first day, by their IDs.
import { openSetting } from '../walk/ways.mjs';
import { table } from './reader.mjs';
import { enter, openAccount, says } from './setup.mjs';

/** Whoever has a business already and joins another is asked for its events before they are let in: a fault of the app that stops nothing. */
const REFUSED_WHILE_WAITING = { status: 400, path: /\/sweep_(pending_events|day_end)$/ };

/** The people of [scenario] by ID, with the name and the address of each. */
export const peopleOf = (scenario) =>
  new Map(table(scenario, 'People').map((p) => [p.ID, { id: p.ID, name: p.Name, email: p['Test email'] }]));

/**
 * The person whom the lines of the business [id] call [words]: by the whole name, or by the first name alone when only
 * one person of that business has it.
 */
export function personCalled(scenario, id, words) {
  const people = [...peopleOf(scenario).values()];
  const whole = people.filter((p) => p.name === words);
  if (whole.length === 1) return whole[0];
  const here = new Set(table(scenario, 'Roles').filter((r) => r.Space === id).map((r) => r.Person));
  const first = people.filter((p) => here.has(p.name) && p.name.split(' ')[0] === words.split(' • ')[0]);
  if (first.length !== 1) throw new Error((first.length ? 'more than one person' : 'nobody') + ' is called "' + words + '" in ' + id);
  return first[0];
}

/** The code with which members join the business of [plan], as [owner] reads it on its page. */
export async function codeOf({ book, t }, owner, plan) {
  const read = () => owner.step('reads the code for new members', async (app) => {
    await openSetting(app, t, t('workspaceCodeTitle'));
    const code = /role=user&code=([A-Z0-9]{4,20})\b/.exec((await app.words()).join('\n'))?.[1];
    if (!code) throw new Error('the page shows no code for members');
    return { code };
  });
  return (await book.once('setup/' + plan.id + '/code', { look: read, act: read })).code;
}

/** Has [who] of the town join the business [name] with [code], as the step [id]; the owner has still to let them in. */
export async function join(context, who, name, code, id) {
  const { book, t } = context;
  const { gave } = book.of(id) ?? {};
  if (gave) return gave;
  const person = await openAccount(context, who);
  return book.once(id, {
    look: () => person.step('looks whether they joined already', async (app) => {
      await app.idle();
      return await says(app, t('pendingApprovalTitle')) || await says(app, name) ? { person: who.id } : null; // the row of the place says its name
    }, { announce: [REFUSED_WHILE_WAITING] }),
    act: () => person.step('joins "' + name + '" with its code', async (app) => {
      await app.idle();
      if (await says(app, t('spaceBackToMe'))) await app.tap(t('spaceBackToMe'));
      await app.idle();
      if (await app.has(t('meInvitationTitle'))) {
        await app.tap(t('meInvitationTitle')); // only a person without any business is offered this
      } else {
        await app.tap(t('meMySpaces'), { exact: true });
        await app.tap(t('meJoinSpace'));
      }
      await app.fill(t('workspaceInviteCodeLabel'), code);
      await app.tap(t('invitationReviewButton'));
      await app.see(t('invitationReviewTitle'));
      await app.see(name);
      await app.tap(t('invitationJoinButton'));
      await app.see(t('pendingApprovalTitle'));
      return { person: who.id };
    }, { announce: [REFUSED_WHILE_WAITING] }),
  });
}

/** Has [owner] let in everybody who waits in the business of [plan], [many] people, as the step [id]. */
export async function letIn(context, owner, plan, many, id) {
  const { book, t } = context;
  await book.once(id, {
    look: async () => null, // whoever was let in already waits no longer
    act: async () => {
      // there are no live updates here, so the requests are read anew
      await owner.step('loads the page again', (app) => app.reload());
      await enter(owner, context, plan.name);
      await owner.step('lets ' + many + ' in', async (app) => {
        await app.tap(t('titleDashDetail', { first: t('tabEvents'), second: '' }).trim());
        await app.see(t('inboxMessengerDoor'));
        await app.idle();
        while (await app.has(t('eventAccept'))) {
          await app.tap(t('eventAccept'), { nth: 0 });
          await app.idle();
        }
        await app.press('Escape');
      });
      return { many };
    },
  });
}

/** Brings the people whom the plan names into the business of [plan], through their own windows. */
export async function gather(context, owner, plan) {
  if (!plan.members?.length) return;
  const code = await codeOf(context, owner, plan);
  const id = 'setup/' + plan.id;
  for (const who of plan.members) await join(context, who, plan.name, code, id + '/join/' + who.id);
  const again = await context.windows.of(plan.owner.id, plan.owner.email); // the guests may have taken the place of this window
  await letIn(context, again, plan, plan.members.length, id + '/let-in');
}
