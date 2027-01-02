// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The book of a run: what became of each line of the scenario, by its ID, with the numbers and words the app gave. It is
// a file of one JSON record a line that only grows, so a run that is stopped at any moment goes on where it was.
import fs from 'node:fs';
import path from 'node:path';

/** Whether the program with this number runs. */
const alive = (pid) => { try { process.kill(pid, 0); return true; } catch (e) { return e.code === 'EPERM'; } };

/** Writes [text] at the end of the file [to] and waits until the disk has it. */
function append(to, text) {
  const file = fs.openSync(to, 'a');
  try { fs.writeSync(file, text); fs.fsyncSync(file); } finally { fs.closeSync(file); }
}

/** Where the town keeps its book, its sign-ins and its stacks: outside of build/, which is cleared; server.sh says the same. */
export const homeOf = ({ TOWN_HOME, HOME }) => TOWN_HOME ?? path.join(HOME, '.deskilo-town');

/** So many copies of a town stay; an older one goes when a new one is there. */
const COPIES = 3;

/**
 * Copies the book of the stack [name] in [home], the name of its data and the sign-ins of its people to home/kept, and
 * answers the folder. Without them the data on the server cannot be gone on with, so a run never ends without a copy.
 */
export function keepCopy(home, name, now = new Date()) {
  const kept = path.join(home, 'kept');
  const to = path.join(kept, name + '-' + now.toISOString().replaceAll(':', '-'));
  const half = path.join(kept, '.half');
  fs.rmSync(half, { recursive: true, force: true });
  fs.mkdirSync(half, { recursive: true, mode: 0o700 }); // the sign-ins are for the person at this computer only
  for (const one of ['book.jsonl', 'born', 'people']) {
    const from = path.join(home, name, one);
    if (fs.existsSync(from)) fs.cpSync(from, path.join(half, one), { recursive: true });
  }
  fs.renameSync(half, to); // whole or not there: an old copy goes only after this one
  const older = fs.readdirSync(kept).filter((one) => one.startsWith(name + '-')).sort().slice(0, -COPIES);
  for (const one of older) fs.rmSync(path.join(kept, one), { recursive: true });
  return to;
}

export class Book {
  /**
   * Opens the book at [file] for the town named [town], the address and the first start of its server together: a book of
   * another town would say of steps that they are done which were never taken here. One run at a time writes in it.
   */
  constructor(file, town) {
    this.file = file;
    this.lock = file + '.lock';
    this.entries = new Map();
    fs.mkdirSync(path.dirname(file), { recursive: true });
    const holder = fs.existsSync(this.lock) ? Number(fs.readFileSync(this.lock, 'utf8')) : null;
    if (holder && holder !== process.pid && alive(holder)) throw new Error('another run (' + holder + ') writes in ' + file);
    fs.writeFileSync(this.lock, String(process.pid));
    try {
      this.read(town);
    } catch (e) {
      this.close();
      throw e;
    }
  }

  /** Takes in what stands in the file, and begins it when it is new. */
  read(town) {
    const text = fs.existsSync(this.file) ? fs.readFileSync(this.file, 'utf8') : '';
    const whole = text.slice(0, text.lastIndexOf('\n') + 1);
    // Only the last line can be half: the run ended while it was written. What it was about is looked up on the screen.
    if (whole !== text) fs.truncateSync(this.file, Buffer.byteLength(whole));
    const records = whole.split('\n').filter(Boolean).map((line, i) => {
      try { return JSON.parse(line); } catch { throw new Error('line ' + (i + 1) + ' of ' + this.file + ' cannot be read'); }
    });
    if (!records.length) return append(this.file, JSON.stringify({ town }) + '\n');
    if (records[0].town !== town) throw new Error(this.file + ' is the book of another town: ' + records[0].town);
    for (const { id, ...entry } of records.slice(1)) this.entries.set(id, { ...this.entries.get(id), ...entry });
  }

  /** Writes that [id] stands so: {state, ...}; what was known of it before stays. */
  write(id, entry) {
    append(this.file, JSON.stringify({ id, ...entry, at: new Date().toISOString() }) + '\n');
    this.entries.set(id, { ...this.entries.get(id), ...entry });
  }

  /** What is known of the line [id]: undefined, or {state: 'started' | 'done' | 'failed' | 'undone' | 'read', gave, reason, seconds}. */
  of(id) { return this.entries.get(id); }

  /**
   * Takes the step [id] once and for all and answers what the app gave for it, such as {number: 'INV-2027-0001'}. [act]
   * takes it. When an earlier run began it and nobody knows how that ended, [look] looks on the screen first and answers
   * what the app gave then, or null when it is not there: only then is it taken. A step that sells, bills or pays looks
   * [first] in any case; [look] is told what the book knows, and throws when it finds what it cannot tell for its own.
   */
  async once(id, { act, look, first = false }) {
    const known = ['undone', 'read'].includes(this.of(id)?.state) ? undefined : this.of(id); // a document that was cancelled is made anew
    if (known?.state === 'done') return known.gave;
    const from = Date.now();
    const found = known || first ? await look(known) : null;
    if (!found) this.write(id, { state: 'started' });
    let gave = found;
    try {
      gave ??= await act();
    } catch (e) {
      this.write(id, { state: 'failed', reason: e.message.split('\n')[0] });
      throw e;
    }
    this.write(id, { state: 'done', gave: gave ?? {}, seconds: (Date.now() - from) / 1000, ...(found ? { found: true } : {}) });
    return gave ?? {};
  }

  /** Lets the next run in. */
  close() { fs.rmSync(this.lock, { force: true }); }
}
