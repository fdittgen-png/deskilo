// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a task costs whoever does it: the fields they type in, the choices they make, their presses, and the pages and
// sheets that open on the way (Person.task). task_costs.json holds the highest cost allowed for every task, step by step,
// and what it is to cost one day. More than allowed turns the journey red, so that no form starts to ask for more
// unnoticed; less does too, until the lower number is written down.
import fs from 'node:fs';

/** What is counted, with its words for one and for more. */
const WORDS = {
  typed: ['field typed in', 'fields typed in'], chosen: ['choice', 'choices'], pressed: ['press', 'presses'],
  pages: ['page', 'pages'], sheets: ['sheet', 'sheets'],
};

/** What is counted, in the order of the table. */
export const TURNS = Object.keys(WORDS);

/** The costs allowed: {journey: {task: {aim: {pressed: 3}, steps: {words of the step: {typed: 1, pressed: 2}}}}}. */
export const ALLOWED = JSON.parse(fs.readFileSync(new URL('./task_costs.json', import.meta.url), 'utf8'));

const said = (count, kind) => count + ' ' + WORDS[kind][count === 1 ? 0 : 1];

/** Every kind of turn in [steps], added up. */
export const sumOf = (steps) => Object.fromEntries(TURNS.map((kind) => [kind, steps.reduce((sum, s) => sum + (s[kind] ?? 0), 0)]));

/** The steps of a task by their words, as task_costs.json writes them: only what cost something, the same words once. */
function byWords(steps) {
  const all = {};
  for (const name of new Set(steps.map((s) => s.step))) {
    const sum = sumOf(steps.filter((s) => s.step === name));
    const cost = Object.fromEntries(Object.entries(sum).filter(([, count]) => count));
    if (Object.keys(cost).length) all[name] = cost;
  }
  return all;
}

/** What is wrong with the cost of a task: null when it costs [turns] and may ([may], its entry) cost just that. */
function faultOf(task, steps, turns, may) {
  if (!may) return '"' + task + '" is not in task_costs.json yet';
  const allowed = sumOf(Object.values(may.steps));
  const more = TURNS.filter((kind) => turns[kind] > allowed[kind]);
  const less = TURNS.filter((kind) => turns[kind] < allowed[kind]);
  const compare = (kinds) => kinds.map((kind) => said(turns[kind], kind) + ' instead of ' + allowed[kind]).join(', ');
  if (more.length) {
    // the steps that ask for more of it than before; a step that was not there before asked for nothing
    const where = Object.entries(steps)
      .map(([step, cost]) => [step, more.filter((kind) => (cost[kind] ?? 0) > (may.steps[step]?.[kind] ?? 0))])
      .filter(([, kinds]) => kinds.length)
      .map(([step, kinds]) => '"' + step + '" ' + (may.steps[step] ? 'asks for more: ' : 'was added: ') + kinds.map((kind) => said(steps[step][kind], kind)).join(', '));
    return '"' + task + '" costs more than allowed: ' + compare(more) + '; ' + where.join('; ');
  }
  if (less.length) return '"' + task + '" costs less than allowed: ' + compare(less) + '; write the lower number';
  return null;
}

/**
 * Compares what the tasks of a journey cost ([walked], Person.tasks) with what they may ([allowed], the part of
 * task_costs.json for this journey). A fault says what is wrong in words, with the entry to write where there is one. A
 * task in which a step failed is told and not judged, and only a journey that [ended] well shows that a task is gone.
 */
export function turnsVerdict(walked, allowed = {}, { ended = true } = {}) {
  const faults = [];
  const tasks = walked.map(({ who, task, steps, whole }) => {
    const turns = sumOf(steps);
    const may = allowed[task];
    const written = byWords(steps);
    const says = whole ? faultOf(task, written, turns, may) : null;
    const aim = may?.aim ?? {};
    if (says) faults.push({ task, says, entry: JSON.stringify({ [task]: { aim, steps: written } }).slice(1, -1) });
    return { who, task, turns, aim, whole, reached: Object.entries(aim).every(([kind, count]) => turns[kind] <= count) };
  });
  if (ended) {
    for (const task of Object.keys(allowed).filter((name) => !walked.some((w) => w.task === name))) {
      faults.push({ task, says: '"' + task + '" is in task_costs.json, and no step walks it: take it out' });
    }
  }
  return { tasks, faults };
}

/** The aim of a task in words, "reached" once it is, and nothing for a task without one. */
export function aimOf({ aim, reached, whole }) {
  const kinds = TURNS.filter((kind) => kind in aim);
  if (!kinds.length) return '';
  return reached && whole ? 'reached' : kinds.map((kind) => said(aim[kind], kind)).join(', ');
}

/** What the runner prints of the tasks of a journey, line by line. */
export function taskLines({ tasks, faults }) {
  return [
    ...tasks.map((t) => 'task "' + t.task + '": '
      + (t.whole ? TURNS.filter((kind) => t.turns[kind]).map((kind) => said(t.turns[kind], kind)).join(', ') || 'nothing' : 'a step of it failed, so it is not judged')
      + (aimOf(t) ? '; aim: ' + aimOf(t) : '')),
    ...faults.flatMap((f) => ['cost: ' + f.says, ...(f.entry ? ['  to write: ' + f.entry] : [])]),
  ];
}
