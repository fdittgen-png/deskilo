// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What came of a span of days, as a table: for each day of each business the lines done of those due, the gaps by their
// reason, whether the figures are those of the scenario, and the minutes it took.

/** The first line of what [e] says; the rest of it is where in the program it happened. */
export const firstLine = (e) => String(e?.message ?? e).split('\n')[0];

/** The names of [kinds] with how often each is there, the most often first: "4 Time entry, 2 Tab". */
export function counted(kinds) {
  const times = new Map();
  for (const kind of kinds) times.set(kind, (times.get(kind) ?? 0) + 1);
  return [...times].sort((a, b) => b[1] - a[1]).map(([kind, n]) => n + ' ' + kind).join(', ');
}

/** One day of one business in the table. */
class Row {
  constructor(date, id, due) { Object.assign(this, { date, id, due, done: 0, gaps: [], figures: '-', minutes: 0 }); }

  /** The gaps in words: those of one reason together, and each failure by itself, since each has its own. */
  get reasons() {
    const of = (why) => this.gaps.filter((gap) => gap.why === why);
    return [
      ...of('failed').map(({ line, words }) => line.id + ' ' + line.kind + ' failed: ' + words),
      ...[['needs', 'build on a gap'], ['no way', 'without a way'], ['not reached', 'not reached']]
        .filter(([why]) => of(why).length).map(([why, words]) => words + ': ' + counted(of(why).map(({ line }) => line.kind))),
    ];
  }

  toString() {
    return [this.date, this.id, (this.done + ' of ' + this.due).padStart(9), 'figures ' + this.figures.padEnd(12), this.minutes.toFixed(1).padStart(5) + ' min', this.reasons.join('; ') || 'no gap'].join('  ');
  }
}

/** The table of a run. */
export class Report {
  constructor() { this.rows = []; }

  /** Begins the row of [date] in the business [id], which has [due] lines on that day. */
  begin(date, id, due) {
    const row = new Row(date, id, due);
    this.rows.push(row);
    return row;
  }

  /** The rows below each other, and under them the sum of all. */
  toString() {
    const sum = (of) => this.rows.reduce((all, row) => all + of(row), 0);
    if (!this.rows.length) return 'no line is due';
    return [...this.rows, 'in all: ' + sum((row) => row.done) + ' of ' + sum((row) => row.due) + ' lines done, ' + sum((row) => row.minutes).toFixed(1) + ' min; '
      + (counted(this.rows.flatMap((row) => row.gaps.map(({ line }) => line.kind))) || 'no gap')].join('\n');
  }
}
