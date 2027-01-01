// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till in a DATEV export: the posting engine's entries of closed days, of
// corrections, of money given back and of money brought to the bank, as rows, and with them what a movement of the bank
// cost without a bill (the charge the bank kept of card sales is such a cost) and the owner's own money. Revenue goes gross to the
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
  PostingKind.tillDeposit: 'Bareinzahlung Bank',
  PostingKind.tillCards: 'Kartenzahlungen Bank',
  // without it the bank would hold the whole takings and not what arrived
  PostingKind.bankCost: 'Kosten Bankbewegung',
  PostingKind.ownMoneyIn: 'Privateinlage',
  PostingKind.ownMoneyOut: 'Privatentnahme',
};

/// The entries that are written among the movements of the bank; the others stand with the sales.
const _bankMovements = {PostingKind.tillCards, PostingKind.bankCost, PostingKind.ownMoneyIn, PostingKind.ownMoneyOut};

/// One side of a row that is not laid against the other yet.
typedef _Leg = ({String account, String taxKey, int cents});

/// The rows of the till and what stopped them.
class DatevTill {
  const DatevTill._(this.bookings, this.customers, this.problems);

  /// The till entries of [postings] on [accounts]. What the till's customers
  /// owe goes to the Debitor [customers]: the one before the first member's,
  /// which nobody among [holders], the names by Debitor, may have.
  factory DatevTill.of(
    List<Posting> postings, {
    required DatevAccounts accounts,
    required String customers,
    required Map<String, String> holders,
  }) {
    final till = [for (final p in postings) if (_texts.containsKey(p.kind)) p];
    final problems = <DatevProblem>{};
    final bookings = <DatevBooking>[];
    final percents = <double>{};
    final currencies = <String>{};
    var owed = false;
    for (final p in till) {
      final sides = _sidesOf(p, accounts, customers);
      percents.addAll(sides.percents);
      currencies.addAll([for (final l in p.lines) l.debit.currency.toUpperCase()]);
      owed = owed || p.lines.any((l) => l.role == BookRole.customers);
      bookings.addAll(_rowsOf(p, sides.debit, sides.credit));
    }
    final holder = holders[customers];
    if (owed && holder != null) problems.add(DatevDebtorClash(customers, [holder, _customersName]));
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

bool _isRevenue(PostingLine? l) => l?.role == BookRole.revenue || l?.role == BookRole.revenueGoods;

/// The debits and the credits of [p], revenue gross on the account of its rate
/// and the till's customers on [customers], and the rates that were used.
({List<_Leg> debit, List<_Leg> credit, Set<double> percents}) _sidesOf(
  Posting p,
  DatevAccounts accounts,
  String customers,
) {
  final debit = <_Leg>[];
  final credit = <_Leg>[];
  final percents = <double>{};
  PostingLine? before;
  for (final l in p.lines) {
    final net = l.debit.minor - l.credit.minor;
    final side = net > 0 ? debit : credit;
    if (l.role == BookRole.vatOutput && _isRevenue(before) && (before!.debit.minor > 0) == (net > 0)) {
      // The tax follows its revenue on the same side: one gross row.
      final (:account, :taxKey, :cents) = side.removeLast();
      side.add((account: account, taxKey: taxKey, cents: cents + net.abs()));
    } else if (_isRevenue(l)) {
      final percent = _percentOf(accounts, l.qualifier, p.date);
      percents.add(percent);
      final target = accounts.revenueTargetAt(percent);
      side.add((account: target.account, taxKey: target.taxKey, cents: net.abs()));
    } else {
      side.add((account: l.role == BookRole.customers ? customers : l.accountCode, taxKey: '', cents: net.abs()));
    }
    before = l;
  }
  return (debit: debit, credit: credit, percents: percents);
}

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
        journal: _bankMovements.contains(p.kind) ? DatevJournal.bank : DatevJournal.sales,
      ),
    );
    usedD += cents;
    usedC += cents;
    if (usedD == debit[d].cents) (d, usedD) = (d + 1, 0);
    if (usedC == credit[c].cents) (c, usedC) = (c + 1, 0);
  }
  return rows;
}
