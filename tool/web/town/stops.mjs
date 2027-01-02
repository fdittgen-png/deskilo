// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What ends a run. Everything else that goes wrong costs one line of the scenario: it becomes a gap with its reason, and
// the run goes on (days.mjs).

import fs from 'node:fs';
import path from 'node:path';

/** Something after which no further step may be taken; the message says what a person has to look at. */
export class Stop extends Error {}

/** Ends a run between two lines when somebody put a file "stop" into the folder [dir] of its town; the file is taken away. */
export function stopAsked(dir) {
  const file = path.join(dir, 'stop');
  if (!fs.existsSync(file)) return;
  fs.rmSync(file);
  throw new Stop('the run was asked to end, and no line is half done');
}

/** An invoice, a bill, a statement or a payment is there, and nobody can say who made it. */
export class Doubt extends Stop {}

/** A page shows another figure than the scenario: whatever comes later would build on it. */
export class Difference extends Stop {}

/** A document that was just made has another total than the scenario; it is not read twice, since it is there. */
export class WrongDocument extends Stop {}

/** The page does not stand in a test business of this machine. */
export class Refusal extends Stop {}

/** This computer has too little memory or disk left. */
export class Shortage extends Stop {}

/** What a page says was read whole, and the plan says why it is not what the file has: a gap at once, and no failure. */
export class Explained extends Error {}

/** The [Kind] of error that [e] is or comes from, since a step wraps what goes wrong in it, or null. */
function inside(e, Kind) {
  for (let one = e; one; one = one.cause) if (one instanceof Kind) return one;
  return null;
}

/** The Stop that [e] is or comes from, or null. */
export const stopIn = (e) => inside(e, Stop);

/** The Explained that [e] is or comes from, or null. */
export const explainedIn = (e) => inside(e, Explained);

/**
 * Runs [act] until it ends or somebody ends this program with a signal: then a Stop, so that the windows are closed and
 * the book is let go as after any other. A step that was going on is looked up on the screen by the next run.
 */
export async function untilTold(act, program = process) {
  const signals = ['SIGINT', 'SIGTERM', 'SIGHUP'];
  let tell;
  const told = new Promise((_, stop) => { tell = (signal) => stop(new Stop('the run was ended by hand (' + signal + ')')); });
  for (const signal of signals) program.on(signal, tell);
  try {
    return await Promise.race([act(), told]);
  } finally {
    for (const signal of signals) program.off(signal, tell);
  }
}
