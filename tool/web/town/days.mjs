// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lives the days of the scenario: one day after the other, on each day one business after the other, each line by the
// person it belongs to. How a kind of line is done stands in ACTS (acts.mjs); a kind that has no way there yet is
// counted and named at the end, never passed over.
import { ACTS, isDone, wayOf } from './acts.mjs';
import { compareMemberships } from './classes.mjs';
import { compareDay } from './compare.mjs';
import { minuteOf, momentOf, standsOn } from './moments.mjs';
import { chooseDate, enter, openAccount } from './setup.mjs';

export { minuteOf, standsOn };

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
    const isIn = (line) => isDone(context, { line, plan }, acts);
    const ready = (line) => isIn(line) || wayOf(context, { line, plan, all: lines }, acts);
    // a payment has a way only once its invoice is there, so what is open is asked again when its turn comes
    if (!lines.some((line) => !isIn(line) && ready(line))) {
      for (const line of lines) tally.add(line.kind, ready(line) ? 'done' : 'open');
      if (context.file && standsOn(book, id) === date) { // it was lived before there was a comparison, or a run ended before it
        await compareDay(context, { plan, date });
        await compareMemberships(context, { plan, date });
      }
      continue;
    }
    const todo = lines.filter((line) => !isIn(line));
    let done = lines.length - todo.length;
    for (const line of lines) if (!todo.includes(line)) tally.add(line.kind, 'done');
    await context.giveWay();
    await context.windows.only(plan.owner.id); // the people of the business before are done
    const owner = await openAccount(context, plan.owner);
    await enter(owner, context, plan.name);
    // One moment for the whole day: each choice of a time is a page of its own, and no line needs a minute of its own.
    const needsDay = todo.map((line) => wayOf(context, { line, plan, all: lines }, acts)).some((act) => act && !act.anyDay);
    if (needsDay && standsOn(book, id) !== date) {
      // who comes back to an earlier day chooses it again, under an entry of its own
      const before = [...book.entries.keys()].filter((key) => key.startsWith('day/' + id + '/' + date)).length;
      await chooseDate(context, owner, plan, { date, minute: momentOf(todo), id: 'day/' + id + '/' + date + (before ? '/' + before : '') });
    }
    // what compares the whole day comes after its other lines, whatever its time in the scenario
    const atEnd = (line) => Number(!!wayOf(context, { line, plan, all: lines }, acts)?.last);
    for (const line of todo.toSorted((a, b) => atEnd(a) - atEnd(b))) {
      const act = wayOf(context, { line, plan, all: lines }, acts);
      if (!act) { tally.add(line.kind, 'open'); continue; }
      await context.giveWay(); // an act asks for its windows itself, so none is missed after a break
      await act(context, { line, plan, all: lines });
      tally.add(line.kind, 'done');
      done++;
    }
    if (context.file && (needsDay || standsOn(book, id) === date)) { // the pages of another day say nothing of this one
      await compareDay(context, { plan, date });
      await compareMemberships(context, { plan, date });
    }
    log(date + ' ' + id + ': ' + done + ' of ' + lines.length + ' lines done');
  }
  return tally;
}
