// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Lives a year of a small town in the app, through its screens only. What it does and how to run it: README.md.
//
//   node tool/web/town/town.mjs count SCENARIO
//   node tool/web/town/town.mjs prices SCENARIO
//   node tool/web/town/town.mjs correct SCENARIO PLAN --only BA [--missed] [--stack one]
//   node tool/web/town/town.mjs aside SCENARIO PLAN --only BA [--stack one]
//   node tool/web/town/town.mjs setup SCENARIO PLAN [--only BA,MI] [--stack one] [--web build/web]
//   node tool/web/town/town.mjs hours SCENARIO PLAN --to 2031-01-31 --only BA [--stack one]
//   node tool/web/town/town.mjs reopen SCENARIO PLAN --month 2031-01 --only BA --reason WORDS [--stack one]
//   node tool/web/town/town.mjs figures SCENARIO PLAN --on 2031-01-31 --only BA,MI [--stack one]
//   node tool/web/town/town.mjs night SCENARIO PLAN --month 2031-01,2031-02 --only BA,MI [--stack one]
//   node tool/web/town/town.mjs refusals SCENARIO PLAN [--only BA,MI] [--stack one]
//   node tool/web/town/town.mjs live SCENARIO PLAN --from 2031-01-01 --to 2031-01-05 [--only BA,MI] [--retry] [--then 2031-02-01]
//
// SCENARIO and PLAN are private files; what the run keeps and what a failure leaves lies in ~/.deskilo-town/<stack>.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertLocal, failureReport, stackOf, wordsFrom } from '../walk/guard.mjs';
import { Book, homeOf, keepCopy } from './book.mjs';
import { wayOf } from './acts.mjs';
import { figuresAgain } from './again.mjs';
import { monthOf, openMonth } from './closing.mjs';
import { againstFile } from './compare.mjs';
import { matchesMissed, putRight, setAsideWrong } from './corrections.mjs';
import { daysOf, live, standOn } from './days.mjs';
import { hoursMissed, hoursOnce, notYet } from './hours.mjs';
import { liveNight } from './night.mjs';
import { enough, giveWay, leaveRoom } from './others.mjs';
import { pricesTable, provePrices } from './prices.mjs';
import { countTable, readFile, readScenario } from './reader.mjs';
import { enter, openAccount, plannedBusinesses, setUp } from './setup.mjs';
import { tryRefusals } from './refusals.mjs';
import { ownerOf } from './standing.mjs';
import { stopAsked, untilTold } from './stops.mjs';
import { Windows, within } from './windows.mjs';

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const argv = process.argv.slice(2);
const opt = (name, otherwise) => { const i = argv.indexOf('--' + name); return i < 0 ? otherwise : argv[i + 1]; };

/** The server of the stack whose folder is [dir], as server.sh started it: its addresses, and which town lives in it. */
function townOf(dir) {
  const machine = path.join(os.homedir(), '.colima', process.env.COLIMA_PROFILE ?? 'deskilo-recovery', 'docker.sock');
  const said = execFileSync('supabase', ['status', '--workdir', dir, '-o', 'env'], {
    encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], env: { ...process.env, DOCKER_HOST: 'unix://' + machine },
  });
  const { api, anon } = stackOf(said);
  return { stack: { api: assertLocal(api), anon, live: false }, born: fs.readFileSync(path.join(dir, 'born'), 'utf8').trim() };
}

/** Writes what went wrong with [e] into a folder of its own in [dir], with the words and a picture of every open window, and answers it. */
async function keepFailure(windows, dir, e) {
  const at = path.join(dir, 'failures', new Date().toISOString().replaceAll(':', '-').slice(0, 19));
  fs.mkdirSync(at, { recursive: true });
  const pages = [];
  for (const [who, { person }] of windows.open_) {
    // a page that hangs answers nothing; the reason is written down without its words then
    pages.push({ who, words: await within(20000, () => person.app.words()) ?? [], unseen: await within(20000, () => person.app.unseen()) ?? [] });
    await within(20000, () => windows.picture(who, path.join(at, who + '.png')));
  }
  fs.writeFileSync(path.join(at, 'failure.txt'), failureReport('town', e.stack ?? e.message, pages));
  return at;
}

/**
 * Runs [act] with all a step needs: the book, the windows, and the words of the app. What fails leaves its
 * reason with the words and a picture of every open window behind; the book and the sign-ins are closed in any case.
 */
async function withTown(act) {
  const dir = path.join(homeOf(process.env), opt('stack', 'one'));
  const { stack, born } = townOf(dir);
  const book = new Book(path.join(dir, 'book.jsonl'), born);
  const t = wordsFrom(JSON.parse(fs.readFileSync(path.join(repo, 'lib/l10n/app_en.arb'), 'utf8')));
  const windows = new Windows({ stack, web: path.resolve(repo, opt('web', 'build/web')), dir, executablePath: process.env.BROWSER_EXECUTABLE, t });
  // What is wrong with the app and does not stop the run; the list grows from run to run.
  const fault = (words) => {
    fs.appendFileSync(path.join(dir, 'faults.txt'), words + '\n');
    console.log('fault: ' + words);
  };
  try {
    await windows.start();
    execFileSync(path.join(repo, 'tool/web/town/server.sh'), ['settle'], { stdio: 'inherit' });
    await untilTold(() => act({ book, windows, t, fault, log: console.log, giveWay: async () => { stopAsked(dir); return giveWay({ windows, log: console.log }); }, picture: (e) => keepFailure(windows, dir, e), enough: () => enough(dir),
      save: () => keepCopy(homeOf(process.env), opt('stack', 'one')), keep: async (e) => console.log('failed: ' + e.message.split('\n')[0] + '\n  ' + await keepFailure(windows, dir, e)) }));
  } catch (e) {
    if (e.report) console.log('the table so far:\n' + e.report);
    throw new Error('stopped: ' + e.message + '\nWhat the windows showed: ' + await keepFailure(windows, dir, e));
  } finally {
    await windows.close();
    book.close();
    keepCopy(homeOf(process.env), opt('stack', 'one'));
  }
}

/** The commands, by their word on the command line. */
const COMMANDS = {
  /** Prints how many lines of the scenario are steps, figures, notes or not possible, by kind and by business. */
  count: ([scenario]) => {
    if (!scenario) throw new Error('count needs the file of the scenario');
    console.log(countTable(readScenario(readFile(scenario))));
  },
  /** Prints for each business whether its prices have the VAT in them, and what in the scenario proves it. */
  prices: ([scenario]) => {
    if (!scenario) throw new Error('prices needs the file of the scenario');
    console.log(pricesTable(readFile(scenario)));
  },
  /**
   * Puts right what the businesses of --only issued with another total than the scenario has, on the day on which they
   * stand. With --missed only what was missed on its day is done: reading every total again takes an hour.
   */
  correct: async ([scenario, plan]) => {
    if (!scenario || !plan || !opt('only')) throw new Error('correct needs the scenario, the plan and --only');
    const file = readFile(scenario), lines = readScenario(file);
    const planned = plannedBusinesses(file, readFile(plan), opt('only').split(','));
    await withTown(async (context) => {
      for (const one of planned) {
        provePrices(file, one);
        await context.windows.only(one.owner.id);
        await enter(await openAccount(context, one.owner), context, one.name);
        const own = lines.filter((line) => line.business === one.id), full = { ...context, file };
        const rows = [...argv.includes('--missed') ? [] : await putRight(full, one, own), ...await hoursOnce(full, one, own), ...await hoursMissed(full, one, own), ...await matchesMissed(full, one, own, wayOf)];
        console.log(one.id + ': ' + (rows.join('\n  ') || 'nothing to put right'));
      }
    });
  },
  /** Sets the accepted quotes at a wrong price of the businesses of --only aside, which putting them right had to leave. */
  aside: async ([scenario, plan]) => {
    if (!scenario || !plan || !opt('only')) throw new Error('aside needs the scenario, the plan and --only');
    const file = readFile(scenario), lines = readScenario(file);
    await withTown(async (context) => {
      for (const one of plannedBusinesses(file, readFile(plan), opt('only').split(','))) {
        await context.windows.only(one.owner.id);
        await enter(await openAccount(context, one.owner), context, one.name);
        const rows = await setAsideWrong({ ...context, file }, one, lines.filter((line) => line.business === one.id));
        console.log(one.id + ': ' + (rows.join('\n  ') || 'no quote to set aside'));
      }
    });
  },
  /**
   * Records the hours up to --to of the businesses of --only that had no way on their day, each entry for its own day, whatever day
   * they stand on by now; those of a project without a rate are not billable.
   */
  hours: async ([scenario, plan]) => {
    if (!scenario || !plan || !opt('only') || !opt('to')) throw new Error('hours needs the scenario, the plan, --to and --only');
    const file = readFile(scenario), lines = readScenario(file);
    await withTown(async (context) => {
      for (const one of plannedBusinesses(file, readFile(plan), opt('only').split(','))) {
        await context.giveWay();
        await context.windows.only(one.owner.id);
        const rows = await hoursMissed({ ...context, file }, one, lines.filter((line) => line.business === one.id && line.date <= opt('to')), ownerOf, notYet);
        console.log(one.id + ': ' + rows.length + ' entries recorded for their own day');
      }
    });
  },
  /** Opens the closed month --month again on the page of the businesses of --only, with --reason; `live` up to its last day closes it again. */
  reopen: async ([scenario, plan]) => {
    if (!scenario || !plan || !opt('month') || !opt('only') || !opt('reason')) throw new Error('reopen needs the scenario, the plan, --month, --only and --reason');
    const file = readFile(scenario), lines = readScenario(file);
    await withTown(async (context) => {
      for (const one of plannedBusinesses(file, readFile(plan), opt('only').split(','))) {
        await context.windows.only(one.owner.id);
        const lock = lines.find((line) => line.business === one.id && line.kind === 'Lock' && line.date.startsWith(opt('month')));
        console.log(one.id + ': ' + (await openMonth({ ...context, file }, { line: lock, plan: one }, opt('reason'))).join('\n  '));
      }
    });
  },
  /** Reads the figures of the day --on once more in the businesses of --only, wherever they stand, and says whether one is another. */
  figures: async ([scenario, plan]) => {
    if (!scenario || !plan || !opt('on') || !opt('only')) throw new Error('figures needs the scenario, the plan, --on and --only');
    const file = readFile(scenario), planned = plannedBusinesses(file, readFile(plan), opt('only').split(','));
    await withTown(async (context) => console.log((await figuresAgain({ ...context, file }, planned, opt('on'))).join('\n')));
  },
  /**
   * Lives the month of --month in the businesses of --only, one after the other in that order, with nobody looking on: each to its close
   * on the first day after it. Several months, "2031-01,2031-02", are lived one after the other. The report is a file of its own in the folder "night" of the stack, written anew after each business.
   */
  night: async ([scenario, plan]) => {
    const [month, only] = [opt('month'), opt('only')?.split(',')]; // several months are given as 2031-01,2031-02
    if (!scenario || !plan || !month || !only) throw new Error('night needs the scenario, the plan, --month and --only');
    const file = readFile(scenario), months = month.split(',').toSorted().map((one) => monthOf(one + '-01'));
    const planned = plannedBusinesses(file, readFile(plan), only).toSorted((a, b) => only.indexOf(a.id) - only.indexOf(b.id));
    for (const one of planned) provePrices(file, one);
    const report = path.join(homeOf(process.env), opt('stack', 'one'), 'night', month + '-' + new Date().toISOString().replaceAll(':', '-').slice(0, 19) + '.txt');
    fs.mkdirSync(path.dirname(report), { recursive: true });
    console.log('process ' + process.pid + ', the report: ' + report);
    fs.writeFileSync(report, 'not begun yet\n');
    try {
      await withTown((context) => liveNight({ ...context, file }, planned, readScenario(file), { months,
        write: (words) => fs.writeFileSync(report, words), leaveRoom: () => leaveRoom({ windows: context.windows, log: console.log }) }));
    } catch (e) { // from outside of a business: the report says it too, since nobody looks at the window of the command
      fs.appendFileSync(report, 'the night ended before its end: ' + e.message + '\n');
      throw e;
    }
  },
  /** Sets up the businesses of the plan, or those of --only; what is done already is left alone. */
  setup: async ([scenario, plan]) => {
    if (!scenario || !plan) throw new Error('setup needs the file of the scenario and the file of the plan');
    const planned = plannedBusinesses(readFile(scenario), readFile(plan), opt('only')?.split(','));
    await withTown((context) => setUp(context, planned));
  },
  /** Tries in the businesses of --only, or in all, what the plan says the app must refuse, and prints what it said. */
  refusals: async ([scenario, plan]) => {
    if (!scenario || !plan) throw new Error('refusals needs the scenario and the plan');
    const file = readFile(scenario), all = readFile(plan), only = opt('only')?.split(',');
    const tries = (all.refusals ?? []).filter((one) => !only || only.includes(one.in));
    if (!tries.length) throw new Error('the plan has no "refusals" for these businesses');
    await withTown((context) => tryRefusals({ ...context, file }, plannedBusinesses(file, all), tries));
  },
  /** Prints for --only and the days from --from to --to what the scenario says and what the lines done make of it; opens no window. */
  against: ([scenario]) => {
    const file = readFile(scenario), dir = path.join(homeOf(process.env), opt('stack', 'one'));
    const book = new Book(path.join(dir, 'book.jsonl'), fs.readFileSync(path.join(dir, 'born'), 'utf8').trim());
    try {
      const days = daysOf(readScenario(file), { from: opt('from'), to: opt('to'), only: opt('only')?.split(',') });
      for (const { id, date } of days) console.log(againstFile(file, book, id, date));
    } finally { book.close(); }
  },
  /**
   * Lives the days from --from to --to in the businesses of the plan, or in those of --only, and prints the table of them.
   * --again compares the figures of the last day anew; --retry tries once more what failed in an earlier run; --then is the
   * day on which each business stands afterwards, for one that has gone on and comes back for what it left out.
   */
  live: async ([scenario, plan]) => {
    const [from, to, only] = [opt('from'), opt('to'), opt('only')?.split(',')];
    if (!scenario || !plan || !from || !to) throw new Error('live needs the scenario, the plan, --from and --to');
    const file = readFile(scenario);
    const planned = plannedBusinesses(file, readFile(plan), only);
    for (const one of planned) provePrices(file, one);
    await withTown(async (context) => {
      console.log(String(await live({ ...context, file, again: argv.includes('--again'), retry: argv.includes('--retry') }, planned, daysOf(readScenario(file), { from, to, only }))));
      if (opt('then')) for (const one of planned) await standOn(context, one, opt('then'));
    });
  },
};

const [command, ...rest] = argv;
if (!Object.hasOwn(COMMANDS, command ?? '')) {
  console.error('a command is missing: ' + Object.keys(COMMANDS).join(', '));
  process.exitCode = 2;
} else {
  Promise.resolve().then(() => COMMANDS[command](rest)).catch((e) => { console.error(e.message); process.exitCode ||= 1; })
    // everything is written by now; a helper of the browser that outlives it would keep this program waiting for ever
    .finally(() => process.exit());
}
