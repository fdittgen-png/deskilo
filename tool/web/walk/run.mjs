// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Walks test businesses through the built web app against a local database, and compares every figure with one worked
// out by hand. How to run it and how to add a journey: tool/web/walk/README.md.
//
//   node tool/web/walk/run.mjs [--web build/web] [--only start] [--out build/walk]
//
// The server comes from "supabase status"; --api, --anon and --service name another one. It is refused unless it is
// this machine. Exit 1: a journey failed. Exit 2: nothing was started.
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { appDriver, serve } from '../app_driver.mjs';
import { assertLocal, failureReport, stackOf, verdictOf, wordsFrom } from './guard.mjs';
import { Person, StepFailure } from './person.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const repo = path.resolve(here, '../../..');
const argv = process.argv.slice(2);
const opt = (name, otherwise) => { const i = argv.indexOf('--' + name); return i < 0 ? otherwise : argv[i + 1]; };

/** The server of this run: the one named on the command line, else the local stack that runs now. */
function server() {
  if (opt('api')) return { api: assertLocal(opt('api')), anon: opt('anon'), service: opt('service') };
  const stack = stackOf(execFileSync('supabase', ['status', '-o', 'env'], { cwd: repo, encoding: 'utf8' }));
  return { ...stack, api: assertLocal(stack.api) };
}

/** Whether the server has live updates; supabase/config.toml switches them off for the local stack. */
async function hasLive({ api, anon }) {
  return (await fetch(api + '/realtime/v1/websocket', { headers: { apikey: anon } })).status !== 503;
}

/** Makes a confirmed account through the local admin address and answers its sign-in. */
async function account({ api, service }, who, journey) {
  const login = { email: journey + '-' + who + '-' + randomUUID().slice(0, 8) + '@walk.test', password: 'Walk-' + randomUUID() };
  const answer = await fetch(api + '/auth/v1/admin/users', {
    method: 'POST',
    headers: { apikey: service, authorization: 'Bearer ' + service, 'content-type': 'application/json' },
    body: JSON.stringify({ ...login, email_confirm: true }),
  });
  if (!answer.ok) throw new Error('no account for ' + who + ': the server answered ' + answer.status);
  return login;
}

/** Opens the app for one person: their own context, pointed at the local server before the first page. */
async function open(browser, stack, base, { who, journey }) {
  const login = await account(stack, who, journey);
  const context = await browser.newContext({ viewport: { width: 1440, height: 900 }, locale: 'en-US', serviceWorkers: 'block' });
  await context.addInitScript(([api, anon]) => {
    localStorage.setItem('flutter.backend_supabase_url', JSON.stringify(api));
    localStorage.setItem('flutter.backend_supabase_key', JSON.stringify(anon));
  }, [stack.api, stack.anon]);
  await context.tracing.start({ screenshots: true, snapshots: true });
  const page = await context.newPage();
  const person = new Person({ who, ...login, app: appDriver(() => page) });
  person.page = page;
  person.listen(page, stack.api, { live: stack.live });
  await page.goto(base);
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
  await person.app.showWords();
  return { person, context, page };
}

/**
 * Walks one journey and answers how it ended (verdictOf). On a failure the trace, the last picture, the calls, the step
 * and the words of every page stay in [out].
 */
async function walk(browser, stack, base, journey, words, out) {
  const opened = [];
  let failure = null;
  try {
    for (const who of journey.people) opened.push(await open(browser, stack, base, { who, journey: journey.name }));
    await journey.run({ t: words, ...Object.fromEntries(opened.map((o) => [o.person.who, o.person])) });
  } catch (e) {
    failure = e instanceof StepFailure
      ? { step: e.step, text: e.message }
      : { text: 'the walk itself failed: ' + (e.stack ?? e) };
  }
  const dir = path.join(out, journey.name);
  if (failure) {
    fs.mkdirSync(dir, { recursive: true });
    const pages = [];
    // a page that crashed says nothing
    for (const { person } of opened) pages.push({ who: person.who, words: await person.app.words().catch(() => []) });
    fs.writeFileSync(path.join(dir, 'failure.txt'), failureReport(journey.name, failure.text, pages));
  }
  for (const { person, context, page } of opened) {
    if (failure) {
      await page.screenshot({ path: path.join(dir, person.who + '.png') }).catch(() => {}); // a page that crashed has no picture
      if (person.traces.length) fs.writeFileSync(path.join(dir, person.who + '.errors.txt'), person.traces.join('\n\n') + '\n');
      fs.writeFileSync(path.join(dir, person.who + '.calls.json'), JSON.stringify(person.calls, null, 1) + '\n');
    }
    await context.tracing.stop(failure ? { path: path.join(dir, person.who + '.trace.zip') } : {});
    await context.close();
  }
  return verdictOf(journey, failure);
}

async function main() {
  const stack = server();
  stack.live = await hasLive(stack);
  if (!stack.live) console.log('note: this server has no live updates; what another person does shows after a reload');
  const web = path.resolve(opt('web', path.join(repo, 'build/web')));
  if (!fs.existsSync(path.join(web, 'index.html'))) throw new Error('no web build in ' + web);
  const out = path.resolve(opt('out', path.join(repo, 'build/walk')));
  const only = opt('only', '').split(',').filter(Boolean);
  const files = fs.readdirSync(path.join(here, 'journeys')).filter((f) => f.endsWith('.mjs')).sort();
  const unknown = only.filter((name) => !files.includes(name + '.mjs'));
  if (unknown.length) throw new Error('no journey named ' + unknown.join(', '));
  const journeys = [];
  for (const f of files) {
    if (!only.length || only.includes(path.basename(f, '.mjs'))) journeys.push((await import('./journeys/' + f)).default);
  }
  const arb = JSON.parse(fs.readFileSync(path.join(repo, 'lib/l10n/app_en.arb'), 'utf8'));
  const words = wordsFrom(arb);

  // Loaded only now: a refused server or a missing build is said without a browser installed.
  const { chromium } = await import('playwright');
  const executablePath = process.env.BROWSER_EXECUTABLE;
  const browser = await chromium.launch({
    ...(executablePath ? { executablePath } : {}),
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  const host = await serve(web);
  let failed = 0;
  for (const journey of journeys) {
    const from = Date.now();
    const end = await walk(browser, stack, 'http://localhost:' + host.port + '/', journey, words, out);
    const took = Math.round((Date.now() - from) / 1000) + ' s';
    if (end.red) failed++;
    console.log((end.word + ' ' + journey.name + ' (' + took + ') ' + end.note).trimEnd());
  }
  await browser.close();
  host.close();
  if (failed) console.log('Traces, pictures and calls: ' + out);
  process.exitCode = failed ? 1 : 0;
}

main().catch((e) => { console.error(e.message); process.exitCode = 2; });
