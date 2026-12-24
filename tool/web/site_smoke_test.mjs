// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The smoke test of the package of www.deskilo.org, run against small fake
// packages the real tools made: it passes on builds side by side, and it is red
// on the plain layout, where a browser keeps an old script for a month.
//
//   node --test tool/web/site_smoke_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';

const repository = fileURLToPath(new URL('../../', import.meta.url));
const commit = '15ea3c2c99' + 'a'.repeat(30);

/// The files of a fake web build: path to content.
const plain = {
  'index.html': '<base href="/app/"><link rel="icon" href="favicon.png">\n<script src="boot_status.js"></script>\n' +
    '<script src="flutter_bootstrap.js" async></script>',
  'favicon.png': 'icon',
  'boot_status.js': 'status',
  'flutter_bootstrap.js': '_flutter.loader.load();',
  'version.json': '{}',
  'main.dart.js': 'app',
  'main.dart.js_1.part.js': 'part',
  'assets/FontManifest.json': '[]',
  'assets/assets/help/images/plan.jpg': 'picture',
  'assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js': 'worker',
  'canvaskit/canvaskit.js': 'engine',
  'canvaskit/canvaskit.wasm': 'engine bytes',
  'welcome/index.html': 'welcome',
  'guide/en.html': 'guide',
  'guide/setup-en.html': 'setup',
};

/// A server that answers like server.js of the package, for a checkout without the branch it lives on.
const standIn = `const fs = require('fs'), path = require('path');
const root = path.join(__dirname, 'public');
const server = require('http').createServer((req, res) => {
  let name = new URL(req.url, 'http://localhost').pathname;
  if (name === '/healthz') return res.end('ok');
  if (name === '/') return res.writeHead(302, {Location: '/welcome/#top'}).end();
  const app = name.startsWith('/app/');
  if (app) name = name.slice(4);
  if (name.endsWith('/')) name += 'index.html';
  if (app && !path.extname(name)) name = '/index.html';
  fs.readFile(path.join(root, name), (error, data) => error ? res.writeHead(404).end() : res.end(data));
});
server.listen(process.env.PORT, () => console.log('DesKilo site on ' + server.address().port));
`;

/// The server the web host runs, from its own branch where this checkout knows it.
const branch = spawnSync('git', ['show', 'origin/hosting/godaddy:server.js'], {cwd: repository, encoding: 'utf8'});
const server = branch.status === 0 ? branch.stdout : standIn;

/// Runs the tool [script] of the repository with [args]; a tool that fails ends the test.
function tool(script, ...args) {
  const run = spawnSync('node', [join(repository, script), ...args], {
    encoding: 'utf8',
    env: {PATH: process.env.PATH, SITE_URL: 'https://www.example.org', SOURCE_SHA: commit},
  });
  assert.equal(run.status, 0, run.stderr);
}

/// Smokes the package made of the fake build, after [prepare] has worked on the build and
/// [damage] on the finished package.
function smoke({prepare = () => {}, damage = () => {}}) {
  const dir = mkdtempSync(join(tmpdir(), 'site-smoke-'));
  try {
    const web = join(dir, 'web');
    const site = join(dir, 'site');
    for (const [path, content] of Object.entries(plain)) {
      mkdirSync(dirname(join(web, path)), {recursive: true});
      writeFileSync(join(web, path), content);
    }
    prepare(web);
    tool('tool/site/build_site.mjs', '--web', web, '--out', join(site, 'public'));
    writeFileSync(join(site, 'server.js'), server);
    damage(join(site, 'public'));
    const run = spawnSync('bash', [join(repository, 'scripts/godaddy_site_smoke.sh'), site, commit], {encoding: 'utf8'});
    return {status: run.status, output: run.stdout + run.stderr};
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

/// Gives the build in [web] its folder and its addresses, as the workflow does.
function sideBySide(web) {
  tool('tool/web/versioned_build.mjs', '--dir', web, '--build', commit);
  tool('tool/web/versioned_entry.mjs', '--dir', web, '--build', commit);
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
