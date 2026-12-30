// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a step that sells, bills or pays looks for first: what it made before, in this business and by its own ID. A second
// sale, bill or payment would be worse than a stop, so whatever it finds and cannot tell for its own ends the run.
import { open } from '../walk/ways.mjs';
import { table } from './reader.mjs';

/** The numbers of the invoices that the book has for the business of [plan]: each business counts from 1, so those of another one say nothing here. */
export function numbersOf({ book, file }, plan) {
  const mine = new Set(table(file, 'Calendar').filter((row) => row.Space === plan.id).map((row) => row.ID));
  return new Set([...book.entries].filter(([id]) => mine.has(id) || id.includes('/' + plan.id + '/')).map(([, { gave }]) => gave?.number).filter(Boolean));
}

/** Ends the run at [line]: [what] is there, and neither the book nor the page says that this line made it. */
export function doubtful(line, what) {
  throw new Error(line.id + ': ' + what + ', and it is not known who made it; look at the pages by hand');
}

/** Opens the page of the bank and chooses one statement after the other until [there] holds of its words; answers whether it did. */
export async function throughStatements(app, t, there) {
  await app.press('Escape');
  await open(app, [t('uxNavFinance')], t('bankStatementsTitle'));
  await app.idle();
  if (there(await app.words())) return true;
  // the page has every statement as a button, and the movements of the one that is chosen
  for (const one of (await app.words()).filter((words) => /^button: .*, \d+ to do$/s.test(words))) {
    await app.tap(one.slice('button: '.length));
    await app.idle();
    if (there(await app.words())) return true;
  }
  return false;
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
