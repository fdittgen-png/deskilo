// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What ends a run. Everything else that goes wrong costs one line of the scenario: it becomes a gap with its reason, and
// the run goes on (days.mjs).

/** Something after which no further step may be taken; the message says what a person has to look at. */
export class Stop extends Error {}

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

/** The Stop that [e] is or comes from, since a step wraps what goes wrong in it, or null. */
export function stopIn(e) {
  for (let one = e; one; one = one.cause) if (one instanceof Stop) return one;
  return null;
}
