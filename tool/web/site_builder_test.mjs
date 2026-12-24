// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The builder of www.deskilo.org over a small fake web build: which links it
// points at the site, which files it leaves alone, and when it stops.
//
//   node --test tool/web/site_builder_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';

const script = fileURLToPath(new URL('../site/build_site.mjs', import.meta.url));
const commit = '15ea3c2c99' + 'a'.repeat(30);
const pages = 'https://fdittgen-png.github.io/deskilo/';

/// The files of a fake web build: path to content.
const plain = {
  'index.html': `<base href="/app/"><a href="${pages}">app</a><script src="flutter_bootstrap.js" async></script>`,
  'flutter_bootstrap.js': `start("${pages}");`,
  'boot_status.js': `report("${pages}")`,
  'flutter.js': 'loader',
  'manifest.json': `{"start_url":"${pages}"}`,
  'version.json': '{"version":"3.0.0"}',
  'main.dart.js': `app("${pages}")`,
  'assets/assets/help/images/plan.jpg': 'picture',
  'assets/assets/help/en.json': `{"link":"${pages}guide/en.html"}`,
  'canvaskit/canvaskit.js': 'engine',
  'welcome/index.html': `<link rel="stylesheet" href="style.css"><script src="../product.js"></script>
<script src="/absolute.js"></script><script src="../product.js?v=1"></script>
<a href="${pages}guide/en.html">guide</a> <a href="${pages}#/demo">demo</a>`,
  'welcome/style.css': 'body {}',
  'product.js': `open("${pages}product.html")`,
  'guide/en.html': '<img src="../assets/assets/help/images/plan.jpg">',
  'guide/setup-en.html': '<a href="Guide-de-demarrage#start">fr</a>',
  'guide/setup-fr.html': 'fr',
};

/// Runs [body] with a temporary folder that holds the fake build in web/, removed afterwards.
function withBuild(changes, body) {
  const dir = mkdtempSync(join(tmpdir(), 'site-builder-'));
  try {
    put(join(dir, 'web'), {...plain, ...changes});
    body(dir);
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

/// Writes [files], path to content, under [dir]; a content of null leaves the file out.
function put(dir, files) {
  for (const [path, content] of Object.entries(files)) {
    if (content === null) continue;
    mkdirSync(dirname(join(dir, path)), {recursive: true});
    writeFileSync(join(dir, path), content);
  }
}

/// Builds the site from web/ to public/ in [dir].
function build(dir, args = [], env = {}) {
  return spawnSync('node', [script, '--web', join(dir, 'web'), '--out', join(dir, 'public'), ...args], {
    encoding: 'utf8',
    env: {PATH: process.env.PATH, SITE_URL: 'https://www.example.org/', SOURCE_SHA: commit, ...env},
  });
}

/// The text of the served file [path] in [dir].
const served = (dir, path) => readFileSync(join(dir, 'public', path), 'utf8');

test('links written for GitHub Pages lead to the site and its app', () => withBuild({}, (dir) => {
  const run = build(dir);
  assert.equal(run.status, 0, run.stderr);
  assert.match(served(dir, 'welcome/index.html'), /href="https:\/\/www\.example\.org\/guide\/en\.html"/);
  assert.match(served(dir, 'welcome/index.html'), /href="https:\/\/www\.example\.org\/app\/#\/demo"/);
  assert.equal(served(dir, 'product.js'), 'open("https://www.example.org/product.html")');
  assert.equal(served(dir, 'guide/setup-en.html'), '<a href="setup-fr.html#start">fr</a>');
}));

test('the information pages name their own scripts and stylesheets with the build', () => withBuild({}, (dir) => {
  assert.equal(build(dir).status, 0);
  const page = served(dir, 'welcome/index.html');
  assert.match(page, /href="style\.css\?v=15ea3c2c"/);
  assert.match(page, /src="\.\.\/product\.js\?v=15ea3c2c"/);
  assert.match(page, /src="\/absolute\.js"/, 'an address of another part of the host stays');
  assert.match(page, /src="\.\.\/product\.js\?v=1"/, 'an address with a stamp keeps it');
}));

test('the files the offline copy has a checksum of are not touched', () => withBuild({}, (dir) => {
  assert.equal(build(dir).status, 0);
  for (const path of ['index.html', 'boot_status.js', 'flutter_bootstrap.js', 'flutter.js', 'manifest.json', 'version.json', 'main.dart.js',
    'assets/assets/help/en.json', 'canvaskit/canvaskit.js']) {
    assert.equal(served(dir, path), plain[path], path);
  }
}));

test('a picture that is not there is refused by name', () => withBuild({'assets/assets/help/images/plan.jpg': null}, (dir) => {
  const run = build(dir);
  assert.equal(run.status, 1);
  assert.match(run.stderr, /guide\/en\.html -> \.\.\/assets\/assets\/help\/images\/plan\.jpg/);
}));

test('a folder that is no web build is refused and the site stays as it was', () => withBuild({'welcome/index.html': null}, (dir) => {
  put(join(dir, 'public'), {'index.html': 'the site of yesterday'});
  const run = build(dir);
  assert.equal(run.status, 2);
  assert.match(run.stderr, /welcome\/index\.html missing/);
  assert.equal(served(dir, 'index.html'), 'the site of yesterday');
}));

test('the site is built new: a page of yesterday goes, and BUILD.txt names the commit', () => withBuild({}, (dir) => {
  put(join(dir, 'public'), {'gone.html': 'old'});
  assert.equal(build(dir).status, 0);
  assert.equal(existsSync(join(dir, 'public/gone.html')), false);
  assert.match(served(dir, 'BUILD.txt'), new RegExp(`^source: fdittgen-png/deskilo@${commit}$`, 'm'));
  assert.match(served(dir, 'BUILD.txt'), /^mode: pages \+ web app$/m);
}));
