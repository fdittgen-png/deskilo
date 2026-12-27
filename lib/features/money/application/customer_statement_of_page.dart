// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3673, #3840 — the customer statement from the receivables and the
// unassigned payments of one customer, for the Demo, which has no server to
// answer customer_statement_v1. The customer page does not use it: the page
// reads the server's snapshot (customerStatementProvider), the Demo answers
// the same snapshot from here. Allocation detail is the server's; this side
// names the documents and the credits, not the parts.
import '../../../core/parties/joined_records.dart';
import '../domain/customer_statement.dart';
import 'payment_candidates.dart';
import 'receivables.dart';

export '../domain/customer_statement.dart';

/// What the statement keeps of a document, a credit note's below zero, and
/// whether its own credit notes cover it.
typedef StatementLeft = ({int cents, bool credited});

/// [customerId]'s statement as of [asOf], from the page's [receivables] and
/// the [unassigned] payments of that customer, which the ledger keeps in
/// [ledgerCurrency]. One statement per currency, by code. [left] says, by
/// document, what the statement keeps of it where that is not what is still to
/// be collected: a settled invoice keeps what its credit notes cover.
CustomerStatement customerStatementOfPage({
  required String customerId,
  required DateTime asOf,
  required Iterable<Receivable> receivables,
  required Iterable<PaymentLeft> unassigned,
  required String ledgerCurrency,
  Map<String, StatementLeft> left = const {},
  JoinedRecords joined = JoinedRecords.none,
}) {
  final records = joined.recordsOf(customerId);
  final lines = <String, List<StatementLine>>{};
  for (final r in receivables) {
    final kept = left[r.invoiceId];
    final openMinor = kept?.cents.abs() ?? r.openMinor;
    if (!records.contains(r.customerId) || openMinor == 0) continue;
    final state = switch (r.stage) {
      ReceivableStage.refundOwed ||
      ReceivableStage.takenOff ||
      ReceivableStage.refunded => StatementLineState.creditNote,
      // Its credit note stands beside it: the line keeps what was not paid.
      ReceivableStage.credited =>
        r.paidMinor > 0 ? StatementLineState.partlyPaid : StatementLineState.open,
      ReceivableStage.open when r.awaitingSecondApproval =>
        StatementLineState.awaitingApproval,
      ReceivableStage.open => StatementLineState.open,
      ReceivableStage.partlyPaid ||
      ReceivableStage.paid => StatementLineState.partlyPaid,
      _ => null,
    };
    if (state == null) continue;
    (lines[r.currency] ??= []).add(
      StatementLine(
        invoiceId: r.invoiceId,
        number: r.number,
        totalCents: r.totalMinor,
        stillDueCents: state == StatementLineState.creditNote
            ? -openMinor
            : openMinor,
        state: state,
        credited: kept?.credited ?? false,
        issuedAt: r.issuedOn,
        dueOn: r.dueOn,
      ),
    );
  }
  final credits = [
    for (final p in unassigned)
      if (records.contains(p.entry.memberId) && p.leftCents > 0)
        StatementCredit(
          ledgerId: p.entry.id,
          leftCents: p.leftCents,
          category: p.entry.category.name,
          description: p.entry.description,
          on: p.entry.on,
        ),
  ];
  return CustomerStatement(
    memberId: customerId,
    asOf: asOf,
    currencies: statementCurrencies(
      lines: lines,
      credits: {if (credits.isNotEmpty) ledgerCurrency: credits},
    ),
  );
}
