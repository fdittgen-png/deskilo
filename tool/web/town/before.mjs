// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a step that sells, bills or pays looks for first: what it made before, in this business and by its own ID. A second
// sale, bill or payment would be worse than a stop, so whatever it finds and cannot tell for its own ends the run.
import { open } from '../walk/ways.mjs';
import { table } from './reader.mjs';
import { Doubt } from './stops.mjs';

/** The numbers of the invoices that the book has for the business of [plan]: each business counts from 1, so those of another one say nothing here. */
export function numbersOf({ book, file }, plan) {
  const mine = new Set(table(file, 'Calendar').filter((row) => row.Space === plan.id).map((row) => row.ID));
  return new Set([...book.entries].filter(([id]) => mine.has(id) || id.includes('/' + plan.id + '/')).map(([, { gave }]) => gave?.number).filter(Boolean));
}

/** Ends the run at [line]: [what] is there, and neither the book nor the page says that this line made it. */
export function doubtful(line, what) {
  throw new Doubt(line.id + ': ' + what + ', and it is not known who made it; look at the pages by hand');
}

/** The statements among [words] of the page of the bank, as {title, nth}: two of the same days have the same title, and nth tells them apart. */
export function statementsIn(words) {
  const titles = words.map((one) => /^button: (.* \d{4}) .*, \d+ to do$/s.exec(one)?.[1]).filter(Boolean);
  return titles.map((title, i) => ({ title, nth: titles.slice(0, i).filter((one) => one === title).length }));
}

/**
 * All words of a page that is longer than its window, read downwards with [scroll] until [there] says that it has what
 * is looked for, or the end is reached: twice in a row nothing new. A list that is cut short would say of an entry that it is
 * missing, and it would be entered again.
 */
export async function wordsThrough(app, scroll, there) {
  const seen = new Set(await app.words());
  for (let still = 0; still < 2 && !there([...seen]);) {
    await scroll();
    await app.sleep(500);
    const before = seen.size;
    for (const words of await app.words()) seen.add(words);
    still = seen.size === before ? still + 1 : 0;
  }
  return [...seen];
}

/** Opens the page of the bank and chooses one statement after the other until [there] holds of its words; answers whether it did. */
export async function throughStatements(app, t, there) {
  await app.press('Escape');
  await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
  await app.idle();
  await turn(app, -100000); // a page that was open already stands where it was left
  if (there(await app.words())) return true;
  // the page has every statement as a button, and the movements of the one that is chosen; it holds only the buttons in view
  for (let before = [], views = 0; views < 100; views++) {
    const view = statementsIn(await app.words());
    for (const { title, nth } of view.filter((one) => !before.some((old) => old.title === one.title && old.nth === one.nth))) {
      await app.tap(title, { nth });
      await app.idle();
      if (there(await app.words())) return true;
    }
    before = view;
    if (!await turn(app, 400)) return false;
  }
  throw new Error('the page of the bank does not come to its end');
}

/** Turns the wheel by [step] over each part of the page that scrolls; false when nothing moved, which is the end of all lists. */
async function turn(app, step) {
  let moved = false;
  for (const { id } of (await app.layout()).panes) moved = await app.scroll(id, step) || moved;
  return moved;
}

/**
 * Which of the [ids] of documents the movements of the bank name already: all of them when an earlier run brought them,
 * none when the statement is new. Only some of them is a doubt, and ends the run at [line].
 */
export async function broughtBefore(app, t, line, ids) {
  const seen = new Set();
  await throughStatements(app, t, (words) => {
    for (const id of ids) if (words.some((one) => one.includes(id))) seen.add(id);
    return seen.size === ids.length;
  });
  if (seen.size && seen.size < ids.length) doubtful(line, 'the bank has only ' + [...seen].join(', ') + ' of ' + ids.join(', '));
  return seen.size > 0;
}
