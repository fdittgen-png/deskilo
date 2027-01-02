// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes of half-days that a business sells to its members. The app charges a pass on the bill of the month, and a
// month can be billed only once: how a pass is paid on the day it is sold stands in months.mjs.
import { doubtful } from './before.mjs';
import { soon } from './classes.mjs';
import { personCalled } from './people.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Difference, Explained } from './stops.mjs';
import { documentOf, euros, numberShown } from './trade.mjs';

/** Opens what the owner may do for the member called [name]: their page, from the list of the members. */
export async function manageMember(app, t, name) {
  await app.press('Escape'); // a sheet of the line before may still be open
  await app.idle();
  await app.tap('Members', { exact: true }); // the menu names the list and its page with this word alone
  await app.idle();
  await app.tap(name);
  await app.see(t('memberPageManageHeading'));
  await app.tap(t('memberPageManageHeading'), { nth: -1 }); // the menu has a heading of the same word
  await app.idle();
}

/** How the page of a member names a pass with [count] half-days left: one button with what it is and, on its next line, how many. */
const passWith = (t, count) => t('carnetsTitle') + '\n' + t('carnetBalance', { count });

/** Sells the member the pass with as many half-days as [line] says. */
export async function sellPass(context, { line, plan }) {
  const { book, t } = context;
  const pass = plan.outfit.rules.passes.find((p) => Number(p.halfDays) === Number(line.qty));
  if (!pass) throw new Error(line.id + ': no pass has ' + line.qty + ' half-days');
  const who = personCalled(context.file, plan.id, line.party);
  const owner = await ownerOf(context, plan);
  const left = passWith(t, Number(line.qty));
  const earlier = table(context.file, 'Calendar').some((row) => row.Action === 'Pass' && row.Space === plan.id && row.Party === line.party && row.ID !== line.id && book.of(row.ID)?.state === 'done');
  await book.once(line.id, {
    first: true,
    look: (known) => owner.step('looks whether "' + who.name + '" has a pass', async (app) => {
      await manageMember(app, t, who.name);
      if (!await app.has(left)) return null;
      if (known) return { pass: pass.name };
      return earlier ? null : doubtful(line, '"' + who.name + '" has a pass that is still whole'); // one of an earlier line may be whole too
    }),
    act: () => owner.step('sells "' + pass.name + '" to "' + who.name + '"', async (app) => {
      await manageMember(app, t, who.name);
      await app.tap(t('carnetsTitle'));
      await app.see(t('carnetSell'));
      await app.tap(pass.name);
      await app.tap(t('carnetSellFor', { price: '' }).trim());
      await app.see(t('carnetSold'));
      return { pass: pass.name };
    }),
  });
}

/** Whether the scenario ends what is left of a pass with [row]. */
const endsPass = (row) => (row.Detail ?? '').startsWith('Expire');

/** Whether [line] takes half-days from a pass of its member, or ends it. */
export const usesPass = (_, { line }) => line.kind === 'Pass' && (Number(line.qty) < 0 || endsPass({ Detail: line.detail }));

/**
 * How many half-days of the [debits] of a pass the app leaves on it although the scenario takes them: a business that was
 * there when the app learned to count a whole day as two half-days counts it as one up to the day [from] of the plan.
 */
export const keptByRule = (debits, from) => !from ? 0
  : debits.filter((row) => row.Date < from && Number(row.Qty) < -1).reduce((sum, row) => sum - Number(row.Qty) - 1, 0);

/**
 * The half-days that are still on the member's passes on the page although one of the [rows] up to [line] ends them. The
 * app ends a pass so many months after the hour of its sale, which is the day after the last one of the scenario, and one
 * that was sold without an end before the day `passesEndFrom` of the [rules] it never ends.
 */
export function notEnded(rows, line, { passes = [], passesEndFrom = passes.some((pass) => pass.months) ? '' : '9999' } = {}) {
  const sold = (row) => rows.find((one) => one.Link === row.Link && Number(one.Qty) > 0)?.Date ?? '';
  return rows.filter((row) => endsPass(row) && (row.ID === line.id || sold(row) < passesEndFrom)).reduce((sum, row) => sum - Number(row.Qty), 0);
}

/** Reads on the page of the member that the pass has as many half-days left as the scenario says after [line]. */
export async function compareLeft(context, { line, plan }, asOwner = ownerOf) {
  const { book, t, file } = context;
  const who = personCalled(file, plan.id, line.party);
  const rows = table(file, 'Calendar').filter((row) => row.Action === 'Pass' && row.Space === plan.id && row.Party === line.party && row.Date <= line.date);
  const from = plan.outfit?.rules?.wholeDayCountsTwoFrom, still = notEnded(rows, line, plan.outfit?.rules);
  const kept = keptByRule(rows.filter((row) => !endsPass(row)), from) + still;
  const due = rows.reduce((sum, row) => sum + Number(row.Qty), kept);
  const owner = await asOwner(context, plan);
  await book.once(line.id, {
    look: async () => null, // it only reads: the booking of the day took them
    act: () => owner.step('reads that "' + who.name + '" has ' + due + ' half-days left', async (app) => {
      await manageMember(app, t, who.name);
      // what is left is read after the page itself is there
      if (!await app.reaches(passWith(t, due))) throw new Difference(line.id + ': the page of "' + who.name + '" does not say "' + t('carnetBalance', { count: due }) + '"');
      // what the page says is explained, and it is still not what the file says: the line stays open
      if (still && endsPass(rows.find((row) => row.ID === line.id))) throw new Explained(due + ' half-days are left and ' + (due - kept) + ' by the file: the app ends a pass so many months after the hour of its sale, and never one that was sold without an end');
      if (kept && line.date < from) throw new Explained(due + ' half-days are left and ' + (due - kept) + ' by the file: up to ' + from + ' this business counts a whole day as one half-day');
      return { compared: { halfDays: due, ...(kept ? { more: kept } : {}) } };
    }),
  });
}
/** The desk of the day is reserved after the hour that this line has in the scenario. */
compareLeft.last = true;

/** The number of the bill over [cents] on the page of the customer [name], opened from the list of invoices, or null. */
export async function billOfMember(app, t, name, cents) {
  await app.idle();
  // the list comes after its page, and it holds only the rows in view: the filter brings the one of the customer there
  const its = (words) => words.includes(name) && words.includes(euros(cents));
  const filter = async (words) => { if (await app.hasField(t('recordsFilter'))) await app.fill(t('recordsFilter'), words); };
  await soon(app, (seen) => seen.some(its));
  await filter(name);
  if (!await soon(app, (seen) => seen.some(its))) { await filter(''); return null; }
  await app.tap(name);
  await app.idle();
  // the page has every invoice of the customer, the newest first: the bill is the one over this amount
  const bill = (await app.words()).find((words) => /\b[A-Z]+-\d{4}-\d+\b/.test(words) && words.includes(euros(cents)));
  const number = bill ? /\b[A-Z]+-\d{4}-\d+\b/.exec(bill)[0] : await numberShown(app, t);
  await filter('');
  return { number };
}

/** The line of [all] that sells the pass which [line] bills, or undefined. */
export const passOf = (all, line) => all.find((l) => l.kind === 'Pass' && l.link === line.link);

/** Whether [line] bills a pass that is sold to a member on the same day. */
export const billsPass = ({ file }, { line, plan, all }) =>
  documentOf(file, line)?.Seller === plan.id && !!plan.outfit?.rules?.passes && !!passOf(all, line);
