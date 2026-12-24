// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The addresses in the entry page of a build: which get the commit, which stay
// as they are, and when nothing is written.
//
//   node --test tool/web/versioned_entry_test.mjs
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';

const script = fileURLToPath(new URL('./versioned_entry.mjs', import.meta.url));
const commit = '15ea3c2c99' + 'a'.repeat(30);

/// Gives the page [html] the addresses of [build]; answers the run and the page after it.
function stamp(html, build = commit) {
  const dir = mkdtempSync(join(tmpdir(), 'versioned-entry-'));
  try {
    writeFileSync(join(dir, 'index.html'), html);
    const run = spawnSync('node', [script, '--dir', dir, '--build', build], {encoding: 'utf8'});
    return {status: run.status, stderr: run.stderr, page: readFileSync(join(dir, 'index.html'), 'utf8')};
  } finally {
    rmSync(dir, {recursive: true, force: true});
  }
}

test('the page of the app names each of its scripts with the commit, and nothing else changes', () => {
  const page = readFileSync(new URL('../../web/index.html', import.meta.url), 'utf8');
  const run = stamp(page);
  assert.equal(run.status, 0, run.stderr);
  const scripts = [...run.page.matchAll(/<script\b[^>]*\bsrc="([^"]+)"/g)].map((match) => match[1]);
  assert.ok(scripts.includes(`flutter_bootstrap.js?v=${commit}`));
  for (const name of scripts) assert.ok(name.endsWith(`.js?v=${commit}`), name);
  assert.equal(run.page.replaceAll(`?v=${commit}`, ''), page);
});

test('a stylesheet gets the commit; the manifest, the icons, the base and other hosts stay', () => {
  const stay = '<base href="/app/"><link rel="manifest" href="manifest.json"><link rel="icon" href="favicon.png">' +
    '<script src="https://other.example/x.js"></script><script src="//other.example/y.js"></script>';
  const run = stamp(`${stay}<link rel="stylesheet"\n href='own.css'><script async src="/app/own.js"></script>`);
  assert.equal(run.page,
    `${stay}<link rel="stylesheet"\n href='own.css?v=${commit}'><script async src="/app/own.js?v=${commit}"></script>`);
});

test('it stops, with the page as it was, at a wrong commit, a page without scripts and a second run', () => {
  const page = '<script src="flutter_bootstrap.js"></script>';
  for (const [html, build, reason] of [
    [page, 'master', /named by its commit/],
    ['<p>no app</p>', commit, /names no script/],
    [stamp(page).page, commit, /has a version already/],
  ]) {
    const run = stamp(html, build);
    assert.equal(run.status, 1);
    assert.match(run.stderr, reason);
    assert.equal(run.page, html);
  }
});
