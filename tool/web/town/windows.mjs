// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The windows of the people of the town: one browser, and for each person who does something a window of their own, in
// which they stay signed in from one run to the next. No window reaches another machine.
import { randomUUID } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { appDriver, serve } from '../app_driver.mjs';
import { assertLocal } from '../walk/guard.mjs';
import { Person } from '../walk/person.mjs';

/**
 * So many windows are open at once at most; whoever was away the longest makes room. Each one is an app of its own with
 * several hundred MB, and no step needs more people than one who asks and one who answers.
 */
export const MOST = 2;

/** So many ms a window or the browser has to close by itself: now and then the browser says nothing any more, for ever. */
const PATIENCE = 15000;

/** What [act] answers, or undefined when it fails or has not answered after [ms]: whatever ends a run must not wait for ever. */
export async function within(ms, act) {
  let clock;
  const late = new Promise((done) => { clock = setTimeout(done, ms); });
  try { return await Promise.race([Promise.resolve().then(act).catch(() => undefined), late]); } finally { clearTimeout(clock); }
}

/**
 * [page] with a wheel that turns as far at every [scale]: on a page drawn at half its size the app goes four times as far,
 * because the browser and the app each count the size in. A list read in such leaps has rows that nobody saw.
 */
export function trueWheel(page, scale) {
  if (scale === 1) return page;
  const turn = page.mouse.wheel.bind(page.mouse);
  page.mouse.wheel = (x, y) => turn(x * scale * scale, y * scale * scale);
  return page;
}

export class Windows {
  /**
   * The windows on the web app in [web], which works with the server [stack]. What they keep is put into [dir]. [t] are
   * the words of the app: with them a part of a page that took too long is asked for again, as a person would.
   */
  constructor({ stack, web, dir, executablePath, patience = PATIENCE, t }) {
    Object.assign(this, { stack: { ...stack, api: assertLocal(stack.api) }, web, dir, executablePath, patience, late: t && { says: t('readStateTooLong'), press: t('commonRetry') } });
    this.open_ = new Map();
  }

  /** Starts the browser, with its profile in [dir] and never in that of the person at this computer. */
  async start() {
    const profile = path.join(this.dir, 'profile');
    fs.mkdirSync(profile, { recursive: true });
    process.env.TMPDIR = profile; // Playwright makes the folder of the profile here, and deletes it at the end
    const { chromium } = await import('playwright');
    this.host = await serve(this.web);
    this.base = 'http://localhost:' + this.host.port;
    // started as a program of its own, so that it can be ended when it does not close (close)
    this.program = await chromium.launchServer({
      host: '127.0.0.1',
      // else the browser alone is closed when this program is told to end, and the run would open the next one
      handleSIGINT: false, handleSIGTERM: false, handleSIGHUP: false,
      ...(this.executablePath ? { executablePath: this.executablePath } : {}),
      args: [
        '--disable-gpu', '--disable-3d-apis', // there is no graphics card: the app draws by itself then, in a fifth of the time the browser takes to act as if
        // no name but those of this machine leads anywhere, whatever the page or the browser itself asks for
        '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1 , EXCLUDE localhost',
      ],
    });
    this.browser = await chromium.connect(this.program.wsEndpoint());
    return this;
  }

  /** The file in which the sign-in and the place of [who] are kept between two windows. */
  file(who) { return path.join(this.dir, 'people', who + '.json'); }

  /** What is kept of [who]: {email, password, place, storage}. A person nobody saw yet gets a password now. */
  known(who, email) {
    const file = this.file(who);
    if (fs.existsSync(file)) return JSON.parse(fs.readFileSync(file, 'utf8'));
    const person = { email, password: 'Town-' + randomUUID(), place: 'out', storage: [] };
    this.keep(who, person);
    return person;
  }

  /** Writes what is kept of [who]; only the person at this computer can read it. */
  keep(who, person) {
    fs.mkdirSync(path.dirname(this.file(who)), { recursive: true });
    fs.writeFileSync(this.file(who), JSON.stringify(person), { mode: 0o600 });
  }

  /** The window of the person [who], whose address is [email]: the open one, or a new one with the sign-in they had. */
  async of(who, email) {
    const there = this.open_.get(who);
    if (there) {
      this.open_.delete(who); // to the end of the row: used last
      this.open_.set(who, there);
      return there.person;
    }
    await this.makeRoom();
    const known = this.known(who, email), scale = Number(process.env.TOWN_SCALE ?? 1);
    const context = await this.browser.newContext({
      viewport: { width: 1440, height: 900 }, deviceScaleFactor: scale, locale: 'en-US', serviceWorkers: 'block',
      timezoneId: 'Europe/Paris', // the people of the town live in its time, wherever this computer stands
      // the app is served on another port each time, and what the browser keeps belongs to the address
      storageState: { cookies: [], origins: [{ origin: this.base, localStorage: known.storage }] },
    });
    await context.addInitScript(([api, anon]) => {
      // a hidden window never answers the share sheet of the computer; without one the app keeps the file as a download
      if (navigator.canShare) navigator.canShare = () => false;
      if (location.protocol === 'about:') return; // the empty page has no storage
      localStorage.setItem('flutter.backend_supabase_url', JSON.stringify(api));
      localStorage.setItem('flutter.backend_supabase_key', JSON.stringify(anon));
    }, [this.stack.api, this.stack.anon]);
    const page = trueWheel(await context.newPage(), scale);
    const person = new Person({ who, ...known, app: appDriver(() => page, { late: this.late }) });
    person.place = known.place;
    person.listen(page, this.stack.api, { live: this.stack.live });
    await page.goto(this.base + '/');
    await page.waitForSelector('flt-semantics-placeholder', { state: 'attached', timeout: 60000 });
    await person.app.showWords();
    this.open_.set(who, { person, context, page });
    return person;
  }

  /** Closes windows until one more may be opened. */
  async makeRoom() {
    while (this.open_.size >= MOST) await this.leave(this.open_.keys().next().value);
  }

  /** Closes the window of everybody but [who], who goes on; nobody else has anything to do now. */
  async only(who) {
    for (const other of [...this.open_.keys()]) if (other !== who) await this.leave(other);
  }

  /**
   * Loads the page of every open window again: the server of the town runs without the part that tells open windows of a
   * change, so a window that stays open would go on with the date before. Whoever acts next goes into the business anew.
   */
  async loadAgain() {
    for (const { person } of this.open_.values()) {
      await person.step('loads the page again', (app) => app.reload());
      person.inside = undefined;
    }
  }

  /** Closes the window of [who], if it is open, and keeps their sign-in. */
  async leave(who) {
    if (!this.open_.has(who)) return;
    const { person, context } = this.open_.get(who);
    this.open_.delete(who);
    const { origins } = await context.storageState();
    const storage = origins.find((o) => o.origin === this.base)?.localStorage ?? [];
    this.keep(who, { email: person.email, password: person.password, place: person.place, storage });
    await context.close();
  }

  /** The server that the window of [who] works with, as the page itself holds it. */
  async server(who) {
    return JSON.parse(await this.open_.get(who).page.evaluate(() => localStorage.getItem('flutter.backend_supabase_url')));
  }

  /** Turns the wheel by [by] over the right half of the window of [who], where a record stands beside its list: a list holds only the rows in view. */
  async scroll(who, by = 400) {
    const { page } = this.open_.get(who);
    const { width, height } = page.viewportSize();
    await page.mouse.move(width * 0.8, height * 0.7);
    await page.mouse.wheel(0, by);
    await page.waitForTimeout(700);
  }

  /** Takes a picture of the window of [who] into the file [to]. */
  async picture(who, to) {
    fs.mkdirSync(path.dirname(to), { recursive: true });
    await this.open_.get(who)?.page.screenshot({ path: to });
  }

  /** Closes the browser with all that hangs in it and opens another; the people come back with their sign-ins. */
  async renew() {
    await this.close();
    await this.start();
  }

  /** Closes all windows, the browser and the little server of the app; a browser that does not close in time is ended. */
  async close() {
    for (const who of [...this.open_.keys()]) await within(this.patience, () => this.leave(who));
    const { program, host } = this;
    this.program = this.browser = this.host = undefined;
    host?.close();
    if (program && !await within(this.patience, async () => { await program.close(); return true; })) await within(this.patience, () => program.kill());
  }
}
