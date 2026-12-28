// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Makes one table of the results that run.mjs left, one "<journey>.json" each, of a first and a second attempt.
//
// Beside each stands "<journey>.links.json", the answer of scripts/links_of_a_business.py on the database of that attempt.
//
//   node tool/web/walk/summary.mjs --journeys '["start","supply"]' --first <folder> [--again <folder>] [--red]
//
// Prints the table as Markdown and ends with exit 1 when a journey is red. With --red it prints the journeys that need
// a second attempt instead, as JSON, and ends with exit 0.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { countOf, heaviest, together } from './calls.mjs';
import { sizeLines } from './sizes.mjs';
import { aimOf, TURNS } from './turns.mjs';

// A job that ran out of time or never started leaves no result: that is not green.
const NOTHING = { red: true, stepsRed: true, step: '', expected: 'a result', seen: 'none: the job did not get to its end', sizes: null };

/** What stands in the file [name] of [folder], or [otherwise] when there is none that can be read. */
function readIn(folder, name, otherwise) {
  try { return JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8')); } catch { return otherwise; }
}

/**
 * The result of [journey] in [folder], or that there is none, with what was found in its records: a walk that ran out of
 * time leaves no result, and its records were looked at all the same.
 */
export function resultIn(folder, journey) {
  const links = readIn(folder, journey + '.links.json', { faults: [], error: 'no answer was kept' });
  return { ...readIn(folder, journey + '.json', NOTHING), links };
}

/** The journeys that need a second attempt. */
export const redOf = (journeys, first) => journeys.filter((name) => first(name).red);

/**
 * The [line] of a journey with what was found in its records. A record that belongs to one of another business makes the
 * night red even when it was there only once: a second walk that goes well does not explain it. So does a deciding attempt
 * [end] whose records nobody could look at.
 */
function withLinks(line, attempts, end) {
  const apart = [...new Set(attempts.flatMap((r) => r?.links?.faults ?? []))];
  const seen = [apart.length ? apart.length + ' of business, below' : '', end.links?.error ?? ''].filter(Boolean).join('; ');
  if (!seen) return { ...line, apart };
  const and = (own, more) => [own, more].filter(Boolean).join('; ');
  return {
    ...line, apart, state: 'red', red: true,
    step: and(line.step, 'whose its records are'),
    expected: and(line.expected, 'every record belongs to its own business'),
    seen: and(line.seen, seen),
  };
}

/**
 * The line of a journey: how it ended, and for one that did not end well its step with what was expected and seen. Red
 * once and well the second time is unstable: it does not turn the night red, and still names what went wrong.
 */
export function lineOf(name, first, again) {
  const end = first.red ? again ?? first : first;
  const shown = first.red && !end.red ? first : end;
  const state = end.red ? 'red' : first.red ? 'unstable' : end.issue ? 'marked, issue ' + end.issue : 'green';
  const besides = [
    { count: shown.sizes ? shown.sizes.faults.length + shown.sizes.over.length : 0, of: ' of size, below', step: 'size of its forms', expected: 'every form fits' },
    { count: shown.turns?.faults.length ?? 0, of: ' of cost, below', step: 'cost of its tasks', expected: 'every task costs what is allowed' },
  ].filter((b) => b.count);
  const said = besides.map((b) => b.count + b.of).join('; ');
  const only = shown.red && !shown.stepsRed; // its steps ended as they should
  const all = (what) => besides.map((b) => b[what]).join(', ');
  return withLinks({
    name, state, red: end.red,
    step: only ? all('step') : shown.step || (shown.red && shown.note) || '',
    expected: only ? all('expected') : shown.expected || (shown.step ? 'the step ends well' : ''),
    seen: only ? said : shown.seen + (said ? '; ' + said : ''),
    minutes: end.seconds ? Math.round(end.seconds / 6) / 10 : '',
  }, [first, again], end);
}

/** Text that stays in its cell: no line break, no bar, and nothing GitHub would take for a tag or a person. */
const cell = (text) => String(text).replace(/\s+/g, ' ').slice(0, 300).replace(/[|<>@`]/g, (c) => '&#' + c.charCodeAt(0) + ';');

/** What the journeys asked of the server, as Markdown: what was stopped, and the calls that took the longest in all. */
function askedTable(results, row) {
  const asked = together(results.map((r) => r.asked));
  if (!countOf(asked)) return [];
  const seconds = (ms) => (ms / 1000).toFixed(1) + ' s';
  return [
    '', '### Calls to the server', '',
    countOf(asked) + ' calls, ' + (asked.stopped.length || 'none') + ' stopped by the time limit. The ones that took the longest in all:', '',
    row(['Call', 'Calls', '95 of 100 within', 'All together']), '| --- | --- | --- | --- |',
    ...heaviest(asked).map((c) => row([c.name, c.calls, seconds(c.within), seconds(c.all)])),
    ...asked.stopped.map((text) => '- stopped: ' + cell(text)),
  ];
}

/** What every task cost, as Markdown, with what it is to cost one day until it does. */
function costTable(results, row) {
  const tasks = results.flatMap((r) => r.turns?.tasks ?? []);
  if (!tasks.length) return [];
  return [
    '', '### What a task costs', '',
    'Fields typed in, choices and presses of one person, and the pages and sheets that opened on the way.', '',
    row(['Task', 'Typed', 'Chosen', 'Pressed', 'Pages', 'Sheets', 'Aim']), '| --- | --- | --- | --- | --- | --- | --- |',
    ...tasks.map((t) => row([t.task, ...TURNS.map((kind) => (t.whole ? t.turns[kind] : 'a step failed')), aimOf(t)])),
  ];
}

/**
 * The whole summary as Markdown: the table, the faults of size, each once with every form it shows in, the cost of the
 * tasks and the calls.
 */
export function tableOf(lines, results) {
  const row = (cells) => '| ' + cells.map(cell).join(' | ') + ' |';
  const faults = results.flatMap((r) => r.sizes?.faults ?? []);
  const open = results.flatMap((r) => r.sizes?.open ?? []);
  const over = results.flatMap((r) => r.sizes?.over ?? []);
  const list = (title, all) => (all.length ? ['', '### ' + title, '', ...all.map((l) => '- ' + cell(l))] : []);
  return [
    '## Browser walk', '',
    row(['Journey', 'Result', 'Step', 'Expected', 'Seen', 'Minutes']), '| --- | --- | --- | --- | --- | --- |',
    ...lines.map((l) => row([l.name, l.state, l.step, l.expected, l.seen, l.minutes])),
    ...list('Rows that belong to a record of another business', lines.flatMap((l) => (l.apart ?? []).map((f) => l.name + ': ' + f))),
    ...list('Forms that do not fit', sizeLines(faults)),
    ...list('Forms that do not fit, with an open issue', sizeLines(open)),
    ...list('Marks that can go', [...new Set(over.map((m) => 'issue ' + m.issue + ': "' + m.what + '" in "' + m.form + '"'))]),
    ...costTable(results, row),
    ...list('Tasks that cost more or less than allowed', results.flatMap((r) => r.turns?.faults.map((f) => f.says) ?? [])),
    ...askedTable(results, row),
    '',
  ].join('\n');
}

function main() {
  const argv = process.argv.slice(2);
  const opt = (name) => { const i = argv.indexOf('--' + name); return i < 0 ? undefined : argv[i + 1]; };
  const journeys = JSON.parse(opt('journeys'));
  const first = (name) => resultIn(opt('first'), name);
  if (argv.includes('--red')) { console.log(JSON.stringify(redOf(journeys, first))); return; }
  const again = (name) => (opt('again') ? resultIn(opt('again'), name) : undefined);
  const lines = journeys.map((name) => lineOf(name, first(name), again(name)));
  console.log(tableOf(lines, journeys.map((name) => (first(name).red && opt('again') ? again(name) : first(name)))));
  process.exitCode = lines.some((l) => l.red) ? 1 : 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
