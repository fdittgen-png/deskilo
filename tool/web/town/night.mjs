// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A month of several businesses without anybody looking on: one after the other, each to its end and its close on the first day
// of the next month. Whatever ends the run of one business ends that one only; the next begins in new windows. What came of
// it stands in one short report, which is written anew after each business.
import { figuresOf } from './compare.mjs';
import { daysOf, live } from './days.mjs';
import { counted, firstLine } from './span.mjs';
import { Refusal, Shortage, stopIn } from './stops.mjs';
import { euros } from './trade.mjs';

/** What ends the whole night: no other business would fare better, or the robot does not stand where it may act. */
const forAll = (e) => { const stop = stopIn(e); return stop instanceof Refusal || stop instanceof Shortage; };

/** What the report calls the four figures. */
const FIGURES = { invoiced: 'invoiced', received: 'received', owed: 'owed by customers', toPay: 'owed to suppliers' };

/** The line that closes the last month of [days], or undefined. */
const lockOf = (days) => days.flatMap(({ lines }) => lines).filter((line) => line.kind === 'Lock').at(-1);

/** One business in the report, under its name: its [rows] of the table (span.mjs), what of the file it has, and the [stop] that ended it, if any. */
function chapter({ book, file }, plan, { name: title, days, to }, rows, stop) {
  const sum = (of) => rows.reduce((all, row) => all + of(row), 0);
  const due = days.reduce((all, { lines }) => all + lines.length, 0);
  const lock = lockOf(days);
  const whole = figuresOf(file, { of: () => ({ state: 'done' }) }, plan.id, to), done = figuresOf(file, book, plan.id, to);
  const [names, last] = [Object.entries(FIGURES), rows.at(-1)];
  return [
    title + ': ' + rows.filter((row) => !row.stopped).length + ' of ' + days.length + ' days, ' + sum((row) => row.done) + ' of ' + due + ' lines, '
      + (lock && book.of(lock.id)?.state === 'done' ? 'closed' : 'not closed') + ', ' + sum((row) => row.minutes).toFixed(0) + ' min',
    ...(stop ? ['  stopped' + (last ? ' on ' + last.date : '') + (stop.line ? ' at ' + stop.line : '') + ': ' + firstLine(stop), '  picture: ' + stop.picture] : []),
    '  gaps: ' + (counted(rows.flatMap((row) => row.gaps.map(({ line }) => line.kind))) || 'none'),
    ...names.map(([key, name]) => '  ' + name.padEnd(18) + ' file ' + euros(whole[key]).padStart(11) + '   lines done ' + euros(done[key]).padStart(11)
      + (whole[key] === done[key] ? '' : '   differs by ' + euros(whole[key] - done[key]))),
    '  the pages on ' + to + ': ' + (last?.date === to ? last.figures : 'not reached'),
  ];
}

/** Whether the last month of [days] is closed, or has no line that closes it. */
const isShut = (book, days) => { const lock = lockOf(days); return !lock || book.of(lock.id)?.state === 'done'; };

/**
 * Lives the [months], each [from, to], one after the other: in each the days of [lines] in every one of [plans], in their
 * order, so that no business is a month ahead of those it trades with. Whoever stopped, or did not close a month, goes on with
 * no later one. The report goes to [write] after each; between two of them [leaveRoom] gives the memory back when somebody
 * waits for it. Answers the report.
 */
export async function liveNight(context, plans, lines, { months, write, leaveRoom = async () => {}, acts }) {
  const { windows, log } = context, chapters = [];
  const say = (now) => {
    const words = [...chapters.flat(), now].join('\n') + '\n';
    write(words);
    return words;
  };
  const turns = months.flatMap(([from, to]) => plans.map((plan) => ({ plan, from, to, name: plan.id + (months.length > 1 ? ' ' + from.slice(0, 7) : '') })));
  const open = new Map(); // who is not closed, with the month
  for (const [i, { plan, from, to, name }] of turns.entries()) {
    if (open.has(plan.id)) {
      chapters.push([name + ': not begun, ' + open.get(plan.id) + ' is not closed']);
      continue;
    }
    say(name + ' is being lived since ' + new Date().toLocaleString('sv-SE', { timeZone: 'Europe/Paris' }) + ', time of Paris; after it: ' + (turns.slice(i + 1).map((one) => one.name).join(', ') || 'none'));
    if (i) await leaveRoom();
    const days = daysOf(lines, { from, to, only: [plan.id] });
    let report, stop;
    try {
      report = await live(context, [plan], days, acts);
    } catch (e) {
      [report, stop] = [e.report ?? { rows: [] }, e];
      stop.picture = await context.picture(e);
      log(name + ' stopped: ' + firstLine(e));
    }
    chapters.push(chapter(context, plan, { name, days, to }, report.rows, stop));
    if (stop || !isShut(context.book, days)) open.set(plan.id, from.slice(0, 7));
    log(chapters.at(-1).join('\n'));
    if (stop && forAll(stop)) return say('ended here: this stop holds for every business');
    if (stop) await windows.renew(); // what hung in the windows of this one is no matter of the next
  }
  return say('ended');
}
