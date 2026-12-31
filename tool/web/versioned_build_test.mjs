// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The move of a web build into a folder of its own, over a small fake build:
// what moves, what is copied back for the pages outside the app, which
// addresses the loader is given, and every reason to stop with nothing moved.
//
//   node --test tool/web/versioned_build_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';
import vm from 'node:vm';
import {gunzipSync} from 'node:zlib';

const script = fileURLToPath(new URL('./versioned_build.mjs', import.meta.url));
const sha = '15ea3c2c99' + 'a'.repeat(30);
const worker = 'assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js';

/// The end of the start file as Flutter generates it.
const bootstrap = `(()=>{/* the loader itself */})();
_flutter.buildConfig = {"engineRevision":"af7e","builds":[{"compileTarget":"dart2js","renderer":"canvaskit","mainJsPath":"main.dart.js"},{}],"useLocalCanvasKit":true};

_flutter.loader.load();
`;

/// The files of a fake build: path to content.
const plain = {
  'index.html': '<base href="/deskilo/">',
  'flutter.js': 'loader',
  'flutter_bootstrap.js': bootstrap,
  'version.json': '{"version":"3.0.0"}',
  'main.dart.js': 'app',
  'main.dart.js_1.part.js': 'demo',
  'main.dart.js_12.part.js': 'help',
  'main.dart.js.map': 'map',
  'assets/AssetManifest.bin.json': 'manifest',
  'assets/assets/help/images/plan.jpg': 'picture',
  'assets/assets/help/en.md': 'text',
  [worker]: 'worker',
  'canvaskit/canvaskit.js': 'engine',
  'canvaskit/canvaskit.wasm': 'engine bytes',
  'guide/en.html': 'guide',
};

/// Runs [body] with a fake build in a temporary folder, removed afterwards.
function withBuild(changes, body) {
  const dir = mkdtempSync(join(tmpdir(), 'versioned-build-'));
  try {
    for (const [path, content] of Object.entries({...plain, ...changes})) {
      if (content === null) continue;
      mkdirSync(dirname(join(dir, path)), {recursive: true});
      writeFileSync(join(dir, path), content);
    }
    body(dir);
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

/// Runs the script on [dir] as the workflow does.
const run = (dir, build = sha) =>
  spawnSync(process.execPath, [script, '--dir', dir, '--build', build], {encoding: 'utf8'});

/// The settings the start file of [dir] gives the loader on a page at [baseURI].
function settings(dir, baseURI) {
  const calls = [];
  const context = {_flutter: {loader: {load: (options) => calls.push(options)}}, document: {baseURI}, URL};
  vm.runInNewContext(readFileSync(join(dir, 'flutter_bootstrap.js'), 'utf8'), context);
  assert.equal(calls.length, 1);
  return calls[0].config;
}

/// Runs the script on a build with [changes] and expects it to stop with a
/// sentence that matches [says], the build untouched.
const stops = (changes, says, build = sha) => withBuild(changes, (dir) => {
  const start = join(dir, 'flutter_bootstrap.js');
  const before = existsSync(start) ? readFileSync(start, 'utf8') : null;
  const r = run(dir, build);
  assert.notEqual(r.status, 0, r.stdout);
  assert.match(r.stderr, says);
  assert.doesNotMatch(r.stderr, /\n\s+at /, 'a sentence, no stack trace');
  assert.equal(existsSync(join(dir, 'main.dart.js')), changes['main.dart.js'] !== null, 'nothing was moved');
  if (before !== null) assert.equal(readFileSync(start, 'utf8'), before);
});

test('the program, its parts, the assets and the engine move into the folder of the build', () => withBuild({}, (dir) => {
  const r = run(dir);
  assert.equal(r.status, 0, r.stderr);
  for (const path of ['main.dart.js', 'main.dart.js_1.part.js', 'main.dart.js_12.part.js', 'main.dart.js.map',
    'assets/AssetManifest.bin.json', 'assets/assets/help/en.md', 'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm']) {
    assert.equal(readFileSync(join(dir, 'b', sha, path), 'utf8'), plain[path], path);
    assert.equal(existsSync(join(dir, path)), false, `${path} is gone from the root`);
  }
  for (const path of ['index.html', 'flutter.js', 'guide/en.html']) {
    assert.equal(readFileSync(join(dir, path), 'utf8'), plain[path], `${path} stays as it was`);
  }
}));

test('the guide pictures, the notification worker and the version are in both places', () => withBuild({}, (dir) => {
  assert.equal(run(dir).status, 0);
  for (const path of ['assets/assets/help/images/plan.jpg', worker, 'version.json']) {
    assert.equal(readFileSync(join(dir, path), 'utf8'), plain[path], path);
    assert.equal(readFileSync(join(dir, 'b', sha, path), 'utf8'), plain[path], `b/${path}`);
  }
}));

test('the loader is given whole addresses under the base of the page', () => withBuild({}, (dir) => {
  assert.equal(run(dir).status, 0);
  // A page opened at /deskilo/money/invoices/1 has this same base address.
  const config = settings(dir, 'https://example.org/deskilo/');
  assert.equal(config.entrypointBaseUrl, `https://example.org/deskilo/b/${sha}/`);
  assert.equal(config.assetBase, `https://example.org/deskilo/b/${sha}/`);
  assert.equal(config.canvasKitBaseUrl, `https://example.org/deskilo/b/${sha}/canvaskit/`);
  assert.equal(settings(dir, 'http://127.0.0.1:8080/').assetBase, `http://127.0.0.1:8080/b/${sha}/`);
}));

test('the start file says how large the files of the start are, unpacked, before the loader begins', () =>
  withBuild({'canvaskit/chromium/canvaskit.js': 'small engine', 'canvaskit/chromium/canvaskit.wasm': 'small'}, (dir) => {
    assert.equal(run(dir).status, 0);
    let sizes;
    const flutter = {loader: {load: () => { sizes = flutter.deskiloSizes; }}};
    vm.runInNewContext(readFileSync(join(dir, 'flutter_bootstrap.js'), 'utf8'),
      {_flutter: flutter, document: {baseURI: 'https://example.org/'}, URL});
    assert.deepEqual({...sizes}, {
      'main.dart.js': 3, 'canvaskit/canvaskit.js': 6, 'canvaskit/canvaskit.wasm': 12,
      'canvaskit/chromium/canvaskit.js': 12, 'canvaskit/chromium/canvaskit.wasm': 5,
    });
  }));

/// What the build of this repository has beside the plain one: a start file that waits for what arrives, and a policy.
const counting = {
  'flutter_bootstrap.js': bootstrap.replace('_flutter.loader.load();', 'window.deskiloBootStatus?.page?.follow(_flutter);\n_flutter.loader.load();'),
  'index.html': `<base href="/deskilo/"><meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'">`,
};

test('the program also lies there in packed pieces that make it whole, and the page may run just this text', () => {
  const program = 'x'.repeat(1 << 20) + 'y'.repeat((1 << 20) + 7);
  withBuild({...counting, 'main.dart.js': program}, (dir) => {
    const r = run(dir);
    assert.equal(r.status, 0, r.stderr);
    const pieces = join(dir, 'b', sha, 'main.dart.js.pieces');
    assert.deepEqual(readdirSync(pieces).sort(), ['0.bin', '1.bin', '2.bin']);
    assert.equal([0, 1, 2].map((n) => gunzipSync(readFileSync(join(pieces, `${n}.bin`))).toString()).join('') === program, true);
    assert.match(readFileSync(join(dir, 'flutter_bootstrap.js'), 'utf8'), /_flutter\.deskiloPiece = 1048576;/);
    const sum = createHash('sha256').update(program).digest('base64');
    assert.ok(readFileSync(join(dir, 'index.html'), 'utf8').includes(`script-src 'self' 'wasm-unsafe-eval' 'sha256-${sum}'; style-src 'self'`));
  });
});

test('a build of an earlier commit gets no pieces and keeps its page', () => withBuild({}, (dir) => {
  assert.equal(run(dir).status, 0);
  assert.equal(existsSync(join(dir, 'b', sha, 'main.dart.js.pieces')), false);
  assert.match(readFileSync(join(dir, 'flutter_bootstrap.js'), 'utf8'), /_flutter\.deskiloPiece = 0;/);
}));

test('it stops when the page does not say which scripts it runs', () => {
  stops({...counting, 'index.html': plain['index.html']}, /script-src 'self' 'wasm-unsafe-eval' exactly once in index\.html/);
});

test('it stops when the call of the loader is not there exactly once', () => {
  stops({'flutter_bootstrap.js': bootstrap.replace('_flutter.loader.load();', '')}, /_flutter\.loader\.load\(\).*found it 0 times/);
  stops({'flutter_bootstrap.js': bootstrap + '_flutter.loader.load();\n'}, /found it 2 times/);
  stops({'flutter_bootstrap.js': bootstrap.replace('load();', 'load({config: {}});')}, /found it 0 times/);
  stops({'flutter_bootstrap.js': bootstrap + '_flutter.loader.load({config: {}});\n'}, /found it 2 times/);
});

test('it stops when a file it has to move or copy is missing', () => {
  stops({'main.dart.js': null}, /main\.dart\.js/);
  stops({'flutter_bootstrap.js': null}, /flutter_bootstrap\.js/);
  stops({'canvaskit/canvaskit.js': null, 'canvaskit/canvaskit.wasm': null}, /canvaskit/);
  stops({'assets/assets/help/images/plan.jpg': null}, /assets\/assets\/help\/images/);
  stops({[worker]: null}, /notifications_service_worker\.js/);
  stops({'version.json': null}, /version\.json/);
});

test('it stops when the folder of the build is there already', () => {
  stops({[`b/${sha}/main.dart.js`]: 'older'}, /is there already/);
  withBuild({}, (dir) => {
    assert.equal(run(dir).status, 0);
    assert.notEqual(run(dir).status, 0, 'a second run changes nothing');
  });
});

test('it takes only a whole commit as the name of the build', () => {
  stops({}, /40 characters/, '15ea3c2c99');
  stops({}, /40 characters/, '../' + 'a'.repeat(37));
});
