// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app must not let anybody do, tried on its pages: more goods taken out than there are, a place that somebody else
// holds, a person booked twice into one lesson, a look from one business at the staff of another, and at a project of which
// one is no part. Each try ends with the words of the app and leaves everything as it was, so it can be made again.
//
// The tries stand in "refusals" of the plan, a private file:
//
//   {"in": "BA", "try": "goods", "item": "Flour"}
//   {"in": "BA", "try": "place", "who": "P005", "floor": "Floor 1", "desk": "Desk 1"}
//   {"in": "SC", "try": "lesson", "who": "Ada Low", "link": "SC2031-02-04"}
//   {"in": "BA", "try": "staff", "name": "Ada Low", "works": "MI"}
//   {"in": "AR", "try": "project", "who": "P005", "project": "Old mill"}
//
// The eleventh person of a lesson with ten places needs no try: a line that puts somebody on a waiting list is done only
// when the app offers the list instead of a place.
import { bookedIn, lessonIn, openLesson } from './lessons.mjs';
import { openDesk } from './bookings.mjs';
import { soon } from './classes.mjs';
import { peopleOf } from './people.mjs';
import { enter, openAccount } from './setup.mjs';
import { inAll, openStock } from './shelves.mjs';
import { ownerOf } from './standing.mjs';

/** Searches the open business for [words] and answers whether it finds them, or throws when the page says neither. */
export async function finds(app, t, words) {
  for (let i = 0; i < 20 && !await app.hasField(t('searchHint')); i++) {
    if (i % 5 === 0) await app.press('Control+k'); // a page that is still being built hears no key
    await app.sleep(1000);
  }
  await app.fill(t('searchHint'), words);
  const nothing = t('searchNothing', { query: words });
  const row = (seen) => seen.some((line) => line.startsWith('button: ' + words));
  await app.sleep(3000); // the page says that it found nothing until the server has answered
  const said = await soon(app, (seen) => (row(seen) ? 'yes' : seen.includes(nothing) ? 'no' : undefined));
  await app.press('Escape');
  await app.idle();
  if (!said) throw new Error('the search says nothing about "' + words + '"');
  return said === 'yes';
}

/** The person of the plan called [id], standing in the business [name]. */
async function standing(context, id, name) {
  const person = await openAccount(context, peopleOf(context.file).get(id));
  if (person.inside !== name) await enter(person, context, name);
  return person;
}

const must = (held, words) => { if (!held) throw new Error(words); };

/** Each try: it answers what the app said, and throws when the app let it happen. */
export const TRIES = {
  goods: async (context, plan, { item }) => {
    const { t } = context, owner = await ownerOf(context, plan);
    return owner.step('takes out one "' + item + '" more than there is', async (app) => {
      const held = await inAll(app, t, item);
      await openStock(app, t, 'stockTransfersTitle');
      if (!await app.has(t('stockTakeOutOpen'))) await app.tap('More', { exact: true });
      await app.tap(t('stockTakeOutOpen'));
      await app.tap(t('stockTakeOutLoss'));
      await app.choose(t('expenseSupplyItem'), item);
      await app.choose(t('stockMoveFrom'), 'MAIN');
      await app.fill(t('purchasesQuantity'), String(held + 1));
      await app.choose(t('stockLossCauseLabel'), t('stockLossCauseMissing'));
      await app.tap(t('stockTakeOutSubmit'), { exact: true, nth: -1 });
      await app.see(t('refusalStockNotEnough'));
      await app.reload(); // the form asks whether to leave it, and stays below the question
      await app.idle();
      must(await inAll(app, t, item) === held, 'the stock of "' + item + '" moved');
      return t('refusalStockNotEnough');
    }, { announce: [{ status: 400, path: /\/rpc\// }] });
  },
  place: async (context, plan, { who, floor, desk }) => {
    const { t } = context, person = await standing(context, who, plan.name);
    return person.step('opens "' + desk + '", which somebody else holds', async (app) => {
      await openDesk(app, t, { floor, desk });
      const words = await app.words(), taken = ['planOccupiedBy', 'planReservedBy'].map((key) => t(key, { name: '' }));
      const said = words.find((line) => taken.some((one) => line.includes(one)));
      // the form of a new booking asks for its end
      must(said && !words.some((line) => line.startsWith('button: ' + t('planUntilLabel'))), 'the app offers "' + desk + '" although it is taken, or nobody holds it');
      await app.press('Escape');
      return said;
    });
  },
  lesson: async (context, plan, { who, link }) => {
    const { t, book, file } = context, owner = await ownerOf(context, plan), one = lessonIn(plan, { link });
    return owner.step('books ' + who + ' once more into "' + one.name + '" of ' + one.date, async (app) => {
      const open = () => openLesson(app, t, one, one.date, bookedIn(book, plan, file, one));
      await open();
      await app.tap(t('sessionAddClientAction'));
      await app.fill(t('sessionClientSearch'), who);
      await app.idle();
      await app.tap(who, { nth: -1 });
      await app.idle();
      const before = new Set(await app.words());
      if (await app.has(t('sessionAddClientBook'))) await app.tap(t('sessionAddClientBook'), { exact: true });
      const booked = t('sessionAddClientBooked', { name: who });
      await app.sleep(3000);
      must(!(await app.words()).some((line) => line.includes(booked)), who + ' has two places in one lesson');
      const said = (await app.words()).filter((line) => !before.has(line)).join(' ') || [...before].at(-1);
      await app.press('Escape');
      await app.idle();
      await open(); // as many booked as before
      return said;
    }, { announce: [{ status: 400, path: /\/rpc\// }] });
  },
  staff: async (context, plan, { name, works }) => {
    const { t } = context, owner = await ownerOf(context, plan);
    must(!await owner.step('looks for ' + name, (app) => finds(app, t, name)), plan.id + ' finds ' + name + ', who works for ' + works);
    const other = context.planned.find(({ id }) => id === works);
    await enter(owner, context, other.name);
    must(await owner.step('looks for ' + name + ' where they work', (app) => finds(app, t, name)), works + ' does not find ' + name + ' either, so the try proves nothing');
    return t('searchNothing', { query: name });
  },
  project: async (context, plan, { who, project }) => {
    const { t } = context, owner = await ownerOf(context, plan);
    must(await owner.step('looks for "' + project + '"', (app) => finds(app, t, project)), plan.id + ' does not find "' + project + '" itself, so the try proves nothing');
    const other = await standing(context, who, plan.name);
    must(!await other.step('looks for "' + project + '", which is not theirs', (app) => finds(app, t, project)), who + ' finds "' + project + '"');
    return t('searchNothing', { query: project });
  },
};

/** Makes every try of [tries] in the businesses of [planned] and answers a line for each; a try that the app let happen ends the run. */
export async function tryRefusals(context, planned, tries) {
  const lines = [];
  for (const one of tries) {
    const plan = planned.find(({ id }) => id === one.in);
    if (!Object.hasOwn(TRIES, one.try)) throw new Error('"' + one.try + '" is no try: ' + Object.keys(TRIES).join(', '));
    lines.push(one.in.padEnd(4) + one.try.padEnd(9) + 'refused: ' + await TRIES[one.try]({ ...context, planned }, plan, one));
    context.log(lines.at(-1));
  }
  return lines;
}
