// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till in a DATEV export: the posting engine's entries of closed days, of
// corrections and of money given back, as rows. Revenue goes gross to the
// account a sale of its rate has in an invoice, so DATEV works out the tax the
// same way for both. Every other line stays on the account of the books. A row
// of DATEV has two accounts, so the debits of an entry are laid against its
// credits until both are used up.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'datev.dart';
import 'datev_fields.dart';
import 'datev_problem.dart';

/// The text of a row by the entry it belongs to. An invoice paid at the till is
/// not here: DATEV gets its payment from the invoice.
const _texts = {
  PostingKind.tillDay: 'Kassentag',
  PostingKind.tillCorrection: 'Kassenkorrektur',
  PostingKind.tillRefund: 'Kassenrückzahlung',
};

/// One side of a row that is not laid against the other yet.
typedef _Leg = ({String account, String taxKey, int cents});

/// The rows of the till and what stopped them.
class DatevTill {
  const DatevTill._(this.bookings, this.customers, this.problems);

  /// The till entries of [postings] on [accounts]. What the till's customers
  /// owe goes to the Debitor [customers]: the one before the first member's,
  /// which [members] must not hold.
  factory DatevTill.of(
    List<Posting> postings, {
    required DatevAccounts accounts,
    required String customers,
    required Map<String, String> members,
  }) {
    final till = [for (final p in postings) if (_texts.containsKey(p.kind)) p];
    final problems = <DatevProblem>{};
    final bookings = <DatevBooking>[];
    final percents = <double>{};
    final currencies = <String>{};
    var owed = false;
    for (final p in till) {
      final debit = <_Leg>[];
      final credit = <_Leg>[];
      PostingLine? sale;
      for (final l in p.lines) {
        currencies.add(l.debit.currency.toUpperCase());
        final cents = l.debit.minor - l.credit.minor;
        if (cents == 0) continue;
        final side = cents > 0 ? debit : credit;
        final revenue = l.role == BookRole.revenue || l.role == BookRole.revenueGoods;
        final taxed = l.role == BookRole.vatOutput ? sale : null;
        sale = revenue ? l : null;
        if (taxed != null && (taxed.debit.minor > 0) == (cents > 0)) {
          // The tax follows its revenue on the same side: one gross row.
          final (:account, :taxKey, cents: net) = side.removeLast();
          side.add((account: account, taxKey: taxKey, cents: net + cents.abs()));
        } else if (revenue) {
          final percent = _percentOf(accounts, l.qualifier, p.date);
          percents.add(percent);
          final target = accounts.revenueTargetAt(percent);
          side.add((account: target.account, taxKey: target.taxKey, cents: cents.abs()));
        } else {
          final third = l.role == BookRole.customers;
          owed = owed || third;
          side.add((account: third ? customers : l.accountCode, taxKey: '', cents: cents.abs()));
        }
      }
      bookings.addAll(_rowsOf(p, debit, credit));
    }
    final holder = members.entries.where((e) => e.value == customers).firstOrNull;
    if (owed && holder != null) problems.add(DatevDebtorClash(customers, [holder.key, _customersName]));
    problems
      ..addAll([for (final percent in percents.toList()..sort()) ?accounts.taxGapAt(percent)])
      ..addAll([
        for (final c in currencies.toList()..sort())
          if (!isEuroFormatCurrency(c)) DatevCurrency(c),
      ]);
    return DatevTill._(
      problems.isEmpty ? bookings : const [],
      {if (owed) customers: const InvoiceParty(name: _customersName)},
      problems.toList(),
    );
  }

  /// The rows, in the engine's order.
  final List<DatevBooking> bookings;

  /// The till's customers as the Stammdaten name them, by Debitor; empty when
  /// no entry leaves them owing or owed anything.
  final Map<String, InvoiceParty> customers;
  final List<DatevProblem> problems;
}

/// The name of the Debitor of everyone who bought at the till.
const _customersName = 'Kassenkunden';

/// The rate of the group [qualifier] on [day], 0 for revenue without a rate.
double _percentOf(DatevAccounts accounts, String? qualifier, DateTime day) => [
  for (final row in accounts.reference.ownRows(TaxDomain.rate, accounts.chartCountry, asOf: isoDay(day)))
    if (row.value case RateValue(:final group, :final percent) when group == qualifier) percent,
].firstOrNull ?? 0;

/// [debit] against [credit] of the entry [p], each pair as much as the smaller
/// of the two still holds. The rows are as balanced as the entry.
List<DatevBooking> _rowsOf(Posting p, List<_Leg> debit, List<_Leg> credit) {
  final rows = <DatevBooking>[];
  final day = switch (p.soldOn) {
    final sold? => ', verkauft ${dmy(sold, separator: '.')}',
    null => '',
  };
  final receipts = switch (p.receipts) {
    final r? when r.count > 1 => ', Bons ${r.first}-${r.last}',
    final r? => ', Bon ${r.first}',
    null => '',
  };
  var (d, c, usedD, usedC) = (0, 0, 0, 0);
  while (d < debit.length && c < credit.length) {
    final cents = min(debit[d].cents - usedD, credit[c].cents - usedC);
    rows.add(
      DatevBooking(
        cents: cents,
        debit: debit[d].account,
        credit: credit[c].account,
        date: p.date,
        documentRef: p.documentNumber,
        text: '${_texts[p.kind]} ${p.documentNumber}$receipts$day',
        taxKey: debit[d].taxKey.isEmpty ? credit[c].taxKey : debit[d].taxKey,
        journal: DatevJournal.sales,
      ),
    );
    usedD += cents;
    usedC += cents;
    if (usedD == debit[d].cents) (d, usedD) = (d + 1, 0);
    if (usedC == credit[c].cents) (c, usedC) = (c + 1, 0);
  }
  return rows;
}
