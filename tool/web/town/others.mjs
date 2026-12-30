// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The town shares its computer: after each business the robot looks who waits for memory, and ends its run early for
// those who have waited too long. The book lets the next run go on where this one stopped.
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';

/** How many seconds a job may wait before the town makes room: less for the ones that a person waits for. */
const PATIENCE = { analyze: 300, 'tests-long': 300 };
const OTHERWISE = 600;

/** The jobs in [status], as "ram.py status" prints it, that have waited too long: {name, seconds} each. */
export function overdue(status) {
  return [...status.matchAll(/^\s*waits (\S+) \d+ MB .*?, (\d+) s, pid/gm)]
    .map(([, name, seconds]) => ({ name, seconds: Number(seconds) }))
    .filter(({ name, seconds }) => seconds > (PATIENCE[name] ?? OTHERWISE));
}

/** The jobs on this computer that have waited too long now; none where nobody books memory. */
export function whoWaits() {
  const tool = path.join(process.env.TOWN_LANE_TOOLS ?? path.join(os.homedir(), '.claude/lane-tools'), 'ram.py');
  try { return overdue(execFileSync('python3', [tool, 'status'], { encoding: 'utf8' })); } catch { return []; }
}
