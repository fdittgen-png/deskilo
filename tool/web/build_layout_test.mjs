// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What reads a web build counts the same files in the plain layout and in the
// folder of a build: the groups of the first-load trace and the size check.
//
//   node --test tool/web/build_layout_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdirSync, mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';
import {currentFolder, plainPath, traceGroup} from './build_layout.mjs';

const sha = 'c0'.repeat(20);
const folder = `b/${sha}/`;

/// Runs [body] with a temporary folder that holds [files], removed afterwards.
async function withFiles(files, body) {
  const dir = mkdtempSync(join(tmpdir(), 'build-layout-'));
  try {
    for (const [path, content] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, path)), {recursive: true});
      writeFileSync(join(dir, path), content);
    }
    await body(dir);
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

test('a path loses the folder of its build and nothing else', () => {
  assert.equal(plainPath(`/${folder}assets/x.json`), '/assets/x.json');
  assert.equal(plainPath('/assets/x.json'), '/assets/x.json');
  assert.equal(plainPath('/b/short/x.json'), '/b/short/x.json');
  assert.equal(plainPath(`/guide/${folder}x`), `/guide/${folder}x`);
});

test('the trace groups a request the same way in both layouts', () => {
  const groups = {
    '/assets/assets/help/images/a.jpg': 'help_images',
    '/assets/assets/help/en.md': 'help_text',
    '/assets/assets/instance/bundle.json': 'instance_bundle',
    '/assets/FontManifest.json': 'other_assets',
    '/canvaskit/canvaskit.wasm': 'engine',
    '/main.dart.js': 'scripts',
    '/version.json': 'other',
  };
  for (const [path, group] of Object.entries(groups)) {
    assert.equal(traceGroup(path), group, path);
    assert.equal(traceGroup('/' + folder + path.slice(1)), group, `the folder's ${path}`);
  }
});

test('the folder of the one build is found, and two builds are refused', async () => {
  await withFiles({'main.dart.js': ''}, async (dir) => assert.equal(await currentFolder(dir), ''));
  await withFiles({[folder + 'main.dart.js']: ''}, async (dir) => assert.equal(await currentFolder(dir), folder));
  await withFiles({'index.html': ''}, (dir) => assert.rejects(currentFolder(dir), /found 0 builds/));
  await withFiles({[folder + 'main.dart.js']: '', [`b/${'d1'.repeat(20)}/main.dart.js`]: ''},
    (dir) => assert.rejects(currentFolder(dir), /found 2 builds/));
});

test('the size check counts the assets of the build in both layouts', async () => {
  const check = fileURLToPath(new URL('./size_budget_check.mjs', import.meta.url));
  const trace = {'trace.json': JSON.stringify({first_frame_bytes: 1, settled_bytes: 2})};
  for (const at of ['', folder]) {
    await withFiles({
      ...trace,
      [at + 'main.dart.js']: 'app',
      [at + 'assets/assets/help/en.md']: '1234567',
      // The copy for the guide pages is not counted as an asset of the app.
      'assets/assets/help/images/a.jpg': at === '' ? '' : 'copy',
    }, (dir) => {
      const r = spawnSync(process.execPath, [check, '--trace', join(dir, 'trace.json'), '--dir', dir], {encoding: 'utf8'});
      assert.equal(r.status, 0, r.stderr);
      assert.match(r.stdout, /on_demand_asset_bytes: 7 \//);
    });
  }
});
