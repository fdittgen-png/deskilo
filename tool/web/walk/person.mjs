// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One person of a journey: an account of their own in a browser context of their own. Every step they take is checked
// for errors of the page, refused or failed calls and a page that stays loading.
import { amountText } from '../app_driver.mjs';
import { faultsOf, messageIn } from './guard.mjs';
import { sumOf } from './turns.mjs';

/**
 * A step that went wrong, with who took it and the words of the step. [found] is what was seen in its place, and the
 * amount that was expected where the step compares one.
 */
export class StepFailure extends Error {
  constructor(who, step, reason, found = {}) {
    super(who + ' ' + step + ': ' + reason, found instanceof Error ? { cause: found } : undefined);
    this.name = 'StepFailure';
    Object.assign(this, { step, expected: found.expected, seen: found.seen ?? reason });
  }
}

export class Person {
  /**
   * [app] is the driver of this person's page (tool/web/app_driver.mjs). With [goOn] a failed step does not end the
   * journey: goOn(failure, again) decides how it goes on and may take the step once more.
   */
  constructor({ who, email, password, app, goOn }) {
    Object.assign(this, { who, email, password, app, goOn });
    this.step_ = null;
    this.taken = 0; // how many steps so far
    this.errors = [];
    this.traces = []; // each error whole, for the report of a failed journey
    this.calls = [];
    this.pending = 0;
    this.staged = new WeakSet(); // the requests that were made to fail on purpose
    this.place = 'out'; // how far they are: "out", "me" once signed in, "business" once in one
    this.sizes = null; // measures a form for this person; run.mjs sets it
    this.tasks = []; // what each task cost, step by step
    this.task_ = null; // the one they are at
    this.seen = null; // where they were at the last look, and which sheets they saw in this task
    this.since = Date.now();
  }

  /**
   * Listens to [page]; calls to [api] are kept without their query and without any header. [live] is whether this
   * server has live updates: one without them refuses the connection the app opens for them.
   */
  listen(page, api, { live = true } = {}) {
    const started = new Map();
    const ours = (request) => request.url().startsWith(api);
    Object.assign(this, { page, api });
    const done = (request, status, says) => {
      if (!started.has(request)) return;
      const from = started.get(request);
      started.delete(request);
      this.pending--;
      this.calls.push({
        step: this.step_, at: from - this.since, ms: Date.now() - from, method: request.method(),
        path: new URL(request.url()).pathname, status, ...(says ? { says } : {}),
        ...(this.staged.has(request) ? { staged: true } : {}),
      });
    };
    page.on('request', (r) => { if (ours(r)) { started.set(r, Date.now()); this.pending++; } });
    page.on('response', async (r) => {
      if (!ours(r.request())) return;
      if (r.status() < 400) return done(r.request(), r.status());
      // why it was refused stands in the answer; until that is read the call counts as open
      done(r.request(), r.status(), messageIn(await r.text().catch(() => '')));
    });
    // status 0: no answer; a page that is left behind ends its calls this way, so it is kept and not judged
    page.on('requestfailed', (r) => { if (ours(r)) done(r, 0); });
    // an address is kept without its query: it may hold a key
    const bare = (text) => text.replace(/\?[^\s']*/g, '');
    const failed = (kind, text) => {
      this.errors.push(kind + ': ' + bare(text.split('\n')[0]));
      this.traces.push(this.step_ + '\n' + bare(text));
    };
    page.on('pageerror', (e) => failed('page error', e.message + '\n' + (e.stack ?? '')));
    page.on('console', (m) => {
      // the browser repeats every refused call here; the call itself is judged by its status
      const text = m.text();
      if (m.type() !== 'error' || text.startsWith('Failed to load resource')) return;
      if (!live && text.includes('/realtime/v1/websocket')) return;
      failed('console error', text);
    });
  }

  /**
   * Measures the form named [form] at the window sizes of sizes.mjs, in a window of its own that this person has open
   * beside the one of the journey. There [fill] opens the form and types into it, up to [button], the words on the one
   * that ends it; that one is looked for and not pressed, so nothing is saved. Other options say which button of those
   * words is meant (controlOf). What is found never stops the journey: it is told at the end.
   */
  async measure(form, { fill, ...button }) {
    await this.sizes?.(form, { fill, ...button });
  }

  /**
   * Has the server fail this person on purpose: every call to [path], a regular expression, is answered [late] ms after
   * the server has done its work, or refused with [status] and never reaches it, or its answer is [lost]: the server did
   * the work, and the connection breaks. It ends with over(), which fails when no such call was made: then the step has
   * shown nothing.
   */
  async meet(path, { late = 0, status, lost = false } = {}) {
    let met = 0;
    const which = (url) => url.href.startsWith(this.api) && path.test(url.pathname);
    const answer = async (route) => {
      const request = route.request();
      if (request.method() === 'OPTIONS') return route.fallback(); // the browser asks first whether it may call at all
      met++;
      this.staged.add(request);
      if (status) {
        // what the gateway answers while the server behind it is away; without the header the page could not read it
        return route.fulfill({
          status, contentType: 'application/json', headers: { 'access-control-allow-origin': '*' },
          body: JSON.stringify({ message: 'the server is away on purpose' }),
        });
      }
      const real = await route.fetch();
      if (lost) return route.abort('connectionreset');
      await new Promise((done) => { setTimeout(done, late); });
      return route.fulfill({ response: real }).catch(() => {}); // the page may be gone by now
    };
    await this.page.route(which, answer);
    return {
      over: async () => {
        await this.page.unroute(which, answer);
        if (!met) throw new Error('no call to ' + path + ' was made');
      },
    };
  }

  /**
   * Counts what the steps in [act] cost this person, as one task in their own words: "The goods arrived." Counted are
   * the fields they type in, their choices and presses, and the pages and sheets that open on the way; what a step only
   * reads costs nothing. task_costs.json holds how much a task may cost.
   */
  async task(words, act) {
    if (this.task_) throw new Error('"' + words + '" starts before "' + this.task_.task + '" is over');
    const { page, sheet } = await this.app.view();
    this.seen = { page, sheets: new Set([sheet]) };
    this.task_ = { who: this.who, task: words, steps: [], whole: true };
    this.tasks.push(this.task_);
    try {
      return await act();
    } catch (e) {
      this.task_.whole = false;
      throw e;
    } finally {
      this.task_ = null;
    }
  }

  /** Counts a turn of the task at hand: "typed", "chosen" or "pressed". The driver tells of each right before it. */
  async did(kind) {
    const step = this.task_?.steps.at(-1);
    if (!step) return;
    await this.look(step);
    step[kind]++;
  }

  /**
   * Counts for [step] the page and the sheet that opened since the last look. It is taken before every turn and at the
   * end of a step, while the page stands still: what a person never gets to see, on the way to another page, is none.
   */
  async look(step) {
    const { page, sheet } = await this.app.view();
    if (page !== this.seen.page) step.pages++;
    if (sheet && !this.seen.sheets.has(sheet)) step.sheets++;
    this.seen.page = page;
    this.seen.sheets.add(sheet);
  }

  /**
   * Takes one step, named in the words of the person ("signs in"). [announce] lists refusals the step is about, such
   * as {status: 400, path: /rpc\/book_seat_v1/}; any other answer from 400 on fails the step, but for the few the app
   * counts on everywhere (HANDLED in guard.mjs).
   */
  async step(words, act, options) {
    this.taken++;
    try {
      return await this.take(words, act, options);
    } catch (failure) {
      if (!this.goOn) throw failure;
      return this.goOn(failure, () => this.take(words, act, options));
    }
  }

  /** Takes the step once; what goes wrong in it is a StepFailure. */
  async take(words, act, { announce = [] } = {}) {
    this.step_ = words;
    const met = { errors: this.errors.length, calls: this.calls.length };
    const cost = this.task_ && { step: words, ...sumOf([]) };
    if (cost) this.task_.steps.push(cost);
    try {
      const result = await act(this.app);
      await this.app.idle({ pending: () => this.pending });
      if (cost) await this.look(cost);
      const faults = faultsOf({ errors: this.errors.slice(met.errors), calls: this.calls.slice(met.calls) }, announce);
      if (faults.length) throw new Error([...new Set(faults)].join('; '));
      return result;
    } catch (e) {
      if (cost) this.task_.whole = false; // half a step, or the same one twice, says nothing of the cost
      throw new StepFailure(this.who, words, e.message.split('\n')[0], e);
    }
  }

  /** Reads the amount beside [label] and compares it with [cents], a figure worked out by hand. [where]: app.amount. */
  expectAmount(label, cents, where = {}) {
    return this.step('reads "' + label + '"', async (app) => {
      const seen = await app.amount(label, where);
      if (seen === cents) return;
      const amounts = { expected: amountText(cents), seen: amountText(seen) };
      throw Object.assign(new Error('expected ' + amounts.expected + ', seen ' + amounts.seen), amounts);
    });
  }
}
