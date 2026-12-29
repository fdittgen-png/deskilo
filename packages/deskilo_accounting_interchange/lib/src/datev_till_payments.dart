// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invoices paid at the till in a DATEV export. The payment itself comes from
// the invoice, as every payment does; the books say which part of it lies in
// the drawer and which is owed by the card company. A payment taken back at the
// till is on no invoice any more, so both of its days come from the books.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'datev.dart';
import 'datev_debtors.dart';
import 'datev_fields.dart';
import 'datev_problem.dart';

/// The text of a row by its entry.
const _texts = {
  PostingKind.tillPayment: 'Kassenzahlung',
  PostingKind.tillPaymentReversed: 'Kassenzahlung zurückgenommen',
};

/// Whether [l] is money of the till: in the drawer or on its way from a card.
bool _isTill(PostingLine l) => l.role == BookRole.cash || l.role == BookRole.cardReceipts;

/// The member of the year who holds the Debitor [account], or null.
InvoiceParty? _holderOf(String account, DatevDebtors debtors) => [
  for (final e in debtors.accounts.entries)
    if (e.value == account) ?debtors.parties[e.key],
].firstOrNull;

/// Where the payments of the invoices lie that were taken at the till.
class DatevTillReceipts {
  const DatevTillReceipts._(this._byInvoice);

  /// The receipts among [postings] that name money of the till.
  factory DatevTillReceipts.of(Iterable<Posting> postings) {
    final byInvoice = <String, List<Posting>>{};
    for (final p in postings) {
      if (p.kind == PostingKind.receipt && p.lines.any(_isTill)) (byInvoice[p.documentId] ??= []).add(p);
    }
    return DatevTillReceipts._(byInvoice);
  }

  /// No payment was taken at a till.
  static const none = DatevTillReceipts._({});

  final Map<String, List<Posting>> _byInvoice;

  /// The accounts the payment [money] of the invoice [invoiceId] lies on, each
  /// with its part; the whole on [bank] where the till did not take it, and for
  /// money paid back, which a reversal at the till books by itself. A
  /// payment is known by its day and its amount: the number of a part can differ
  /// between an invoice and the books once a month was closed in between.
  List<({String account, int cents})> accountsOf(String invoiceId, MoneyMove money, {required String bank}) {
    for (final p in money.out ? const <Posting>[] : _byInvoice[invoiceId] ?? const <Posting>[]) {
      final taken = [
        for (final l in p.lines)
          if (l.debit.minor > 0) (account: _isTill(l) ? l.accountCode : bank, cents: l.debit.minor),
      ];
      if (isoDay(p.date) == isoDay(money.on) && taken.fold(0, (sum, t) => sum + t.cents) == money.cents) return taken;
    }
    return [(account: bank, cents: money.cents)];
  }
}

/// The rows of the payments taken back at the till, on the day they came in and
/// on the day they left, and what stopped them.
class DatevTillReversals {
  const DatevTillReversals._(this.bookings, this.customers, this.problems);

  /// The rows of [postings] against the Debitor of each invoice's customer: the
  /// one [debtors] gives a member of the year, else the one [debtorOf] makes of
  /// the number [parties] knows the customer by. A Debitor another customer
  /// holds stops the export: the money would be booked to the wrong one.
  factory DatevTillReversals.of(
    List<Posting> postings, {
    required List<Invoice> invoices,
    required Map<String, PostingParty> parties,
    required DatevDebtors debtors,
    required String? Function(String number) debtorOf,
  }) {
    final byId = {for (final i in invoices) i.id: i};
    final bookings = <DatevBooking>[];
    final customers = <String, InvoiceParty>{};
    final problems = <DatevProblem>[];
    for (final p in postings) {
      final text = _texts[p.kind];
      if (text == null) continue;
      final invoice = byId[p.documentId];
      final party = parties[p.documentId];
      final known = debtors.accounts[invoice?.memberId];
      final account = known ?? debtorOf(party?.number ?? '');
      if (account == null) {
        problems.add(DatevMemberNumber(party?.name ?? p.documentNumber, party?.number ?? ''));
        continue;
      }
      if (known == null) {
        final holder = _holderOf(account, debtors) ?? customers[account];
        // one number is one customer, whatever the name was on the day
        if (holder != null && holder.memberNumber != party!.number) {
          problems.add(DatevDebtorClash(account, [holder.name, party.name]));
          continue;
        }
        if (holder == null) customers[account] = InvoiceParty(name: party!.name, memberNumber: party.number);
      }
      for (final l in p.lines.where(_isTill)) {
        final cameIn = l.debit.minor > 0;
        bookings.add(
          DatevBooking(
            cents: cameIn ? l.debit.minor : l.credit.minor,
            debit: cameIn ? l.accountCode : account,
            credit: cameIn ? account : l.accountCode,
            date: p.date,
            // DATEV settles open items by the number of the invoice.
            documentRef: invoice?.number ?? p.documentNumber,
            text: '$text ${p.documentNumber}',
            journal: DatevJournal.bank,
          ),
        );
      }
    }
    return DatevTillReversals._(problems.isEmpty ? bookings : const [], customers, problems);
  }

  /// The rows, in the engine's order.
  final List<DatevBooking> bookings;

  /// The customers no invoice of the year names, by Debitor.
  final Map<String, InvoiceParty> customers;
  final List<DatevProblem> problems;
}
