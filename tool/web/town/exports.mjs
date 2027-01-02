// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accounting file that the owner hands to the accountant at the end of a month: the app makes it from the list of the
// exports, and the file itself is read. Every entry balances, every invoice of the business stands in it once, and what
// its customers owe there is what the scenario says. Made a second time it is the same file, so that whoever takes it in
// twice finds nothing new.
import { open } from '../walk/ways.mjs';
import { FEC_COLUMNS, readFec } from '../walk/french/fec.mjs';
import { figuresOf } from './compare.mjs';
import { table } from './reader.mjs';
import { ownerOf } from './standing.mjs';
import { Difference } from './stops.mjs';
import { euros } from './trade.mjs';

/** The rows of the accounting file [text], each by the names of its columns. */
const rowsIn = (text) => text.replace(/^\uFEFF/, '').split(/\r?\n/).filter((line) => line).slice(1)
  .map((row) => Object.fromEntries(row.split('\t').map((value, i) => [FEC_COLUMNS[i], value])));

/** What is wrong in the accounting file [text] of a business that issued [numbers] and is owed [owed] cents, as sentences. */
export function wrongIn(text, { numbers, owed }) {
  const lines = readFec(text), rows = rowsIn(text), wrong = [];
  const left = (of) => lines.filter(of).reduce((sum, { debit, credit }) => sum + debit - credit, 0);
  const entries = [...new Set(lines.map(({ entry }) => entry))];
  const uneven = entries.filter((entry) => left((line) => line.entry === entry) !== 0);
  if (uneven.length) wrong.push('entries that do not balance: ' + uneven.join(', '));
  for (const number of numbers) {
    const sold = new Set(rows.filter((row) => row.PieceRef === number && /^70/.test(row.CompteNum)).map((row) => row.JournalCode + ' ' + row.EcritureNum));
    if (sold.size !== 1) wrong.push(number + ' stands in the accounting file ' + sold.size + ' times');
  }
  const open_ = left(({ account }) => account.startsWith('411'));
  if (open_ !== owed) wrong.push('the customers owe ' + euros(open_) + ' in the accounting file, not ' + euros(owed));
  return wrong;
}

/** The numbers of the invoices that the lines of the business of [plan] gave up to [date], by what [book] kept. */
const numbersOf = (book, file, plan, date) => table(file, 'Calendar')
  .filter((row) => row.Space === plan.id && row.Action === 'Document' && row.Date <= date && book.of(row.ID)?.state === 'done')
  .map((row) => book.of(row.ID).gave?.number).filter((number) => /^\D+\d{4}-\d+$/.test(number ?? ''));

/** The file is named after the registration number of the business: the last nine digits of its VAT number. */
async function nameBusiness(context, owner, plan) {
  const { book, t } = context, vatId = plan.outfit?.identity?.vatId;
  if (!/^FR\d{11}$/.test(vatId ?? '')) return;
  await book.once('setup/' + plan.id + '/siren', {
    look: async () => null, // the same number typed twice changes nothing
    act: () => owner.step('states the registration number, which the accounting file is named after', async (app) => {
      await open(app, [t('uxNavFinance'), t('navLevelSetup')], t('legalIdentityTitle'));
      await app.fill(t('legalIdentityLegalIdNamed', { name: 'SIREN' }), vatId.slice(4));
      await app.tap(t('commonSave'));
      await app.see(t('legalIdentitySaved'));
      return {};
    }),
  });
}

/** The owner has the accounting file made, twice, and it is read against what the book knows. */
export async function makeFile(context, { line, plan }) {
  const { book, file, t } = context, owner = await ownerOf(context, plan);
  await nameBusiness(context, owner, plan);
  await book.once(line.id, {
    look: async () => null, // made twice, it changes nothing
    act: () => owner.step('has the accounting file made', async (app) => {
      const make = async () => {
        await app.press('Escape');
        await open(app, [t('uxNavFinance')], t('hubAccountingTitle'));
        await app.idle();
        await app.tap(t('accountingStatusLastExport'));
        await app.idle();
        await app.tap(t('invoiceAccountingExport'));
        await app.idle();
        await app.tap(t('invoiceExportFec'));
        await app.see(t('fecAccountsTitle')); // the accounts of the French chart stand in the form already
        const made = await app.download(t('commonSave'), { exact: true });
        await app.idle();
        return made;
      };
      const numbers = numbersOf(book, file, plan, line.date), { owed } = figuresOf(file, book, plan.id, line.date);
      const first = await make(), again = await make();
      const wrong = wrongIn(first.text, { numbers, owed });
      if (again.text !== first.text) wrong.push('the same file made again is another one');
      if (wrong.length) throw new Difference(wrong.join('; '));
      return { name: first.name, rows: rowsIn(first.text).length, compared: { invoices: numbers.length, owed } };
    }),
  });
}
makeFile.last = true;

/** Whether [plan] has a business number to name the file after; who has none gives the accountant no such file. */
export const makesFile = (_, { plan }) => /^FR\d{11}$/.test(plan.outfit?.identity?.vatId ?? '');
