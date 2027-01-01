// SPDX-License-Identifier: AGPL-3.0-or-later
// Tries the Demo of a web build before the build is published: every business
// with every person it has (tool/web/demo_links.json), each at the width of a
// phone and of a computer. A test holds the list against the app.
//
//   node tool/web/demo_smoke.mjs [--dir build/web] [--at-once 4] [--only shop/member]
//   node tool/web/demo_smoke.mjs --site https://host/path/ ...   a site that is there already
//   BROWSER_EXECUTABLE=<path> picks a browser the machine already has.
//
// Each link opens at BOTH widths: the list has 24 links, which is 48 loads,
// four at a time. Beyond 60 loads a link opens once and the widths take turns
// within a business (loadsOf), so that the step keeps to about four minutes.
//
// A load is good when the address shows the page asked for and the page says
// the name of the business, within 60 s, without an error of the page, a
// failed request of the app's own address or a load the content policy
// refused. A fault does not end the run; at the end any fault is exit 1.
//
// The old tab (only when the script serves the build itself): a page is open
// and a filter is typed; then the server changes to the site as it is after
// the next publication, where this build is left only in b/<commit>/. The
// search then fetches the guide's text and the help fetches its program, both
// for the first time: they have to come from that folder.
//
// The languages: English is part of the program, every other one is a file of
// its own. The Demo's question is opened once in English and once in French:
// the French visit has to fetch the file of French, and neither any other.
import {createReadStream} from 'node:fs';
import {createServer} from 'node:http';
import {readFile, stat} from 'node:fs/promises';
import {extname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {appDriver} from './app_driver.mjs';
import {commitPattern, currentFolder, option} from './build_layout.mjs';

/// The windows a link is opened in: a phone and a computer.
export const sizes = [{width: 390, height: 844}, {width: 1440, height: 900}];

/// The most loads with which every link still opens at both widths.
const mostLoads = 60;

/// How long a page may take, from the address to the name of the business.
const patience = 60000;

const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm',
  '.png': 'image/png', '.ico': 'image/x-icon', '.svg': 'image/svg+xml', '.css': 'text/css', '.jpg': 'image/jpeg',
};

/// Whether [link] has every word it needs, in the form a link may have.
const isLink = (link) => /^[a-z-]+$/.test(link?.space ?? '') && /^[a-z]+$/.test(link?.persona ?? '') &&
  /^\/[a-z/_-]+$/.test(link?.to ?? '') && typeof link?.business === 'string' && link.business !== '';

/// How --only names [link].
const nameOf = (link) => `${link.space}/${link.persona}`;

/// The links in [text], the content of demo_links.json, and the page of the
/// old tab; with [only] just the link of that name. Refuses a link that is
/// not whole, one that stands there twice, and an empty list.
export function readLinks(text, only = null) {
  const {links, old_tab: oldTab} = JSON.parse(text);
  const all = Array.isArray(links) ? links : [];
  for (const link of [...all, oldTab]) if (!isLink(link)) throw new Error(`not a link: ${JSON.stringify(link)}`);
  if (new Set(all.map(nameOf)).size !== all.length) throw new Error('a business and person stand in the list twice');
  const chosen = only ? all.filter((link) => nameOf(link) === only) : all;
  if (!chosen.length) throw new Error(only ? `no link is named '${only}'` : 'the list has no link');
  return {links: chosen, oldTab};
}

/// The part of the address that opens [link], as the app reads it.
export const linkAddress = ({space, persona, to}) => `#/demo?space=${space}&persona=${persona}&to=${to}`;

/// Which link is opened in which window: all in both while that makes at most
/// [most] loads, else one window each, in turns within a business. A business
/// with a single link keeps both, so each business is seen at both widths.
export function loadsOf(links, most = mostLoads) {
  if (links.length * sizes.length <= most) return links.flatMap((link) => sizes.map((size) => ({link, size})));
  const seen = new Map();
  return links.flatMap((link) => {
    const turn = seen.get(link.space) ?? 0;
    seen.set(link.space, turn + 1);
    const alone = links.filter((other) => other.space === link.space).length === 1;
    return (alone ? sizes : [sizes[turn % sizes.length]]).map((size) => ({link, size}));
  });
}

/// Whether the page [address] shows [link]: the address has its page, and one
/// of the [words] on it names the business.
export const isThere = (link, address, words) =>
  new URL(address).hash.split('?')[0] === '#' + link.to && words.some((line) => line.includes(link.business));

/// Why a load is a fault, in one line, or null when it is good: [missing] is
/// what never came, [faults] what went wrong on the way.
export function verdict({missing = null, faults = []}) {
  const all = [...new Set([...(missing ? [missing] : []), ...faults])].map((text) => String(text).replace(/\s+/g, ' ').slice(0, 300));
  return all.length ? all.slice(0, 4).join('; ') + (all.length > 4 ? `; and ${all.length - 4} more` : '') : null;
}

/// What the run prints for one load.
export const lineOf = (build, {space, business, persona, to}, width, seconds, reason) =>
  [reason ? 'FAULT' : 'ok', build, `${space} (${business})`, persona, to, width, seconds.toFixed(1) + ' s', ...(reason ? [reason] : [])].join(' | ');

/// Whether a failed [request] of the page [site] is a fault: only one of the
/// app's own address, and not one the page itself took back or that only asked
/// the browser whether it kept a file (web/boot_status.js), which goes to no host.
export const isOwnFault = (site, url, error) =>
  new URL(url).origin === new URL(site).origin && !['net::ERR_ABORTED', 'net::ERR_CACHE_MISS'].includes(error);

/// What a static host answers for [path] (relative to the site) when [has]
/// says which files the build in [folder] has: the file to send, or with
/// [made] a text that stands for a file of the next build. After the
/// publication ([next]) the folder is all that is left of this build: the
/// page, the start script and the list of builds are other files, the program
/// and the assets at the root are gone. What is not there gets the page for
/// it with status 404, as the public host does.
export function answerOf(path, {folder, next, has}) {
  const page = path === '' || path === 'index.html';
  if (next && !path.startsWith(folder)) {
    if (page) return {status: 200, type: '.html', made: '<!DOCTYPE html><title>the next build</title>'};
    if (path === 'flutter_bootstrap.js') return {status: 200, type: '.js', made: 'throw new Error("the next build started in an old tab");'};
    if (path === 'builds.json') return {status: 200, type: '.json', made: '{"builds":[]}'};
    const gone = /^(b|assets|canvaskit)\/|^main\.dart\./.test(path);
    return !gone && has(path) ? {status: 200, file: path} : {status: 404, type: '.html', made: 'not here'};
  }
  if (page) return {status: 200, file: 'index.html'};
  return has(path) ? {status: 200, file: path} : {status: 404, type: '.html', made: 'not here'};
}

/// Runs [work] on each of [items], [many] at a time; a call that throws ends
/// the run, so [work] answers its own faults.
export async function atOnce(many, items, work) {
  const waiting = [...items];
  await Promise.all(Array.from({length: Math.min(many, waiting.length)}, async () => {
    while (waiting.length) await work(waiting.shift());
  }));
}

/// The app's English texts by their key, so that no word is typed twice; a
/// key the app no longer has stops the run.
export function wordsFrom(arb) {
  return (key) => {
    if (typeof arb[key] !== 'string') throw new Error(`the app has no text '${key}'`);
    return arb[key].split('{')[0].trim();
  };
}

/// The files that hold a language, by its code, as [program] (the text of
/// main.dart.js) lists them: the app imports French as in_fr. A program in
/// which they cannot be found stops the run, for nothing would be checked.
export function languageFiles(program) {
  const parts = /deferredLibraryParts:\{([^}]*)\}/.exec(program)?.[1] ?? '';
  const names = [...(/deferredPartUris:\[([^\]]*)\]/.exec(program)?.[1] ?? '').matchAll(/"([^"]+)"/g)].map((m) => m[1]);
  const files = Object.fromEntries([...parts.matchAll(/\bin_([a-z]{2}):\[([\d,]*)\]/g)]
    .map(([, language, numbers]) => [language, numbers.split(',').filter(Boolean).map((n) => names[Number(n)])]));
  if (!files.fr?.length || Object.values(files).flat().includes(undefined)) throw new Error('the program does not list the files of its languages');
  return files;
}

/// What is wrong with the files a visit in [language] fetched ([urls]), or
/// null: a file of that language that did not arrive, or one of another
/// language, by its name.
export function languageFault(language, files, urls) {
  const came = (name) => urls.some((url) => new URL(url).pathname.endsWith('/' + name));
  const own = files[language] ?? [];
  const missing = own.filter((name) => !came(name));
  if (missing.length) return `the file of the language '${language}' did not arrive: ${missing.join(', ')}`;
  const others = Object.entries(files).filter(([other]) => other !== language)
    .flatMap(([other, names]) => names.filter((name) => came(name) && !own.includes(name)).map((name) => `${name} (${other})`));
  return others.length ? `a visit in '${language}' fetched another language: ${others.join(', ')}` : null;
}

/// Serves the build in [dir] as the public host does, below the address its
/// page names; publishNext() changes it to the site after a publication.
async function serveBuild(dir, folder) {
  const prefix = /<base href="([^"]*)"/.exec(await readFile(join(dir, 'index.html'), 'utf8'))?.[1] ?? '/';
  let next = false;
  const isFile = (file) => stat(file).then((s) => s.isFile(), () => false);
  const server = createServer(async (request, response) => {
    // The address is read as a URL first: that takes every '..' out of it.
    let path = null;
    try {
      const raw = decodeURIComponent(new URL(request.url, 'http://x').pathname);
      if (raw.startsWith(prefix) && !raw.split('/').includes('..') && !raw.includes('\0')) path = raw.slice(prefix.length);
    } catch { /* not an address: answered as not there */ }
    const there = path !== null && await isFile(join(dir, path));
    const answer = answerOf(path ?? 'not-below-the-site', {folder, next, has: () => there});
    response.writeHead(answer.status, {'Content-Type': types[answer.type ?? extname(answer.file)] ?? 'application/octet-stream'});
    if (answer.file) createReadStream(join(dir, answer.file)).pipe(response);
    else response.end(answer.made);
  });
  await new Promise((ready, failed) => { server.once('error', failed); server.listen(0, '127.0.0.1', ready); });
  return {
    site: `http://127.0.0.1:${server.address().port}${prefix}`,
    publishNext: () => { next = true; },
    close: () => { server.closeAllConnections(); server.close(); },
  };
}

/// Opens a fresh window of [size] and hears what goes wrong in it: errors of
/// the page, failed requests of the site's own address and refused loads. [own]
/// holds the site's own requests that were answered. The browser asks for the
/// language of [locale].
async function openWindow(browser, site, size, locale) {
  const context = await browser.newContext({viewport: size, locale, serviceWorkers: 'block'});
  const page = await context.newPage();
  const [faults, own] = [[], []];
  page.on('pageerror', (error) => faults.push('error of the page: ' + (error?.message ?? error)));
  page.on('crash', () => faults.push('the page crashed'));
  page.on('requestfailed', (request) => {
    const why = request.failure()?.errorText;
    if (isOwnFault(site, request.url(), why)) faults.push(`${request.url()} failed: ${why}`);
  });
  page.on('response', (response) => {
    if (!isOwnFault(site, response.url(), null)) return;
    own.push(response.url());
    if (response.status() >= 400) faults.push(`${response.url()} answered ${response.status()}`);
  });
  await page.exposeFunction('__refusedLoad', (what) => faults.push('the content policy refused ' + what));
  await page.addInitScript(() => document.addEventListener('securitypolicyviolation',
    (e) => window.__refusedLoad(`${e.blockedURI || '(inline)'} (${e.effectiveDirective})`)));
  return {page, faults, own, app: appDriver(() => page), close: () => context.close().catch(() => {})};
}

/// Follows [link] in the window [w] until its page is there: opens the
/// address, agrees to the Demo and waits for the page. Throws what is missing.
async function follow(w, site, link, word) {
  const end = Date.now() + patience;
  const left = () => Math.max(1, end - Date.now());
  await w.page.goto(site + linkAddress(link), {waitUntil: 'commit', timeout: left()});
  await w.page.waitForSelector('flt-semantics-placeholder', {state: 'attached', timeout: left()});
  await w.app.showWords();
  await w.app.tap(word('demoEntryAction'), {timeout: left()});
  for (;;) {
    const words = await w.app.words();
    if (isThere(link, w.page.url(), words)) return;
    if (Date.now() >= end) throw new Error(`no page after ${patience / 1000} s: at ${new URL(w.page.url()).hash}, which says ${words.slice(4, 10).join(', ')}`);
    await w.page.waitForTimeout(250);
  }
}

/// Does [steps] in a fresh window and answers its seconds and the reason of a
/// fault. A page that hangs cannot hold the run: after [limit] it is a fault.
async function attempt(browser, site, size, limit, steps, locale = 'en-US') {
  const from = Date.now();
  const w = await openWindow(browser, site, size, locale);
  let timer;
  let missing = null;
  const late = new Promise((_, stop) => { timer = setTimeout(() => stop(new Error(`no answer after ${limit / 1000} s`)), limit); });
  try {
    await Promise.race([steps(w), late]);
    await w.page.waitForTimeout(1000); // what the page still asks for once it stands
  } catch (error) {
    missing = String(error.message).split('\n')[0];
  }
  clearTimeout(timer);
  const seconds = (Date.now() - from) / 1000;
  const reason = verdict({missing, faults: [...w.faults]});
  await w.close();
  return {seconds, reason};
}

/// The old tab: [publishNext] happens while the page of [link] is open with a
/// text in its filter. The guide's text and the help's program are asked for
/// only after that, from [folder]; the tab stays the same and keeps its text.
async function useOldTab(w, site, link, word, folder, publishNext) {
  const typed = 'Bruno';
  await follow(w, site, link, word);
  await w.app.fill(word('recordsFilter'), typed);
  await w.page.evaluate(() => { window.__sameTab = true; });
  const before = w.own.length;
  publishNext();
  /// The guide's sections in the search over the page, found by its own title.
  const search = async () => {
    await w.app.tap(word('searchFieldName'));
    await w.app.fill(word('searchHint'), word('sessionTimetableTitle'));
    await w.app.see(word('searchKindGuide') + ' ·');
  };
  const fetched = (what) => w.own.slice(before).some((url) => url.startsWith(site + folder) && what.test(url));
  await search();
  if (!fetched(/\/assets\//)) throw new Error('the old tab: the guide was not fetched after the publication, so nothing is proven');
  await w.page.keyboard.press('Escape');
  const kept = await w.app.typedIn(word('recordsFilter'));
  if (kept !== typed) throw new Error(`the old tab: the filter says '${kept}', not '${typed}'`);
  await search();
  // The search closes its page for the help, so the text is looked at before.
  await w.app.tap(word('searchKindGuide') + ' ·');
  await w.app.see(word('helpSearchLabel'), {timeout: 30000});
  if (!fetched(/\.part\.js$/)) throw new Error('the old tab: the help was not fetched after the publication, so nothing is proven');
  if (!await w.page.evaluate(() => window.__sameTab === true)) throw new Error('the old tab was loaded again');
}

/// Opens the Demo's question of [link] in [language] and waits for [text], a
/// sentence only that language has; then looks at the files that were fetched.
async function seeLanguage(w, site, link, language, text) {
  await w.page.goto(site + linkAddress(link), {waitUntil: 'commit', timeout: patience});
  await w.page.waitForSelector('flt-semantics-placeholder', {state: 'attached', timeout: patience});
  const program = w.own.find((url) => new URL(url).pathname.endsWith('/main.dart.js'));
  if (!program) throw new Error('the program was not fetched from the site');
  const files = languageFiles(await fetch(program).then((answer) => answer.text()));
  await w.app.showWords();
  let unseen = null;
  await w.app.see(text, {timeout: patience / 2}).catch((error) => { unseen = error; });
  // The file says more than the sentence that is missing without it.
  const fault = languageFault(language, files, w.own);
  if (fault) throw new Error(fault);
  if (unseen) throw unseen;
}

/// The commit of the newest build on the live [site], or its host.
async function liveBuild(site) {
  const commit = await fetch(site + 'builds.json').then((r) => r.json()).then((list) => list?.builds?.[0]?.commit, () => null);
  return commitPattern.test(commit ?? '') ? commit.slice(0, 10) : new URL(site).host;
}

/// The whole run; answers the number of faults.
async function main(args) {
  const here = (path) => fileURLToPath(new URL(path, import.meta.url));
  const many = Number(option(args, '--at-once', '4'));
  if (!Number.isInteger(many) || many < 1) throw new Error('--at-once is a number of pages, 1 or more');
  const {links, oldTab} = readLinks(await readFile(here('demo_links.json'), 'utf8'), option(args, '--only'));
  const word = wordsFrom(JSON.parse(await readFile(here('../../lib/l10n/app_en.arb'), 'utf8')));
  const live = option(args, '--site');
  const dir = resolve(option(args, '--dir', 'build/web'));
  const folder = live ? null : await currentFolder(dir);
  if (folder === '') throw new Error('the build has no folder of its own: run versioned_build.mjs first');
  const host = live ? null : await serveBuild(dir, folder);
  const site = live ? new URL('.', live).href : host.site;
  const build = live ? await liveBuild(site) : folder.split('/')[1].slice(0, 10);
  // Only now: a wrong list or build is said without a browser installed.
  const {chromium} = await import('playwright');
  const executablePath = process.env.BROWSER_EXECUTABLE;
  const browser = await chromium.launch({
    ...(executablePath ? {executablePath} : {}),
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  let faults = 0;
  const say = (link, width, {seconds, reason}) => {
    if (reason) faults++;
    console.log(lineOf(build, link, width, seconds, reason));
  };
  try {
    await atOnce(many, loadsOf(links), async ({link, size}) =>
      say(link, size.width, await attempt(browser, site, size, patience + 15000, (w) => follow(w, site, link, word))));
    for (const [language, locale] of [['en', 'en-US'], ['fr', 'fr-FR']]) {
      const text = wordsFrom(JSON.parse(await readFile(here(`../../lib/l10n/app_${language}.arb`), 'utf8')))('demoEntryAction');
      say({...links[0], to: `/demo (in '${language}')`}, sizes[0].width, await attempt(browser, site, sizes[0], 2 * patience,
        (w) => seeLanguage(w, site, links[0], language, text), locale));
    }
    if (host) {
      const size = sizes[1];
      say({...oldTab, to: oldTab.to + ' (old tab)'}, size.width, await attempt(browser, site, size, 3 * patience,
        (w) => useOldTab(w, site, oldTab, word, folder, host.publishNext)));
    }
  } finally {
    await browser.close();
    host?.close();
  }
  console.log(`${faults} fault(s)`);
  return faults;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    process.exitCode = await main(process.argv.slice(2)) ? 1 : 0;
  } catch (error) {
    console.error(`demo smoke: ${error.message}`);
    process.exitCode = 1;
  }
}
