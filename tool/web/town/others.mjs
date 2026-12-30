// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The town shares its computer: between two lines of a day the robot looks who waits for memory. When somebody has waited
// too long it closes its browser and gives its booking back, and goes on when they run and there is a place again.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Shortage } from './stops.mjs';

/** How many seconds a job may wait before the town makes room. */
const PATIENCE = 300;
/** So many seconds the town stays away at most before it takes its place in the row again. */
const AWAY = 1800;

/** So many GB have to be free on the disk before a day begins: the data of the server, the pictures and the others need them. */
const DISK = 10;
/** The pressure on the memory at which the system begins to end programs, by its own count: 1 is none, 2 a warning. */
const CRITICAL = 4;

/** The GB that are free on the disk of [dir]. */
const freeOn = (dir) => { const { bavail, bsize } = fs.statfsSync(dir); return bavail * bsize / 1e9; };

/** The pressure on the memory as this system says it, or 0 where it does not. */
function pressureNow() {
  try { return Number(execFileSync('sysctl', ['-n', 'kern.memorystatus_vm_pressure_level'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] })); } catch { return 0; }
}

/** Ends the run where the disk of [dir] or the memory is too short to live one more day. */
export function enough(dir, { free = freeOn, pressure = pressureNow } = {}) {
  if (free(dir) < DISK) throw new Shortage('only ' + free(dir).toFixed(1) + ' GB are free on the disk, and a day needs ' + DISK);
  if (pressure() >= CRITICAL) throw new Shortage('the memory of this computer is short');
}

/** The jobs in [status], as "ram.py status" prints it, that have waited for more than [patience] seconds: {name, seconds} each. */
export function overdue(status, patience = PATIENCE) {
  return [...status.matchAll(/^\s*waits (\S+) (\d+) MB .*?, (\d+) s, pid/gm)]
    .map(([, name, , seconds]) => ({ name, seconds: Number(seconds) }))
    .filter(({ seconds }) => seconds > patience);
}

/** The jobs on this computer that have waited for more than [patience] seconds now; none where nobody books memory. */
export function whoWaits(patience = PATIENCE) {
  const tool = path.join(process.env.TOWN_LANE_TOOLS ?? path.join(os.homedir(), '.claude/lane-tools'), 'ram.py');
  try { return overdue(execFileSync('python3', [tool, 'status'], { encoding: 'utf8' }), patience); } catch { return []; }
}

/** Has server.sh do [command], such as "resume"; its exit code 75 becomes that of the run. */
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
  call('resume'); // waits in the row for the place of the browser
  await windows.start();
  call('settle');
  log('goes on');
  return true;
}

/** So often the town asks again for a place for its server, and so many seconds it waits between two times. */
const ASKS = 24, BETWEEN = 600;

/**
 * Gives back all the memory of the town, that of its server too, when anybody waits at all: for the moment between two
 * businesses, where nothing is under way. It comes back once nobody waits, or after half an hour, when the computer
 * has a place for it. True when it was away.
 */
export async function leaveRoom({ windows, log, who = () => whoWaits(0), call = server, sleep = (ms) => new Promise((done) => { setTimeout(done, ms); }) }) {
  let waits = who();
  if (!waits.length) return false;
  log('gives all its memory to ' + waits.map((w) => w.name).join(', '));
  await windows.close();
  call('off');
  for (let away = 0; waits.length && away < AWAY; away += 10) {
    await sleep(10000);
    waits = who();
  }
  for (let asked = 1; ; asked++) {
    try { call('start'); break; } catch (e) {
      if (e.status !== 75 || asked >= ASKS) throw e;
      await sleep(BETWEEN * 1000);
    }
  }
  process.exitCode = undefined; // a place that came late is no failure
  await windows.start();
  call('settle');
  log('goes on');
  return true;
}
