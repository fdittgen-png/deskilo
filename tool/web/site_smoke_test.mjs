// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The smoke test of the package of www.deskilo.org, run against small fake
// packages the real tools made: it passes on builds side by side, and it is red
// on the plain layout, where a browser keeps an old script for a month.
//
//   node --test tool/web/site_smoke_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {copyFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {test} from 'node:test';
import {commit, fakeBuild, pack, repository, sideBySide, writeFiles} from './site_fixture.mjs';

/// Smokes the package made of the fake build, after [prepare] has worked on the build and
/// [damage] on the finished package. [script] is the check that runs over it.
function smoke({prepare = () => {}, damage = () => {}, script = 'scripts/godaddy_site_smoke.sh'}) {
  const dir = mkdtempSync(join(tmpdir(), 'site-smoke-'));
  try {
    const web = join(dir, 'web');
    const site = join(dir, 'site');
    writeFiles(web, fakeBuild);
    prepare(web);
    pack(web, site);
    damage(join(site, 'public'));
    const run = spawnSync('bash', [resolve(repository, script), site, commit], {encoding: 'utf8'});
    return {status: run.status, output: run.stdout + run.stderr};
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

/// Changes the first byte of the file [path] and leaves its length.
function changeByte(path) {
  const bytes = readFileSync(path);
  bytes[0] ^= 1;
  writeFileSync(path, bytes);
}

test('the package with the build in its own folder passes', () => {
  const run = smoke({prepare: sideBySide});
  assert.equal(run.status, 0, run.output);
  assert.match(run.output, new RegExp(`/app/b/${commit}/main\\.dart\\.js_1\\.part\\.js -> 200`));
});

test('the plain layout is refused: its scripts have the same address in every build', () => {
  const run = smoke({});
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, /boot_status\.js: the app entry names it without the commit/);
});

test('one script without the commit is enough to refuse', () => {
  const run = smoke({
    prepare: sideBySide,
    damage: (site) => {
      const page = readFileSync(join(site, 'index.html'), 'utf8');
      writeFileSync(join(site, 'index.html'), page.replace(`flutter_bootstrap.js?v=${commit}`, `flutter_bootstrap.js?v=${commit.slice(0, 8)}`));
    },
  });
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, /flutter_bootstrap\.js\?v=15ea3c2c: the app entry names it without the commit/);
});

test('a build without its program, a part or its assets is refused', () => {
  for (const path of ['main.dart.js', 'main.dart.js_1.part.js', 'assets/FontManifest.json']) {
    const run = smoke({prepare: sideBySide, damage: (site) => rmSync(join(site, 'b', commit, path))});
    assert.equal(run.status, 1, run.output);
    assert.match(run.output, new RegExp(path === 'main.dart.js_1.part.js' ? 'no part of the program' : `${path}: expected 200`));
  }
});

test('every served file is the built one: a changed byte, a file that is gone and another list are refused', () => {
  const plan = 'assets/assets/help/images/plan.jpg';
  const damages = [
    [(site) => changeByte(join(site, plan)), /plan\.jpg: another content than built/],
    [(site) => changeByte(join(site, 'guide/en.html')), /guide\/en\.html: another content than built/],
    [(site) => rmSync(join(site, 'favicon.png')), /favicon\.png: expected 200, got 404/],
    [(site) => changeByte(join(site, 'FILES.txt')), /not a list of files|FILES\.txt is not the list/],
  ];
  for (const [damage, named] of damages) {
    const run = smoke({prepare: sideBySide, damage});
    assert.equal(run.status, 1, run.output);
    assert.match(run.output, named);
  }
});

const refuses = 'scripts/godaddy_site_smoke_refuses.sh';

test('the second pass exchanges the program in a copy, sees the refusal and leaves the package alone', () => {
  const run = smoke({prepare: sideBySide, script: refuses});
  assert.equal(run.status, 0, run.output);
  assert.match(run.output, /refuses the package/);
  const again = smoke({prepare: sideBySide, script: refuses, damage: (site) => rmSync(join(site, 'guide/en.html'))});
  assert.equal(again.status, 1, 'a package that is red for another reason proves nothing');
  assert.match(again.output, /but not because/);
});

test('the second pass is red when the smoke test stays green', () => {
  const dir = mkdtempSync(join(tmpdir(), 'smoke-refuses-'));
  try {
    copyFileSync(join(repository, refuses), join(dir, 'refuses.sh'));
    writeFileSync(join(dir, 'godaddy_site_smoke.sh'), 'exit 0\n');
    const run = smoke({prepare: sideBySide, script: join(dir, 'refuses.sh')});
    assert.equal(run.status, 1, run.output);
    assert.match(run.output, /stayed green although b\/15ea3c2c99a+\/main\.dart\.js was exchanged/);
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
});
