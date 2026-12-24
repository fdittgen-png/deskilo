// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The offline copy of a real web build, the way a person uses it: opens the task workbench,
// taps "keep", loses the network and opens the workbench again. task_offline_probe.mjs runs it
// with --site; no server but this machine is reached.
import assert from 'node:assert/strict';
import {createReadStream} from 'node:fs';
import {readFile} from 'node:fs/promises';
import {createServer} from 'node:http';
import {basename, extname, join} from 'node:path';
import {appDriver, fileOf} from './app_driver.mjs';
import {wordsFrom} from './demo_smoke.mjs';

/// The address the app gives the workbench, below its entry page (recorder_addresses.dart).
const workbench = '#/task-workbench';

/// How long the first page may take, and how long the browser may take to fetch and check the copy.
const patience = {page: 60000, copy: 180000};

const types = {'.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png', '.css': 'text/css'};

/// Serves the build in [dir] below the path [base] as the host does: an address of the app
/// without a file gets the entry page, a missing file a 404. Nothing may be kept by the browser
/// itself, so that what opens later comes from the offline copy. cut() takes the network away.
async function serveBelow(dir, base) {
  let there = true;
  const server = createServer((request, response) => {
    if (!there) return request.socket.destroy();
    const path = new URL(request.url, 'http://host').pathname;
    const file = path.startsWith(base) ? fileOf(dir, path.slice(base.length)) : null;
    const isEntry = file && basename(file) === 'index.html';
    if (!file || (isEntry && !['', '.html'].includes(extname(path)))) return response.writeHead(404).end();
    response.writeHead(200, {'Content-Type': types[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'no-store'});
    createReadStream(file).pipe(response);
  });
  await new Promise((ready, failed) => { server.once('error', failed); server.listen(0, '127.0.0.1', ready); });
  return {
    site: `http://127.0.0.1:${server.address().port}${base}`,
    cut: () => { there = false; server.closeAllConnections(); },
    close: () => { server.closeAllConnections(); server.close(); },
  };
}

/// Opens the workbench of [site] in a new tab of [context] and waits until its [title] is
/// there and the page's own box "Opening DesKilo" is gone; answers the tab and its driver.
async function openWorkbench(context, site, title) {
  const page = await context.newPage();
  const app = appDriver(() => page);
  await page.goto(site + workbench, {waitUntil: 'commit', timeout: patience.page});
  await page.waitForSelector('flt-semantics-placeholder', {state: 'attached', timeout: patience.page});
  await app.showWords();
  await app.see(title, {timeout: patience.page}).catch(async (error) => {
    throw new Error(`${error.message}; it says: ${(await app.words()).join(', ') || 'nothing'}`);
  });
  await page.waitForSelector('#boot-status', {state: 'detached', timeout: 5000});
  return {page, app};
}

/// Runs the probe on the build in [dir], served below [base] (default: the address the entry
/// page names). Throws what is missing.
export async function probeSite(dir, base) {
  const own = /<base href="([^"]*)"/.exec(await readFile(join(dir, 'index.html'), 'utf8'))?.[1];
  if (!/^\/([^?#]*\/)?$/.test(own ?? '')) throw new Error(`the entry page in ${dir} names no address it is served at`);
  assert.equal(base ?? own, own, 'the build is made for the address its entry page names');
  const word = wordsFrom(JSON.parse(await readFile(
    new URL('../../lib/l10n/_fragments/task_recorder_en.arb', import.meta.url), 'utf8')));
  const title = word('taskWorkbenchTitle');
  const host = await serveBelow(dir, own);
  const {chromium} = await import('playwright');
  const browser = await chromium.launch({
    ...(process.env.BROWSER_EXECUTABLE ? {executablePath: process.env.BROWSER_EXECUTABLE} : {}),
    // The last one: the app may look for its server, and finds none but this machine.
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader',
      '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1'],
  }).catch((error) => { host.close(); throw error; });
  try {
    const context = await browser.newContext({viewport: {width: 1280, height: 900}, locale: 'en-US'});
    const online = await openWorkbench(context, host.site, title);
    await online.app.tap(word('taskWorkbenchOfflineKeep'));
    await online.app.see(word('taskWorkbenchOfflineReady'), {timeout: patience.copy});
    host.cut();
    await context.setOffline(true);
    await online.page.close();
    await openWorkbench(context, host.site, title);
    console.log(`PASS: ${host.site.replace(/:\d+/, '')}${workbench} opens from the offline copy, without a network`);
  } finally {
    await browser.close();
    host.close();
  }
}
