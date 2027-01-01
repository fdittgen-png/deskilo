// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Obscura tools decide without the browser. Run: node tool/web/obscura/obscura_test.mjs
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';
import { assertChecksum, RELEASES, releaseFor, VERSION } from './mcp.mjs';
import { serveBuild, withScript } from './serve.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'obscura-test-'));
let passed = 0;
const test = async (name, body) => {
  try { await body(); passed++; } catch (e) { console.error('FAIL ' + name + ': ' + e.message); process.exitCode = 1; }
};

await test('every machine gets the pinned release, each with a checksum of its own', () => {
  for (const key of Object.keys(RELEASES)) {
    const { url, sha256 } = releaseFor(...key.split('-'));
    assert.ok(url.startsWith('https://github.com/h4ckf0r0day/obscura/releases/download/v' + VERSION + '/obscura-'));
    assert.match(sha256, /^[0-9a-f]{64}$/);
  }
  assert.equal(new Set(Object.values(RELEASES).map(([, sum]) => sum)).size, Object.keys(RELEASES).length);
  assert.throws(() => releaseFor('sunos', 'x64'), /no release for sunos-x64/);
});

await test('a file with another checksum is refused', () => {
  const file = path.join(scratch, 'archive');
  fs.writeFileSync(file, 'abc');
  assertChecksum(file, 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  assert.throws(() => assertChecksum(file, '0'.repeat(64)), /expected 000/);
});

await test('the script stands before the app, whatever signs it holds', () => {
  assert.equal(withScript('<head><script src="a.js">', "'$&'"), "<head><script>'$&'</script><script src=\"a.js\">");
  assert.throws(() => withScript('<html>', ''), /no <head>/);
});

await test('the app is served with the script, its files as they are, and nothing outside the build', async () => {
  const web = path.join(scratch, 'web');
  fs.mkdirSync(web);
  await assert.rejects(serveBuild(web), /no web build/);
  fs.writeFileSync(path.join(web, 'index.html'), '<head></head>');
  fs.writeFileSync(path.join(web, 'privacy.html'), '<head></head>');
  const { port, close } = await serveBuild(web);
  const get = async (address) => (await fetch('http://127.0.0.1:' + port + address)).text();
  assert.match(await get('/'), /window\.desk = /);
  assert.match(await get('/a/page/of/the/app'), /window\.desk = /);
  assert.equal(await get('/privacy.html'), '<head></head>');
  assert.equal((await fetch('http://127.0.0.1:' + port + '/%2e%2e%2farchive')).status, 404);
  close();
});

await test('a browser with a complete OffscreenCanvas keeps its own', () => {
  class OffscreenCanvas { addEventListener() {} }
  const window = { OffscreenCanvas };
  vm.runInNewContext(fs.readFileSync(path.join(here, 'page.js'), 'utf8'), { window });
  assert.equal(window.OffscreenCanvas, OffscreenCanvas);
  assert.deepEqual(Object.keys(window.desk), ['settle', 'ready', 'tap', 'fill']);
});

fs.rmSync(scratch, { recursive: true, force: true });
if (!process.exitCode) console.log(passed + ' tests passed');
process.exit();
