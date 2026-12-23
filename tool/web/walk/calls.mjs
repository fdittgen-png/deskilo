// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the journeys asked of the server: every function and every table with the times of its calls, and the calls that
// the server ended because they took too long. run.mjs keeps it with each result, also with a green one; summary.mjs
// makes one table of a night, so that two nights can be compared.

/** What Postgres says of a call that its time limit has ended. */
const STOPPED = 'canceling statement due to statement timeout';

/** The name of a call: "rpc/book_seat_v1" for a function, "members" for rows, "auth/token" for the sign-in. */
const nameOf = (call) => call.path.replace(/^\/(\w+)\/v1\//, (all, part) => (part === 'rest' ? '' : part + '/'));

/**
 * The calls of [people]: `times` holds for each name how long its calls took, in milliseconds, and `stopped` names each
 * one that the time limit ended, with the person and the step. What a journey made to fail on purpose is not in it.
 */
export function askedOf(people) {
  const times = {};
  const stopped = [];
  for (const { who, calls } of people) {
    for (const call of calls) {
      if (call.staged) continue;
      (times[nameOf(call)] ??= []).push(call.ms);
      if (call.says?.includes(STOPPED)) stopped.push(nameOf(call) + ', ' + who + ' ' + call.step);
    }
  }
  return { times, stopped };
}

/** How many calls [asked] holds. */
export const countOf = (asked) => Object.values(asked.times).reduce((sum, ms) => sum + ms.length, 0);

/** Several journeys in one: [all] holds what askedOf answered for each; a journey without a result has none. */
export function together(all) {
  const times = {};
  for (const asked of all) for (const [name, ms] of Object.entries(asked?.times ?? {})) (times[name] ??= []).push(...ms);
  return { times, stopped: all.flatMap((asked) => asked?.stopped ?? []) };
}

/**
 * The [most] names that took the longest in all, longest first: how many calls, within which time 95 of 100 were
 * answered, and all of them together, in milliseconds.
 */
export function heaviest(asked, most = 12) {
  return Object.entries(asked.times)
    .map(([name, ms]) => {
      const byTime = [...ms].sort((a, b) => a - b);
      return { name, calls: ms.length, within: byTime[Math.ceil(ms.length * 0.95) - 1], all: ms.reduce((a, b) => a + b, 0) };
    })
    .sort((a, b) => b.all - a.all || a.name.localeCompare(b.name))
    .slice(0, most);
}
