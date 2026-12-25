// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check that a site serves the files that were built: it asks a small server
// for every file of a list, and names each one that is missing or another.
//
//   node --test tool/web/check_files_test.mjs
import assert from 'node:assert/strict';
import {execFile} from 'node:child_process';
import {createHash} from 'node:crypto';
import {mkdtempSync, rmSync, writeFileSync} from 'node:fs';
import {createServer} from 'node:http';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';

const script = fileURLToPath(new URL('../site/check_files.mjs', import.meta.url));
const program = `b/${'1'.repeat(40)}/main.dart.js`;

/// The files of a small site, path to content; one name needs an escape in its address.
const built = {
  'index.html': 'the app',
  'boot_status.js': 'status',
  [program]: 'the program',
  'welcome/index.html': 'welcome',
  'guide/a picture 100%.png': 'picture',
};

/// The SHA-256 of [data] in hex.
const sha256 = (data) => createHash('sha256').update(data).digest('hex');

/// The list of [files] in the form of FILES.txt.
const listOf = (files) => Object.entries(files)
  .map(([path, content]) => `${sha256(content)}  ${Buffer.byteLength(content)}  ${path}\n`).join('');

/// The line of BUILD.txt about [list].
const noteOf = (list) => `mode: pages + web app\nfiles: ${list.split('\n').length - 1} sha256:${sha256(list)}\n`;

/// Checks a server that holds [served] against [list] and [note]; answers the exit code, what
/// was printed and the addresses that were asked for. The first [dropped] requests get no answer, the first [refused]
/// ones are too many for the server, which asks for a rest of [rest] seconds.
async function check({served = built, list = listOf(built), note = noteOf(list), args = [], base = null, dropped = 0,
  refused = 0, rest = '0'}) {
  const dir = mkdtempSync(join(tmpdir(), 'check-files-'));
  const asked = [];
  const server = createServer((req, res) => {
    if (dropped-- > 0) return req.socket.destroy();
    if (refused-- > 0) return res.writeHead(429, {'Retry-After': rest}).end('Too many requests');
    asked.push(req.url);
    // The files of the app lie at the root of the package and answer under /app/ too.
    const content = served[decodeURIComponent(req.url).replace(/^\/(app\/)?/, '')];
    if (content === undefined) return res.writeHead(404).end('Not found');
    res.end(content);
  });
  await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
  try {
    writeFileSync(join(dir, 'FILES.txt'), list);
    writeFileSync(join(dir, 'BUILD.txt'), note);
    return await new Promise((ok) => execFile('node', [script, '--base', base ?? `http://127.0.0.1:${server.address().port}`,
      '--list', join(dir, 'FILES.txt'), '--note', join(dir, 'BUILD.txt'), ...args],
    (error, stdout, stderr) => ok({status: error ? error.code : 0, output: stdout + stderr, asked})));
  } finally {
    server.close();
    rmSync(dir, {recursive: true, force: true});
  }
}

test('a site that serves every file as it was built passes', async () => {
  const run = await check({});
  assert.equal(run.status, 0, run.output);
  assert.match(run.output, /5 files/);
});

test('a file of the app is asked for where the app asks for it, a page where a person opens it', async () => {
  const {asked} = await check({});
  assert.deepEqual(asked.sort(), ['/app/boot_status.js', '/app/index.html', `/app/${program}`,
    '/guide/a%20picture%20100%25.png', '/welcome/index.html'].sort());
});

test('one byte other is a fault, named with its path', async () => {
  const run = await check({served: {...built, [program]: 'the Program'}});
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, new RegExp(`${program}: .*another`));
});

test('all files are looked at before it ends: missing, longer, shorter and other are all named', async () => {
  const served = {...built, 'index.html': 'the app and more', 'welcome/index.html': 'wel', 'boot_status.js': 'Status'};
  delete served[program];
  const run = await check({served, args: ['--at-once', '1']});
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, new RegExp(`${program}: .*404`));
  assert.match(run.output, /index\.html: longer/);
  assert.match(run.output, /welcome\/index\.html: shorter/);
  assert.match(run.output, /boot_status\.js: .*another/);
  assert.match(run.output, /4 of 5 files/);
});

test('a file that is not in the list is no fault', async () => {
  const run = await check({served: {...built, 'extra.html': 'of the host'}});
  assert.equal(run.status, 0, run.output);
});

test('a list that is not the one BUILD.txt names is refused, and the files are still looked at', async () => {
  const run = await check({note: noteOf('another list\n'), served: {...built, 'boot_status.js': 'Status'}});
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, /FILES\.txt is not the list BUILD\.txt names/);
  assert.match(run.output, /boot_status\.js: .*another/);
});

test('an empty list, a line that is no file and a wrong call check nothing and say so', async () => {
  for (const list of ['', 'no file\n', `${sha256('x')}  1  ../server.js\n`]) {
    const run = await check({list});
    assert.equal(run.status, 1, run.output);
    assert.match(run.output, /not a list of files/);
    assert.deepEqual(run.asked, []);
  }
  for (const wrong of [{args: ['--at-once', '0']}, {base: 'ftp://www.example.org'}, {base: 'the site'}]) {
    const run = await check(wrong);
    assert.equal(run.status, 2, run.output);
    assert.deepEqual(run.asked, []);
  }
});

test('a connection that breaks once is tried again', async () => {
  const run = await check({dropped: 1, args: ['--at-once', '1']});
  assert.equal(run.status, 0, run.output);
});

test('a server that asks for a rest gets it, and its files are no fault', async () => {
  const start = Date.now();
  const run = await check({refused: 3, rest: '1', args: ['--at-once', '2']});
  assert.equal(run.status, 0, run.output);
  assert.match(run.output, /asks for a rest of 1 s/);
  assert.match(run.output, /5 files are served/);
  assert.ok(Date.now() - start >= 1000, 'it waited as long as it was asked to');
});

test('a server that refuses without an end is not waited for without an end', async () => {
  const run = await check({refused: Infinity});
  assert.equal(run.status, 1, run.output);
  assert.match(run.output, /index\.html: still refused as one request too many after 10 rests/);
  assert.match(run.output, /5 of 5 files/);
});
