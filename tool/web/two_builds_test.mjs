// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person who comes back to www.deskilo.org after a publication, in a real browser. A small
// fake build goes through the real tools twice, for two commits, and is served by the server of
// the package behind a host that lets browsers keep every script and stylesheet for 31 days.
// Each script of the fake says which build it is of. The same with the plain layout, where all
// builds have the same addresses, runs the old program: that proves the test.
//
//   node --test tool/web/two_builds_test.mjs
//   (BROWSER_EXECUTABLE names a browser that is there already; SITE_SERVER a server.js)
import assert from 'node:assert/strict';
import {mkdtempSync, rmSync} from 'node:fs';
import {createServer, request as ask} from 'node:http';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {test} from 'node:test';
import {chromium} from 'playwright';
import {fakeBuild, hostServer, pack, serve, sideBySide, writeFiles} from './site_fixture.mjs';

const [first, second] = ['1', '2'].map((digit) => digit.repeat(40));
const monthLong = 'public, max-age=2678400';
const skip = hostServer ? false : 'this checkout does not know the branch hosting/godaddy, where server.js of the package lives';

/// The scripts and the stylesheet of the build called [name]. Each script notes in the page
/// that it ran; the program loads one part at once and another when the page asks for it.
function filesOf(name) {
  const ran = (path) => `(window.ran = window.ran || []).push('${path} of ${name}');\n`;
  return {
    ...fakeBuild,
    'index.html': `<base href="/app/"><link rel="stylesheet" href="app.css">
<script src="boot_status.js"></script><script src="flutter_bootstrap.js" async></script>`,
    'app.css': `:root { --build: ${name}; }`,
    'boot_status.js': ran('boot_status.js'),
    'flutter_bootstrap.js': ran('flutter_bootstrap.js') + `var _flutter = {loader: {load: function (options) {
  var program = document.createElement('script');
  program.src = new URL('main.dart.js', options ? options.config.entrypointBaseUrl : document.baseURI).href;
  document.body.append(program);
}}};
_flutter.loader.load();`,
    'main.dart.js': ran('main.dart.js') + `(function (program) {
  window.loadPart = function (number) {
    return new Promise(function (loaded, failed) {
      var part = document.createElement('script');
      part.src = program + '_' + number + '.part.js';
      part.onload = loaded;
      part.onerror = failed;
      document.body.append(part);
    });
  };
  window.loadPart(1).then(function () { window.started = true; });
})(document.currentScript.src);`,
    'main.dart.js_1.part.js': ran('part 1'),
    'main.dart.js_2.part.js': ran('part 2'),
  };
}

/// The host in front of the package: it passes every request on to the server [target] answers
/// and puts its own 31 days on scripts and stylesheets, whatever that server says.
async function hostInFrontOf(target) {
  const host = createServer((req, res) => {
    const passed = ask(target() + req.url, {method: req.method, headers: req.headers}, (answer) => {
      const kept = /\.(js|css)$/.test(new URL(req.url, 'http://host').pathname);
      res.writeHead(answer.statusCode, {...answer.headers, ...(kept ? {'cache-control': monthLong} : {})});
      answer.pipe(res);
    });
    passed.on('error', () => res.destroy());
    req.pipe(passed);
  });
  await new Promise((ready) => host.listen(0, '127.0.0.1', ready));
  return {
    base: `http://127.0.0.1:${host.address().port}`,
    stop: () => { host.closeAllConnections(); host.close(); },
  };
}

/// What ran in [page], and the build its stylesheet is of.
const seenIn = (page) => page.evaluate(() => ({
  ran: window.ran,
  style: getComputedStyle(document.documentElement).getPropertyValue('--build').trim(),
}));

/// Opens the app of the site at [base] in a new tab of [profile] and waits until its program has started.
async function open(profile, base) {
  const page = await profile.newPage();
  await page.goto(`${base}/app/`);
  await page.waitForFunction(() => window.started === true, null, {timeout: 15000});
  return page;
}

/// Opens the app with the first build, puts the second in its place, lets the open tab ask for a
/// late part and opens the app again in the same profile. [layOut] lays out each build as the
/// workflow does. Answers what each of the three saw.
async function visitTwice(layOut) {
  const dir = mkdtempSync(join(tmpdir(), 'two-builds-'));
  const site = join(dir, 'site');
  let [server, host, profile] = [];
  /// Puts the build of [commit], called [name], in the place of what is there.
  const publish = async (commit, name) => {
    const web = join(dir, name);
    writeFiles(web, filesOf(name));
    layOut(web, commit);
    pack(web, site, commit);
    server?.stop();
    server = await serve(site);
  };
  try {
    await publish(first, 'first');
    host = await hostInFrontOf(() => server.base);
    profile = await chromium.launchPersistentContext(join(dir, 'profile'),
      process.env.BROWSER_EXECUTABLE ? {executablePath: process.env.BROWSER_EXECUTABLE} : {});
    const old = await open(profile, host.base);
    const before = await seenIn(old);
    await publish(second, 'second');
    await old.evaluate(() => window.loadPart(2));
    const late = (await seenIn(old)).ran.at(-1);
    const after = await seenIn(await open(profile, host.base));
    const kept = (await fetch(`${host.base}/app/boot_status.js`)).headers.get('cache-control');
    return {before, late, after, kept};
  } finally {
    await profile?.close();
    host?.stop();
    server?.stop();
    rmSync(dir, {recursive: true, force: true});
  }
}

/// What a tab saw that ran nothing but the build called [name].
const only = (name) => ({
  ran: ['boot_status.js', 'flutter_bootstrap.js', 'main.dart.js', 'part 1'].map((path) => `${path} of ${name}`),
  style: name,
});

test('a returning browser runs only the second build, and the open tab still finds its late part', {skip}, async () => {
  const {before, late, after, kept} = await visitTwice(sideBySide);
  assert.equal(kept, monthLong, 'the host in front lets a browser keep the scripts');
  assert.deepEqual(before, only('first'));
  assert.equal(late, 'part 2 of first');
  assert.deepEqual(after, only('second'));
});

test('the plain layout runs the old program in the returning browser, and mixes two builds in the open tab', {skip}, async () => {
  const {before, late, after} = await visitTwice(() => {});
  assert.deepEqual(before, only('first'));
  assert.equal(late, 'part 2 of second');
  assert.deepEqual(after, only('first'));
});
