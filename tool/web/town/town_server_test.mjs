// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The copy of the virtual machine that server.sh makes before a town gets new migrations: run against made-up folders
// and stand-ins for the programs, never against the real machine.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const SCRIPT = fileURLToPath(new URL('server.sh', import.meta.url));
const NAME = 'colima-made-up';
/** The copy is a clone of the file system of macOS, on which the town runs. */
const only = { skip: process.platform !== 'darwin' && 'clones exist on macOS only' };

/** A made-up machine in a folder of its own; answers its home and [copy], which runs the command. */
function machine(t, { runs = false, bookings = 'free 9000 MB' } = {}) {
  const home = fs.mkdtempSync(path.join(os.tmpdir(), 'town-server-'));
  t.after(() => fs.rmSync(home, { recursive: true, force: true }));
  const lima = path.join(home, '.colima/_lima');
  for (const dir of ['bin', '.colima/_lima/_disks/' + NAME, '.colima/_lima/' + NAME]) fs.mkdirSync(path.join(home, dir), { recursive: true });
  fs.writeFileSync(path.join(lima, '_disks', NAME, 'datadisk'), 'the data');
  fs.writeFileSync(path.join(lima, NAME, 'disk'), 'the system');
  fs.writeFileSync(path.join(home, 'bin/colima'), '#!/bin/sh\nexit ' + (runs ? 0 : 1) + '\n', { mode: 0o755 });
  fs.writeFileSync(path.join(home, 'ram.py'), 'print(' + JSON.stringify(bookings) + ')\n');
  const copy = (more = {}, ...args) => spawnSync('bash', [SCRIPT, 'copy', ...(args.length ? args : ['one'])], { encoding: 'utf8',
    env: { PATH: path.join(home, 'bin') + ':' + process.env.PATH, HOME: home, COLIMA_PROFILE: 'made-up', TOWN_LANE_TOOLS: home, TOWN_COPY_FREE_GB: '0', ...more } });
  const copies = () => (fs.existsSync(path.join(home, 'deskilo-wt/town-copies')) ? fs.readdirSync(path.join(home, 'deskilo-wt/town-copies')) : []);
  return { home, lima, copy, copies };
}

test('the machine is copied into a new folder, file by file, and the first one stays as it is', only, (t) => {
  const { home, lima, copy, copies } = machine(t);
  const said = copy();
  assert.equal(said.status, 0, said.stderr);
  assert.match(said.stdout, /2 files, each with the same length; the free room of the disk fell by -?\d+ MB/);
  const to = path.join(home, 'deskilo-wt/town-copies', copies()[0]);
  assert.equal(fs.readFileSync(path.join(to, '_disks', NAME, 'datadisk'), 'utf8'), 'the data');
  assert.equal(fs.readFileSync(path.join(to, NAME, 'disk'), 'utf8'), 'the system');
  assert.equal(fs.readFileSync(path.join(lima, '_disks', NAME, 'datadisk'), 'utf8'), 'the data');
});

test('nothing is copied while the machine runs, starts, or is booked or waited for', only, (t) => {
  for (const [how, spoil, words] of [
    [{ runs: true }, () => {}, /the virtual machine runs/],
    [{}, ({ lima }) => fs.writeFileSync(path.join(lima, NAME, 'ha.pid'), '1'), /starts, or was not ended cleanly/],
    [{ bookings: 'free 9 MB\n  runs  town 100 MB (now 1), 3 s, pid 1, w' }, () => {}, /town runs in the list/],
    [{ bookings: 'free 9 MB\n  waits town 4500 MB (now 1), 3 s, pid 1, w' }, () => {}, /town waits in the list/],
    [{}, ({ home }) => fs.writeFileSync(path.join(home, 'ram.py'), 'raise SystemExit(75)\n'), /does not answer/],
  ]) {
    const the = machine(t, how);
    spoil(the);
    const said = the.copy();
    assert.equal(said.status, 75, said.stdout);
    assert.match(said.stderr, words);
    assert.deepEqual(the.copies(), []);
  }
});

test('a build of the web app is no booking of the machine; too little disk or no name is refused', only, (t) => {
  const { copy, copies } = machine(t, { bookings: 'free 9 MB\n  runs  town-web 4900 MB (now 1), 3 s, pid 1, w' });
  assert.match(copy({ TOWN_COPY_FREE_GB: '999999' }).stderr, /less than 999999 GB free/);
  assert.equal(copy({}, 'two').status, 2);
  assert.deepEqual(copies(), []);
  assert.equal(copy().status, 0);
});

test('a folder that is there already is never written over', only, (t) => {
  const { home, copy, copies } = machine(t);
  fs.writeFileSync(path.join(home, 'bin/date'), '#!/bin/sh\necho 2031-01-02_03-04-05\n', { mode: 0o755 });
  const there = path.join(home, 'deskilo-wt/town-copies/2031-01-02_03-04-05');
  fs.mkdirSync(there, { recursive: true });
  fs.writeFileSync(path.join(there, 'older'), 'stays');
  assert.notEqual(copy().status, 0);
  assert.deepEqual([copies(), fs.readdirSync(there)], [['2031-01-02_03-04-05'], ['older']]);
});
