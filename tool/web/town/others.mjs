// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The town shares its computer: between two lines of a day the robot looks who waits for memory. When somebody has waited
// too long it closes its browser and gives its booking back, and goes on when they run and there is a place again.
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

/** A job that needs more than this many MB hardly finds a place beside the town, so it may wait less long. */
const BIG = 2900;
/** How many seconds a job may wait before the town makes room: a big one, and any other. */
const PATIENCE = { big: 300, other: 600 };
/** So many seconds the town stays away at most before it takes its place in the row again. */
const AWAY = 1800;

/** The jobs in [status], as "ram.py status" prints it, that have waited too long: {name, seconds} each. */
export function overdue(status) {
  return [...status.matchAll(/^\s*waits (\S+) (\d+) MB .*?, (\d+) s, pid/gm)]
    .map(([, name, mb, seconds]) => ({ name, mb: Number(mb), seconds: Number(seconds) }))
    .filter(({ mb, seconds }) => seconds > (mb > BIG ? PATIENCE.big : PATIENCE.other))
    .map(({ name, seconds }) => ({ name, seconds }));
}

/** The jobs on this computer that have waited too long now; none where nobody books memory. */
export function whoWaits() {
  const tool = path.join(process.env.TOWN_LANE_TOOLS ?? path.join(os.homedir(), '.claude/lane-tools'), 'ram.py');
  try { return overdue(execFileSync('python3', [tool, 'status'], { encoding: 'utf8' })); } catch { return []; }
}

/** Has server.sh do [command], such as "settle"; its exit code 75 becomes that of the run. */
function server(command) {
  const script = path.join(path.dirname(fileURLToPath(import.meta.url)), 'server.sh');
  try {
    execFileSync(script, [command], { stdio: 'inherit' });
  } catch (e) {
    if (e.status === 75) process.exitCode = 75; // no place came free: no failure, the next run goes on
    throw e;
  }
}

/**
 * Makes room when a job has waited too long: closes the browser, gives the booking back, and opens both again once
 * nobody waits too long any more and the town has a place. Every window is gone after it, and who comes back signs in
 * by what was kept of them. True when it made room.
 */
export async function giveWay({ windows, log, who = whoWaits, call = server, sleep = (ms) => new Promise((done) => { setTimeout(done, ms); }) }) {
  let waits = who();
  if (!waits.length) return false;
  log('makes room for ' + waits.map((w) => w.name + ' (' + w.seconds + ' s)').join(', '));
  await windows.close();
  call('pause');
  for (let away = 0; waits.length && away < AWAY; away += 10) {
    await sleep(10000);
    waits = who();
  }
  call('settle'); // waits in the row for its place
  await windows.start();
  log('goes on');
  return true;
}
