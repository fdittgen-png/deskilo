// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The builds published beside the new one: which the list of the live site
// asks for, which are taken or skipped, and what the new list says.
//
//   node --test tool/web/earlier_builds_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';

const script = fileURLToPath(new URL('./earlier_builds.mjs', import.meta.url));
const [now, one, two, three] = ['0', '1', '2', '3'].map((digit) => digit.repeat(40));

/// An entry of the list for [commit], published on [day] of December.
const entry = (commit, day, more = {}) =>
  ({commit, run: 1000 + day, time: `2026-12-${day}T08:00:00.000Z`, first_load_bytes: 10000000 + day, ...more});

/// Runs [body] with a site that holds the new build, a live list and the
/// artifacts of earlier builds; [body] gets the two calls of the workflow.
function withSite({status = '200', live = '', artifacts = []}, body) {
  const root = mkdtempSync(join(tmpdir(), 'earlier-builds-'));
  const put = (path, content) => {
    mkdirSync(dirname(join(root, path)), {recursive: true});
    writeFileSync(join(root, path), content);
  };
  put(`site/b/${now}/main.dart.js`, 'new');
  put('site/index.html', 'new page');
  put('trace.json', JSON.stringify({first_frame_bytes: 10129454}));
  if (live !== null) put('live.json', typeof live === 'string' ? live : JSON.stringify(live));
  mkdirSync(join(root, 'earlier'));
  for (const commit of artifacts) {
    put(`earlier/${commit}/b/${commit}/main.dart.js`, 'program ' + commit);
    put(`earlier/${commit}/index.html`, 'older page');
    put(`earlier/${commit}/assets/assets/help/images/a.jpg`, 'older picture');
  }
  let warned = '';
  const call = (...args) => {
    const r = spawnSync(process.execPath,
      [script, ...args, '--build', now, '--keep', '2', '--live', join(root, 'live.json'), '--status', status], {encoding: 'utf8'});
    assert.equal(r.status, 0, r.stderr);
    warned = r.stderr;
    return r.stdout;
  };
  const site = join(root, 'site');
  try {
    body({
      site,
      warned: () => warned,
      plan: () => call('plan').split('\n').filter(Boolean),
      publish: () => call('publish', '--dir', site, '--run', '77', '--trace', join(root, 'trace.json'), '--earlier', join(root, 'earlier')),
      list: () => JSON.parse(readFileSync(join(site, 'builds.json'), 'utf8')).builds,
    });
  } finally {
    rmSync(root, {recursive: true, force: true});
  }
}

test('the two newest builds of the live site are taken, and the list names three', () => {
  const live = {builds: [entry(one, 21), entry(three, 23), entry(two, 22)]};
  withSite({live, artifacts: [two, three]}, ({site, plan, publish, list}) => {
    assert.deepEqual(plan(), [`${three} 1023`, `${two} 1022`]);
    const said = publish();
    const [first, ...earlier] = list();
    assert.deepEqual({...first, time: null}, {commit: now, run: 77, time: null, first_load_bytes: 10129454});
    assert.ok(Math.abs(Date.now() - Date.parse(first.time)) < 60000, first.time);
    assert.deepEqual(earlier, [entry(three, 23), entry(two, 22)]);
    for (const commit of [two, three]) {
      assert.equal(readFileSync(join(site, 'b', commit, 'main.dart.js'), 'utf8'), 'program ' + commit);
      assert.match(said, new RegExp(commit.slice(0, 10)));
    }
    assert.equal(readFileSync(join(site, 'index.html'), 'utf8'), 'new page', 'only the folder of a build is taken');
    assert.equal(existsSync(join(site, 'assets')), false);
  });
});

test('a build whose artifact is gone is skipped and named', () => {
  withSite({live: {builds: [entry(two, 22), entry(one, 21)]}, artifacts: [one]}, ({site, publish, list}) => {
    assert.match(publish(), new RegExp(`${two.slice(0, 10)}.*skipped`));
    assert.deepEqual(list().map((b) => b.commit), [now, one]);
    assert.equal(existsSync(join(site, 'b', two)), false);
  });
});

test('the first publication writes a list with one entry', () => {
  withSite({status: '404', live: '<html>not here</html>'}, ({plan, publish, list}) => {
    assert.deepEqual(plan(), []);
    assert.match(publish(), /first publication/);
    assert.deepEqual(list().map((b) => b.commit), [now]);
  });
});

test('a live site that does not answer stops nothing, and the summary says so', () => {
  for (const [status, live] of [['000', null], ['503', 'busy'], ['', null]]) {
    withSite({status, live}, ({plan, publish, list}) => {
      assert.deepEqual(plan(), []);
      assert.match(publish(), /did not answer.*published alone/);
      assert.deepEqual(list().map((b) => b.commit), [now]);
    });
  }
});

test('a list that cannot be read stops nothing either', () => {
  for (const live of ['<html>', '[]', 'null', '{"builds":{}}']) {
    withSite({live}, ({plan, publish, list}) => {
      assert.deepEqual(plan(), []);
      assert.match(publish(), /could not be read.*published alone/);
      assert.equal(list().length, 1);
    });
  }
});

test('an entry that is not a build never reaches the shell or the site', () => {
  const bad = [
    entry('../../etc', 24), entry(two + '; id', 24), entry(two, 24, {run: '9; id'}), entry(two, 24, {run: -1}),
    entry(two, 24, {time: 'yesterday'}), entry(two, 24, {first_load_bytes: '| x'}), null, 7,
  ];
  withSite({live: {builds: [...bad, entry(one, 21, {note: '<b>'})]}, artifacts: [one]}, ({plan, publish, list}) => {
    assert.deepEqual(plan(), [`${one} 1021`]);
    assert.match(publish(), /8 entries .* could not be read/);
    assert.deepEqual(list().slice(1), [entry(one, 21)]);
  });
});

test('the same commit published again stands in the list once', () => {
  withSite({live: {builds: [entry(now, 23), entry(two, 22), entry(two, 20), entry(one, 21)]}, artifacts: [one, two]},
    ({plan, publish, list}) => {
      assert.deepEqual(plan(), [`${two} 1022`, `${one} 1021`]);
      publish();
      assert.deepEqual(list().map((b) => b.commit), [now, two, one]);
    });
});

/// The live list with [bytes] as the first load of its newest other build.
const liveWith = (bytes) => ({builds: [
  entry(now, 24, {first_load_bytes: 1}), entry(one, 21, {first_load_bytes: 2}), entry(two, 23, {first_load_bytes: bytes}),
]});

test('the summary says how much the first download grew since the newest other build', () => {
  for (const [before, words] of [
    [10117109, '12,345 more than the build before it'],
    [10129554, '100 less than the build before it'],
    [10129454, 'as much as the build before it'],
    [10029454, '100,000 more than the build before it'],
  ]) {
    withSite({live: liveWith(before)}, ({publish, warned}) => {
      assert.ok(publish().includes(`First load: 10,129,454 bytes, ${words}.`), words);
      assert.equal(warned(), '', words);
    });
  }
});

test('a first download that grew by more than 100,000 bytes is a warning beside the summary', () => {
  withSite({live: liveWith(10029453)}, ({publish, warned}) => {
    const said = publish();
    assert.match(said, /First load: 10,129,454 bytes, 100,001 more than/);
    assert.doesNotMatch(said, /::warning/);
    assert.match(warned(), /^::warning title=First load::[^\n]*10,029,453[^\n]*10,129,454[^\n]*\n$/);
  });
});

test('without a list there is nothing to compare, and nothing warns', () => {
  withSite({status: '404', live: null}, ({publish, warned}) => {
    assert.match(publish(), /First load: 10,129,454 bytes\.\n/);
    assert.equal(warned(), '');
  });
});
