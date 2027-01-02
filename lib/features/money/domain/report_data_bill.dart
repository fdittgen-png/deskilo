// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a month's bill lists besides its statement: every service, day package, open position and payment, and how the
// balance stands. Pure Dart, in the shape a design reads; statementReportData puts it beside the statement's figures.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/time/business_day.dart';
import '../../events/domain/event_payload_from_json.dart';
import '../../events/domain/workspace_event.dart';
import 'bill_sections.dart';
import 'invoice_balance.dart';
import 'ledger_entry_text.dart';
import 'month_parts.dart';
import 'report_facts.dart';

/// The words that stand inside the rows of a bill, or depend on its figures. The titles of its sections are the
/// design's own.
class BillWords {
  const BillWords({
    required this.entitlement,
    required this.services,
    required this.packages,
    required this.serviceFallback,
    required this.paymentFallback,
    required this.expenseFallback,
    required this.adjustmentFallback,
    this.ledger,
    required this.eventPayment,
    required this.eventExpense,
    required this.eventAdjustment,
    required this.settled,
    required this.outstanding,
    this.unverified = '',
    this.incomplete = '',
    this.part,
    this.onInvoice = '{number}',
  });

  /// The half-days used of those there are, as one sentence.
  final String entitlement;

  /// The row all services stand in, and the row all day packages stand in; the latter names a package without a
  /// description too.
  final String services, packages;

  /// What an entry without a description is called, by its kind.
  final String serviceFallback, paymentFallback, expenseFallback, adjustmentFallback;

  /// The sentences for the entries the server writes by itself; null prints their stored text.
  final LedgerWords? ledger;

  /// What a pending payment, expense or adjustment is called.
  final String eventPayment, eventExpense, eventAdjustment;

  /// How the balance stands: nothing to pay, something to pay, or not known because a document awaits verification.
  final String settled, outstanding, unverified;

  /// The sentence that says what a balance not fully known leaves out.
  final String incomplete;

  /// The sentence that names one part of the balance with its amount.
  final String Function(MonthPartKind kind, String amount)? part;

  /// Which invoice a charge invoiced separately is on, as one message with `{number}`.
  final String onInvoice;
}

/// What the month's bill lists: its [sections] as the screen groups them, and the [words] of their rows.
class BillFacts {
  const BillFacts({required this.sections, required this.words, this.timezone});

  final BillSections sections;
  final BillWords words;

  /// The business's IANA zone: a payment's date is the day on its calendar, whichever device prints the bill; the UTC
  /// date when none is known.
  final String? timezone;
}

/// The fields of a statement that list the [bill]: each row a `label` and an `amount` with its sign, a charge taken
/// off and a payment added.
Map<String, Object?> billReportData(
  BillFacts bill,
  StatementFacts facts, {
  required MoneyFormat currency,
  required DateFormat dates,
}) {
  final BillFacts(:sections, :words) = bill;
  String charge(int cents) => billAmount(currency, cents, credit: false);
  String credit(int cents) => billAmount(currency, cents, credit: true);
  final cents = monthBalanceCents(facts.statement.balanceCents, facts.settlement);
  final incomplete = monthCoverageIncomplete(facts.settlement);
  return {
    'entitlement': words.entitlement,
    'services': [
      for (final entry in sections.serviceEntries)
        _row(entry.description.isEmpty ? words.serviceFallback : entry.description, charge(entry.amountCents)),
    ],
    'services_total': sections.serviceEntries.isEmpty ? '' : charge(sections.servicesTotalCents),
    'packages': [
      for (final entry in sections.packageEntries)
        _row(entry.description.isEmpty ? words.packages : entry.description, charge(entry.amountCents)),
    ],
    'open_positions': [
      for (final position in sections.openPositions)
        _row(
          _openPositionLabel(words, position.event),
          position.isCredit ? credit(position.amountCents) : charge(position.amountCents),
        ),
    ],
    'payments_credits': [
      for (final entry in sections.creditEntries)
        _row(
          '${entry.description.isEmpty ? _creditFallback(words, entry) : words.ledger?.of(entry) ?? entry.description} '
              '(${dates.format(businessDateOf(entry.on, bill.timezone))})',
          credit(entry.amountCents),
        ),
    ],
    // a charge on an invoice of its own is in no balance of the month: it has no sign
    'invoiced_separately': [
      for (final entry in sections.invoicedEntries)
        _row(
          '${entry.description.isEmpty ? words.serviceFallback : entry.description} · '
              '${words.onInvoice.replaceFirst('{number}', entry.ownInvoiceNumber ?? '')}',
          currency.formatMinor(entry.amountCents),
        ),
    ],
    'balance_state': (incomplete || cents == null) && words.unverified.isNotEmpty
        ? words.unverified
        : cents != null && cents >= 0
            ? words.settled
            : words.outstanding,
    'balance_amount': cents == null ? '—' : currency.formatMinor(cents),
    'balance_note': [
      if (incomplete) words.incomplete,
      if (words.part case final part?)
        for (final (:kind, cents: amount) in monthPartsOf(facts.settlement)) part(kind, currency.formatMinor(amount)),
    ].join(' · '),
  };
}

/// [cents] as a row of the bill writes it: a [credit] with a plus, a charge with a minus. A sum on the other side of
/// zero (corrections above the payments) turns its sign.
String billAmount(MoneyFormat currency, int cents, {required bool credit}) =>
    '${credit == cents >= 0 ? '+' : '−'}${currency.formatMinor(cents.abs())}';

/// One row of a list of the bill.
Map<String, Object?> _row(String label, String amount) => {'label': label, 'amount': amount};

/// What a pending [event] is called among the open positions.
String _openPositionLabel(BillWords words, WorkspaceEvent event) => switch (event.type) {
      EventType.serviceCharge => '${event.servedName} ×${event.servedQuantity}',
      EventType.payment => words.eventPayment,
      EventType.expense => words.eventExpense,
      // All other event kinds carry no billable open position.
      _ => words.eventAdjustment,
    };

/// What a credit without a description is called.
String _creditFallback(BillWords words, LedgerEntry entry) => switch (entry.category) {
      LedgerCategory.expense => words.expenseFallback,
      LedgerCategory.adjustment => words.adjustmentFallback,
      _ => words.paymentFallback,
    };
