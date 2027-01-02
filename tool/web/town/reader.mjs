// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads a scenario, a year in the life of a town of small businesses, into one list of lines in the order of date and
// time over all of them. The file is private: it is named on the command line and never copied into the repository.
//
// Its shape: {"<table>": [[<column>, ...], [[<value>, ...], ...]], ...}. "Calendar" holds the lines, "Workspaces" the
// businesses, "Documents", "Tickets" and "Time" say more about some of the lines.
import fs from 'node:fs';
import { KINDS } from './kinds.mjs';
import { asideOf } from './unbilled.mjs';

/** What a line can be; the counts have a column for each. */
export const SORTS = ['step', 'figure', 'note', 'impossible'];

/** The records of each table that was asked for: a year has many thousand rows, and each line of a day asks for them several times. */
const RECORDS = new WeakMap();

/** The rows of the table [name] of [file] as records, by the names of the columns; nobody may change them. */
export function table(file, name) {
  if (!Array.isArray(file[name])) throw new Error('the scenario has no table "' + name + '"');
  const [columns, rows] = file[name];
  if (!RECORDS.has(rows)) RECORDS.set(rows, rows.map((row) => Object.fromEntries(columns.map((column, i) => [column, row[i]]))));
  return RECORDS.get(rows);
}

/** The number of the document at the beginning of [detail], "F00001" in "F00001 · Dues"; the later part of a scenario writes an X before it. */
export const documentNumber = (detail) => /^X?F\d+/.exec(detail ?? '')?.[0];

/** The number of a document or of an entry at the beginning of a detail: "F1" in "F1 · Flour". */
const numberIn = (detail) => /^[A-Z]+\d+/.exec(detail)?.[0];

/** What some kinds are decided by, looked up in the other tables of [file]. */
function lookups(file) {
  const sellers = new Map(table(file, 'Documents').map((d) => [d.ID, d.Seller]));
  const batches = new Set(table(file, 'Tickets').map((t) => t.Batch));
  const unbilled = new Set(table(file, 'Documents').filter((d) => asideOf(d.Description)).map((d) => d.ID));
  const bases = new Map(table(file, 'Time').map((t) => [t.Entry, t.Basis]));
  const known = (map, line) => {
    const number = numberIn(line.detail);
    if (!map.has(number)) throw new Error('line ' + line.id + ' (' + line.kind + ') names nothing in the other tables');
    return map.get(number);
  };
  return {
    sale: (line) => known(sellers, line) === line.business,
    daily: (line) => batches.has(numberIn(line.detail)), // the sum of the receipts of a day, rung up one by one
    unbilled: (line) => unbilled.has(numberIn(line.detail)),
    basis: (line) => known(bases, line),
  };
}

/**
 * The lines of [file], in the order in which they happen: by date and time, at the same minute in the order of the
 * file. Each says in [as] what the robot does with it (kinds.mjs). Whatever does not fit stops the reader, all of it
 * at once: a kind without a decision, an unknown business, a wrong date or time, an ID that is there twice.
 */
export function readScenario(file, kinds = KINDS) {
  const businesses = new Set(table(file, 'Workspaces').map((w) => w.ID));
  const look = lookups(file);
  const seen = new Set(), wrong = new Set();
  const lines = table(file, 'Calendar').map((row, place) => {
    const line = {
      id: row.ID, date: row.Date, start: row.Start, end: row.End, business: row.Space, kind: row.Action, party: row.Party,
      detail: row.Detail, link: row.Link, qty: row.Qty, unit: row.Unit, resources: row.Resources, people: row['People and contacts'], place,
    };
    if (seen.has(line.id)) wrong.add('the ID ' + line.id + ' is there twice');
    seen.add(line.id);
    if (!businesses.has(line.business)) wrong.add('no business "' + line.business + '"');
    if (!isDay(line.date)) wrong.add(line.id + ': "' + line.date + '" is no date');
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(line.start)) wrong.add(line.id + ': "' + line.start + '" is no time');
    const decision = Object.hasOwn(kinds, line.kind) ? kinds[line.kind] : undefined;
    if (!decision) { wrong.add('no decision for the kind "' + line.kind + '"'); return line; }
    return { ...line, ...(typeof decision === 'function' ? decision(line, look) : decision) };
  });
  if (wrong.size) throw new Error([...wrong].join('\n'));
  return lines.sort((a, b) => (a.date + a.start < b.date + b.start ? -1 : a.date + a.start > b.date + b.start ? 1 : a.place - b.place));
}

/** Whether [text] is a day of the calendar, written 2027-01-31. */
function isDay(text) {
  if (!/^\d{4}-\d\d-\d\d$/.test(text)) return false;
  const day = new Date(text + 'T00:00:00Z');
  return !Number.isNaN(day.getTime()) && day.toISOString().startsWith(text);
}

/** Reads the file at [path]. */
export const readFile = (path) => JSON.parse(fs.readFileSync(path, 'utf8'));

/**
 * How many of [lines] there are by sort, by kind and by business: {all, sorts, kinds, businesses, detours}, where each
 * kind and business has the counts of its sorts, and a detour is a step that the app does in another way.
 */
export function count(lines) {
  const none = () => Object.fromEntries([['all', 0], ...SORTS.map((s) => [s, 0]), ['detour', 0]]);
  const all = none(), kinds = new Map(), businesses = new Map();
  for (const line of lines) {
    if (!SORTS.includes(line.as)) throw new Error('line ' + line.id + ' is nothing the counts know');
    for (const [map, key] of [[kinds, line.kind], [businesses, line.business]]) if (!map.has(key)) map.set(key, none());
    for (const counts of [all, kinds.get(line.kind), businesses.get(line.business)]) {
      counts.all++;
      counts[line.as]++;
      if (line.instead) counts.detour++;
    }
  }
  return { all, kinds, businesses };
}

/** The counts of [lines] as a table of words, the most frequent kinds first; its last line is the sum. */
export function countTable(lines) {
  const { all, kinds, businesses } = count(lines);
  const columns = ['all', ...SORTS, 'detour'];
  const row = (name, counts) => name.padEnd(24) + columns.map((c) => String(counts[c]).padStart(11)).join('');
  const rows = (map) => [...map].sort((a, b) => b[1].all - a[1].all).map(([name, counts]) => row(name, counts));
  return [''.padEnd(24) + columns.map((c) => c.padStart(11)).join(''), ...rows(kinds), '', ...rows(businesses), '', row('sum', all)].join('\n');
}

/** The ID of the document in [file] that the credit note [note] takes back as a whole: the one between the same two with its link and its amount; or undefined. */
function takenBack(file, note) {
  const whole = table(file, 'Documents').filter((doc) => doc.Link === note.Link && doc.Seller === note.Seller && doc.Buyer === note.Buyer && Number(doc.EUR) === -Number(note.EUR));
  return whole.length === 1 ? whole[0].ID : undefined;
}

/** The ID of the document in [file] of which the credit note [note] takes a part back: the last one before it between the same two that is greater; or undefined. */
function partOf(file, note) {
  const before = table(file, 'Documents').filter((doc) => doc.Seller === note.Seller && doc.Buyer === note.Buyer && doc.Issued < note.Issued && Number(doc.EUR) > -Number(note.EUR));
  return before.sort((a, b) => a.Issued.localeCompare(b.Issued)).at(-1)?.ID;
}

/**
 * The credit note that begins the words [detail]: {doc, cents, corrects, part} with the ID of the document it corrects, or undefined.
 * Most say which one that is; another is known by its link when it takes a whole document back, and one that takes a part back
 * ([part]) is written on the last bill between the two.
 */
export function creditNote(file, detail) {
  const id = /^CN-F\d+/.exec(detail ?? '')?.[0] ?? documentNumber(detail), doc = id && table(file, 'Documents').find((one) => one.ID === id);
  if (!doc || !(Number(doc.EUR) < 0)) return undefined;
  const named = id.startsWith('CN-');
  if (!named && !table(file, 'Calendar').some((row) => row.Action === 'Credit note' && row.Detail.startsWith(id + ' '))) return undefined;
  const whole = named ? /against (F\d+)/.exec(doc.Description)?.[1] ?? id.slice('CN-'.length) : takenBack(file, doc), corrects = whole ?? partOf(file, doc);
  return corrects && { doc, cents: Math.round(Math.abs(Number(doc.EUR)) * 100), corrects, part: !whole };
}
