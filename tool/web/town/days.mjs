// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lives the days of the scenario: one day after the other, on each day one business after the other, each line by the
// person it belongs to. How a kind of line is done stands in ACTS (acts.mjs). A line without a way there, or one that
// fails, is a gap with its reason in the table at the end (span.mjs), and the days go on; what ends them stands in stops.mjs.
import { ACTS, isDone, wayOf } from './acts.mjs';
import { compareMemberships, compareUses } from './classes.mjs';
import { compareDay, comparedOn } from './compare.mjs';
import { awaitsPeople, minuteAfter, minuteOf, minuteOn, momentOf, standsOn } from './moments.mjs';
import { needsOf } from './needs.mjs';
import { chooseDate, enter, openAccount } from './setup.mjs';
import { firstLine, Report } from './span.mjs';
import { Difference, explainedIn, Stop, stopIn } from './stops.mjs';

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

/**
 * The entry of [book] for choosing [date] in the business [id]: whoever comes back to a day, or to the morning after it, chooses
 * it again under an entry of its own, since a step that the book has is not taken twice.
 */
export function choiceOf(book, id, date) {
  const key = 'day/' + id + '/' + date;
  if (!book.entries.has(key)) return key;
  let next = 1; // a number may have been left out, so the first free one is looked for behind the highest
  for (const one of book.entries.keys()) if (one.startsWith(key + '/')) next = Math.max(next, Number(one.slice(key.length + 1)) + 1 || 0);
  return key + '/' + next;
}

/** So many lines of one kind may fail in a run: then it is the way that is wrong, or the app, and not the line. */
const FAILURES = 3;

/**
 * Takes [act], and after a failure once more in new windows: a window may have hung, and what the first time did after
 * all is found on the page then (book.once). Answers null, or what went wrong the second time. A stop is thrown at once,
 * only a figure that differs is read twice: a page may have been read before it was whole.
 */
async function twice(context, act) {
  for (let again = false; ; again = true) {
    try {
      await act();
      return null;
    } catch (e) {
      const stop = stopIn(e);
      if (explainedIn(e)) return explainedIn(e);
      if (stop && (again || !(stop instanceof Difference))) throw e;
      await context.keep?.(e);
      await context.windows.renew();
      if (again) return e;
    }
  }
}

/** One day of one business: what of its lines is done, what is open and why, and how the open ones are taken. */
class Day {
  /** The day of [the], {date, lines, plan}, with the ways of [acts]; [failed] counts the failures of the whole run by kind. */
  constructor(context, the, acts, failed) {
    Object.assign(this, { context, acts, failed, ...the });
    this.tried = new Set(); // what failed in this very run is not tried a third time
  }

  /** What an act, a way and a need are asked with for [line]. */
  of(line) { return { line, plan: this.plan, all: this.lines }; }

  isIn(line) { return isDone(this.context, this.of(line), this.acts); }

  /** How [line] is done, or null. */
  way(line) { return wayOf(this.context, this.of(line), this.acts); }

  /** Why [line] failed in this run or in an earlier one, or undefined; "retry" gives those of earlier runs another chance. */
  failure(line) {
    const kept = this.context.book.of('gap/' + line.id);
    return kept?.state === 'gap' && (!this.context.retry || this.tried.has(line.id)) ? kept.reason : undefined;
  }

  /** The lines that [line] builds on and that are not done, by their IDs. */
  missing(line) { return needsOf(this.context, this.of(line)).filter((id) => this.context.book.of(id)?.state !== 'done'); }

  /** Why [line] cannot be taken now: {why: 'failed' | 'needs' | 'no way', words}, or null. */
  whyNot(line) {
    const words = this.failure(line);
    if (words !== undefined) return { why: 'failed', words };
    const missing = this.missing(line);
    if (missing.length) return { why: 'needs', words: missing.join(', ') };
    return this.way(line) ? null : { why: 'no way', words: '' };
  }

  /** Whether [line] can still be done on this day: what it builds on is done, or can be done on this day itself. */
  canBe(line) {
    if (this.isIn(line) || this.failure(line) !== undefined) return this.isIn(line);
    const missing = this.missing(line).map((id) => this.lines.find((l) => l.id === id));
    if (missing.length) return missing.every((l) => !!l && this.canBe(l));
    return !!this.way(line);
  }

  /** Counts the failure [e] of a line or a step of the kind [kind], and ends the run at the last one that it may have. */
  count(kind, e) {
    this.failed.set(kind, (this.failed.get(kind) ?? 0) + 1);
    if (this.failed.get(kind) >= FAILURES) throw new Stop(FAILURES + ' failures of the kind "' + kind + '", the last: ' + firstLine(e), { cause: e });
  }

  /** Brings the business to this day: its owner alone has a window, and the date is chosen where one of [todo] asks for it. */
  async open(todo) {
    const { context, plan, date } = this, { book } = context;
    await context.windows.only(plan.owner.id); // the people of the business before are done
    const owner = await openAccount(context, plan.owner);
    await enter(owner, context, plan.name);
    // One moment for the whole day: each choice of a time is a page of its own, and no line needs a minute of its own.
    const needsDay = todo.some((line) => { const act = this.way(line); return act && !act.anyDay; });
    // the close of the month before left the business on the first minute of this day, when nobody can come in yet
    const tooEarly = awaitsPeople(todo) && (minuteOn(book, plan.id) ?? -1) < momentOf(todo);
    if (!needsDay || (standsOn(book, plan.id) === date && !tooEarly)) return;
    await chooseDate(context, owner, plan, { date, minute: minuteAfter(book, plan.id, date, momentOf(todo)), id: choiceOf(book, plan.id, date) });
  }

  /** Takes each of [todo] whose turn has come; one that fails is written down as a gap, and later runs leave it alone. */
  async take(todo) {
    const { context } = this;
    // what compares the whole day comes after its other lines, whatever its time in the scenario
    const atEnd = (line) => Number(!!this.way(line)?.last);
    const waiting = todo.toSorted((a, b) => atEnd(a) - atEnd(b));
    // the first whose turn has come, and after each step anew: some build on a line that the scenario has after them
    for (let at; (at = waiting.findIndex((line) => !this.whyNot(line))) >= 0;) {
      const [line] = waiting.splice(at, 1);
      await context.giveWay(); // an act asks for its windows itself, so none is missed after a break
      try {
        const e = await twice(context, () => this.way(line)(context, this.of(line)));
        if (!e) continue;
        this.tried.add(line.id);
        context.book.write('gap/' + line.id, { state: 'gap', reason: firstLine(e) });
        if (!explainedIn(e)) this.count(line.kind, e);
      } catch (stop) { // whoever reads the end of the run wants to know at which line it was
        throw Object.assign(stop, { line: line.id + ' ' + line.kind });
      }
    }
  }

  /** Whether [line] is done on the day after this one, first thing: a month is closed when its last day is over. */
  isNextDay(line) { return !!this.way(line)?.nextDay; }

  /** Chooses the first minute of the day after this one, and takes there what waits for it. */
  async nextMorning() {
    const { context, plan, date } = this;
    const todo = this.lines.filter((line) => !this.isIn(line) && this.isNextDay(line));
    if (!todo.some((line) => !this.whyNot(line))) return;
    const next = new Date(Date.parse(date) + 86400000).toISOString().slice(0, 10);
    const owner = await openAccount(context, plan.owner);
    await enter(owner, context, plan.name);
    if (standsOn(context.book, plan.id) !== next) await chooseDate(context, owner, plan, { date: next, minute: 0, id: choiceOf(context.book, plan.id, next) });
    await this.take(todo);
  }

  /** Compares the figures of the day, where the business stands on it: the pages of another day say nothing of this one. */
  async compare() {
    const { context, plan, date } = this;
    if (!context.file || standsOn(context.book, plan.id) !== date) return;
    const e = await twice(context, async () => {
      await compareDay(context, { plan, date });
      await compareMemberships(context, { plan, date });
      await compareUses(context, { plan, date });
    });
    this.unread = !!e;
    if (e) this.count('figures', e);
  }

  /** Lives the day, and puts into its [row] of the table what came of it, also when it ends the run. */
  async live(row) {
    const from = Date.now(), { context, lines } = this;
    let shut; // why the day itself could not be opened
    try {
      if (lines.some((line) => !this.isIn(line) && !this.isNextDay(line) && this.canBe(line))) {
        await context.enough?.();
        await context.giveWay();
        const todo = lines.filter((line) => !this.isIn(line) && !this.isNextDay(line));
        shut = await twice(context, () => this.open(todo));
        if (shut) this.count('day', shut);
        else await this.take(todo);
      }
      if (!shut) await this.compare();
      if (!shut) await this.nextMorning();
    } catch (e) {
      row.stopped = true;
      throw e;
    } finally {
      this.sum(row, shut, (Date.now() - from) / 60000);
    }
  }

  /** Fills in [row]: the lines that are done, the reason of each other one, the figures, and the minutes of all runs together. */
  sum(row, shut, minutes) {
    const { context, plan, date, lines } = this, { book } = context;
    const open = lines.filter((line) => !this.isIn(line));
    row.done = lines.length - open.length;
    row.gaps = open.map((line) => ({ line, ...(this.whyNot(line) ?? (shut ? { why: 'failed', words: 'the day was not opened: ' + firstLine(shut) } : { why: 'not reached', words: '' })) }));
    row.figures = row.stopped ? 'stopped' : this.unread ? 'not read' : context.file ? comparedOn(book, plan.id, date) : '-';
    const id = 'lived/' + plan.id + '/' + date;
    row.minutes = (book.of(id)?.gave?.minutes ?? 0) + minutes;
    if (minutes > 0.05) book.write?.(id, { state: 'done', gave: { done: row.done, minutes: row.minutes } });
  }
}

/** Brings the business of [plan] to the first minute of [date], where it stood before it went back to days of its past. */
export async function standOn(context, plan, date) {
  await context.windows.only(plan.owner.id);
  const owner = await openAccount(context, plan.owner);
  await enter(owner, context, plan.name);
  if (standsOn(context.book, plan.id) !== date) await chooseDate(context, owner, plan, { date, minute: 0, id: choiceOf(context.book, plan.id, date) });
}

/**
 * Lives the [days] of daysOf in the businesses of [plans] and answers the table of them (span.mjs). What is done already,
 * the book knows, and what failed in an earlier run stays a gap. What ends the run carries the table so far as "report".
 */
export async function live(context, plans, days, acts = ACTS) {
  const report = new Report(), failed = new Map();
  try {
    for (const { date, id, lines } of days) {
      const row = report.begin(date, id, lines.length);
      await new Day(context, { date, lines, plan: plans.find((p) => p.id === id) }, acts, failed).live(row);
      context.log(String(row));
      context.save?.();
    }
  } catch (e) {
    throw Object.assign(e, { report });
  }
  return report;
}
