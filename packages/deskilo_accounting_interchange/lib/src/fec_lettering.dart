// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'fec_accounts.dart';

/// #2365 — `DateLet` (column index 14) is mandatory whenever `EcritureLet`
/// (index 13) is filled: it is the date the lettering was made, i.e. the
/// date of the last entry that took part in it. The builders write the
/// letter (the invoice number) on every row of an invoice's group; this
/// fills the date from the group itself, so the two can never disagree.
/// Dates are the `YYYYMMDD` text of `EcritureDate` (index 3), which sorts
/// as a date.
List<List<String>> withLetteringDates(List<List<String>> rows) {
  final last = <String, String>{};
  for (final row in rows) {
    final letter = row[13];
    if (letter.isEmpty) continue;
    final seen = last[letter];
    if (seen == null || row[3].compareTo(seen) > 0) last[letter] = row[3];
  }
  return [
    for (final row in rows)
      if (row[13].isEmpty)
        row
      else
        [...row.take(14), last[row[13]]!, ...row.skip(15)],
  ];
}

typedef FecWrite = void Function({
  required String journal,
  required String journalLabel,
  required String number,
  required DateTime date,
  required String account,
  required String accountLabel,
  required String auxNumber,
  required String auxLabel,
  required String pieceRef,
  required DateTime pieceDate,
  required String label,
  required int debitCents,
  required int creditCents,
  required String letter,
  required DateTime validDate,
});

/// The payment that settled what an invoice left: bank debited, customers
/// credited, one entry per receipt on its day. Only when something WAS left: a solde of
/// zero was already covered by the credits the invoice netted. What was paid
/// from a kept credit is no money and stays out.
void bookFecSettlement(
  FecWrite write,
  Invoice invoice,
  InvoiceMatch? match,
  FecAccounts accounts,
  String customersLabel,
  String bankLabel,
) {
  if (invoice.totalCents <= 0) return;
  for (final money in moneyMovesOf(invoice, match)) {
    final text = withReceivedOn('Règlement ${invoice.number}', money.receipt?.receivedOn, 'reçu le');
    for (final (account, accountLabel, debit) in [
      (accounts.bank, bankLabel, true),
      (accounts.customers, customersLabel, false),
    ]) {
      write(
        journal: accounts.journals.bank.code,
        journalLabel: accounts.journals.bank.label,
        // One settling match per invoice (0067): the suffix is enough, and
        // a further payment of it adds its count, -P2, -P3.
        number: '${accounts.journals.bank.code}-${invoice.number}-P${money.part == 1 ? '' : money.part}',
        date: money.on,
        account: account,
        accountLabel: accountLabel,
        auxNumber: debit ? '' : invoice.memberId,
        auxLabel: debit ? '' : invoice.memberName,
        pieceRef: invoice.number,
        pieceDate: invoice.issuedAt,
        label: text,
        debitCents: debit ? money.cents : 0,
        creditCents: debit ? 0 : money.cents,
        letter: invoice.number,
        validDate: money.on,
      );
    }
  }
}

/// #2365 — the refund of a credit note is money OUT, in the bank journal:
/// the receivable the note opened is cleared (customers debited, bank
/// credited), lettered with the note's own letter. Paid back in parts, each
/// part is an entry on its own day, numbered -R, -R2, -R3 as the parts were
/// recorded: a part given an earlier day later on leaves their numbers.
///
/// #927 — an entry number is derived from the DOCUMENT it books, never from
/// a per-file counter: a counter restarts at 1 on every export, so a
/// January-to-June file and a full-year file both contained a VE0001 and
/// they were different entries; EcritureNum identifies an entry uniquely
/// and irreversibly (art. A47 A-1 du LPF).
void bookFecRefund(
  FecWrite write,
  Invoice invoice,
  InvoiceMatch? match,
  FecAccounts accounts,
  String customersLabel,
  String bankLabel,
) {
  final text = 'Remboursement ${invoice.number}';
  final letter = invoice.replacesNumber.isEmpty
      ? invoice.number
      : invoice.replacesNumber;
  for (final money in moneyMovesOf(invoice, match).where((m) => m.out)) {
    for (final (account, accountLabel, debit) in [
      (accounts.customers, customersLabel, true),
      (accounts.bank, bankLabel, false),
    ]) {
      write(
        journal: accounts.journals.bank.code,
        journalLabel: accounts.journals.bank.label,
        number: '${accounts.journals.bank.code}-${invoice.number}-R${money.part == 1 ? '' : money.part}',
        date: money.on,
        account: account,
        accountLabel: accountLabel,
        auxNumber: debit ? invoice.memberId : '',
        auxLabel: debit ? invoice.memberName : '',
        pieceRef: invoice.number,
        pieceDate: invoice.issuedAt,
        label: text,
        debitCents: debit ? money.cents : 0,
        creditCents: debit ? 0 : money.cents,
        letter: letter,
        validDate: money.on,
      );
    }
  }
}

/// #2365 — what the owner gave up of an invoice: the unpaid rest leaves the
/// receivable for the loss account (PCG 654), on the write-off day, lettered
/// with the invoice so its group closes. Booked gross: the VAT regularisation
/// has its own conditions and is the accountant's. A write-off still awaiting
/// validation books nothing.
void bookFecWriteOff(
  FecWrite write,
  Invoice invoice,
  InvoiceMatch? match,
  FecAccounts accounts,
  String customersLabel,
  DateTime Function(DateTime instant) dayOf,
) {
  final writtenOff = match?.writeoffAt;
  if (match == null || match.pending || writtenOff == null) return;
  final owed = writtenOffCents(invoice, match);
  if (owed <= 0) return;
  final entry = '${accounts.journals.misc.code}-${invoice.number}-W';
  final label = 'Créance irrécouvrable ${invoice.number}';
  final day = dayOf(writtenOff);
  for (final (account, accountLabel, aux, debit) in [
    (accounts.writeOff, 'Pertes sur créances irrécouvrables', false, true),
    (accounts.customers, customersLabel, true, false),
  ]) {
    write(
      journal: accounts.journals.misc.code, journalLabel: accounts.journals.misc.label,
      number: entry, date: day,
      account: account, accountLabel: accountLabel,
      auxNumber: aux ? invoice.memberId : '',
      auxLabel: aux ? invoice.memberName : '',
      pieceRef: invoice.number, pieceDate: invoice.issuedAt,
      label: label, debitCents: debit ? owed : 0, creditCents: debit ? 0 : owed,
      letter: invoice.number, validDate: day,
    );
  }
}
