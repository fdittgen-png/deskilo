// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of the live site, run against small packages on this machine: what it says
// of a whole site, of one from before the list of files, and of one nobody can reach.
//
//   node --test tool/web/live_site_check_test.mjs
import assert from 'node:assert/strict';
import {execFile} from 'node:child_process';
import {appendFileSync, mkdtempSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {test} from 'node:test';
import {commit, fakeBuild, pack, repository, serve, sideBySide, writeFiles} from './site_fixture.mjs';

/// Runs the check against [address]; answers its exit code and what it said.
const run = (address) => new Promise((ok) => {
  execFile('bash', [join(repository, 'scripts/live_site_check.sh'), address],
    (error, stdout, stderr) => ok({status: error ? error.code : 0, output: stdout + stderr}));
});

/// Checks the package of the fake build, laid out by [prepare] and then changed by [damage].
async function check({prepare = sideBySide, damage = () => {}}) {
  const dir = mkdtempSync(join(tmpdir(), 'live-site-'));
  let server;
  try {
    const web = join(dir, 'web');
    const site = join(dir, 'site');
    writeFiles(web, fakeBuild);
    prepare(web);
    pack(web, site);
    damage(join(site, 'public'));
    server = await serve(site);
    return await run(server.base);
  } finally {
    server?.stop();
    rmSync(dir, {recursive: true, force: true});
  }
}

test('a whole site: which commit, since when, what a browser may keep, and every file', async () => {
  const {status, output} = await check({});
  assert.equal(status, 0, output);
  assert.match(output, new RegExp(`serves the commit ${commit}, packed \\d{4}-\\d\\d-\\d\\dT`));
  assert.match(output, /^\/app\/ -> /m);
  assert.match(output, new RegExp(`^/app/boot_status\\.js\\?v=${commit} -> `, 'm'));
  assert.match(output, /\d+ files are served as they were built/);
  assert.doesNotMatch(output, /NOT WHOLE/);
});

test('a site from before the list says so in one sentence and is still looked at', async () => {
  const {status, output} = await check({prepare: () => {}, damage: (site) => rmSync(join(site, 'FILES.txt'))});
  assert.equal(status, 1, output);
  assert.match(output, /older than the list of files/);
  assert.match(output, /names flutter_bootstrap\.js without the commit/);
  assert.match(output, /^\/app\/boot_status\.js -> /m);
});

test('a file the host changed is named', async () => {
  const {status, output} = await check({damage: (site) => appendFileSync(join(site, 'guide/en.html'), '<script></script>')});
  assert.equal(status, 1, output);
  assert.match(output, /guide\/en\.html: longer than built/);
});

test('a note without a commit is not whole; an address nobody answers or that is none is exit 2', async () => {
  const noted = await check({damage: (site) => writeFiles(site, {'BUILD.txt': 'source: unknown\n'})});
  assert.equal(noted.status, 1, noted.output);
  assert.match(noted.output, /names no commit/);
  for (const address of ['http://127.0.0.1:9', 'www.example.org', '']) {
    const {status, output} = await run(address);
    assert.equal(status, 2, output);
    assert.match(output, /was not reached|usage:/);
  }
});
