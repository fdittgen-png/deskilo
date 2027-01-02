// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Walks test businesses through the built web app against a local database, and compares every figure with one worked
// out by hand. How to run it and how to add a journey: tool/web/walk/README.md.
//
//   node tool/web/walk/run.mjs [--web build/web] [--only start] [--out build/walk] [--go-on]
//
// --go-on is for journeys that no longer fit the app: a failed step is reported and the journey takes the next one, so
// that one run shows more than the first difference. The verdict stays that of the first failure.
// Beside its lines the run leaves "<journey>.json" for each journey in --out; summary.mjs makes one table of them.
//
// The server comes from "supabase status"; --api, --anon and --service name another one. It is refused unless it is
// this machine. Exit 1: a journey failed. Exit 2: nothing was started.
import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { appDriver, serve } from '../app_driver.mjs';
import { askedOf, countOf } from './calls.mjs';
import { assertLocal, endOf, failureReport, stackOf, wordsFrom } from './guard.mjs';
import { Person, StepFailure } from './person.mjs';
import { measureForm, SIZES, sizeLines, sizesVerdict } from './sizes.mjs';
import { timeUp, within } from './time_up.mjs';
import { ALLOWED, taskLines, turnsVerdict } from './turns.mjs';
import { arrive, enterBusiness } from './ways.mjs';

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

/**
 * What the browser says it is where forms are measured. The app gives its buttons the room a finger needs only on a
 * phone or a tablet, and asks once, when it starts, whether it is on one: a window made narrow on a computer keeps the
 * small buttons for a mouse. The journeys themselves are walked as on a computer.
 */
const TABLET = {
  agent: (version) => 'Mozilla/5.0 (Linux; Android 14; Pixel Tablet) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/' + version + ' Safari/537.36',
  platform: 'Linux armv8l',
};

/** Loads the app into [page] from its front door and has it say what it draws. */
async function load(page, app, base) {
  await page.goto('about:blank'); // whatever stood open there is left behind
  await page.goto(base);
  await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
  await app.showWords();
}

/**
 * Opens a window of its own for the person [who] with the sign-in [login]: a context pointed at the local server before
 * the first page. With [tablet] it says that it is one.
 */
async function open(browser, stack, base, { who, login, language = 'en', tablet = false }) {
  const { width, height } = SIZES.at(-1);
  const context = await browser.newContext({
    viewport: { width, height }, locale: LOCALES[language], serviceWorkers: 'block',
    ...(tablet ? { userAgent: TABLET.agent(browser.version()) } : {}),
  });
  await context.addInitScript(([api, anon, platform]) => {
    if (location.protocol === 'about:') return; // the empty page between two loads has no storage
    if (platform) Object.defineProperty(Navigator.prototype, 'platform', { get: () => platform });
    localStorage.setItem('flutter.backend_supabase_url', JSON.stringify(api));
    localStorage.setItem('flutter.backend_supabase_key', JSON.stringify(anon));
  }, [stack.api, stack.anon, tablet ? TABLET.platform : null]);
  await context.tracing.start({ screenshots: true, snapshots: true });
  const page = await context.newPage();
  const person = new Person({ who, ...login, app: appDriver(() => page, { lang: language, did: (turn) => person.did(turn) }) });
  person.listen(page, stack.api, { live: stack.live });
  await load(page, person.app, base);
  return { person, context, page };
}

/**
 * Measures forms for [person] (Person.measure) in a second window, a tablet's, which [openTablet] opens at the first
 * one. Each form starts from the front door, so nothing of the one before is left. A form that does not open there, or
 * whose page has an error on the way, is a fault of its own: otherwise it would pass without having been looked at.
 */
function measuring(person, t, base, measured, openTablet) {
  let tablet = null;
  return async (form, { fill, ...button }) => {
    const met = { form, faults: [], names: [], cut: [] };
    const from = Date.now();
    try {
      tablet ??= await openTablet();
      const { person: second, page } = tablet;
      await second.take('fills in the form "' + form + '" on a tablet', async (app) => {
        await load(page, app, base);
        await arrive(app, t, person);
        await fill(app);
        await app.idle();
        Object.assign(met, await measureForm(app, { form, ...button }));
      });
    } catch (e) {
      met.faults.push({ size: '', kind: 'broken', what: form, says: e.message.split('\n')[0] });
      await tablet?.keep(form);
    }
    met.seconds = Math.round((Date.now() - from) / 1000);
    measured.push(met);
  };
}

// What the browser says its language is; the app follows it.
const LOCALES = { en: 'en-US', fr: 'fr-FR' };

/** The words of the app in [language], the one a journey is walked in: English unless it says so. */
function wordsIn(language = 'en') {
  if (!LOCALES[language]) throw new Error('no journey is walked in "' + language + '"');
  return wordsFrom(JSON.parse(fs.readFileSync(path.join(repo, 'lib/l10n/app_' + language + '.arb'), 'utf8')), language);
}

/** How many steps may fail before a journey that goes on after a failure ends all the same. */
const ENOUGH = 12;

/**
 * Goes on after a failed step of [person]: [report] is told and the next step starts on the page as it is. When that
 * one fails too, the page may be covered or another one: it is loaded again and the step taken once more. When that
 * fails as well both reasons are told: the first attempt may have done half of it, and then the second fails for that.
 */
function goingOn(person, t, report) {
  let last = 0;
  return async (failure, again) => {
    const inARow = person.taken === last + 1;
    last = person.taken;
    if (!inARow) return report(failure);
    await person.app.reload().catch(() => {});
    await enterBusiness(person.app, t, { timeout: 8000 }).catch(() => {}); // who is in no business stays where they are
    try {
      const result = await again();
      last = 0;
      return result;
    } catch (e) {
      if (e.message !== failure.message) failure.message += '; once more on the page loaded again, ' + e.message;
      return report(failure);
    }
  };
}

/**
 * Walks one journey and answers how it ended (verdictOf). On a failure the trace, the last picture, the calls, the step
 * and the words of every page stay in [out]; with [goOn] those of every step that failed, and the verdict's [later]
 * says which ones. Once [time] is up the step under way fails and no other begins; the verdict is then told to [early]
 * before the traces are kept, which may take longer than the run still has.
 */
async function walk(browser, stack, base, journey, words, { out, goOn, time, early }) {
  const opened = [];
  const tablets = []; // the windows in which forms are measured
  const failures = [];
  const measured = [];
  const dir = path.join(out, journey.name);
  /** Keeps what every page shows at this failure; the first is "failure.txt", the next "failure-2.txt". */
  const report = async (e, { last = false } = {}) => {
    if (time.is && !last) throw new Error('the journey has ended');
    failures.push(e instanceof StepFailure
      ? { step: e.step, text: e.message, expected: e.expected, seen: e.seen }
      : { text: 'the walk itself failed: ' + (e.stack ?? e) });
    const nth = failures.length > 1 ? '-' + failures.length : '';
    fs.mkdirSync(dir, { recursive: true });
    const pages = [];
    for (const { person, page } of opened) {
      const { app, who } = person;
      // a page that crashed says nothing and has no picture
      pages.push({ who, words: await app.words().catch(() => []), unseen: await app.unseen().catch(() => []) });
      await page.screenshot({ path: path.join(dir, who + nth + '.png') }).catch(() => {});
    }
    fs.writeFileSync(path.join(dir, 'failure' + nth + '.txt'), failureReport(journey.name, failures.at(-1).text, pages));
    if (failures.length === ENOUGH) throw new Error('enough steps failed');
  };
  /** Keeps a file the app made, under its [name], with what the run leaves; only the last part of the name counts. */
  const keep = (name, text) => {
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, path.basename(name)), text);
  };
  try {
    for (const who of journey.people) {
      const login = await account(stack, who, journey.name);
      const one = await open(browser, stack, base, { who, login, language: words.language });
      opened.push(one);
      one.person.sizes = measuring(one.person, words, base, measured, async () => {
        const second = await open(browser, stack, base, { who: who + '-tablet', login, language: words.language, tablet: true });
        tablets.push(second);
        // the picture and the words of a form that could not be measured; the trace has the rest
        second.keep = async (form) => {
          const name = path.join(dir, second.person.who + '-' + form.toLowerCase().replace(/[^a-z0-9]+/g, '-'));
          fs.mkdirSync(dir, { recursive: true });
          await second.page.screenshot({ path: name + '.png' }).catch(() => {});
          fs.writeFileSync(name + '.txt', (await second.person.app.words().catch(() => [])).join('\n') + '\n');
        };
        return second;
      });
    }
    if (goOn) for (const { person } of opened) person.goOn = goingOn(person, words, report);
    const people = Object.fromEntries(opened.map((o) => [o.person.who, o.person]));
    await Promise.race([journey.run({ t: words, live: stack.live, keep, ...people }), time.came]);
  } catch (e) {
    if (time.is) {
      // the journey behind it may go on until its page is gone; what it still reports is not kept
      const last = opened.map(({ person }) => person.who + ' ' + (person.step_ ?? 'had not begun')).join('; ');
      await report(new StepFailure('the run', 'goes on to the end of the journey', e.message + ', at: ' + last), { last: true });
    } else if (failures.length < ENOUGH) {
      await report(e);
    }
  }
  const sizes = sizesVerdict(measured);
  const turns = turnsVerdict(opened.flatMap((o) => o.person.tasks), ALLOWED[journey.name], { ended: !failures.length });
  // a form that does not fit, or a task that costs more, needs its pictures as much as a step that failed
  const failed = failures.length > 0 || sizes.faults.length > 0 || turns.faults.length > 0;
  if (failed) fs.mkdirSync(dir, { recursive: true });
  const end = { ...endOf(journey, failures, sizes, measured.length, turns), asked: askedOf(opened.map((o) => o.person)) };
  if (time.is) early(end);
  for (const { person, context } of [...opened, ...tablets]) {
    if (failed) {
      if (person.traces.length) fs.writeFileSync(path.join(dir, person.who + '.errors.txt'), person.traces.join('\n\n') + '\n');
      fs.writeFileSync(path.join(dir, person.who + '.calls.json'), JSON.stringify(person.calls, null, 1) + '\n');
    }
    const kept = async () => {
      await context.tracing.stop(failed ? { path: path.join(dir, person.who + '.trace.zip') } : {});
      await context.close();
    };
    await (time.is ? within(45000, kept()) : kept());
  }
  for (const m of measured) {
    // a control that was cut in every look was not judged; that is said, not passed over
    const cut = m.cut.length ? ', never whole in view: ' + m.cut.map((n) => JSON.stringify(n.slice(0, 60))).join(', ') : '';
    console.log('     form "' + m.form + '" (' + m.seconds + ' s): ' + m.names.length + ' controls, ' + m.faults.length + ' faults' + cut);
  }
  if (failed) fs.writeFileSync(path.join(dir, 'sizes.json'), JSON.stringify(measured, null, 1) + '\n');
  return end;
}

async function main() {
  const time = timeUp();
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

  // Loaded only now: a refused server or a missing build is said without a browser installed.
  const { chromium } = await import('playwright');
  const executablePath = process.env.BROWSER_EXECUTABLE;
  const browser = await chromium.launch({
    ...(executablePath ? { executablePath } : {}),
    handleSIGTERM: false, // the browser is still asked what stood on the page when the time was up
    args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  const host = await serve(web);
  let failed = 0;
  for (const journey of journeys) {
    const from = Date.now();
    const words = wordsIn(journey.language);
    const kept = (verdict) => {
      const seconds = Math.round((Date.now() - from) / 1000);
      fs.mkdirSync(out, { recursive: true });
      fs.writeFileSync(path.join(out, journey.name + '.json'), JSON.stringify({ journey: journey.name, seconds, ...verdict }, null, 1) + '\n');
      return seconds;
    };
    const end = await walk(browser, stack, 'http://localhost:' + host.port + '/', journey, words, {
      out, goOn: argv.includes('--go-on'), time, early: kept,
    });
    const seconds = kept(end);
    if (end.red) failed++;
    console.log((end.word + ' ' + journey.name + ' (' + seconds + ' s, ' + end.forms + ' forms measured) ' + end.note).trimEnd());
    console.log('     server calls: ' + countOf(end.asked) + ', stopped by the time limit: ' + (end.asked.stopped.join('; ') || 'none'));
    for (const text of end.later) console.log('     then: ' + text.split('\n')[0]);
    for (const line of [...sizeLines(end.sizes.faults), ...sizeLines(end.sizes.open)]) console.log('     size: ' + line);
    for (const line of taskLines(end.turns)) console.log('     ' + line);
    for (const mark of end.sizes.over) console.log('     size: the fault of issue ' + mark.issue + ' in "' + mark.form + '" is gone: take the mark off');
    if (time.is) break;
  }
  await within(10000, browser.close());
  host.close();
  if (failed) console.log('Traces, pictures and calls: ' + out);
  process.exitCode = failed ? 1 : 0;
  if (time.is) process.exit(); // nothing that still hangs keeps the run open beyond its limit
}

// A run that broke off ends here: the page it served would keep it open until somebody stops it.
main().catch((e) => { console.error(e.message); process.exit(2); });
