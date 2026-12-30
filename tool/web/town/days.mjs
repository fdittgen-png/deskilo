// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lives the days of the scenario: one day after the other, on each day one business after the other, each line by the
// person it belongs to. How a kind of line is done stands in ACTS (acts.mjs); a kind that has no way there yet is
// counted and named at the end, never passed over.
import { ACTS } from './acts.mjs';
import { chooseDate, enter, openAccount } from './setup.mjs';

/** The minute of the day in "07:15". */
export const minuteOf = (time) => Number(time.slice(0, 2)) * 60 + Number(time.slice(3));

/**
 * The lines of [lines] from [from] to [to], by day and business: [{date, id, lines}], in the order of the days and,
 * within a day, in the order in which the businesses first have something to do. Notes and what is not possible are left out.
 */
export function daysOf(lines, { from, to, only }) {
  const days = new Map();
  for (const line of lines) {
    if (line.date < from || line.date > to || (only && !only.includes(line.business))) continue;
    if (line.as !== 'step' && line.as !== 'figure') continue;
    const key = line.date + ' ' + line.business;
    if (!days.has(key)) days.set(key, { date: line.date, id: line.business, lines: [] });
    days.get(key).lines.push(line);
  }
  return [...days.values()];
}

/** What came out of the lines, kind by kind: how many are done, and how many have no way yet. */
export class Tally {
  constructor() { this.kinds = new Map(); }

  /** Counts one line of [kind] as "done" or "open". */
  add(kind, as) {
    const of = this.kinds.get(kind) ?? { done: 0, open: 0 };
    of[as]++;
    this.kinds.set(kind, of);
  }

  /** The counts as words, the kinds with the most open lines first. */
  toString() {
    return [...this.kinds].sort((a, b) => b[1].open - a[1].open).map(([kind, { done, open }]) => kind.padEnd(20) + ' done ' + done + ', no way yet ' + open).join('\n');
  }
}

/** Lives the [days] of daysOf in the businesses of [plans]; what is done already, the book knows. */
export async function live(context, plans, days, acts = ACTS) {
  const { book, log } = context;
  const tally = new Tally();
  for (const { date, id, lines } of days) {
    const plan = plans.find((p) => p.id === id);
    const todo = lines.filter((line) => {
      const way = Object.hasOwn(acts, line.kind);
      if (!way || book.of(line.id)?.state === 'done') tally.add(line.kind, way ? 'done' : 'open');
      return way && book.of(line.id)?.state !== 'done';
    });
    if (!todo.length) continue;
    await context.giveWay();
    const owner = await openAccount(context, plan.owner);
    await enter(owner, context, plan.name);
    // One moment for the whole day: each choice of a time is a page of its own, and no line needs a minute of its own.
    await chooseDate(context, owner, plan, { date, minute: minuteOf(todo[0].start), id: 'day/' + id + '/' + date });
    for (const line of todo) {
      await context.giveWay(); // an act asks for its windows itself, so none is missed after a break
      await acts[line.kind](context, { line, plan });
      tally.add(line.kind, 'done');
    }
    log(date + ' ' + id + ': ' + todo.length + ' of ' + lines.length + ' lines done');
  }
  return tally;
}
