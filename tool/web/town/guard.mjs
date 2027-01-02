// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the robot may work: on the server of this machine, in a business that is a test one and says so in its name. It
// asks the page before every run and after every change of business, and stops at the first no.
import { assertLocal } from '../walk/guard.mjs';
import { Refusal } from './stops.mjs';

/** The end of the name of every business of the town. */
export const SUFFIX = ' UAT';

/** Throws unless [name] is one a business of the town may have. */
export function assertTestName(name) {
  if (typeof name !== 'string' || !name.endsWith(SUFFIX) || name.trim() === SUFFIX.trim()) {
    throw new Error('refused: "' + name + '" does not end in "' + SUFFIX + '"');
  }
  return name;
}

/**
 * Throws unless the page that says [words], line by line, stands in the business [name] and calls it a test one with
 * [mark], the words of the app for that. [api] is the server the page works with, as the page itself holds it. All that
 * is wrong is said at once.
 */
export function assertTestBusiness({ api, words, name, mark }) {
  const wrong = [];
  for (const check of [() => assertLocal(api), () => assertTestName(name)]) {
    try { check(); } catch (e) { wrong.push(e.message); }
  }
  // The name has to stand there by itself or at the head of a line: another business may hold it in its own.
  if (!words.some((line) => line === name || line.startsWith(name + ' ') || line.startsWith(name + ','))) {
    wrong.push('refused: the page does not say that it is in "' + name + '"');
  }
  if (!words.some((line) => line.includes(mark))) wrong.push('refused: the page does not mark this business as a test one');
  if (wrong.length) throw new Refusal(wrong.join('\n'));
}
