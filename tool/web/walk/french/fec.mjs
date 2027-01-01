// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accounting file of a French business (FEC), read back: its columns, whether every entry balances, and what the
// accounts come to. The app checks its own file against the whole import contract before it saves it
// (packages/deskilo_accounting_interchange, fec_import_contract.dart); neither check replaces the one of the tax office.

/** The eighteen columns the law names, in their order. */
export const FEC_COLUMNS = ['JournalCode', 'JournalLib', 'EcritureNum', 'EcritureDate', 'CompteNum', 'CompteLib', 'CompAuxNum',
  'CompAuxLib', 'PieceRef', 'PieceDate', 'EcritureLib', 'Debit', 'Credit', 'EcritureLet', 'DateLet', 'ValidDate', 'Montantdevise', 'Idevise'];

const cents = (text) => Math.round(Number((text || '0').replace(',', '.')) * 100);

/** The lines of the file [text]: entry, day, account, debit and credit in cents. A file with other columns is refused. */
export function readFec(text) {
  const whole = text.charCodeAt(0) === 0xFEFF ? text.slice(1) : text; // the mark some writers put before the text
  const [head, ...rows] = whole.split(/\r?\n/).filter((line) => line);
  if (head !== FEC_COLUMNS.join('\t')) throw new Error('the accounting file has other columns: ' + head);
  return rows.map((row) => {
    const one = Object.fromEntries(row.split('\t').map((value, i) => [FEC_COLUMNS[i], value]));
    return { entry: one.JournalCode + ' ' + one.EcritureNum, day: one.EcritureDate, account: one.CompteNum, debit: cents(one.Debit), credit: cents(one.Credit) };
  });
}

/**
 * Which entries of [lines] do not balance, and what the accounts come to by their numbers in the French chart. Purchases
 * are costs and stock together, so goods that go from one to the other change nothing; charges of the bank (627) and
 * what was given up (654) stand apart.
 */
export function checkFec(lines) {
  const left = (of) => lines.filter(of).reduce((all, { debit, credit }) => all + debit - credit, 0);
  const on = (...starts) => ({ account }) => starts.some((start) => account.startsWith(start));
  const entries = [...new Set(lines.map(({ entry }) => entry))];
  const [fees, givenUp] = [left(on('627')), left(on('654'))];
  return {
    unbalanced: entries.filter((entry) => left((line) => line.entry === entry) !== 0),
    sums: {
      sales: -left(on('70')), vatOnSales: -left(on('4457')), purchases: left(on('3', '6')) - fees - givenUp,
      vatDeducted: left(on('4456')), givenUp, fees, bank: left(on('512')),
    },
  };
}
