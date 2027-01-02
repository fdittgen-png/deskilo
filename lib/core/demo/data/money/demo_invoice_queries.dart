// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/invoice_steps.dart';
import 'package:deskilo/features/money/domain/reminder_evidence.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../seed/demo_frozen_capacity.dart';
import '../demo_member_months.dart' show DemoLeftMonth;
import '../demo_money.dart';
import 'demo_book_matches.dart' show demoInvoiceInstalments;
import 'demo_buyers.dart';
import 'demo_charge_bills.dart';
import 'demo_credit_moves.dart' show DemoCreditMoves;
import 'demo_member_statement.dart';
import 'demo_waiting_match.dart';

/// #2591 — the demo's invoice reads, answered from one space's in-memory
/// money store ([DemoMoney]); every other port of that space reads
/// and writes the same store.
class DemoInvoiceQueries implements InvoiceQueries {
  DemoInvoiceQueries(this._m, {this.ownOnlyFor});

  final DemoMoney _m;

  /// #3674 — the session's customers (empty in a test fake).
  final buyers = DemoBuyers();

  /// The member whose OWN invoices are all the reader may see, or null when
  /// the reader sees the whole register (the server's `invoices_select`,
  /// 0131: a member without viewFinances or issueInvoices reads only theirs).
  /// #4956 -- it may wait for the reader to be known, so a read asked early waits instead of answering empty.
  FutureOr<String?> Function()? ownOnlyFor;

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async {
    final own = await ownOnlyFor?.call();
    return List.unmodifiable(
      (own == null ? _m.invoices : _m.invoices.where((i) => i.memberId == own))
          .map(withDemoCapacity),
    );
  }

  @override
  Future<Invoice?> fetchInvoice(String workspaceId, String invoiceId) async =>
      (await fetchInvoices(workspaceId)).where((i) => i.id == invoiceId).firstOrNull;

  @override
  Future<List<(String, int)>> fetchConsumedPaymentIds(
    String workspaceId,
  ) async => [
    for (final e in _m.usedPaymentCents.entries) (e.key, e.value),
  ];

  @override
  Future<Set<String>> fetchWaitingCreditIds(String workspaceId) async => {
    for (final id in _m.creditsMade.keys)
      if (demoCreditWaits(_m, id)) id,
  };

  @override
  Future<ReceiptDay?> creditReceiptDay({required String workspaceId, required String creditLedgerId}) async {
    var made = _m.creditsMade[creditLedgerId];
    String? paymentId;
    // A credit made from a credit: back to the payment that was received.
    while (made != null) {
      paymentId = made.paymentId;
      made = _m.creditsMade[paymentId];
    }
    final payment = _m.ledger.where((e) => e.id == paymentId).firstOrNull;
    return payment == null ? null : (occurredOn: payment.occurredOn, createdAt: payment.createdAt);
  }

  @override
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async => [
    for (final key in _m.invoiceMissing)
      // #2440 — the server stops asking once a reason is given.
      if (key != 'correction_reason' || correctionReason.isEmpty) key,
    // #3674 — and what this customer's own details leave missing.
    ...?buyers.missing?.call(memberId),
  ];
  Future<CommandReceipt> _outcome(String workspaceId, String requestId) async {
    if (_m.pendingReceipts['$workspaceId|$requestId'] case final event?) {
      return CommandReceipt(CommandReceiptState.pending, eventId: event);
    }
    final id = _m.invoiceReceipts['$workspaceId|$requestId'];
    return id == null
        ? const CommandReceipt(CommandReceiptState.notObserved)
        : CommandReceipt(CommandReceiptState.applied, invoiceId: id);
  }

  @override
  Future<Map<String, InvoiceMatch>> fetchInvoiceMatches(
    String workspaceId,
  ) async => Map.of(_m.invoiceMatchesStore);

  @override
  Future<Map<String, List<CreditNoteRefund>>> fetchCreditNoteRefunds(String workspaceId) async =>
      creditNoteRefundsByNote([for (final parts in _m.creditNoteRefundsStore.values) ...parts]);

  @override
  Future<Map<String, List<TaxPointPayment>>> fetchInvoiceInstalments(
    String workspaceId,
  ) async => demoInvoiceInstalments(_m);

  /// The confirmed payments and the reminders of the member's invoices, as the server tells them.
  @override
  Future<InvoiceSteps> fetchInvoiceSteps({required String workspaceId, required String customerId}) async {
    final mine = {
      for (final i in _m.invoices)
        // what a credit note gave back is no payment of the customer
        if (i.memberId == customerId && i.creditOfInvoiceId == null) i.id,
    };
    return InvoiceSteps(
      payments: {
        for (final MapEntry(key: id, value: match) in _m.invoiceMatchesStore.entries)
          if (mine.contains(id))
            id: [
              // an invoice paid at once keeps no row beside its match
              for (final p in _m.invoiceMatchPaymentsStore[id] ?? [match])
                if (!p.pending) TaxPointPayment(p.matchedAt, p.paidCents),
            ],
      },
      reminders: {
        for (final MapEntry(key: id, value: days) in _m.invoiceReminders.entries)
          if (mine.contains(id)) id: [...days]..sort(),
      },
    );
  }

  /// #1922 — the demo sends by hand only, and its share sheet always
  /// completes: every reminder is the sender's declaration.
  @override
  Future<List<ReminderEvidence>> fetchReminderEvidence(
    String invoiceId,
  ) async => [
    for (final (i, at)
        in (_m.invoiceReminders[invoiceId] ?? const <DateTime>[]).indexed)
      ReminderEvidence(
        intentId: '$invoiceId-reminder-$i',
        level: i + 1,
        origin: 'manual',
        status: 'declared_delivered',
        preparedAt: at,
        collectibleCents: _m.reminderAmounts[(invoiceId, i)]?.cents,
        currency: _m.reminderAmounts[(invoiceId, i)]?.currency,
      ),
  ];

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    final lines = _m.derivedLines(memberId, period);
    return (
      lines: lines,
      totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
    );
  }

  /// The bills one by one, as [previewInvoice] derives them: whoever has no line is left out, as the server does. Whoever left
  /// and may still be invoiced for the month is named beside the members, whether asked for or not; a test fake without members
  /// of its own names nobody.
  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    final bills = <String, InvoicePreview>{};
    final months = _m.accountQueries.statementSource?.months;
    for (final id in memberIds) {
      if (!(months?.billableIn(id, period, InvoiceKind.usage) ?? true)) continue;
      final bill = await previewInvoice(workspaceId: workspaceId, memberId: id, period: period);
      if (bill.lines.isNotEmpty) bills[id] = bill;
    }
    final left = <LeftMonth>[];
    for (final p in months?.leftIn(period) ?? const <DemoLeftMonth>[]) {
      final bill = await previewInvoice(workspaceId: workspaceId, memberId: p.memberId, period: period);
      if (bill.lines.isEmpty) continue;
      left.add((memberId: p.memberId, name: p.name, until: p.until, kind: p.kind, bill: bill));
    }
    return (bills: bills, failed: const <String>{}, left: left);
  }

  @override
  Future<Map<String, ({int count, DateTime last})>> fetchInvoiceReminders(
    String workspaceId,
  ) async => {
    for (final entry in _m.invoiceReminders.entries)
      if (entry.value.isNotEmpty)
        entry.key: (count: entry.value.length, last: entry.value.last),
  };

  @override
  Future<CommandReceipt> invoiceCommandOutcome({
    required String workspaceId,
    required String requestId,
  }) => _outcome(workspaceId, requestId);

  /// The month's line of a ledger [entry], a credit with what no invoice used of it; a [rental] and a package are services
  /// by what they are, and the ledger names no article for any other charge.
  InvoiceLine _ledgerLine(LedgerEntry entry, {required bool rental}) {
    final credit = entry.kind == LedgerKind.credit;
    return InvoiceLine(
      kind: entry.category.name,
      label: entry.description,
      text: demoChargeDayFacts(entry),
      // credits net against the charges: the total is what is still owed
      amountCents: credit ? -_m.remainingOf(entry) : entry.amountCents,
      sells: !credit && (rental || entry.category == LedgerCategory.package) ? 'service' : '',
    );
  }

  /// Whether a ledger [entry] is a line of its month: a charge for a service, a package or an adjustment, or a credit of
  /// which something is left. A credit a person assigns is none, nor one that went to another member.
  bool _isLine(LedgerEntry entry) {
    if (_m.movedCredits.containsKey(entry.id) || entry.id.startsWith(DemoCreditMoves.reversalPrefix)) return false;
    return switch (entry.kind) {
      LedgerKind.charge =>
        const {LedgerCategory.service, LedgerCategory.package, LedgerCategory.adjustment}.contains(entry.category),
      LedgerKind.credit =>
        entry.allocationMode == 'legacy' &&
            _m.remainingOf(entry) > 0 &&
            const {LedgerCategory.payment, LedgerCategory.expense, LedgerCategory.adjustment}.contains(entry.category),
    };
  }

  /// Mirrors invoice_lines_for (0062): positions derive EXCLUSIVELY
  /// from the period's statement + confirmed ledger charges — nothing
  /// is accepted from the caller. #4833 -- from the member's OWN statement
  /// where the session computes one, never a statement of the test fake. As on the server, a credit that invoices used up is
  /// no line, nor one that went to another member.
  List<InvoiceLine> derivedLines(String memberId, String period) {
    final source = _m.accountQueries.statementSource;
    final s =
        buyers.months['$memberId|$period'] ??
        (source == null ? null : demoMemberStatement(_m, source, memberId, period)) ??
        _m.statements[period] ??
        _m.statement.copyWith(period: period);
    final rentals = demoRentalsOfMonth(_m, memberId, period).toList();
    return [
      if (s.feeCents > 0)
        InvoiceLine(
          kind: 'subscription',
          label: '${s.subscriptionPct}',
          amountCents: s.feeCents,
        ),
      if (s.overageCents > 0)
        InvoiceLine(
          kind: 'overage',
          label: '',
          quantity: s.extraHalfDays,
          amountCents: s.overageCents,
        ),
      if (s.accessorySupplementCents > 0)
        InvoiceLine(
          kind: 'accessories',
          label: '',
          amountCents: s.accessorySupplementCents,
        ),
      if (s.levelSupplementCents > 0)
        InvoiceLine(
          kind: 'level',
          label: '',
          amountCents: s.levelSupplementCents,
        ),
      if (s.officeSupplementCents > 0)
        InvoiceLine(
          kind: 'office',
          label: '',
          amountCents: s.officeSupplementCents,
        ),
      if (s.deskSupplementCents > 0)
        InvoiceLine(
          kind: 'desk',
          label: '',
          amountCents: s.deskSupplementCents,
        ),
      for (final entry in _m.ledger.followedBy(rentals))
        if (entry.memberId == memberId && entry.period == period && _isLine(entry))
          _ledgerLine(entry, rental: rentals.contains(entry)),
    ];
  }
}
