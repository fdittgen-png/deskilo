// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import '../../events/domain/workspace_event.dart';

/// One pending money event shown as an open position on the bill (#132):
/// submitted but not yet validated, so it is not part of the statement.
class OpenPosition {
  const OpenPosition(this.event);

  final WorkspaceEvent event;

  int get amountCents => (event.payload['amount_cents'] as num?)?.toInt() ?? 0;

  /// Payments and expenses become credits once confirmed; service charges
  /// become charges.
  bool get isCredit =>
      event.type == EventType.payment || event.type == EventType.expense;
}

/// The grouped sections of one member's monthly bill (#132, ADR 0008).
/// Plain Dart on purpose: the on-screen bill and the PDF export share this
/// grouping, so section membership is decided exactly once.
class BillSections {
  const BillSections({
    required this.serviceEntries,
    required this.packageEntries,
    required this.openPositions,
    required this.creditEntries,
    this.invoicedEntries = const [],
  });

  /// Confirmed service consumptions of the period (name ×qty descriptions).
  final List<LedgerEntry> serviceEntries;

  /// Day packages bought this period (migration 0042) — charge lines.
  final List<LedgerEntry> packageEntries;

  /// My pending money events that would land on this period once confirmed.
  final List<OpenPosition> openPositions;

  /// Confirmed credits of the period: payments, expense reimbursements and
  /// crediting adjustments.
  final List<LedgerEntry> creditEntries;

  /// Charges of the period that are on an invoice of their own: shown with
  /// that invoice's number, and in no total and no balance of the month.
  final List<LedgerEntry> invoicedEntries;

  int get servicesTotalCents =>
      serviceEntries.fold(0, (sum, e) => sum + e.amountCents);
}

/// The current month's period key ('yyyy-MM') — where payments/expenses
/// post when confirmed right now (the RPCs book to now()'s period). The
/// ONE definition; money_providers re-exports it (a `billNowPeriod` twin
/// used to live here).
/// [now] comes from `clockProvider` (or a caller that already holds it) —
/// REQUIRED on purpose. This briefly had a wall-clock default "for
/// pure-Dart call sites", and the only path that used the default turned
/// out to be a widget path (the bill-PDF export), which is exactly the
/// period-flips-with-the-machine-date bug the clock seam exists to kill.
/// A nullable now with a DateTime.now() fallback is a wall-clock read
/// wearing a parameter's clothes.
String currentPeriod(DateTime now) => DateFormat('yyyy-MM').format(now);

/// Groups [ledger] entries and [pendingEvents] into the sections of
/// [memberId]'s bill for [period] ('yyyy-MM').
///
/// Section rules:
///  * services: confirmed ledger charges of category `service` booked to
///    [period];
///  * open positions: MY pending events that carry money — service charges
///    whose payload period is [period]; payments and expenses only while
///    [period] is [nowPeriod], because on confirmation they post to the
///    then-current period (migrations 0008/0009/0016);
///  * credits: confirmed ledger credits (payment / expense / adjustment)
///    booked to [period];
///  * invoiced: charges booked to [period] that are on an invoice of their
///    own. They are in no other section, as the server's month leaves them
///    out of its lines and its balance.
BillSections buildBillSections({
  required String period,
  required String memberId,
  required List<LedgerEntry> ledger,
  required List<WorkspaceEvent> pendingEvents,
  required String nowPeriod,
}) {
  final now = nowPeriod;

  final invoiced = [
    for (final entry in ledger)
      if (entry.period == period && entry.ownInvoiceNumber != null) entry,
  ];

  final services = [
    for (final entry in ledger)
      if (entry.period == period &&
          entry.kind == LedgerKind.charge &&
          entry.ownInvoiceNumber == null &&
          entry.category == LedgerCategory.service)
        entry,
  ];

  final packages = [
    for (final entry in ledger)
      if (entry.period == period &&
          entry.kind == LedgerKind.charge &&
          entry.ownInvoiceNumber == null &&
          entry.category == LedgerCategory.package)
        entry,
  ];

  final credits = [
    for (final entry in ledger)
      if (entry.period == period &&
          entry.kind == LedgerKind.credit &&
          (entry.category == LedgerCategory.payment ||
              entry.category == LedgerCategory.expense ||
              entry.category == LedgerCategory.adjustment))
        entry,
  ];

  final open = [
    for (final event in pendingEvents)
      if (event.isPending &&
          event.subjectMemberId == memberId &&
          switch (event.type) {
            EventType.serviceCharge => event.payload['period'] == period,
            EventType.payment || EventType.expense => period == now,
            _ => false,
          })
        OpenPosition(event),
  ];

  return BillSections(
    serviceEntries: services,
    packageEntries: packages,
    openPositions: open,
    creditEntries: credits,
    invoicedEntries: invoiced,
  );
}
